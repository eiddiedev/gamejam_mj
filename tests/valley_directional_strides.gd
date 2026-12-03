extends SceneTree
## Exercise the real movement keys, model facing and ankle paths on flat ground.
const Walker := preload("res://scripts/valley/ValleyWalker.gd")
const FIELD_YAW := preload("res://scripts/valley/ValleyWalk.gd").FIELD_YAW
const DT := 1.0 / 60.0
var walker := Walker.new()
var errors := 0
var shoes: Array[BoneAttachment3D] = []


func _initialize() -> void:
	run.call_deferred()


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)


func shoe_positions() -> PackedVector3Array:
	var root_pose := Transform3D(walker.figure.basis, walker.render_feet())
	return PackedVector3Array([root_pose * shoes[0].position, root_pose * shoes[1].position])


func support_mask() -> int:
	var player := walker.figure._player
	var clip := player.get_animation(walker.figure._clip)
	var support: float = clip.get_meta(&"support_fraction", 0.0)
	var phase := player.current_animation_position / clip.length
	var mask := 0
	for i in 2:
		if absf(fposmod(phase + i * .5, 1.0) - .25) < support * .5:
			mask |= 1 << i
	return mask


# Measure the displayed boot in world space over complete contacts. Using
# the animated attachment includes the final skeleton modifiers and blending.
func contact_drift(ticks: int, reverse_at := -1, stepper := Callable()) -> float:
	var previous_mask := 0
	var anchors := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	var samples := PackedInt32Array([0, 0])
	var worst := 0.0
	var vertical := 0.0
	for tick in ticks:
		if tick == reverse_at:
			key(KEY_A, false)
			key(KEY_D, true)
		if stepper.is_valid():
			stepper.call()
		else:
			walker._physics_process(DT)
		walker.present_facing()
		walker.figure.present_pose(DT)
		var feet := shoe_positions()
		var mask := support_mask()
		for i in 2:
			var bit := 1 << i
			if mask & bit:
				if previous_mask & bit:
					var drift := feet[i] - anchors[i]
					worst = maxf(worst, Vector2(drift.x, drift.z).length())
					vertical = maxf(vertical, absf(drift.y))
					samples[i] += 1
				else:
					anchors[i] = feet[i]
		previous_mask = mask
	check(samples[0] >= 8 and samples[1] >= 8, "Both boots completed measurable contact intervals")
	check(vertical < .010, "Planted boot height varies by %.1f mm" % (vertical * 1000))
	return worst


func shallow_step() -> void:
	# Walk diagonally through shallow water while looking across the bank.
	var local_step := Vector2.UP.rotated(deg_to_rad(-19.0)) * 2.02 * DT
	var world_step := local_step.rotated(-FIELD_YAW)
	walker.figure.look_direction = world_step.normalized().rotated(.63)
	walker.previous_feet = walker.position
	walker.previous_heading = walker.heading
	walker.position += Vector3(world_step.x, 0, world_step.y)
	walker.wading_depth = .30
	walker.animate(world_step, DT)


func check_reversal_and_stop() -> void:
	key(KEY_A, true)
	for tick in 45:
		walker._physics_process(DT)
		walker.present_facing()
		walker.figure.present_pose(DT)
	key(KEY_A, false)
	key(KEY_D, true)
	for tick in 32:
		walker._physics_process(DT)
		walker.present_facing()
		walker.figure.present_pose(DT)
	check(Vector2(sin(walker.heading), cos(walker.heading)).dot(walker.travel.normalized()) > .999, "The hips finish pivoting on a full reversal")
	var drift := contact_drift(64)
	check(drift < .004, "Support foot drifted %.1f mm after the turn" % (drift * 1000))
	key(KEY_D, false)
	walker.figure.look_direction = Vector2(sin(walker.heading), cos(walker.heading))
	var planted := PackedVector3Array()
	var match_left := true
	var match_right := true
	var settling_frames := 0
	for tick in 42:
		walker._physics_process(DT)
		walker.present_facing()
		walker.figure.present_pose(DT)
		if walker.figure.footwork.active:
			var feet := shoe_positions()
			if planted.is_empty():
				planted = feet
			elif settling_frames < 8:
				var left := feet[0] - planted[0]
				var right := feet[1] - planted[1]
				match_left = match_left and Vector2(left.x, left.z).length() < .003 and absf(left.y) < .010
				match_right = match_right and Vector2(right.x, right.z).length() < .003 and absf(right.y) < .010
			settling_frames += 1
	check(settling_frames >= 12 and (match_left or match_right), "One boot stays down while the other collects")
	check(walker.figure._clip == &"Idle" and not walker.figure.footwork.active, "Both boots finish collecting after release")


func check_daytime_turns() -> void:
	for keys in [[KEY_A], [KEY_D], [KEY_W, KEY_D], [KEY_S]]:
		for code in keys:
			key(code, true)
		var sprint: bool = keys.has(KEY_W)
		key(KEY_SHIFT, sprint)
		for tick in 45:
			walker._physics_process(DT)
			walker._process(DT)
		var forward := Vector2(sin(walker.figure.rotation.y), cos(walker.figure.rotation.y))
		check(forward.dot(walker.travel.normalized()) > .999, "Daytime model faces the pressed movement direction")
		check(walker.figure._clip == (&"Strides/RunForward" if sprint else &"Strides/WalkForward"), "Daytime travel uses a forward stride")
		if sprint:
			key(KEY_SHIFT, false)
			for tick in 45:
				walker._physics_process(DT)
				walker.present_facing()
				walker.figure.present_pose(DT)
			check(walker.figure._clip == &"Strides/WalkForward", "Releasing sprint while moving returns to a walking stride")
		for code in keys:
			key(code, false)
		key(KEY_SHIFT, false)
	for tick in 60:
		walker._physics_process(DT)
	check(absf(angle_difference(walker.heading, FIELD_YAW)) < .01, "Standing still keeps the last daytime facing")


func run() -> void:
	var ground := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	var collider := CollisionShape3D.new()
	collider.shape = box
	ground.add_child(collider)
	ground.position.y = 33.5
	root.add_child(ground)
	root.add_child(walker)
	walker.position = Vector3(0, 34.01, 0)
	walker.camera_yaw = FIELD_YAW
	walker.set_physics_process(false)
	for side in ["L", "R"]:
		var shoe := BoneAttachment3D.new()
		walker.figure.skeleton.add_child(shoe)
		shoe.bone_name = "Foot." + side
		shoes.append(shoe)
	await physics_frame
	check_daytime_turns()
	for night in [false, true]:
		walker.figure.in_combat = night
		var before_yaw := walker.figure.rotation.y
		walker.figure.look_direction = Vector2(cos(before_yaw), -sin(before_yaw))
		for i in 45:
			walker._physics_process(DT)
			walker._process(DT)
		check(absf(angle_difference(walker.figure.rotation.y, before_yaw)) < .001, "Day and night ignore cursor look_direction when stopped")
	# Verify physical movement keys always turn the character into a forward stride without foot slip.
	walker.figure._fight = PlayerCombat.new()
	walker.figure.in_combat = true
	walker.figure.look_direction = Vector2.LEFT
	walker.figure.rotation.y = FIELD_YAW + PI
	for sprint in [false, true]:
		key(KEY_SHIFT, sprint)
		for item in [[KEY_A, "Forward", Vector2.LEFT], [KEY_D, "Forward", Vector2.RIGHT], [KEY_S, "Forward", Vector2.DOWN]]:
			var start := walker.position
			key(item[0], true)
			for i in 40:
				walker._physics_process(DT)
				walker.present_facing()
				walker.figure.present_pose(DT)
			var drift := contact_drift(70)
			key(item[0], false)
			var name := "Strides/" + ("Run" if sprint else "Walk") + str(item[1])
			check(drift < .0015, "%s support moved %.1f mm" % [name, drift * 1000])
			check(walker.figure._clip == StringName(name), "Physical key selects " + name)
			var delta_position := walker.position - start
			var screen := Vector2(delta_position.x, delta_position.z).rotated(FIELD_YAW)
			check(screen.dot(item[2]) > .9, "Body travels in the requested screen direction")
			check(Vector2(sin(walker.heading), cos(walker.heading)).dot(walker.travel.normalized()) > .998, "Hips follow the real movement key while aiming sideways")
			for i in 40:
				walker._physics_process(DT)
				walker.present_facing()
				walker.figure.present_pose(DT)
	key(KEY_SHIFT, false)
	check_reversal_and_stop()
	walker.figure.look_direction = Vector2(-1, 1).normalized().rotated(-FIELD_YAW + .7)
	key(KEY_A, true)
	key(KEY_S, true)
	for i in 35: walker._physics_process(DT)
	check(walker.figure._clip == &"Strides/WalkForward", "Diagonal movement strides into the direction of travel")
	key(KEY_A, false)
	key(KEY_S, false)

	for tick in 55:
		shallow_step()
		walker.figure.present_pose(DT)
	check(walker.figure._clip == &"Strides/WadeForward", "Crossing the shallows faces the direction of travel")
	var wade_drift := contact_drift(95, -1, shallow_step)
	check(wade_drift < .002, "Oblique wading support moved %.1f mm" % (wade_drift * 1000))
	var figure := walker.figure
	var rig := figure.skeleton
	var foot := rig.find_bone("Foot.L")
	var right_foot := rig.find_bone("Foot.R")
	for gait: String in ["Walk", "Run", "Wade"]:
		for data in [["Forward", Vector2.DOWN], ["Left", Vector2.RIGHT], ["Right", Vector2.LEFT], ["Back", Vector2.UP]]:
			var clip := StringName("Strides/" + gait + str(data[0]))
			figure._player.play(clip, 0.0)
			figure._player.seek(0, true)
			var from := rig.get_bone_global_pose(foot).origin
			figure._player.seek(figure._player.current_animation_length * .5, true)
			var to := rig.get_bone_global_pose(foot).origin
			var plant := Vector2(from.x - to.x, from.z - to.z)
			check(plant.dot(data[1]) > .24 and absf(plant.cross(data[1])) < .028, "Planted ankle sweeps opposite travel in " + str(clip))
			check(to.x > rig.get_bone_global_pose(right_foot).origin.x + .09, "Boots retain clearance in " + str(clip))
			figure._player.seek(figure._player.current_animation_length * .75, true)
			check(rig.get_bone_global_pose(foot).origin.y > to.y + .08, "Trailing boot lifts in " + str(clip))
	print("Directional stride checks completed with %d errors" % errors)
	walker.free()
	ground.free()
	quit(1 if errors else 0)
