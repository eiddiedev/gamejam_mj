extends SkeletonModifier3D
## Sparse authored tracks replace their locomotion channels. The downstream
## inertializer sees the resulting full pose on both action entry and exit.
const Clips := preload("res://scripts/valley/watcher/watcher_actions.tres")

var action: StringName
var sample_time := 0.0
var arm_recoil := 0.0
var torso_yaw := 0.0
var clip: Animation
var owns_legs := false
var _bones := PackedInt32Array()


func sample(next: StringName, time: float) -> void:
	sample_clip(next, Clips.get_animation(next) if next != &"" else null, time)


func sample_clip(next: StringName, incoming: Animation, time: float) -> void:
	sample_time = time
	if clip == incoming:
		return
	action = next
	clip = incoming
	_bones.clear()
	owns_legs = false
	if clip:
		var rig := get_skeleton()
		for track in clip.get_track_count():
			var path := clip.track_get_path(track)
			var bone := rig.find_bone(path.get_subname(0)) if path.get_subname_count() == 1 else -1
			_bones.append(bone)
			if bone >= 0 and (path.get_subname(0) == &"Hips" or String(path.get_subname(0)).begins_with("Thigh.")):
				owns_legs = true


func _process_modification_with_delta(_delta: float) -> void:
	if not clip:
		return
	var rig := get_skeleton()
	var arm := rig.find_bone("Arm.R")
	for track in _bones.size():
		var bone := _bones[track]
		if bone < 0:
			continue
		match clip.track_get_type(track):
			Animation.TYPE_POSITION_3D:
				rig.set_bone_pose_position(bone, clip.position_track_interpolate(track, sample_time))
			Animation.TYPE_ROTATION_3D:
				var rotation := clip.rotation_track_interpolate(track, sample_time)
				if bone == arm and arm_recoil > 0.0:
					rotation *= Quaternion(Vector3.FORWARD, arm_recoil)
				rig.set_bone_pose_rotation(bone, rotation)


func apply_aim(rig: Skeleton3D) -> void:
	if absf(torso_yaw) > .0001:
		var spine := rig.find_bone("Spine")
		var chest := rig.find_bone("Chest")
		rig.set_bone_pose_rotation(spine, Quaternion(Vector3.UP, torso_yaw * .6) * rig.get_bone_pose_rotation(spine))
		rig.set_bone_pose_rotation(chest, Quaternion(Vector3.UP, torso_yaw * .4) * rig.get_bone_pose_rotation(chest))
