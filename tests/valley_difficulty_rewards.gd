extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var previous_hp := 0.0
	var previous_hit := 0.0
	var rewards_by_camp := {}
	for tier in 3:
		var profile := OS.get_cache_dir().path_join("difficulty-%d-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec(), tier])
		OS.set_environment("NIGHTWATCH_PROFILE", profile)
		var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
		root.add_child(world)
		if not world.startup_ready: await world.startup_prepared
		world.set_process(false)
		world.set_physics_process(false)
		var camp = world.campaign
		camp.select_site(camp.Sites.index_of("wreck"))
		var field = camp.current
		check(camp.request_difficulty(tier), "Daytime difficulty selection")
		check(camp.forced_oath() == camp.Sites.oath_for(camp.active), "First clear keeps the camp oath")
		camp.legacy.seed_value = 73
		field.begin_guard(1)
		var wave_size: int = field.spawner.schedule.size()
		check(wave_size > 0, "The selected difficulty builds a wave schedule")
		var lane: int = field.spawner.schedule[0][2]
		if not field.scheduled_spawn(field.combat.Enemy.CRAWLER, lane):
			push_error("Test crawler could not enter camp")
			quit(1)
			return
		var foe = field.combat.enemies.back()
		var hp: float = foe.max_health
		field.fire_hp = 100.0
		foe.position = field.fire_point + Vector2.RIGHT * 10.0
		field.combat.enemy_sys.prepare_enemy_attack(foe, field.combat.Enemy.TARGET_FIRE, field.fire_point)
		field.combat.enemy_sys.update_enemy_attack(foe, 1.0)
		var hearth_hit: float = 100.0 - field.fire_hp
		check(hp > previous_hp and hearth_hit > previous_hit, "Each tier increases enemy health and actual hearth damage")
		previous_hp = hp
		previous_hit = hearth_hit
		print("Tier %d: %d scheduled, crawler HP %.2f, hearth hit %.2f" % [tier, wave_size, hp, hearth_hit])
		for camp_index in camp.Sites.CAMPS.size():
			camp.select_site(camp_index)
			await process_frame
			field = camp.current
			var camp_id: String = field.manifest.id
			var before := Vector2i(camp.run.embers, camp.run.bone)
			field.fire_hp = 60.0
			# The settlement formula only needs a successfully closed watch.  Set the
			# terminal field state directly so elite camps do not require a simulated
			# boss kill in this reward-focused test.
			field.ended = true
			field.night = false
			camp._reward_night(field)
			var after := Vector2i(camp.run.embers, camp.run.bone)
			var payout := after - before
			if not rewards_by_camp.has(camp_id):
				rewards_by_camp[camp_id] = []
			var rewards: Array = rewards_by_camp[camp_id]
			if not rewards.is_empty():
				var previous: Vector2i = rewards.back()
				check(payout.x > previous.x and payout.y > previous.y, "%s tier %d supplies strictly exceed tier %d: %s > %s" % [camp_id, tier, tier - 1, payout, previous])
			rewards.append(payout)
			rewards_by_camp[camp_id] = rewards
			if camp_id == "wood_outpost":
				var hud = camp.chronicle
				check(hud.headline.text == "结伴幻想生物「烛影小灵」", "The headline names the new companion")
				check(not hud.dispatch.text.contains("余烬") and not hud.dispatch.text.contains("骨材") and hud.dispatch.text.count("获得皮肤") == 1, "Skin names are grouped and supplies stay in the resource feed")
				for skin in ["樱粉灯霞", "紫藤星雾", "薄荷萤露", "蜜糖南瓜灯"]:
					check(hud.dispatch.text.contains(skin), "The companion reward names " + skin)
				check(hud.dispatch.text.contains("获得隐藏叙事") and hud.outfit_hint.visible and hud.outfit_hint.get_theme_color("font_color") != hud.dispatch.get_theme_color("font_color"), "Lore and the colored wardrobe shortcut are visible")
				camp.notice("拾取完成", "", "", 0)
				check(not hud.outfit_hint.visible, "A newer notice clears the wardrobe shortcut")
			if camp_id == "wreck":
				check(camp.cleared_sites.has("wreck") and camp.legacy.has_special_material("father_log_wreck"), "Every difficulty preserves first-clear story")
				check(camp.legacy.has_special_material("second_watch_note") == (tier > 0), "Hard-mode side story threshold")
				check(camp.legacy.has_special_material("frost_gold") == (tier == 2), "Extreme-specific collection reward")
				if tier > 0:
					check("难度加成" in camp.rewarded[camp.night_key()].summary, "Difficulty bonus is listed in the settlement")
					check(not camp.legacy.grant_special_material("second_watch_note"), "A collected page is unique")
			if camp.current == field:
				camp._grant_night_supplies(field)
				check(Vector2i(camp.run.embers, camp.run.bone) == after, "A settled watch cannot pay supplies twice")
			print("Tier %d %s settled %s" % [tier, camp_id, payout])
		world.queue_free()
		await process_frame
		if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	for camp_id: String in rewards_by_camp:
		var payouts: Array = rewards_by_camp[camp_id]
		check(payouts.size() == 3, "%s has payouts for every difficulty tier" % camp_id)
	print("Difficulty settlement failures: ", failures)
	quit(int(failures != 0))
