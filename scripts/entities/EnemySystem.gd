class_name EnemySystem
extends RefCounted

const Enemy = preload("res://scripts/entities/EnemyController.gd")
const Slot = preload("res://scripts/entities/TowerController.gd")
const Towers = preload("res://scripts/entities/TowerSystem.gd")
const EnemyDef = preload("res://scripts/data/EnemyData.gd")
const HERALD_INTERVAL := 10.0
const HERALD_WARNING := 0.68
const OSSUARY_SLAM_REACH := 86.
const PLAYER_SIGHT := 158.0
const MAX_PLAYER_CHASERS := 4
const BOSS_PLAYER_SIGHT := 220.0
const MOTH_PLAYER_SIGHT := 190.0
const WALL_OPEN_REPLAN_FRAMES := 4

var combat: Node2D
var battle: Node2D
var oath_book: Node
var tower_sys: Towers
var enemy_defs: Array[EnemyDef] = []
var enemies: Array[Enemy] = []
var dawn_light := false
var kills := 0
var xp := 0
var first_seen: Dictionary[int, bool] = {}


func _init() -> void:
	enemy_defs = [
		EnemyDef.create(Enemy.CRAWLER, "夜行爬尸", 33.0, 54.0, 5.5, 0.0, Vector2i(3, 2), 4, "夜行爬尸在啃咬防线"),
		EnemyDef.create(Enemy.SHADE, "影潜者", 27.0, 78.0, 8.0, 0.0, Vector2i(4, 2), 6, "影潜者避开了光，扫照使它显形"),
		EnemyDef.create(Enemy.MOTH, "噬火蛾", 24.0, 96.0, 15.0, 0.0, Vector2i(3, 1), 5, "噬火蛾正在寻找最近的光源"),
		EnemyDef.create(Enemy.COLOSSUS, "掘骨巨尸", 168.0, 31.0, 11.0, 0.29, Vector2i(12, 8), 14, "掘骨巨尸擅长撞毁路障"),
		EnemyDef.create(Enemy.HEXER, "灰烬咒术师", 51.0, 48.0, 8.0, 0.0, Vector2i(8, 4), 12, "灰烬咒术师可遮蔽塔的视野"),
		EnemyDef.create(Enemy.HERALD, "永夜先驱", 360.0, 38.0, 14.0, 0.13, Vector2i(28, 16), 28, "永夜先驱会熄灭火盆并召来爬尸"),
		EnemyDef.create(Enemy.BELL,"负钟者",230.,37.,10.,.16,Vector2i(16,10),19,"负钟者举钟时可以挥剑打断"),
	]


func get_def(kind: int) -> EnemyDef:
	return enemy_defs[clampi(kind, 0, enemy_defs.size() - 1)]


func setup(owner_combat: Node2D, level: Node2D, oaths: Node, towers_system: Towers) -> void:
	combat = owner_combat
	battle = level
	oath_book = oaths
	tower_sys = towers_system
	enemies.clear()
	kills = 0
	xp = 0
	first_seen.clear()


func spawn(kind: int, lane: int, lateral := 0.0) -> Enemy:
	var spec := get_def(kind)
	var foe := Enemy.new()
	foe.kind = kind
	foe.lane = lane
	foe.path = battle.spawn_route(lane, foe.radius, kind == Enemy.MOTH, foe.siege, lateral)
	foe.route_revision = battle.navigation.revision
	if foe.path.size() < 2:
		foe.queue_free()
		return null
	foe.position = foe.path[0]
	foe.elite = battle.elite or kind == Enemy.HERALD
	var cycle: int = maxi(0, battle.run.cycle - 1)
	var inflate := 1.0 + 0.22 * cycle + (0.15 if foe.elite else 0.0) + float(battle.biome) * 0.075
	foe.max_health = spec.base_health * inflate
	foe.health = foe.max_health
	foe.speed = spec.base_speed * (1.0 + float(battle.run.speed_bonus) + minf(0.38, cycle * 0.06))
	foe.power = spec.base_power * (1.0 + 0.15 * cycle + (0.13 if foe.elite else 0.0) + float(battle.biome) * 0.08)
	foe.armor = minf(0.62, spec.base_armor + cycle * 0.035)
	if cycle > 0:
		foe.affliction = 1 + (kind * 5 + lane + cycle) % (2 if kind == Enemy.MOTH else 3)
		if foe.affliction == 2:
			foe.armor = minf(0.74, foe.armor + 0.14)
		elif foe.affliction == 3:
			foe.power *= 1.33
	if kind == Enemy.MOTH:
		foe.power = 15.0
	foe.reward = spec.reward
	foe.cooldown = 0.72
	foe.special = 5.7
	foe.facing = foe.position.direction_to(foe.path[1])
	combat.add_child(foe)
	enemies.append(foe)
	if not first_seen.has(kind):
		first_seen[kind] = true
		var affix_name: String = Enemy.AFFLICTIONS[foe.affliction]
		battle.announce(spec.intro_hint if affix_name.is_empty() else "%s · 永夜词缀「%s」" % [spec.display_name, affix_name])
	return foe


func count_enemies() -> int:
	var live := 0
	for enemy: Enemy in enemies:
		if not enemy.removed:
			live += 1
	return live


func reroute(lane := -1) -> void:
	for foe: Enemy in enemies:
		if foe.removed or foe.kind == Enemy.MOTH or (lane >= 0 and lane != foe.lane):
			continue
		foe.route_revision = -1
		foe.decision_left = 0.0


func tick_all(delta: float) -> void:
	battle.navigation.sync_walls()
	for foe: Enemy in enemies.duplicate():
		if not foe.removed:
			step_enemy(foe, delta)
	space_ground_enemies(delta)


func prune_removed() -> void:
	for i in range(enemies.size() - 1, -1, -1):
		if enemies[i].removed:
			enemies[i].queue_free()
			enemies.remove_at(i)


func space_ground_enemies(delta: float) -> void:
	if delta <= 0.0:
		return
	var ground: Array[Enemy] = []
	for foe in enemies:
		if not foe.removed and foe.dawn_burn_left <= 0.0 and foe.kind != Enemy.MOTH:
			ground.append(foe)
	var correction_limit := minf(6.0, 128.0 * delta)
	for index in range(ground.size()):
		var first := ground[index]
		for next in range(index + 1, ground.size()):
			var second := ground[next]
			var between := second.position - first.position
			var clearance := first.radius + second.radius + 1.4
			if between.length_squared() >= clearance ** 2:
				continue
			var along := between.normalized()
			if along.is_zero_approx():
				along = crowd_axis(first, second, clearance * 0.5)
			var need := minf(correction_limit, clearance - between.length())
			var give_first := footing(first)
			var give_second := footing(second)
			if give_first + give_second <= 0.0:
				continue
			var correction := need * give_first / (give_first + give_second)
			var before := first.position
			first.position = combat.move_in_world(first.position, -along * correction, first.radius)
			var remaining := need - first.position.distance_to(before)
			if give_second > 0.0 and remaining > 0.0:
				second.position = combat.move_in_world(second.position, along * remaining, second.radius)
		if combat.dash_travel <= 0.0 and first.hit_hold <= 0.0:
			var away: Vector2 = first.position - battle.player
			var overlap := first.radius + 9.0 - away.length()
			if overlap > 0.0:
				var direction := away.normalized() if away.length_squared() > 0.01 else -first.facing
				first.position = combat.move_in_world(first.position, direction * minf(overlap, correction_limit * 0.7), first.radius)


func crowd_axis(first: Enemy, second: Enemy, distance: float) -> Vector2:
	var across := first.facing.orthogonal()
	var side_room := separation_room(first, second, across * distance)
	# Adjacent walls can compress a same-center crowd along the usual lateral correction.
	if side_room < distance - 0.05 and separation_room(first, second, first.facing * distance) > side_room:
		return first.facing
	return across


func separation_room(first: Enemy, second: Enemy, motion: Vector2) -> float:
	var first_end: Vector2 = combat.move_in_world(first.position, -motion, first.radius)
	var second_end: Vector2 = combat.move_in_world(second.position, motion, second.radius)
	return minf(first_end.distance_to(first.position), second_end.distance_to(second.position))


func footing(foe: Enemy) -> float:
	if foe.hit_hold > 0.0 or foe.frozen_left > 0.:
		return 0.0
	var firmness := 0.57 if foe.kind in [Enemy.COLOSSUS, Enemy.HERALD] else 1.0
	return firmness * (0.38 if foe.tell > 0.0 or foe.attack_pose > 0.0 else 1.0)


func step_enemy(foe: Enemy, delta: float) -> void:
	if foe.dawn_burn_left > 0.0:
		var prev_slot := int(foe.dawn_burn_left * 5.0)
		var remaining := maxf(0.0, foe.dawn_burn_left - delta)
		foe.health *= remaining / foe.dawn_burn_left
		foe.dawn_burn_left = remaining
		if remaining > 0.0 and int(remaining * 5.0) != prev_slot:
			combat.add_ring(foe.position, foe.radius * 1.45, Color("#ffbe5c"), 0.28)
		if remaining <= 0.0:
			foe.removed = true
			combat.add_ring(foe.position, foe.radius * 2.1, Color("#ffe39b"), 0.42)
			if int(foe.get_instance_id()) % 3 == 0:
				battle.play_cue("burn")
		return
	var motion_delta := maxf(0.0, delta - maxf(foe.hit_hold,foe.frozen_left))
	foe.lamp_frost_left = maxf(0.,foe.lamp_frost_left-delta)
	foe.thaw_left = maxf(0.,foe.thaw_left-delta)
	if foe.frozen_left > 0.:
		foe.frozen_left = maxf(0.,foe.frozen_left-delta)
		if foe.frozen_left <= 0.: foe.thaw_left = .28
	foe.frost_immunity = maxf(0.,foe.frost_immunity-delta)
	if foe.frost_exposure > 0. and battle.night_age-foe.frost_lit_at > .055:
		foe.frost_exposure = 0.
	foe.hit_hold = maxf(0.0, foe.hit_hold - delta)
	foe.age += motion_delta
	foe.cooldown = maxf(0.0, foe.cooldown - motion_delta)
	foe.rooted = maxf(0.0, foe.rooted - delta)
	foe.wrapped = maxf(0.0, foe.wrapped - delta)
	foe.marked = maxf(0.0, foe.marked - delta)
	foe.burned = maxf(0.0, foe.burned - delta)
	foe.sundered = maxf(0.0, foe.sundered - delta)
	foe.hit = maxf(0.0, foe.hit - motion_delta)
	foe.stagger = maxf(0.0, foe.stagger - motion_delta)
	foe.aggro_player = maxf(0.0, foe.aggro_player - delta)
	foe.attack_pose = maxf(0.0, foe.attack_pose - motion_delta)
	foe.acting = false
	foe.light_check_left -= delta
	if foe.light_check_left <= 0.0:
		foe.cached_light = battle.light_manager.strength_at(foe.position)
		foe.light_check_left = 0.10 + 0.015 * float(foe.get_instance_id() % 5)
	var strength: float = foe.cached_light
	var now_lit := strength > 0.0 or foe.revealed_left > 0.
	foe.revealed_left = maxf(0.,foe.revealed_left-delta)
	var mark: Dictionary = oath_book.on_enemy_lit(combat.owned_oaths(), foe.lit, now_lit)
	foe.lit = now_lit
	if not mark.is_empty():
		foe.marked = maxf(foe.marked, mark.seconds)
	var fire_dps: float = oath_book.light_damage(combat.owned_oaths(), strength)
	if foe.burned > 0.0:
		fire_dps += 2.6
	if foe.lamp_brand_left > 0.0:
		var duration := minf(delta, foe.lamp_brand_left)
		damage_enemy(foe, foe.lamp_brand_dps * duration, true, true)
		foe.lamp_brand_left -= duration
	if fire_dps > 0.0:
		damage_enemy(foe, fire_dps * delta, true, true)
	if foe.removed:
		return
	var slow := foe.chill_fraction if foe.chill_left > 0. else 0.
	foe.chill_left = maxf(0., foe.chill_left - delta)
	for link in tower_sys.links:
		var near := Geometry2D.get_closest_point_to_segment(foe.position, link.from, link.to)
		if near.distance_squared_to(foe.position) <= float(link.width) ** 2:
			slow = maxf(slow, link.slow)
			if link.dps > 0.0:
				damage_enemy(foe, link.dps * delta, false, true)
	if foe.removed:
		return
	if foe.kind != Enemy.MOTH:
		for slot in tower_sys.towers:
			if slot.kind == "oil" and (not slot.spent or slot.burn > 0.0) and slot.position.distance_squared_to(foe.position) <= tower_sys.oil_radius(slot.level) ** 2:
				slow = maxf(slow, 0.35)
	foe.rallied = maxf(0.,foe.rallied-delta)
	var speed := (1.5 if foe.rallied>0. else 1.)*foe.speed * (1.0 - slow)
	if foe.affliction == 1 and foe.health < foe.max_health * 0.50:
		speed *= 1.44
	if foe.kind != Enemy.MOTH:
		speed *= battle.pace_factor(foe.position)
	if battle.hazards.crystal_buff_at(foe.position):
		speed *= 1.28
	if motion_delta <= 0.0:
		return
	if foe.knock.length_squared() > 0.1:
		var knock := foe.knock * minf(1.0, motion_delta * 14.0)
		foe.position = combat.move_in_world(foe.position, knock, foe.radius, foe.kind == Enemy.MOTH)
		foe.knock -= knock
	if foe.stagger > 0.0:
		return
	if foe.rooted > 0.0 or foe.wrapped > 0.0:
		speed = 0.0
	if foe.kind == Enemy.MOTH:
		move_moth(foe, speed, motion_delta)
		return
	if foe.kind == Enemy.HEXER and cast_haze(foe, motion_delta):
		return
	if foe.kind == Enemy.BELL and toll(foe,motion_delta): return
	if foe.kind == Enemy.HERALD:
		herald_cycle(foe, motion_delta)
	step_camp_walker(foe, speed, motion_delta)


func step_camp_walker(foe: Enemy, speed: float, delta: float) -> void:
	foe.target_lock = maxf(0.0, foe.target_lock - delta)
	foe.decision_left -= delta
	if update_enemy_attack(foe, delta):
		return
	var player_reach := OSSUARY_SLAM_REACH if foe.is_ossuary_champion() else 40.0
	var player_in_reach: bool = combat.player_hp > 0.0 and foe.position.distance_squared_to(battle.player) <= player_reach * player_reach
	var at_player: bool = player_in_reach and can_see_player(foe, player_reach) \
			and combat.move_in_world(foe.position, battle.player - foe.position, 1.5).is_equal_approx(battle.player)
	if at_player:
		foe.objective = Enemy.TARGET_PLAYER
		foe.path = PackedVector2Array([battle.player])
		foe.waypoint = 0
		foe.target_lock = 1.1
		foe.decision_left = 0.0
		if foe.cooldown <= 0.0:
			prepare_enemy_attack(foe, Enemy.TARGET_PLAYER, battle.player)
		return
	if foe.decision_left <= 0.0 or _route_revision_due(foe):
		choose_camp_target(foe)
		foe.decision_left = 0.38 + 0.03 * (foe.get_instance_id() % 7)
	var chase := foe.objective == Enemy.TARGET_PLAYER
	var fire: Vector2 = battle.fire_point
	if not chase:
		# A rail can intercept melee against the watcher. Enemies headed for
		# the hearth still use an open detour when their next leg is clear.
		if player_in_reach:
			var cover: int = battle.navigation.wall_on_segment(foe.position, battle.player, 1.5)
			if attack_rail_in_reach(foe, cover):
				return
		var clear_detour: bool = speed > 0.0 and foe.waypoint < foe.path.size() \
				and battle.navigation.wall_on_segment(foe.position, foe.path[foe.waypoint], foe.radius) < 0
		if not clear_detour:
			var barrier: int = battle.navigation.wall_on_segment(foe.position, fire, foe.radius)
			if attack_rail_in_reach(foe, barrier):
				return
	var fire_reach := maxf(24.0, foe.radius + 12.0) if foe.is_boss else 24.0
	if not chase and foe.position.distance_squared_to(fire) <= fire_reach * fire_reach and combat.move_in_world(foe.position, fire - foe.position, 1.5).is_equal_approx(fire):
		if foe.cooldown <= 0.0:
			prepare_enemy_attack(foe, foe.objective, fire)
		return
	if speed <= 0.0 or foe.waypoint >= foe.path.size():
		return
	var next := foe.path[foe.waypoint]
	var motion := foe.position.move_toward(next, speed * delta) - foe.position
	var wall: int = battle.navigation.wall_on_segment(foe.position, foe.position + motion, foe.radius)
	if wall >= 0:
		if foe.cooldown <= 0.0:
			prepare_enemy_attack(foe, Enemy.TARGET_WALL, tower_sys.towers[wall].rail_contact(foe.position), wall)
		return
	var moved: Vector2 = combat.move_in_world(foe.position, motion, foe.radius)
	if moved.is_equal_approx(foe.position) and not motion.is_zero_approx():
		if foe.is_boss and foe.radius > 15.0:
			moved = combat.move_in_world(foe.position, motion, 15.0)
		if moved.is_equal_approx(foe.position):
			# Slide smoothly around minor rock/slope grazes without phasing through rails.
			for turn: float in [0.75, -0.75, 1.35, -1.35]:
				var sidestep := motion.rotated(turn)
				if battle.navigation.wall_on_segment(foe.position, foe.position + sidestep, foe.radius) < 0:
					var cand: Vector2 = combat.move_in_world(foe.position, sidestep, foe.radius)
					if not cand.is_equal_approx(foe.position):
						moved = cand
						break
	foe.acting = not moved.is_equal_approx(foe.position)
	if foe.acting:
		foe.facing = foe.position.direction_to(moved)
		foe.position = moved
		foe.lane_stall = 0.0
	else:
		foe.lane_stall += delta
		if foe.is_boss and foe.lane_stall > 1.25:
			var nudge := foe.position.move_toward(next, speed * delta)
			foe.facing = foe.position.direction_to(nudge)
			foe.position = nudge
			foe.acting = true
			foe.lane_stall = 0.0
	if moved.distance_squared_to(next) < 0.25:
		foe.waypoint += 1
	elif foe.waypoint + 1 < foe.path.size() and moved.distance_squared_to(next) <= (foe.radius + 4.0) ** 2:
		# A shoulder-to-shoulder column can push each walker off the exact corner.
		# Advance only when the next leg is clear for this body's full width.
		var after := foe.path[foe.waypoint + 1]
		if battle.navigation.wall_on_segment(moved, after, foe.radius) < 0 and battle.navigation.clear_segment(moved, after, foe.radius):
			foe.waypoint += 1


func _route_revision_due(foe: Enemy) -> bool:
	var nav = battle.navigation
	if foe.route_revision == nav.revision:
		return false
	# Opening a breach leaves existing routes usable while the crowd replans.
	# New walls and terrain changes still take effect immediately.
	if nav.wall_open_frame < 0 or foe.route_revision != nav.revision - 1 or foe.is_boss:
		return true
	var delay := foe.get_instance_id() % WALL_OPEN_REPLAN_FRAMES
	return Engine.get_physics_frames() >= nav.wall_open_frame + delay


func attack_rail_in_reach(foe: Enemy, index: int) -> bool:
	if index < 0:
		return false
	var contact := tower_sys.towers[index].rail_contact(foe.position)
	if foe.position.distance_squared_to(contact) > (foe.radius + 24.0) ** 2:
		return false
	if foe.cooldown <= 0.0:
		prepare_enemy_attack(foe, Enemy.TARGET_WALL, contact, index)
	return true


func choose_camp_target(foe: Enemy) -> void:
	battle.navigation.sync_walls()
	var stale: bool = foe.route_revision != battle.navigation.revision or foe.lane_stall > 0.20 or foe.waypoint >= foe.path.size()
	var chasing := foe.objective == Enemy.TARGET_PLAYER
	var is_priority := foe.is_boss or foe.kind == Enemy.HERALD
	var siege := foe.siege
	var angry := foe.aggro_player > 0.0
	var sight := BOSS_PLAYER_SIGHT if is_priority else PLAYER_SIGHT
	var leash := sight + (48.0 if chasing else 0.0) + (90.0 if angry else 0.0)
	var eligible: bool = combat.player_hp > 0.0 and foe.position.distance_squared_to(battle.player) <= leash * leash \
			and (is_priority or chasing or _has_chaser_room()) and (angry or can_see_player(foe, leash))
	var radius := minf(foe.radius, 15.0) if foe.is_boss or foe.kind == Enemy.HERALD else foe.radius
	var same_path := false
	var player_path := PackedVector2Array()
	if eligible:
		same_path = chasing and not stale and not foe.path.is_empty() and foe.path[-1].distance_to(battle.player) < 12.0
		if same_path and not foe.path[-1].is_equal_approx(battle.player):
			same_path = battle.navigation.walkable(battle.player, radius) and battle.navigation.clear_segment(foe.path[-1], battle.player, radius)
		player_path = foe.path.slice(foe.waypoint) if same_path else battle.find_motion_path(foe.position, battle.player, radius)
	var pursue: bool = not player_path.is_empty() and battle.navigation.pursuit_distance(foe.position, player_path, radius) <= leash * 1.32
	if pursue:
		foe.objective = Enemy.TARGET_PLAYER
		foe.target_lock = 1.1
		foe.pursued_anger = angry
		if not same_path:
			foe.path = player_path
			foe.waypoint = 0
	elif chasing or stale or foe.objective != Enemy.TARGET_FIRE:
		foe.objective = Enemy.TARGET_FIRE
		foe.target_lock = 0.0
		foe.pursued_anger = false
		foe.path = battle.assault_path(foe.position, foe.lane, radius, siege)
		if foe.path.is_empty():
			foe.path = PackedVector2Array([battle.fire_point])
		foe.waypoint = 0
	foe.route_revision = battle.navigation.revision
	foe.lane_stall = 0.0


func _has_chaser_room() -> bool:
	var active_chasers := 0
	for other in enemies:
		if not other.removed and not other.is_boss and other.kind != Enemy.HERALD and other.objective == Enemy.TARGET_PLAYER:
			active_chasers += 1
			if active_chasers >= MAX_PLAYER_CHASERS:
				return false
	return true


func prepare_enemy_attack(foe: Enemy, target: int, focus: Vector2, slot := -1) -> void:
	var heavy := foe.kind in [Enemy.COLOSSUS, Enemy.HERALD]
	var direct := foe.position.direction_to(focus)
	if not direct.is_zero_approx():
		foe.facing = direct
	foe.tell_span = 0.50 if heavy else 0.295 if foe.kind == Enemy.SHADE else 0.35
	foe.attack_recovery = 0.41 if heavy else 0.27
	var warning_radius := 37.0 if heavy else 28.0
	if foe.is_ossuary_champion():
		foe.tell_span = .76
		foe.attack_recovery = .72
		warning_radius = OSSUARY_SLAM_REACH
	foe.tell = foe.tell_span
	foe.attack_target = target
	foe.attack_slot = slot
	if target == Enemy.TARGET_PLAYER:
		combat.add_ring(foe.position, warning_radius, Color("#ce705c"), foe.tell)


func update_enemy_attack(foe: Enemy, delta: float) -> bool:
	if foe.attack_pose > 0.0:
		return true
	if foe.tell <= 0.0:
		return false
	var prior := foe.tell
	foe.tell = maxf(0.0, foe.tell - delta)
	var rush := maxf(0.0, minf(prior, 0.075) - foe.tell)
	if rush > 0.0 and foe.attack_target == Enemy.TARGET_PLAYER and foe.rooted <= 0.0 and foe.wrapped <= 0.0:
		var to_player := foe.position.distance_to(battle.player)
		var rush_distance := minf(rush * 140.0, maxf(0.0, to_player - 1.5))
		foe.position = combat.move_in_world(foe.position, foe.facing * rush_distance, foe.radius)
	if foe.tell > 0.0:
		return true
	var heavy := foe.kind in [Enemy.COLOSSUS, Enemy.HERALD]
	foe.attack_pose = foe.attack_recovery
	foe.cooldown = 1.02 if not heavy else 1.44
	match foe.attack_target:
		Enemy.TARGET_PLAYER:
			var origin: Vector2 = battle.player
			var reach := 61.0 if heavy else 44.0
			if foe.is_ossuary_champion():
				reach = OSSUARY_SLAM_REACH
			if attack_reaches(foe, origin, reach):
				var damage := 11.0 if foe.kind <= Enemy.SHADE else 19.0
				if foe.is_boss:
					damage = 34.0 if foe.kind == Enemy.HERALD else (24.0 if foe.kind == Enemy.SHADE else 28.0)
				var camp_mult := float(battle.camp_damage_scale()) if battle.has_method("camp_damage_scale") else 1.0
				var scaled := damage * camp_mult * (1.0 + 0.08 * float(battle.run.cycle - 1))
				# Anti-oneshot guardrail: keeps late-game tense and fair without cheap instant kills.
				var is_ext: bool = is_instance_valid(battle.stage) and battle.stage.campaign != null and battle.stage.campaign.extreme_mode
				var is_hard: bool = is_instance_valid(battle.stage) and battle.stage.campaign != null and battle.stage.campaign.hard_mode
				var cap_frac := (0.42 if is_ext else (0.38 if is_hard else 0.34)) if foe.is_boss else (0.35 if is_ext else (0.30 if is_hard else 0.26))
				var hit_cap: float = float(combat.player_hp_max) * cap_frac
				if combat.hurt_player(minf(scaled, hit_cap), foe.position):
					combat.enemy_contact.emit(origin, foe.facing, heavy)
		Enemy.TARGET_FIRE:
			var fire: Vector2 = battle.fire_point
			var fire_hit_reach := maxf(24.0, foe.radius + 14.0) if foe.is_boss else 24.0
			if attack_reaches(foe, fire, fire_hit_reach):
				var is_ext_f: bool = is_instance_valid(battle.stage) and battle.stage.campaign != null and battle.stage.campaign.extreme_mode
				var is_hard_f: bool = is_instance_valid(battle.stage) and battle.stage.campaign != null and battle.stage.campaign.hard_mode
				var fire_scale := 1.28 if is_ext_f else (1.12 if is_hard_f else 1.0)
				battle.hurt_fire(foe.power * fire_scale, true)
				combat.add_ring(fire, 23.0, Color("#fb8b62"), 0.27)
				combat.enemy_contact.emit(fire, foe.facing, heavy)
		Enemy.TARGET_WALL:
			var slot := tower_sys.towers[foe.attack_slot]
			var contact := slot.rail_contact(foe.position)
			if slot.kind == "barricade" and slot.level > 0 and slot.health > 0.0 and foe.position.distance_squared_to(contact) <= (foe.radius + 24.0) ** 2:
				tower_sys.hit_barricade(slot, foe)
				if slot.health <= 0.0:
					battle.navigation.sync_walls()
				combat.enemy_contact.emit(contact, foe.facing, heavy)
	foe.attack_target = Enemy.TARGET_NONE
	return true


func attack_reaches(foe: Enemy, target: Vector2, reach: float) -> bool:
	var offset := target - foe.position
	if offset.length_squared() > reach * reach or (not offset.is_zero_approx() and foe.facing.dot(offset.normalized()) <= 0.13):
		return false
	return combat.move_in_world(foe.position, offset, 1.5).is_equal_approx(target)


func can_see_player(foe: Enemy, sight: float) -> bool:
	if combat.player_hp <= 0.0 or foe.position.distance_squared_to(battle.player) > sight * sight:
		return false
	var lighting = battle.get("light_manager")
	if is_instance_valid(lighting) and lighting.has_method("is_blocked"):
		if lighting.is_blocked(foe.position, battle.player):
			return false
		return battle.navigation.wall_on_segment(foe.position, battle.player, 1.5) < 0
	return battle.navigation.clear_segment(foe.position, battle.player, 1.5)


func move_moth(foe: Enemy, speed: float, delta: float) -> void:
	var target: Vector2 = battle.fire_point
	var nearest := foe.position.distance_squared_to(target)
	var lamp := false
	var hunting_player: bool = can_see_player(foe, MOTH_PLAYER_SIGHT)
	var vessel: Slot
	for slot in tower_sys.towers:
		if slot.kind != "brazier" or not slot.lit:
			continue
		var distance := foe.position.distance_squared_to(slot.position)
		if distance < nearest:
			vessel = slot
			nearest = distance
			target = slot.position
	if hunting_player:
		target = battle.player
	elif battle.lantern_on and battle.oil > 0.0 and foe.position.distance_squared_to(battle.player) < nearest:
		lamp = true
		target = battle.player
	if speed > 0.0:
		var heading := foe.position.direction_to(target)
		if not heading.is_zero_approx():
			foe.facing = heading
		foe.position = foe.position.move_toward(target, speed * delta)
	var remaining := foe.position.distance_squared_to(target)
	var heading := foe.position.direction_to(target)
	var committed := speed > 0.0 and foe.facing.dot(heading) > 0.72
	foe.set_meta(&"moth_dive", 1.0 - smoothstep(14.0, 45.0, sqrt(remaining)) if committed else 0.0)
	if remaining > 14.0 ** 2:
		return
	foe.removed = true
	combat.add_ring(target, 34.0, Color("#f48759"), 0.52)
	var destination: int = combat.MothDestination.HEARTH
	if hunting_player:
		destination = combat.MothDestination.PLAYER
		combat.hurt_player(minf(15.0, float(combat.player_hp_max) * 0.18), foe.position)
	elif lamp:
		destination = combat.MothDestination.LANTERN
		battle.oil = maxf(0.0, battle.oil - 20.0)
		battle.announce("噬火蛾撞上提灯，灯油 -20")
	elif vessel != null:
		destination = combat.MothDestination.BRAZIER
		tower_sys.extinguish(vessel)
		battle.announce("噬火蛾扑灭了一座烽火盆")
	else:
		battle.hurt_fire(15.0, true)
	combat.moth_contact.emit(target, foe.facing, destination, foe)


func cast_haze(foe: Enemy, delta: float) -> bool:
	foe.special = maxf(0.0, foe.special - delta)
	var tower: Slot
	var nearest := 195.0 ** 2
	for slot in tower_sys.towers:
		if slot.kind != "ballista" or slot.disabled > 0.0:
			continue
		var distance := foe.position.distance_squared_to(slot.position)
		if distance < nearest:
			tower = slot
			nearest = distance
	if tower == null or foe.special > 0.0:
		foe.charge = 0.0
		return false
	if foe.rooted > 0.0 or foe.wrapped > 0.0:
		return true
	foe.charge += delta / 1.25
	foe.facing = foe.position.direction_to(tower.position)
	if foe.charge >= 1.0:
		tower.disabled = 4.5
		foe.special = 6.5
		foe.charge = 0.0
		combat.add_shot(foe.position, tower.position, Color("#af769e"), 0.62)
	return true


func toll(foe: Enemy,delta: float) -> bool:
	foe.special -= delta
	if foe.special>0.: return false
	if foe.charge<=0.:
		combat.add_ring(foe.position,130.,Color("#ddb975"),1.3)
		battle.play_cue("iron")
	foe.charge += delta
	if foe.charge<1.35: return true
	foe.special = 9.
	foe.charge = 0.
	battle.play_cue("rite")
	for ally in enemies:
		var infantry := ally.kind == Enemy.CRAWLER or (
			ally.kind == Enemy.COLOSSUS and ally.boss_title.is_empty() and foe.boss_title.is_empty())
		if not ally.removed and infantry and ally.position.distance_squared_to(foe.position)<240.**2:
			if ally.rallied <= 0.:
				combat.add_shot(foe.position,ally.position,Color("#edbd78"),.35)
			ally.rallied = 5.
	return true

func herald_cycle(foe: Enemy, delta: float) -> void:
	foe.special -= delta
	if foe.special > 0.0:
		return
	foe.special = HERALD_INTERVAL
	var affected: PackedVector2Array = tower_sys.extinguish_near(foe.position, 225.0)
	combat.add_ring(foe.position, 225.0, Color("#ab6197"), 0.92)
	if not dawn_light:
		foe.summons += 1
		for i in range(2):
			var minion := spawn(Enemy.CRAWLER, foe.lane)
			if minion != null:
				minion.receipt = "%s/s%d/%d"%[foe.receipt,foe.summons,i]
	combat.herald_cast.emit(foe.position, affected)


func damage_enemy(foe: Enemy, amount: float, flame := false, ignores_armor := false, from_melee := false) -> void:
	if foe == null or foe.removed or foe.dawn_burn_left > 0.0 or amount <= 0.0:
		return
	var armor := foe.armor if not flame and not ignores_armor else 0.0
	if not flame and not ignores_armor and battle.hazards.crystal_buff_at(foe.position):
		armor = minf(0.78, armor + 0.16)
	var sunder := 1.30 if foe.sundered > 0.0 and not flame else 1.0
	var multiplier: float = oath_book.damage_modifier(foe.marked > 0.0, foe.wrapped > 0.0, flame)
	foe.health -= amount * sunder * multiplier * (1.0 - armor)
	if from_melee:
		foe.provoke(3.5)
	if amount >= 2.0:
		foe.hit = 0.13
		if not from_melee:
			combat.enemy_struck.emit(foe.position, foe.kind, flame)
	if foe.health <= 0.0:
		enemy_defeated(foe)


func enemy_defeated(foe: Enemy) -> void:
	foe.removed = true
	combat.enemy_felled.emit(foe)
	kills += 1
	var reward_xp: int = get_def(foe.kind).xp
	xp += reward_xp
	battle.record_defeat(foe, reward_xp)
	combat.enemy_slain.emit(foe.kind, reward_xp, foe.position)
	var rule: Dictionary = oath_book.on_enemy_killed(combat.owned_oaths(), battle.fire_hp,
		battle.night_fraction(), battle.hazards.is_harsh_weather(), foe.burned > 0.0 or foe.lamp_brand_left > 0.0)
	battle.run.gain_materials(foe.reward.x * rule.loot_scale, 0)
	battle.drop_bones(foe.position, foe.reward.y * rule.loot_scale)
	if rule.fire_heal > 0.0:
		battle.heal_fire(rule.fire_heal)
	if battle.run.relics.has("嗜血断刃"):
		combat.player_sys.player_hp = minf(combat.player_sys.player_hp_max, combat.player_sys.player_hp + 2.0)
	combat.add_ring(foe.position, 19.0, Color("#edc488"), 0.36)
	var dust: Dictionary = rule.dust
	if dust.is_empty():
		return
	combat.add_ring(foe.position, dust.radius, Color("#c98256"), 0.44)
	for nearby in enemies:
		if not nearby.removed and nearby.position.distance_squared_to(foe.position) <= float(dust.radius) ** 2:
			nearby.burned = maxf(nearby.burned, dust.burn_seconds)
			damage_enemy(nearby, dust.damage, false, true)
