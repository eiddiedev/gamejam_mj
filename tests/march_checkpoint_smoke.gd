extends SceneTree

const BATTLE_TILE_PATH := "res://scenes/levels/BaseBattleLevel.tscn"
const Checkpoint = preload("res://scripts/campaign/MarchCheckpoint.gd")
const Enemy = preload("res://scripts/entities/EnemyController.gd")
const STEP := 1.0 / 60.0

var regions: Array[Node2D] = []
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var run_state := root.get_node("RunState")
	run_state.start_new()
	var battle_tile := load(BATTLE_TILE_PATH) as PackedScene
	for biome in 4:
		var battle := battle_tile.instantiate() as Node2D
		battle.biome = biome
		battle.march_mode = true
		battle.march_present = biome == 0
		battle.position.x = biome * 1400.0
		root.add_child(battle)
		battle.set_physics_process(false)
		regions.append(battle)
	if not test_transfer():
		expect(false, "owner transfer test reached its end")
	if not test_restore(run_state):
		expect(false, "checkpoint test reached its end")
	if not test_fieldworks(run_state):
		expect(false, "fieldworks test reached its end")
	for battle in regions:
		battle.scenery.impact.clear_night_effects()
		battle.queue_free()
	regions.clear()
	# The audio mixer releases stopped playbacks on its own real-time thread.
	var settle := Time.get_ticks_msec() + 300
	while Time.get_ticks_msec() < settle:
		await process_frame
		OS.delay_msec(8)
	print("March tile lifecycle and checkpoint: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


func test_transfer() -> bool:
	var valley := regions[0]
	var plateau := regions[1]
	expect(valley.scenery.combat_camera == null and valley.shade == null and not plateau.hud.visible,
		"march tiles leave camera, tint and HUD ownership to the march")
	var requests: Array[bool] = []
	valley.march_advance_requested.connect(func(): requests.append(true))
	plateau.march_advance_requested.connect(func(): requests.append(false))
	plateau.request_night()
	valley.request_night()
	expect(requests == [true] and not valley.night, "only the active tile forwards the player's night request")
	valley.hud.set_march_status(0, "Valley", "Fire", false, 5.0, true, Vector2.ZERO, Vector2.ZERO, PackedVector2Array())
	valley.hud.toggle_march_map()
	expect(not valley.can_receive_battle_input(), "an open route overview consumes battle input")
	valley.hud.toggle_march_map()
	valley.oil = 77.0
	valley.combat.player_hp = 62.0
	valley.combat.enemy_sys.xp = 8
	valley.perks["edge"] = 1
	valley.aim = Vector2.RIGHT
	valley.march_motion = unrestricted_motion
	plateau.march_motion = unrestricted_motion
	var start: Vector2 = valley.player
	expect(valley.combat.dash(), "the dash can use march movement")
	valley._physics_process(STEP)
	var stride: Vector2 = valley.player - start
	plateau.player = valley.player - Vector2(250, 0)
	var local_entry: Vector2 = plateau.player
	valley.march_transfer_watcher(plateau)
	valley.march_present = false
	plateau.march_present = true
	plateau._physics_process(STEP)
	valley.scenery.puppets.sync(STEP)
	plateau.scenery.puppets.sync(STEP)
	var valley_model: Node3D = valley.scenery.puppets.actors[valley.combat.watcher].root
	var plateau_model: Node3D = plateau.scenery.puppets.actors[plateau.combat.watcher].root
	expect(stride.x > 5.0 and plateau.player.x > local_entry.x and plateau.player.x < local_entry.x + 50.0,
		"crossing tiles in a dash preserves its progress and destination in translated coordinates")
	expect(plateau.combat.player_hp >= 62.0 and plateau.oil == 77.0 and plateau.perks.edge == 1 and plateau.combat.xp == 8,
		"player-owned progression, health and lamp follow the active tile")
	expect(not valley_model.visible and plateau_model.visible and valley.audio_sys.ambience.stream_paused,
		"only the active player rig and ambient audio remain enabled")
	valley.march_begin_night(0, false, false)
	plateau.march_world_night = true
	var remote_health: float = valley.combat.player_hp
	valley._physics_process(1.1)
	plateau._physics_process(0.5)
	expect(valley.fire_hp < 100.0 and valley.combat.count_enemies() == 1 and valley.oil == 77.0,
		"remote defense spawns waves and consumes hearth fire while the absent player uses no oil")
	expect(plateau.fire_hp == 100.0 and is_equal_approx(plateau.oil, 76.625) and plateau.combat.count_enemies() == 0,
		"global night consumes only the active lantern and the defending hearth")
	expect(not valley.combat.hurt_player(10.0, valley.player) and valley.combat.player_hp == remote_health,
		"a remote tile cannot hit or regenerate the absent player")
	var resolved: Array[bool] = []
	valley.march_resolved.connect(func(won: bool): resolved.append(won))
	valley.hurt_fire(100.0)
	valley.hurt_fire(1.0)
	valley._physics_process(STEP)
	expect(resolved == [false] and not valley.ended and valley.combat.count_enemies() == 0,
		"remote defeat resolves once, clears attackers and leaves results with the director")
	valley.march_end_night()
	plateau.march_end_night()
	valley.march_begin_night(0, false, false)
	valley.spawner.release(59.0, valley.spawn_arrival)
	valley.combat.clear_enemies()
	valley._physics_process(STEP)
	valley._physics_process(STEP)
	expect(resolved == [false, true] and not valley.ended,
		"a retried defense with a clear schedule emits exactly one success")
	valley.march_present = true
	valley.combat.enemy_sys.xp = valley.rank_target
	valley.open_night_perks()
	expect(not valley.perk_open, "an XP threshold on the last enemy leaves the dawn transition in control")
	valley.march_present = false
	valley.march_end_night()
	return true


func test_restore(run_state: Node) -> bool:
	var valley := regions[0]
	var owner := regions[1]
	var keep := regions[2]
	var wall := regions[3]
	expect(valley.combat.build(0, "brazier") and owner.combat.build(3, "oil"), "test defenses built during daylight")
	var brazier = valley.combat.towers[0]
	var oil_trough = owner.combat.towers[3]
	brazier.health -= 22.0
	brazier.lit = false
	brazier.cooldown = 0.5
	oil_trough.spent = true
	owner.fire_hp = 67.0
	owner.oil = 48.0
	owner.lantern_on = false
	owner.combat.player_hp = 56.0
	owner.combat.player_hp_max = 110.0
	owner.combat.player_sys.dash_left = 0.92
	owner.combat.enemy_sys.xp = 12
	owner.perks["lamp"] = 1
	owner.supplies[0].available = false
	keep.bridge_closed = 1
	keep.bridge_cooldown = 8.5
	wall.crystals[0].hp = 21.0
	valley.clock = 21.0
	var embers: int = run_state.embers
	var bone: int = run_state.bone
	var snapshot := Checkpoint.new()
	snapshot.capture(regions, 1, run_state)
	owner.march_begin_night(0, false, false)
	owner._physics_process(1.1)
	brazier.clear()
	oil_trough.spent = false
	owner.oil = 2.0
	owner.lantern_on = true
	owner.combat.player_hp = 4.0
	owner.combat.player_hp_max = 130.0
	owner.combat.player_sys.dash_left = 0.0
	owner.combat.enemy_sys.xp = 99
	owner.perks["lamp"] = 3
	owner.supplies[0].available = true
	owner.supplies[1].available = false
	keep.bridge_closed = 0
	keep.bridge_cooldown = 0.0
	wall.crystals[0].hp = 0.0
	valley.clock = 82.0
	run_state.embers = 7
	run_state.bone = 0
	owner.march_end_night()
	expect(snapshot.restore(regions, 1, run_state), "checkpoint accepts the previously saved physical owner")
	expect(run_state.embers == embers and run_state.bone == bone and owner.fire_hp == 67.0 and valley.clock == 21.0,
		"currency, hearth and ambient time return to their pre-night values")
	expect(brazier.kind == "brazier" and brazier.health == 73.0 and not brazier.lit and brazier.cooldown == 0.5 and oil_trough.spent,
		"a destroyed fixture returns in its previous condition with the other fixture state intact")
	expect(not owner.supplies[0].available and owner.supplies[1].available and keep.bridge_closed == 1 and keep.collision.closed_bridge == 1 and keep.bridge_cooldown == 8.5 and wall.crystals[0].hp == 21.0,
		"picked-up supplies, bridges and crystal wear restore across the four regions")
	expect(owner.oil == 48.0 and not owner.lantern_on and owner.combat.player_hp == 56.0 and owner.combat.player_hp_max == 110.0,
		"player injury and lamp resources restore together")
	expect(owner.combat.xp == 12 and owner.perks.lamp == 1 and is_equal_approx(owner.combat.player_sys.dash_left, 0.92),
		"experience, perks and action cooldowns return to the saved day")
	owner.supplies[0].available = true
	owner.perks["lamp"] = 4
	expect(snapshot.restore(regions, 1, run_state) and not owner.supplies[0].available and owner.perks.lamp == 1,
		"a repeated retry restores the original values from an independent snapshot")
	return true


func test_fieldworks(run_state: Node) -> bool:
	var valley := regions[0]
	var plateau := regions[1]
	var keep := regions[2]
	run_state.embers = 100
	run_state.bone = 50
	valley.march_present = true
	plateau.march_present = false
	valley.open_build(3)
	valley.build_selected(1)
	expect(valley.combat.towers[3].level == 0 and run_state.embers == 100 and run_state.bone == 50,
		"a fixed kiln rejects the ballista option without taking supplies")
	valley.build_selected(0)
	valley.open_build(4)
	valley.build_selected(0)
	valley.open_build(6)
	valley.build_selected(2)
	plateau.march_world_night = true
	var night_purchase = plateau.combat.build(7, "brazier")
	plateau.march_world_night = false
	expect(not night_purchase and run_state.embers == 62 and run_state.bone == 34,
		"two brazier fixtures and one barricade fixture charge their normal price, and no build is sold at night")
	var kiln = valley.combat.towers[3]
	var alarm = valley.combat.towers[4]
	var capstan = valley.combat.towers[6]
	expect(kiln.site_trait == "kiln" and alarm.site_trait == "alarm" and capstan.site_trait == "capstan",
		"authored site traits survive construction")
	valley.march_world_night = true
	valley.combat.tick(12.0)
	expect(run_state.embers == 62, "an unassigned site earns no charcoal income during worldwide night")
	valley.march_present = false
	keep.march_present = true
	valley.march_begin_night(0, false, false)
	var walkers: Array[Enemy] = valley.combat.enemies
	valley.combat.tower_sys.step_slot(kiln, 11.9, 0.0, walkers)
	expect(run_state.embers == 62, "a defending kiln waits the full twelve seconds")
	valley.combat.tower_sys.step_slot(kiln, 0.11, 0.0, walkers)
	expect(run_state.embers == 65 and kiln.cooldown == 12.0,
		"a defending kiln delivers three embers on schedule with the watcher in another region")
	var shade: Enemy = valley.combat.spawn(Enemy.SHADE, 1)
	shade.position = alarm.position + Vector2(55.0, 0.0)
	shade.speed = 0.0
	valley.refresh_lights()
	expect(not valley.light_manager.is_position_lit(shade.position), "the alarm starts with a genuinely unlit shade in range")
	valley._physics_process(STEP)
	valley._physics_process(STEP)
	expect(shade.lit and shade.marked > 2.4 and alarm.cooldown > 5.9,
		"the alarm creates actual gameplay light and reveals and marks the shade")
	var near: Enemy = valley.combat.spawn(Enemy.CRAWLER, 0)
	var far: Enemy = valley.combat.spawn(Enemy.CRAWLER, 0)
	var flier: Enemy = valley.combat.spawn(Enemy.MOTH, 0)
	near.position = capstan.position + Vector2(45.0, 0.0)
	far.position = capstan.position + Vector2(70.0, 0.0)
	flier.position = capstan.position + Vector2(15.0, 0.0)
	valley.combat.tower_sys.step_slot(capstan, STEP, 0.0, walkers)
	expect(near.rooted >= 1.37 and near.knock.dot(near.position.direction_to(capstan.position)) > 40.0 and capstan.cooldown == 4.5,
		"the capstan pulls the closest eligible enemy toward the winch and roots it")
	expect(far.rooted == 0.0 and flier.rooted == 0.0 and flier.knock.is_zero_approx(),
		"a closer flying enemy and the farther ground enemy escape the pull")
	valley.march_end_night()
	return test_sluice(keep, run_state)


func test_sluice(keep: Node2D, run_state: Node) -> bool:
	const SLUICE := 3
	var at: Vector2 = keep.slot_points[SLUICE]
	var approach := sluice_approach(keep, SLUICE)
	expect(approach != Vector2.INF, "there is a walkable position within E range of the actual sluice")
	if approach == Vector2.INF:
		return true
	keep.player = approach
	keep.interact()
	expect(keep.open_slot == SLUICE, "daytime E opens the local sluice's repair menu")
	var embers: int = run_state.embers
	var bone: int = run_state.bone
	keep.build_selected(3)
	var sluice = keep.combat.towers[SLUICE]
	expect(sluice.site_trait == "sluice" and sluice.level == 1 and run_state.embers == embers - 11 and run_state.bone == bone - 6,
		"the built sluice charges its oil-tier material price")
	keep.march_begin_night(0, false, false)
	keep.lantern_on = false
	keep.oil = 0.0
	var walker: Enemy = keep.combat.spawn(Enemy.CRAWLER, 0)
	var flier: Enemy = keep.combat.spawn(Enemy.MOTH, 0)
	var outlier: Enemy = keep.combat.spawn(Enemy.CRAWLER, 0)
	walker.position = approach
	flier.position = at + Vector2(15, 0)
	outlier.position = at + Vector2(140, 0)
	walker.burned = 4.0
	flier.burned = 4.0
	outlier.burned = 4.0
	keep.interact()
	var downstream: Vector2 = keep.fire_point.direction_to(walker.position)
	expect(sluice.cooldown == 9.0 and walker.knock.dot(downstream) > 60.0 and walker.burned == 0.0 and walker.stagger >= 0.65,
		"nighttime E sends a push away from camp, clears ground fire and works without lamp oil")
	expect(flier.knock.is_zero_approx() and flier.burned == 4.0 and outlier.knock.is_zero_approx() and outlier.burned == 4.0,
		"sluice water ignores the flying enemy and grounds beyond the range")
	var knock := walker.knock
	keep.interact()
	expect(sluice.cooldown == 9.0 and walker.knock == knock and run_state.embers == embers - 11,
		"repeated E during cooldown cannot release a second wave or deduct materials")
	keep.march_end_night()
	return true


func sluice_approach(keep: Node2D, index: int) -> Vector2:
	var at: Vector2 = keep.slot_points[index]
	for distance: float in [32.0, 46.0, 61.0]:
		for sample in 16:
			var point := at + Vector2.from_angle(sample * TAU / 16.0) * distance
			if not keep.can_walk(point):
				continue
			keep.player = point
			if keep.closest(keep.slot_points, keep.SLOT_REACH) == index and keep.available_supply() < 0:
				return point
	return Vector2.INF


func unrestricted_motion(start: Vector2, motion: Vector2, _radius: float) -> Vector2:
	return start + motion


func expect(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)
