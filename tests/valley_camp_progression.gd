extends SceneTree
const TestSupport := preload("res://tests/ValleyTestSupport.gd")
const Enemy := preload("res://scripts/entities/EnemyController.gd")

var world
var c
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		errors += 1
		push_error(why)

func prepare_watch_ring() -> void:
	TestSupport.prepare_complete_ring(c.current)

func run() -> void:
	var profile := OS.get_cache_dir().path_join("valley-camp-progression-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	c = world.campaign
	await physics_frame
	verify_starter_stores()
	var spawn: Vector3 = world.walker.position
	c.step(3600.)
	check(c.elapsed_day_number() == 1 and c.chronicle.phase_text.text == "第 1 天 · 白天", "Expedition starts on elapsed day 1")
	check(not c.current.night and world.walker.position.is_equal_approx(spawn), "Daylight has no time limit or recall")
	check(not c.travel_to_site(1) and not c.unlock_side_clue(8), "The second camp and first side clue are initially locked")
	check(not c.begin_night(), "Cannot light the night while exploring")
	for i in range(1, c.works.size()):
		check(not c.works[i].opened and not c.works[i].caches[0].node.visible, "Unvisited camp exposes salvage")
	press_camp_key(KEY_M)
	var first_camp: Button = world.trail_guide.camp_buttons[0]
	for i in 64:
		if root.gui_get_focus_owner() == first_camp: break
		press_camp_key(KEY_TAB)
	check(root.gui_get_focus_owner() == first_camp, "Tab can select an unlocked map destination")
	press_camp_key(KEY_ENTER)
	check(not world.in_overview and c.active == 0 and c.current.field_point(world.walker.global_position).length() < c.HEARTH_REACH, "Enter travels to the selected campfire")
	check(not c.begin_night(), "First visit requires both repairs")
	c.current.combat.towers[0].install("barricade",1,160.)
	for pickup in c.wild_supplies: pickup.available = false
	for pickup in c.works[0].caches: pickup.available = false
	world.walker.place_at(c.current.manifest.sites[0][1])
	c.current.player = c.current.field_point(world.walker.position)
	var upgrade: Vector2i = c._work_cost(0)
	c.run.bone = upgrade.y
	check(not c.repair_installation(0) and c.run.bone == upgrade.y, "An optional upgrade cannot consume the last bones required to light the first watch")
	c.run.bone += 6
	check(c.repair_installation(0) and c.run.bone == 6, "Extra local bones may be spent before the first watch")
	c.current.combat.towers[1].install("ballista",1,140.)
	for index in c.Sites.MAIN_COUNT:
		check(c.travel_to_site(index), "Main camp %d is accessible" % index)
		check(c.legacy.finale_unlocked == (index >= 4), "Terminal ranks open on reaching the fifth main camp")
		if index == 2:
			await verify_walk_back_to_camp()
		if index == 1:
			verify_vitality_saves()
			c.run.bone = 37
			c.legacy.xp = 11
			c.current.combat.towers[0].install("barricade",1,134.)
			prepare_watch_ring()
			var day_before_fail: int = c.elapsed_day_number()
			check(c.begin_night(), "Begin the hunt from its campfire")
			c.legacy.pending += 1
			check(c.legacy.learn("vitality") and c.current.combat.player_hp_max == 180., "A watch upgrade stacks with the iron heart")
			c.run.bone += 55
			c.legacy.award("failed-attempt", 55)
			c.current.combat.towers[0].health = 2.
			c.current.hurt_fire(10000.)
			check(c.failed, "The hunt can fail")
			var retry_key := InputEventKey.new()
			retry_key.physical_keycode = KEY_ENTER
			retry_key.keycode = KEY_ENTER
			retry_key.pressed = true
			root.push_input(retry_key, true)
			check(c.elapsed_day_number() == day_before_fail, "Failed watch retry does not advance the elapsed day counter")
			check(c.active == 1 and c.run.bone == 37 and c.legacy.xp == 11 and c.legacy.pending == 0 and c.current.combat.towers[0].health == 134., "Retry uses the current camp's pre-watch snapshot, including in a temporary editor session")
			check(c.legacy.strength("vitality") == 2 and c.current.combat.player_hp_max == 160. and c.current.combat.player_hp == 103., "Retry restores only the charm ranks and health owned at dusk")
		prepare_watch_ring()
		check(c.begin_night() and not c.travel_to_site(0), "Only the daytime map allows travel")
		check(c.current.watch_length == [90.,90.,120.,120.,120.,120.,150.,180.][index], "Main watch duration at camp %d" % (index+1))
		var before := Vector2i(c.run.embers,c.run.bone)
		var surviving_fire := ceili(c.current.fire_hp)
		var key: String = c.night_key()
		if index == 0:
			world.walker.input_enabled = false
			world.walker.travel = Vector2.RIGHT
			for tick in 48:
				world.walker._physics_process(1./60.)
				if tick % 8 == 0: await physics_frame
			world.walker.input_enabled = true
			world.walker.travel = Vector2.ZERO
			check(world.walker.position.distance_to(c.current.floor_at(Vector2.ZERO))>2., "First victory is tested away from the old campfire")
		var origin: Vector3 = world.walker.position
		check(await clear_watch() and not c.current.night, "Dawn settles the defeated watch")
		var supplies := Vector2i(c.run.embers,c.run.bone) - before
		var receipt: Dictionary = c.rewarded[key]
		check("守成火势 %d" % surviving_fire in receipt.summary and "余烬 +%d" % supplies.x in receipt.summary and "骨材 +%d" % supplies.y in receipt.summary, "The record names the unreplenished fire and actual material grants")
		check(receipt.oath == c.Sites.oath_for(index), "The current watch records its newly forged inscription")
		if index + 1 < c.Sites.MAIN_COUNT:
			verify_repair_budget(index + 1, Vector2i(c.run.embers,c.run.bone) - before)
			check(c.next_camp and c.active == index+1 and origin.distance_to(world.walker.position)<.02 and not c.works[index+1].opened, "First clear starts a walk at the player's feet while the next fire is dark")
			if index == 2: verify_road_supplies()
			if index == 6: verify_stalled_march()
			if not await walk_to_next_fire():
				if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
				quit(1)
				return
			check(c.is_site_unlocked(index+1) and c.works[index+1].opened and not c.current.night and world.walker.input_enabled, "Arrival lights the fire and returns control in daylight")
		else:
			check(c.walking_to_stele and not world.walker.input_enabled, "The final dawn starts the walk to the stele")
			var previous: Vector3 = world.walker.position
			for tick in 7200:
				c.step(1./60.)
				world.walker._physics_process(1./60.)
				var distance := previous.distance_to(world.walker.position)
				check(distance < (1.85 if c.finished else .55), "Walk continuously from the north wall to the monument")
				previous = world.walker.position
				if c.finished: break
				if tick % 20 == 0: await physics_frame
			check(c.finished and previous.distance_to(c._stele_stand()) < .5 and is_instance_valid(c.ending) and c.ending.visible, "The walker reaches the stone and reads the ending")
			c.close_stele_ending()
			check(world.walker.input_enabled and c.ending_seen, "Exploration resumes without starting a new cycle")
		check(c.Sites.oath_for(index) in c.run.oaths and c.hard_available(index), "First clear grants its promised oath and challenge")
		for side: int in c.Sites.SIDE_CLUES:
			if c.Sites.SIDE_CLUES[side][0] != index: continue
			check(not c.is_site_unlocked(side), "A lead does not automatically reveal the branch")
			if side == 8:
				world.walker.place_at_world(c.side_clue_target(side))
				check(c._near_side() == side, "The reef has an investigable wreck clue")
				c.interact()
			elif side == 9:
				var living = world.living_world
				for npc: Dictionary in living.npcs:
					if npc.id != "npc_apprentice": continue
					check(not world.trail_guide.point_unlocked(npc.xz), "After the first clear the apprentice can give directions from locked terrain")
					world.walker.place_at_world(npc.model.global_position)
					# A returning player may already have finished the unrelated crystal quest.
					npc.state = "done"
					living.sync_region_locks(world.trail_guide, true)
					check(npc.outline.visible, "A completed apprentice keeps an interaction rim while the route clue is available")
					check(living.get_prompt(world.walker.global_position, false, false, false).get("short") == "E  问路", "The apprentice offers directions after his quest")
					press_camp_key(KEY_E)
					check(c.is_site_unlocked(side) and is_instance_valid(c.tip_overlay), "Asking the apprentice reveals the camp in dialogue")
					c.dismiss_tip_card()
					check(not c.ask_outpost_guide() and npc.state == "done", "Directions are recorded once without restarting the quest")
			else:
				check(c.unlock_side_clue(side), "Missed clue can be read beside the campfire")
			check(c.notice_key == "quest/side/%d" % side, "Recording a side clue immediately replaces its matching lead notice")
			check(c.travel_to_site(side), "Discovered side camp can be visited")
			if side == 9:
				verify_outpost_fixtures()
				check(c.save_at_campfire(), "Save before rescuing the companion")
			var day_before_side: int = c.elapsed_day_number()
			prepare_watch_ring()
			check(c.begin_night() and await clear_watch(), "Side watch grants its own first-clear reward")
			check(c.elapsed_day_number() == day_before_side + 1 and c.chronicle.phase_text.text == "第 %d 天 · 支线" % c.elapsed_day_number(), "Clearing a side camp advances elapsed days in the HUD")
			var side_receipt: Dictionary = c.rewarded[c.night_key()]
			if side == 8: check("二阶围栏图纸" in side_receipt.summary, "Wreck receipt names the newly acquired blueprint")
			if side == 9:
				check("巡夜油芯" in side_receipt.summary and c.legacy.ghost_companion, "The outpost grants the relic and companion")
				check(c.load_manual_save() and not c.legacy.ghost_companion and c.ghost_companion.cage_root.visible,
					"Loading a pre-rescue save returns the companion to its cage")
				check(c.legacy.has_special_material("sakura_blush"), "Earned appearances survive a checkpoint rewind")
				prepare_watch_ring()
				check(c.begin_night() and await clear_watch() and c.legacy.ghost_companion, "The companion can be rescued again")
				var ghost = c.ghost_companion
				ghost.apply_skin("sakura_blush")
				await process_frame
				var face = ghost.face_root.get_child(0)
				var costume = ghost.costume_root.get_child(0)
				ghost.apply_skin("sakura_blush")
				check(not face.is_queued_for_deletion() and not costume.is_queued_for_deletion(), "An unchanged skin reuses its meshes")
				c.apply_active_skin()
			check(c.active == side and c.chapter == mini(index+1,7), "Completing a branch keeps the main itinerary")
			check(c.travel_to_site(index), "Return to prepared main camp")
	check(c.cycle_complete() and not c.finished, "The north wall opens a new cycle while the expedition remains playable")
	check(c.run.blueprints.get("barricade",0) == 2 and "巡夜油芯" in c.run.relics, "Side branches grant their unique equipment")
	var materials: int = c.run.bone
	var owned: int = c.run.oaths.size()
	var day_before_return: int = c.elapsed_day_number()
	check(c.travel_to_site(0) and day_before_return > 1 and c.chronicle.phase_text.text == "第 %d 天 · 白天" % day_before_return, "Returning to an earlier camp keeps the actual elapsed day in HUD")
	prepare_watch_ring()
	check(c.begin_night(), "Won camp accepts a normal replay")
	c.current.finish_guard(true)
	c.step(c.RETREAT_SECONDS)
	check(not c.forge and c.dawn_left > 0., "No repeated normal engraving")
	c.step(c.DAWN_SECONDS)
	check(c.run.bone > materials and c.run.oaths.size() == owned, "A replay pays materials once")
	check(str(c.rewarded[c.night_key()].oath).is_empty() and "骨材 +" in c.rewarded[c.night_key()].summary, "A normal replay reports supplies without a new oath")
	for index: int in c.Sites.HARD_OATHS:
		check(c.travel_to_site(index,true), "Reach unlocked high difficulty")
		prepare_watch_ring()
		check(c.begin_night(), "Start unlocked high difficulty")
		if index == 1:
			c.current.finish_guard(true)
			c.step(c.RETREAT_SECONDS)
			check(not c.forge, "Survival alone does not satisfy the dual giant goal")
			c.step(c.DAWN_SECONDS)
			check("双巨尸 0/2" in c.rewarded[c.night_key()].summary and "目标未达成" in c.rewarded[c.night_key()].summary and str(c.rewarded[c.night_key()].oath).is_empty(), "An incomplete dual-giant watch reports the shortfall and its supplies")
			prepare_watch_ring()
			check(c.begin_night(), "Retry the hard goal")
			world.walker.place_at_world(c.safe_camp_stand(c.current))
			world.focus = world.walker.position
			world.update_camera(1.)
			c.current.player = c.current.field_point(world.walker.global_position)
			for n in 2:
				var giant := Enemy.new()
				giant.kind = c.current.combat.Enemy.COLOSSUS
				giant.max_health = 1.
				giant.health = 1.
				c.current.combat.add_child(giant)
				c.current.combat.enemies.append(giant)
				c.current.combat.damage_enemy(giant, 10000.)
		check(await clear_watch(), "A hard watch can be cleared")
		check("挑战达成" in c.rewarded[c.night_key()].summary and "最佳火势" in c.rewarded[c.night_key()].summary, "A completed challenge reports its result and best surviving fire")
		check(c.Sites.oath_for(index,true) in c.run.oaths, "Successful named hard watch grants its specific oath")
	check(c.run.oaths.size() == 16 and c.legacy.oath_archive.size() == 16, "All sixteen inscriptions have reachable sources")
	await verify_fenced_camp_routes()
	c.legacy.xp = 12
	c.continue_cycle()
	check(c.run.cycle == 1 and c.run.oaths.is_empty() and c.run.relics.is_empty() and c.legacy.levels.is_empty() and c.legacy.xp == 0, "An explicit fresh expedition resets all combat growth")
	check(c.current.combat.player_hp_max == 100. and c.current.combat.player_hp == 100., "New expedition removes charm and relic health")
	check(c.run.bone == 7 and c.run.embers == 9 and c.run.blueprints.is_empty() and not c.legacy.ghost_companion and not c.is_site_unlocked(1) and c.hard_available(0), "New run resets all in-run power (supplies, blueprints, ghost companion) while retaining archives and hard watches")
	check(c.legacy.explored.size() == 11 and c.legacy.oath_archive.size() == 16, "The historical map and collected inscriptions survive")
	print("Camp progression finished with %d errors" % errors)
	world.queue_free()
	await process_frame
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	quit(1 if errors else 0)

func verify_stalled_march() -> void:
	const STEP_SECONDS := 0.125
	var original: Dictionary = c.Checkpoint.build_snapshot(c, "march")
	var start: Vector3 = world.walker.global_position
	var destination: Vector3 = c.safe_camp_stand(c.current)
	var ring_center: Vector2 = c.escort.ring_center
	var ring_radius: float = c.escort.ring_radius
	check(Vector2(start.x, start.z).distance_to(ring_center) < ring_radius, "The blocked march starts inside the high bridge palisade")
	# Advance the escort with the walker held still, crossing the 2.2-second fence escape threshold.
	for tick in 17: c.step(STEP_SECONDS)
	check(c.next_camp and world.walker.global_position.is_equal_approx(start), "A brief obstruction leaves time to vault out of the palisade")
	c.step(STEP_SECONDS)
	var outside: Vector3 = world.walker.global_position
	check(c.next_camp and Vector2(outside.x, outside.z).distance_to(ring_center) > ring_radius, "Fence escape moves the walker outside and keeps the march active")
	# The escape resets the eight-second stall timer. Keep the walker blocked at the new position.
	for tick in 63: c.step(STEP_SECONDS)
	check(c.next_camp and world.walker.global_position.is_equal_approx(outside), "The stalled march remains active until eight seconds after fence escape")
	c.step(STEP_SECONDS)
	check(not c.next_camp and world.walker.input_enabled and world.walker.global_position.distance_to(destination) < .03, "A stalled seventh-to-eighth march recovers to a safe stand by the next fire")
	check(c.legacy.checkpoint.phase == "day" and c.legacy.checkpoint.cleared == original.cleared and c.legacy.checkpoint.state == original.state, "Recovery saves daylight without awarding another victory")
	c.legacy.checkpoint = original
	c.Checkpoint.restore(c, true)
	press_camp_key(KEY_W)
	for tick in 90: c.step(.1)
	check(c.next_camp and world.walker.global_position.distance_to(start) < .03, "Stopping voluntarily to explore never triggers a rescue")
	press_camp_key(KEY_B)
	check(not c.next_camp and world.walker.global_position.distance_to(destination) < .03 and world.walker.input_enabled, "B reaches the destination from a manual detour")
	c.legacy.checkpoint = original
	c.Checkpoint.restore(c, true)

func verify_road_supplies() -> void:
	var original: Dictionary = c.Checkpoint.build_snapshot(c, "march")
	var item: Dictionary = c.works[3].caches[0]
	check(item.node.visible and not c.works[3].opened and not c.is_site_unlocked(4), "Only the next main camp releases supplies before arrival")
	press_camp_key(KEY_W)
	check(world.walker.input_enabled and c.escort.path.is_empty(), "WASD leaves the escorted path to collect supplies")
	world.walker.place_at_world(item.node.global_position)
	var bone: int = c.run.bone
	press_camp_key(KEY_E)
	check(not item.available and not item.node.visible and c.run.bone == bone + item.bone and c.gear.has(item.camp + "/" + item.name), "Roadside salvage is collected once for its owning camp")
	c.Checkpoint.restore(c, true)
	check(c.next_camp and c.escort.path.is_empty() and not c.works[3].opened and not c.works[3].caches[0].available and c.run.bone == bone + item.bone, "Reload preserves the detour and harvested cargo")
	c.legacy.checkpoint = original
	c.Checkpoint.restore(c, true)

func verify_vitality_saves() -> void:
	c.current.combat.player_hp = 54.
	c.encounters[0].combat.player_hp = 70.
	for seed_value in range(1, 128):
		c.legacy.seed_value = seed_value
		if "vitality" in c.legacy.lesson_offers(): break
	c.legacy.pending = 2
	check(c.legacy.learn("vitality") and c.legacy.learn("vitality"), "Charm ranks can be selected from normal training offers")
	check(c.current.combat.player_hp == 94. and c.current.combat.player_hp_max == 140., "Choosing two charm ranks grants the exact capacity and current health increases")
	check(c.encounters[0].combat.player_hp == 110. and c.encounters[2].combat.player_hp_max == 140., "Visited and future campfields share the charm ranks")
	c.run.relics.append("寒铁护心")
	c.current.combat.apply_watch_relics()
	c.current.combat.player_hp = 103.
	c.Checkpoint.write_manual(c)
	for repeat in 2:
		c.Checkpoint.restore_manual(c)
		check(c.current.combat.player_hp == 103. and c.current.combat.player_hp_max == 160. and c.encounters[0].combat.player_hp == 110., "Reloading a manual save preserves each camp's wounded health and relic-adjusted cap")

func press_camp_key(key: Key) -> void:
	set_camp_key(key, true)
	set_camp_key(key, false)

func set_camp_key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = down
	root.push_input(event, true)

func verify_outpost_fixtures() -> void:
	var start: Vector3 = world.walker.global_position
	for i in c.current.manifest.sites.size():
		var id: String = c.current.manifest.sites[i][0]
		if id not in ["round_lamp", "ditch_oil"]: continue
		world.walker.place_at_world(c.current.floor_at(c.current.slot_points[i]))
		c.current.player = c.current.field_point(world.walker.position)
		check(c._near_perched_ghost(), "%s lies within talking distance of the ghost" % id)
		set_camp_key(KEY_E, true)
		check(c.work_site == i and not is_instance_valid(c.tip_overlay), "Holding E starts work on %s" % id)
		set_camp_key(KEY_E, false)
	world.walker.place_at_world(start)
	c.current.player = c.current.field_point(start)

func verify_walk_back_to_camp() -> void:
	var hunt = c.encounters[1]
	var kilns = c.encounters[2]
	var original: Dictionary = c.Checkpoint.build_snapshot(c, "day")
	world.walker.place_at_world(c.encounters[3].floor_at(Vector2.ZERO,.11))
	c.step(.02)
	check(c.active == 2, "Walking through a locked camp does not activate it")
	var approach: Vector2 = hunt.paths[0][0].normalized()
	world.walker.place_at_world(hunt.floor_at(approach * (c.HEARTH_REACH + 22.),.11))
	c.step(.02)
	check(c.active == 2, "Passing outside the fire's interaction radius keeps the current camp")
	c.notice("旧窑风箱", "灰炭窑场的机关提示。", "", 2, "kiln_machine")
	world.walker.input_enabled = false
	world.walker.travel = -approach
	for frame in 36:
		world.walker._physics_process(1./60.)
		c.step(1./60.)
		if c.active == 1: break
		if frame % 8 == 0: await physics_frame
	world.walker.input_enabled = true
	world.walker.travel = Vector2.ZERO
	check(c.current == hunt and c.chapter == 2 and c.works[1].usable and not c.works[2].usable, "The walk from the kilns activates the hunt and preserves progress")
	check(c.notice_key != "kiln_machine", "Walking to another camp expires the former camp instruction")
	check(hunt.field_point(world.walker.position).length() > 40., "Recognition leaves the walker at the edge of the campfire")
	press_camp_key(KEY_T)
	check(c.build_mode and c.works[1].build_mode and not c.works[2].build_mode, "T shows only the local hunt's building slots")
	var ring: int = hunt.ring_slot_indices[0]
	press_camp_key(KEY_RIGHT)
	press_camp_key(KEY_LEFT)
	check(c.keyboard_build_slot == ring, "Arrow keys select the first local fence again")
	press_camp_key(KEY_ENTER)
	check(hunt.combat.towers[ring].level > 0 and kilns.ring_progress().x == 0, "Construction changes only the hunt")
	var before_save: Dictionary = c.legacy.manual_save.duplicate(true)
	press_camp_key(KEY_F5)
	check(c.legacy.manual_save == before_save, "F5 leaves the manual slot untouched")
	press_camp_key(KEY_H)
	check(c.legacy.manual_save == before_save, "Manual saves are made from settings")
	c._open_settings()
	var save_menu: Button = c.settings.find_children("*","Button",true,false).filter(func(b): return b.text == "营火存档").front()
	save_menu.pressed.emit()
	var save_button: Button = c.settings.find_children("*","Button",true,false).filter(func(b): return b.text == "保存游戏").front()
	check(save_button.disabled == c.legacy.fresh_start, "Settings reflects manual save availability")
	if not save_button.disabled: save_button.pressed.emit()
	c._close_settings()
	if c.legacy.fresh_start:
		check(not c.legacy.has_manual_save(), "A temporary editor campaign keeps manual saving disabled")
	else:
		check(c.legacy.manual_save.get("active") == "ossuary_hunt" and c.legacy.manual_save.get("chapter") == "charcoal_kilns", "Settings records both the walked-to camp and furthest chapter")
		check(c.travel_to_site(2) and not c.build_mode, "Returning through the atlas exits building")
		c.notice("旧营地提示","留在读档前的旧营地。","",3,"old_camp_notice")
		check(c.load_manual_save() and c.notice_key != "old_camp_notice", "Reloading the visited fire drops the old bulletin")
		hunt = c.encounters[1]
		kilns = c.encounters[2]
		check(not world.trail_guide.point_unlocked(c.encounters[7].xz_origin) and world.trail_guide.point_unlocked(hunt.xz_origin), "The restored map colors only reached chapters")
		check(c.current == hunt and c.chapter == 2 and hunt.combat.towers[ring].level > 0, "Reload keeps the local camp, wall and furthest chapter")
	press_camp_key(KEY_ENTER)
	check(c.current == hunt and hunt.night and not kilns.night, "Enter starts a replay of the old local fire")
	world.walker.place_at_world(kilns.floor_at(Vector2.ZERO,.11))
	c.step(.02)
	check(c.current == hunt and c.chapter == 2, "Night combat keeps its original camp even when the player reaches another fire")
	c.legacy.checkpoint = original
	c.Checkpoint.restore(c, true)

func verify_starter_stores() -> void:
	for i in 2:
		var field = c.encounters[i]
		var stock := Vector2i(c.run.embers,c.run.bone) if i == 0 else Vector2i.ZERO
		for row: Array in field.manifest.cache + c.Sites.STARTER_STORES[field.manifest.id]:
			stock += Vector2i(row[3],row[2])
		var price := Vector2i.ZERO
		for slot in field.slot_points.size():
			var max_level := 1 if slot in field.ring_slot_indices else 3
			for level in range(1,max_level+1):
				price += field.combat.tower_sys.cost(field.support_kind[slot],level,slot)
		check(stock.x >= price.x and stock.y >= price.y, "Fixed supplies fund every core upgrade and the complete first-tier camp perimeter at %s: stock=%s needed=%s" % [field.manifest.title,stock,price])

func verify_repair_budget(index: int, sunrise: Vector2i) -> void:
	var field = c.encounters[index]
	var core_fixtures := [[],[0,1],[0,1],[0,1,2],[0,1],[0,4,6],[0,1,2],[0,2,3]]
	var required := Vector2i.ZERO
	var supply := sunrise
	var local_parts: Array[String] = []
	for row: Array in field.manifest.cache:
		supply += Vector2i(row[3],row[2])
		local_parts.append(row[1])
	for slot: int in core_fixtures[index]:
		var row: Array = field.manifest.sites[slot]
		required += field.combat.tower_sys.cost(row[2],1,slot)
		check(row[6] == "" or row[6] in local_parts, "Core fixture part is present at %s" % field.manifest.title)
	check(supply.x >= required.x and supply.y >= required.y, "The previous normal victory and local caches fund the next core works at %s" % field.manifest.title)

func clear_watch() -> bool:
	c.notice("敌潮将近","留意西路来敌。","",2,"wave")
	c.current.finish_guard(true)
	if c.retreat_left <= 0.: return false
	check(c.notice_key == "守住了", "Victory immediately replaces the combat warning")
	c._refresh_hud()
	check(not c.chronicle.note.visible and c.chronicle.phase_text.text == "守夜结束", "Daytime actions stay hidden during the victory transition")
	c.step(c.RETREAT_SECONDS)
	if is_instance_valid(c.forge):
		var page = c.forge
		page.finish_inscription()
		check(page.reading_id == c.forced_oath() and c.dawn_left <= 0., "Read this camp’s oath before dawn")
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		page._input(click)
	if c.dawn_left <= 0.: return false
	var won_camp: int = c.active
	c.step(c.DAWN_SECONDS)
	if won_camp < c.Sites.MAIN_COUNT:
		var earned: int = c.legacy.pending
		for rank: int in c.legacy.levels.values(): earned += rank
		check(earned >= c.Sites.MAIN_CLEAR_RANKS[won_camp], "Main clear grants the expected cumulative equipment ranks")
	while c.legacy.can_train():
		var choices: Array = c.legacy.lesson_offers()
		choices.erase("vitality")
		c.legacy.learn(choices[0] if not choices.is_empty() else "vitality")
	await process_frame
	return not c.current.ended

func verify_fenced_camp_routes() -> void:
	for index in c.Sites.MAIN_COUNT:
		var field = c.encounters[index]
		for slot: int in field.ring_slot_indices:
			field.combat.towers[slot].install("barricade", 1, 160.)
		c.works[index].sync()
	await physics_frame
	for goal in range(1, c.Sites.MAIN_COUNT):
		check(c.travel_to_site(goal - 1), "Travel to the origin camp of the fenced route")
		if c.current.manifest.id == "watermill":
			# The watermill's atlas arrival point is outside the palisade.
			var inside_offset: Vector2 = Vector2(-.74, .67).normalized() * c.CAMP_STAND_OFFSET_M * c.current.UNITS
			world.walker.place_at_world(c.current.floor_at(inside_offset, .11))
		c.select_site(goal, true)
		if not await walk_to_next_fire(true):
			check(false, "Did not enter the completed palisade at %s" % c.current.manifest.id)
			return

func walk_to_next_fire(expect_vaults := false) -> bool:
	var goal: Vector3 = c.current.floor_at(Vector2.ZERO)
	var origin: Vector3 = world.walker.global_position
	var last := origin
	var was_vaulting := false
	var left_camp := false
	var entered_camp := false
	for tick in 7200:
		c.step(1./60.)
		world.walker._physics_process(1./60.)
		var feet: Vector3 = world.walker.global_position
		var vaulting: bool = world.walker.climbing.state == world.walker.Climbing.State.MANTLING
		if expect_vaults and vaulting and not was_vaulting:
			if feet.distance_to(origin) < 4.: left_camp = true
			if feet.distance_to(goal) < 4.: entered_camp = true
		was_vaulting = vaulting
		if Vector2(feet.x-last.x,feet.z-last.z).length() > .5:
			check(false,"Auto-walk jumped instead of walking at %s on tick %d, from %s to %s" % [c.current.manifest.id,tick,last,feet])
			return false
		last = feet
		if not c.next_camp:
			if expect_vaults:
				check(left_camp and entered_camp, "The walk to %s must vault the fence at both campfires" % c.current.manifest.id)
			if c.active == 1:
				print("First camp road: %.2f simulated seconds, from %s to %s" % [float(tick+1)/60., origin, feet])
			return feet.distance_to(goal) < 2.
		if tick % 20 == 0: await physics_frame
	check(false,"Auto-walk stalled before %s at %s heading to %s" % [c.current.manifest.id,last,c.escort.path[c.escort.cursor]])
	return false
