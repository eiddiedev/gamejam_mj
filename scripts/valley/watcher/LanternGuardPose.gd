extends "res://scripts/valley/watcher/WatcherActionLayer.gd"
## Fit the field watcher's gameplay clips to the sculpted grips before contact IK.
const Footwork := preload("res://scripts/valley/watcher/WatcherFootwork.gd")
const MotionSettings := preload("res://scripts/valley/watcher/LanternMotionSettings.gd")
const SETTINGS := preload("res://scripts/valley/watcher/lantern_motion_settings.tres")
const SWORD_ACTIONS := [&"Guard", &"GuardLit", &"Charge", &"LightAttack1", &"LightAttack2", &"LightAttack3", &"HeavyAttack"]

var settings: MotionSettings = SETTINGS
var travel_speed := 0.0
var carrying_lantern := false


func _process_modification_with_delta(delta: float) -> void:
	super(delta)
	var rig := get_skeleton()
	var armed := action in SWORD_ACTIONS
	if not armed and action != &"":
		return
	if armed:
		_set_stance(rig)
		_fit_sword_arm(rig)
	else:
		var lean := deg_to_rad(settings.travel_lean) * smoothstep(0.0, 1.2, travel_speed)
		if not is_zero_approx(lean):
			var spine := rig.find_bone("Spine")
			Footwork.set_bone_basis(rig, spine, Basis(Vector3.RIGHT, lean) * rig.get_bone_global_pose(spine).basis)
		var hand := rig.find_bone("Hand.R")
		rig.set_bone_pose_rotation(hand, rig.get_bone_rest(hand).basis.get_rotation_quaternion())
	if carrying_lantern:
		_carry_lantern(rig, armed)


func _carry_lantern(rig: Skeleton3D, armed: bool) -> void:
	var arm := rig.find_bone("Arm.L")
	var fore := rig.find_bone("Fore.L")
	var hand := rig.find_bone("Hand.L")
	var lamp := rig.find_bone("Lamp")
	var shoulder := rig.get_bone_global_pose(arm).origin
	var swing := rig.get_bone_global_pose(hand).origin - shoulder
	var carry := settings.lantern_offset.lerp(swing, .22 if armed else .36)
	Footwork.solve_chain(rig, arm, fore, hand, shoulder + carry, Vector3(.45, -.72, -.62), rig.get_bone_global_pose(hand).basis)
	rig.set_bone_pose_rotation(hand, rig.get_bone_rest(hand).basis.get_rotation_quaternion())
	var hanging := rig.get_bone_global_rest(lamp).basis
	Footwork.set_bone_basis(rig, lamp, hanging.slerp(rig.get_bone_global_pose(lamp).basis, .10))


func _fit_sword_arm(rig: Skeleton3D) -> void:
	var arm := rig.find_bone("Arm.R")
	var fore := rig.find_bone("Fore.R")
	var hand := rig.find_bone("Hand.R")
	var grip := rig.get_bone_global_pose(hand)
	# Find the elbow plane that most closely supports the authored blade arc
	# with the original hand-to-forearm angle.
	var rest := rig.get_bone_rest(hand)
	var along := rig.get_bone_global_rest(fore).origin.direction_to(rig.get_bone_global_rest(hand).origin)
	var neutral_forearm := grip.basis * (rig.get_bone_global_rest(hand).basis.inverse() * along)
	var pole := -neutral_forearm + Vector3(-.30, -.25, -.10)
	Footwork.solve_chain(rig, arm, fore, hand, grip.origin, pole, grip.basis)
	var neutral := rest.basis.get_rotation_quaternion()
	var authored := rig.get_bone_pose_rotation(hand)
	var angle := neutral.angle_to(authored)
	var limit := deg_to_rad(settings.wrist_limit)
	if angle > limit:
		rig.set_bone_pose_rotation(hand, neutral.slerp(authored, limit / angle))


func _set_stance(rig: Skeleton3D) -> void:
	var weight := 1.0 - smoothstep(.15, 1.8, travel_speed)
	if weight <= 0.0:
		return
	var feet: Array[Transform3D] = []
	for side: String in Footwork.SIDES:
		feet.append(rig.get_bone_global_pose(rig.find_bone("Foot." + side)))
	# Transfer weight between staggered boots as the shoulders turn through a cut.
	var chest := rig.get_bone_global_pose(rig.find_bone("Chest")).basis
	var turn := atan2(chest.z.x, chest.z.z)
	var hips := rig.find_bone("Hips")
	var position := rig.get_bone_pose_position(hips)
	position += Vector3(.018 * sin(turn), -.046, .021 + .035 * sin(turn)) * weight
	rig.set_bone_pose_position(hips, position)
	rig.set_bone_pose_rotation(hips, Quaternion(Vector3.UP, turn * .24 * weight) * rig.get_bone_pose_rotation(hips))
	for i in 2:
		var side: String = Footwork.SIDES[i]
		var lead := 1.0 if i == 1 else -1.0
		feet[i].origin += Vector3(-lead * .022, 0, lead * settings.guard_stagger) * weight
		Footwork.solve_leg(rig, side, feet[i].origin, 0.0, feet[i].basis)
