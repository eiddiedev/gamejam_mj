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


func resume_travel() -> void:
	_releasing = not _start_feet.is_empty()


func steer(angle: float) -> void:
	_steer_angle = angle
	if _start_feet.is_empty():
		active = absf(angle) > .001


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


func place_feet(rig: Skeleton3D, destinations: Array[Transform3D]) -> void:
	var hips := rig.find_bone("Hips")
	var hips_position := rig.get_bone_pose_position(hips)
	var drop := maxf(required_drop(rig, "L", destinations[0].origin), required_drop(rig, "R", destinations[1].origin))
	rig.set_bone_pose_position(hips, hips_position - Vector3.UP * drop)
	for i in 2:
		solve_leg(rig, SIDES[i], destinations[i].origin, 1.0, destinations[i].basis.orthonormalized())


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
	var hip := rig.get_bone_global_pose(thigh).origin
	var upper := rig.get_bone_rest(shin).origin.length()
	var lower := rig.get_bone_rest(foot).origin.length()
	var axis := hip.direction_to(ankle)
	var reach := clampf(hip.distance_to(ankle), absf(upper - lower) + .001, upper + lower - .001)
	var along := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var outward := lateral * (.14 if side == "L" else -.14)
	var pole := Vector3(outward, 0, 1).slide(axis).normalized()
	var knee := hip + axis * along + pole * sqrt(maxf(0, upper * upper - along * along))
	for bone in [thigh, shin]:
		var segment := hip.direction_to(knee) if bone == thigh else knee.direction_to(hip + axis * reach)
		var rest := rig.get_bone_global_rest(bone).basis.orthonormalized()
		set_bone_basis(rig, bone, Basis(Quaternion(rest.y, segment)) * rest)
	set_bone_basis(rig, foot, sole_basis)


static func set_bone_basis(rig: Skeleton3D, bone: int, global_basis: Basis) -> void:
	var parent := rig.get_bone_global_pose(rig.get_bone_parent(bone)).basis.orthonormalized()
	rig.set_bone_pose_rotation(bone, (parent.inverse() * global_basis).orthonormalized().get_rotation_quaternion())
