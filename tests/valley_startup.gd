extends SceneTree

# Run with --headless --script res://tests/valley_startup.gd -- --test-guide.
# Let the movie and its audio driver use real time throughout this integration test.
const Boot := preload("res://scenes/valley/VigilStartup.tscn")
var failures := 0

class DelayedRead extends "res://scripts/valley/VigilStartup.gd":
	var allowed := false

	func _load_valley() -> void:
		if allowed:
			super._load_valley()

func _initialize() -> void:
	test.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func click_at_title() -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = Vector2(91, 141)
	e.pressed = true
	root.push_input(e, true)
	e = e.duplicate()
	e.pressed = false
	root.push_input(e, true)

func wait_for_reveal(boot: Node) -> void:
	var limit := Time.get_ticks_msec() + 30000
	while is_instance_valid(boot.loading) and Time.get_ticks_msec() < limit:
		await process_frame

func first_journey() -> void:
	var boot = Boot.instantiate()
	boot.set_script(DelayedRead)
	root.add_child(boot)
	check(boot.coin.is_playing() and boot.loading.visible, "The silver coin is the first view")
	# Even a stalled loading animation must not block a ready world.
	boot.coin.paused = true
	await create_timer(0.15).timeout
	check(boot.world == null and boot.loading.visible, "The coin covers a pending read")
	boot.allowed = true
	boot._load_valley()
	await wait_for_reveal(boot)
	check(boot.world != null and boot.world.startup_ready and not is_instance_valid(boot.loading), "Readiness releases the loader independently of the coin")
	if boot.world == null or not boot.world.startup_ready:
		boot.free()
		return
	var game = boot.world.campaign
	var story = game.guide.overlay
	check(story != null, "A new profile opens the introduction after the loader")
	if story == null:
		boot.free()
		return
	var start := Time.get_ticks_msec()
	var tested_early_input := false
	var last_frame := 0.0
	var visited := {}
	while story.phase == story.Phase.OPENING and Time.get_ticks_msec() - start < 120000:
		last_frame = story.master_frame
		visited[story.cut] = true
		if not tested_early_input and last_frame >= story.prompt_frame - 12. and last_frame < story.prompt_frame:
			tested_early_input = true
			click_at_title()
			check(game.guide.overlay == story, "A click before the start prompt appears cannot end the film")
			if game.guide.overlay != story:
				boot.free()
				return
		await process_frame
	for shot in story.ORDER:
		if shot != "title":
			check(visited.has(shot), "Reached authored cut " + shot)
	var intro_msec := Time.get_ticks_msec() - start
	check(tested_early_input and story.phase == story.Phase.TITLE, "The complete introduction reaches the title through native playback")
	check(last_frame >= story.prompt_frame - 7., "The cue matches the original narration")
	check(story.has_live_frame and not root.disable_3d and story.wash.visible and story.prompt.visible, "The title is already on the rendered monochrome camp")
	await create_timer(.40).timeout
	check(story.phase == story.Phase.TITLE and story.title_plate.visible and not game.world.hud.visible, "Title holds over the live world without HUD")
	click_at_title()
	check(game.guide.overlay == null and game.guide.route_kind == "bone" and game.world.hud.visible, "Click immediately hands control to the same camp")
	check(story.phase == story.Phase.CLOSED and story.wash.visible, "Colour returns while the campaign is already playable")
	await create_timer(1.0).timeout
	check(not is_instance_valid(story), "The transient colour pass is removed")
	print("Opening to live title: ", intro_msec, " ms")
	boot.free()
	await process_frame

func returning_journey() -> void:
	var boot = Boot.instantiate()
	root.add_child(boot)
	# Hold the first animation frame until the genuine threaded load and staging finish.
	boot.coin.paused = true
	var limit := Time.get_ticks_msec() + 30000
	while (boot.world == null or not boot.world.startup_ready) and Time.get_ticks_msec() < limit:
		await process_frame
	check(boot.world != null and boot.world.startup_ready, "The returning player's actual checkpoint is initialized")
	await wait_for_reveal(boot)
	var game = boot.world.campaign if boot.world != null else null
	check(not is_instance_valid(boot.loading), "Returning players continue with the coin paused on its first frame")
	check(game != null and game.guide.overlay == null and game.guide.seen("oath"), "An existing profile resumes without repeating the introduction")
	check(not root.disable_3d, "The returning player's 3D view is restored")
	boot.free()
	await process_frame

func test() -> void:
	if DisplayServer.get_name() == "headless" and "--test-guide" not in OS.get_cmdline_user_args():
		push_error("Run the headless startup integration with -- --test-guide to enable the campaign's graphical journal flow.")
		quit(2)
		return
	Engine.max_fps = 60
	var profile := OS.get_cache_dir().path_join("loading-test-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	await first_journey()
	await returning_journey()
	if FileAccess.file_exists(profile):
		DirAccess.remove_absolute(profile)
	print("Valley startup failures: ", failures)
	quit(int(failures != 0))
