extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var profile := OS.get_cache_dir().path_join("ring-ready-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready: await world.startup_prepared
	world.set_process(false)
	world.set_physics_process(false)
	var c = world.campaign
	c.chapter = c.Sites.MAIN_COUNT - 1
	c.legacy.journal["fire"] = true
	c.run.gain_materials(5000, 5000)
	for index in c.Sites.CAMPS.size():
		c.select_site(index)
		var f = c.current
		world.walker.place_at_world(c.safe_camp_stand(f))
		f.player = f.field_point(world.walker.global_position)
		for slot_index in f.ring_slot_indices:
			f.combat.towers[slot_index].level = 0
			f.combat.towers[slot_index].health = 0.
		c._refresh_hud()
		var chip: Dictionary = c.chronicle.world_chips.hearth_night
		check(not chip.active and not c.begin_night() and c.notice_title == "请先建造围栏", "%s blocks an empty perimeter" % f.manifest.title)
		c._set_build_mode(true, true)
		for slot_index in f.ring_slot_indices:
			if slot_index == f.ring_slot_indices.back(): break
			check(c._try_place_ring_slot(slot_index), "Can build a perimeter segment at " + str(f.manifest.title))
		c._set_build_mode(false, true)
		c._refresh_hud()
		check(not chip.active and not c.begin_night() and c.notice_body.contains("还差 1 段"), "One missing segment still blocks night")
		c._set_build_mode(true, true)
		check(c._try_place_ring_slot(f.ring_slot_indices.back()), "Can finish the last segment")
		c._set_build_mode(false, true)
		var last = f.combat.towers[f.ring_slot_indices.back()]
		last.health = 0.
		check(not c.begin_night(), "A destroyed segment needs repair")
		c._set_build_mode(true, true)
		check(c._try_place_ring_slot(f.ring_slot_indices.back()), "Can repair the destroyed segment")
		c._set_build_mode(false, true)
		c._refresh_hud()
		check(chip.active and c.begin_night() and f.night, "%s permits nightfall with a complete perimeter" % f.manifest.title)
		f.player = Vector2.ZERO
		c._refresh_hud()
		check(c.chronicle.world_chips.hearth_fuel.active, "Fuel controls appear at night")
		if index == 0:
			check_final_wave(c, f)
		f.night = false
		f.oil = 52.
		f.fire_hp = 45.
		c._refresh_hud()
		check(not c.chronicle.world_chips.hearth_fuel.active and not c.chronicle.world_chips.hearth_fuel.panel.visible, "At dawn both fuel controls disappear despite missing oil and fire")
	print("Night entrance ring checks: %d failures" % failures)
	world.free()
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	quit(1 if failures else 0)

func check_final_wave(c, f) -> void:
	f.wave_phases.assign([{"at": 20., "lane": -1, "warned": false}])
	f.night_age = 20.
	f.spawner.schedule.clear()
	c._clear_announcements()
	f._step_wave_phase_notices()
	check(not c.chronicle.bulletin.visible, "An empty final phase stays quiet")
	var group := []
	for i in 8:
		f.spawner.schedule.append([20., f.combat.Enemy.CRAWLER, 0, false])
		var foe = f.combat.spawn(f.combat.Enemy.CRAWLER, 0)
		foe.receipt = str(i)
		group.append(foe)
		if i == 2:
			foe.lane = 1
			f._step_wave_phase_notices()
			check(c.notice_key != "phase_climax", "Three attackers do not trigger an assault warning")
			foe.lane = 0
	f._step_wave_phase_notices()
	check(c.notice_key != "phase_climax", "One active front is not an encirclement")
	group.back().lane = 1
	f._step_wave_phase_notices()
	check(c.notice_key == "phase_climax" and c.chronicle.bulletin.visible, "A real multi-lane attack triggers a live warning")
	for foe in group: foe.removed = true
	f._step_wave_phase_notices()
	check(not c.chronicle.bulletin.visible, "Defeating the attackers immediately clears their warning")
