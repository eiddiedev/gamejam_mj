extends SkeletonModifier3D
## Align each footpath with travel between the eight baked directions.
## Finish a directional step over the idle pose. The airborne boot lands
## first, then the supporting boot can lift and return under its own hip.
const COLLECT_TIME := .16
const SIDES := ["L", "R"]

var _start_feet: Array[Transform3D] = []
var _start_hips := Vector3.ZERO
var _first := 0
var _age := 0.0
var _releasing := false
var _steer_angle := 0.0
var ankle_centers := PackedVector3Array()


func _ready() -> void:
	active = false


func collect(phase: float) -> void:
	var rig := get_skeleton()
	_start_feet.clear()
	for side: String in SIDES:
		_start_feet.append(rig.get_bone_global_pose(rig.find_bone("Foot." + side)))
	_first = 1 if phase < .5 else 0
	_start_hips = rig.get_bone_pose_position(rig.find_bone("Hips"))
	_age = 0.0
	_releasing = false
	influence = 1.0
	active = true


func settling_support() -> int:
	if _start_feet.is_empty() or _releasing:
		return 0
	return 1 << ((1 - _first) if _age < COLLECT_TIME else _first)


func reset() -> void:
	_start_feet.clear()
	influence = 1.0
	steer(0.0)


func resume_travel() -> void:
	_releasing = not _start_feet.is_empty()


func steer(angle: float) -> void:
	_steer_angle = angle
	if _start_feet.is_empty():
		active = ankle_centers.size() == 2 and absf(angle) > .001


func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	if _start_feet.is_empty():
		var feet: Array[Transform3D] = []
		for i in 2:
			var pose := rig.get_bone_global_pose(rig.find_bone("Foot." + SIDES[i]))
			pose.origin = ankle_centers[i] + (pose.origin - ankle_centers[i]).rotated(Vector3.UP, _steer_angle)
			feet.append(pose)
		place_feet(rig, feet)
		return
	_age += delta
	if _releasing:
		influence = move_toward(influence, 0.0, delta / .07)
	if _age >= 2.0 * COLLECT_TIME or influence <= 0.0:
		_start_feet.clear()
		influence = 1.0
		active = absf(_steer_angle) > .001
		return
	var hips := rig.find_bone("Hips")
	var destinations: Array[Transform3D] = []
	for i in 2:
		var rest := rig.get_bone_global_pose(rig.find_bone("Foot." + SIDES[i]))
		var age := clampf(_age / COLLECT_TIME - (0.0 if i == _first else 1.0), 0.0, 1.0)
		var target := _start_feet[i].interpolate_with(rest, smoothstep(0.0, 1.0, age))
		var distance := _start_feet[i].origin.distance_to(rest.origin)
		target.origin.y += minf(.075, distance * .35) * sin(PI * age)
		destinations.append(target)
	var hips_position := _start_hips.lerp(rig.get_bone_pose_position(hips), smoothstep(0.0, 2.0 * COLLECT_TIME, _age))
	rig.set_bone_pose_position(hips, hips_position)
	place_feet(rig, destinations)


func place_feet(rig: Skeleton3D, destinations: Array[Transform3D], keep_bend := false) -> void:
	var hips := rig.find_bone("Hips")
	var hips_position := rig.get_bone_pose_position(hips)
	var drop := maxf(required_drop(rig, "L", destinations[0].origin), required_drop(rig, "R", destinations[1].origin))
	rig.set_bone_pose_position(hips, hips_position - Vector3.UP * drop)
	for i in 2:
		var side: String = SIDES[i]
		var thigh := rig.find_bone("Thigh." + side)
		var shin := rig.find_bone("Calf." + side)
		var foot := rig.find_bone("Foot." + side)
		var pole := Vector3(.14 if i == 0 else -.14, 0, 1)
		if keep_bend:
			var bend := bend_direction(rig, thigh, shin, foot)
			if not bend.is_zero_approx():
				pole = bend
		solve_chain(rig, thigh, shin, foot, destinations[i].origin, pole, destinations[i].basis.orthonormalized())


static func bend_direction(rig: Skeleton3D, upper: int, lower: int, tip: int) -> Vector3:
	var start := rig.get_bone_global_pose(upper).origin
	var axis := start.direction_to(rig.get_bone_global_pose(tip).origin)
	return (rig.get_bone_global_pose(lower).origin - start).slide(axis).normalized()


static func required_drop(rig: Skeleton3D, side: String, ankle: Vector3) -> float:
	var hip := rig.get_bone_global_pose(rig.find_bone("Thigh." + side)).origin
	var upper := rig.get_bone_rest(rig.find_bone("Calf." + side)).origin.length()
	var lower := rig.get_bone_rest(rig.find_bone("Foot." + side)).origin.length()
	var offset := hip - ankle
	var reach := upper + lower - .012
	var vertical := sqrt(maxf(0.0, reach * reach - Vector2(offset.x, offset.z).length_squared()))
	return maxf(0.0, offset.y - vertical)


static func solve_leg(rig: Skeleton3D, side: String, ankle: Vector3, lateral: float, sole_basis: Basis) -> void:
	var thigh := rig.find_bone("Thigh." + side)
	var shin := rig.find_bone("Calf." + side)
	var foot := rig.find_bone("Foot." + side)
	var outward := lateral * (.14 if side == "L" else -.14)
	solve_chain(rig, thigh, shin, foot, ankle, Vector3(outward, 0, 1), sole_basis)


## Solve in skeleton space. Minimal swing retains the incoming bone roll; the pole
## selects the bend plane for a knee or an elbow, including near extension.
static func solve_chain(rig: Skeleton3D, upper_bone: int, lower_bone: int, tip: int, target: Vector3, pole: Vector3, tip_basis: Basis) -> void:
	var base := rig.get_bone_global_pose(upper_bone).origin
	var upper := rig.get_bone_rest(lower_bone).origin.length()
	var lower := rig.get_bone_rest(tip).origin.length()
	var axis := base.direction_to(target)
	if axis.is_zero_approx():
		axis = rig.get_bone_global_rest(upper_bone).basis.y.normalized()
	var reach := clampf(base.distance_to(target), absf(upper - lower) + .001, upper + lower - .001)
	var along := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var bend := pole.slide(axis)
	if bend.length_squared() < .0001:
		bend = (Vector3.UP if absf(axis.y) < .9 else Vector3.RIGHT).slide(axis)
	var joint := base + axis * along + bend.normalized() * sqrt(maxf(0, upper * upper - along * along))
	for bone: int in [upper_bone, lower_bone]:
		var segment := base.direction_to(joint) if bone == upper_bone else joint.direction_to(base + axis * reach)
		var pose := rig.get_bone_global_pose(bone)
		var child := lower_bone if bone == upper_bone else tip
		var from := pose.origin.direction_to(rig.get_bone_global_pose(child).origin)
		set_bone_basis(rig, bone, Basis(Quaternion(from, segment)) * pose.basis.orthonormalized())
	set_bone_basis(rig, tip, tip_basis)


static func set_bone_basis(rig: Skeleton3D, bone: int, global_basis: Basis) -> void:
	var parent := rig.get_bone_global_pose(rig.get_bone_parent(bone)).basis.orthonormalized()
	rig.set_bone_pose_rotation(bone, (parent.inverse() * global_basis).orthonormalized().get_rotation_quaternion())
