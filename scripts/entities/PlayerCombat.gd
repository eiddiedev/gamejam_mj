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
const FIELD_LIGHT_DAMAGE := [40.,46.,53.]
const FORGED_LIGHT_DAMAGE := [41.,49.,68.]
# Target limits by sword rank: opening cuts, third cut, charged heavy.
const FIELD_TARGET_LIMITS: Array[Vector3i] = [
	Vector3i(1, 2, 3), Vector3i(1, 2, 3), Vector3i(3, 4, 4),
	Vector3i(4, 5, 5), Vector3i(4, 5, 6),
]
const DASH_TIME := 0.16
const DASH_IFRAME_TAIL := 0.14
const POTION_HEAL_FRACTION := 0.38
const POTION_COOLDOWN := 5.0
const RECOVERY_TIME := 0.72
const INJURY_TIME := 1.85
const CAMP_HEAL_RADIUS := 145.0
const CAMP_HEAL_PER_SECOND := 3.0
const VITALITY_HEAL_SECONDS := 4.0

var combat: Node2D
var battle: Node2D
var oath_book: Node
var watcher: Watcher
var ally: Watcher
var slash_left := 0.0
var dash_left := 0.0
var dash_invuln := 0.0
var dash_buffer := 0.0
var dash_buffered_dir := Vector2.ZERO
var potion_cooldown := 0.0
var player_hp_max := 100.0
var player_hp := 100.0
var vitality_rank := 0
var vitality_wait := 0.0
var vitality_time_left := 0.0
var vitality_rate := 0.0
var vitality_hp_before_hit := 0.0
var injury := 0.0
var recovery_left := 0.0
var safety_grace := 0.0
var charge_started := false
var charge_seconds := 0.0
var combo := 0
var combo_left := 0.0
var strike_heavy := false
var strike_facing := Vector2.RIGHT
var strike_step := 0.0
var strike_clock := -1.0
var strike_timing := Vector3.ZERO
var strike_total := 0.0
var hit_pause := 0.0
var dash_travel := 0.0
var dash_direction := Vector2.RIGHT
var dash_extent := 0.0
var dash_origin := Vector2.ZERO
var queued_strike := -1
var ally_attack := 0.0


func setup(owner_combat: Node2D, level: Node2D, oaths: Node, watcher_node: Watcher, ally_node: Watcher) -> void:
	combat = owner_combat
	battle = level
	oath_book = oaths
	watcher = watcher_node
	ally = ally_node


func tick(delta: float, enemies: Array[Enemy]) -> void:
	var weighted := delta - minf(delta, hit_pause)
	hit_pause = maxf(0.0, hit_pause - delta)
	slash_left = maxf(0.0, slash_left - weighted)
	dash_left = maxf(0.0, dash_left - delta)
	dash_invuln = maxf(0.0, dash_invuln - delta)
	dash_buffer = maxf(0.0, dash_buffer - delta)
	if dash_buffer > 0.0 and dash_left <= 0.0 and recovery_left <= 0.0:
		if not dash_buffered_dir.is_zero_approx():
			battle.aim = dash_buffered_dir
		if dash(enemies):
			dash_buffer = 0.0
	potion_cooldown = maxf(0.0, potion_cooldown - delta)
	injury = maxf(0.0, injury - delta)
	recovery_left = maxf(0.0, recovery_left - delta)
	safety_grace = maxf(0.0, safety_grace - delta)
	combo_left = maxf(0.0, combo_left - delta)
	if combo_left == 0.0:
		combo = 0
	if charge_started:
		var was_ready := charge_seconds >= 0.42
		var charge_time := weighted
		if strike_heavy and battle.has_method("skill") and battle.skill("blade") < 2:
			# Accept the held button during recovery, but only wind the next attack
			# in the tail of the preceding heavy swing.
			charge_time = minf(weighted,maxf(0.,.28-slash_left))
		charge_seconds = minf(1.25, charge_seconds + charge_time)
		if not was_ready and charge_seconds >= 0.42 and not Engine.get_meta("vigil_original_feedback", false):
			battle.play_cue("charge_ready")
	advance_dash(delta)
	advance_strike(weighted, enemies)
	if is_healing_at_camp():
		var heal_bonus := 1.0
		if battle.has_method("special_camp_heal_scale"):
			heal_bonus = float(battle.special_camp_heal_scale())
		player_hp = minf(player_hp_max, player_hp + delta * CAMP_HEAL_PER_SECOND * heal_bonus)

	_tick_vitality(delta)


func is_healing_at_camp() -> bool:
	return (injury <= 0.0 and player_hp > 0.0 and player_hp < player_hp_max
		and battle.fire_hp > 0.0 and (battle.player as Vector2).distance_squared_to(battle.fire_point) <= CAMP_HEAL_RADIUS ** 2)


static func _vitality_hp_bonus(r: int) -> float:
	if r <= 0:
		return 0.0
	if r <= 3:
		return float(r) * 20.0
	if r <= 6:
		return 60.0
	match r:
		7: return 85.0
		8: return 110.0
		9: return 140.0
		_: return 180.0

func set_vitality_rank(rank: int) -> void:
	rank = clampi(rank, 0, 10)
	var bonus := _vitality_hp_bonus(rank) - _vitality_hp_bonus(vitality_rank)
	if rank == vitality_rank:
		return
	vitality_rank = rank
	player_hp_max += bonus
	if player_hp > 0.0:
		player_hp = minf(player_hp_max, player_hp + maxf(0.0, bonus))
	if rank < 4:
		clear_vitality_recovery()


func clear_vitality_recovery() -> void:
	vitality_wait = 0.0
	vitality_time_left = 0.0
	vitality_rate = 0.0


func is_vitality_healing() -> bool:
	return vitality_time_left > 0.0 and vitality_wait <= 0.0


func _tick_vitality(delta: float) -> void:
	if vitality_time_left <= 0.0:
		return
	var ceiling := minf(player_hp_max, vitality_hp_before_hit)
	if not battle.night or player_hp <= 0.0 or player_hp >= ceiling:
		clear_vitality_recovery()
		return
	var waiting := minf(vitality_wait, delta)
	vitality_wait -= waiting
	var healing := minf(vitality_time_left, delta - waiting)
	player_hp = minf(ceiling, player_hp + healing * vitality_rate)
	vitality_time_left -= healing
	if player_hp >= ceiling or vitality_time_left <= 0.00001:
		clear_vitality_recovery()


func reset_cooldowns() -> void:
	slash_left = 0.0
	dash_left = 0.0
	dash_invuln = 0.0
	dash_buffer = 0.0
	dash_buffered_dir = Vector2.ZERO
	potion_cooldown = 0.0


func drink_potion() -> float:
	if player_hp <= 0.0 or player_hp >= player_hp_max or potion_cooldown > 0.0:
		return 0.0
	var heal := minf(player_hp_max - player_hp, maxf(34.0, player_hp_max * POTION_HEAL_FRACTION))
	player_hp = minf(player_hp_max, player_hp + heal)
	potion_cooldown = POTION_COOLDOWN
	injury = 0.0
	combat.add_ring(battle.player, 34.0, Color("#78d99a"), 0.45)
	battle.play_cue("fuel")
	return heal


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
	strike_heavy = heavy
	combo = 1 if heavy else 1 + combo % 3
	strike_facing = battle.aim.normalized()
	strike_step = 0.0
	if battle.has_method("sword_lock_offset"):
		var reach := sword_reach(heavy, combo)
		var contact: Vector2 = battle.sword_lock_offset(strike_facing, reach)
		if not contact.is_zero_approx():
			strike_facing = contact.normalized()
			strike_step = maxf(0.0, contact.length() - reach)
	if strike_facing.is_zero_approx():
		strike_facing = Vector2.RIGHT
	combo_left = 1.18
	var origin: Vector2 = battle.player
	var mods: Dictionary = oath_book.player_modifiers(combat.owned_oaths(), origin.distance_to(battle.fire_point), battle.fire_hp)
	strike_timing = STRIKE_TIMINGS[3 if heavy else combo - 1] / float(mods.attack_speed)
	if heavy and battle.has_method("skill"):
		var rank: int = battle.skill("blade")
		var recovery := .14 if rank < 2 else .07 if rank == 2 else 0.
		strike_timing.z += recovery/float(mods.attack_speed)
	strike_total = strike_timing.x + strike_timing.y + strike_timing.z
	strike_clock = 0.0
	slash_left = strike_total + (0.08 if heavy else 0.11)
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

func sword_length_scale() -> float:
	var rank: int = battle.skill("blade") if battle.has_method("skill") else 0
	return 1.46 if rank >= 2 else 1.20 if rank == 1 else 1.

func _forgiveness_tier() -> int:
	return int(battle.forgiveness_tier()) if battle and battle.has_method("forgiveness_tier") else 0

func sword_reach(heavy: bool, combo_index: int) -> float:
	if not battle.has_method("skill"): return 132. if heavy else 102.
	var base := 124. if heavy else 100. if combo_index == 3 else 92.
	var tier := _forgiveness_tier()
	var bonus := 1.14 if tier >= 2 else (1.07 if tier == 1 else 1.0)
	return base * sword_length_scale() * bonus

func sword_cone(heavy: bool, combo_index: int) -> float:
	if not battle.has_method("skill"): return -.12 if heavy else .24
	var edge := .14 if heavy else .33 if combo_index == 3 else .50
	var tier := _forgiveness_tier()
	var forgive := 0.12 if tier >= 2 else (0.06 if tier == 1 else 0.0)
	return edge - (.52 if battle.skill("blade") >= 2 else 0.) - forgive

func sword_targets(enemies: Array[Enemy], origin: Vector2, aim: Vector2, reach: float, cone: float) -> Array[Enemy]:
	var targets: Array[Enemy] = []
	for foe in enemies:
		if foe.removed: continue
		var offset := foe.position-origin
		var distance := offset.length_squared()
		var contact := foe.position
		var beyond_reach := distance > reach * reach and not is_equal_approx(distance, reach * reach)
		if beyond_reach or (distance > 21.**2 and offset.normalized().dot(aim) < cone):
			if foe.kind != Enemy.HERALD or distance > (reach + foe.radius)**2: continue
			# The larger herald can meet the outer arc or either side of the swing.
			var angle := clampf(aim.angle_to(offset), -acos(cone), acos(cone))
			contact = Geometry2D.get_closest_point_to_segment(foe.position,origin,origin + aim.rotated(angle)*reach)
			if contact.distance_squared_to(foe.position) > foe.radius**2: continue
		if combat.sword_reaches(origin,contact): targets.append(foe)
	if battle.has_method("skill"):
		# Select the foremost enemies in the aimed direction, independent of spawn order.
		targets.sort_custom(func(a: Enemy,b: Enemy):
			var first := a.position-origin
			var second := b.position-origin
			return first.length_squared()+1.8*first.cross(aim)**2 < second.length_squared()+1.8*second.cross(aim)**2)
	return targets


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
	var swing_speed := 185.0 if strike_heavy else 112.0
	var distance := unloading * swing_speed
	# The swing already advances a few units. Close only the remaining gap during wind-up.
	var extra := maxf(0.0, strike_step - (crossing - strike_timing.x) * swing_speed)
	var windup := minf(advanced, strike_timing.x) - minf(prior, strike_timing.x)
	distance += extra * windup / strike_timing.x
	if distance > 0.0:
		battle.player = battle.move_watcher_in_world(battle.player, strike_facing * distance, 12.0)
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
	var campaign := battle.has_method("skill")
	var rank: int = battle.skill("blade") if campaign else 3
	var forged: float = 96. if strike_heavy else FORGED_LIGHT_DAMAGE[combo-1]
	var untrained: float = 82. if strike_heavy else FIELD_LIGHT_DAMAGE[combo-1]
	var damage: float = lerpf(untrained,forged,clampf((rank-1)*.5,0.,1.)) * mods.melee
	var reach := sword_reach(strike_heavy,combo)
	var cone := sword_cone(strike_heavy,combo)
	var limit := enemies.size()
	if campaign:
		var caps := FIELD_TARGET_LIMITS[clampi(rank, 0, FIELD_TARGET_LIMITS.size() - 1)]
		limit = caps.z if strike_heavy else (caps.y if combo == 3 else caps.x)
	if battle.run.relics.has("嗜血断刃"):
		damage *= 1.40
	if battle.run.relics.has("重铸铁砧"):
		damage *= 0.75
	var mill_stacks: int = battle.millstone_stacks
	if mill_stacks > 0:
		damage *= 1.0 + 0.12 * float(mill_stacks)
	var wine_active: bool = battle.wine_flame_left > 0.0
	if wine_active:
		damage *= 1.25
	if battle.has_method("special_blade_damage_bonus"):
		damage += float(battle.special_blade_damage_bonus())
	var connected := false
	var hits := 0
	cut_resolving.emit()
	for foe in sword_targets(enemies,origin,aim,reach,cone):
		if hits >= limit: break
		if foe.removed: continue
		var offset := foe.position - origin
		var push := offset.normalized()
		if push.is_zero_approx():
			push = aim
		var armored := foe.kind in [Enemy.COLOSSUS, Enemy.HERALD] or foe.armor > 0.18
		var flank: bool = foe.kind == Enemy.COLOSSUS and foe.facing.dot(foe.position.direction_to(origin)) < -0.25
		var broken_shield := foe.is_ossuary_champion() and foe.sundered > 0.
		foe.velocity_hit = push
		var glancing := campaign and rank < 2 and hits > 0
		var follow_through := 1.0
		if glancing:
			follow_through = 0.72 if hits == 1 else 0.42
		elif hits > 0 and rank == 2:
			follow_through = 0.88
		combat.damage_enemy(foe, damage * follow_through * (1.35 if flank else 1.0), false, flank or broken_shield, true)
		hits += 1
		if wine_active:
			foe.burned = maxf(foe.burned, 3.0)
		var pause := 0.067 if strike_heavy else 0.050 if armored or combo == 3 else 0.038
		hit_pause = maxf(hit_pause, pause)
		if not foe.is_boss:
			apply_sword_reaction(foe, push, pause, glancing, armored)
		var contact_depth := foe.radius if foe.kind == Enemy.HERALD else 8.0
		combat.melee_contact.emit(foe.position - push * contact_depth, push, 1.0 if armored else 0.67, armored, strike_heavy)
		connected = true
	cut_resolved.emit()
	if battle.has_method("release_blade_wave"):
		battle.release_blade_wave(origin,aim,combo,strike_heavy,connected,damage)
	battle.hazards.damage_crystals_at(origin, aim, reach, damage)
	if connected:
		var moment: Dictionary = oath_book.on_player_slash(combat.owned_oaths())
		if not moment.is_empty():
			for tower in combat.towers:
				if tower.level > 0 and tower.position.distance_squared_to(origin) <= float(moment.radius) ** 2:
					tower.sworn = maxf(tower.sworn, moment.seconds)
			combat.add_ring(origin, moment.radius, FIELD_GOLD, 0.43)
	if strike_heavy:
		combat.charged_cut.emit(origin, aim)


func apply_sword_reaction(foe: Enemy, push: Vector2, pause: float, glancing: bool, armored: bool) -> void:
	if not glancing:
		foe.hit_hold = maxf(foe.hit_hold, pause)
		foe.knock += push * (34.0 if strike_heavy else 14.0) * (0.38 if armored else 1.0)
		if strike_heavy or combo == 3:
			foe.stagger = maxf(foe.stagger, 0.29 if strike_heavy else 0.15)
			foe.tell = 0.0
			foe.attack_pose = 0.0
			foe.attack_target = Enemy.TARGET_NONE
		if foe.kind in [Enemy.HEXER,Enemy.BELL]:
			foe.charge = 0.0
			foe.special = 2.4
	elif foe.kind == Enemy.CRAWLER and foe.tell <= 0.:
		# Loose ranks give ground. Elite infantry resist the shove, and an
		# enemy already swinging always completes its attack.
		var brace := .34 if foe.elite else 1.
		foe.knock += push * (36. if strike_heavy else 12.) * brace
		foe.stagger = maxf(foe.stagger,(.18 if strike_heavy else .055)*brace)


func dash(enemies: Array[Enemy]) -> bool:
	if recovery_left > 0.0:
		return false
	var direction: Vector2 = battle.aim.normalized()
	if direction.is_zero_approx():
		direction = Vector2.RIGHT
	if dash_left > 0.0:
		# Buffer Shift presses made slightly before cooldown finishes so inputs are never eaten.
		dash_buffer = 0.22
		dash_buffered_dir = direction
		return false
	var start: Vector2 = battle.player
	var boot_rank: int = battle.skill("step")
	var distance := 180. if boot_rank >= 2 else 148.
	var chosen_dir := direction
	var destination: Vector2 = battle.preview_watcher_motion(start, chosen_dir * distance, 12.0)
	if destination.distance_squared_to(start) < 8.0 ** 2:
		# Wall-slide fallback so pressing Shift beside a fence or rock glides cleanly out instead of jamming.
		for deg: float in [35.0, -35.0, 70.0, -70.0]:
			var alt := direction.rotated(deg_to_rad(deg))
			var alt_dest: Vector2 = battle.preview_watcher_motion(start, alt * distance, 12.0)
			if alt_dest.distance_squared_to(start) >= 8.0 ** 2:
				chosen_dir = alt
				destination = alt_dest
				break
	if destination.distance_squared_to(start) < 8.0 ** 2:
		return false
	# Always allow attack/hitstop-cancel into dash for responsive action feel.
	hit_pause = 0.0
	dash_buffer = 0.0
	cancel_charge()
	strike_clock = -1.0
	queued_strike = -1
	dash_origin = start
	dash_extent = distance
	if boot_rank >= 3:
		battle.dash_hits.clear()
		battle.arsenal.start_dash()
	dash_direction = chosen_dir
	dash_travel = DASH_TIME
	var tier := _forgiveness_tier()
	var iframe_tail := 0.24 if tier >= 2 else (0.16 if tier == 1 else DASH_IFRAME_TAIL)
	dash_invuln = DASH_TIME + iframe_tail
	var base_cd := 1.40 if tier >= 2 else (1.62 if tier == 1 else 1.90)
	var boot_cd := 1.15 if tier >= 2 else (1.32 if tier == 1 else 1.50)
	dash_left = boot_cd if boot_rank > 0 else base_cd
	battle.play_cue("dash")
	var first_use: bool = battle.consume_skill_debut("step")
	if not Engine.get_meta("vigil_original_feedback", false):
		combat.dash_started.emit(start, chosen_dir, first_use)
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
	battle.dash_sweep(before, battle.player)
	# Finish the dash at the solid surface rather than continuing to draw through it.
	if wanted.distance_to(battle.player) > 2.0:
		dash_travel = 0.0
	if not Engine.get_meta("vigil_original_feedback", false):
		combat.dash_path.emit(before, battle.player)
		if dash_travel == 0.0:
			combat.dash_landed.emit(battle.player, dash_direction)


func cancel_action_motion() -> void:
	cancel_charge()
	strike_clock = -1.0
	queued_strike = -1
	dash_travel = 0.0
	combo = 0
	combo_left = 0.0


func begin_recovery() -> void:
	cancel_action_motion()
	recovery_left = RECOVERY_TIME


func hurt_player(amount: float, attacker: Vector2) -> bool:
	if not battle.night or safety_grace > 0.0 or dash_travel > 0.0 or dash_invuln > 0.0 or amount <= 0.0 or player_hp <= 0.0:
		if battle.night and amount > 0.0 and player_hp > 0.0 and (dash_travel > 0.0 or dash_invuln > 0.0):
			combat.add_ring(battle.player, 28.0, Color("#8ce0ff"), 0.24)
		return false
	clear_vitality_recovery()
	vitality_hp_before_hit = player_hp
	player_hp = maxf(0.0, player_hp - amount)
	if vitality_rank >= 4 and player_hp > 0.0:
		vitality_wait = 2.0 if vitality_rank >= 6 else 4.0
		vitality_time_left = VITALITY_HEAL_SECONDS
		var fraction := minf(0.95, 0.25 * (mini(6, vitality_rank) - 3) + maxf(0.0, float(vitality_rank - 6) * 0.05))
		vitality_rate = (vitality_hp_before_hit - player_hp) * fraction / VITALITY_HEAL_SECONDS
	injury = INJURY_TIME
	injured.emit()
	# Give a new watcher enough time to step out or finish one swing after a
	# hit while learning to hold the first hearth against the opening ranks.
	var tier := _forgiveness_tier()
	var grace := 0.72 if tier >= 2 else (0.56 if tier == 1 else 0.46)
	safety_grace = 0.90 if (battle.has_method("teaching_watch") and battle.teaching_watch()) else grace
	var origin: Vector2 = battle.player
	combat.add_ring(origin, 25.0, Color("#e67261"), 0.28)
	if strike_clock >= 0.0 and strike_clock < strike_contact_time():
		strike_clock = -1.0
		queued_strike = -1
		cancel_charge()
	if player_hp == 0.0:
		battle.watcher_fell()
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
	ally.clock = battle.clock
	ally_attack = maxf(0.0, ally_attack - delta)
	if ally_attack > 0.0:
		return
	for foe in enemies:
		if not foe.removed and foe.lit and foe.position.distance_squared_to(ally.position) <= 64.0 ** 2:
			ally.aim = ally.position.direction_to(foe.position)
			ally.swing = 0.23
			ally_attack = 0.8
			combat.damage_enemy(foe, 19.0)
			break


func sync_watcher() -> void:
	watcher.position = battle.player
	watcher.swing = maxf(0.0, strike_total - strike_clock) if strike_clock >= 0.0 else 0.0
