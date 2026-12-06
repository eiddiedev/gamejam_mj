extends RefCounted
## Night-local moving hooks, crossbow bolts, flasks and burning ground, in field units.
const Enemy := preload("res://scripts/entities/EnemyController.gd")
const Lessons := preload("res://scripts/valley/VigilLessons.gd")
var field: Node2D
var hooks: Array[Dictionary] = []
var bolts: Array[Dictionary] = []
var flasks: Array[Dictionary] = []
var pools: Array[Dictionary] = []
var prints: Array[Dictionary] = []
var quakes: Array[Dictionary] = []
var frost_shards: Array[Dictionary] = []
var frost_novas: Array[Dictionary] = []
var reapers: Array[Dictionary] = []
var hook_wait := .35
var bolt_wait := .2
var oil_wait := .5
var quake_wait := .8
var frost_wait := .9
var reaper_wait := .6
var ground_wait := 0.
var volley := 0
var dash_serial := 0
var last_print := Vector2.INF
var dash_alight := false

func _init(owner_field: Node2D) -> void:
	field = owner_field

func active() -> bool:
	return not (hooks.is_empty() and bolts.is_empty() and flasks.is_empty() and pools.is_empty() and prints.is_empty() and quakes.is_empty() and frost_shards.is_empty() and frost_novas.is_empty() and reapers.is_empty())

func advance(delta: float) -> void:
	var hook_rank: int = field.skill("hook")
	var bolt_rank: int = field.skill("bolt")
	var oil_rank: int = field.skill("oil")
	var quake_rank: int = field.skill("quake")
	var frost_rank: int = field.skill("frost")
	var reaper_rank: int = field.skill("reaper")
	if hook_rank:
		hook_wait -= delta
		if hook_wait <= 0.:
			hook_wait = 2.6 if cast_hooks(hook_rank) else .24
	if bolt_rank:
		bolt_wait -= delta
		if bolt_wait <= 0.:
			bolt_wait = 1.80
			shoot_volley(bolt_rank)
	if oil_rank:
		oil_wait -= delta
		if oil_wait <= 0.:
			oil_wait = (3.4 if oil_rank >= 5 else 4.2) if toss_flasks(oil_rank) else .35
	if quake_rank:
		quake_wait -= delta
		if quake_wait <= 0.:
			var q_cd := maxf(2.3, 3.7 - 0.13 * float(quake_rank - 1))
			quake_wait = q_cd if trigger_quake(quake_rank) else .30
	if frost_rank:
		frost_wait -= delta
		if frost_wait <= 0.:
			var f_cd := maxf(2.0, 3.1 - 0.11 * float(frost_rank - 1))
			frost_wait = f_cd if trigger_frost(frost_rank) else .28
	if reaper_rank:
		reaper_wait -= delta
		if reaper_wait <= 0.:
			var r_cd := maxf(1.6, 2.5 - 0.09 * float(reaper_rank - 1))
			reaper_wait = r_cd if launch_reapers(reaper_rank) else .25
	if not hooks.is_empty(): reel_hooks(delta)
	if not bolts.is_empty(): advance_bolts(delta)
	if not flasks.is_empty(): advance_flasks(delta)
	if not pools.is_empty() or not prints.is_empty(): advance_fire(delta)
	if not quakes.is_empty(): advance_quakes(delta)
	if not frost_shards.is_empty(): advance_frost_shards(delta)
	if not frost_novas.is_empty(): advance_frost_novas(delta)
	if not reapers.is_empty(): advance_reapers(delta)

func target_along(direction: Vector2, reach: float, excluded: Array, forward_only: bool) -> Node2D:
	var best: Node2D
	var best_score := INF
	for foe in field.combat.enemies:
		if foe.removed or foe in excluded: continue
		var offset: Vector2 = foe.position - field.player
		var distance := offset.length()
		if distance > reach: continue
		var alignment := direction.dot(offset.normalized())
		if forward_only and alignment < .08: continue
		var score := distance + (1.-alignment)*reach*.6
		if score < best_score and field.reachable_target(foe, field.player):
			best = foe
			best_score = score
	return best

func cast_hooks(rank: int) -> bool:
	var count := 3 if rank >= 6 else (2 if rank >= 3 else 1)
	var taken: Array = []
	for i in count:
		var angle := (i - (count-1)*.5)*.78
		var dir: Vector2 = field.aim.rotated(angle)
		var foe := target_along(dir, 269. if rank >= 2 else 180., taken, true)
		if foe == null: continue
		taken.append(foe)
		var destination: Vector2 = field.player + field.aim*51. if rank >= 4 else field.player.move_toward(foe.position,65.)
		hooks.append({"foe":foe, "at":field.player, "from":field.player, "to":destination,
			"rank":rank, "attached":false, "hit":{}, "age":0.})
	if not taken.is_empty(): field.play_cue("shear")
	return not taken.is_empty()

func reel_hooks(delta: float) -> void:
	for i in range(hooks.size()-1,-1,-1):
		var line := hooks[i]
		var foe = line.foe
		line.age += delta
		if not is_instance_valid(foe) or foe.removed or line.age > .95:
			hooks.remove_at(i)
			continue
		if not line.attached:
			line.at = line.at.move_toward(foe.position,delta*760.)
			if line.at.distance_to(foe.position) > 2.: continue
			line.attached = true
			if field.consume_skill_debut("hook"):
				field.combat.add_shot(field.player,foe.position,Color("#9bafb6"),.18)
			field.damage_from_weapon(foe, (19. + line.rank * 2.4) * Lessons.rank_power_scale(line.rank), false, "hook", line.rank)
			if foe.removed or is_boss(foe):
				hooks.remove_at(i)
				continue
			if foe.kind in [Enemy.COLOSSUS,Enemy.BELL]:
				field.chill(foe,.45,.85)
				hooks.remove_at(i)
				continue
		var before: Vector2 = foe.position
		var motion: Vector2 = before.move_toward(line.to,delta*440.) - before
		foe.position = field.motion_against_world(before,motion,foe.radius)
		line.at = foe.position
		foe.rooted = maxf(foe.rooted,.16)
		if line.rank >= 5:
			for other in field.combat.enemies:
				if other.removed or other == foe or is_boss(other) or line.hit.has(other.get_instance_id()): continue
				var near := Geometry2D.get_closest_point_to_segment(other.position,field.player,line.at)
				if near.distance_to(other.position) < other.radius+5.:
					field.chill(other,.65,.9)
					line.hit[other.get_instance_id()] = true
		if before.is_equal_approx(foe.position) or foe.position.distance_squared_to(line.to)<4.:
			hooks.remove_at(i)

func shoot_volley(rank: int) -> void:
	volley += 1
	var heavy := rank >= 5 and volley % 3 == 0
	var giant := rank >= 6 and heavy
	var count := 3 if rank >= 8 and not giant else (2 if rank >= 3 and not giant else 1)
	for i in count:
		var dir: Vector2 = field.aim
		var at: Vector2 = field.player + dir*12. + dir.orthogonal()*(i*6.-3.)
		bolts.append({"at":at,"dir":dir,"left":468. if heavy else 350.,"rank":rank,
			"pierce":64 if heavy else (3 if rank >= 2 else 1),"giant":giant,"hit":{},"delay":i*.12})
	field.play_cue("bowstring")

func advance_bolts(delta: float) -> void:
	for i in range(bolts.size()-1,-1,-1):
		var bolt := bolts[i]
		if bolt.delay > 0.:
			bolt.delay -= delta
			continue
		var start: Vector2 = bolt.at
		var distance := minf(bolt.left, delta*685.)
		var end: Vector2 = start + bolt.dir*distance
		if field.light_manager.is_blocked(start,end):
			end = start
			bolt.left = 0.
		else:
			var candidates: Array = []
			for foe in field.combat.enemies:
				if foe.removed or bolt.hit.has(foe.get_instance_id()): continue
				var near := Geometry2D.get_closest_point_to_segment(foe.position,start,end)
				if foe.position.distance_squared_to(near) <= (foe.radius+(12. if bolt.giant else 5.))**2:
					candidates.append(foe)
			candidates.sort_custom(func(a,b): return start.distance_squared_to(a.position)<start.distance_squared_to(b.position))
			for foe in candidates:
				if foe.removed: continue
				if bolt.giant and bolt.hit.is_empty():
					field.weapon_impact.emit(bolt.dir, 8.6)
				if bolt.hit.is_empty():
					field.missile_contact.emit(foe.position,bolt.dir,false,bolt.giant)
				bolt.hit[foe.get_instance_id()] = true
				if field.consume_skill_debut("bolt"):
					field.combat.add_shot(start-bolt.dir*24.,foe.position,Color("#e1f4ff"),.19)
				var b_base := (84. if bolt.giant else 35.) * Lessons.rank_power_scale(bolt.rank)
				field.damage_from_weapon(foe, b_base, false, "bolt", bolt.rank)
				if bolt.rank >= 4 and not foe.removed and not is_boss(foe) and foe.kind not in [Enemy.COLOSSUS,Enemy.BELL]:
					foe.position = field.motion_against_world(foe.position,bolt.dir*22.,foe.radius)
				bolt.pierce -= 1
				if bolt.pierce <= 0:
					end = foe.position
					break
		bolt.at = end
		bolt.left -= distance
		if bolt.left <= .01 or bolt.pierce <= 0:
			bolts.remove_at(i)
			if bolt.giant: splinter(end,bolt.dir,bolt.hit.is_empty())

func splinter(at: Vector2, dir: Vector2, pending_impact: bool) -> void:
	for i in 7:
		var end := at+dir.rotated((i-3)*.21)*(85.-absf(i-3)*6.)
		field.combat.add_shot(at,end,Color("#b9d7e8"),.21)
	for foe in field.combat.enemies:
		var offset: Vector2 = foe.position - at
		if not foe.removed and offset.length_squared() <= 85.**2 and dir.dot(offset.normalized()) >= .76 and not field.light_manager.is_blocked(at,foe.position):
			if pending_impact:
				pending_impact = false
				field.weapon_impact.emit(dir, 8.6)
			var b_rank: int = field.skill("bolt")
			field.damage_from_weapon(foe, 28. * Lessons.rank_power_scale(b_rank), false, "bolt", b_rank)

func toss_flasks(rank: int) -> bool:
	var target := target_along(-field.aim,310.,[],false)
	if target == null: return false
	var toward: Vector2 = field.player.direction_to(target.position)
	var landing: Vector2 = target.position.move_toward(field.player,24.)
	var count := 3 if rank >= 6 else (2 if rank>=3 else 1)
	for i in count:
		var at := landing+toward.orthogonal()*((i-(count-1)*.5)*48.)
		if rank >= 6: at = landing+toward*((i-1)*58.)
		flasks.append({"from":field.player,"to":at,"age":-i*.12,"rank":rank,"index":i})
	return true

func advance_flasks(delta: float) -> void:
	for i in range(flasks.size()-1,-1,-1):
		var bottle := flasks[i]
		bottle.age += delta
		if bottle.age < .47: continue
		flasks.remove_at(i)
		var rank: int = bottle.rank
		var radius := 60. if rank >= 5 else (49. if rank >= 2 else 33.)
		# A broken trailing bottle spills first. Flame crosses touching oil in sequence.
		var wait := .65 if rank >= 5 and bottle.index > 0 else 0.
		if wait > 0.:
			for source in pools:
				if source.wait <= 0. and source.at.distance_to(bottle.to) < source.radius+radius:
					wait = .14
					break
		pools.append({"at":bottle.to,"radius":radius,"wait":wait,"left":4.75 if rank>=4 else 2.9,"linked":false,"rank":rank})
		if bottle.index == 0:
			if field.consume_skill_debut("oil"):
				field.combat.add_ring(bottle.to,radius,Color("#eb994e"),.3)
			field.play_cue("burn")

func start_dash() -> void:
	dash_serial += 1
	last_print = Vector2.INF
	dash_alight = false

func mark_step(start: Vector2,end: Vector2) -> void:
	if last_print == Vector2.INF: last_print = start
	while end.distance_to(last_print) >= 16.:
		last_print = last_print.move_toward(end,16.)
		prints.append({"at":last_print,"id":dash_serial,"left":1.25,"burst":.14 if dash_alight else -1.,"fired":false})

func ignite_dash() -> void:
	dash_alight = true
	var index := 0
	for print_mark in prints:
		if print_mark.id == dash_serial:
			print_mark.burst = index*.045
			index += 1

func advance_fire(delta: float) -> void:
	for i in range(pools.size()-1,-1,-1):
		var pool := pools[i]
		if pool.wait > 0.:
			pool.wait -= delta
			continue
		if pool.rank >= 5 and not pool.linked:
			pool.linked = true
			for neighbor in pools:
				if neighbor.wait > .14 and pool.at.distance_to(neighbor.at) <= pool.radius + neighbor.radius:
					neighbor.wait = .14
		pool.left -= delta
		if pool.left <= 0.: pools.remove_at(i)
	for i in range(prints.size()-1,-1,-1):
		var mark := prints[i]
		mark.left -= delta
		if mark.burst >= 0. and not mark.fired:
			mark.burst -= delta
			if mark.burst <= 0.:
				mark.fired = true
				field.combat.add_ring(mark.at,32.,Color("#ffaf61"),.27)
				for foe in field.combat.enemies:
					if foe.removed or foe.position.distance_squared_to(mark.at)>32.**2 or foe.get_meta("boot_flame_id",-1) == mark.id: continue
					foe.set_meta("boot_flame_id",mark.id)
					var st_rank: int = field.skill("step")
					field.damage_from_weapon(foe, 43. * Lessons.rank_power_scale(st_rank), true, "step", st_rank)
		if mark.left <= 0.: prints.remove_at(i)
	ground_wait -= delta
	if ground_wait > 0.: return
	ground_wait = .30
	var ignitions := 0
	var ignition_center := Vector2.ZERO
	for foe in field.combat.enemies:
		if foe.removed: continue
		var damage := 0.
		for pool in pools:
			if pool.wait <= 0. and pool.at.distance_squared_to(foe.position) <= pool.radius**2:
				damage = 9.5
				break
		for mark in prints:
			if mark.at.distance_squared_to(foe.position)<=23.**2:
				damage += 3.2
				break
		if damage > 0.:
			if foe.burned <= 0. and foe.lamp_brand_left <= 0.:
				ignitions += 1
				ignition_center += foe.position
			foe.burned = maxf(foe.burned,.45)
			var o_rank: int = field.skill("oil")
			field.damage_from_weapon(foe, damage * Lessons.rank_power_scale(o_rank), true, "oil", o_rank)
	if ignitions >= 3:
		field.weapon_impact.emit(field.player.direction_to(ignition_center/ignitions), 6.4)

func shatter(foe) -> void:
	if field.skill("lamp") < 6 or foe.frozen_left <= 0. or foe.lamp_brand_left <= 0.: return
	var source_visible: bool = foe.kind != Enemy.SHADE or foe.lit
	var newly_ignited := 0
	var effects: Array = field.combat.effects_layer.effects
	if source_visible:
		effects.append({"a":foe.position,"radius":72.,"tint":Color("#987ceb"),"left":.54,"duration":.54,"element":&"shatter"})
	for other in field.combat.enemies:
		if other == foe or other.removed or foe.position.distance_squared_to(other.position)>72.**2: continue
		if other.lamp_brand_left<=0. and other.burned<=0.: newly_ignited += 1
		other.lamp_brand_left = maxf(other.lamp_brand_left,1.25)
		other.lamp_brand_dps = maxf(other.lamp_brand_dps,14.)
		if source_visible and (other.kind != Enemy.SHADE or other.lit):
			effects.append({"a":foe.position,"b":other.position,"tint":Color("#ff813c"),"left":.24,"duration":.24,"element":&"transfer"})
	if source_visible: field.element_fracture.emit(foe.position,newly_ignited)

static func is_boss(foe) -> bool:
	return foe.kind == Enemy.HERALD or not foe.boss_title.is_empty()

func trigger_quake(rank: int) -> bool:
	var radius := 105.0 + 10.0 * float(rank - 1)
	var has_target := false
	for foe in field.combat.enemies:
		if not foe.removed and foe.position.distance_squared_to(field.player) <= (radius + 45.0) ** 2:
			has_target = true
			break
	if not has_target:
		return false
	quakes.append({"at": field.player, "radius": radius, "rank": rank, "age": 0.0, "duration": 0.42, "hit": {}, "aftershock": rank >= 5})
	field.combat.add_ring(field.player, radius, Color("#f2b65a"), 0.42)
	field.play_cue("hammer")
	return true

func advance_quakes(delta: float) -> void:
	for i in range(quakes.size() - 1, -1, -1):
		var q: Dictionary = quakes[i]
		q.age += delta
		var frac := clampf(float(q.age) / float(q.duration), 0.0, 1.0)
		var cur_r := float(q.radius) * frac
		var dmg := (38.0 + 4.8 * float(q.rank)) * float(q.get("scale", 1.0)) * Lessons.rank_power_scale(int(q.rank))
		for foe in field.combat.enemies:
			if foe.removed or q.hit.has(foe.get_instance_id()):
				continue
			var d := float(q.at.distance_to(foe.position))
			if d <= cur_r + foe.radius:
				q.hit[foe.get_instance_id()] = true
				field.damage_from_weapon(foe, dmg, false, "quake", int(q.rank))
				if not foe.removed and not is_boss(foe) and foe.kind != Enemy.MOTH:
					var push: Vector2 = q.at.direction_to(foe.position)
					if not push.is_zero_approx():
						foe.position = field.motion_against_world(foe.position, push * 26.0, foe.radius)
		if q.age >= q.duration:
			var do_after: bool = bool(q.get("aftershock", false))
			var origin: Vector2 = q.at
			var rad: float = float(q.radius) * 1.22
			var rnk: int = int(q.rank)
			quakes.remove_at(i)
			if do_after:
				quakes.append({"at": origin, "radius": rad, "rank": rnk, "age": 0.0, "duration": 0.38, "hit": {}, "aftershock": false, "scale": 0.75})
				field.combat.add_ring(origin, rad, Color("#ff8f45"), 0.38)

func trigger_frost(rank: int) -> bool:
	var radius := 130.0 + 10.0 * float(rank - 1)
	var targets: Array = []
	for foe in field.combat.enemies:
		if not foe.removed and foe.position.distance_squared_to(field.player) <= (radius + 130.0) ** 2:
			targets.append(foe)
	if targets.is_empty():
		return false
	# Prioritize airborne moths and shades for frost shards!
	targets.sort_custom(func(a, b):
		var pa := 0 if a.kind in [Enemy.MOTH, Enemy.SHADE] else 1
		var pb := 0 if b.kind in [Enemy.MOTH, Enemy.SHADE] else 1
		if pa != pb: return pa < pb
		return field.player.distance_squared_to(a.position) < field.player.distance_squared_to(b.position))
	var nova_dmg := (22.0 + 3.2 * float(rank)) * Lessons.rank_power_scale(rank)
	field.combat.add_ring(field.player, radius, Color("#8ce0ff"), 0.55)
	frost_novas.append({"at": field.player, "radius": radius, "rank": rank, "age": 0.0, "duration": 0.62})
	for foe in field.combat.enemies:
		if foe.removed or foe.position.distance_squared_to(field.player) > radius * radius:
			continue
		if foe.kind == Enemy.SHADE:
			foe.revealed_left = maxf(foe.revealed_left, 2.5 if rank >= 6 else 1.8)
		field.chill(foe, 0.45, 2.4 if rank >= 6 else 1.8)
		if rank >= 4 and not is_boss(foe) and foe.frost_immunity <= 0.0:
			foe.frozen_left = maxf(foe.frozen_left, 1.15)
			foe.frost_immunity = 3.2
		field.damage_from_weapon(foe, nova_dmg, false, "frost", rank)
	var shard_count := 5 if rank >= 8 else (4 if rank >= 5 else (3 if rank >= 2 else 2))
	for i in shard_count:
		var tgt = targets[i % targets.size()]
		var dir: Vector2 = field.player.direction_to(tgt.position)
		if dir.is_zero_approx(): dir = Vector2.RIGHT.rotated(TAU * float(i) / float(shard_count))
		frost_shards.append({"at": field.player + dir * 10.0, "target": tgt, "dir": dir, "rank": rank, "left": 1.1})
	field.play_cue("crystal")
	return true

func advance_frost_shards(delta: float) -> void:
	for i in range(frost_shards.size() - 1, -1, -1):
		var s: Dictionary = frost_shards[i]
		s.left -= delta
		if s.left <= 0.0:
			frost_shards.remove_at(i)
			continue
		if is_instance_valid(s.target) and not s.target.removed:
			var want: Vector2 = s.at.direction_to(s.target.position)
			if not want.is_zero_approx():
				s.dir = s.dir.lerp(want, minf(1.0, delta * 9.0)).normalized()
		s.at = s.at + s.dir * (520.0 * delta)
		var hit_foe = null
		for foe in field.combat.enemies:
			if not foe.removed and foe.position.distance_squared_to(s.at) <= (foe.radius + 14.0) ** 2:
				hit_foe = foe
				break
		if hit_foe != null:
			var sdmg := (25.0 + 3.6 * float(s.rank)) * Lessons.rank_power_scale(int(s.rank))
			if hit_foe.kind == Enemy.SHADE:
				hit_foe.revealed_left = maxf(hit_foe.revealed_left, 2.2)
			field.chill(hit_foe, 0.45, 2.0)
			field.combat.add_ring(hit_foe.position, 28.0, Color("#7ef4ff"), 0.34)
			field.damage_from_weapon(hit_foe, sdmg, false, "frost", int(s.rank))
			frost_shards.remove_at(i)

func advance_frost_novas(delta: float) -> void:
	for i in range(frost_novas.size() - 1, -1, -1):
		var fn: Dictionary = frost_novas[i]
		fn.age = float(fn.age) + delta
		if float(fn.age) >= float(fn.duration):
			frost_novas.remove_at(i)

func launch_reapers(rank: int) -> bool:
	var reach := 315.0 if rank >= 2 else 235.0
	var candidates: Array = []
	for foe in field.combat.enemies:
		if not foe.removed and foe.position.distance_squared_to(field.player) <= reach * reach:
			candidates.append(foe)
	if candidates.is_empty():
		return false
	# Prioritize backline hexers, bell-bearers, and wounded targets!
	candidates.sort_custom(func(a, b):
		var pa := 0 if a.kind in [Enemy.HEXER, Enemy.BELL] else (1 if a.health < a.max_health * 0.45 else 2)
		var pb := 0 if b.kind in [Enemy.HEXER, Enemy.BELL] else (1 if b.health < b.max_health * 0.45 else 2)
		if pa != pb: return pa < pb
		return field.player.distance_squared_to(a.position) < field.player.distance_squared_to(b.position))
	var count := 3 if rank >= 6 else (2 if rank >= 3 else 1)
	var base_dir: Vector2 = field.player.direction_to(candidates[0].position)
	if base_dir.is_zero_approx(): base_dir = field.aim
	for i in count:
		var spread := (float(i) - (float(count) - 1.0) * 0.5) * 0.38
		var dir := base_dir.rotated(spread)
		reapers.append({"at": field.player + dir * 12.0, "origin": field.player, "dir": dir, "reach": reach, "rank": rank, "age": 0.0, "duration": 1.15, "hit_out": {}, "hit_back": {}})
	field.play_cue("shear")
	return true

func advance_reapers(delta: float) -> void:
	for i in range(reapers.size() - 1, -1, -1):
		var r: Dictionary = reapers[i]
		r.age += delta
		var t := clampf(float(r.age) / float(r.duration), 0.0, 1.0)
		var out_dist := sin(t * PI) * float(r.reach)
		var curve := sin(t * TAU) * 34.0
		var side: Vector2 = r.dir.orthogonal()
		var anchor: Vector2 = r.origin.lerp(field.player, smoothstep(0.5, 1.0, t))
		r.at = anchor + r.dir * out_dist + side * curve
		var returning := t >= 0.5
		var hit_map: Dictionary = r.hit_back if returning else r.hit_out
		var dmg := (32.0 + 4.2 * float(r.rank)) * Lessons.rank_power_scale(int(r.rank))
		for foe in field.combat.enemies:
			if foe.removed or hit_map.has(foe.get_instance_id()):
				continue
			if foe.position.distance_squared_to(r.at) <= (foe.radius + 22.0) ** 2:
				hit_map[foe.get_instance_id()] = true
				var was_alive: bool = not foe.removed
				field.damage_from_weapon(foe, dmg, false, "reaper", int(r.rank))
				if was_alive and foe.removed and int(r.rank) >= 5:
					field.combat.player_sys.player_hp = minf(field.combat.player_sys.player_hp_max, field.combat.player_sys.player_hp + 3.0)
		if t >= 1.0:
			reapers.remove_at(i)
