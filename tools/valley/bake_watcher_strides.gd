extends SceneTree
## Run with godot --headless --script res://tools/valley/bake_watcher_strides.gd.
## Retain the captured weight shifts and arm swing while fitting each contact
## to the distance the character controller actually travels.
const Footwork := preload("res://scripts/valley/watcher/WatcherFootwork.gd")
const MODEL := preload("res://scripts/valley/watcher/field_watcher.glb")
const ACTIONS := preload("res://scripts/valley/watcher/watcher_actions.tres")
const MOCAP := preload("res://tools/valley/watcher_mocap.tres")
const OUTPUT := "res://scripts/valley/watcher/directional_strides.res"
const SAMPLES := 96
const DIRECTIONS := {
	"Forward": Vector2(0, 1),
	"Left": Vector2(1, 0), "Right": Vector2(-1, 0), "Back": Vector2(0, -1),
	"ForwardLeft": Vector2(1, 1), "ForwardRight": Vector2(-1, 1),
	"BackLeft": Vector2(1, -1), "BackRight": Vector2(-1, -1),
}

var rig: Skeleton3D
var player: AnimationPlayer


func _initialize() -> void:
	bake.call_deferred()


func bake() -> void:
	var model := MODEL.instantiate()
	root.add_child(model)
	rig = model.find_child("*Skeleton*", true, false)
	player = model.find_child("AnimationPlayer", true, false)
	var sources := {"Walk": MOCAP.get_animation(&"Walk"), "Run": MOCAP.get_animation(&"Run"), "Wade": ACTIONS.get_animation(&"Wade")}
	var output := OUTPUT
	for arg in OS.get_cmdline_user_args():
		var pair := arg.split("=", true, 1)
		if pair.size() == 2 and pair[0] == "output":
			output = pair[1]
		elif pair.size() == 2 and sources.has(pair[0]) and load(pair[1]) is Animation:
			sources[pair[0]] = load(pair[1])
		else:
			push_error("Expected Walk=clip.tres, Run=clip.tres, Wade=clip.tres or output=file.res")
			model.free()
			quit(1)
			return
	var library := AnimationLibrary.new()
	var inputs := AnimationLibrary.new()
	player.add_animation_library(&"Capture", inputs)
	for gait: String in sources:
		var source: Animation = sources[gait]
		inputs.add_animation(gait, source)
		player.play("Capture/" + gait, 0.0)
		for direction: String in DIRECTIONS:
			var name := gait + direction
			var clip := bake_cycle(source, DIRECTIONS[direction].normalized(), gait)
			clip.resource_name = name
			library.add_animation(name, clip)
	var result := ResourceSaver.save(library, output, ResourceSaver.FLAG_COMPRESS)
	if result == OK:
		print("Baked %d directional strides into %s" % [library.get_animation_list().size(), output])
	model.free()
	quit(0 if result == OK else 1)


func bake_cycle(source: Animation, direction: Vector2, gait: String) -> Animation:
	var clip := source.duplicate(true) as Animation
	clip.loop_mode = Animation.LOOP_LINEAR
	var bones := PackedInt32Array()
	var tracks := PackedInt32Array()
	var hips := rig.find_bone("Hips")
	# Sparse retargets may omit any fixed channel. Always emit the entire IK
	# chain and both hip channels, including the fallback to the rest pose.
	for bone_name: String in ["Hips", "Thigh.L", "Thigh.R", "Calf.L", "Calf.R", "Foot.L", "Foot.R"]:
		var path := NodePath("Survey Rig/Skeleton3D:" + bone_name)
		var types := [Animation.TYPE_ROTATION_3D]
		if bone_name == "Hips":
			types.append(Animation.TYPE_POSITION_3D)
		for type: Animation.TrackType in types:
			var track := clip.find_track(path, type)
			if track < 0:
				track = clip.add_track(type)
				clip.track_set_path(track, path)
			bones.append(rig.find_bone(bone_name))
			tracks.append(track)
			for key in range(clip.track_get_key_count(track) - 1, -1, -1):
				clip.track_remove_key(track, key)

	# Centre each plant on phase .25 (left) or .75 (right), including on
	# reversal. A quicker gait spends less of the cycle on the supporting foot.
	var lateral := absf(direction.x)
	var support := .32
	var span := lerpf(.43, .29, lateral)
	var lift_height := .15
	if gait == "Run":
		support = .245
		span = lerpf(.47, .33, lateral)
		lift_height = .33
	elif gait == "Wade":
		support = .50
		span = lerpf(.31, .245, lateral)
		lift_height = .205
	var cycle_distance := 2.0 * span / support
	clip.set_meta(&"cycle_distance_m", cycle_distance)
	clip.set_meta(&"support_fraction", support)

	var centers := PackedVector3Array()
	for side in ["L", "R"]:
		var center := rig.get_bone_global_rest(rig.find_bone("Foot." + side)).origin
		var sign_x := 1.0 if side == "L" else -1.0
		center.x += sign_x * lateral * (span - .038)
		center.z += sign_x * lateral * .055
		centers.append(center)
	clip.set_meta(&"ankle_centers", centers)
	for frame in SAMPLES + 1:
		var phase := float(frame % SAMPLES) / SAMPLES
		rig.reset_bone_poses()
		player.seek(phase * source.length, true)
		var hips_position := rig.get_bone_pose_position(hips)
		if gait == "Wade":
			hips_position.x += (.032 + lateral * .027) * sin(TAU * phase)
			hips_position.y -= .045 + lateral * .025
		else:
			hips_position.y -= lateral * .025
		rig.set_bone_pose_position(hips, hips_position)
		var ankles := PackedVector3Array()
		var pitches := PackedFloat32Array()
		var pelvis_drop := 0.0
		for side in ["L", "R"]:
			var age := fposmod(phase + (0.0 if side == "L" else .5) - (.25 - .5 * support), 1.0)
			var offset := span - cycle_distance * age
			var lift := 0.0
			var pitch := 0.0
			if age > support:
				var swing := (age - support) / (1.0 - support)
				offset = lerpf(-span, span, smoothstep(0, 1, swing))
				# Match ground speed at takeoff and touchdown.
				var toe_off := swing * pow(maxf(0.0, 1.0 - swing / .14), 2)
				var landing := (1.0 - swing) * pow(maxf(0.0, 1.0 - (1.0 - swing) / .14), 2)
				offset += (landing - toe_off) * cycle_distance * (1.0 - support)
				# Flex the knee early against water resistance and lower
				# the sole progressively before body weight returns.
				lift = pow(sin(PI * pow(swing, .86)), 1.65)
				pitch = -.22 * lift * (1.0 - swing)
				if gait != "Wade":
					# The heel folds up behind the body, then the leg extends
					# before landing. A symmetric arc reads like pedalling.
					var recovery := .79 if gait == "Run" else .93
					lift = pow(sin(PI * pow(swing, recovery)), 1.65)
					var foot := rig.find_bone("Foot." + side)
					var sole_axis := rig.get_bone_global_pose(foot).basis.y.normalized()
					var rest_axis := rig.get_bone_global_rest(foot).basis.y.normalized()
					var captured_pitch := asin(rest_axis.y) - asin(sole_axis.y)
					var clearance := lift * lift_height / .22
					pitch = clampf(captured_pitch, -clearance, clearance) * direction.y
			var ankle := centers[0 if side == "L" else 1] + Vector3(direction.x, 0, direction.y) * offset
			ankle.y += lift * lift_height
			ankles.append(ankle)
			pitches.append(pitch)
			# Lower the pelvis as the stance widens. Otherwise the IK runs
			# out of reach and drags a supposedly planted boot off its mark.
			pelvis_drop = maxf(pelvis_drop, Footwork.required_drop(rig, side, ankle))
		rig.set_bone_pose_position(hips, hips_position - Vector3.UP * pelvis_drop)
		for i in 2:
			var side := "L" if i == 0 else "R"
			var sole := rig.get_bone_global_rest(rig.find_bone("Foot." + side)).basis.orthonormalized()
			var toe_out := lateral * (.14 if i == 0 else -.14)
			sole = Basis(Vector3.UP, toe_out) * Basis(Vector3.RIGHT, pitches[i]) * sole
			Footwork.solve_leg(rig, side, ankles[i], lateral, sole)
		var time := source.length * frame / SAMPLES
		for i in tracks.size():
			var track := tracks[i]
			if clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
				clip.position_track_insert_key(track, time, rig.get_bone_pose_position(bones[i]))
			else:
				clip.rotation_track_insert_key(track, time, rig.get_bone_pose_rotation(bones[i]))
	return clip
