extends SceneTree
## Run against a Valley Walk PCK with the Godot editor executable, native renderer,
## --disable-vsync --resolution 2304x1440 --script /absolute/path/to/profile_walk.gd
## The same distance along each surveyed path is measured in both builds.
const Stage = preload("res://scenes/valley/ValleyWalk.tscn")
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Cases := [["遗谷林路", 0], ["湿地北岸", 3]]
const WALK_METERS := 21.0

func _initialize() -> void:
	call_deferred("measure")

func measure() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var game = Stage.instantiate()
	root.add_child(game)
	game.walker.input_enabled = false
	game.controls.visible = false
	print("BENCH ", root.size, " ", RenderingServer.get_current_rendering_method(), " AA ", root.msaa_3d, " TAA ", root.use_taa, " render scale ", root.scaling_3d_scale)
	for setup in Cases:
		var route := Layout.routes()[int(setup[1])]
		var points := PackedVector2Array()
		for p in route:
			points.append(Layout.pixels_to_world(p))
		game.walker.travel = Vector2.ZERO
		game.walker.place_at(route[0])
		game.focus = game.walker.position
		game.update_camera(1.0)
		if game.camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
			push_error("Expected the production orthographic walking camera.")
			quit(1)
			return
		for warmup in 90:
			await process_frame
		var times: Array[float] = []
		var covered := 0.0
		var at := Vector2(game.walker.position.x, game.walker.position.z)
		var index := 1
		var start := Time.get_ticks_usec()
		var last := start
		while covered < WALK_METERS:
			var direction := points[index] - at
			if direction.length() < .40 and index+1 < points.size():
				index += 1
				direction = points[index] - at
			game.walker.travel = direction.normalized()
			await process_frame
			var next := Vector2(game.walker.position.x, game.walker.position.z)
			covered += at.distance_to(next)
			at = next
			var now := Time.get_ticks_usec()
			times.append((now-last) * .001)
			last = now
			if now-start > 20_000_000:
				push_error("Failed to finish the measured path.")
				quit(1)
				return
		times.sort()
		print("WALK ",JSON.stringify({"route":setup[0],"samples":times.size(),"length_m":snappedf(covered,.01),
			"median_ms":percentile(times,.50),"p95_ms":percentile(times,.95),"p99_ms":percentile(times,.99)}))
	quit()

func percentile(values: Array[float], fraction: float) -> float:
	return values[ceili(values.size()*fraction)-1]
