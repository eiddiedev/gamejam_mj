extends SceneTree
## Exercise hold-to-climb and cache collection against the actual valley colliders.
const DT := 1. / 60.
var world
var walker
var campaign
var failures := 0
var runs := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	world._unhandled_input(event)

func movement_key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	# Fixed-FPS traversal can finish before the mixer drains its footstep sounds.
	root.get_node("RunState").sfx_volume = 0.
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready: await world.startup_prepared
	campaign = world.campaign
	walker = world.walker
	world.set_physics_process(false)
	world.set_process(false)
	walker.set_physics_process(false)
	campaign.chapter = 7
	campaign._refresh_map_access()
	await physics_frame
	for item: Dictionary in world.living_world.actions:
		if item.kind == "platform":
			await check_facility(item, item.top_pos, item.node)
	for item: Dictionary in world.giant_relics.pois:
		if item.verb in ["climb", "drum"]:
			await check_facility(item, item.position, item.marker.get_parent())
	await check_bridge_railing_vaults()
	check(runs >= 72, "Exercise the four reefs, both drums, both wheels and both jar caches")
	print("Assisted climbing: %d approaches, %d failures" % [runs, failures])
	world.free()
	quit(1 if failures else 0)

func check_bridge_railing_vaults() -> void:
	const Layout := preload("res://scripts/valley/ValleyLayout.gd")
	const Climb := preload("res://scripts/valley/ValleyClimbing.gd")
	var mill_mid := Layout.pixels_to_world((Layout.MILL_BRIDGE[1] + Layout.MILL_BRIDGE[2]) * 0.5)
	var high_mid := Layout.pixels_to_world(Layout.HIGH_BRIDGE[2])
	var bridges := [
		["mill_bridge", Vector3(mill_mid.x, 30.0, mill_mid.y), Vector3(0.0, 0.0, 1.0), Layout.MILL_BRIDGE_HALF_WIDTH],
		["high_bridge", Vector3(high_mid.x, 30.0, high_mid.y), Vector3(0.45, 0.0, -0.89).normalized(), Layout.HIGH_BRIDGE_WALK_HALF],
	]
	for spec: Array in bridges:
		var name_id: String = spec[0]
		var center_xz: Vector3 = spec[1]
		var outward: Vector3 = spec[2]
		var half_w: float = spec[3]
		var deck_hit: Dictionary = walker.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(center_xz + Vector3.UP * 40.0, center_xz - Vector3.UP * 30.0, walker.collision_mask, [walker.get_rid()]))
		check(not deck_hit.is_empty(), "%s deck surface found" % name_id)
		if deck_hit.is_empty():
			continue
		var stand: Vector3 = deck_hit.position - outward * 0.12 + Vector3.UP * 0.05
		var to_rail := outward
		var rail_probe: Dictionary = walker.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(deck_hit.position + Vector3.UP * 0.45, deck_hit.position + Vector3.UP * 0.45 + outward * (half_w + 0.5), walker.collision_mask, [walker.get_rid()]))
		check(not rail_probe.is_empty(), "%s side railing found" % name_id)
		if rail_probe.is_empty():
			continue
		to_rail = -Vector3(rail_probe.normal.x, 0.0, rail_probe.normal.z).normalized()
		stand = Vector3(rail_probe.position.x, deck_hit.position.y + 0.05, rail_probe.position.z) - to_rail * 0.52
		walker.place_at_world(stand)
		walker.heading = atan2(to_rail.x, to_rail.z)
		for i in 10:
			walker._physics_process(DT)
		walker.request_jump_or_climb()
		walker.travel = Vector2(to_rail.x, to_rail.z)
		walker._physics_process(DT)
		walker.figure.present_pose(DT)
		var entered_vault: bool = walker.climbing.state == Climb.State.MANTLING and walker.climbing._vaulting and walker.figure.layer.clip == Climb.rail_stride
		var saw_wall: bool = walker.climbing.state == Climb.State.WALL
		check(entered_vault and not saw_wall, "%s railing triggers rail vault instead of wall climb" % name_id)
		walker.travel = Vector2.ZERO
		for frame in 180:
			walker._physics_process(DT)
			if frame % 8 == 0:
				await physics_frame
			saw_wall = saw_wall or walker.climbing.state == Climb.State.WALL
			if walker.climbing.state == Climb.State.FREE and walker.is_on_floor() and walker.global_position.y < deck_hit.position.y - 0.8:
				break
		check(not saw_wall and walker.is_on_floor() and walker.global_position.y < deck_hit.position.y - 0.8,
			"%s vault clears railing and lands below deck (feet=%s, deck_y=%.2f)" % [name_id, walker.global_position, deck_hit.position.y])

func check_facility(item: Dictionary, goal: Vector3, facility: Node3D) -> void:
	if item.kind == "cart_wheel":
		var under := Vector2(goal.x, goal.z) + Vector2.RIGHT * .45
		walker.place_at_world(Vector3(under.x, walker.Relief.height_at(under) + .06, under.y))
		for i in 18: walker._physics_process(DT)
		check(walker.is_on_floor() and walker.global_position.distance_to(goal) < item.reach, "Ground below %s is in interaction range" % item.id)
		key(KEY_E, true)
		key(KEY_E, false)
		check(not item.collected, "The ground beneath %s cannot award the rim cache" % item.id)
	var sides: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT]
	if item.kind != "oil_jar":
		for diagonal: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			sides.append(diagonal.normalized())
	sides.append(Vector2.RIGHT)
	for side: Vector2 in sides:
		var at := Vector2(goal.x, goal.z) + side * 4.8
		var above := Vector3(at.x, goal.y + 5., at.y)
		var floor_hit: Dictionary = walker.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(above, above - Vector3.UP * 16., 1, [walker.get_rid()]))
		check(not floor_hit.is_empty(), "%s has an approach from %s" % [item.id, side])
		if floor_hit.is_empty(): continue
		walker.place_at_world(floor_hit.position + Vector3.UP * .06)
		for i in 12: walker._physics_process(DT)
		var holding_w: bool = item.id == "south_jars" and side == Vector2.UP
		if holding_w: movement_key(KEY_W, true)
		key(KEY_SPACE, true)
		check(walker.facility_approach.facility == facility, "Space selects %s from %s" % [item.id, side])
		for frame in 720:
			walker._physics_process(DT)
			if frame % 8 == 0: await physics_frame
			if walker.facility_approach.facility == null and walker.climbing.state == 0 and walker.is_on_floor(): break
		check(walker.facility_approach.facility == null, "%s from %s finishes its route within 12 seconds" % [item.id, side])
		key(KEY_SPACE, false)
		if holding_w: movement_key(KEY_W, false)
		var feet: Vector3 = walker.global_position
		var stands_on_top: bool = walker.is_on_floor()
		match item.kind:
			"platform": stands_on_top = stands_on_top and world.living_world._at_reef_cache(feet, goal)
			"war_drum": stands_on_top = stands_on_top and campaign._standing_drum(feet) >= 0
			_: stands_on_top = stands_on_top and absf(feet.y - goal.y) < .45 and Vector2(feet.x - goal.x, feet.z - goal.z).length() < 1.
		runs += 1
		check(stands_on_top, "%s from %s must land on top; feet %s, goal %s" % [item.id, side, feet, goal])
		if side == Vector2.RIGHT and stands_on_top and item.kind != "war_drum":
			if item.kind == "cart_wheel":
				walker.request_jump()
				walker._physics_process(DT)
				check(not walker.is_on_floor(), "Leave the rim before attempting an airborne pickup")
				key(KEY_E, true)
				key(KEY_E, false)
				check(not item.collected, "Flying over %s cannot award the cache" % item.id)
				for i in 60: walker._physics_process(DT)
			key(KEY_E, true)
			key(KEY_E, false)
			check(item.get("collected", item.get("done", false)), "%s awards its cache on the deck" % item.id)
