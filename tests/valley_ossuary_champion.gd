extends SceneTree
## Exercise the champion from the actual stage-two wave, including normal sword input.
const FRAME := 1. / 60.
var world
var field
var arena: Vector2
var approach: Vector2
var failures := 0
var melee_contacts := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func champion():
	field.combat.clear_enemies()
	field.begin_guard(1)
	var waves = field.spawner
	for i in waves.schedule.size():
		var row: Array = waves.schedule[i]
		if row[3]:
			waves.cursor = i
			waves.release(row[0], field.scheduled_spawn)
			for foe in field.combat.enemies:
				if not foe.boss_title.is_empty():
					foe.position = arena + approach * 54.
					return foe
	return null

func position_player(at: Vector2) -> void:
	world.walker.place_at_world(field.floor_at(at))
	field.player = field.field_point(world.walker.global_position)
	field.aim = approach

func measure_light_hits(rear: bool) -> int:
	var foe = champion()
	check(foe != null, "The authored giant-bone watch releases its named champion")
	if foe == null: return 0
	foe.facing = approach if rear else -approach
	var actor = field.combat.player_sys
	for tick in 90: actor.tick(FRAME, field.combat.enemies)
	var hits := 0
	while not foe.removed and hits < 48:
		position_player(arena)
		var health: float = foe.health
		check(field.combat.slash(), "A light sword input is accepted")
		for tick in 90:
			actor.tick(FRAME, field.combat.enemies)
			if actor.slash_left <= 0.0: break
		check(foe.health < health, "Each measured swing really connects")
		hits += 1
	print("Ossuary champion: hp=%.1f, rear=%s, light_hits=%d" % [foe.max_health, rear, hits])
	return hits

func run() -> void:
	var profile := OS.get_cache_dir().path_join("ossuary-champion-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()])
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	var campaign = world.campaign
	campaign.guide.enabled = false
	campaign.guide.close_story()
	campaign.chapter = campaign.Sites.index_of("ossuary_hunt")
	campaign.select_site(campaign.chapter)
	field = campaign.current
	campaign.run.oaths.assign(["SWORE"])
	arena = field.to_field(field.manifest.approaches[0][1])
	position_player(arena)
	for dir: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		if field.motion_against_world(arena, dir * 110., 15.).distance_to(arena) > 109. and field.sword_reaches(arena, arena + dir * 95.):
			approach = dir
			break
	check(not approach.is_zero_approx(), "Open approach to giant-bone camp")
	var front := measure_light_hits(false)
	var back := measure_light_hits(true)
	check(front >= 30 and front <= 40, "A fresh boss withstands several full combos at its shield")
	check(back >= 15 and back <= 21 and back <= front * 0.6, "Rear attacks reward positioning without ending the fight in one combo")
	var foe = champion()
	if foe != null:
		await verify_counterplay(foe)
	verify_early_loadout()
	world.free()
	if FileAccess.file_exists(profile):
		DirAccess.remove_absolute(profile)
	print("Ossuary champion failures: ", failures)
	quit(int(failures > 0))

func verify_counterplay(foe) -> void:
	position_player(arena)
	var fight = field.combat
	var actor = fight.player_sys
	var enemies = fight.enemy_sys
	for tick in 90: actor.tick(FRAME, fight.enemies)
	foe.position = arena + approach * 74.
	foe.facing = -approach
	foe.cooldown = 0.
	enemies.step_enemy(foe, FRAME)
	check(foe.attack_target == foe.TARGET_PLAYER, "The boss can threaten a player fighting at sword reach")
	check(fight.slash(), "Start a frontal light swing during the wind-up")
	var health: float = fight.player_hp
	var contacts := 0
	for tick in 95:
		var previous: float = fight.player_hp
		actor.tick(FRAME, fight.enemies)
		enemies.step_enemy(foe, FRAME)
		if fight.player_hp < previous: contacts += 1
	check(foe.health < foe.max_health and fight.player_hp < health and contacts == 1, "A frontal light hit deals damage while the telegraphed slam completes once")
	print("Ossuary exchange: player contacts=", contacts, ", player hp=", fight.player_hp)
	position_player(arena)
	foe.position = arena + approach * 51.
	enemies.prepare_enemy_attack(foe, foe.TARGET_PLAYER, arena)
	foe.attack_pose = 0.
	var target_hp: float = fight.player_hp
	position_player(foe.position + approach * 65.)
	for tick in 72: enemies.step_enemy(foe, FRAME)
	check(fight.player_hp == target_hp, "Crossing behind the raised shield evades the committed blow")
	position_player(arena)
	foe.position = arena + approach * 58.
	foe.attack_pose = 0.
	enemies.prepare_enemy_attack(foe, foe.TARGET_PLAYER, arena)
	var boss_hp: float = foe.health
	fight.start_charge()
	for tick in 27: actor.tick(FRAME, fight.enemies)
	check(fight.release_attack() and actor.strike_heavy, "A charged left-click releases a heavy cut")
	for tick in 13:
		actor.tick(FRAME, fight.enemies)
		enemies.step_enemy(foe, FRAME)
	check(foe.health < boss_hp and foe.tell > 0. and foe.attack_target == foe.TARGET_PLAYER, "The heavy cut hurts the champion without cancelling its slam")
	check(foe.stagger == 0. and foe.hit_hold == 0. and foe.knock.is_zero_approx(), "Weapon impact leaves the champion free to act")
	var figures = world.campaign.lighting.figures
	figures.sync(0.)
	check(not figures.actors[foe].has("echo_cooldown"), "The champion does not emit a colored wound mark")
	var boss_paint: StandardMaterial3D = figures.actors[foe].material
	check(is_equal_approx(boss_paint.emission_energy_multiplier, .22), "The struck champion keeps its resting emission")
	foe.position = field.echo_center + Vector2.RIGHT * 60.
	enemies.prepare_enemy_attack(foe, foe.TARGET_FIRE, field.fire_point)
	field.combat.towers[0].install("barricade", 1, 160.)
	position_player(field.combat.towers[0].position)
	check(field.ring_jaw(), "The repaired jaw can be rung during the duel")
	for tick in 100: field._step_echo(FRAME)
	check(foe.tell == 0. and foe.stagger >= 1.6 and foe.sundered > 1.6, "The jaw cancels the slam and exposes the shield for follow-up attacks")
	var hud = world.campaign.chronicle
	hud.set_notice("断剑骸将", "警告")
	hud.bulletin.show()
	hud.refresh(field, "", "", "", 1, false, true, "", 0.)
	check(hud.boss_plate.visible and not hud.boss_plate.get_rect().intersects(hud.bulletin.get_rect()), "An arrival warning keeps the boss health bar visible and separate")
	fight.clear_enemies()
	var soldier = fight.spawn(fight.Enemy.COLOSSUS, 0)
	soldier.position = arena + approach * 48.
	position_player(arena)
	enemies.prepare_enemy_attack(soldier, soldier.TARGET_PLAYER, arena)
	actor.strike_facing = approach
	actor.strike_heavy = true
	actor.resolve_cut(fight.enemies)
	figures.sync(0.)
	check(figures.actors[soldier].has("echo_cooldown"), "The ordinary hammer soldier still emits its wound mark")
	var soldier_paint: StandardMaterial3D = figures.actors[soldier].material
	check(soldier.health < soldier.max_health and soldier.tell == 0. and soldier.stagger > 0., "An ordinary hammer soldier still flinches from the same heavy cut")
	check(soldier_paint.emission_energy_multiplier > .11, "The ordinary hammer soldier still flashes on impact")
	await process_frame

func verify_early_loadout() -> void:
	var campaign = world.campaign
	campaign.legacy.levels = {"ring":1, "spark":1}
	var foe = champion()
	if foe == null:
		check(false, "Start the equipped duel from the scheduled champion")
		return
	var fight = field.combat
	fight.player_hp = fight.player_hp_max
	position_player(arena)
	foe.facing = -approach
	var actor = fight.player_sys
	fight.melee_contact.connect(func(_at, _direction, _weight, _armored, _heavy): melee_contacts += 1)
	for tick in 1800:
		var towards: Vector2 = foe.position - field.player
		field.aim = towards.normalized()
		if foe.attack_target == foe.TARGET_PLAYER and foe.tell > 0.0 and foe.tell <= .20 and actor.dash_left <= 0.0:
			fight.dash()
		if towards.length() > 74.:
			field.player = field.move_watcher_in_world(field.player, field.aim * 90. * FRAME, 12.)
		if towards.length() <= 94. and actor.slash_left <= 0. and actor.strike_clock < 0.:
			fight.slash()
		field.step_guard(FRAME)
		if field.ended or not field.night: break
		if foe.removed:
			var elapsed := (tick + 1) * FRAME
			print("Early ring + flint duel: %.2fs, %d connected light swings, watcher hp %.1f" % [elapsed, melee_contacts, fight.player_hp])
			check(melee_contacts >= 7 and elapsed >= 5., "Early equipment still leaves time for a real exchange")
			return
	check(false, "The early sword, ring and flint can finish the duel")
