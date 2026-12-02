extends SkeletonModifier3D

## Sample only authored action tracks over the imported walk cycle. Godot
## restores the unmodified locomotion pose after skinning each frame.
const Clips := preload("res://scripts/valley/watcher/watcher_actions.tres")
const BLEND_TIME := 0.075

var action: StringName
var sample_time := 0.0
var arm_recoil := 0.0
var torso_yaw := 0.0
var _spine := -1
var _chest := -1
var _sword_arm := -1
var _clip: Animation
var _bones := PackedInt32Array()
var _blend_age := BLEND_TIME
var _last_rotations := {}
var _from_rotations := {}
var _hips := -1
var _height_track := -1
var _last_height := Vector3.ZERO
var _from_height := Vector3.ZERO
var _had_height := false
var _blend_height := false


func _ready() -> void:
	var rig := get_skeleton()
	_spine = rig.find_bone("Spine")
	_chest = rig.find_bone("Chest")


func sample(next: StringName, time: float) -> void:
	sample_time = time
	if action == next:
		return
	action = next
	_from_rotations = _last_rotations.duplicate()
	_from_height = _last_height
	_blend_height = _had_height
	_blend_age = 0.0
	_clip = Clips.get_animation(next) if next != &"" else null
	_bones.clear()
	_height_track = -1
	if _clip:
		var rig := get_skeleton()
		_sword_arm = rig.find_bone("Arm.R")
		for track in _clip.get_track_count():
			var bone := rig.find_bone(_clip.track_get_path(track).get_subname(0))
			_bones.append(bone)
			if _clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
				_height_track = track
				_hips = bone


func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	_blend_age = minf(BLEND_TIME, _blend_age + delta)
	var mix_weight := smoothstep(0.0, BLEND_TIME, _blend_age)
	_last_rotations.clear()
	if _clip:
		for track in _bones.size():
			if track == _height_track:
				continue
			var bone := _bones[track]
			var rotation := _clip.rotation_track_interpolate(track, sample_time)
			if mix_weight < 1.0:
				var prior: Quaternion = _from_rotations.get(bone, rig.get_bone_pose_rotation(bone))
				rotation = prior.slerp(rotation, mix_weight)
			if bone == _sword_arm and arm_recoil > 0.0:
				rotation = rotation * Quaternion(Vector3.FORWARD, arm_recoil)
			rig.set_bone_pose_rotation(bone, rotation)
			_last_rotations[bone] = rotation
	# Bones absent from the incoming clip return to their moving base pose.
	if mix_weight < 1.0:
		for bone: int in _from_rotations:
			if not _last_rotations.has(bone):
				var rotation: Quaternion = _from_rotations[bone].slerp(rig.get_bone_pose_rotation(bone), mix_weight)
				rig.set_bone_pose_rotation(bone, rotation)
				_last_rotations[bone] = rotation
	_had_height = _height_track >= 0 or (_blend_height and mix_weight < 1.0)
	if _had_height:
		var base := rig.get_bone_pose_position(_hips)
		var next := _clip.position_track_interpolate(_height_track, sample_time) if _height_track >= 0 else base
		_last_height = (_from_height if _blend_height else base).lerp(next, mix_weight)
		rig.set_bone_pose_position(_hips, _last_height)
	# Apply after the weapon and locomotion tracks, above the travelling hips.
	if absf(torso_yaw) > 0.0001:
		rig.set_bone_pose_rotation(_spine, Quaternion(Vector3.UP, torso_yaw * .6) * rig.get_bone_pose_rotation(_spine))
		rig.set_bone_pose_rotation(_chest, Quaternion(Vector3.UP, torso_yaw * .4) * rig.get_bone_pose_rotation(_chest))
