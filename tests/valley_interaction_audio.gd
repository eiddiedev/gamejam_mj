extends SceneTree
const TestSupport := preload("res://tests/ValleyTestSupport.gd")
# Exercise the live input handler and capture mixed PCM, including in an exported PCK.
var world
var campaign
var errors := 0

func right_click(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = down
	campaign.handle(event)

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		errors += 1
		push_error(message)

func press(key: Key, shift := false) -> void:
	send_key(key,true,shift)
	send_key(key,false,shift)

func send_key(key: Key, down: bool, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = down
	event.shift_pressed = shift
	root.push_input(event,true)

func stand(pixel: Vector2) -> void:
	world.walker.place_at(pixel)
	world.focus = world.walker.position
	campaign.step(.11)
	world.update_camera(0.)

func check_prompt_fade(field) -> void:
	var hud = campaign.chronicle
	var far := Vector2(460,792)
	var supply: Vector2 = field.manifest.cache[1][0]
	stand(far)
	campaign.present(.3)
	stand(supply)
	var chip: Dictionary = hud.world_chips["object"]
	var panel: Panel = chip.panel
	campaign.present(.06)
	var entering := panel.modulate.a
	check(chip.active and panel.visible and entering > 0. and entering < 1., "Approaching a cache fades in its interaction hint")
	campaign._refresh_hud()
	check(is_equal_approx(panel.modulate.a, entering), "HUD refresh preserves a partially visible hint")
	stand(far)
	campaign.present(.03)
	var leaving := panel.modulate.a
	check(not chip.active and panel.visible and leaving < entering and leaving > 0., "Leaving disables interaction while the hint fades out")
	stand(supply)
	check(is_equal_approx(panel.modulate.a, leaving), "Re-entering keeps the current opacity")
	campaign.present(.04)
	check(panel.modulate.a > leaving and panel.modulate.a < 1., "A quick return reverses the fade")
	campaign.present(.3)
	check(panel.modulate.a == 1., "A nearby hint settles at full opacity")
	stand(field.manifest.sites[1][1])
	campaign.present(.06)
	var other: Panel = hud.world_chips["object"].panel
	check(other != panel and other.modulate.a > 0. and other.modulate.a < 1. and panel.modulate.a > 0. and panel.modulate.a < 1.,
		"Moving directly from a cache to a fixture crossfades their separately anchored hints")
	stand(far)
	campaign.present(.3)
	check(not panel.visible, "A distant hint hides after its fade finishes")

func voice_playing(id: String) -> bool:
	var stream: AudioStream = campaign.audio.resolve_stream(id)
	for player in campaign.audio.cue_pool:
		if player.playing and player.stream == stream:
			return true
	return false

func run() -> void:
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	campaign = world.campaign
	if campaign == null or campaign.encounters.is_empty():
		quit(1)
		return
	world.set_foreground(true)
	if DisplayServer.get_name() == "headless":
		campaign.audio.setup()
	await physics_frame
	await physics_frame
	stand(Vector2(395,825))
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-path="):
			output = arg.trim_prefix("--capture-path=")
	if not output.is_empty() and DisplayServer.get_name() != "headless":
		for i in 6:
			await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(output) == OK,"Saving in-game preview failed")
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	var field = campaign.current
	await check_camp_recovery(field)
	check_prompt_fade(field)
	var mix := AudioEffectCapture.new()
	AudioServer.add_bus_effect(0,mix)
	var effect_index := AudioServer.get_bus_effect_count(0)-1
	campaign.audio.ambience.stream_paused = true
	campaign.field_score.player.stream_paused = true
	stand(field.manifest.cache[1][0])
	await create_timer(.14).timeout
	mix.clear_buffer()
	press(KEY_E)
	check("骨材 +1" in campaign.chronicle.gain_label.text and campaign.chronicle.gain_label.modulate.a > 0., "The collected bone floats above the stockpile")
	check(voice_playing("pickup"),"Picking up bones did not start an audio voice")
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec()-start < 260:
		await process_frame
	var frames := mix.get_buffer(mix.get_frames_available())
	var peak := 0.
	for sample in frames:
		peak = maxf(peak,maxf(absf(sample.x),absf(sample.y)))
	check(peak > .025,"Picking up a real cache produced no audible signal on the master bus")
	stand(field.manifest.cache[0][0])
	press(KEY_E)
	stand(field.manifest.sites[1][1])
	campaign.run.bone = 20
	var bow_cost: int = field.combat.tower_sys.cost("ballista",1,1).y
	press(KEY_E)
	check(campaign.work_site == -1,"Tapping E at a repair point releases the unfinished job")
	var bones: int = campaign.run.bone
	campaign.run.embers = 0
	right_click(true)
	check(voice_playing("hammer"),"Holding the right mouse button starts hammering")
	campaign.step(.95)
	check(campaign.chronicle.work_bar.visible and field.combat.towers[1].level == 0,"Incomplete work must show progress")
	right_click(false)
	campaign.step(2.)
	check(campaign.run.bone == bones and field.combat.towers[1].level == 0,"Cancelled work consumed materials")
	send_key(KEY_E,true)
	right_click(false)
	check(campaign.work_site == 1,"A keyboard hold at the bow survives an unrelated mouse release")
	for i in 149: campaign.step(1./60.)
	check(field.combat.towers[1].level == 0,"Holding less than 2.5 seconds completed an installation")
	campaign.step(.02)
	send_key(KEY_E,false)
	check(voice_playing("wall") and field.combat.towers[1].level == 1 and campaign.run.bone == bones-bow_cost,"Bow completion consumes its advertised bone cost and plays construction audio")
	check(campaign.chronicle.spend_label.text == "骨材 -%d" % bow_cost,"Completing a repair shows the exact bone expense")
	campaign.run.embers = 55
	campaign.run.bone = 0
	stand(field.manifest.sites[2][1])
	right_click(true)
	for i in 151: campaign.step(1./60.)
	right_click(false)
	check(field.combat.towers[2].level == 1 and campaign.run.embers == 42,"Lamp installation should consume only embers")
	var late = campaign.encounters[campaign.Sites.index_of("high_bridge")].combat.tower_sys
	check(late.cost("barricade",2,0).x == 0 and late.cost("barricade",3,0).x > 0 and late.cost("barricade",3,0).y > 0,"Only the final chain gate upgrade needs both materials")
	stand(Vector2(460,792))
	check(not campaign.chronicle.note.visible,"A hint plate remained away from interactions")
	check(not field.lantern_on,"The first camp starts with the lantern off")
	press(KEY_F)
	check(field.lantern_on and voice_playing("burn"),"Lighting the lantern plays its ignition cue")
	field.fire_hp = 64.
	field.oil = 42.
	stand(field.manifest.fire)
	press(KEY_Q)
	press(KEY_Q,true)
	check(field.fire_hp == 64. and field.oil == 42., "Retired fuel bindings do not spend supplies")
	press(KEY_I)
	check(field.fire_hp == 92. and field.oil == 42. and voice_playing("fuel"),"Fuel interaction failed")
	field.fire_hp = 100.
	field.oil = 60.
	var before_fuel: int = campaign.run.embers
	campaign.wood_carried = 1
	press(KEY_I)
	check(campaign.wood_carried == 1 and campaign.run.embers == before_fuel and field.oil == 60., "A full fire refuses wood even when the lamp needs oil")
	field.fire_hp = 70.
	press(KEY_O)
	check(campaign.wood_carried == 0 and field.fire_hp == 70. and field.oil == 93., "Refilling the lamp spends one bundle and leaves the damaged hearth alone")
	check("干柴 -1" in campaign.chronicle.spend_label.text,"Refueling with wood shows the bundle consumed")
	field.fire_hp = 100.
	press(KEY_I)
	check(campaign.run.embers == before_fuel, "A full fire refuses embers")
	press(KEY_O)
	press(KEY_O)
	check(field.oil == 100. and campaign.run.embers == before_fuel - 9, "Oil caps at full and a repeated refill spends nothing")
	field.fire_hp = 99.9
	field.oil = 99.9
	press(KEY_I)
	press(KEY_O)
	check(campaign.run.embers == before_fuel - 9, "A fractional tick of drain still reads full and cannot cost supplies")
	stand(campaign.discoveries.PLACES[0][1])
	press(KEY_G)
	check(is_instance_valid(campaign.discoveries.overlay),"Opening a discovery failed")
	press(KEY_ESCAPE)
	press(KEY_ESCAPE)
	check(is_instance_valid(campaign.settings),"Esc did not open the volume settings")
	if is_instance_valid(campaign.settings):
		check(campaign.manual_page == "preferences","Esc opens settings directly")
		var preferences: Array[Node] = campaign.settings.find_children("*", "CheckButton", true, false)
		check(preferences.any(func(button): return button.text.begins_with("夜间自动攻击")), "Combat preference shares the audio and controls page")
		var sliders = campaign.settings.find_children("*","HSlider",true,false)
		check(sliders.size() == 3,"Three working audio channels required")
		sliders[2].value = 0
		for voice in campaign.audio.cue_pool: voice.stop()
		campaign.audio.play_cue("wood")
		check(not voice_playing("wood") and campaign.run.sfx_volume == 0.,"Effects slider failed to mute")
		sliders[2].value = 100
		press(KEY_ESCAPE)
	check(not campaign.modal_open(),"Closing settings did not return control")
	stand(field.manifest.fire)
	campaign.run.bone = 1
	campaign._set_build_mode(true)
	check(campaign._try_place_ring_slot(0),"The west fence is placed in build mode")
	campaign._set_build_mode(false,true)
	press(KEY_TAB)
	check(not world.in_overview,"Tab does not open the map")
	TestSupport.prepare_complete_ring(campaign.current)
	check(campaign.begin_night(),"Both first-camp works and the hearth allow nightfall")
	for i in 10:
		press(KEY_M)
		check(world.in_overview, "Map opens on the real M binding")
		world.trail_guide.toggle_filter("camps")
		press(KEY_M)
		check(not world.in_overview, "Map closes on the same binding")
		await create_timer(.04).timeout
	press(KEY_SHIFT)
	check(voice_playing("dash"), "A dash immediately after repeated map and filter sounds still gets its own voice")
	for i in 22: field.step_guard(1./60.)
	check(not campaign.audio.last_played_ms.has("dash_land"), "A production dash plays one continuous whoosh")
	press(KEY_J)
	var ribbon_seen := false
	for i in 20:
		field.step_guard(1./60.)
		campaign.lighting.step(1./60.)
		ribbon_seen = ribbon_seen or campaign.lighting.impact.ribbon_view.visible
	check(voice_playing("swish") and ribbon_seen,"A normal swing should produce audible air and a visible blade trail on a miss")
	var shade = field.combat.spawn(field.combat.Enemy.SHADE,0)
	shade.lit = true
	campaign.lighting.figures.sync(.1)
	var rig: Dictionary = campaign.lighting.figures.actors[shade]
	check(rig.material.albedo_color.a > 0. and rig.material.albedo_color.a < .9,"A newly lit shade should fade in")
	shade.lit = false
	campaign.lighting.figures.sync(.4)
	check(not rig.root.visible,"A shade should disappear when the light is gone")
	var tower = field.combat.towers[1]
	tower.install("ballista",1,87.)
	var foe = field.combat.spawn(0,0)
	foe.position = tower.position + Vector2.RIGHT * 21.
	field.player = foe.position
	field.lantern_on = true
	field.aim = Vector2.RIGHT
	field.refresh_lights()
	check(field.combat.tower_sys.fire_ballista(tower,field.combat.enemies) and voice_playing("bowstring"),"A real ballista shot should release its string")
	await check_sword_and_mix(field, mix)
	var trail = world.trail_guide
	var saved_open: Array[int] = trail.unlocked.duplicate()
	var saved_hist: Array[int] = trail.explored.duplicate()
	var saved_hard: Array[int] = trail.challenges.duplicate()
	var saved_ground: Array[int] = trail.open_ground.duplicate()
	var next_open: Array[int] = [0, 1]
	trail.set_camp_access(next_open, saved_hist, saved_hard, saved_ground, true)
	check(voice_playing("map_reveal"), "Unlocking a new map region starts the map_reveal audio voice")
	trail.set_camp_access(saved_open, saved_hist, saved_hard, saved_ground, false)
	AudioServer.remove_bus_effect(0,effect_index)
	print("Interaction checks: ",errors," errors; audio driver ",AudioServer.get_driver_name(),", pickup peak ",linear_to_db(peak)," dBFS")
	campaign.audio.stop_all()
	world.queue_free()
	await process_frame
	# Let the mixer release stopped streams before tearing the AudioServer down.
	var settle := Time.get_ticks_msec()
	while Time.get_ticks_msec()-settle < 300:
		await process_frame
	quit(1 if errors else 0)

func check_sword_and_mix(field, mix: AudioEffectCapture) -> void:
	field.combat.clear_enemies()
	stand(field.manifest.fire)
	field.player = field.field_point(world.walker.global_position)
	field.aim = Vector2.RIGHT
	var actor = field.combat.player_sys
	actor.reset_cooldowns()
	# The untrained sword can finish two enemies with its third light strike.
	actor.combo = 2
	actor.combo_left = 1.
	for lateral in [-6, 6]:
		var foe = field.combat.spawn(0, 0)
		foe.position = field.player + Vector2(25, lateral)
		foe.health = 1.0
		foe.speed = 0.0
	var pointer := Vector2(500, 400)
	world.update_camera(0.0)
	var reference: Vector3 = world.guide_camera.project_ray_origin(pointer)
	press(KEY_J)
	for i in 16:
		field.step_guard(1.0 / 60.0)
		if actor.hit_pause > 0.0:
			break
	var impact = campaign.lighting.impact
	check(impact.cut_kills == 2 and impact.cut_weight > 0.0, "A sweep groups both deaths with its contacts")
	check(voice_playing("kill") and voice_playing("bone"), "Death tail and material impact start together")
	world.update_camera(0.0)
	check(world.camera.global_position.distance_to(world.guide_camera.global_position) > .005, "World camera receives the kill impulse")
	check(world.guide_camera.project_ray_origin(pointer).is_equal_approx(reference), "Impact leaves the aim projection stable")
	var audio = campaign.audio
	for player in audio.cue_pool: player.stop()
	audio.last_played_ms.clear()
	for clip in ["level_up", "skill_confirm", "charge_ready", "kill", "dash", "elite_kill"]:
		audio.play_cue(clip)
	audio.play_cue("ring_contact")
	check(voice_playing("skill_confirm") and voice_playing("level_up") and not voice_playing("ring_contact"),
		"Ring chatter cannot evict a mix full of player and reward voices")
	var anchor: Vector3 = field.floor_at(field.player)
	var pixel_shift: float = world.camera.unproject_position(anchor).distance_to(world.guide_camera.unproject_position(anchor))
	check(pixel_shift >= 4., "The first camp double kill visibly displaces a world anchor")
	impact.step(.17)
	check(impact.kill_left == 0., "The kill accent settles within its short envelope")
	impact.clear_impulse()
	for area_elite in [false, true]:
		field.elite = area_elite
		var ordinary = field.combat.spawn(0, 0)
		ordinary.position = field.player + Vector2(22, 0)
		field.combat.damage_enemy(ordinary, 9999., true, true)
		check(impact.camera_offset().is_zero_approx(), "Automatic ordinary kills leave the camera steady, including at elite camps")
	field.elite = false
	var champion = field.combat.spawn(field.combat.Enemy.HERALD, 0)
	champion.position = field.player + Vector2(48, 0)
	field.combat.damage_enemy(champion, 9999., true, true)
	check(impact.kill_left > 0., "An automatic boss kill still gets its single accent")
	impact.shake_enabled = false
	check(impact.camera_offset().is_zero_approx(), "Shake can be disabled for the horde comparison")
	impact.shake_enabled = true
	impact.clear_impulse()
	impact.weapon_touch(Vector2.RIGHT, 6.)
	impact.step(.04)
	var remaining: float = impact.kill_left
	impact.weapon_touch(Vector2.DOWN, 9.)
	impact.weapon_touch(Vector2.LEFT, 4.)
	check(impact.kill_left == remaining and impact.kill_kick.is_equal_approx(Vector2.UP * 9.),
		"Only the strongest overlapping weapon contact drives the existing camera envelope")
	impact.step(.18)
	impact.weapon_touch(Vector2.RIGHT, 7.)
	check(impact.kill_left == 0., "Repeated contacts leave a quiet interval after the first kick")
	impact.clear_impulse()
	var fracture_at: Vector2 = field.player + Vector2.RIGHT * 20.
	for i in 2: impact.fracture_touch(fracture_at, 0)
	check(impact.kill_left == 0., "Two isolated fragments are quiet")
	impact.fracture_touch(fracture_at, 0)
	check(impact.kill_left > 0., "Three simultaneous shatters accent the group")
	impact.clear_impulse()
	impact.fracture_touch(fracture_at, 3)
	check(impact.kill_left > 0., "Newly igniting a cluster gives a single contact beat")
	impact.clear_impulse()
	for player in audio.cue_pool: player.stop()
	await create_timer(.12).timeout
	for clip in ["ring_contact", "dash", "dash_alt", "skill_confirm", "charge_ready", "kill", "elite_kill", "map_open", "map_close", "map_filter", "map_travel", "page_turn", "ui_back", "ui_confirm", "jaw_strike", "simmer", "jar_burst"]:
		mix.clear_buffer()
		audio.play_cue(clip)
		var launched := voice_playing(clip)
		var peak := 0.
		var deadline := Time.get_ticks_msec()+400
		while peak < .02 and Time.get_ticks_msec() < deadline:
			await process_frame
			if mix.get_frames_available() > 0:
				for frame in mix.get_buffer(mix.get_frames_available()):
					peak = maxf(peak, frame.abs().x)
		check(launched and peak > .02, "Audible dedicated feedback for %s" % clip)
		for player in audio.cue_pool: player.stop()
		await create_timer(.06).timeout

func check_camp_recovery(field) -> void:
	var hud = campaign.chronicle
	var actor: PlayerCombat = field.combat.player_sys
	var start_position: Vector2 = field.player
	hud._refresh_health(field)
	actor.player_hp = actor.player_hp_max - 24.
	hud._refresh_health(field)
	check(hud.damage_band.visible and is_equal_approx(hud.damage_band.size.x, hud.health.size.x * 24. / actor.player_hp_max),"Only the lost health segment flashes white")
	await create_timer(.55).timeout
	check(not hud.damage_band.visible,"The white damage segment drains away")
	var wounded := actor.player_hp
	for night: bool in [false,true]:
		field.night = night
		field.player = field.fire_point + Vector2.RIGHT * (actor.CAMP_HEAL_RADIUS + 10.)
		actor.tick(.25,[])
		check(actor.player_hp == wounded,"Being outside camp does not regenerate health")
		field.player = field.fire_point + Vector2.RIGHT * (actor.CAMP_HEAL_RADIUS - 10.)
		actor.tick(.5,[])
		check(is_equal_approx(actor.player_hp, wounded + .5 * actor.CAMP_HEAL_PER_SECOND),"Standing near the fire heals slowly by day and night")
		hud._refresh_health(field)
		check(hud.healing.visible and hud.healing.text == "营火回血" and hud.health.get_theme_stylebox("fill").bg_color == hud.HEAL_COLOR,"Camp recovery turns the health bar green")
		wounded = actor.player_hp
	field.night = false
	actor.player_hp = actor.player_hp_max
	field.player = start_position
	hud._refresh_health(field)
