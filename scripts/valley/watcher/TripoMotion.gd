extends SkeletonModifier3D
## Apply the final gameplay pose (including IK) to the original Tripo deformation rig.
## Twist bones, toes, and the second neck joint inherit their native parent transforms.
const JOINTS := {
	&"Hip": &"Hips", &"Spine01": &"Spine", &"Spine02": &"Chest",
	&"NeckTwist01": &"Neck", &"Head_2": &"Head",
	&"L_Clavicle": &"Shoulder.L", &"L_Upperarm": &"Arm.L", &"L_Forearm": &"Fore.L", &"L_Hand": &"Hand.L",
	&"R_Clavicle": &"Shoulder.R", &"R_Upperarm": &"Arm.R", &"R_Forearm": &"Fore.R", &"R_Hand": &"Hand.R",
	&"L_Thigh": &"Thigh.L", &"L_Calf": &"Calf.L", &"L_Foot": &"Foot.L",
	&"R_Thigh": &"Thigh.R", &"R_Calf": &"Calf.R", &"R_Foot": &"Foot.R",
}

var _controls := PackedInt32Array()
var _joints := PackedInt32Array()
var _rest_offsets: Array[Transform3D] = []


func _ready() -> void:
	var rig := get_skeleton()
	# Skeleton3D visits parents first, so descendants see the corrected parent pose.
	for joint in rig.get_bone_count():
		var name_on_rig := rig.get_bone_name(joint)
		if JOINTS.has(name_on_rig):
			var control := rig.find_bone(JOINTS[name_on_rig])
			_controls.append(control)
			_joints.append(joint)
			_rest_offsets.append(rig.get_bone_global_rest(control).affine_inverse() * rig.get_bone_global_rest(joint))


func _process_modification_with_delta(_delta: float) -> void:
	var rig := get_skeleton()
	for i in _joints.size():
		rig.set_bone_global_pose(_joints[i], rig.get_bone_global_pose(_controls[i]) * _rest_offsets[i])
