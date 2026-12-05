extends SkeletonModifier3D
## Final presentation pass. Contact anchors and physics hits live in world
## space; reach, pose springs and the authored ankle clearance live on the rig.
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Footwork := preload("res://scripts/valley/watcher/WatcherFootwork.gd")
const Layer := preload("res://scripts/valley/watcher/WatcherActionLayer.gd")
const Inertia := preload("res://scripts/valley/watcher/WatcherInertializer.gd")
const Dynamics := preload("res://scripts/valley/watcher/WatcherBodyDynamics.gd")

class Boot:
	var bone: int
	var hip: int
	var reach: float
	var rest_height: float
	var sole := PackedVector3Array()
	var local_ankle: Vector3
	var contact := false
	var anchor: Vector3
	var clearance: float
	var release := Vector3.ZERO
	var ground: Dictionary
	var normal := Vector3.UP
	var plane := Plane()
	var height_bias := 0.0
	var floor_offset := 0.0

var inertia := Inertia.new()
var dynamics := Dynamics.new()
var layer: Layer
var footwork: Footwork
var transition := false
var supports := 0
var _boots: Array[Boot] = []
var _targets: Dictionary[StringName, Transform3D] = {}
var _weights: Dictionary[StringName, float] = {}
var _body_weight := 1.0
var _previous_origin := Vector3.INF
var swimming := false
var swim_speed := 0.0
var swim_hold_lantern := false
var swim_blend := 0.0
var swim_phase := 0.0
var _swim_move_smooth := 0.0


func _ready() -> void:
	var rig := get_skeleton()
	for side: String in Footwork.SIDES:
		var boot := Boot.new()
		boot.bone = rig.find_bone("Foot." + side)
		boot.hip = rig.find_bone("Thigh." + side)
		boot.reach = rig.get_bone_rest(rig.find_bone("Calf." + side)).origin.length() + rig.get_bone_rest(boot.bone).origin.length() - .012
		boot.local_ankle = rig.get_bone_global_rest(boot.bone).origin
		boot.rest_height = boot.local_ankle.y
		if rig.find_bone("L_ToeBase") >= 0:
			# Heel, ball and upturned toe measured on the Tripo boots, in bind space.
			var inverse := rig.get_bone_global_rest(boot.bone).affine_inverse()
			for yz in [Vector2(.012, -.103), Vector2(.004, -.079), Vector2(0, .112), Vector2(.012, .177)]:
				for width: float in [-.042, .042]:
					boot.sole.append(inverse * Vector3(boot.local_ankle.x + width, yz.x, yz.y))
		_boots.append(boot)


func reset() -> void:
	inertia.reset()
	dynamics = Dynamics.new()
	footwork.reset()
	_body_weight = 1.0
	_previous_origin = Vector3.INF
	swimming = false
	swim_speed = 0.0
	swim_hold_lantern = false
	swim_blend = 0.0
	swim_phase = 0.0
	_swim_move_smooth = 0.0
	transition = false
	supports = 0
	_targets.clear()
	_weights.clear()
	for boot in _boots:
		boot.contact = false
		boot.release = Vector3.ZERO
		boot.ground = {}
		boot.plane = Plane()
		boot.floor_offset = 0.0
		boot.normal = Vector3.UP
		boot.local_ankle = get_skeleton().get_bone_global_rest(boot.bone).origin


## Called on the physics tick, after the capsule has moved. Query the solid
## tread or riverbed, excluding the capsule. Keep the plane for render frames.
func probe_ground(body: CharacterBody3D, yaw: float) -> void:
	var frame := Transform3D(Basis(Vector3.UP, yaw), body.global_position)
	for boot in _boots:
		boot.ground = {}
		if not body.is_on_floor():
			continue
		var at := boot.anchor if boot.contact else frame * boot.local_ankle
		at.y = frame.origin.y
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * .42, at - Vector3.UP * .48, body.collision_mask, [body.get_rid()])
		var hit := body.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty(): continue
		var angle := Relief.WALK_ANGLE if hit.collider.name == Relief.TERRAIN_BODY else body.floor_max_angle
		if hit.normal.y >= cos(angle):
			boot.ground = hit


func set_limb_target(tip: StringName, world_pose: Transform3D, weight: float) -> void:
	if tip not in [&"Hand.L", &"Hand.R", &"Foot.L", &"Foot.R"]:
		push_error("Unknown watcher IK endpoint %s" % tip)
		return
	if weight <= 0.0:
		_targets.erase(tip)
		_weights.erase(tip)
	else:
		_targets[tip] = world_pose
		_weights[tip] = minf(weight, 1.0)


func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	if _previous_origin.distance_squared_to(rig.global_position) > .75 * .75:
		for boot in _boots:
			boot.contact = false
			boot.release = Vector3.ZERO
			boot.plane = Plane()
			boot.floor_offset = 0.0
	_previous_origin = rig.global_position
	inertia.apply(rig, delta, transition)
	transition = false
	dynamics.pivot(rig, delta, _body_weight)
	if layer.action == &"Mantle":
		_brace_at_lip(rig)
	var ankles: Array[Transform3D] = []
	for boot in _boots:
		ankles.append(rig.get_bone_global_pose(boot.bone))
	var swim_target := 1.0 if (swimming and not layer.owns_legs) else 0.0
	swim_blend = move_toward(swim_blend, swim_target, 5.5 * delta)
	_swim_move_smooth = lerpf(_swim_move_smooth, clampf(swim_speed, 0.0, 1.0) if swimming else 0.0, 1.0 - exp(-7.5 * delta))
	if swim_blend > 0.001:
		swim_phase = fmod(swim_phase + delta * lerpf(2.4, 5.6, _swim_move_smooth), TAU)
	var body_goal := 0.0 if (layer.owns_legs or swimming) else 1.0
	_body_weight = move_toward(_body_weight, body_goal, 8.0 * delta)
	dynamics.apply(rig, delta, _body_weight)
	layer.apply_aim(rig)
	var solve_feet := false
	for i in _boots.size():
		var boot := _boots[i]
		if _body_weight <= 0.0:
			boot.contact = false
			boot.release = Vector3.ZERO
		else:
			var support := not boot.ground.is_empty() and ((supports | footwork.settling_support()) & (1 << i)) != 0
			var fitted := _grounded_ankle(rig, boot, ankles[i], support, delta)
			ankles[i] = ankles[i].interpolate_with(fitted, _body_weight)
		var tip := rig.get_bone_name(boot.bone)
		if _targets.has(tip):
			ankles[i] = _target_pose(rig, tip, ankles[i])
		boot.local_ankle = ankles[i].origin
		solve_feet = solve_feet or not ankles[i].is_equal_approx(rig.get_bone_global_pose(boot.bone))
	if solve_feet and swim_blend < 0.99:
		footwork.place_feet(rig, ankles, true)
	for tip: StringName in _targets:
		if tip == &"Hand.L" or tip == &"Hand.R":
			var hand := rig.find_bone(tip)
			var fore := rig.get_bone_parent(hand)
			var target := _target_pose(rig, tip, rig.get_bone_global_pose(hand))
			var arm := rig.get_bone_parent(fore)
			_make_room_for_elbow(rig, arm, fore, hand, target.origin)
			var pole := Vector3(1.0 if tip == &"Hand.L" else -1.0, -.65, -.45)
			var bend := Footwork.bend_direction(rig, arm, fore, hand)
			pole = bend.lerp(pole, _weights[tip])
			Footwork.solve_chain(rig, arm, fore, hand, target.origin, pole, target.basis.orthonormalized())
	if swim_blend > 0.001:
		_apply_swim_pose(rig)


func _apply_swim_pose(rig: Skeleton3D) -> void:
	var w := swim_blend
	var m := _swim_move_smooth
	var p := swim_phase
	var hips := rig.find_bone("Hips")
	if hips < 0:
		return
	# Buoyantly lower pelvis so chest & shoulders sit naturally at the waterline, with gentle wave bobbing
	var h_pos := rig.get_bone_pose_position(hips)
	var bob := sin(p * 1.0) * 0.042
	h_pos.y -= (lerpf(0.24, 0.34, m) + bob) * w
	h_pos.z += 0.06 * m * w
	rig.set_bone_pose_position(hips, h_pos)

	# Pitch body forward into prone swimming posture (sleek ~58 deg when moving, ~22 deg treading in place)
	var pitch := lerpf(0.38, 1.02, m) * w
	var roll := sin(p) * 0.14 * m * w
	var pelvis := rig.get_bone_global_pose(hips)
	var swim_rot := Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch)
	rig.set_bone_pose_rotation(hips, (swim_rot * pelvis.basis).orthonormalized().get_rotation_quaternion())

	# Lift chest slightly & keep head/hood cleanly above water looking forward
	var chest := rig.find_bone("Chest")
	if chest >= 0:
		var cb := rig.get_bone_global_pose(chest).basis
		Footwork.set_bone_basis(rig, chest, (Basis(Vector3.RIGHT, -0.18 * m * w) * cb).orthonormalized())
	var head := rig.find_bone("Head")
	if head >= 0:
		var hb := rig.get_bone_global_pose(head).basis
		Footwork.set_bone_basis(rig, head, (Basis(Vector3.RIGHT, -lerpf(0.22, 0.80, m) * w) * hb).orthonormalized())

	# Breaststroke arm sweeps (super legible from top-down camera!) + gentle sculling when treading water
	var attack_busy := layer.action != &""
	for side: String in Footwork.SIDES:
		if attack_busy and side == "R":
			continue
		var sx := 1.0 if side == "L" else -1.0
		var arm := rig.find_bone("Arm." + side)
		var fore := rig.find_bone("Fore." + side)
		var hand := rig.find_bone("Hand." + side)
		if arm < 0 or fore < 0 or hand < 0:
			continue
		var sh := rig.get_bone_global_pose(arm).origin
		var hand_pose := rig.get_bone_global_pose(hand)
		# Symmetrical breaststroke sweep when swimming; soft side-scull when treading
		var reach_z := lerpf(0.14 + cos(p) * 0.06, 0.22 + cos(p) * 0.30, m)
		var sweep_x := sx * lerpf(0.28 + sin(p) * 0.10, 0.30 + maxf(0.0, sin(p)) * 0.26, m)
		var stroke_y := lerpf(-0.22, -0.06 - sin(p) * 0.10, m)
		if side == "L" and swim_hold_lantern:
			# Keep glowing lantern held slightly higher so it illuminates the water clearly
			stroke_y += 0.14
			sweep_x *= 0.82
		var goal := sh + Vector3(sweep_x, stroke_y, reach_z)
		var blended := hand_pose.origin.lerp(goal, w)
		var pole := Vector3(sx * 0.85, -0.35, -0.45)
		Footwork.solve_chain(rig, arm, fore, hand, blended, pole, hand_pose.basis.orthonormalized())
		if side == "L":
			var lamp := rig.find_bone("Lamp")
			if lamp >= 0:
				var hanging := rig.get_bone_global_rest(lamp).basis
				Footwork.set_bone_basis(rig, lamp, hanging.slerp(rig.get_bone_global_pose(lamp).basis, 0.15))

	# Trailing alternating flutter-kick legs behind prone body (or gentle cycling kick when treading)
	for side: String in Footwork.SIDES:
		var sx := 1.0 if side == "L" else -1.0
		var thigh := rig.find_bone("Thigh." + side)
		var calf := rig.find_bone("Calf." + side)
		var foot := rig.find_bone("Foot." + side)
		if thigh < 0 or calf < 0 or foot < 0:
			continue
		var hip := rig.get_bone_global_pose(thigh).origin
		var f_pose := rig.get_bone_global_pose(foot)
		var kick := sin(p * 2.0 + (0.0 if side == "L" else PI))
		var tread_goal := hip + Vector3(sx * 0.08, -0.66 + kick * 0.11, -0.18 + kick * 0.10)
		var swim_goal := hip + Vector3(sx * 0.09, -0.18 + kick * 0.15, -0.68 - absf(kick) * 0.05)
		var target_foot := tread_goal.lerp(swim_goal, m)
		var blended_foot := f_pose.origin.lerp(target_foot, w)
		var knee_pole := Vector3(sx * 0.14, -0.65, 0.72)
		Footwork.solve_chain(rig, thigh, calf, foot, blended_foot, knee_pole, f_pose.basis.orthonormalized())


# Retract the shoulder girdle if a close wall hold falls inside the folded
# arm's minimum reach. The upper arm and forearm retain their measured lengths.
func _make_room_for_elbow(rig: Skeleton3D, arm: int, fore: int, hand: int, contact: Vector3) -> void:
	var minimum := absf(rig.get_bone_rest(fore).origin.length() - rig.get_bone_rest(hand).origin.length()) + .002
	var away := rig.get_bone_global_pose(arm).origin - contact
	if away.length() >= minimum:
		return
	var shoulder := rig.get_bone_global_pose(rig.get_bone_parent(arm))
	var direction := away.normalized() if not away.is_zero_approx() else Vector3.BACK
	var shift := shoulder.basis.inverse() * (direction * (minimum - away.length()))
	rig.set_bone_pose_position(arm, rig.get_bone_pose_position(arm) + shift)


## Lower and hinge the pelvis during the planted-hand window of a low vault.
## The ankle and arm chains subsequently solve against their world contacts.
func _brace_at_lip(rig: Skeleton3D) -> void:
	var weight := minf(_weights.get(&"Hand.L", 0.0), _weights.get(&"Hand.R", 0.0))
	if weight <= 0.0:
		return
	var edge := rig.to_local((_targets[&"Hand.L"].origin + _targets[&"Hand.R"].origin) * .5)
	var hips := rig.find_bone("Hips")
	var crouch := (1.0 - smoothstep(.24, 1.18, edge.y)) * weight
	var position := rig.get_bone_pose_position(hips)
	position.y -= .53 * crouch
	position.z -= .13 * crouch
	rig.set_bone_pose_position(hips, position)
	var pelvis := rig.get_bone_global_pose(hips)
	rig.set_bone_pose_rotation(hips, (Basis(Vector3.RIGHT, crouch * 1.02) * pelvis.basis).orthonormalized().get_rotation_quaternion())


func _target_pose(rig: Skeleton3D, tip: StringName, current: Transform3D) -> Transform3D:
	return current.interpolate_with(rig.global_transform.affine_inverse() * _targets[tip], _weights[tip])


func _grounded_ankle(rig: Skeleton3D, boot: Boot, ankle: Transform3D, support: bool, delta: float) -> Transform3D:
	var at := rig.to_global(ankle.origin)
	var clearance := boot.rest_height
	if not boot.sole.is_empty():
		clearance = 0.0
		for point in boot.sole:
			clearance = maxf(clearance, -(ankle.basis * point).y)
	if support:
		if not boot.contact:
			boot.anchor = at + boot.release
			boot.clearance = ankle.origin.y + boot.release.y
		boot.release = boot.anchor - at
		boot.clearance = lerpf(boot.clearance, clearance, 1.0 - exp(-32.0 * delta))
		boot.release.y = boot.clearance - ankle.origin.y
	else:
		boot.release *= exp(-24.0 * delta)
	boot.contact = support
	var correction := Vector2(boot.release.x, boot.release.z)
	if not correction.is_zero_approx():
		# On abrupt starts and turns the capsule can outrun a planted boot.
		# Let the heel release before an unreachable anchor folds the whole pelvis.
		var hip := rig.to_global(rig.get_bone_global_pose(boot.hip).origin)
		var separation := Vector2(at.x - hip.x, at.z - hip.z)
		var height := maxf(0.0, hip.y - at.y - boot.release.y - .06)
		var reach_xz := sqrt(maxf(0.0, boot.reach * boot.reach - height * height))
		correction = (separation + correction).limit_length(maxf(reach_xz, separation.length())) - separation
		boot.release.x = correction.x
		boot.release.z = correction.y
		at.x += correction.x
		at.z += correction.y
		if support:
			boot.anchor.x = at.x
			boot.anchor.z = at.z
	var up := Vector3.UP
	var follow := 1.0 - exp(-32.0 * delta)
	if boot.ground.is_empty():
		# Release the last correction relative to the moving capsule on takeoff.
		boot.floor_offset *= 1.0 - follow
		boot.plane = Plane()
	else:
		up = boot.ground.normal
		var point: Vector3 = boot.ground.position
		var plane := Plane(up, point)
		var height := at.y - plane.distance_to(at) / up.y
		# Filter changes *between surfaces*. Filtering the absolute height
		# delays a swinging toe on a continuous slope and misses touchdown.
		if boot.plane.normal.y > .01:
			var previous_height := at.y - boot.plane.distance_to(at) / boot.plane.normal.y
			boot.height_bias += previous_height - height
		else:
			boot.height_bias = rig.global_position.y + boot.floor_offset - height
		boot.height_bias *= 1.0 - follow
		boot.floor_offset = height + boot.height_bias - rig.global_position.y
		boot.plane = plane
	boot.normal = boot.normal.lerp(up, follow).normalized()
	# Retain the authored swing arc above the tread. A planted boot holds its
	# contact height even while the pelvis catches up with a step.
	at.y += boot.release.y + boot.floor_offset
	if not boot.sole.is_empty() and not boot.ground.is_empty():
		at.y = maxf(at.y, rig.global_position.y + boot.floor_offset + clearance / maxf(.01, boot.normal.y))
	ankle.origin = rig.to_local(at)
	var local_up := (rig.global_basis.inverse() * boot.normal).normalized()
	ankle.basis = Basis(Quaternion(Vector3.UP, local_up)) * ankle.basis
	return ankle
