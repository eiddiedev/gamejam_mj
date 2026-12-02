extends SceneTree
## Native A/B benchmark. Run with --resolution 1280x800 --disable-vsync.
## Pass -- --preview-dir=/absolute/existing/folder to save a still from each pass.
## --mixed-effects exercises the same 18 foes with the late lantern and ember skills.
const TRIAL := "res://tools/valley/feedback_trial.gd"
var trial
var playing := false
var tick := 0
var preview_dir := ""
var failed := false
var mixed_effects := false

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
		elif arg == "--mixed-effects":
			mixed_effects = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	trial = load(TRIAL).new()
	root.add_child(trial)
	physics_frame.connect(drive_input)
	for scenario in ([2] if mixed_effects else [0, 2]):
		for fps in [60, 30]:
			for baseline in ([false] if mixed_effects else [true, false]):
				await measure(scenario, fps, baseline)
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
	if tick % 29 != 1:
		return
	var nearest = null
	for foe in field.combat.enemies:
		if not foe.removed and (nearest == null or field.player.distance_squared_to(foe.position) < field.player.distance_squared_to(nearest.position)):
			nearest = foe
	if nearest != null:
		field.aim = field.player.direction_to(nearest.position)
	var event := InputEventKey.new()
	event.physical_keycode = KEY_J
	event.pressed = true
	campaign.handle(event)

func measure(scenario: int, fps: int, baseline: bool) -> void:
	trial.scenario = scenario
	trial.original = baseline
	trial.start_trial()
	var world = trial.world
	if mixed_effects:
		var levels: Dictionary = world.campaign.legacy.levels
		for id in ["spark", "spark_chain", "spark_burst", "lamp", "lamp_frost", "lamp_brand", "blade", "blade_quick", "blade_heavy"]:
			levels[id] = 3
		world.campaign.current.lantern_on = true
	# Timed renders must use the in-game frame limit even when a terminal takes focus.
	# Normal campaign windows still freeze the world when they lose focus.
	var background: Callable = world.set_foreground.bind(false)
	if root.focus_exited.is_connected(background):
		root.focus_exited.disconnect(background)
	world.set_foreground(true)
	world.power_saver = fps == 30
	world.apply_frame_limit()
	world.adjust_display()
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	for i in 30:
		await RenderingServer.frame_post_draw
	var mix := AudioEffectCapture.new()
	mix.buffer_length = .5
	var effect := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, mix)
	var times: Array[float] = []
	var peak := 0.
	var clipped := 0
	var samples := 0
	var square_sum := 0.
	tick = 0
	playing = true
	world.set_physics_process(true)
	world.walker.set_physics_process(true)
	var last := Time.get_ticks_usec()
	var ticks := 210 if scenario == 0 else 360
	while tick < ticks:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now-last)*.001)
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
	times.sort()
	var tag := "%s-%d-%s" % ["west" if scenario == 0 else "rings", fps, "original" if baseline else "new"]
	if mixed_effects: tag = "mixed-%d" % fps
	print("FEEL ", JSON.stringify({"case":tag, "frames":times.size(), "p50":times[ceili(times.size()*.50)-1],
		"p95":times[ceili(times.size()*.95)-1], "p99":times[ceili(times.size()*.99)-1], "max_ms":times.back(), "peak_db":linear_to_db(maxf(peak,.00001)),
		"rms_db":linear_to_db(sqrt(square_sum/maxi(1,samples))), "clip_frames":clipped, "lost_audio_frames":mix.get_discarded_frames(),
		"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"driver":RenderingServer.get_current_rendering_driver_name(), "resolution":str(root.size), "kills":world.campaign.current.combat.kills}))
	if not preview_dir.is_empty():
		var capture_error := root.get_texture().get_image().save_png(preview_dir.path_join(tag + ".png"))
		if capture_error != OK:
			push_error("Could not save " + tag)
			failed = true
	failed = failed or samples == 0 or peak < .001 or not world.foreground or root.disable_3d
	AudioServer.remove_bus_effect(0, effect)
