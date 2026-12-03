extends SceneTree
## Quantitative pose checks on the same rig, modifiers and sockets used in play.
const Walker := preload("res://scripts/valley/ValleyWalker.gd")
const Spring := preload("res://scripts/valley/watcher/WatcherInertializer.gd")
const Retarget := preload("res://tools/valley/retarget_watcher.gd")
const DT := 1.0 / 60.0
var errors := 0
var walker := Walker.new()
var sockets: Dictionary[String, BoneAttachment3D] = {}


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)


func run() -> void:
	root.add_child(walker)
	walker.input_enabled = false
	walker.set_physics_process(false)
	walker.set_process(false)
	var rig := walker.figure.skeleton
	check(rig.get_bone_count() == 22, "The playable rig retains all 22 bones")
	for tip: String in ["Hand.R", "Hand.L", "Lamp", "Foot.R", "Foot.L", "Hips", "Chest"]:
		var attachment := BoneAttachment3D.new()
		rig.add_child(attachment)
		attachment.bone_name = tip
		sockets[tip] = attachment
	for fps in [30, 60, 120]:
		check_spring(rig, 1.0 / fps)
	check_dynamics(rig)
	check_retarget(rig)
	check_rendered_splice()
	check_hands()
	await check_ground()
	print("Watcher pose checks completed with %d errors" % errors)
	walker.free()
	quit(1 if errors else 0)


func moving_target(rig: Skeleton3D, distance: float) -> void:
	for i in rig.get_bone_count():
		var rest := rig.get_bone_rest(i)
		rig.set_bone_pose_position(i, rest.origin + Vector3.RIGHT * distance)
		rig.set_bone_pose_rotation(i, Quaternion(Vector3.UP, distance) * rest.basis.get_rotation_quaternion())


func check_spring(rig: Skeleton3D, dt: float) -> void:
	var spring := Spring.new()
	moving_target(rig, 0.0)
	spring.apply(rig, dt, false)
	moving_target(rig, dt)
	spring.apply(rig, dt, false)
	# Incoming pose is displaced and moves the opposite way. At the splice
	# each bone should still have the outgoing +1 m/s and +1 rad/s tangent.
	moving_target(rig, 1.0)
	spring.apply(rig, dt, true)
	for i in rig.get_bone_count():
		var rest := rig.get_bone_rest(i)
		var distance := (rig.get_bone_pose_position(i).x - rest.origin.x)
		var rotation := rig.get_bone_pose_rotation(i) * rest.basis.get_rotation_quaternion().inverse()
		check(absf(distance - 2.0 * dt) < .0001 and absf(Spring.rotation_vector(rotation).y - distance) < .0001,
				"Outgoing linear/angular velocity on %s at %.0f Hz" % [rig.get_bone_name(i), 1.0 / dt])
	var previous := rig.get_bone_pose_position(0)
	moving_target(rig, 1.0 - dt)
	spring.apply(rig, dt, false)
	var current := rig.get_bone_pose_position(0)
	var expected := 1.0 - dt + ((2.0 * dt - 1.0) * (1.0 + Spring.RATE * dt) + 2.0 * dt) * exp(-Spring.RATE * dt)
	check(absf(current.x - rig.get_bone_rest(0).origin.x - expected) < .0001, "Critical damping subtracts the incoming velocity")
	moving_target(rig, -.60)
	spring.apply(rig, dt, true)
	check(rig.get_bone_pose_position(0).distance_to(current + (current - previous)) < .0001, "An interruption inherits the displayed tangent")
	for frame in ceili(.50 / dt):
		moving_target(rig, -.60 + frame * dt)
		spring.apply(rig, dt, false)
	var end := -.60 + (ceili(.50 / dt) - 1) * dt
	for i in rig.get_bone_count():
		var rest := rig.get_bone_rest(i)
		check(rig.get_bone_pose_position(i).distance_to(rest.origin + Vector3.RIGHT * end) < .0001 and
				rig.get_bone_pose_rotation(i).angle_to(Quaternion(Vector3.UP, end) * rest.basis.get_rotation_quaternion()) < .001,
				"Converged to moving target on %s" % rig.get_bone_name(i))
	check(Spring.rotation_vector(-Quaternion(Vector3.UP, .3)).distance_to(Vector3.UP * .3) < .00001, "Quaternion signs take the same short arc")
	rig.reset_bone_poses()


func check_dynamics(rig: Skeleton3D) -> void:
	var dynamics := walker.figure.pose.dynamics
	var chest := rig.find_bone("Chest")
	var hips := rig.find_bone("Hips")
	var spine := rig.find_bone("Spine")
	var peak := 0.0
	var low := 0.0
	for frame in 240:
		rig.reset_bone_poses()
		dynamics.apply(rig, DT, 1.0)
		var expansion := rig.get_bone_pose_position(chest).y - rig.get_bone_rest(chest).origin.y
		peak = maxf(peak, expansion)
		low = minf(low, expansion)
	check(peak - low > .006 and peak - low < .008, "Resting chest expands and settles through a full breath")
	for i in 18:
		rig.reset_bone_poses()
		dynamics.motion(Vector2.DOWN * (.2 * i), 0.0, DT)
		dynamics.apply(rig, DT, 1.0)
	check(rig.get_bone_pose_position(hips).z < -.008 and rig.get_bone_pose_rotation(spine).x > .02, "Acceleration pitches the spine forward while the hips lag behind")
	for i in 18:
		rig.reset_bone_poses()
		dynamics.motion(Vector2.DOWN * (3.4 - .2 * i), 0.0, DT)
		dynamics.apply(rig, DT, 1.0)
	check(rig.get_bone_pose_rotation(spine).x < -.02, "Braking reverses the pitch")
	for i in 24:
		var yaw := i * .04
		dynamics.motion(Vector2.DOWN.rotated(-yaw) * 3.0, yaw, DT)
		rig.reset_bone_poses()
		dynamics.apply(rig, DT, 1.0)
	check(rig.get_bone_pose_rotation(spine).z < -.02, "A constant-speed curve banks into the turn")
	rig.reset_bone_poses()


func check_retarget(target: Skeleton3D) -> void:
	# A differently named forearm turns under an unmapped parent. The source
	# faces across the destination and carries a metre of root travel.
	var scene := walker.figure.Watcher.instantiate()
	root.add_child(scene)
	var src := scene.find_child("*Skeleton*", true, false) as Skeleton3D
	var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var fore := src.find_bone("Fore.R")
	src.set_bone_name(fore, "Elbow_R")
	var clip := Animation.new()
	var hip_track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(hip_track, NodePath("Survey Rig/Skeleton3D:Hips"))
	var hip := src.get_bone_rest(src.find_bone("Hips")).origin
	clip.position_track_insert_key(hip_track, 0.0, hip)
	clip.position_track_insert_key(hip_track, .5, hip + Vector3(.08, .12, .5))
	clip.position_track_insert_key(hip_track, 1.0, hip + Vector3(0, .18, 1.0))
	var arm_track := clip.add_track(Animation.TYPE_ROTATION_3D)
	clip.track_set_path(arm_track, NodePath("Survey Rig/Skeleton3D:Elbow_R"))
	var rest := src.get_bone_rest(fore).basis.get_rotation_quaternion()
	clip.rotation_track_insert_key(arm_track, 0.0, rest)
	clip.rotation_track_insert_key(arm_track, 1.0, Quaternion(Vector3.RIGHT, .8) * rest)
	var lib := AnimationLibrary.new()
	lib.add_animation(&"Reach", clip)
	player.add_animation_library(&"Fixture", lib)
	var output := Retarget.retarget(src, target, player, &"Fixture/Reach", {
		"bones": {"Fore.R": "Elbow_R", "Hips": "Hips"}, "yaw_degrees": 90.0, "hip_scale": .5})
	if not output:
		check(false, "The sparse humanoid remap produced an animation")
		scene.free()
		return
	player.seek(.5, true)
	var yaw := target.global_basis.orthonormalized().inverse() * Basis(Vector3.UP, PI / 2.0) * src.global_basis.orthonormalized()
	var delta := src.get_bone_global_pose(fore).basis.orthonormalized() * src.get_bone_global_rest(fore).basis.orthonormalized().inverse()
	var dst := target.find_bone("Fore.R")
	var expected := yaw * delta * yaw.inverse() * target.get_bone_global_rest(dst).basis.orthonormalized()
	var track := output.find_track(NodePath("Survey Rig/Skeleton3D:Fore.R"), Animation.TYPE_ROTATION_3D)
	target.reset_bone_poses()
	target.set_bone_pose_rotation(dst, output.rotation_track_interpolate(track, .5))
	check(target.get_bone_global_pose(dst).basis.get_rotation_quaternion().angle_to(expected.get_rotation_quaternion()) < .001, "Retargeting preserves the world-space pose delta across names and facing axes")
	track = output.find_track(NodePath("Survey Rig/Skeleton3D:Hips"), Animation.TYPE_POSITION_3D)
	var actual := output.position_track_interpolate(track, .5)
	check(actual.distance_to(hip + yaw * Vector3(.04, .06, 0)) < .001 and output.get_track_count() == 3, "Retarget removes horizontal travel, scales sway and writes only mapped channels")
	scene.free()
	target.reset_bone_poses()


func check_rendered_splice() -> void:
	var figure := walker.figure
	figure.reset_motion()
	figure.present_pose(DT)
	var chest := sockets["Chest"]
	var initial := chest.global_basis.get_rotation_quaternion()
	var snap := Animation.new()
	snap.resource_name = "Reach"
	var track := snap.add_track(Animation.TYPE_ROTATION_3D)
	snap.track_set_path(track, NodePath("Survey Rig/Skeleton3D:Chest"))
	snap.rotation_track_insert_key(track, 0.0, Quaternion(Vector3.RIGHT, 1.0))
	figure.set_traversal_action(snap)
	figure.present_pose(DT)
	check(initial.angle_to(chest.global_basis.get_rotation_quaternion()) < .025, "A one-radian action entry is continuous at the rendered chest socket")
	for i in 5:
		figure.present_pose(DT)
	var mid := chest.global_basis.get_rotation_quaternion()
	check(mid.angle_to(initial) > .40, "The new pose reaches the rendered skeleton")
	figure.set_traversal_action(null)
	figure.present_pose(DT)
	check(mid.angle_to(chest.global_basis.get_rotation_quaternion()) < .14, "Mid-transition release preserves the displayed chest")
	for i in 30:
		figure.present_pose(DT)
	check(initial.angle_to(chest.global_basis.get_rotation_quaternion()) < .12, "The sparse channel returns to the idle chest")
	var hip := sockets["Hips"]
	var old_hip := hip.global_basis.get_rotation_quaternion()
	var old_chest := chest.global_basis.get_rotation_quaternion()
	figure.rotate_y(.6)
	figure.present_pose(DT)
	check(hip.global_basis.get_rotation_quaternion().angle_to(old_hip) < .15, "Pelvis follows a sudden turn with inertia")
	check(chest.global_basis.get_rotation_quaternion().angle_to(old_chest) > .50, "The turn leaves cursor-driven chest bearing responsive")
	figure.rotate_y(-.6)


func check_hands() -> void:
	var figure := walker.figure
	var rig := figure.skeleton
	figure.reset_motion()
	figure.present_pose(DT)
	var goals := {}
	for side: String in ["L", "R"]:
		var shoulder := rig.to_global(rig.get_bone_global_pose(rig.find_bone("Arm." + side)).origin)
		var pose := sockets["Hand." + side].global_transform
		pose.origin = shoulder + rig.global_basis * Vector3(.16 if side == "L" else -.16, .20, .28)
		pose.basis = Basis(Vector3.UP, .35) * pose.basis
		goals["Hand." + side] = pose
		figure.set_limb_target("Hand." + side, pose)
	figure.present_pose(DT)
	for tip: String in goals:
		var expected: Transform3D = goals[tip]
		var socket := sockets[tip].global_transform
		check(socket.origin.distance_to(expected.origin) < .002 and socket.basis.get_rotation_quaternion().angle_to(expected.basis.get_rotation_quaternion()) < .002, "Reachable grab drives the displayed " + tip)
	check(sockets["Lamp"].position.distance_to(sockets["Hand.L"].position) < .11, "The lamp follows the left-hand grab")
	for tip: String in goals:
		figure.set_limb_target(tip, goals[tip], 0.0)
	figure.present_pose(DT)
	check(sockets["Hand.R"].global_position.distance_to(goals["Hand.R"].origin) > .1, "Releasing the grab restores the animated hand")
	var clip := figure.layer.Clips.get_animation(&"ReadAtlas")
	figure.set_traversal_action(clip, .20)
	figure.present_pose(DT)
	check(figure.layer.clip == clip and is_equal_approx(figure.layer.sample_time, .20), "An external clip uses the traversal clock")
	figure.set_traversal_action(null)
	figure.present_pose(DT)
	check(figure.layer.clip == null, "Releasing the traversal clip returns to locomotion")


func block(size: Vector3, origin: Vector3, roll := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = origin
	body.rotation.z = roll
	root.add_child(body)
	return body


func settle(at: Vector3) -> void:
	walker.place_at_world(at)
	for frame in 40:
		await physics_frame
		walker._physics_process(DT)
		walker.present_facing()
		walker.figure.present_pose(DT)


func check_ground() -> void:
	var ramp := block(Vector3(20, .4, 6), Vector3(0, 34, 0), .29)
	var normal := ramp.global_basis.y
	var floor_point := ramp.to_global(Vector3.UP * .2)
	await settle(Vector3(0, 34.3, 0))
	var rig := walker.figure.skeleton
	for side: String in ["L", "R"]:
		var name_in := "Foot." + side
		var foot := sockets[name_in].global_transform
		var rest := rig.get_bone_global_rest(rig.find_bone(name_in))
		var vertical_gap := normal.dot(foot.origin - floor_point) / normal.y
		check(absf(vertical_gap - rest.origin.y) < .015, "Ankle clearance on the 16.6 degree ramp: %.3f" % vertical_gap)
		var sole_normal := foot.basis * (rest.basis.inverse() * Vector3.UP)
		check(sole_normal.normalized().dot(normal) > .995, "Sole follows the physical ramp normal on " + side)
	await check_ramp_stride(normal, floor_point)
	walker.travel = Vector2.ZERO
	ramp.free()
	var ground := block(Vector3(6, 1, 6), Vector3(0, 33.5, 0))
	var ledge := block(Vector3(2, .18, 4), Vector3(1, 34.09, 0))
	walker.heading = 0.0
	walker.previous_heading = 0.0
	await settle(Vector3(0, 34.24, 0))
	var left := sockets["Foot.L"].global_position
	var right := sockets["Foot.R"].global_position
	check(absf(absf(left.y - right.y) - .18) < .016, "Boots straddle different treads at %.3f m separation" % absf(left.y - right.y))
	var foot_goal := sockets["Foot.R"].global_transform
	foot_goal.origin += rig.global_basis * Vector3(0, .17, .12)
	walker.figure.set_limb_target(&"Foot.R", foot_goal)
	walker.figure.present_pose(DT)
	check(sockets["Foot.R"].global_position.distance_to(foot_goal.origin) < .002 and sockets["Foot.L"].global_position.distance_to(left) < .004, "High-step IK raises one boot while the other supports the body")
	ledge.free()
	ground.free()


func check_ramp_stride(normal: Vector3, floor_point: Vector3) -> void:
	walker.travel = Vector2.RIGHT
	var pins := {}
	var samples := 0
	var drift := 0.0
	var height_error := 0.0
	for frame in 72:
		await physics_frame
		walker._physics_process(DT)
		walker.present_facing()
		walker.figure.present_pose(DT)
		if frame < 20:
			continue
		for i in 2:
			var tip := "Foot.L" if i == 0 else "Foot.R"
			if walker.figure.pose.supports & (1 << i):
				var at := sockets[tip].global_position
				if pins.has(i):
					drift = maxf(drift, at.distance_to(pins[i]))
					samples += 1
				else:
					pins[i] = at
				var rest := walker.figure.skeleton.get_bone_global_rest(walker.figure.skeleton.find_bone(tip))
				height_error = maxf(height_error, absf(normal.dot(at - floor_point) / normal.y - rest.origin.y))
			else:
				pins.erase(i)
	print("Uphill stance: %d samples, maximum 3D drift %.2f mm, maximum ankle clearance error %.2f mm" % [samples, drift * 1000.0, height_error * 1000.0])
	check(samples > 20 and drift < .004, "Moving uphill stance has %.1f mm of 3D drift across %d samples" % [drift * 1000.0, samples])
	check(height_error < .012, "Moving uphill ankle clearance error %.1f mm" % (height_error * 1000.0))
