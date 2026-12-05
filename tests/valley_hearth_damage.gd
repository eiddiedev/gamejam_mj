extends SceneTree

const Enemy := preload("res://scripts/entities/EnemyController.gd")
var failures := 0
var hit_count := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func count_hit(_remaining: float) -> void:
	hit_count += 1

func run() -> void:
	var profile := OS.get_cache_dir().path_join("hearth-damage-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	await physics_frame
	var campaign = world.campaign
	campaign.guide.enabled = false
	campaign.run.relics.append("嗜血断刃")
	for field in campaign.encounters:
		field.hearth_damaged.connect(count_hit)
		field.begin_guard(1)
		field.spawner.schedule.clear()
		field.fire_hp = 2.0
		field.step_guard(1.0)
		check(is_equal_approx(field.fire_hp, 2.0 - field.CAMP_FIRE_BURN[field.manifest.id]),
			"%s loses fire at its normal watch rate" % field.manifest.id)
		field.step_guard(2.0)
		check(field.ended and not field.night and field.fire_hp == 0.0,
			"%s falls when passive fire burn reaches zero" % field.manifest.id)
	check(hit_count == 0, "A quiet watch must produce zero attack warnings")

	var field = campaign.current
	field.fire_hp = 100.0
	world.walker.figure.pickup_left = 0.0
	campaign.discoveries.accept(5, "relic")
	check(field.fire_hp == 80.0 and hit_count == 0, "The agreed relic price must not trigger the attack alarm")
	check(world.walker.figure.pickup_left > 0.0, "Taking a physical discovery reward gives the watcher a short reach animation")
	check(campaign.notice_key == "quest/discovery/5" or campaign.notice_queue.any(func(item): return item.key == "quest/discovery/5"), "A completed discovery supersedes its own investigation notice")
	field.begin_guard(1)
	field.fire_hp = 100.0
	campaign._clear_announcements()
	campaign.notice("东侧来敌", "守住入口", "", 2, "wave")
	campaign.run.relics.erase("嗜血断刃")
	var audio = campaign.audio
	if audio.cue_pool.is_empty():
		audio.setup()
	var stream: AudioStream = audio.resolve_stream("hearth_hit")
	check(stream != null and stream.get_length() > 0.05 and stream.get_length() < 0.35,
		"The defensive alarm must resolve to a short clip")
	var system = field.combat.enemy_sys
	var crawler = field.combat.spawn(Enemy.CRAWLER, 0)
	crawler.position = field.fire_point + Vector2.RIGHT * 100.0
	system.prepare_enemy_attack(crawler, Enemy.TARGET_FIRE, field.fire_point)
	system.update_enemy_attack(crawler, 1.0)
	check(hit_count == 0 and field.fire_hp == 100.0, "An attack outside contact range must miss silently")
	audio.ambience.stream_paused = true
	for voice in audio.cue_pool: voice.stop()
	var capture := AudioEffectCapture.new()
	AudioServer.add_bus_effect(0, capture)
	var effect_index := AudioServer.get_bus_effect_count(0) - 1
	await create_timer(0.12).timeout
	capture.clear_buffer()
	crawler.attack_pose = 0.0
	crawler.position = field.fire_point + Vector2.RIGHT * 10.0
	system.prepare_enemy_attack(crawler, Enemy.TARGET_FIRE, field.fire_point)
	system.update_enemy_attack(crawler, 1.0)
	check(hit_count == 1 and field.fire_hp == 100.0 - crawler.power,
		"A landed ground attack must take exactly its power from the hearth")
	check(campaign.chronicle.bulletin.visible and campaign.chronicle.headline.text == "篝火受击"
			and campaign.chronicle.dispatch.text.contains("%d/100" % ceili(field.fire_hp)),
		"The first hit must replace the top bulletin immediately and show remaining fire")
	check(audio.cue_pool.any(func(voice): return voice.playing and voice.stream == stream),
		"The first hit must immediately start the hearth sound")
	var peak := 0.0
	var deadline := Time.get_ticks_msec() + 500
	while peak < 0.05 and Time.get_ticks_msec() < deadline:
		await process_frame
		var available := capture.get_frames_available()
		if available == 0: continue
		for sample in capture.get_buffer(available):
			peak = maxf(peak, sample.abs().x)
	check(peak >= 0.05, "An actual hearth hit must produce an audible signal on the master bus")
	AudioServer.remove_bus_effect(0, effect_index)
	campaign.run.relics.append("嗜血断刃")
	field.lantern_on = false
	var previous_fire: float = field.fire_hp
	var moth = field.combat.spawn(Enemy.MOTH, 0)
	moth.position = field.fire_point
	system.move_moth(moth, 1.0, 0.1)
	check(hit_count == 2 and field.fire_hp == previous_fire - 15 * 1.25,
		"The fire moth's collision must use the same damage event and the relic cost")
	field.hurt_fire(20.0, true)
	field.hurt_fire(20.0, true)
	field.hurt_fire(0.0, true)
	check(hit_count == 4 and campaign.chronicle.headline.text.contains("即将熄灭")
			and campaign.chronicle.dispatch.text.contains("%d/100" % ceili(field.fire_hp)),
		"Grouped hits refresh the live total and change the warning at low fire")
	check(campaign.notice_queue.any(func(item): return item.key == "wave")
			and not campaign.notice_queue.any(func(item): return item.key == "hearth_hit" or item.title.contains("撞上篝火"))
			and campaign.notice_left <= 2.0, "Rapid hits keep a single short warning and preserve wave instructions")
	check(audio.cue_pool.filter(func(voice): return voice.playing and voice.stream == stream).size() == 1,
		"A group hitting together plays only one warning sound")
	field.heal_fire(90.0)
	field.watcher_fell()
	check(field.rescued and hit_count == 4 and field.fire_hp == 75.0,
		"The explicit rescue cost must not sound like a monster attacking the hearth")
	var hud = campaign.chronicle
	campaign.failed = false
	hud.visible = true
	world.focus = field.floor_at(Vector2.ZERO, 0.0)
	world.update_camera(1.0)
	campaign._sync_campfire_overhead(0.05)
	check(hud.campfire_plate.visible and is_equal_approx(hud.campfire_bar.value, 75.0)
			and hud.campfire_value.text == "75 / 100" and not hud.campfire_alert.visible,
		"Overhead campfire bar shows live fire health during night")
	campaign._clear_announcements()
	field.fire_hp = 38.
	campaign.notice("营火火势危急", "请回营火旁按 I 添火。", "", 3, "low_fire")
	var reading_time: float = campaign.notice_left
	field.fire_hp = 31.6
	campaign._sync_campfire_overhead(.016)
	check(hud.dispatch.text.contains("32/100") and hud.fire_emergency_label.text.contains("32%")
			and hud.campfire_value.text == "32 / 100" and campaign.notice_left == reading_time,
		"Passive burn refreshes all visible fire totals together without restarting the bulletin")
	field.fire_hp = 19.
	campaign._sync_campfire_overhead(.016)
	check(hud.headline.text.contains("即将熄灭") and hud.dispatch.text.contains("19/100"),
		"A visible warning escalates as the hearth reaches critical fire")
	campaign.notice("测试优先提示", "", "", 6, "test_priority")
	campaign.notice("营火火势危急", "", "", 3, "low_fire")
	field.fire_hp = 29.6
	campaign._display_notice(campaign.notice_queue.pop_front())
	check(hud.dispatch.text.contains("30/100"), "A queued warning opens with current fire")
	campaign.notice("测试优先提示", "", "", 6, "test_priority")
	field.heal_fire(55.)
	var pending: Dictionary = campaign.notice_queue.pop_back()
	campaign.notice_left = 0.
	campaign._display_notice(pending)
	campaign._sync_campfire_overhead(.016)
	check(campaign.notice_left == 0. and not hud.fire_emergency_banner.visible,
		"Refueling clears the emergency and discards a queued low-fire warning")
	campaign._clear_announcements()
	field.fire_hp = 37.
	campaign.notice("营火火势危急", "", "", 3, "low_fire")
	field.heal_fire(55.)
	campaign._sync_campfire_overhead(.016)
	check(not hud.bulletin.visible, "Refueling also dismisses a warning already on screen")
	field.fire_hp = 35.0
	campaign._sync_campfire_overhead(0.05)
	var low_accent_a: Color = hud._campfire_style.accent
	campaign._sync_campfire_overhead(0.25)
	var low_accent_b: Color = hud._campfire_style.accent
	check(hud.campfire_plate.visible and hud.campfire_alert.visible
			and hud.campfire_alert.text.contains("火势偏低") and low_accent_a != low_accent_b,
		"Low fire shows the refuel prompt and pulses the overhead bar")
	field.fire_hp = 18.0
	campaign._sync_campfire_overhead(0.10)
	check(hud.campfire_alert.visible and hud.campfire_alert.text.contains("即将熄灭"),
		"Critical fire switches the overhead alert to urgent extinguish warning")
	var far_behind: Vector3 = world.guide_camera.global_position + world.guide_camera.global_basis.z * 30.0
	hud.sync_campfire_overhead(world.guide_camera, far_behind, 18.0, true, true, 0.05, field.get_instance_id())
	check(hud.campfire_plate.visible and hud.campfire_title.text != "营火",
		"Off-screen critical fire stays clamped to the viewport edge with a direction arrow")
	hud.sync_campfire_overhead(world.guide_camera, far_behind, 80.0, true, true, 0.05, field.get_instance_id())
	check(not hud.campfire_plate.visible,
		"Off-screen healthy fire hides cleanly")
	field.fire_hp = 75.0
	field.night_age += 0.5
	audio.last_played_ms.erase("hearth_hit")
	field.hurt_fire(400.0, true)
	check(hit_count == 5 and audio.last_played_ms.has("hearth_hit")
			and campaign.chronicle.headline.text == "营火失守" and campaign.notice_queue.is_empty(),
		"The final blow must clear previous alerts and report the loss immediately")
	campaign._sync_campfire_overhead(0.05)
	check(not hud.campfire_plate.visible, "Overhead campfire bar hides once the watch fails")
	field.hurt_fire(20.0, true)
	check(hit_count == 5, "No hit can be announced after that watch ends")
	print("Hearth damage feedback: ", campaign.encounters.size(), " quiet watches, ", failures, " errors, alarm peak ", linear_to_db(peak), " dBFS")
	audio.stop_all()
	stream = null
	world.free()
	# The audio mixer releases stopped voices in wall time, even in a fixed-FPS run.
	var settle_until := Time.get_ticks_msec() + 350
	while Time.get_ticks_msec() < settle_until:
		await process_frame
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	quit(1 if failures else 0)
