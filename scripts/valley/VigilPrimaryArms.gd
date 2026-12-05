extends RefCounted
## Field-space fronts are sampled by both collision and the batched renderer.
const SPARK_WINDUP := .22
const Lessons := preload("res://scripts/valley/VigilLessons.gd")
const HAWK_TURN_RATE := TAU * 3.6
const HAWK_FOLLOW_THROUGH := .10
const FLINT_OFFSETS := [Vector2(21,-8),Vector2(-21,-8),Vector2(40,-24),Vector2(-40,-24),Vector2(0,-34)]
var field: Node2D
var waves: Array[Dictionary] = []
var bolts: Array[Dictionary] = []
var charges: Array[Dictionary] = []
var formation_heading := Vector2.ZERO
var headings := PackedFloat64Array()
var banks := PackedFloat64Array()
var follow_through := PackedFloat64Array()
var recent_targets: Dictionary = {}
var next_flint := 0
var salvo_due := false
var salvo_landed := false
var spoke_hits: Dictionary = {}
var spoke_pass := -1

func _init(owner_field: Node2D) -> void:
	field = owner_field

func blade_cut(origin: Vector2, dir: Vector2, rank: int, combo: int, heavy: bool, connected: bool, damage: float) -> void:
	if heavy and rank < 4 or not heavy and (rank < 3 or combo != 3): return
	var count := 3 if not heavy and rank >= 5 else (2 if heavy and rank >= 8 else 1)
	var terminal := heavy and rank >= 6
	var scale := Lessons.rank_power_scale(rank)
	for i in count:
		var spread := .22 if heavy else .43
		var forward := dir.rotated((i-(count-1)*.5)*spread)
		waves.append({"origin":origin,"dir":forward,"age":0.,"heavy":heavy,"terminal":terminal,"rank":rank,
			"width":(92. if terminal else 58. if heavy else 35.) * (1.15 if rank >= 8 else 1.0),
			"distance":(320. if terminal else 248. if heavy else 196.) * (1.12 if rank >= 9 else 1.0),
			"damage":damage*(.94 if terminal else .63 if heavy else .45)*scale,
			"accent":heavy and not connected,"hit":{}})

static func front(wave: Dictionary, fraction: float, side: float) -> Vector2:
	var dir: Vector2 = wave.dir
	var width := float(wave.width)*lerpf(.28,1.,smoothstep(0.,.48,fraction))
	return wave.origin + dir*(26.+float(wave.distance)*fraction - side*side*width*.48) + dir.orthogonal()*side*width

func step_waves(delta: float) -> void:
	for i in range(waves.size()-1,-1,-1):
		var wave := waves[i]
		var previous := float(wave.age)
		wave.age = minf(1., previous + delta/(.42 if wave.heavy else .29))
		var width := float(wave.width)*lerpf(.28,1.,smoothstep(0.,.48,wave.age))
		for foe in field.combat.enemies:
			if foe.removed or wave.hit.has(foe): continue
			var dir: Vector2 = wave.dir
			var lateral: float = (foe.position-Vector2(wave.origin)).dot(dir.orthogonal())
			if absf(lateral) > width+foe.radius: continue
			var side := clampf(lateral/width,-1.,1.)
			var before := front(wave,previous,side)
			var after := front(wave,wave.age,side)
			var closest := Geometry2D.get_closest_point_to_segment(foe.position,before,after)
			if foe.position.distance_squared_to(closest) > (foe.radius+7.)**2: continue
			if not field.sword_reaches(wave.origin,foe.position): continue
			wave.hit[foe] = true
			foe.velocity_hit = dir
			if not foe.is_boss:
				foe.knock += dir*(35. if wave.heavy else 16.)
			field.damage_from_weapon(foe, wave.damage, false, "blade", int(wave.get("rank", field.skill("blade"))))
			if wave.accent:
				wave.accent = false
				field.blade_wave_impact.emit(dir,wave.terminal)
		if wave.age >= 1.: waves.remove_at(i)

func spark_count() -> int:
	return Lessons.spark_count(field.skill("spark"))

func mount(index: int) -> Vector2:
	var socket: Vector2 = FLINT_OFFSETS[index]
	var forward: Vector2 = field.aim if formation_heading.is_zero_approx() else formation_heading
	var offset := forward.orthogonal()*socket.x + forward*socket.y
	var place: Vector2 = field.player+offset
	return field.player if field.light_manager.is_blocked(field.player,place) else place

func hawk_angle(index: int) -> float:
	return headings[index] if index < headings.size() else field.aim.angle()

func hawk_bank(index: int) -> float:
	return banks[index] if index < banks.size() else 0.

func steer_hawks(delta: float) -> void:
	var count := spark_count()
	if count == 0 or delta <= 0.: return
	var aim: Vector2 = field.aim
	if formation_heading.is_zero_approx(): formation_heading = aim
	var orbit_step := angle_difference(formation_heading.angle(),aim.angle()) * (1. - exp(-8.*delta))
	formation_heading = formation_heading.rotated(orbit_step)
	while headings.size() < count:
		headings.append(formation_heading.angle())
		banks.append(0.)
		follow_through.append(0.)
	for i in count:
		var desired := aim.angle()
		var blend := 1. - exp(-9.*delta)
		if follow_through[i] > 0.:
			follow_through[i] = maxf(0.,follow_through[i]-delta)
			blend = 0.
		for charge in charges:
			if charge.stone != i: continue
			if is_instance_valid(charge.target) and not charge.target.removed:
				var bearing := mount(i).direction_to(charge.target.position)
				desired = headings[i] if bearing.is_zero_approx() else bearing.angle()
				# Ease in and brake through the existing priming animation. Limit tracking
				# speed even if a moving target crosses the muzzle just before release.
				var elapsed := SPARK_WINDUP - float(charge.left)
				var before := smoothstep(0.,SPARK_WINDUP,elapsed)
				var after := smoothstep(0.,SPARK_WINDUP,elapsed + delta)
				blend = (after-before)/(1.-before) if before < .99999 else 1.
			break
		var turn := clampf(angle_difference(headings[i],desired)*blend,-HAWK_TURN_RATE*delta,HAWK_TURN_RATE*delta)
		headings[i] = wrapf(headings[i]+turn,-PI,PI)
		var roll := clampf(turn/delta*.025,-.31,.31)
		banks[i] = lerpf(banks[i],roll,1.-exp(-13.*delta))

func closest(origin: Vector2, reach: float, excluded: Dictionary, avoid: Dictionary) -> Node2D:
	var best: Node2D
	var score := INF
	for foe in field.combat.enemies:
		if foe.removed or excluded.has(foe): continue
		var distance := origin.distance_squared_to(foe.position)
		if distance > reach*reach: continue
		distance += reach*reach if avoid.has(foe) else 0.
		if distance < score and field.reachable_target(foe,origin):
			best = foe
			score = distance
	return best

func prime() -> bool:
	var count := spark_count()
	if count <= 0 or not charges.is_empty(): return false
	var salvo: bool = count == 4 and field.skill("spark")==6 and salvo_due
	if next_flint >= count: next_flint = 0
	if next_flint == 0: recent_targets.clear()
	for n in (count if salvo else 1):
		var index := n if salvo else next_flint
		var origin := mount(index)
		var target := closest(origin,240. if count == 1 else 260.,{},recent_targets)
		if not target: continue
		recent_targets[target] = true
		charges.append({"stone":index,"target":target,"left":SPARK_WINDUP,"salvo":salvo})
	if charges.is_empty(): return false
	if salvo:
		salvo_landed = false
		salvo_due = false
	else:
		next_flint = (next_flint+1)%count
		salvo_due = next_flint==0
	field.spark_wait = 2.2 if count == 1 else 3.2 / count
	return true

func projectile(at: Vector2, dir: Vector2, rank: int, salvo: bool, branch: bool, excluded: Dictionary) -> void:
	bolts.append({"at":at,"start":at,"dir":dir,"life":.26 if branch else .48,
		"pierce":1 if rank>=4 and not branch else 0,"fork":rank>=5 and not branch,
		"salvo":salvo,"branch":branch,"hit":excluded.duplicate(),"impact":Vector2.INF})

func fork_bolt(bolt: Dictionary, impact: Vector2) -> void:
	if not bolt.fork: return
	var excluded: Dictionary = bolt.hit.duplicate()
	for i in 2:
		var target := closest(impact,154.,excluded,{})
		if not target: break
		projectile(impact,impact.direction_to(target.position),0,bolt.salvo,true,bolt.hit)
		excluded[target] = true

func step_bolts(delta: float) -> void:
	for i in range(bolts.size()-1,-1,-1):
		var bolt := bolts[i]
		var start: Vector2 = bolt.at
		var end: Vector2 = start + Vector2(bolt.dir)*770.*minf(delta,bolt.life)
		bolt.life -= delta
		# Resolve in travel order so the first body on the ray consumes piercing.
		var done := false
		for pass_index in range(1+int(bolt.pierce)):
			var victim: Node2D
			var best := INF
			for foe in field.combat.enemies:
				if foe.removed or bolt.hit.has(foe): continue
				var near := Geometry2D.get_closest_point_to_segment(foe.position,start,end)
				var dist := start.distance_squared_to(near)
				if dist<best and near.distance_squared_to(foe.position)<(foe.radius+4.)**2 and field.reachable_target(foe,start):
					best = dist
					victim = foe
			if not victim: break
			if bolt.salvo and not salvo_landed:
				salvo_landed = true
				field.weapon_impact.emit(bolt.dir, 6.8)
			bolt.hit[victim] = true
			bolt.impact = victim.position
			if not bolt.branch:
				field.missile_contact.emit(victim.position,bolt.dir,true,bolt.salvo)
			var s_rank: int = field.skill("spark")
			var s_base := (17. if bolt.branch else 32. if bolt.salvo else 24.) * Lessons.rank_power_scale(s_rank)
			field.damage_from_weapon(victim, s_base, true, "spark", s_rank)
			field.consume_skill_debut("spark")
			if bolt.pierce <= 0:
				done = true
				break
			bolt.pierce -= 1
		if done or bolt.life<=0. or field.light_manager.is_blocked(start,end):
			if bolt.impact != Vector2.INF: fork_bolt(bolt,bolt.impact)
			bolts.remove_at(i)
		else: bolt.at = end

func advance_spark(delta: float) -> void:
	step_bolts(delta)
	steer_hawks(delta)
	var ready := true
	for charge in charges:
		charge.left -= delta
		if charge.left > 0.:
			ready = false
			continue
		var target = charge.target
		var at := mount(charge.stone)
		if not is_instance_valid(target) or not field.reachable_target(target,at): continue
		var bearing := at.direction_to(target.position)
		if not bearing.is_zero_approx() and absf(angle_difference(hawk_angle(charge.stone),bearing.angle())) > .02:
			if charge.left > -.25: ready = false
			else: charge.target = null
	if ready and not charges.is_empty():
		var fired := false
		for index in range(charges.size()-1,-1,-1):
			var charge := charges[index]
			var at := mount(charge.stone)
			if not is_instance_valid(charge.target) or not field.reachable_target(charge.target,at): continue
			var dir := Vector2.from_angle(hawk_angle(charge.stone))
			var nozzle := at+dir*10.
			projectile(at if field.light_manager.is_blocked(at,nozzle) else nozzle,dir,field.skill("spark"),charge.salvo,false,{})
			follow_through[charge.stone] = HAWK_FOLLOW_THROUGH
			fired = true
		if fired: field.play_cue("fly_ember")
		charges.clear()
	field.spark_wait -= delta
	if field.spark_wait <= 0. and charges.is_empty():
		if not prime(): field.spark_wait = .2
