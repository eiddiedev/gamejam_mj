extends SceneTree
## Walk the released valley's shore, bridge, and ford using the production capsule and water material.
## godot --headless --fixed-fps 60 --path . --script res://tests/valley_wading_smoke.gd
const Stage = preload("res://scenes/valley/ValleyWalk.tscn")
const Walker = preload("res://scripts/valley/ValleyWalker.gd")
const Water = preload("res://scripts/valley/ValleyWater.gd")
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const TICK := 1.0 / 60.0

var walker: Walker
var river: ShaderMaterial
var failures := PackedStringArray()


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var valley := Stage.instantiate()
	root.add_child(valley)
	valley.set_process(false)
	walker = valley.walker
	walker.input_enabled = false
	walker.set_physics_process(false)
	var crossings := valley.get_node("RiverAndCrossings") as Node3D
	# Explicit authoring mode lets the same integration run before scene wiring lands.
	# The default always verifies that the production player's binding is present.
	if not walker.water and "--bind-pending" in OS.get_cmdline_user_args():
		var service := Water.new()
		valley.add_child(service)
		service.bind_to(crossings)
		walker.water = service
	var surface := crossings.get_node_or_null("River") as MeshInstance3D
	if walker.water == null or surface == null:
		push_error("The walking scene must bind the river and its footfall service to the player.")
		quit(1)
		return
	river = surface.get_active_material(0) as ShaderMaterial
	if river == null or not river.get_shader_parameter("foot_ripples") is PackedVector4Array:
		push_error("The active river material has no footfall uniform bound by the walking scene.")
		quit(1)
		return
	await physics_frame
	await physics_frame
	await walk_backwater()
	await walk_bridge()
	await walk_ford()
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("PASS: solo walker wades, stops at depth, withdraws, crosses a dry bridge and uses ford stones; footsteps appear and fade on the water material.")
	quit(0 if failures.is_empty() else 1)


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func position_xz() -> Vector2:
	return Vector2(walker.position.x, walker.position.z)


func step(direction: Vector2) -> void:
	walker.travel = direction
	await physics_frame
	walker._physics_process(TICK)


func start_on_bank(pixel: Vector2) -> void:
	walker.place_at(pixel)
	for i in 22:
		await step(Vector2.ZERO)
	check(walker.is_on_floor(), "No floor beneath the starting bank at %s." % pixel)
	check(walker.wading_depth == 0.0, "The starting bank at %s is submerged." % pixel)


func has_wake() -> bool:
	var rings: PackedVector4Array = river.get_shader_parameter("foot_ripples")
	for ring in rings:
		if ring.w > 0.0:
			return true
	return false


func walk_backwater() -> void:
	await start_on_bank(Vector2(1293, 655))
	var start := position_xz()
	var dry_speeds := PackedFloat32Array()
	var wet_speeds := PackedFloat32Array()
	var footprints := PackedVector2Array()
	var stop := Vector2.ZERO
	var boundary_drift := 0.0
	var peak_depth := 0.0
	for tick in 235:
		var previous := position_xz()
		var previous_depth := walker.wading_depth
		await step(Vector2.LEFT)
		var feet := position_xz()
		var advance := (previous.x - feet.x) / TICK
		peak_depth = maxf(peak_depth, walker.wading_depth)
		if previous_depth == 0.0 and walker.wading_depth == 0.0 and tick > 15:
			dry_speeds.append(advance)
		if previous_depth > .39 and previous_depth < .55:
			wet_speeds.append(advance)
		var rings: PackedVector4Array = river.get_shader_parameter("foot_ripples")
		for ring in rings:
			if ring.z <= .0001 and ring.w > 0.0:
				var contact := Vector2(ring.x, ring.y)
				if footprints.is_empty() or contact.distance_to(footprints[-1]) > .10:
					check(contact.distance_to(feet) < .13, "A new ripple spawned away from the walking foot.")
					footprints.append(contact)
		if tick == 139:
			stop = feet
		elif tick > 139:
			boundary_drift = maxf(boundary_drift, feet.distance_to(stop))

	var dry_speed := 0.0
	for value in dry_speeds:
		dry_speed += value
	dry_speed /= maxi(dry_speeds.size(), 1)
	var wet_speed := 0.0
	for value in wet_speeds:
		wet_speed += value
	wet_speed /= maxi(wet_speeds.size(), 1)
	check(dry_speeds.size() >= 12 and dry_speed > 3.0, "Did not measure steady dry-bank travel.")
	check(wet_speeds.size() >= 10 and wet_speed > 1.4 and wet_speed < dry_speed * .78, "Calf-deep walking should slow real forward travel, dry %.2f / wet %.2f m/s." % [dry_speed,wet_speed])
	check(stop.x < start.x - 4.0 and absf(stop.y-start.y) < .15, "The walker did not follow the input bearing from shore.")
	check(walker.wading_depth > .52 and peak_depth <= Water.WADE_LIMIT and boundary_drift < .035, "Deep-water hold drift %.3f m, peak depth %.3f m." % [boundary_drift,peak_depth])
	check(footprints.size() >= 2, "Walking into the bay did not produce successive visible foot stamps on the river.")
	check(not has_wake() and not walker.water.is_processing(), "A stationary walker continued disturbing the deep-water boundary.")
	for tick in 48:
		await step(Vector2(-.4,1).normalized())
	var slide := position_xz()-stop
	check(slide.y > .65 and absf(slide.x) < .25 and walker.wading_depth <= Water.WADE_LIMIT, "Could not follow the edge with angled input.")
	for tick in 120:
		await step(Vector2.RIGHT)
	check(walker.wading_depth == 0.0 and position_xz().x > stop.x+4.0, "Could not withdraw from deep-water boundary onto dry shore.")
	for tick in ceili((Water.RIPPLE_DURATION+.2)/TICK):
		await step(Vector2.ZERO)
	check(not has_wake() and not walker.water.is_processing(), "Footprints did not expire on leaving the bay.")
	print("East backwater: dry %.2f m/s; shallow %.2f m/s; held %.3f m deep; bank slide %.2f m; %d foot stamps." % [dry_speed,wet_speed,peak_depth,slide.y,footprints.size()])


func walk_bridge() -> void:
	await start_on_bank(Vector2(653,584))
	var middle := Layout.pixels_to_world(Vector2(701,584))
	var cleared_channel := false
	var wet_steps := 0
	for tick in 500:
		await step(Vector2.RIGHT)
		if walker.wading_depth > .001 or has_wake():
			wet_steps += 1
		if position_xz().distance_to(middle) < .3:
			var level := Water.surface_at(position_xz())
			cleared_channel = level > -INF and walker.position.y > level+.6 and walker.is_on_floor()
	check(cleared_channel and position_xz().x >= Layout.pixels_to_world(Vector2(750,584)).x, "The walker did not cross the deck above the active channel.")
	check(wet_steps == 0, "The walker became wet or disturbed the river while on the bridge.")


func walk_ford() -> void:
	await start_on_bank(Vector2(580,799))
	var route := [Vector2(620,795),Vector2(639,795),Vector2(650,801),Vector2(665,801),Vector2(684,810),Vector2(710,820)]
	var stone_centre := Layout.pixels_to_world(Vector2(650,801))
	var crossed_stone := false
	var wet_distance := .0
	var dry_after_stone := false
	var ford_wake := false
	var max_depth := .0
	for pixel: Vector2 in route:
		var target := Layout.pixels_to_world(pixel)
		for tick in 390:
			var before := position_xz()
			if before.distance_to(target) < .12:
				break
			await step(before.direction_to(target))
			var here := position_xz()
			var depth := walker.wading_depth
			max_depth = maxf(max_depth,depth)
			if depth > .025:
				wet_distance += before.distance_to(here)
				ford_wake = ford_wake or has_wake()
			var level := Water.surface_at(here)
			if here.distance_to(stone_centre) < .25 and level > -INF and walker.position.y > level+.02 and walker.is_on_floor():
				crossed_stone = true
			if crossed_stone and depth == 0.0 and level == -INF:
				dry_after_stone = true
		if position_xz().distance_to(target) >= .12:
			check(false, "Ford crossing stuck before surveyed stone route point %s." % pixel)
			return
	check(crossed_stone and dry_after_stone and walker.wading_depth == 0.0, "The walker did not use the exposed stepping stone and reach dry land beyond it.")
	check(wet_distance > 2.0 and max_depth < Water.WADE_LIMIT and ford_wake, "The gravel between the stones should be walkable shallow water with visible foot rings.")
	print("Ford: %.2f m waded; peak depth %.3f m; emerged onto centre stone and reached the opposite bank." % [wet_distance,max_depth])
