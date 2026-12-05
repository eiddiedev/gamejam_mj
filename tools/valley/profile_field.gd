extends SceneTree
## Run in a native window with --disable-vsync -- --skip-opening --no-tips.
## Default: synchronous first camp, hot queries, then camp switches. FIELD query
## timings are microseconds per call or named batch; load and switch are milliseconds.
## --startup measures the normal loading screen. --render-costs compares render
## passes with the 48-foe formation held still. Use profile_feedback.gd for combat.
const Legacy := preload("res://scripts/valley/VigilLegacy.gd")
const SEED_VALUE := 31847
var world
var report := {}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Use a native window for field rendering and loading measurements.")
		quit(1)
		return
	# The game disables its world when its window loses focus. Let the native
	# window activate before timing construction or querying its physics space.
	root.grab_focus()
	var deadline := Time.get_ticks_msec() + 5000
	while not root.has_focus() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not root.has_focus():
		push_error("The benchmark window needs focus to initialize the field.")
		quit(1)
		return
	if "--render-costs" in OS.get_cmdline_user_args():
		await render_costs()
		return
	var path := OS.get_cache_dir().path_join("vigil-field-profile-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()])
	OS.set_environment("NIGHTWATCH_PROFILE", path)
	var book := Legacy.new()
	book.file_path = path
	book.seed_value = SEED_VALUE
	book.save()
	seed(SEED_VALUE)
	if "--startup" in OS.get_cmdline_user_args():
		var success := await startup()
		DirAccess.remove_absolute(path)
		quit(0 if success else 1)
		return
	var start := Time.get_ticks_usec()
	var scene: PackedScene = load("res://scenes/valley/ValleyVigil.tscn")
	report["load_ms"] = (Time.get_ticks_usec() - start) * .001
	start = Time.get_ticks_usec()
	world = scene.instantiate()
	root.add_child(world)
	report["instantiate_ready_ms"] = (Time.get_ticks_usec() - start) * .001
	if not world.foreground:
		push_error("The field lost focus during construction.")
		world.free()
		DirAccess.remove_absolute(path)
		quit(1)
		return
	root.focus_exited.disconnect(world.set_foreground.bind(false))
	root.focus_entered.disconnect(world.set_foreground.bind(true))
	paused = true
	PhysicsServer3D.set_active(true)
	await physics_frame
	await physics_frame
	await process_frame
	report["static_mib_after_ready"] = OS.get_static_memory_usage() / 1048576.0
	var c = world.campaign
	report["query_day_pickup"] = batch_usec(c._near_supply, 100)
	report["refresh_day_hud"] = batch_usec(c._refresh_hud, 10)
	report["sync_map_markers"] = batch_usec(c._sync_live_loot_markers, 100)
	report["map_regions_256"] = batch_usec(map_regions, 10)
	report["blocked_light_rays"] = light_rays()
	report["light_pairs_128"] = batch_usec(light_rays, 10)
	report["floor_samples_256"] = batch_usec(floor_samples, 10)
	var field = c.current
	for i in field.ring_slot_indices:
		field.combat.towers[i].install("barricade", 1, 160.)
	field.navigation.sync_walls()
	report["rails"] = field.navigation.wall_segments.size()
	report["wall_queries_256"] = batch_usec(wall_queries, 10)
	var switches: Array[float] = []
	for i in [7, 0, 7, 0, 7, 0]:
		start = Time.get_ticks_usec()
		c.select_site(i)
		switches.append((Time.get_ticks_usec() - start) * .001)
		await process_frame
	switches.sort()
	report["switch_median_ms"] = (switches[2] + switches[3]) * .5
	report["renderer"] = RenderingServer.get_current_rendering_driver_name()
	print("FIELD ", JSON.stringify(report))
	world.free()
	DirAccess.remove_absolute(path)
	quit()

# Batch short calls to avoid measuring clock resolution. All values are microseconds per invocation.
func batch_usec(action: Callable, calls: int) -> float:
	action.call()
	var times: Array[float] = []
	for sample in 9:
		var start := Time.get_ticks_usec()
		for i in calls:
			action.call()
		times.append(float(Time.get_ticks_usec() - start) / calls)
	times.sort()
	return times[4]

func map_regions() -> void:
	for i in 256:
		world.trail_guide.region_at(Vector2((i * 37) % 401 - 200, (i * 67) % 301 - 150))

func light_rays() -> int:
	var field = world.campaign.current
	var hits := 0
	for i in 128:
		var end := Vector2.from_angle(i * TAU / 128) * 180.
		hits += int(field.light_manager.light_blocked(Vector2.ZERO, end, 1.15))
		hits += int(field.light_manager.is_blocked(Vector2.ZERO, end, 1.15))
	return hits

func floor_samples() -> void:
	var field = world.campaign.current
	for i in 256:
		field.floor_at(Vector2((i * 37) % 641 - 320, (i * 67) % 641 - 320))

func wall_queries() -> void:
	var field = world.campaign.current
	for i in 256:
		var origin := Vector2.from_angle(i * TAU / 256) * i
		field.navigation.wall_on_segment(origin, origin.move_toward(Vector2.ZERO, 12.), 10.)

func startup() -> bool:
	var start := Time.get_ticks_usec()
	var last := start
	var times: Array[float] = []
	var main = load("res://scenes/valley/VigilStartup.tscn").instantiate()
	root.add_child(main)
	while is_instance_valid(main.loading) and main.loading.visible:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) * .001)
		last = now
		if now - start > 90_000_000 or (is_instance_valid(main.retry) and main.retry.visible):
			push_error("Valley startup failed or timed out.")
			main.free()
			return false
	times.sort()
	print("STARTUP ", JSON.stringify({"total_ms": (last - start) * .001, "frames": times.size(),
		"p95_ms": times[ceili(.95 * times.size()) - 1], "max_ms": times.back()}))
	main.free()
	return true

func render_costs() -> void:
	var trial = load("res://tools/valley/horde_trial.gd").new()
	root.add_child(trial)
	world = trial.world
	root.focus_exited.disconnect(world.set_foreground.bind(false))
	root.focus_entered.disconnect(world.set_foreground.bind(true))
	world.set_foreground(true)
	world.adjust_display()
	Engine.max_fps = 0
	var campaign = world.campaign
	if not paused or campaign.current.combat.count_enemies() != 48 or campaign.modal_open():
		push_error("Render probe needs the paused 48-foe trial. Pass --skip-opening --no-tips.")
		trial.free()
		quit(1)
		return
	campaign.lighting.stars = 1.
	campaign.present(0.)
	for i in 30:
		await RenderingServer.frame_post_draw
	var shadows: Array[Light3D] = []
	for light: Light3D in world.find_children("*", "Light3D", true, false):
		if light.shadow_enabled and light.is_visible_in_tree():
			shadows.append(light)
	var occlusion = world.occlusion_view
	var pick: Callable = occlusion.picker.pick.bind(world, world.camera, world.walker.render_feet(),
		world.walker.figure, occlusion.CAPTURE_LAYERS | occlusion.PAPER_LAYER, occlusion.fixture_point)
	print("OCCLUSION ", JSON.stringify({"pick_us": batch_usec(pick, 20)}))
	await measure_view("full")
	for light in shadows:
		light.shadow_enabled = false
	await measure_view("no_shadows")
	for light in shadows:
		light.shadow_enabled = true
	var illustration: MeshInstance3D = world.camera.get_node("IllustratedLandscape")
	illustration.hide()
	await measure_view("no_illustration")
	illustration.show()
	campaign.lighting.figures.hide()
	await measure_view("no_foe_visuals")
	trial.free()
	await process_frame
	quit()

func measure_view(label: String) -> void:
	for i in 24:
		await RenderingServer.frame_post_draw
	var frames: Array[float] = []
	var draws: Array[int] = []
	var last := Time.get_ticks_usec()
	for i in 120:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append((now - last) * .001)
		draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		last = now
	frames.sort()
	draws.sort()
	print("RENDER ", label, " ", JSON.stringify({"p50_ms": frames[59], "p95_ms": frames[113], "draw_calls_p50": draws[59]}))
