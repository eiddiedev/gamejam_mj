extends SceneTree
## Offline adapter for the CMU XYZ ASF/AMC captures documented in ASSET_SOURCES.
## Run with -- /directory/containing/asf/and/amc/files
const Retarget := preload("res://tools/valley/retarget_watcher.gd")
const DEST := "res://scripts/valley/watcher/"
const CMU_UNIT := .0254 / .45
const SOURCE_RATE := 120.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Pass the directory containing the original ASF and AMC files")
		quit(1)
		return
	var ok := bake(args[0], "13_33", 265, 553, "Climb")
	if ok:
		ok = bake(args[0], "01_12", 1771, 2071, "Mantle")
	quit(0 if ok else 1)

func vector(row: PackedStringArray, start: int) -> Vector3:
	return Vector3(float(row[start]), float(row[start+1]), float(row[start+2]))

func xyz(degrees: Vector3) -> Basis:
	return Basis.from_euler(degrees * PI / 180.0, EULER_ORDER_ZYX)

func rotation_track(anim: Animation, bone: String) -> int:
	var track := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(track, NodePath("Source:" + bone))
	return track

func bake(dir: String, trial: String, first: int, last: int, title: String) -> bool:
	var asf := FileAccess.open(dir.path_join(trial.get_slice("_", 0) + ".asf"), FileAccess.READ)
	var amc := FileAccess.open(dir.path_join(trial + ".amc"), FileAccess.READ)
	if not asf or not amc:
		push_error("Missing ASF or AMC for " + trial)
		return false
	var scene := Node3D.new()
	root.add_child(scene)
	var rig := Skeleton3D.new()
	rig.name = "Source"
	scene.add_child(rig)
	var bones := read_skeleton(asf, rig)
	var model := Retarget.MODEL.instantiate()
	root.add_child(model)
	var target := model.find_child("*Skeleton*", true, false) as Skeleton3D
	var mapping := bone_map()
	var reference := match_rest_pose(rig, target, mapping, bones)
	var capture := read_capture(amc, bones, first, last)
	if capture == null:
		scene.free()
		model.free()
		return false
	var lib := AnimationLibrary.new()
	lib.add_animation("Reference", reference)
	lib.add_animation(title, capture)
	var player := AnimationPlayer.new()
	scene.add_child(player)
	player.add_animation_library("", lib)
	var config := {"bones": mapping, "reference_clip": "Reference", "strip_vertical_travel": true}
	var result := Retarget.retarget(rig, target, player, title, config)
	if result:
		result.set_meta(&"cmu_trial", trial)
		result.set_meta(&"cmu_frames", Vector2i(first, last))
		if title == "Climb":
			close_loop(result)
	scene.free()
	model.free()
	if not result or ResourceSaver.save(result, DEST + title.to_lower() + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("Could not bake " + title)
		return false
	print("%s -> %s, frames %d–%d, %d tracks" % [trial, title, first, last, result.get_track_count()])
	return true

func read_skeleton(asf: FileAccess, rig: Skeleton3D) -> Dictionary:
	rig.add_bone("root")
	var bones := {"root": {"offset": Vector3.ZERO, "dof": ["rx", "ry", "rz"], "axis": Basis.IDENTITY}}
	var section := ""
	var bone := ""
	while not asf.eof_reached():
		var line := asf.get_line().strip_edges()
		if line.begins_with(":"):
			section = line
		var row := line.split(" ", false)
		if row.size() < 2:
			continue
		if section == ":bonedata":
			match row[0]:
				"name":
					bone = row[1]
					bones[bone] = {"dof": []}
					rig.add_bone(bone)
				"direction": bones[bone].direction = vector(row, 1)
				"length": bones[bone].offset = bones[bone].direction * float(row[1]) * CMU_UNIT
				"axis": bones[bone].axis = xyz(vector(row, 1))
				"dof": bones[bone].dof = row.slice(1)
		elif section == ":hierarchy" and bones.has(row[0]):
			var parent := rig.find_bone(row[0])
			for child_name in row.slice(1):
				var child := rig.find_bone(child_name)
				rig.set_bone_parent(child, parent)
				rig.set_bone_rest(child, Transform3D(Basis.IDENTITY, bones[row[0]].offset))
	return bones

func bone_map() -> Dictionary:
	var mapping := {"Hips": "root", "Spine": "lowerback", "Chest": "thorax", "Neck": "lowerneck", "Head": "head"}
	for side: String in ["L", "R"]:
		var limbs := {"Shoulder": "clavicle", "Arm": "humerus", "Fore": "radius", "Hand": "hand", "Thigh": "femur", "Calf": "tibia", "Foot": "foot"}
		for limb: String in limbs:
			mapping[limb + "." + side] = side.to_lower() + limbs[limb]
	return mapping

func match_rest_pose(rig: Skeleton3D, target: Skeleton3D, mapping: Dictionary, bones: Dictionary) -> Animation:
	# The ASF reference is a T-pose. Match the direction of each segment
	# to the watcher's lowered arms and narrower stance before retargeting.
	var reference := Animation.new()
	rig.reset_bone_poses()
	for dst: String in mapping:
		var id := rig.find_bone(mapping[dst])
		var dst_id := target.find_bone(dst)
		var children := target.get_bone_children(dst_id)
		if dst.get_slice(".", 0) not in ["Shoulder", "Arm", "Fore", "Thigh", "Calf"]:
			continue
		var segment := target.get_bone_global_rest(children[0]).origin - target.get_bone_global_rest(dst_id).origin
		var aligned := Basis(Quaternion(Vector3(bones[mapping[dst]].direction).normalized(), segment.normalized()))
		var local := rig.get_bone_global_pose(rig.get_bone_parent(id)).basis.inverse() * aligned
		var q := local.orthonormalized().get_rotation_quaternion()
		rig.set_bone_pose_rotation(id, q)
		reference.rotation_track_insert_key(rotation_track(reference, mapping[dst]), 0.0, q)
	return reference

func read_capture(amc: FileAccess, bones: Dictionary, first: int, last: int) -> Animation:
	var capture := Animation.new()
	capture.length = (last - first) / SOURCE_RATE
	var tracks := {}
	for key: String in bones:
		if not bones[key].dof.is_empty():
			tracks[key] = rotation_track(capture, key)
	var hip := capture.add_track(Animation.TYPE_POSITION_3D)
	capture.track_set_path(hip, NodePath("Source:root"))
	var frame := 0
	while not amc.eof_reached():
		var line := amc.get_line().strip_edges()
		if line.is_valid_int():
			frame = int(line)
			if frame > last:
				break
			continue
		if frame < first:
			continue
		var row := line.split(" ", false)
		if row.is_empty() or not tracks.has(row[0]):
			continue
		var joint: Dictionary = bones[row[0]]
		var angles := Vector3.ZERO
		var start := 4 if row[0] == "root" else 1
		for i in joint.dof.size():
			angles[["rx","ry","rz"].find(joint.dof[i])] = float(row[start+i])
		var t := (frame - first) / SOURCE_RATE
		var rot: Basis = joint.axis * xyz(angles) * joint.axis.inverse()
		if row[0] == "root":
			# Both selected ascents face capture -Z. Turn the entire performance.
			var facing := Basis(Vector3.UP, PI)
			rot = facing * rot
			capture.position_track_insert_key(hip, t, facing * vector(row, 1) * CMU_UNIT)
		capture.rotation_track_insert_key(tracks[row[0]], t, rot.orthonormalized().get_rotation_quaternion())
	for track in capture.get_track_count():
		if capture.track_get_key_count(track) != last - first + 1:
			push_error("Missing source frames on %s" % capture.track_get_path(track))
			return null
	return capture

func close_loop(result: Animation) -> void:
	# Ease the last 0.24 seconds onto the opening pose at the stride seam.
	for track in result.get_track_count():
		var initial = result.track_get_key_value(track, 0)
		for key in range(result.track_get_key_count(track)-1, -1, -1):
			var w := smoothstep(result.length - .24, result.length, result.track_get_key_time(track, key))
			if w <= 0.0:
				break
			var v = result.track_get_key_value(track, key)
			result.track_set_key_value(track, key, v.slerp(initial,w) if v is Quaternion else v.lerp(initial,w))
	result.loop_mode = Animation.LOOP_LINEAR
