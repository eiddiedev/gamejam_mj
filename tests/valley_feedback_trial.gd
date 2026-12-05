extends SceneTree
const TRIAL := "res://tools/valley/feedback_trial.gd"
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		errors += 1

func snapshot(trial) -> Array:
	var c = trial.world.campaign
	var rows: Array = [c.legacy.seed_value, c.legacy.levels.duplicate(), c.legacy.lesson_offers(),
		c.current.player, trial.world.camera.transform, c.current.watch_length]
	for foe in c.current.combat.enemies:
		rows.append([foe.kind, foe.position, foe.health, foe.waypoint, foe.receipt])
	return rows

func sample_key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	root.push_input(e,true)
	e = e.duplicate()
	e.pressed = false
	root.push_input(e,true)

func voice_has(audio, clip: String) -> bool:
	var stream = audio.resolve_stream(clip)
	for voice: AudioStreamPlayer in audio.cue_pool:
		if voice.stream == stream and voice.playing: return true
	return false

func check_blind_dash(trial) -> void:
	var w = trial.world
	var c = w.campaign
	var f = c.current
	var audio = c.audio
	if audio.cue_pool.is_empty(): audio.setup()
	var a_primary: bool = trial.sample_a_primary
	check(trial.mode_button.text.ends_with("A") and trial.reveal_button.visible and trial.reveal_button.text == "揭晓样音","The shield case starts with an anonymous sample")
	check(not Engine.get_meta("vigil_original_feedback"),"Both samples use identical production movement and presentation")
	for pass_index in 2:
		for voice in audio.cue_pool: voice.stop()
		var expected := "dash" if (pass_index == 0) == a_primary else "dash_alt"
		for direction: Vector2 in [Vector2.DOWN,Vector2.UP,Vector2.LEFT,Vector2.RIGHT]:
			if f.preview_watcher_motion(f.player,direction*112.,12.).distance_to(f.player) > 8.:
				f.aim = direction
				break
		sample_key(KEY_SHIFT)
		check(f.combat.player_sys.dash_travel > 0. and voice_has(audio,expected), "Real Shift plays the selected takeoff " + expected)
		var state := snapshot(trial)
		sample_key(KEY_F8)
		check(trial.world == w and snapshot(trial) == state and not trial.loading,"F8 changes sample without restarting or moving the fight")
		f.combat.player_sys.advance_dash(.15)
		check(not audio.last_played_ms.has("dash_land"), "Landing must not add a second sound to either take")
		f.combat.player_sys.tick(2.,f.combat.enemies)
	trial.reveal_button.pressed.emit()
	var answer := "A 正式版 · B 对照版" if a_primary else "A 对照版 · B 正式版"
	check(trial.revealed and trial.reveal_button.text == answer,"The answer matches the heard assignment")
	sample_key(KEY_F6)
	await trial.restarted
	check(trial.sample_a_primary == a_primary and trial.reveal_button.text == answer,"Restart preserves sample identities and the revealed answer")

func play_reward_case(trial) -> void:
	trial.original = false
	trial.scenario = 3
	trial.start_trial()
	var world = trial.world
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	var c = world.campaign
	c.step(1./60.)
	for pick in 2:
		if c.training == null:
			check(false, "Reward rehearsal reaches draft %d" % (pick + 1))
			return
		while c.training.presenting:
			await process_frame
		check("bolt" in c.training.cards, "The opening draft offers the portable crossbow and its next rank")
		var bolt := c.training.cards.get("bolt") as Button
		if bolt:
			check(bolt.get_node("Effect").text.contains("1.65") and bolt.accessibility_name.contains("随身重弩"),
				"The portable crossbow card states its name and automatic firing cadence")
			var effect := bolt.get_node("Effect") as Label
			var offered_effect: String = preload("res://scripts/valley/VigilLessons.gd").choice_effect("bolt", pick + 1)
			check(effect.text.ends_with(offered_effect) and bolt.get_node("Rank").text == "第 %d 级" % (pick + 1),
				"The crossbow shows the effect and rank of this pick")
			check(bolt.get_node_or_null("BoltLv6") == null and effect.get_line_count() <= 2,
				"The crossbow uses the compact offer layout")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_1
		key.keycode = KEY_1
		key.pressed = true
		root.push_input(key, true)
		key = key.duplicate()
		key.pressed = false
		root.push_input(key, true)
		await create_timer(.30).timeout
		if pick == 0:
			check(c.training == null and c.legacy.pending == 1, "Bank the next choice and return control to combat")
			c.current.night_age = c.current.next_training_at - .1
			c.step(1./60.)
			check(c.training == null, "A banked draft waits for active combat time")
			c.current.night_age = c.current.next_training_at
			c.step(1./60.)
	check(c.training == null and c.legacy.learned == 2, "Both selections finish and give back control")
	c._refresh_hud()
	var skill := c.chronicle.skills.get_node_or_null("bolt") as Panel
	check(c.chronicle.skills.visible and skill != null and skill.tooltip_text == "随身重弩 · Lv.2"
		and skill.get_child(0).rank == 2 and skill.get_child(1).text == "2",
		"The battle HUD keeps the portable crossbow icon and its latest rank beside experience")
	var swing := InputEventKey.new()
	swing.physical_keycode = KEY_J
	swing.pressed = true
	c.handle(swing)
	swing.pressed = false
	c.handle(swing)
	check(c.current.combat.player_sys.strike_clock >= 0., "First combat input after the second stamp starts a swing")
	var watch_frames := ceili((c.current.watch_length + c.current.combat.Enemy.DAWN_BURN_SECONDS) * 60.0) + 2
	for frame in watch_frames:
		if c.retreat_left > 0.0:
			break
		c.step(1./60.)
	c.step(c.RETREAT_SECONDS)
	await process_frame
	if c.forge == null:
		check(false, "The short playable night reaches the forge")
		return
	check(c.forge.forging and c.forge.stone_buttons.is_empty(), "First stone runs automatically")
	# Let the inscription finish before acknowledging the full-screen explanation.
	await create_timer(3.55).timeout
	check(c.forge.ceremony.get_node("InscriptionCaption").text == "剑", "Old word is explained before the stone breaks")
	await create_timer(c.forge.Inscription.IMPACT+.05).timeout
	check(c.forge.ceremony.get_node("InscriptionCaption").text == "立下了誓言", "The new word has a Chinese meaning at impact")
	await create_timer(c.forge.Inscription.FINISH-c.forge.Inscription.IMPACT+2.2).timeout
	check(is_instance_valid(c.forge) and c.forge.reading_id == "SWORE", "The finished inscription waits for the player to read its effect")
	var read := InputEventMouseButton.new()
	read.button_index = MOUSE_BUTTON_LEFT
	read.pressed = true
	root.push_input(read,true)
	read.pressed = false
	root.push_input(read,true)
	check(c.forge == null and c.run.oaths.count("SWORE") == 1 and c.dawn_left>0. and not c.next_camp, "Inscription commits once and returns to the brightening valley")
	c.step(c.DAWN_SECONDS)
	check(c.next_camp and c.active == 1 and not c.works[1].opened and not c.current.night, "Dawn starts the trip to the next unlit fire")

func check_northern_horde() -> void:
	var original_profile := OS.get_environment("NIGHTWATCH_PROFILE")
	var trial = load("res://tools/valley/horde_trial.gd").new()
	root.add_child(trial)
	var field = trial.world.campaign.current
	check(paused and field.night and field.combat.count_enemies() == 48, "Northern trial waits with all 48 enemies staged")
	check(field.ring_count() == 6 and field.primary.spark_count() == 4, "Showcase has six rings and four shoulder flints")
	var first: Vector2 = field.combat.enemies[0].position
	var staged := snapshot(trial)
	for i in 10: await physics_frame
	check(field.staged_pursuits.size() == 48, "The paused formation prepares a route for every foe")
	check(field.night_age == 0. and snapshot(trial) == staged, "Preparing the formation preserves the clock, health, routes and positions")
	var foe = field.combat.enemies[0]
	var goal: Vector2 = field.player
	for target: Vector2 in [goal, goal + Vector2(30., 0.)]:
		check(field.find_motion_path(first, target, foe.radius) == field.navigation.path(first, target, foe.radius), "Prepared and live pursuit paths agree")
	sample_key(KEY_ENTER)
	check(not paused, "Enter releases the prepared encounter")
	for i in 15: field.combat.enemies[i].removed = true
	trial.world.set_foreground(true)
	trial._physics_process(4.)
	check(field.combat.count_enemies() == 41, "Four seconds adds eight replacements, bounded at 48")
	trial.shake_button.button_pressed = false
	trial.preset = 10
	trial.start_trial()
	field = trial.world.campaign.current
	check(trial.world.campaign.legacy.levels.keys() == trial.LOADOUTS[10], "Each restart equips only the chosen five-slot build")
	check(field.combat.enemies[0].position.is_equal_approx(first) and field.combat.count_enemies() == 48, "Same formation after switching builds")
	check(not trial.world.campaign.lighting.impact.shake_enabled, "Shake preference survives restart")
	var path: String = trial.profile
	trial.engage()
	trial.free()
	check(OS.get_environment("NIGHTWATCH_PROFILE") == original_profile and not FileAccess.file_exists(path), "Horde profile is isolated and removed on exit")

func run() -> void:
	var previous := OS.get_environment("NIGHTWATCH_PROFILE")
	var trial = load(TRIAL).new()
	root.add_child(trial)
	var path: String = trial.profile
	check(path != previous and FileAccess.file_exists(path), "Isolated profile is available")
	for scenario in 4:
		trial.scenario = scenario
		trial.start_trial()
		var state := snapshot(trial)
		var c = trial.world.campaign
		check(c.current.night and c.current.combat.enemies.size() == [3,1,18,1][scenario], "Production watch and case fixture %d" % scenario)
		if scenario == 0:
			for foe in c.current.combat.enemies.duplicate():
				c.current.combat.damage_enemy(foe, 500., false, true)
			check(c.legacy.pending == 0 and c.legacy.xp == 15, "Three outer-ring kills each bank five XP without interrupting combat")
		if scenario == 2:
			check(c.current.ring_count() == 2 and c.current.combat.towers[1].level == 1, "Crowd fights against the late rings and ballista")
		if scenario == 3:
			check(c.legacy.pending == 2 and c.forced_oath() == "SWORE", "Two selections lead to the canonical first forge")
		if scenario == 1:
			await check_blind_dash(trial)
		else:
			check(not trial.reveal_button.visible and c.audio.dash_sample_override.is_empty(),"Blind sample is confined to the shield case")
			var original: bool = trial.original
			trial.command(KEY_F3)
			await trial.restarted
			check(trial.original != original and not trial.loading, "Switching feedback restarts case")
		check(snapshot(trial) == state, "Original and polished cases have identical fixtures")

	await process_frame
	await play_reward_case(trial)
	trial.free()
	check(OS.get_environment("NIGHTWATCH_PROFILE") == previous and not FileAccess.file_exists(path), "Exit restores the previous profile and removes the trial save")
	await check_northern_horde()
	# The dummy mixer runs on wall time even when --fixed-fps simulates minutes in seconds.
	var mixer_settled_at := Time.get_ticks_msec() + 300
	while Time.get_ticks_msec() < mixer_settled_at:
		await process_frame
		OS.delay_msec(8)
	print("Feedback A/B trial: %d errors" % errors)
	quit(1 if errors else 0)
