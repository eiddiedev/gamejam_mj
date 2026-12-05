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
var hook_wait := .35
var bolt_wait := .2
var oil_wait := .5
var ground_wait := 0.
var volley := 0
var dash_serial := 0
var last_print := Vector2.INF
var dash_alight := false

func _init(owner_field: Node2D) -> void:
	field = owner_field

func active() -> bool:
	return not (hooks.is_empty() and bolts.is_empty() and flasks.is_empty() and pools.is_empty() and prints.is_empty())

func advance(delta: float) -> void:
	var hook_rank: int = field.skill("hook")
	var bolt_rank: int = field.skill("bolt")
	var oil_rank: int = field.skill("oil")
	if hook_rank:
		hook_wait -= delta
		if hook_wait <= 0.:
			hook_wait = 2.4 if cast_hooks(hook_rank) else .24
	if bolt_rank:
		bolt_wait -= delta
		if bolt_wait <= 0.:
			bolt_wait = 1.65
			shoot_volley(bolt_rank)
	if oil_rank:
		oil_wait -= delta
		if oil_wait <= 0.:
			oil_wait = (3.1 if oil_rank >= 5 else 3.9) if toss_flasks(oil_rank) else .35
	if not hooks.is_empty(): reel_hooks(delta)
	if not bolts.is_empty(): advance_bolts(delta)
	if not flasks.is_empty(): advance_flasks(delta)
	if not pools.is_empty() or not prints.is_empty(): advance_fire(delta)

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
			field.damage_from_weapon(foe, (23. + line.rank * 3.) * Lessons.rank_power_scale(line.rank), false, "hook", line.rank)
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
				var b_base := (104. if bolt.giant else 42.) * Lessons.rank_power_scale(bolt.rank)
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
			field.damage_from_weapon(foe, 34. * Lessons.rank_power_scale(b_rank), false, "bolt", b_rank)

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
					field.damage_from_weapon(foe, 52. * Lessons.rank_power_scale(st_rank), true, "step", st_rank)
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
				damage = 11.
				break
		for mark in prints:
			if mark.at.distance_squared_to(foe.position)<=23.**2:
				damage += 4.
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
