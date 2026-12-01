extends SceneTree

# Run with --headless --script res://tests/valley_startup.gd -- --test-guide.
# Let the movie and its audio driver use real time throughout this integration test.
const Boot := preload("res://scenes/valley/VigilStartup.tscn")
const Prologue := preload("res://scripts/valley/VigilPrologue.gd")
const MASTER_FRAMES := 1803
const OPENING_SECONDS := (MASTER_FRAMES - Prologue.LOADING_FRAMES) / Prologue.MASTER_FPS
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
	var start := Time.get_ticks_msec()
	var cutoff := start + 12000
	while boot.revolutions == 0 and Time.get_ticks_msec() < cutoff:
		await process_frame
	var first_turn_msec := Time.get_ticks_msec() - start
	check(boot.revolutions == 1 and first_turn_msec >= 3200, "A complete 80-frame turn is visible before the first reveal")
	check(boot.world == null and boot.loading.visible and boot.coin.is_playing(), "A slow load runs another complete rotation")
	boot.allowed = true
	boot._load_valley()
	await wait_for_reveal(boot)
	check(boot.revolutions >= 2 and boot.world != null and boot.world.startup_ready and not is_instance_valid(boot.loading), "Only a ready valley is revealed at a loop boundary")
	if boot.world == null or not boot.world.startup_ready:
		boot.free()
		return
	var game = boot.world.campaign
	var story = game.guide.overlay
	check(story != null, "A new profile opens the introduction after the loader")
	if story == null:
		boot.free()
		return
	start = Time.get_ticks_msec()
	var tested_early_input := false
	var last_movie_position := 0.0
	while story.phase == story.Phase.OPENING and Time.get_ticks_msec() - start < 120000:
		last_movie_position = story.player.stream_position
		if not tested_early_input and last_movie_position >= Prologue.START_PROMPT_SECONDS - 0.5 and last_movie_position < Prologue.START_PROMPT_SECONDS:
			tested_early_input = true
			click_at_title()
			check(game.guide.overlay == story, "A click before the start prompt appears cannot end the film")
			if game.guide.overlay != story:
				boot.free()
				return
		await process_frame
	var intro_msec := Time.get_ticks_msec() - start
	check(tested_early_input and story.phase == story.Phase.TITLE, "The complete introduction reaches the title through native playback")
	# Theora may drain queued audio after the final picture.
	check(last_movie_position >= OPENING_SECONDS - 0.30 and last_movie_position < OPENING_SECONDS + 4.0, "Native playback reaches the final frame before the title holds")
	await create_timer(.40).timeout
	check(story.phase == story.Phase.TITLE and not story.player.is_playing() and story.title_plate.visible and story.title_plate.texture != null, "The authored title holds on screen without input")
	click_at_title()
	check(game.guide.overlay == null and game.guide.route_kind == "bone", "The click immediately hands control to the real first camp")
	print("Fresh profile: first rotation ", first_turn_msec, " ms, rotations ", boot.revolutions, ", opening ", intro_msec, " ms")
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
	check(is_instance_valid(boot.loading) and boot.revolutions == 0, "A fast load cannot release control before the first full turn")
	check(root.disable_3d, "The staged valley does not render through the loading coin")
	boot.coin.paused = false
	await wait_for_reveal(boot)
	var game = boot.world.campaign if boot.world != null else null
	check(boot.revolutions == 1 and not is_instance_valid(boot.loading), "The ready camp opens at the end of its first rotation")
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
