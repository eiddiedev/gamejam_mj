extends SceneTree
## Native A/B benchmark. Run with --resolution 1280x800 --disable-vsync.
## Pass -- --preview-dir=/absolute/existing/folder to save a still from each pass.
## --mixed-effects exercises the same 18 foes with the late lantern and ember skills.
## --horde [--preset=N] measures the 48-foe trial on the current checkout.
## Use --classic on the matching old checkout to label the baseline.
const TRIAL := "res://tools/valley/feedback_trial.gd"
var trial
var playing := false
var tick := 0
var preview_dir := ""
var failed := false
var mixed_effects := false
var horde := false
var classic := false
var preset := 0
var heavy_cuts := 0
var light_cuts := 0
var dashes := 0
var opening := Vector2.ZERO

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Frame pacing requires a rendered game window.")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preview-dir="):
			preview_dir = arg.trim_prefix("--preview-dir=")
		elif arg == "--horde":
			horde = true
		elif arg == "--classic":
			classic = true
		elif arg.begins_with("--preset="):
			preset = arg.trim_prefix("--preset=").to_int()
		elif arg == "--mixed-effects":
			mixed_effects = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	trial = load("res://tools/valley/horde_trial.gd" if horde else TRIAL).new()
	root.add_child(trial)
	physics_frame.connect(drive_input)
	if horde and (preset < 0 or preset >= trial.LOADOUTS.size() or (classic and preset != 0)):
		push_error("Unknown horde preset for this build")
		trial.free()
		quit(1)
		return
	for scenario in ([preset] if horde else ([2] if mixed_effects else [0, 2])):
		for baseline in ([classic] if horde else ([false] if mixed_effects else [true, false])):
			await measure(scenario, 60, baseline)
	trial.free()
	await process_frame
	quit(1 if failed else 0)

func drive_input() -> void:
	if not playing:
		return
	tick += 1
	var campaign = trial.world.campaign
	var field = campaign.current
	if campaign.training != null:
		if not campaign.training.locked and tick % 40 == 0:
			campaign.training.choose(campaign.training.order[0])
		return
	if horde:
		drive_horde(campaign, field)
		return
	if tick % 29 != 1:
		return
	var nearest = null
	for foe in field.combat.enemies:
		if not foe.removed and (nearest == null or field.player.distance_squared_to(foe.position) < field.player.distance_squared_to(nearest.position)):
			nearest = foe
	if nearest != null:
		field.aim = field.player.direction_to(nearest.position)
	send_key(campaign, KEY_J)

func drive_horde(campaign, field) -> void:
	var phase := tick % 150
	var bearing := Vector2.from_angle(floori(tick / 150.) * 1.15 + .35)
	var nearest := INF
	for foe in field.combat.enemies:
		if foe.removed or (foe.kind == field.combat.Enemy.SHADE and not foe.lit): continue
		var offset: Vector2 = foe.position-field.player
		if offset.length_squared() < nearest and offset.length_squared() > 1.:
			bearing = offset.normalized()
			nearest = offset.length_squared()
	campaign.benchmark_bearing = bearing
	field.aim = bearing
	# Circle the original fight, then plant the feet through the charged swing.
	var anchor := opening + Vector2.from_angle(tick*TAU/300.)*72.
	trial.world.walker.travel = field.player.direction_to(anchor) if phase < 68 or phase > 121 else Vector2.ZERO
	press_horde_attacks(campaign,field)

func press_horde_attacks(campaign, field) -> void:
	var phase := tick % 150
	if phase in [1,26,52]:
		send_key(campaign,KEY_J)
	elif phase == 74 or phase == 115:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = phase == 74
		mouse.position = trial.world.guide_camera.unproject_position(field.floor_at(field.player + field.aim*100.,.60))
		campaign.handle(mouse)
	elif phase == 131:
		send_key(campaign,KEY_SHIFT)
		if field.combat.player_sys.dash_travel > 0.: dashes += 1

func send_key(campaign, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	campaign.handle(event)
	event.pressed = false
	campaign.handle(event)

func record_swing(_origin: Vector2, _direction: Vector2, heavy: bool) -> void:
	if heavy: heavy_cuts += 1
	else: light_cuts += 1

func measure(scenario: int, fps: int, baseline: bool) -> void:
	if horde:
		trial.preset = scenario
	else:
		trial.scenario = scenario
		trial.original = baseline
	trial.start_trial()
	var world = trial.world
	if horde:
		world.walker.input_enabled = false
		opening = world.campaign.current.player
		heavy_cuts = 0
		light_cuts = 0
		dashes = 0
		world.campaign.current.combat.blade_cuts.connect(record_swing)
	if mixed_effects and not horde:
		var levels: Dictionary = world.campaign.legacy.levels
		for id in ["ring", "spark", "lamp", "blade"]:
			levels[id] = 6
		world.campaign.current.lantern_on = true
	# Keep the timed pass active if the terminal takes focus, and pin the
	# requested rate even on high-refresh displays.
	var background: Callable = world.set_foreground.bind(false)
	if root.focus_exited.is_connected(background):
		root.focus_exited.disconnect(background)
		root.focus_entered.disconnect(world.set_foreground.bind(true))
	world.set_foreground(true)
	world.apply_frame_limit()
	Engine.max_fps = fps
	world.adjust_display()
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	var rid := root.get_viewport_rid()
	if horde: RenderingServer.viewport_set_measure_render_time(rid,true)
	for i in 30:
		await RenderingServer.frame_post_draw
	var mix := AudioEffectCapture.new()
	mix.buffer_length = .5
	var effect := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, mix)
	var times: Array[float] = []
	var cpu_times: Array[float] = []
	var gpu_times: Array[float] = []
	var starting_enemies: int = world.campaign.current.combat.count_enemies()
	var high_water := starting_enemies
	var wall_start := Time.get_ticks_usec()
	var opening_max_ms := 0.
	var over_budget := 0
	var peak := 0.
	var clipped := 0
	var samples := 0
	var square_sum := 0.
	tick = 0
	playing = true
	if horde: trial.engage()
	world.set_physics_process(true)
	world.walker.set_physics_process(true)
	var last := wall_start
	var ticks := 720 if horde else (210 if scenario == 0 else 360)
	while tick < ticks:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var frame_ms := (now-last)*.001
		times.append(frame_ms)
		if horde:
			if last - wall_start < 1_000_000:
				opening_max_ms = maxf(opening_max_ms, frame_ms)
			var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if gpu > 0.: gpu_times.append(gpu)
			if cpu > 0.: cpu_times.append(cpu)
			if frame_ms > 1100./fps: over_budget += 1
			high_water = maxi(high_water,world.campaign.current.combat.count_enemies())
		if now-wall_start > 120_000_000:
			push_error("Benchmark timed out")
			failed = true
			break
		last = now
		if mix.get_frames_available() == 0:
			continue
		var frames := mix.get_buffer(mix.get_frames_available())
		samples += frames.size()
		for frame in frames:
			var envelope := maxf(absf(frame.x), absf(frame.y))
			peak = maxf(peak, envelope)
			square_sum += frame.length_squared() * .5
			if envelope >= 1.0:
				clipped += 1
	playing = false
	var first_frame_ms := times[0]
	times.sort()
	var tag := "%s-%d-%s" % ["west" if scenario == 0 else "rings", fps, "original" if baseline else "new"]
	if mixed_effects: tag = "mixed-%d" % fps
	if horde: tag = "horde-%d-%d-%s" % [preset,fps,"classic" if classic else "new"]
	var report := {"case":tag, "frames":times.size(), "p50":times[ceili(times.size()*.50)-1],
		"p95":times[ceili(times.size()*.95)-1], "p99":times[ceili(times.size()*.99)-1], "max_ms":times.back(), "peak_db":linear_to_db(maxf(peak,.00001)),
		"rms_db":linear_to_db(sqrt(square_sum/maxi(1,samples))), "clip_frames":clipped, "lost_audio_frames":mix.get_discarded_frames(),
		"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"driver":RenderingServer.get_current_rendering_driver_name(), "resolution":str(root.size), "kills":world.campaign.current.combat.kills}
	if horde:
		gpu_times.sort()
		cpu_times.sort()
		report.merge({"samples_stereo":samples,"enemies_start":starting_enemies,"enemies_peak":high_water,
			"first_frame_ms":first_frame_ms,"first_second_max_ms":opening_max_ms,
			"heavy_swings":heavy_cuts,"light_swings":light_cuts,"dashes":dashes,"gear":world.campaign.legacy.levels.duplicate(),
			"frames_over_110pct_budget":over_budget,"target_fps":fps,"physics_ticks":tick,"adapter":RenderingServer.get_video_adapter_name()})
		if not gpu_times.is_empty(): report["gpu_p95_ms"] = gpu_times[ceili(gpu_times.size()*.95)-1]
		if not cpu_times.is_empty(): report["render_cpu_p95_ms"] = cpu_times[ceili(cpu_times.size()*.95)-1]
		if starting_enemies != 48 or heavy_cuts == 0 or light_cuts == 0 or dashes == 0:
			push_error("Horde pass must begin with 48 foes and move, dash and perform both light and heavy strikes")
			failed = true
	print("FEEL ", JSON.stringify(report))
	if not preview_dir.is_empty():
		var capture_error := root.get_texture().get_image().save_png(preview_dir.path_join(tag + ".png"))
		if capture_error != OK:
			push_error("Could not save " + tag)
			failed = true
	failed = failed or samples == 0 or peak < .001 or not world.foreground or root.disable_3d
	AudioServer.remove_bus_effect(0, effect)
