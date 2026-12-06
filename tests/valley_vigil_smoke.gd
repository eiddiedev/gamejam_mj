extends SceneTree
## Run with --headless --fixed-fps 60. Checks authored approaches, local
## salvage and repair, real combat hits, checkpoint rollback and progression.

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const TestSupport := preload("res://tests/ValleyTestSupport.gd")
const Enemy := preload("res://scripts/entities/EnemyController.gd")
var world
var campaign
var problems := 0

func prepare_watch_ring() -> void:
	TestSupport.prepare_complete_ring(campaign.current)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var profile := OS.get_cache_dir().path_join("valley-vigil-smoke-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	campaign = world.campaign
	await physics_frame
	check(campaign.encounters.size() == 11 and world.trail_guide.camp_buttons.size() == 11,
		"Eleven playable sites are present in the same world and atlas")
	verify_approaches()
	await verify_watcher_reset()
	await verify_preparation()
	await verify_journey()
	await verify_exploration_and_gifts()
	verify_relics()
	await verify_jaw_echo()
	print("Valley vigil checks completed with %d errors" % problems)
	world.queue_free()
	await process_frame
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	quit(1 if problems else 0)


func verify_approaches() -> void:
	for field in campaign.encounters:
		field.player = Vector2(10000,10000)
		field.night = true
		for lane in 3:
			var foe = field.combat.spawn(0,lane)
			if foe == null:
				check(false,field.manifest.id+" failed to spawn a lane")
				continue
			for frame in 4500:
				field.combat.enemy_sys.step_enemy(foe,1./60.)
				if foe.position.length() <= 25.:
					break
			check(foe.position.length() <= 25.,"%s lane %d stalled %0.1fm from the fire" %
				[field.manifest.id,lane,foe.position.length()/field.UNITS])
			field.combat.clear_enemies()
		field.night = false


func reset_from_menu() -> void:
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	world._unhandled_input(escape)
	var reset: Button
	if is_instance_valid(campaign.settings):
		for button: Button in campaign.settings.find_children("*", "Button", true, false):
			if button.text == "角色复位":
				reset = button
				break
	check(is_instance_valid(reset), "The Esc menu offers character recovery")
	if not is_instance_valid(reset):
		return
	reset.pressed.emit()
	await physics_frame
	await process_frame
	check(not is_instance_valid(campaign.settings), "Character recovery returns to the field")


func verify_watcher_reset() -> void:
	var walker = world.walker
	var trapped: Vector3 = walker.global_position
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.5, 3.0, .72)
	collision.shape = box
	wall.add_child(collision)
	world.add_child(wall)
	wall.global_position = trapped + Vector3.UP
	walker.climbing.state = walker.Climbing.State.MANTLING
	walker.plunge_active = true
	walker.velocity = Vector3.UP
	await physics_frame
	await reset_from_menu()
	var recovered: Vector3 = walker.global_position
	check(recovered.distance_to(trapped) >= .8 and recovered.distance_to(trapped) <= 5.2
		and absf(recovered.z - trapped.z) > box.size.z * .5,
		"Recovery skips the obstructed sample and finds nearby clear ground")
	check(walker.climbing.state == walker.Climbing.State.FREE and not walker.plunge_active
		and walker.velocity.is_zero_approx() and world.focus.is_equal_approx(recovered),
		"Recovery cancels traversal and snaps the camera to the player")
	walker.input_enabled = false
	walker.travel = Vector2(recovered.x - trapped.x, recovered.z - trapped.z).normalized()
	for i in 30: walker._physics_process(1. / 60.)
	check(walker.is_on_floor() and walker.global_position.distance_to(recovered) > .5,
		"The watcher can walk after being recovered from a solid model")
	wall.free()
	walker.input_enabled = true
	walker.travel = Vector2.ZERO

	var field = campaign.current
	var fight = field.combat.player_sys
	var checkpoint: Dictionary = campaign.legacy.checkpoint.duplicate(true)
	field.night = true
	field.night_age = 12.0
	fight.player_hp = 47.0
	fight.dash_travel = .1
	fight.dash_buffer = .2
	fight.dash_left = .9
	walker.place_at_world(trapped + Vector3.UP * 35.)
	await reset_from_menu()
	check(walker.global_position.distance_to(campaign.safe_camp_stand(field)) < .25,
		"Recovery falls back to the current camp when there is no nearby floor")
	check(field.night and field.night_age == 12.0 and fight.player_hp == 47.0
		and fight.dash_left == .9 and campaign.legacy.checkpoint == checkpoint
		and fight.dash_travel == 0.0 and fight.dash_buffer == 0.0,
		"Recovery cancels dash movement without changing the watch, health, cooldown or save")
	field.night = false
	field.night_age = 0.0
	fight.player_hp = fight.player_hp_max
	fight.dash_left = 0.0
	campaign.place_at_campaign_spawn()


func verify_preparation() -> void:
	var field = campaign.current
	var layout: Array = field.manifest.cache.duplicate(true)
	check(field.support_kind.slice(0, 3) == ["barricade","ballista","brazier"] and field.ring_slot_indices.size() == campaign.Sites.flag_posts(field.manifest).size() and 0 in field.ring_slot_indices and campaign.works[0].sites.size() == 2 + field.ring_slot_indices.size(),"The first camp must present the bow, lamp and a single west fence within the campfire ring")
	check(layout.size()==2,"Camp keeps its bow part and teaching bone")
	var seen := {}
	var closest := INF
	var farthest := 0.
	for pickup in campaign.wild_supplies:
		var units: int = pickup.bone+pickup.embers
		var point: Vector3 = pickup.node.global_position
		var distance: float = point.distance_to(field.floor_at(Vector2.ZERO))
		check(not seen.has(point) and units in [1,2,3] and pickup.bone*pickup.embers==0,"Distinct single-resource wild finds")
		seen[point] = true
		closest = minf(closest,distance)
		farthest = maxf(farthest,distance)
	check(seen.size()>=20 and closest>8. and farthest>150.,"Landscape supplies extend well beyond the first camp")
	var case_before: int = campaign.run.bone
	var bone_pick: Vector2 = field.manifest.cache[1][0]
	place(bone_pick)
	check(campaign._near_supply() == 1,"The starter bone must be within reach at spawn")
	place(bone_pick)
	campaign._refresh_hud()
	check(campaign._onboarding_step().contains("骨"),"The bone should explain its use before pickup")
	campaign.run.relics.append("残薪灰钵")
	var prior_embers: int = campaign.run.embers
	check(campaign.collect(1),"Loose bones can be collected by their real scene prop")
	check(campaign.notice_body.contains("按 T") and campaign._onboarding_step().contains("西侧围栏"),"Picking up the starter bone teaches build mode and points to the west fence")
	check(not campaign.collect(1) and campaign.run.bone == case_before+1,"Salvage was duplicated")
	check(campaign.run.embers == prior_embers,"A single bone may not also award fuel under the ash relic")
	campaign.run.relics.erase("残薪灰钵")
	place(field.manifest.sites[0][1])
	campaign._set_build_mode(true)
	check(campaign._try_place_ring_slot(0),"Collected bone can build the marked west segment")
	campaign._set_build_mode(false)
	check(field.combat.towers[0].kind == "barricade" and field.combat.towers[0].level == 1,"Bone fence did not install")
	place(field.manifest.sites[1][1])
	check(not campaign.repair_installation(1),"The old bow accepted construction without its local machinery")
	place(field.manifest.cache[0][0])
	check(campaign.collect(0),"The old bow part must be recoverable")
	for i in campaign.wild_supplies.size():
		var pickup = campaign.wild_supplies[i]
		if pickup.bone == 0: continue
		var point: Vector3 = pickup.node.global_position
		place(Layout.world_to_pixels(Vector2(point.x,point.z)))
		check(campaign._near_supply()==i+campaign.works[0].caches.size() and campaign.collect(i+campaign.works[0].caches.size()),"Wild bones can be found and gathered at the scenery")
		if campaign.run.bone >= 6: break
	place(field.manifest.sites[1][1])
	check(campaign.repair_installation(1),"Bone bow could not be repaired using its local part")
	place(field.manifest.fire+Vector2(3,0))
	prepare_watch_ring()
	check(campaign.begin_night(),"The first camp cannot start its night")
	var watcher = world.walker.figure.get_node("FieldWatcher")
	campaign.lighting.step(.12)
	check(watcher.is_visible_in_tree() and world.walker.figure.sword.is_visible_in_tree() and not campaign.lighting.figures.actors.has(field.combat.watcher),"Original walking rig wields its sword after dark")
	field.hazards.weather_left = 8.
	check(is_zero_approx(field.mist_strength()),"Fog starts clear")
	field.hazards.weather_left = 6.75
	check(is_equal_approx(field.mist_strength(),.5),"Fog grows gradually")
	field.hazards.weather_left = 4.
	check(is_equal_approx(field.light_radius_scale(),.7),"Fog reduces visibility at its peak")
	field.hazards.weather_left = 1.25
	check(is_equal_approx(field.mist_strength(),.5),"Fog lifts gradually")
	var foe = field.combat.spawn(0,0)
	foe.position = field.player+Vector2(27,0)
	field.aim = Vector2.RIGHT
	field.combat.slash()
	var starting_hp: float = foe.health
	for i in 22:
		field.step_guard(1./60.)
	check(foe.health < starting_hp,"A melee contact at the actual campsite did not damage an enemy")
	field.combat.clear_enemies()
	verify_night_upgrades(field)
	field.night = false
	await physics_frame


func verify_night_upgrades(field) -> void:
	var tower = field.combat.tower_sys
	var bow = field.combat.towers[1]
	for level in range(1, 4):
		check(tower.cost("ballista", level, 1) == Vector2i(0, [6, 12, 20][level - 1]), "Opening bow costs 6, 12, and 20 bones")
	place(field.manifest.sites[1][1])
	campaign.run.bone = 40
	var keyboard := InputEventKey.new()
	keyboard.physical_keycode = KEY_E
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	campaign._refresh_hud()
	check("升级至 Lv.2" in campaign.chronicle.prompt.source and "穿透身后 1 名敌人" in campaign.chronicle.brief.source,
		"The night HUD previews the bow's next rank and pierce")
	keyboard.pressed = true
	campaign.handle(keyboard)
	campaign._step_work(2.49, false)
	check(campaign.work_site == 1 and bow.level == 1 and campaign.run.bone == 40, "E starts a 2.5-second hold before spending bones")
	keyboard.pressed = false
	campaign.handle(keyboard)
	check(campaign.work_site < 0 and bow.level == 1 and campaign.run.bone == 40, "Releasing E cancels without spending")
	bow.health -= 20.
	mouse.pressed = true
	campaign.handle(mouse)
	campaign._step_work(2.5, false)
	mouse.pressed = false
	campaign.handle(mouse)
	check(bow.health == bow.max_health and bow.level == 1 and campaign.run.bone == 34,
		"A damaged bow is repaired for 6 bones before upgrades are offered")
	bow.cooldown = 1.1
	mouse.pressed = true
	campaign.handle(mouse)
	campaign._step_work(2.5, false)
	mouse.pressed = false
	campaign.handle(mouse)
	check(bow.level == 2 and bow.cooldown == 1.1 and campaign.run.bone == 22, "One hold buys only level two even with enough bones for both")
	check("Lv.2" in campaign.chronicle.headline.text and "穿透" in campaign.chronicle.dispatch.text, "The completed upgrade immediately displays its new rank and effect")
	mouse.pressed = true
	campaign.handle(mouse)
	campaign._step_work(2.5, false)
	mouse.pressed = false
	campaign.handle(mouse)
	check(bow.level == 3 and bow.health == bow.max_health and bow.cooldown == 1.1 and campaign.run.bone == 2,
		"A second hold buys level three for 20 bones and preserves the cooldown")
	campaign._refresh_hud()
	check(not campaign.chronicle.world_chips["object"].panel.visible and "已满级" not in campaign.chronicle.prompt.source, "A maxed undamaged fixture hides its world UI chip at night")


func verify_journey() -> void:
	var nights := 0
	for chapter in campaign.Sites.MAIN_COUNT:
		check(campaign.travel_to_site(chapter),"Unlocked main camp accepts daytime travel")
		var field = campaign.current
		check(campaign.chapter == chapter and not field.optional,"Main stage order diverges from the atlas")
		place(field.manifest.fire+Vector2(2,0))
		if chapter == 0 and not field.night:
			campaign.next_camp = false
		if field.manifest.id == "root_keep":
			place(field.manifest.cache[2][0])
			campaign.collect(2)
			check(field.toggle_crossing(),"The repaired water gate could not close")
			campaign.works[chapter].sync()
			check(campaign.works[chapter].crossing_door.collision_layer == 1 and field.enemy_path(1) == field.detours[1],
				"The same gate must block the physical passage and change the enemy lane")
			field.hazards.bridge_cooldown = 0.
			field.toggle_crossing()
			campaign.works[chapter].sync()
			place(field.manifest.fire+Vector2(2,0))
		for watch in field.manifest.nights:
			prepare_watch_ring()
			check(campaign.begin_night(),"Could not start %s watch %d" % [field.manifest.id,watch+1])
			check(field.spawner.remaining() > 0,"The night has no scheduled enemies")
			nights += 1
			verify_watch_deadline(field)
			var bone_before: int = campaign.run.bone
			if watch == field.manifest.nights-1:
				campaign.step(campaign.RETREAT_SECONDS)
				check(is_instance_valid(campaign.forge) and campaign.dawn_left == 0., "The chapter forge opens before daylight")
				if not is_instance_valid(campaign.forge): break
				campaign.present(.5)
				check(is_equal_approx(campaign.lighting.stars,1.),"Moonlight remains on the actual valley throughout the inscription")
				campaign.step(4.)
				check(campaign.run.bone==bone_before and campaign.dawn_left==0., "Reading the forge cannot advance dawn or issue supplies")
				campaign._receive_oath(campaign.forced_oath())
			check(campaign.dawn_left>0., "Dawn starts after the inscription or directly on an intermediate night")
			campaign.step(1.6)
			check(campaign.run.bone==bone_before and not is_instance_valid(campaign.forge),"No reward midway through dawn")
			campaign.present(.016)
			check(absf(campaign.lighting.stars-.5) < .02, "The valley receives half daylight midway through dawn")
			campaign.step(1.61)
			while campaign.legacy.can_train():
				campaign.legacy.learn(campaign.legacy.lesson_offers()[0])
			if campaign.next_camp:
				place(campaign.current.manifest.fire)
				campaign.step(1./60.)
		await process_frame
	check(nights == 8 and campaign.cycle_complete() and campaign.walking_to_stele and "SWORE" in campaign.run.oaths,
		"Eight main nights start the finale with all three optional watches untouched")
	campaign._show_stele_ending()
	check(campaign.finished and is_instance_valid(campaign.ending) and campaign.ending.visible, "The main victory shows its ending")
	campaign.close_stele_ending()
	check(campaign.travel_to_site(7), "After the finale the atlas can take the player back to the north wall")
	for id in range(campaign.Sites.MAIN_COUNT,campaign.encounters.size()):
		if id == campaign.Sites.index_of("wood_outpost"):
			world.walker.place_at_world(campaign._ghost_perch_pos() - Vector3.UP * 1.35)
			campaign.current.player = campaign.current.field_point(world.walker.position)
			check(campaign.pick_up() and is_instance_valid(campaign.tip_overlay) and campaign.is_site_unlocked(id), "Talking to the waiting ghost marks the outpost on the map")
			campaign.dismiss_tip_card()
		else:
			check(campaign.unlock_side_clue(id), "Patrol notes locate optional camp")
		check(campaign.travel_to_site(id), "The discovered camp is available for travel")
		var side = campaign.current
		prepare_watch_ring()
		check(campaign.begin_night(),"The optional encounter starts at the fire")
		side.spawner.cursor = side.spawner.schedule.size()
		side.night_age = side.watch_length-.005
		side.step_guard(.02)
		campaign.step(campaign.RETREAT_SECONDS)
		if is_instance_valid(campaign.forge): campaign._receive_oath(campaign.forced_oath())
		campaign.step(campaign.DAWN_SECONDS)
		await process_frame
		check(campaign.active==id and campaign.cleared_sites.has(side.manifest.id),"Branch settlement keeps the current camp")
	campaign.continue_cycle()
	await physics_frame
	check(campaign.chapter == 0 and campaign.run.cycle == 1 and campaign.run.oaths.is_empty() and campaign.run.blueprints.is_empty() and campaign.legacy.oath_archive.has("SWORE"),
		"Next expedition retains its archive and earns combat effects anew")


func verify_watch_deadline(field) -> void:
	field.combat.clear_enemies()
	var schedule: Array = field.spawner.schedule
	var boss_index := schedule.find_custom(func(row): return row[3])
	var expects_boss: bool = field.manifest.id in ["ossuary_hunt", "sandstone", "root_keep", "obsidian_wall"]
	check((boss_index >= 0) == expects_boss, "%s boss schedule" % field.manifest.id)
	field.spawner.cursor = schedule.size()
	field.step_guard(1./60.)
	check(field.night, "Clearing every enemy early cannot skip the watch")
	if expects_boss:
		field.spawner.cursor = boss_index
		if field.manifest.id == "ossuary_hunt":
			check(absf(schedule[boss_index][0] - 61.2) < .01, "The ossuary champion arrives around the first minute")
		else:
			check(field.scheduled_spawn(schedule[boss_index][1], schedule[boss_index][2]), "Spawn the authored boss before dawn")
			field.spawner.cursor += 1
	var foe = field.combat.spawn(field.combat.Enemy.MOTH, 0)
	foe.position = field.fire_point
	var shade = field.combat.spawn(field.combat.Enemy.SHADE, 0)
	shade.position = field.player + Vector2.LEFT * 10.
	field.combat.enemy_sys.prepare_enemy_attack(shade, shade.TARGET_PLAYER, field.player)
	shade.tell = .001
	var hp_before: float = field.combat.player_hp
	var fire_before: float = field.fire_hp
	var kills_before: int = field.combat.enemy_sys.kills
	field.night_age = field.watch_length - .005
	field.step_guard(.02)
	check(field.night and foe.dawn_burn_left > 0. and foe.burned > 0. and foe.lit, "A surviving moth visibly ignites before it can hit the hearth")
	field.step_guard(.25)
	campaign.present(.25)
	check(shade.tell == 0. and shade.lit and field.combat.player_hp == hp_before, "Dawn reveals a shade and cancels its imminent hit")
	check(campaign.lighting.marks.elements.flames.visible_instance_count >= 2, "The renderer places flames on the surviving enemies")
	check(not foe.removed and foe.health < foe.max_health and field.fire_hp == fire_before, "Sunlight drains the harmless enemy over time")
	for tick in 55:
		field.step_guard(1./60.)
	check(foe.removed and field.combat.enemy_sys.kills == kills_before, "Sunlight consumes the enemy without a combat kill")
	if expects_boss:
		var boss = field.active_boss()
		check(field.night and boss != null and field.combat.count_enemies() == 1, "Only the named boss survives dawn in %s" % field.manifest.id)
		if boss != null:
			campaign._refresh_hud()
			check(boss.dawn_burn_left == 0. and boss.age > 0. and campaign.chronicle.phase_text.text == "长夜未尽"
				and "击败首领" in campaign.chronicle.chapter.text and campaign.chronicle.boss_plate.visible, "Boss combat and its persistent objective continue after timeout")
			if field.manifest.id == "ossuary_hunt":
				boss.position = field.fire_point + Vector2.RIGHT * 8.
				field.combat.enemy_sys.prepare_enemy_attack(boss, boss.TARGET_FIRE, field.fire_point)
				boss.tell = .001
				field.step_guard(.02)
				check(field.fire_hp < fire_before, "The surviving champion can still strike the hearth")
			field.combat.damage_enemy(boss, boss.max_health * 10., true, true)
			field.step_guard(.02)
	check(not field.night and field.combat.count_enemies() == 0, "The cleared watch opens the dawn transition")


func verify_exploration_and_gifts() -> void:
	campaign.continue_cycle()
	var events = campaign.discoveries
	var g := InputEventKey.new()
	g.physical_keycode = KEY_G
	g.pressed = true
	for i in 4:
		if not campaign.Sites.index_of(events.HOME[i]) in campaign.visited_camps:
			place(events.PLACES[i][1])
			check(events.nearest() != i,"Future discovery must stay dormant")
			campaign.select_site(campaign.Sites.index_of(events.HOME[i]))
		place(events.PLACES[i][1])
		world._unhandled_input(g)
		check(is_instance_valid(events.overlay),"G opens the discovery at site %d" % i)
		if not is_instance_valid(events.overlay):
			continue
		var buttons = events.overlay.find_children("*","Button",true,false)
		buttons[0].pressed.emit()
		if i == 0 or i == 2:
			var forge = events.overlay
			check(not forge.reroll_available and forge.forging,"Discovery automatically engraves its promised inscription")
			var id = forge.forced if i==0 else forge.offers[0]
			forge.chosen.emit(id)
			check(id in campaign.run.oaths,"The discovery oath is active")
		check(events.spent.has(i) and not campaign.modal_open(),"Discovery resolves once and returns to travel")
	for i in range(4,events.PLACES.size()):
		campaign.select_site(campaign.Sites.index_of(events.HOME[i]))
		place(events.PLACES[i][1])
		world._unhandled_input(g)
		check(is_instance_valid(events.overlay),"New discovery %d can be investigated" % i)
		if is_instance_valid(events.overlay):
			var buttons = events.overlay.find_children("*","Button",true,false)
			buttons[1].pressed.emit()
			check(events.spent.has(i) and not campaign.modal_open(),"Discovery resolves %d" % i)
	campaign.select_site(0)
	var field = campaign.current
	place(field.manifest.fire)
	field.fire_hp = 42.
	field.oil = 50.
	campaign.run.relics.assign(["巡夜油芯"])
	prepare_watch_ring()
	check(campaign.begin_night(),"Can start night after road events")
	check(field.combat.ally != null and field.fire_hp == 82. and field.oil == 66. and is_equal_approx(campaign.run.speed_bonus,.15),
		"Rations, patrol, curse and wick apply to the next night")
	campaign.legacy.xp = campaign.legacy.threshold()-1
	field.scheduled_spawn(0,0)
	var foe = field.combat.enemies.back()
	field.combat.damage_enemy(foe,10000.)
	campaign.step(.01)
	check(not campaign.training,"The kill cue precedes the level-up panel")
	campaign.step(.12)
	check(is_instance_valid(campaign.training),"Killing an enemy opens permanent training")
	var picked: String = campaign.legacy.lesson_offers()[0]
	if campaign.training:
		while campaign.training.presenting: await process_frame
		campaign.training.choose(picked)
	check(campaign.legacy.strength(picked)==1,"Training immediately grants the selected item")
	await create_timer(.28).timeout
	check(not campaign.modal_open(), "The selected card's stamp releases the campsite")
	field.hurt_fire(1000.)
	check(campaign.failed,"Fire extinguished ends the expedition")
	campaign.retry()
	check(campaign.chapter==0 and campaign.legacy.strength(picked)==0 and "NEAR" in campaign.run.oaths,"Failure restores the point before night, including its active oath")
	check(campaign.run.ally and campaign.run.speed_bonus > 0.,"Pre-watch allies and risks return after failure")


func verify_relics() -> void:
	campaign.restart_run()
	campaign.select_site(1)
	var field = campaign.current
	campaign.run.relics.assign(["寒铁护心","灯油石瓶","残薪灰钵","长夜断笛"])
	var hp: float = field.combat.player_hp_max
	var bone: int = campaign.run.bone
	var embers: int = campaign.run.embers
	var stash = campaign.works[1].caches[0]
	place(field.manifest.cache[0][0])
	check(campaign.collect(0) and campaign.run.bone == bone + stash.bone + 3 and campaign.run.embers == embers + stash.embers + 4,"Ash bowl salvage bonus")
	place(field.manifest.fire)
	prepare_watch_ring()
	check(campaign.begin_night() and field.combat.player_hp_max == hp + 20. and field.combat.xp == 6,"Equipped relics applied when entering the watch")
	var oil: float = field.oil
	field.step_guard(.5)
	check(is_equal_approx(field.oil,oil-1.25*.5*.7),"Flask reduces lamp use by thirty percent")
	field.finish_guard(true)
	campaign.step(campaign.RETREAT_SECONDS)
	if campaign.forge: campaign._receive_oath(campaign.forced_oath())
	campaign.step(campaign.DAWN_SECONDS)
	prepare_watch_ring()
	check(campaign.begin_night() and field.combat.player_hp_max == hp + 20. and field.combat.xp == 12,"Second night reapplies flute without stacking max health")

func verify_jaw_echo() -> void:
	# Spend any permanent lesson earned from the previous camp's flute.
	campaign.step(.01)
	if campaign.training:
		while campaign.training.presenting: await process_frame
		campaign.training.choose(campaign.training.order[0])
		await create_timer(.28).timeout
	campaign.restart_run()
	campaign.chapter = 1
	check(campaign.travel_to_site(1), "The chapter two fixture uses an unlocked camp")
	var f = campaign.current
	var works = campaign.works[1]
	var hearth: Vector3 = works.fire.global_position
	var ray := PhysicsRayQueryParameters3D.create(hearth+Vector3.UP*12.,hearth+Vector3.UP*.4,1,[world.walker.get_rid()])
	check(world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),"The skull camp needs open sky above its fire")
	place(f.manifest.cache[0][0])
	campaign.collect(0)
	place(f.manifest.sites[0][1])
	check(campaign.repair_installation(0) and works.jaw_line.visible,"Fitting the old rope should connect the skull and winding post")
	check(not f.ring_jaw(),"The bone cannot be rung in daylight")
	place(f.manifest.fire)
	prepare_watch_ring()
	campaign.begin_night()
	campaign.step(.016)
	if campaign.training:
		while campaign.training.presenting: await process_frame
		campaign.training.choose(campaign.training.order[0])
		await create_timer(.28).timeout
	check(not f.ring_jaw(),"Ringing the skull requires reaching the winch")
	place(f.manifest.sites[0][1])
	var old_binding := InputEventKey.new()
	old_binding.physical_keycode = KEY_R
	old_binding.keycode = KEY_R
	old_binding.pressed = true
	check(not campaign.handle(old_binding) and f.echo_age < 0., "R cannot operate the winch")
	var key := InputEventMouseButton.new()
	key.button_index = MOUSE_BUTTON_RIGHT
	key.pressed = true
	campaign.handle(key)
	check(f.echo_age==0. and not f.ring_jaw(),"Right-click rings once per recovery period")
	# This fixture exercises the echo reaction itself, independent of the
	# encounter's live spawn routing conditions.
	var walker := Enemy.new()
	walker.kind = Enemy.CRAWLER
	f.combat.add_child(walker)
	f.combat.enemies.append(walker)
	var moth := Enemy.new()
	moth.kind = Enemy.MOTH
	f.combat.add_child(moth)
	f.combat.enemies.append(moth)
	walker.position = f.echo_center + Vector2.RIGHT*8.*f.UNITS
	moth.position = walker.position
	walker.tell = .3
	f._step_echo(.25)
	check(walker.stagger==0.,"The impulse must travel before it hits")
	f._step_echo(.6)
	check(walker.stagger>1. and walker.tell==0. and moth.stagger==0.,"A ground target is interrupted when the wave arrives")
	f.hurt_fire(1000.)
	campaign.retry()
	check(campaign.current.echo_age<0. and campaign.current.echo_cooldown==0.,"New expedition clears the bone impulse")

func place(at: Vector2) -> void:
	world.walker.place_at(at)
	campaign.step(1./60.)


func check(value: bool,label: String) -> void:
	if not value:
		problems += 1
		printerr(label)
