class_name PlayerCombat
extends RefCounted

signal injured
signal cut_resolving
signal cut_resolved
const Enemy = preload("res://scripts/entities/EnemyController.gd")
const Watcher = preload("res://scripts/entities/PlayerController.gd")
const FIELD_GOLD := Color("#e8b578")
const STRIKE_TIMINGS := [
	Vector3(0.074, 0.076, 0.172),
	Vector3(0.082, 0.082, 0.171),
	Vector3(0.111, 0.094, 0.212),
	Vector3(0.052, 0.113, 0.268),
]
const STRIKE_CROSSING := 0.54
const DASH_TIME := 0.134
const RECOVERY_TIME := 0.72
const INJURY_TIME := 1.85
const ACTION_FIELDS := [
	&"player_hp_max", &"player_hp", &"injury", &"safety_grace", &"dash_left", &"recovery_left",
	&"dash_travel", &"dash_direction", &"dash_extent", &"dash_origin", &"charge_started",
	&"charge_seconds", &"combo", &"combo_left", &"slash_left", &"strike_heavy", &"strike_facing",
	&"strike_clock", &"strike_timing", &"strike_total", &"hit_pause", &"queued_strike", &"last_player",
]

var combat: Node2D
var battle: Node2D
var oath_book: Node
var watcher: Watcher
var ally: Watcher
var slash_left := 0.0
var dash_left := 0.0
var player_hp_max := 100.0
var player_hp := 100.0
var injury := 0.0
var recovery_left := 0.0
var safety_grace := 0.0
var charge_started := false
var charge_seconds := 0.0
var combo := 0
var combo_left := 0.0
var strike_heavy := false
var strike_facing := Vector2.RIGHT
var strike_clock := -1.0
var strike_timing := Vector3.ZERO
var strike_total := 0.0
var hit_pause := 0.0
var dash_travel := 0.0
var dash_direction := Vector2.RIGHT
var dash_extent := 0.0
var dash_origin := Vector2.ZERO
var queued_strike := -1
var last_player := Vector2.ZERO
var ally_attack := 0.0


func setup(owner_combat: Node2D, level: Node2D, oaths: Node, watcher_node: Watcher, ally_node: Watcher) -> void:
	combat = owner_combat
	battle = level
	oath_book = oaths
	watcher = watcher_node
	ally = ally_node
	last_player = battle.player


func transfer_to(destination: PlayerCombat, shift: Vector2) -> void:
	var state := capture_action_state()
	state[&"dash_origin"] += shift
	state[&"last_player"] += shift
	destination.restore_action_state(state)


func capture_action_state() -> Dictionary:
	var state := {}
	for field: StringName in ACTION_FIELDS:
		state[field] = get(field)
	return state


func restore_action_state(state: Dictionary) -> void:
	for field: StringName in ACTION_FIELDS:
		if state.has(field):
			set(field, state[field])
		elif field == &"recovery_left":
			recovery_left = 0.0
	watcher.strike_direction = strike_facing
	watcher.strike_duration = strike_total


func tick(delta: float, enemies: Array[Enemy]) -> void:
	var weighted := delta - minf(delta, hit_pause)
	hit_pause = maxf(0.0, hit_pause - delta)
	slash_left = maxf(0.0, slash_left - weighted)
	dash_left = maxf(0.0, dash_left - delta)
	injury = maxf(0.0, injury - delta)
	recovery_left = maxf(0.0, recovery_left - delta)
	safety_grace = maxf(0.0, safety_grace - delta)
	combo_left = maxf(0.0, combo_left - delta)
	if combo_left == 0.0:
		combo = 0
	if charge_started:
		var was_ready := charge_seconds >= 0.42
		charge_seconds = minf(1.25, charge_seconds + weighted)
		if not was_ready and charge_seconds >= 0.42 and not Engine.get_meta("vigil_original_feedback", false):
			battle.play_cue("charge_ready")
	advance_dash(delta)
	advance_strike(weighted, enemies)
	if injury <= 0.0 and (not battle.night or (battle.player as Vector2).distance_squared_to(battle.fire_point) <= 42.0 ** 2):
		player_hp = minf(player_hp_max, player_hp + delta * (11.0 if not battle.night else 4.0))


func reset_cooldowns() -> void:
	slash_left = 0.0
	dash_left = 0.0


func start_charge() -> void:
	if recovery_left <= 0.0 and not charge_started:
		charge_started = true
		charge_seconds = 0.0


func cancel_charge() -> void:
	charge_started = false
	charge_seconds = 0.0


func release_attack() -> bool:
	if not charge_started:
		return false
	var heavy := charge_seconds >= 0.42
	cancel_charge()
	return slash(heavy)


func slash(heavy := false) -> bool:
	if dash_travel > 0.0 or recovery_left > 0.0:
		return false
	if slash_left > 0.0:
		if slash_left <= 0.14:
			queued_strike = int(heavy)
			return true
		return false
	cancel_charge()
	strike_facing = battle.aim.normalized()
	if strike_facing.is_zero_approx():
		strike_facing = Vector2.RIGHT
	strike_heavy = heavy
	combo = 1 if heavy else 1 + combo % 3
	combo_left = 1.18
	var origin: Vector2 = battle.player
	var mods: Dictionary = oath_book.player_modifiers(combat.owned_oaths(), origin.distance_to(battle.fire_point), battle.fire_hp)
	strike_timing = STRIKE_TIMINGS[3 if heavy else combo - 1] / float(mods.attack_speed)
	if battle.has_method("skill") and battle.skill("blade")==3:
		strike_timing /= 1.36
		if not heavy:
			strike_timing /= 1. + .01 * battle.skill_value("blade_quick")
	strike_total = strike_timing.x + strike_timing.y + strike_timing.z
	strike_clock = 0.0
	slash_left = strike_total + (0.08 if heavy else 0.11)
	watcher.strike_direction = strike_facing
	watcher.strike_duration = strike_total
	return true


func strike_contact_time() -> float:
	return strike_timing.x + strike_timing.y * STRIKE_CROSSING


func blade_is_released() -> bool:
	return strike_clock >= strike_timing.x and strike_clock < strike_timing.x + strike_timing.y * 1.20


func player_move_factor() -> float:
	if hit_pause > 0.0 or dash_travel > 0.0 or recovery_left > 0.0:
		return 0.0
	if charge_started:
		return 0.64
	if strike_clock >= 0.0:
		return 0.32 if strike_clock <= strike_timing.x + strike_timing.y else 0.72
	return 1.0


func advance_strike(delta: float, enemies: Array[Enemy]) -> void:
	if strike_clock < 0.0:
		if queued_strike >= 0 and slash_left <= 0.0:
			var next := queued_strike
			queued_strike = -1
			slash(next == 1)
		return
	if delta <= 0.0:
		return
	var prior := strike_clock
	var advanced := minf(strike_total, strike_clock + delta)
	var crossing := strike_contact_time()
	if prior < strike_timing.x and advanced >= strike_timing.x:
		combat.blade_cuts.emit(battle.player, strike_facing, strike_heavy)
	var unloading := maxf(0.0, minf(crossing, advanced) - maxf(strike_timing.x, prior))
	if unloading > 0.0:
		var motion := strike_facing * unloading * (185.0 if strike_heavy else 112.0)
		battle.player = battle.move_watcher_in_world(battle.player, motion, 12.0)
	strike_clock = advanced
	if prior < crossing and advanced >= crossing:
		strike_clock = crossing
		resolve_cut(enemies)
		if hit_pause <= 0.0:
			strike_clock = advanced
	if strike_clock >= strike_total:
		strike_clock = -1.0


func resolve_cut(enemies: Array[Enemy]) -> void:
	var origin: Vector2 = battle.player
	var aim := strike_facing
	var mods: Dictionary = oath_book.player_modifiers(combat.owned_oaths(), origin.distance_to(battle.fire_point), battle.fire_hp)
	var perk: int = battle.perks.get("edge", 0)
	var hits := [31.0, 38.0, 52.0]
	var damage: float = (84.0 if strike_heavy else hits[combo - 1]) * mods.melee * (1.0 + 0.22 * perk)
	var reach := 128.0 if strike_heavy else 90.0
	var cone := -0.12 if strike_heavy else 0.24
	var blade_rank := 0
	if battle.has_method("skill"):
		blade_rank = battle.skill("blade")
		damage *= 1. + .05 * battle.skill("blade_temper")
		if strike_heavy: damage *= 1. + .01 * battle.skill_value("blade_heavy")
		if blade_rank >= 1: reach *= 1.46
		if blade_rank >= 2: cone -= .48
	if battle.run.relics.has("嗜血断刃"):
		damage *= 1.40
	if battle.run.relics.has("重铸铁砧"):
		damage *= 0.75
	var mill_stacks: int = int(battle.get("millstone_stacks")) if battle.get("millstone_stacks") != null else 0
	if mill_stacks > 0:
		damage *= 1.0 + 0.12 * float(mill_stacks)
	var wine_active: bool = battle.get("wine_flame_left") != null and float(battle.get("wine_flame_left")) > 0.0
	if wine_active:
		damage *= 1.25
	var candidates: Array[Dictionary] = []
	for foe: Enemy in enemies.duplicate():
		if foe.removed or (foe.kind == Enemy.SHADE and not foe.lit):
			continue
		var offset := foe.position - origin
		var distance := offset.length_squared()
		if distance > reach ** 2 or (distance > 21.0 ** 2 and offset.normalized().dot(aim) < cone):
			continue
		if not combat.sword_reaches(origin, foe.position):
			continue
		candidates.append({"foe": foe, "offset": offset, "dist": distance})
	if not strike_heavy and candidates.size() > 1:
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.dist) < float(b.dist))
		var max_cleave := 4 if blade_rank >= 2 else 2
		if candidates.size() > max_cleave:
			candidates.resize(max_cleave)
	var connected := false
	var breaks_attack := strike_heavy or combo == 3
	cut_resolving.emit()
	for entry: Dictionary in candidates:
		var foe: Enemy = entry.foe
		if foe.removed:
			continue
		var offset: Vector2 = entry.offset
		var push := offset.normalized()
		if push.is_zero_approx():
			push = aim
		var armored := foe.kind in [Enemy.COLOSSUS, Enemy.HERALD] or foe.armor > 0.18
		var flank: bool = foe.kind == Enemy.COLOSSUS and foe.facing.dot(foe.position.direction_to(origin)) < -0.25
		foe.velocity_hit = push
		combat.damage_enemy(foe, damage * (1.35 if flank else 1.0), false, flank, true)
		if wine_active:
			foe.burned = maxf(foe.burned, 3.0)
		var pause := 0.067 if strike_heavy else 0.050 if armored or combo == 3 else 0.038
		hit_pause = maxf(hit_pause, pause)
		foe.hit_hold = maxf(foe.hit_hold, pause)
		foe.knock += push * (34.0 if strike_heavy else 14.0) * (0.38 if armored else 1.0)
		if breaks_attack:
			foe.stagger = 0.29 if strike_heavy else 0.15
			foe.tell = 0.0
			foe.attack_pose = 0.0
			foe.attack_target = Enemy.TARGET_NONE
		combat.melee_contact.emit(foe.position - push * 8.0, push, 1.0 if armored else 0.67, armored, strike_heavy)
		if foe.kind in [Enemy.HEXER,Enemy.BELL]:
			foe.charge = 0.0
			foe.special = 2.4
		connected = true
	cut_resolved.emit()
	battle.damage_crystals_at(origin, aim, reach, damage)
	if connected:
		var moment: Dictionary = oath_book.on_player_slash(combat.owned_oaths())
		if not moment.is_empty():
			for tower in combat.towers:
				if tower.level > 0 and tower.position.distance_squared_to(origin) <= float(moment.radius) ** 2:
					tower.sworn = maxf(tower.sworn, moment.seconds)
			combat.add_ring(origin, moment.radius, FIELD_GOLD, 0.43)
	if strike_heavy:
		combat.charged_cut.emit(origin, aim)


func dash(enemies: Array[Enemy]) -> bool:
	if dash_left > 0.0 or hit_pause > 0.0 or recovery_left > 0.0:
		return false
	var start: Vector2 = battle.player
	var direction: Vector2 = battle.aim.normalized()
	var boot_rank: int = battle.skill("step") if battle.has_method("skill") else 0
	var distance := 144. if boot_rank >= 2 else 112.
	var destination: Vector2 = battle.preview_watcher_motion(start, direction * distance, 12.0)
	if destination.distance_squared_to(start) < 8.0 ** 2:
		return false
	cancel_charge()
	strike_clock = -1.0
	queued_strike = -1
	dash_origin = start
	dash_extent = distance
	if boot_rank >= 3:
		battle.dash_hits.clear()
	dash_direction = direction
	dash_travel = DASH_TIME
	var perk: int = battle.perks.get("step", 0)
	dash_left = (1.5 if boot_rank > 0 else 1.9) / (1.0 + 0.17 * perk)
	battle.play_cue("dash")
	var first_use: bool = battle.has_method("consume_skill_debut") and battle.consume_skill_debut("step")
	if battle.has_method("dash_sweep") and not Engine.get_meta("vigil_original_feedback", false):
		combat.dash_started.emit(start, direction, first_use)
	else:
		combat.add_shot(start, destination, Color("#94b1bf"), 0.13)
	var rule: Dictionary = oath_book.on_dash(combat.owned_oaths())
	if not rule.is_empty():
		combat.add_ring(start, rule.radius, Color("#c6a9cc"), 0.74)
		for enemy in enemies:
			if not enemy.removed and enemy.position.distance_squared_to(start) <= float(rule.radius) ** 2:
				enemy.rooted = maxf(enemy.rooted, rule.seconds)
	return true


func advance_dash(delta: float) -> void:
	if dash_travel <= 0.0:
		return
	dash_travel = maxf(0.0, dash_travel - delta)
	var fraction := 1.0 - dash_travel / DASH_TIME
	var swept := 1.0 - pow(1.0 - fraction, 1.72)
	var wanted := dash_origin + dash_direction * dash_extent * swept
	var before: Vector2 = battle.player
	battle.player = battle.move_watcher_in_world(before, wanted - before, 12.0)
	if battle.has_method("dash_sweep"):
		battle.dash_sweep(before, battle.player)
		# Finish the dash at the solid surface rather than continuing to draw through it.
		if wanted.distance_to(battle.player) > 2.0:
			dash_travel = 0.0
		if not Engine.get_meta("vigil_original_feedback", false):
			combat.dash_path.emit(before, battle.player)
			if dash_travel == 0.0:
				combat.dash_landed.emit(battle.player, dash_direction)


func begin_recovery() -> void:
	cancel_charge()
	strike_clock = -1.0
	queued_strike = -1
	dash_travel = 0.0
	combo = 0
	combo_left = 0.0
	recovery_left = RECOVERY_TIME


func hurt_player(amount: float, attacker: Vector2) -> bool:
	if not battle.has_local_watcher() or not battle.night or safety_grace > 0.0:
		return false
	player_hp = maxf(0.0, player_hp - amount)
	injury = INJURY_TIME
	injured.emit()
	safety_grace = 0.46
	var origin: Vector2 = battle.player
	combat.add_ring(origin, 25.0, Color("#e67261"), 0.28)
	if strike_clock >= 0.0 and strike_clock < strike_contact_time():
		strike_clock = -1.0
		queued_strike = -1
		cancel_charge()
	if player_hp == 0.0:
		if battle.has_method("watcher_fell"):
			battle.watcher_fell()
			return true
		player_hp = 62.0
		battle.run.embers = maxi(0, battle.run.embers - 7)
		var hearth: Vector2 = battle.fire_point
		for offset in [Vector2(-24, 21), Vector2(24, 20), Vector2(0, 32), Vector2.ZERO]:
			var rest: Vector2 = hearth + offset
			if battle.can_walk(rest):
				battle.player = rest
				break
		safety_grace = 2.0
		battle.announce("受伤退回篝火 · 损失 7 余烬")
	else:
		battle.player = battle.move_watcher_in_world(origin, attacker.direction_to(origin) * 9.0, 12.0)
	return true


func step_ally(delta: float, enemies: Array[Enemy]) -> void:
	if ally == null:
		return
	var angle: float = battle.clock * 0.54
	var desired: Vector2 = battle.fire_point + Vector2(cos(angle), sin(angle) * 0.8) * 78.0
	ally.aim = ally.position.direction_to(desired)
	ally.position = ally.position.move_toward(desired, delta * 92.0)
	ally.swing = maxf(0.0, ally.swing - delta)
	ally.moving = true
	ally.clock = battle.clock
	ally.queue_redraw()
	ally_attack = maxf(0.0, ally_attack - delta)
	if ally_attack > 0.0:
		return
	for foe in enemies:
		if not foe.removed and foe.lit and foe.position.distance_squared_to(ally.position) <= 64.0 ** 2:
			ally.aim = ally.position.direction_to(foe.position)
			ally.strike_direction = ally.aim
			ally.swing = 0.23
			ally_attack = 0.8
			combat.damage_enemy(foe, 19.0)
			break


func sync_art(delta: float) -> void:
	watcher.position = battle.player
	watcher.aim = battle.aim
	watcher.moving = last_player.distance_squared_to(battle.player) > 0.05
	watcher.lantern_on = battle.lantern_on and battle.oil > 0.0
	watcher.clock = battle.clock
	watcher.charge = charge_seconds if charge_started else 0.0
	watcher.injury = injury
	watcher.swing = maxf(0.0, strike_total - strike_clock) if strike_clock >= 0.0 else 0.0
	watcher.queue_redraw()
	last_player = battle.player
