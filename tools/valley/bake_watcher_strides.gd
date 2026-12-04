extends SceneTree
## Run with godot --headless --script res://tools/valley/bake_watcher_strides.gd.
## Retain the captured weight shifts and arm swing while fitting each contact
## to the distance the character controller actually travels.
const Footwork := preload("res://scripts/valley/watcher/WatcherFootwork.gd")
const MODEL := preload("res://scripts/valley/watcher/field_watcher.glb")
const GUARD := preload("res://scripts/valley/watcher/lantern_guard.glb")
const GUARD_SETTINGS := preload("res://scripts/valley/watcher/lantern_motion_settings.tres")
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
	var lantern_guard := "--lantern-guard" in OS.get_cmdline_user_args()
	var model := (GUARD if lantern_guard else MODEL).instantiate()
	root.add_child(model)
	rig = model.find_child("*Skeleton*", true, false)
	player = model.find_child("AnimationPlayer", true, false)
	var sources := {"Walk": MOCAP.get_animation(&"Walk"), "Run": MOCAP.get_animation(&"Run"), "Wade": ACTIONS.get_animation(&"Wade")}
	if lantern_guard:
		sources["Step"] = sources["Walk"]
	var output := "res://scripts/valley/watcher/lantern_strides.res" if lantern_guard else OUTPUT
	for arg in OS.get_cmdline_user_args():
		if arg == "--lantern-guard":
			continue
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
			var travel: Vector2 = DIRECTIONS[direction].normalized()
			var clip: Animation
			if lantern_guard and gait != "Wade":
				clip = bake_capture(sources["Walk"], sources["Run"], gait, travel)
			else:
				clip = bake_cycle(source, travel, gait)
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


## Preserve the captured heel recovery, pelvis dip and arm counter-swing. Extend
## the ankle path along travel to cover the controller's distance per cycle.
func bake_capture(walk: Animation, run: Animation, gait: String, travel: Vector2) -> Animation:
	var mix := 1.0 if gait == "Run" else (GUARD_SETTINGS.jog_mix if gait == "Walk" else 0.0)
	var lateral := absf(travel.x)
	var distance := lerpf(GUARD_SETTINGS.step_distance, GUARD_SETTINGS.sprint_distance, mix) * lerpf(1.0, .70, lateral)
	var support := lerpf(.50, .23, mix)
	var source_distance := lerpf(1.30, 2.40, mix)
	var clip := Animation.new()
	clip.length = lerpf(walk.length, run.length, mix)
	clip.loop_mode = Animation.LOOP_LINEAR
	var bones := PackedInt32Array()
	var walk_tracks := PackedInt32Array()
	var run_tracks := PackedInt32Array()
	var channels := MOCAP.get_animation(&"Walk")
	for i in channels.get_track_count():
		var path := channels.track_get_path(i)
		var type := channels.track_get_type(i)
		clip.add_track(type)
		clip.track_set_path(i, path)
		bones.append(rig.find_bone(path.get_subname(0)))
		walk_tracks.append(walk.find_track(path, type))
		run_tracks.append(run.find_track(path, type))
	var centers := PackedVector3Array()
	for side: String in Footwork.SIDES:
		centers.append(rig.get_bone_global_rest(rig.find_bone("Foot." + side)).origin)
	clip.set_meta(&"cycle_distance_m", distance)
	clip.set_meta(&"support_fraction", support)
	clip.set_meta(&"ankle_centers", centers)
	for frame in SAMPLES + 1:
		var phase := float(frame % SAMPLES) / SAMPLES
		rig.reset_bone_poses()
		for i in bones.size():
			if clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
				var rest := rig.get_bone_rest(bones[i]).origin
				var a := walk.position_track_interpolate(walk_tracks[i], phase * walk.length) if walk_tracks[i] >= 0 else rest
				var b := run.position_track_interpolate(run_tracks[i], phase * run.length) if run_tracks[i] >= 0 else rest
				rig.set_bone_pose_position(bones[i], a.lerp(b, mix))
			else:
				var rest := rig.get_bone_rest(bones[i]).basis.get_rotation_quaternion()
				var a := walk.rotation_track_interpolate(walk_tracks[i], phase * walk.length) if walk_tracks[i] >= 0 else rest
				var b := run.rotation_track_interpolate(run_tracks[i], phase * run.length) if run_tracks[i] >= 0 else rest
				rig.set_bone_pose_rotation(bones[i], a.slerp(b, mix))
		var feet: Array[Transform3D] = []
		var drop := 0.0
		for i in 2:
			var side: String = Footwork.SIDES[i]
			var foot := rig.find_bone("Foot." + side)
			var ankle := rig.get_bone_global_pose(foot)
			var longitudinal := ankle.origin.z - centers[i].z
			longitudinal += (distance - source_distance) * sin(TAU * (.25 - phase - i * .5)) / TAU
			var sign_x := 1.0 if i == 0 else -1.0
			var x := ankle.origin.x + travel.x * longitudinal
			ankle.origin.x = sign_x * maxf(.055, sign_x * x)
			ankle.origin.z = centers[i].z + travel.y * longitudinal
			# A sidestep rolls the sole less than a forward heel strike.
			var rest := rig.get_bone_global_rest(foot).basis
			var roll := ankle.basis * rest.inverse()
			if travel.y < 0.0:
				roll = roll.inverse()
			ankle.basis = Basis.IDENTITY.slerp(roll, absf(travel.y)) * rest
			feet.append(ankle)
			drop = maxf(drop, Footwork.required_drop(rig, side, ankle.origin))
		var hips := rig.find_bone("Hips")
		rig.set_bone_pose_position(hips, rig.get_bone_pose_position(hips) - Vector3.UP * drop)
		for i in 2:
			Footwork.solve_leg(rig, Footwork.SIDES[i], feet[i].origin, lateral, feet[i].basis)
		for i in bones.size():
			var time := float(frame) * clip.length / SAMPLES
			if clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
				clip.position_track_insert_key(i, time, rig.get_bone_pose_position(bones[i]))
			else:
				clip.rotation_track_insert_key(i, time, rig.get_bone_pose_rotation(bones[i]))
	return clip
