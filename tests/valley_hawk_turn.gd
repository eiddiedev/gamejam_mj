extends SceneTree
## Sample the actual hawk mesh and projectile in a valley field at two display rates.
const STEP := 1./60.
var failures := 0
var world
var field
var lighting

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)

func run() -> void:
	var profile := OS.get_cache_dir().path_join("vigil-hawk-turn-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE",profile)
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	field = world.campaign.current
	lighting = world.campaign.lighting
	check(is_instance_valid(field) and is_instance_valid(lighting),"A live campaign field and renderer are required")
	if is_instance_valid(field) and is_instance_valid(lighting):
		world.campaign.legacy.levels = {"spark":1}
		for frames_per_sample in [1,2]:
			check(verify_turn(frames_per_sample),"Turn scenario reached its final measurement")
		verify_lone_hawk_range()
		check(verify_moving_target(),"Moving-target scenario reached its final measurement")
		check(verify_lost_target(),"Lost-target scenario reached its final measurement")
		check(verify_volley(),"Volley scenario reached its final measurement")
		verify_daylight()
	world.free()
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	print("Ember hawk turn: %d failures" % failures)
	quit(1 if failures else 0)

func verify_daylight() -> void:
	var campaign = world.campaign
	field.finish_guard(true)
	lighting.step(2.*STEP)
	check(not lighting.marks.flints.any(func(hawk): return hawk.is_visible_in_tree()),
		"Ending the watch withdraws every hawk before the forge and dawn")
	campaign.Checkpoint.write_manual(campaign)
	check(campaign.Checkpoint.restore_manual(campaign), "Restore the daytime camp with the four-hawk loadout")
	field = campaign.current
	lighting = campaign.lighting
	field.step_guard(STEP)
	lighting.step(2.*STEP)
	check(not field.night and not field.ended and field.skill("spark") == 6,
		"The restored daytime camp retains the terminal hawk skill")
	check(not lighting.marks.flints.any(func(hawk): return hawk.is_visible_in_tree()),
		"All four hawks stay hidden when exploring a restored daytime camp")
	field.begin_guard(1)
	lighting.step(STEP)
	check(lighting.marks.flints.all(func(hawk): return hawk.is_visible_in_tree()),
		"All four equipped hawks deploy on the first frame of the next watch")

func advance_display(steps: int) -> void:
	for i in steps:
		field.clock += STEP
		field.night_age += STEP
		field.advance_spark(STEP)
	lighting.step(steps*STEP)

func beak() -> Vector2:
	var axis: Vector3 = lighting.marks.flints[0].global_basis.z
	return Vector2(axis.x,axis.z).normalized()

func position_in_field() -> Vector2:
	return field.field_point(lighting.marks.flints[0].global_position)

func verify_turn(steps: int) -> bool:
	var fps := 60 / steps
	field.begin_guard(1)
	field.combat.clear_enemies()
	world.walker.place_at_world(field.floor_at(Vector2(0,140),.11))
	field.player = field.field_point(world.walker.global_position)
	field.aim = Vector2.RIGHT
	field.spark_wait = 10.
	for i in 60 / steps: advance_display(steps)
	var initial_axis := beak()
	var initial_position := position_in_field()
	var foe = field.combat.spawn(field.combat.Enemy.CRAWLER,0)
	foe.health = 1000.
	foe.max_health = foe.health
	foe.position = field.player + Vector2.LEFT*104.
	check(field.shoot_spark(),"%d fps: a visible target behind the hawk is acquired" % fps)
	var max_angle := 0.
	var turn_distance := 0.
	var mount: Vector2 = field.primary.mount(0)
	var shortest_turn := absf(rad_to_deg(initial_axis.angle_to(mount.direction_to(foe.position))))
	var prev_axis := initial_axis
	var turning_samples := 0
	var first_shot_at := -1.
	var fire_error := -1.
	var nozzle_error := -1.
	var post_shot_error := -1.
	for i in 90 / steps:
		advance_display(steps)
		var axis := beak()
		var angular_step := absf(rad_to_deg(prev_axis.angle_to(axis)))
		prev_axis = axis
		max_angle = maxf(max_angle,angular_step)
		if angular_step > 1.: turning_samples += 1
		if first_shot_at < 0.: turn_distance += angular_step
		if first_shot_at < 0. and not field.primary.bolts.is_empty():
			var bolt: Dictionary = field.primary.bolts[0]
			first_shot_at = (i+1)*steps*STEP
			fire_error = absf(rad_to_deg(axis.angle_to(bolt.dir)))
			# The nozzle is ten field units in front of the hawk's center.
			nozzle_error = (position_in_field()+axis*10.).distance_to(bolt.start)
			field.spark_wait = 10.
		elif first_shot_at >= 0. and post_shot_error < 0.:
			post_shot_error = angular_step
	check(turning_samples >= 3 and max_angle < 80.,"%d fps: the beak turns over multiple displayed frames (peak %.1f degrees)" % [fps,max_angle])
	check(turn_distance <= shortest_turn + 8.,"%d fps: acquisition takes the short arc (%.1f of %.1f degrees)" % [fps,turn_distance,shortest_turn])
	check(first_shot_at >= .21 and first_shot_at <= .33,"%d fps: the hawk completes its windup and fires (%.3fs)" % [fps,first_shot_at])
	check(fire_error >= 0. and fire_error <= 8.,"%d fps: visible beak and outgoing bolt agree (%.1f degrees)" % [fps,fire_error])
	check(nozzle_error >= 0. and nozzle_error <= 3.,"%d fps: the shot starts at the visible nozzle (offset %.1f)" % [fps,nozzle_error])
	check(post_shot_error >= 0. and post_shot_error < 80.,"%d fps: the hawk keeps turning continuously after release" % fps)
	check(foe.health < 1000.,"%d fps: the launched bolt damages the acquired target" % fps)
	field.combat.clear_enemies()
	field.aim = Vector2.LEFT
	advance_display(steps)
	var shoulder_step := initial_position.distance_to(position_in_field())
	for i in 60 / steps: advance_display(steps)
	var shoulder_distance := initial_position.distance_to(position_in_field())
	check(shoulder_distance > 30. and shoulder_step < shoulder_distance*.75,
		"%d fps: a pointer reversal moves the shoulder mount over several frames (first %.1f of %.1f)" % [fps,shoulder_step,shoulder_distance])
	print("%d fps: max step %.2f deg, shot %.3fs, muzzle angle %.2f deg, origin error %.2f, shoulder first/full %.2f/%.2f" %
		[fps,max_angle,first_shot_at,fire_error,nozzle_error,shoulder_step,shoulder_distance])
	return true

func verify_lone_hawk_range() -> void:
	field.begin_guard(1)
	field.combat.clear_enemies()
	var foe = field.combat.spawn(field.combat.Enemy.CRAWLER,0)
	var origin: Vector2 = field.primary.mount(0)
	for dir: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		foe.position = origin + dir * 220.
		if field.reachable_target(foe,origin): break
	check(field.shoot_spark(),"A single wing acquires an enemy beyond sword reach")
	check(is_equal_approx(field.spark_wait,2.2),"The first wing starts its solo firing interval")

func verify_moving_target() -> bool:
	field.begin_guard(1)
	field.combat.clear_enemies()
	field.aim = Vector2.RIGHT
	field.spark_wait = 10.
	for i in 30: advance_display(1)
	var foe = field.combat.spawn(field.combat.Enemy.CRAWLER,0)
	foe.position = field.player + Vector2.RIGHT*105.
	check(field.shoot_spark(),"The hawk locks a forward target")
	for i in 11: advance_display(1)
	foe.position = field.player + Vector2.LEFT*105.
	check(field.reachable_target(foe,field.primary.mount(0)),"The target remains visible on crossing the hawk")
	var prev := beak()
	var max_step := 0.
	for i in 24:
		advance_display(1)
		var axis := beak()
		max_step = maxf(max_step,absf(rad_to_deg(prev.angle_to(axis))))
		prev = axis
		if field.primary.bolts.is_empty(): continue
		var bolt: Dictionary = field.primary.bolts[0]
		var error := absf(rad_to_deg(axis.angle_to(bolt.dir)))
		var target_direction: Vector2 = Vector2(bolt.start).direction_to(foe.position)
		var tracking_error := absf(rad_to_deg(target_direction.angle_to(bolt.dir)))
		var fired_at := (12+i)*STEP
		check(fired_at > .24 and max_step < 45.,"A late target reversal turns across several physics steps before firing")
		check(error <= 8. and tracking_error <= 3.,"The hawk fires along its beak at the target's new position")
		print("Crossing target: shot %.3fs, max turn %.2f deg, tracking error %.2f deg" % [fired_at,max_step,tracking_error])
		return true
	check(false,"The hawk finishes tracking the target that crossed during windup")
	return false

func verify_lost_target() -> bool:
	field.begin_guard(1)
	field.combat.clear_enemies()
	field.aim = Vector2.RIGHT
	field.spark_wait = 10.
	var lost = field.combat.spawn(field.combat.Enemy.CRAWLER,0)
	lost.position = field.player + Vector2.LEFT*92.
	check(field.shoot_spark(),"A target is acquired before being removed")
	advance_display(2)
	field.combat.damage_enemy(lost,10000.,true)
	var fired := false
	for i in 18:
		advance_display(2)
		fired = fired or not field.primary.bolts.is_empty()
	check(not fired and field.primary.charges.is_empty(),"Losing the target cancels the primed shot")
	return true

func verify_volley() -> bool:
	world.campaign.legacy.levels = {"spark":6}
	field.begin_guard(1)
	field.combat.clear_enemies()
	field.aim = Vector2.RIGHT
	for dir in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
		var foe = field.combat.spawn(field.combat.Enemy.CRAWLER,0)
		foe.position = field.player + dir*115.
		foe.health = 2000.
		foe.max_health = foe.health
	# Follow the real four-hawk rotation, then sample the first simultaneous volley.
	var salvo: Array = []
	for i in 330:
		advance_display(1)
		for bolt in field.primary.bolts:
			if bolt.salvo and not bolt.branch:
				salvo.append(bolt)
		if not salvo.is_empty(): break
	check(salvo.size() == 4,"All four primed hawks launch on the same physics tick")
	if salvo.size() != 4: return false
	var hawks: Array = lighting.marks.flints.duplicate()
	var max_angle := 0.
	var max_distance := 0.
	for bolt in salvo:
		var nearest: Node3D
		var best := INF
		for hawk in hawks:
			var forward: Vector3 = hawk.global_basis.z
			var axis := Vector2(forward.x,forward.z).normalized()
			var nozzle: Vector2 = field.field_point(hawk.global_position) + axis*10.
			var distance := nozzle.distance_to(bolt.start)
			if distance < best:
				nearest = hawk
				best = distance
		var forward := nearest.global_basis.z
		max_distance = maxf(max_distance,best)
		max_angle = maxf(max_angle,absf(rad_to_deg(Vector2(forward.x,forward.z).angle_to(bolt.dir))))
		hawks.erase(nearest)
	check(max_distance <= 3. and max_angle <= 8.,"Each live volley bolt matches a distinct rendered nozzle")
	print("Four-hawk volley: largest muzzle angle %.2f deg, origin error %.2f" % [max_angle,max_distance])
	return true
