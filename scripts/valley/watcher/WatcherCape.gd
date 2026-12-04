extends SpringBoneSimulator3D
## The three chains run after TripoMotion, against this frame's skinned body.
const COLUMNS := ["L", "C", "R"]
const STIFFNESS := [5.2, 3.8, 3.0, 2.4]
const DRAG := [.75, .66, .58, .52]

var _time := 0.0
var _last_position := Vector3.INF
var _last_yaw := 0.0
var _paused := false


func _ready() -> void:
	name = "CapeSprings"
	mutable_bone_axes = false
	setting_count = COLUMNS.size()
	for i in setting_count:
		set_root_bone_name(i, "Cape%s01" % COLUMNS[i])
		set_end_bone_name(i, "Cape%s04" % COLUMNS[i])
		set_extend_end_bone(i, true)
		set_end_bone_direction(i, BONE_DIRECTION_PLUS_Y)
		set_end_bone_length(i, .24)
		# Solve in rig space. Whole-character travel and pivots enter once as wind.
		set_center_from(i, CENTER_FROM_NODE)
		set_center_node(i, ^"..")
		set_enable_all_child_collisions(i, true)
		set_individual_config(i, true)
		for joint in get_joint_count(i):
			set_joint_stiffness(i, joint, STIFFNESS[joint])
			set_joint_drag(i, joint, DRAG[joint])
			set_joint_gravity(i, joint, 1.5)
			set_joint_gravity_direction(i, joint, Vector3.DOWN)
			set_joint_radius(i, joint, .045)
	_capsule("Spine01", Vector3(0, 1.04, .007), Vector3(0, 1.28, .007), .145)
	_capsule("Hip", Vector3(-.085, .89, .005), Vector3(.085, .89, .005), .119)
	for side: String in ["L_", "R_"]:
		_limb_capsule(side + "Thigh", side + "Calf", .10, .95)
		_limb_capsule(side + "Calf", side + "Foot", .088, .96)
		_limb_capsule(side + "Upperarm", side + "Forearm", .095, 1.0)
		_limb_capsule(side + "Forearm", side + "Hand", .067)


func _limb_capsule(bone: String, tip: String, radius: float, end_fraction := .88) -> void:
	var rig := get_skeleton()
	var start := rig.get_bone_global_rest(rig.find_bone(bone)).origin
	var end := rig.get_bone_global_rest(rig.find_bone(tip)).origin
	_capsule(bone, start.lerp(end, .14), start.lerp(end, end_fraction), radius)


## Endpoints are the hemisphere centres measured in the rig's bind space.
func _capsule(bone: String, start: Vector3, end: Vector3, radius: float) -> void:
	var rig := get_skeleton()
	var inverse := rig.get_bone_global_rest(rig.find_bone(bone)).affine_inverse()
	var capsule := SpringBoneCollisionCapsule3D.new()
	capsule.name = bone + "Capsule"
	add_child(capsule)
	capsule.bone_name = bone
	capsule.radius = radius
	capsule.mid_height = start.distance_to(end)
	capsule.position_offset = inverse * ((start + end) * .5)
	capsule.rotation_offset = Quaternion(Vector3.UP, (inverse.basis * (end - start)).normalized())


func reset_motion() -> void:
	_last_position = Vector3.INF
	_time = 0.0
	external_force = Vector3.ZERO
	# Godot rebuilds the Verlet joints deferred. A same-frame seek or teleport
	# must draw the new animated pose while that rebuild is pending.
	active = false
	reset()
	set_deferred(&"active", true)


func drive(delta: float, in_place_velocity: Vector3) -> void:
	var rig := get_skeleton()
	var position_now := rig.global_position
	var yaw := atan2(rig.global_basis.z.x, rig.global_basis.z.z)
	var paused := delta <= 0.0
	if paused != _paused:
		# Native Verlet retains its velocity term even on advance(0).
		for i in setting_count:
			for joint in get_joint_count(i):
				set_joint_drag(i, joint, 1.0 if paused else DRAG[joint])
		_paused = paused
	if not paused:
		var velocity := Vector3.ZERO
		var turn_rate := 0.0
		if _last_position.is_finite():
			velocity = (position_now - _last_position) / delta
			turn_rate = angle_difference(_last_yaw, yaw) / delta
		if in_place_velocity.is_finite():
			velocity = in_place_velocity
		_time += delta
		var phase := _time * 1.6 + position_now.x * .11 + position_now.z * .08
		var gust := .5 + .5 * sin(_time * .71 + position_now.z * .09)
		var breeze := Vector3(.14 + .20 * sin(phase), .04 * sin(phase * 1.7), -.14 - .23 * gust)
		var local_air := rig.global_basis.orthonormalized().inverse() * (breeze - velocity.limit_length(7.0) * .38)
		# A tailwind presses the mantle against the armour. Most air then
		# escapes around its sides instead of folding the hem between the legs.
		local_air.z = minf(local_air.z, .30)
		local_air.x += clampf(turn_rate * .32, -1.65, 1.65)
		external_force = external_force.lerp(local_air, 1.0 - exp(-11.0 * delta))
	_last_position = position_now
	_last_yaw = yaw
