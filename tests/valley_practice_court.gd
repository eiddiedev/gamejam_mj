extends SceneTree
## Exercise the actual court scene, real hits, independent timers and the card buttons.
const FRAME := 1.0 / 60.0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func key_event(code: Key, down := true) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	return event

func mouse_at(point: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event

func run() -> void:
	var profile := OS.get_cache_dir().path_join("practice-court-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE",profile)
	var sentinel := FileAccess.open(profile,FileAccess.WRITE)
	sentinel.store_string("campaign untouched")
	sentinel.close()
	var scene = load("res://scenes/valley/PracticeCourt.tscn").instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.walker.set_physics_process(false)
	await physics_frame
	var field = scene.field
	var campaign = scene.campaign
	var kinds := {}
	var bosses := {}
	for i in field.occupants.size():
		var occupant = field.occupants[i]
		check(is_instance_valid(occupant), "Occupied monster station %d" % i)
		if not is_instance_valid(occupant): continue
		kinds[occupant.kind] = true
		if not occupant.boss_title.is_empty(): bosses[occupant.boss_title] = true
		check(field.homes[i].is_equal_approx(occupant.position), "At original spawn point")
	check(kinds.size() == 7 and bosses.size() == 4 and field.titles.size() == 10, "Seven species and four named boss fights")
	check_herald_size(scene)
	check(campaign.legacy.levels.is_empty(), "Starts without learned gear")
	for tick in 680: field.step_guard(FRAME)
	for i in field.occupants.size():
		check(field.homes[i].is_equal_approx(field.occupants[i].position), "Dormant creatures stay in their own stations")

	# Exercise the same frame and input handlers used in the visible court.
	var mouse_motion := InputEventMouseMotion.new()
	mouse_motion.position = Vector2(15., 15.)
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT]:
		scene.walker.travel = direction
		for frame in 45:
			scene.walker.animate(direction * 3.0 * FRAME, FRAME)
			scene._unhandled_input(mouse_motion)
			scene._physics_process(FRAME)
		check(field.aim.dot(direction) > .999, "A stationary cursor cannot steer the court watcher during keyboard travel")
	scene.walker.travel = Vector2.ZERO

	var crawler = field.occupants[0]
	var target: Vector2 = crawler.position
	scene.walker.place_at_world(field.floor_at(target + Vector2.DOWN * 44.))
	field.player = field.field_point(scene.walker.global_position)
	scene.update_camera(0.)
	var cursor: Vector2 = scene.camera.unproject_position(field.floor_at(target,.6))
	scene._unhandled_input(mouse_at(cursor,true))
	check(campaign.aim_locked, "Left mouse starts the production sword")
	scene._unhandled_input(mouse_at(cursor,false))
	for tick in 22: field.step_guard(FRAME)
	check(crawler.health < crawler.max_health, "Left mouse release hits the targeted creature")
	root.push_input(key_event(KEY_TAB), true)
	root.push_input(key_event(KEY_TAB, false), true)
	check(root.gui_get_focus_owner() != null, "Tab reaches the practice toolbar without a mouse")
	if root.gui_get_focus_owner(): root.gui_get_focus_owner().release_focus()
	var actor: PlayerCombat = field.combat.player_sys
	var reach := actor.sword_reach(false, 1)
	for gap: float in [field.SWORD_STEP_LIMIT * .75, field.SWORD_STEP_LIMIT, field.SWORD_STEP_LIMIT + 5.0]:
		for frame in 90: actor.tick(FRAME, field.combat.enemies)
		scene.walker.place_at_world(field.floor_at(target + Vector2.DOWN * (reach + gap)))
		field.player = field.field_point(scene.walker.global_position)
		crawler.position = target
		crawler.health = crawler.max_health
		var start: Vector2 = field.player
		scene._unhandled_input(key_event(KEY_J))
		scene._unhandled_input(key_event(KEY_J, false))
		check(field.player.is_equal_approx(start), "A manual swing starts without teleporting")
		for frame in 40: actor.tick(FRAME, field.combat.enemies)
		var distance := start.distance_to(field.player)
		if gap <= field.SWORD_STEP_LIMIT:
			check(absf(distance - gap) < .1 and crawler.health < crawler.max_health,
				"A reachable edge target receives the cut after a short step: gap %.2f, travel %.2f" % [gap, distance])
		else:
			check(distance < gap and is_equal_approx(crawler.health, crawler.max_health), "A distant target stays beyond the swing")
	for frame in 90: actor.tick(FRAME, field.combat.enemies)
	var press_j := key_event(KEY_J)
	root.push_input(press_j, true)
	for frame in 30: actor.tick(FRAME, field.combat.enemies)
	var repeat_j := key_event(KEY_J)
	repeat_j.echo = true
	root.push_input(repeat_j, true)
	scene._unhandled_input(mouse_at(cursor, false))
	check(actor.charge_started and actor.charge_seconds >= .42 and actor.strike_clock < 0.,
		"Holding J winds the blade despite key repeat or an unrelated mouse release")
	root.push_input(key_event(KEY_J, false), true)
	check(actor.strike_heavy and actor.strike_clock >= 0., "Releasing J in the court starts a heavy cut")
	scene.visit_station(0)
	var originals := [crawler.get_instance_id(), field.occupants[6].get_instance_id()]
	field.combat.damage_enemy(crawler,99999,true,true)
	for tick in 30: field.step_guard(FRAME)
	field.combat.damage_enemy(field.occupants[6],99999,true,true)
	for tick in 29: field.step_guard(FRAME)
	check(field.occupants[0] == null and field.occupants[6] == null, "No premature respawn")
	field.step_guard(FRAME)
	check(is_instance_valid(field.occupants[0]) and field.occupants[0].get_instance_id() != originals[0], "Crawler respawns at one second")
	check(field.occupants[6] == null, "Boss respawn timer runs independently")
	for tick in 30: field.step_guard(FRAME)
	check(field.occupants[6].get_instance_id() != originals[1] and field.occupants[6].position.is_equal_approx(field.homes[6]), "Boss respawns at home")
	check(field.occupants[6].max_health > 700 and field.occupants[6].health == field.occupants[6].max_health, "Revived boss retains full campaign health")

	# Exercise the same entrance, click guard and receipt animation a player sees.
	scene.open_button.pressed.emit()
	var menu = campaign.training
	var reachable := {}
	var gear_count: int = menu.Lessons.FORMS.size()
	var page_count := ceili(gear_count / 3.)
	for page in page_count:
		while menu.presenting: await process_frame
		check(menu.order.size() == 3, "Each initial page offers three choices")
		for id in menu.order: reachable[id] = true
		menu._input(key_event(KEY_TAB))
	check(reachable.size() == gear_count and reachable.has_all(menu.Lessons.FORMS.keys()), "Every upgrade line is reachable through the card pages")
	while menu.presenting or Time.get_ticks_msec() <= menu.accept_click_at: await process_frame
	var card: Button = menu.cards["ring"]
	var midpoint := card.get_global_rect().get_center()
	root.push_input(mouse_at(midpoint,true),true)
	root.push_input(mouse_at(midpoint,false),true)
	check(campaign.legacy.strength("ring") == 1, "Pointer click selects the actual ring card")
	while menu.locked: await process_frame
	check(campaign.training == menu, "Can select more than one card in the same visit")
	menu._input(key_event(KEY_ESCAPE))
	check(campaign.training == null, "Escape immediately returns to the court")
	await process_frame
	Engine.set_meta("vigil_original_feedback",true)
	scene._unhandled_input(key_event(KEY_U))
	menu = campaign.training
	for gear in ["ring","lamp","spark","blade","vitality"]:
		while campaign.legacy.strength(gear) < menu.Lessons.MAX_RANK:
			for page in page_count:
				if menu.order.has(gear): break
				menu.cycle_page()
			if not menu.order.has(gear):
				check(false, "Card unavailable before reaching maximum rank: " + gear)
				break
			menu.choose(gear)
	check(campaign.legacy.fully_trained() and campaign.legacy.levels.size() == 5 and campaign.training == null, "Five items can reach maximum rank together")
	check(is_equal_approx(field.combat.player_hp_max,280.), "The court applies the pendant's health cap to the watcher")
	await process_frame
	scene.reset_gear()
	check(campaign.legacy.levels.is_empty() and campaign.legacy.eligible().size() == gear_count, "Can start a different build")
	check(is_equal_approx(field.combat.player_hp_max,100.), "Resetting the practice loadout restores the starting health cap")
	for id in field.occupants: field.combat.damage_enemy(id,99999,true,true)
	for tick in 60: field.step_guard(FRAME)
	check(field.combat.enemies.size() == 10 and field.night and not field.ended, "Every species revives together without ending the practice")
	check(FileAccess.get_file_as_string(profile) == "campaign untouched", "User campaign save remains byte-identical")
	DirAccess.remove_absolute(profile)
	scene.queue_free()
	await process_frame
	await process_frame
	if failures == 0: print("Practice court: 10 stations, independent 1s respawns, native sword and mouse upgrade, full-rank build and reset passed.")
	quit(1 if failures > 0 else 0)

func check_herald_size(scene) -> void:
	var field = scene.field
	var herald = field.occupants.back()
	var figures = scene.campaign.lighting.figures
	figures.sync(0.)
	var rig: Node3D = figures.actors[herald].root
	var previous_scale := 1.76 * 1.16
	check(rig.scale.is_equal_approx(Vector3.ONE * previous_scale * 2.), "Final boss is twice its previous size on all three axes")
	check(is_equal_approx(rig.global_position.y, field.floor_at(herald.position,.014).y), "Herald's feet stay anchored to the stage")
	check(is_equal_approx(herald.radius,30.) and is_equal_approx(field.occupants[6].radius,15.), "Only the herald gains the larger footprint")
	var sword = field.combat.player_sys
	var reach: float = sword.sword_reach(false,1)
	var cone: float = sword.sword_cone(false,1)
	var near_edge: Vector2 = herald.position - Vector2.RIGHT*(reach+herald.radius-1.)
	check(sword.sword_targets(field.combat.enemies,near_edge,Vector2.RIGHT,reach,cone).has(herald), "Sword hits the exposed edge of the larger body")
	check(not sword.sword_targets(field.combat.enemies,near_edge-Vector2.RIGHT*2.,Vector2.RIGHT,reach,cone).has(herald), "Sword stops beyond the body's edge")
