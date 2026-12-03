extends RefCounted
## Histories are local to each bone's parent, before world-space IK and aim.
## An interrupt starts from the last *output*, even halfway through a spring.
const RATE := 38.0
const SETTLED := 0.36

class BoneHistory:
	var position: Vector3
	var rotation: Quaternion
	var linear := Vector3.ZERO
	var angular := Vector3.ZERO
	var target_position: Vector3
	var target_rotation: Quaternion
	var position_offset: Vector3
	var rotation_offset: Vector3
	var position_rate: Vector3
	var rotation_rate: Vector3

var _bones: Array[BoneHistory] = []
var _age := SETTLED
var _measure_incoming := false


static func rotation_vector(q: Quaternion) -> Vector3:
	# q and -q represent the same orientation. Use the shorter arc even at the seam.
	if q.w < 0.0:
		q = -q
	var axis := Vector3(q.x, q.y, q.z)
	var length := axis.length()
	return axis * (2.0 * atan2(length, q.w) / length) if length > .000001 else axis * 2.0


static func rotation_from_vector(v: Vector3) -> Quaternion:
	var angle := v.length()
	return Quaternion(v / angle, angle) if angle > .000001 else Quaternion.IDENTITY


static func decay(offset: Vector3, velocity: Vector3, time: float) -> Vector3:
	return (offset + (velocity + RATE * offset) * time) * exp(-RATE * time)


func reset() -> void:
	_bones.clear()
	_age = SETTLED
	_measure_incoming = false


func apply(rig: Skeleton3D, delta: float, changed: bool) -> void:
	var first := _bones.is_empty()
	if first:
		for i in rig.get_bone_count():
			_bones.append(BoneHistory.new())
	elif changed:
		_age = 0.0
	elif delta > 0.0:
		_age = minf(SETTLED, _age + delta)
	for i in _bones.size():
		var h := _bones[i]
		var target_p := rig.get_bone_pose_position(i)
		var target_q := rig.get_bone_pose_rotation(i).normalized()
		var p := target_p
		var q := target_q
		if not first:
			if changed:
				# The first sample belongs to a different clip. Continue the old
				# tangent for one image; the next sample supplies the new tangent.
				var coast := minf(delta, .05)
				p = h.position + h.linear * coast
				q = rotation_from_vector(h.angular * coast) * h.rotation
				h.position_offset = p - target_p
				h.rotation_offset = rotation_vector(q * target_q.inverse())
			elif delta <= 0.0:
				p = target_p + (h.position - h.target_position)
				q = (h.rotation * h.target_rotation.inverse()) * target_q
			elif _age < SETTLED:
				if _measure_incoming:
					h.position_rate = h.linear - (target_p - h.target_position) / delta
					var incoming := rotation_vector(target_q * h.target_rotation.inverse()) / delta
					var offset := rotation_from_vector(h.rotation_offset)
					var relative := h.angular - offset * incoming
					# Inverse left Jacobian converts angular velocity to log-space rate.
					var v := h.rotation_offset
					var a := v.length()
					var k := (1.0 - .5 * a / tan(.5 * a)) / (a * a) if a > .01 else 1.0 / 12.0
					h.rotation_rate = relative - .5 * v.cross(relative) + k * v.cross(v.cross(relative))
				p += decay(h.position_offset, h.position_rate, _age)
				q = rotation_from_vector(decay(h.rotation_offset, h.rotation_rate, _age)) * q
			if delta > 0.0:
				h.linear = (p - h.position) / delta
				h.angular = rotation_vector(q * h.rotation.inverse()) / delta
		h.position = p
		h.rotation = q.normalized()
		h.target_position = target_p
		h.target_rotation = target_q
		if not first and (_age < SETTLED or delta <= 0.0):
			rig.set_bone_pose_position(i, p)
			rig.set_bone_pose_rotation(i, h.rotation)
	if changed or delta > 0.0:
		_measure_incoming = changed and not first
