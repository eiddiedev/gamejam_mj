extends SceneTree
## Read the solved hem while the modifiers are applied, before Skeleton3D restores its input.
const Watcher := preload("res://scripts/valley/SurveyWatcher.gd")
const CLIMB := preload("res://scripts/valley/watcher/climb.res")
const DT := 1.0 / 60.0
var guard := Watcher.new()
var hem := Vector3.ZERO
var min_clearance := INF
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)


func read_hem() -> void:
	var rig := guard.skeleton
	var last := rig.get_bone_global_pose(rig.find_bone("CapeC04"))
	var yoke := rig.get_bone_global_pose(rig.find_bone("CapeC01")).origin
	hem = last * (Vector3.UP * guard.cape.get_end_bone_length(1)) - yoke


func measure_clearance() -> void:
	var cape := guard.cape
	var rig := guard.skeleton
	for i in cape.setting_count:
		# The root is pinned. Each remaining origin is the previous segment's tail.
		for joint in range(1, cape.get_joint_count(i)):
			measure_tail(rig.get_bone_global_pose(cape.get_joint_bone(i, joint)).origin)
		var end := rig.get_bone_global_pose(cape.get_end_bone(i))
		measure_tail(end * (Vector3.UP * cape.get_end_bone_length(i)))


func measure_tail(tail: Vector3) -> void:
	for capsule: SpringBoneCollisionCapsule3D in guard.cape.get_children():
		var p := capsule.transform.affine_inverse() * tail
		p.y -= clampf(p.y, -capsule.mid_height * .5, capsule.mid_height * .5)
		min_clearance = minf(min_clearance, p.length() - capsule.radius)


func run() -> void:
	root.add_child(guard)
	var rig := guard.skeleton
	rig.skeleton_updated.connect(read_hem)
	var cape := guard.cape
	for i in cape.setting_count:
		check(cape.get_joint_count(i) == 4 and cape.are_all_child_collisions_enabled(i), "Four joints and body collisions per cape column")
	for bone in ["Spine01", "Hip", "L_Thigh", "R_Thigh", "L_Calf", "R_Calf"]:
		check(cape.has_node(bone + "Capsule"), "Capsule covers " + bone)
	for capsule: SpringBoneCollisionCapsule3D in cape.get_children():
		check(capsule.bone >= 0 and capsule.mid_height > 0.0, "Capsule follows a body segment")
	check(rig.get_bone_count() == 75 and rig.find_bone("Tail.L") >= 0 and rig.find_bone("Tail.R") >= 0, "Original control and deformation rigs survive the import")
	await process_frame
	guard._player.speed_scale = 0.0
	for i in 90:
		guard.present_pose(DT)
	var still := hem
	var sway := 0.0
	for i in 120:
		guard.present_pose(DT)
		sway = maxf(sway, hem.distance_to(still))
	check(sway > .012 and sway < .18, "A stationary cape sways gently (%.3f m)" % sway)
	rig.skeleton_updated.connect(measure_clearance)
	for i in 90:
		guard.position.z += 6.7 * DT
		guard.animate_walk(6.7 * DT, DT)
		guard.present_pose(DT)
	check(hem.z < still.z - .25 and hem.y > still.y + .12, "Forward motion lifts the hem behind the guard")
	var straight := hem
	for i in 18:
		guard.rotation.y += .045
		guard.present_pose(DT)
	check(hem.x > straight.x + .055, "The trailing hem swings sideways during a pivot")
	guard.in_combat = true
	guard._fight = PlayerCombat.new()
	guard._fight.strike_heavy = true
	guard._fight.strike_clock = .11
	guard.present_pose(DT)
	var held := hem
	guard._fight.hit_pause = .12
	for i in 8:
		guard.present_pose(DT)
	check(held.distance_to(hem) < .001, "Contact holds the simulated hem (%.4f m drift)" % held.distance_to(hem))
	guard._fight.hit_pause = 0.0
	for i in 12:
		guard._fight.strike_clock += DT
		guard.present_pose(DT)
	check(held.distance_to(hem) > .005, "The hem resumes after contact")
	guard.in_combat = false
	guard._fight = null
	# Keep the solver in motion right up to the warp, in the same rendered frame.
	for i in 45:
		guard.position.z += .11
		guard.present_pose(DT)
	guard.position = Vector3(-700, 50, 1200)
	guard.rotation.y = -2.4
	rig.skeleton_updated.disconnect(measure_clearance)
	guard.reset_motion()
	guard.present_pose(DT)
	check(hem.is_finite() and hem.y < -.82 and hem.length() < 1.0, "The first post-teleport frame starts with a hanging cape")
	await process_frame
	rig.skeleton_updated.connect(measure_clearance)
	for i in 120:
		guard.set_traversal_action(CLIMB, i * DT)
		guard.present_pose(DT)
	check(is_finite(min_clearance) and min_clearance >= -.003, "Run, sword and climb keep simulated tips outside body capsules (%.4f m)" % min_clearance)
	guard.free()
	print("Watcher cape: %d failures" % failures)
	quit(1 if failures else 0)
