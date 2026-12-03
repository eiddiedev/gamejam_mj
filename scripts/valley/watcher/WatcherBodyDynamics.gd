extends RefCounted
## Motion comes from controller displacement in world space. A turn at
## constant forward speed still produces lateral acceleration in body space.
const Footwork := preload("res://scripts/valley/watcher/WatcherFootwork.gd")

var tilt := Vector2.ZERO # forward pitch, left bank (radians)
var _tilt_rate := Vector2.ZERO
var _target := Vector2.ZERO
var _velocity := Vector2.ZERO
var _breath := 0.0
var _last_yaw := NAN
var _pivot := 0.0
var _pivot_rate := 0.0


func motion(world_velocity: Vector2, yaw: float, delta: float) -> void:
	var acceleration := ((world_velocity - _velocity) / delta).rotated(yaw)
	_velocity = world_velocity
	_target = Vector2(acceleration.y * .010, -acceleration.x * .012).limit_length(.20)


func apply(rig: Skeleton3D, delta: float, weight: float) -> void:
	var error := tilt - _target
	var tangent := _tilt_rate + error * 13.0
	var falloff := exp(-13.0 * delta)
	tilt = _target + (error + tangent * delta) * falloff
	_tilt_rate = (_tilt_rate - tangent * (13.0 * delta)) * falloff
	_breath = fmod(_breath + delta * TAU * (.24 + .012 * minf(7, _velocity.length())), TAU)
	var breath := sin(_breath) * weight
	var hips := rig.find_bone("Hips")
	var chest := rig.find_bone("Chest")
	var spine := rig.find_bone("Spine")
	var lag := Vector3(tilt.y, 0, -tilt.x) * (.12 * weight)
	rig.set_bone_pose_position(hips, rig.get_bone_pose_position(hips) + lag)
	var bend := Vector3(tilt.x * weight, 0, tilt.y * weight)
	rig.set_bone_pose_rotation(spine, Quaternion.from_euler(bend * .65) * rig.get_bone_pose_rotation(spine))
	rig.set_bone_pose_rotation(chest, Quaternion.from_euler(bend * .35 + Vector3.RIGHT * (.012 * breath)) * rig.get_bone_pose_rotation(chest))
	rig.set_bone_pose_position(chest, rig.get_bone_pose_position(chest) + Vector3.UP * (.0035 * breath))


## Let the pelvis finish a pivot underneath the chest. Distribute the
## counter-rotation over the spine so cursor aim still reaches this image.
func pivot(rig: Skeleton3D, delta: float, weight: float) -> void:
	var yaw := atan2(rig.global_basis.z.x, rig.global_basis.z.z)
	if not is_nan(_last_yaw):
		_pivot = clampf(_pivot - angle_difference(_last_yaw, yaw), -1.15, 1.15)
	_last_yaw = yaw
	var tangent := _pivot_rate + 24.0 * _pivot
	var falloff := exp(-24.0 * delta)
	_pivot = (_pivot + tangent * delta) * falloff
	_pivot_rate = (_pivot_rate - 24.0 * tangent * delta) * falloff
	var turn := _pivot * weight
	if absf(turn) < .0001:
		return
	var hips := rig.find_bone("Hips")
	var spine := rig.find_bone("Spine")
	var chest := rig.find_bone("Chest")
	var spine_basis := rig.get_bone_global_pose(spine).basis.orthonormalized()
	var chest_basis := rig.get_bone_global_pose(chest).basis.orthonormalized()
	rig.set_bone_pose_rotation(hips, Quaternion(Vector3.UP, turn) * rig.get_bone_pose_rotation(hips))
	Footwork.set_bone_basis(rig, spine, Basis(Vector3.UP, turn * .40) * spine_basis)
	Footwork.set_bone_basis(rig, chest, chest_basis)
