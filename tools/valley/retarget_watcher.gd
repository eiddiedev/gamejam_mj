extends SceneTree
## -- source.glb clip_name bone_map.json destination.tres
## The bone map lists target name -> source name, in a common upright rest pose.
const MODEL := preload("res://scripts/valley/watcher/field_watcher.glb")
const FPS := 60.0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4:
		push_error("Expected -- source_scene clip_name map.json output.tres")
		quit(1)
		return
	var packed := load(args[0]) as PackedScene
	var config = JSON.parse_string(FileAccess.get_file_as_string(args[2]))
	if packed == null or not config is Dictionary or not config.get("bones") is Dictionary:
		push_error("Expected a humanoid scene and JSON with a bones dictionary")
		quit(1)
		return
	var src := packed.instantiate()
	var dst := MODEL.instantiate()
	root.add_child(src)
	root.add_child(dst)
	var source := _rig(src)
	var target := _rig(dst)
	var players := src.find_children("*", "AnimationPlayer", true, false)
	var player: AnimationPlayer = players[0] if players.size() == 1 else null
	var result := ERR_INVALID_DATA
	if source and player and player.has_animation(args[1]):
		var animation := retarget(source, target, player, args[1], config)
		if animation:
			result = ResourceSaver.save(animation, args[3])
	if result == OK:
		print("Retargeted %s into %s" % [args[1], args[3]])
	else:
		push_error("Retarget failed for %s (%s)" % [args[1], error_string(result)])
	src.free()
	dst.free()
	quit(0 if result == OK else 1)


func _rig(scene: Node) -> Skeleton3D:
	var rigs := scene.find_children("*", "Skeleton3D", true, false)
	return rigs[0] if rigs.size() == 1 else null


static func retarget(src: Skeleton3D, dst: Skeleton3D, player: AnimationPlayer, name_in: StringName, config: Dictionary) -> Animation:
	var mapping: Dictionary = config.bones
	var source_ids := {}
	for key: String in mapping:
		var target_id := dst.find_bone(key)
		var source_id := src.find_bone(mapping[key])
		if target_id < 0 or source_id < 0 or source_id in source_ids.values():
			push_error("Missing or duplicate bone in %s -> %s" % [mapping[key], key])
			return null
		source_ids[target_id] = source_id
	if source_ids.is_empty():
		push_error("The bone map is empty")
		return null

	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	src.reset_bone_poses()
	dst.reset_bone_poses()
	if config.has("reference_clip"):
		var reference := StringName(config.reference_clip)
		if not player.has_animation(reference):
			push_error("Missing source reference pose clip %s" % reference)
			return null
		player.play(reference, 0.0)
		player.seek(float(config.get("reference_time", 0.0)), true)
	var reference_poses: Dictionary[int, Transform3D] = {}
	for src_id: int in source_ids.values():
		reference_poses[src_id] = src.get_bone_global_pose(src_id)
	var input := player.get_animation(name_in)
	var result := Animation.new()
	result.resource_name = String(name_in).get_file()
	result.length = input.length
	result.loop_mode = input.loop_mode
	var tracks := {}
	# Skeleton3D orders parents before children. Resolve local poses against
	# the already retargeted parent, including unmapped intermediate bones.
	for bone in dst.get_bone_count():
		if source_ids.has(bone):
			tracks[bone] = result.add_track(Animation.TYPE_ROTATION_3D)
			result.track_set_path(tracks[bone], NodePath("Survey Rig/Skeleton3D:" + dst.get_bone_name(bone)))
	var hips := dst.find_bone("Hips")
	var hip_track := -1
	if source_ids.has(hips):
		hip_track = result.add_track(Animation.TYPE_POSITION_3D)
		result.track_set_path(hip_track, NodePath("Survey Rig/Skeleton3D:Hips"))
	var yaw := deg_to_rad(float(config.get("yaw_degrees", 0.0)))
	var frame := dst.global_basis.orthonormalized().inverse() * Basis(Vector3.UP, yaw) * src.global_basis.orthonormalized()
	var hip_scale := float(config.get("hip_scale", 1.0))
	var foot := dst.find_bone("Foot.L")
	if not config.has("hip_scale") and hip_track >= 0 and source_ids.has(foot):
		var src_leg := reference_poses[source_ids[hips]].origin.distance_to(reference_poses[source_ids[foot]].origin)
		if src_leg < .001:
			push_error("The source rest hip and foot coincide")
			return null
		hip_scale = dst.get_bone_global_rest(hips).origin.distance_to(dst.get_bone_global_rest(foot).origin) / src_leg

	src.reset_bone_poses()
	player.play(name_in, 0.0)
	# Disable looping during offline sampling so seek(length) reads the
	# last root-motion key, even for a loop containing a full stride of travel.
	var saved_loop := input.loop_mode
	input.loop_mode = Animation.LOOP_NONE
	var first := Vector3.ZERO
	var travel := Vector3.ZERO
	if hip_track >= 0:
		player.seek(0.0, true)
		first = src.get_bone_global_pose(source_ids[hips]).origin
		player.seek(input.length, true)
		travel = src.get_bone_global_pose(source_ids[hips]).origin - first
	var samples := maxi(1, ceili(input.length * FPS))
	for i in samples + 1:
		var fraction := float(i) / samples
		var t := fraction * input.length
		player.seek(t, true)
		for bone: int in tracks:
			var other: int = source_ids[bone]
			var change := src.get_bone_global_pose(other).basis.orthonormalized() * reference_poses[other].basis.orthonormalized().inverse()
			var goal := frame * change * frame.inverse() * dst.get_bone_global_rest(bone).basis.orthonormalized()
			var parent := dst.get_bone_parent(bone)
			if parent >= 0:
				goal = dst.get_bone_global_pose(parent).basis.orthonormalized().inverse() * goal
			var rotation := goal.orthonormalized().get_rotation_quaternion()
			dst.set_bone_pose_rotation(bone, rotation)
			result.rotation_track_insert_key(tracks[bone], t, rotation)
		if hip_track >= 0:
			var position := src.get_bone_global_pose(source_ids[hips]).origin
			var offset := frame * (position - first - travel * fraction)
			if not config.get("strip_vertical_travel", false):
				offset.y = (frame * (position - reference_poses[source_ids[hips]].origin)).y
			result.position_track_insert_key(hip_track, t, dst.get_bone_rest(hips).origin + offset * hip_scale)
	input.loop_mode = saved_loop
	return result
