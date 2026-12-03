extends SceneTree
## Exercise the actual solo player against the baked production world, including stacked crossings.
## godot --headless --fixed-fps 60 --path . --script res://tests/valley_walk_smoke.gd

const Stage = preload("res://scenes/valley/ValleyWalk.tscn")
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
var game
var passed := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	game = Stage.instantiate()
	root.add_child(game)
	game.walker.input_enabled = false
	game.walker.set_physics_process(false)
	game.set_process(false)
	await physics_frame
	await physics_frame
	if not game.camera.is_current() or game.find_children("*","CharacterBody3D",true,false).size() != 1:
		push_error("Expected a single controllable walker and a current 3D camera.")
		quit(1)
		return
	var camera_error := check_field_camera()
	if not camera_error.is_empty():
		push_error(camera_error)
		quit(1)
		return
	var source: Array[PackedVector2Array] = Layout.routes().duplicate()
	source.append(Layout.keep_approach())
	for index in source.size():
		for reverse in [false,true]:
			var route := source[index].duplicate()
			if reverse:
				route.reverse()
			if not await walk_route(route):
				push_error("Blocked on atlas route %d reverse %s, at %s." % [index, reverse, Layout.world_to_pixels(Vector2(game.walker.position.x,game.walker.position.z))])
				quit(1)
				return
			passed += 1
	for i in 4:
		game.move_to_camp(i)
		game.walker.travel = Vector2.ZERO
		for frame in 14:
			await physics_frame
			game.walker._physics_process(1.0/60.0)
		if not game.walker.is_on_floor():
			push_error("Invalid camp arrival %d" % i)
			quit(1)
			return
	game.set_terrain_only(true)
	if game.scenery.visible or not game.get_node("RiverAndCrossings").visible:
		quit(1)
		return
	game.set_terrain_only(false)
	print("PASS: %d traversals, four camp arrivals, fixed orthographic follow, zoom, atlas and terrain-only view." % passed)
	quit()

func check_field_camera() -> String:
	var camera: Camera3D = game.camera
	var original_basis := camera.global_basis
	var original_size := camera.size
	if camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		return "The walking camera must start in orthographic projection."
	if original_basis.z.y < .40 or original_basis.z.y > .85 or absf(original_basis.z.x) < .20:
		return "The walking camera must view the map at a diagonal from above."
	for camp in 4:
		game.move_to_camp(camp)
		if not camera.global_basis.is_equal_approx(original_basis):
			return "Compass orientation changed on arrival at camp %d." % camp
		var forward := Vector2.UP.rotated(-game.walker.camera_yaw)
		var body: Vector3 = game.walker.position
		var screen_step := camera.unproject_position(body+Vector3(forward.x,0.0,forward.y))-camera.unproject_position(body)
		if screen_step.y >= 0.0 or absf(screen_step.x) > .01:
			return "Forward input must walk upscreen at every camp."
	var start: Vector3 = game.walker.position
	var camera_start := camera.global_position
	game.walker.place_at(Layout.world_to_pixels(Vector2(start.x+2.0,start.z)))
	game._process(.30)
	var pan := camera.global_position.x-camera_start.x
	if pan < 1.70 or pan > 2.0 or not camera.global_basis.is_equal_approx(original_basis):
		return "The field camera must follow the walker without turning."
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	game._unhandled_input(wheel)
	game.update_camera(2.0)
	if camera.size >= original_size or not camera.global_basis.is_equal_approx(original_basis):
		return "Wheel zoom should change the orthographic span with a fixed view direction."
	var zoomed_size := camera.size
	var key := InputEventKey.new()
	key.physical_keycode = KEY_M
	key.pressed = true
	game._unhandled_input(key)
	if not game.in_overview or camera.size < original_size*5.0:
		return "M must open the full atlas."
	game._unhandled_input(wheel)
	key.physical_keycode = KEY_3
	game._unhandled_input(key)
	if game.in_overview or not is_equal_approx(camera.size,zoomed_size) or not camera.global_basis.is_equal_approx(original_basis):
		return "A camp shortcut from the atlas must restore the same field scale and heading."
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	game._unhandled_input(wheel)
	game.update_camera(2.0)
	if not is_equal_approx(camera.size,original_size):
		return "Wheel zoom out must undo a zoom in."
	return ""

func walk_route(route: PackedVector2Array) -> bool:
	var body: CharacterBody3D = game.walker
	body.place_at(route[0])
	var index := 1
	var stalled := 0
	for frame in 12000:
		await physics_frame
		var here := Vector2(body.position.x,body.position.z)
		var towards := Layout.pixels_to_world(route[index]) - here
		if towards.length() < .24:
			index += 1
			if index == route.size():
				return true
			continue
		body.travel = towards.normalized()
		body._physics_process(1.0/60.0)
		stalled = stalled + 1 if here.distance_to(Vector2(body.position.x,body.position.z)) < .001 else 0
		if stalled > 40:
			return false
	return false
