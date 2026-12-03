extends "res://tools/valley/profile_feedback.gd"
## Run headless with --fixed-fps 60. With no filters this measures all four builds,
## three formations and three layouts, plus each single at standard and role inputs.

class ObservedArsenal extends "res://scripts/valley/VigilArsenal.gd":
	var hook_casts := 0
	var hooks_thrown := 0
	var hook_hits := 0
	var oil_casts := 0
	var oil_hits := 0
	var dash_ignitions := 0

	func cast_hooks(rank: int) -> bool:
		var previous := hooks.size()
		if not super(rank): return false
		hook_casts += 1
		hooks_thrown += hooks.size()-previous
		return true

	func reel_hooks(delta: float) -> void:
		var previous_hp := {}
		for line in hooks:
			if not line.attached and is_instance_valid(line.foe) and not line.foe.removed:
				previous_hp[line.foe] = line.foe.health
		super(delta)
		for foe in previous_hp:
			if foe.health < previous_hp[foe]: hook_hits += 1

	func toss_flasks(rank: int) -> bool:
		if not super(rank): return false
		oil_casts += 1
		return true

	func advance_fire(delta: float) -> void:
		var previous_hp := {}
		if not pools.is_empty() and ground_wait <= delta:
			for foe in field.combat.enemies:
				if not foe.removed: previous_hp[foe] = foe.health
		super(delta)
		for foe in previous_hp:
			if foe.health < previous_hp[foe]: oil_hits += 1

	func ignite_dash() -> void:
		dash_ignitions += 1
		super()

func run() -> void:
	var cases: Array = [0,9,10,11,1,2,3,4,5,6,7,8]
	var formations: Array = [0,1,2]
	var seeds: Array = [31847,31849,31853]
	var seconds := 60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preset="): cases = [arg.get_slice("=",1).to_int()]
		if arg.begins_with("--formation="): formations = [arg.get_slice("=",1).to_int()]
		if arg.begins_with("--seed="): seeds = [arg.get_slice("=",1).to_int()]
		if arg.begins_with("--seconds="): seconds = maxi(1,arg.get_slice("=",1).to_int())
		if arg=="--builds": cases = [0,9,10,11]
		if arg=="--singles": cases = range(1,9)
	trial = load("res://tools/valley/horde_trial.gd").new()
	root.add_child(trial)
	for id: int in cases:
		var single := id in range(1,9)
		for formation: int in formations:
			if single and formation != 0: continue
			for sample: int in seeds:
				if single and sample != seeds[0]: continue
				if id < 0 or id >= trial.LOADOUTS.size() or formation < 0 or formation >= trial.FORMATIONS.size() or sample not in trial.BATTLE_SEEDS:
					push_error("Unknown preset, formation or seed")
					trial.free()
					quit(1)
					return
				await fight(id,formation,sample,seconds,false)
				if single: await fight(id,formation,sample,seconds,true)
	trial.free()
	await process_frame
	quit(0)

func fight(id: int, formation: int, sample: int, seconds: int, role: bool) -> void:
	trial.preset = id
	trial.formation = formation
	trial.battle_seed = sample
	trial.start_trial()
	var world = trial.world
	var field = world.campaign.current
	var observed: ObservedArsenal
	if id in [5,6,7,8]:
		observed = ObservedArsenal.new(field)
		field.arsenal = observed
	var background: Callable = world.set_foreground.bind(false)
	if root.focus_exited.is_connected(background): root.focus_exited.disconnect(background)
	world.set_foreground(true)
	world.walker.input_enabled = false
	# Presentation never feeds back into the combat telemetry.
	world.set_process(false)
	opening = field.player
	tick = 0
	var kills_at_24 := -1
	trial.engage()
	while field.night_age < seconds:
		await physics_frame
		tick += 1
		if world.campaign.failed or field.ended: break
		if role:
			drive_specialist(id,world,field)
			press_horde_attacks(world.campaign,field)
		else:
			drive_horde(world.campaign,field)
		if kills_at_24 < 0 and field.night_age >= 24.: kills_at_24 = field.combat.kills
	var survived: bool = not field.ended and not world.campaign.failed and field.night_age >= seconds
	var report := {"preset":id,"name":trial.TITLES[id],"formation":trial.FORMATIONS[formation],
		"seed":sample,"style":"role" if role else "standard","survived":survived,
		"seconds":snappedf(field.night_age,.01),"kills":field.combat.kills,"kills_at_24":kills_at_24,
		"fire":snappedf(field.fire_hp,.1),"hp":snappedf(field.combat.player_sys.player_hp,.1),
		"injury":snappedf(trial.damage_received,.1),"controlled_foe_seconds":snappedf(trial.control_seconds,.1),
		"elite_lifetimes":trial.elite_times.duplicate(),"spawned":trial.serial}
	if id == 5: report["boot_actions"] = {"dashes":observed.dash_serial,"three_foe_ignitions":observed.dash_ignitions}
	if id == 6: report["hook_actions"] = {"casts":observed.hook_casts,"hooks_thrown":observed.hooks_thrown,"damaging_hits":observed.hook_hits}
	if id == 7: report["bolt_actions"] = {"volleys":observed.volley,"siege_bolts":floori(observed.volley/3.)}
	if id == 8: report["oil_actions"] = {"casts":observed.oil_casts,"damaging_ticks_on_foes":observed.oil_hits}
	print("LOADOUT ",JSON.stringify(report))
	await process_frame

func drive_specialist(id: int, world, field) -> void:
	# Take a fighting position between incoming enemies and the fire. Choose an aim
	# appropriate to the weapon while keeping the normal attack buttons and recovery.
	var danger = null
	var nearest := INF
	for foe in field.combat.enemies:
		if foe.removed or (foe.kind == trial.Enemy.SHADE and not foe.lit): continue
		var d: float = foe.position.length_squared()
		if d < nearest:
			danger = foe
			nearest = d
	if danger == null: return
	var toward: Vector2 = field.player.direction_to(danger.position)
	var destination: Vector2 = danger.position*.55
	match id:
		2,5:
			destination = danger.position+toward*36.
		3,4,7:
			destination = danger.position-toward*65.
		6:
			destination = danger.position-toward*52.
		8:
			if not field.arsenal.pools.is_empty():
				var pool: Vector2 = field.arsenal.pools.back().at
				destination = pool+danger.position.direction_to(pool)*48.
	if id == 7:
		# Walls stop the projectile, and a normal crossbow volley has a shorter reach.
		var siege: bool = (field.arsenal.volley+1)%3 == 0
		var reach := 480. if siege else 362.
		var targets: Array = []
		for foe in field.combat.enemies:
			if foe.removed or field.player.distance_squared_to(foe.position) > reach*reach: continue
			if field.reachable_target(foe,field.player): targets.append(foe)
		var best := 0
		for candidate in targets:
			var axis: Vector2 = field.player.direction_to(candidate.position)
			var aligned := 0
			for foe in targets:
				var offset: Vector2 = foe.position-field.player
				if offset.dot(axis)>0. and absf(offset.cross(axis)) < foe.radius+(12. if siege else 5.): aligned += 1
			if aligned > best:
				best = aligned
				toward = axis
	world.campaign.benchmark_bearing = toward
	field.aim = toward
	world.walker.travel = field.player.direction_to(destination) if field.player.distance_squared_to(destination)>64. else Vector2.ZERO
