extends SceneTree
## Run with godot --headless --script res://tools/valley/bake_watcher_strides.gd.
## Keep the original upper-body cycle. Place each ankle
## along the new line of travel, then solve the knee in front of the character.
const Footwork := preload("res://scripts/valley/watcher/WatcherFootwork.gd")
const MODEL := preload("res://scripts/valley/watcher/field_watcher.glb")
const ACTIONS := preload("res://scripts/valley/watcher/watcher_actions.tres")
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
	player.add_animation_library(&"Actions", ACTIONS)
	var library := AnimationLibrary.new()
	for gait: String in ["Walk", "Run", "Wade"]:
		var source := "Actions/Wade" if gait == "Wade" else gait
		player.play(source)
		for direction: String in DIRECTIONS:
			var name := gait + direction
			var clip := bake_cycle(player.get_animation(source), DIRECTIONS[direction].normalized(), gait)
			clip.resource_name = name
			library.add_animation(name, clip)
	var result := ResourceSaver.save(library, OUTPUT, ResourceSaver.FLAG_COMPRESS)
	model.free()
	quit(0 if result == OK else 1)


func bake_cycle(source: Animation, direction: Vector2, gait: String) -> Animation:
	var clip := source.duplicate(true) as Animation
	clip.loop_mode = Animation.LOOP_LINEAR
	var bones := PackedInt32Array()
	var tracks := PackedInt32Array()
	var hips := rig.find_bone("Hips")
	for track in clip.get_track_count():
		var bone_name := String(clip.track_get_path(track).get_subname(0))
		if bone_name in ["Hips", "Thigh.L", "Thigh.R", "Calf.L", "Calf.R", "Foot.L", "Foot.R"]:
			bones.append(rig.find_bone(bone_name))
			tracks.append(track)
			for key in range(clip.track_get_key_count(track) - 1, -1, -1):
				clip.track_remove_key(track, key)

	# Centre each plant on phase .25 (left) or .75 (right), including on
	# reversal. A quicker gait spends less of the cycle on the supporting foot.
	var lateral := absf(direction.x)
	var support := .42
	var span := lerpf(.38, .28, lateral)
	var lift_height := .105
	if gait == "Run":
		support = .30
		span = lerpf(.45, .32, lateral)
		lift_height = .18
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
		player.seek(phase * source.length, true)
		var hips_position := rig.get_bone_pose_position(hips)
		hips_position.x += (.032 + lateral * .027) * sin(TAU * phase)
		hips_position.y -= .045 + lateral * .025
		rig.set_bone_pose_position(hips, hips_position)
		var ankles := PackedVector3Array()
		var lifts := PackedFloat32Array()
		var pelvis_drop := 0.0
		for side in ["L", "R"]:
			var age := fposmod(phase + (0.0 if side == "L" else .5) - (.25 - .5 * support), 1.0)
			var offset := span - cycle_distance * age
			var lift := 0.0
			if age > support:
				var swing := (age - support) / (1.0 - support)
				offset = lerpf(-span, span, smoothstep(0, 1, swing))
				# Match ground speed at takeoff and touchdown.
				var toe_off := swing * pow(maxf(0.0, 1.0 - swing / .14), 2)
				var landing := (1.0 - swing) * pow(maxf(0.0, 1.0 - (1.0 - swing) / .14), 2)
				offset += (landing - toe_off) * cycle_distance * (1.0 - support)
				lift = pow(sin(PI * swing), 1.65)
			var ankle := centers[0 if side == "L" else 1] + Vector3(direction.x, 0, direction.y) * offset
			ankle.y += lift * lift_height
			ankles.append(ankle)
			lifts.append(lift)
			# Lower the pelvis as the stance widens. Otherwise the IK runs
			# out of reach and drags a supposedly planted boot off its mark.
			pelvis_drop = maxf(pelvis_drop, Footwork.required_drop(rig, side, ankle))
		rig.set_bone_pose_position(hips, hips_position - Vector3.UP * pelvis_drop)
		for i in 2:
			var side := "L" if i == 0 else "R"
			var sole := rig.get_bone_global_rest(rig.find_bone("Foot." + side)).basis.orthonormalized()
			var toe_out := lateral * (.14 if i == 0 else -.14)
			sole = Basis(Vector3.UP, toe_out) * Basis(Vector3.RIGHT, -.12 * lifts[i]) * sole
			Footwork.solve_leg(rig, side, ankles[i], lateral, sole)
		var time := source.length * frame / SAMPLES
		for i in tracks.size():
			var track := tracks[i]
			if clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
				clip.position_track_insert_key(track, time, rig.get_bone_pose_position(bones[i]))
			else:
				clip.rotation_track_insert_key(track, time, rig.get_bone_pose_rotation(bones[i]))
	return clip
