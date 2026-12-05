extends RefCounted

const DIRECTORY := "res://assets/characters/valley/"
const ENEMIES := ["crawler", "shade", "ember_moth", "bone_colossus", "hexer", "herald", "bell"]
const CHAMPIONS := {1:"tide", 3:"broken-sword", 6:"sand-lord"}
const VILLAGERS := {"npc_ferryman":"ferryman", "npc_soupwoman":"cook", "npc_apprentice":"apprentice",
	"npc_mason":"mason", "npc_veteran":"veteran"}

const FIT_BONES := ["chest", "arms0", "elbows0", "arms1", "elbows1", "thighs0", "thighs1"]
static var fitted_poses := {}

static func dress(rig: Dictionary, role: String) -> void:
	var scene := load(DIRECTORY + role + ".glb") as PackedScene
	var source := scene.instantiate()
	for old: MeshInstance3D in rig.root.find_children("*", "MeshInstance3D", true, false):
		if rig.has("rite") and rig.rite.is_ancestor_of(old):
			continue
		if role == "bone_colossus" and rig.sword.is_ancestor_of(old):
			continue
		old.hide()
	rig["upright_undead"] = role == "crawler"
	rig["step_time_scale"] = {"tide": 1.55, "herald": 1.32}.get(role, 1.0)
	bind_character(rig, source)
	var mesh: MeshInstance3D = rig.fit_mesh
	if mesh.get_blend_shape_count() > 0:
		if fitted_poses.is_empty():
			var encoded: Dictionary = preload("res://assets/characters/valley/pose_samples.json").data
			for name: String in encoded:
				var poses := []
				for values: Array in encoded[name]:
					var pose := PackedVector4Array()
					for i in range(0, values.size(), 4):
						pose.append(Vector4(values[i], values[i+1], values[i+2], values[i+3]))
					poses.append(pose)
				fitted_poses[name] = poses
		var indices := PackedInt32Array()
		for bone: String in FIT_BONES:
			indices.append(rig.skeleton.find_bone(bone))
		rig.fit_indices = indices
		rig.fit_role = role

static func dress_champion(rig: Dictionary, role: String) -> void:
	var old_body: Node3D = rig.sculpt
	rig.erase("fit_role")
	if rig.has("sword") and old_body.is_ancestor_of(rig.sword):
		rig.sword.reparent(rig.palms[1], false)
	rig.root.remove_child(old_body)
	old_body.queue_free()
	dress(rig,role)

static func bind_character(rig: Dictionary, source: Node3D) -> void:
	var skeleton: Skeleton3D = source.find_children("*","Skeleton3D",true,false)[0]
	var driven: Array[Node3D] = []
	for i in skeleton.get_bone_count():
		var key := String(skeleton.get_bone_name(i))
		var driver: Node3D = rig[key.left(-1)][key.right(1).to_int()] if key.right(1).is_valid_int() else rig[key]
		driven.append(driver)
	var body: MeshInstance3D = skeleton.get_child(0)
	var maul := source.get_node_or_null("maul") as MeshInstance3D
	var base := body.mesh.surface_get_material(0) as StandardMaterial3D
	var skin := base.duplicate() as StandardMaterial3D
	body.material_override = skin
	body.extra_cull_margin = 1.0
	var bell := source.find_child("WarBell", true, false) as MeshInstance3D
	if bell:
		var grip := BoneAttachment3D.new()
		skeleton.add_child(grip)
		grip.bone_name = "palms1"
		bell.owner = null
		bell.reparent(grip, false)
		bell.material_override = skin
	if maul:
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color("#625447")
		iron.metallic = .40
		iron.roughness = .76
		maul.material_override = iron
		maul.owner = null
		source.remove_child(maul)
		var socket := BoneAttachment3D.new()
		skeleton.add_child(socket)
		socket.bone_name = "palms1"
		var weapon: Node3D = rig.sword
		weapon.reparent(socket, false)
		weapon.add_child(maul)
	rig.root.add_child(source)
	rig["sculpt"] = source
	rig["skeleton"] = skeleton
	rig["bone_drivers"] = driven
	rig["skin_material"] = skin
	rig["fit_mesh"] = body

static func pose_skeleton(rig: Dictionary) -> void:
	var skeleton: Skeleton3D = rig.skeleton
	var drivers: Array = rig.bone_drivers
	for i in drivers.size():
		var driver: Node3D = drivers[i]
		if driver == rig.get("chest"):
			var rest := skeleton.get_bone_rest(i).origin
			skeleton.set_bone_pose_position(i, rest + driver.position - Vector3.UP * .58)
		elif rig.has("feet") and driver in rig.thighs:
			var translation: Vector3 = rig.chest.position - Vector3.UP * .58
			skeleton.set_bone_pose_position(i, skeleton.get_bone_rest(i).origin + translation)
		var rotation := driver.quaternion
		if rig.get("upright_undead", false):
			var key := String(skeleton.get_bone_name(i))
			if key == "chest":
				rotation = Quaternion.IDENTITY.slerp(rotation, .48)
			elif key.begins_with("thighs") or key.begins_with("knees"):
				rotation = Quaternion.IDENTITY.slerp(rotation, .62)
		skeleton.set_bone_pose_rotation(i, rotation)

	if rig.has("fit_role"):
		apply_pose_correctives(rig)

# The baked shapes preserve cloth and prop volume at representative attack
# and gesture poses. Quaternion distance also works when the sign flips.
static func apply_pose_correctives(rig: Dictionary) -> void:
	var skeleton: Skeleton3D = rig.skeleton
	var mesh: MeshInstance3D = rig.fit_mesh
	var current := PackedVector4Array()
	var neutral_distance := 0.0
	for bone: int in rig.fit_indices:
		var q := skeleton.get_bone_pose_rotation(bone)
		current.append(Vector4(q.x, q.y, q.z, q.w))
		neutral_distance += 1.0 - q.w*q.w
	var weights := PackedFloat32Array()
	var total := 1.0 / pow(maxf(neutral_distance, .0001), 2)
	for sample: PackedVector4Array in fitted_poses[rig.fit_role]:
		var distance := 0.0
		for i in current.size():
			var dot := current[i].dot(sample[i])
			distance += 1.0 - dot*dot
		var weight := 1.0 / pow(maxf(distance, .0001), 2)
		weights.append(weight)
		total += weight
	for i in weights.size():
		mesh.set_blend_shape_value(i, weights[i] / total)

static func sync_skin_material(rig: Dictionary) -> void:
	var paint: StandardMaterial3D = rig.material
	var skin: StandardMaterial3D = rig.skin_material
	skin.albedo_color = paint.albedo_color
	skin.transparency = paint.transparency
	skin.detail_enabled = paint.albedo_texture != null
	if skin.detail_enabled:
		skin.detail_albedo = paint.albedo_texture
		skin.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	skin.emission_enabled = paint.emission_enabled
	skin.emission = paint.emission
	skin.emission_energy_multiplier = paint.emission_energy_multiplier
	skin.next_pass = paint.next_pass
	skin.stencil_mode = paint.stencil_mode
	skin.stencil_flags = paint.stencil_flags
	skin.stencil_reference = paint.stencil_reference

static func pivot(parent: Node3D, origin: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = origin
	return node

static func villager(id: String) -> Node3D:
	var root := Node3D.new()
	var chest := pivot(root,Vector3.UP*.58)
	var head := pivot(chest,Vector3.UP*.53)
	var rig := {"root":root,"chest":chest,"head":head,"capes":pivot(chest,Vector3(0,.31,-.12)),
		"arms":[],"elbows":[],"palms":[],"thighs":[],"knees":[],"boots":[]}
	for s: float in [-1.,1.]:
		var shoulder := pivot(chest,Vector3(s*.218,.405,0))
		var elbow := pivot(shoulder,Vector3.DOWN*.235)
		var hip := pivot(root,Vector3(s*.116,.55,0))
		var knee := pivot(hip,Vector3.DOWN*.247)
		rig.arms.append(shoulder)
		rig.elbows.append(elbow)
		rig.palms.append(pivot(elbow,Vector3.DOWN*.226))
		rig.thighs.append(hip)
		rig.knees.append(knee)
		rig.boots.append(pivot(knee,Vector3.DOWN*.256))
	var role: String = VILLAGERS[id]
	dress(rig,role)
	rig.erase("root")
	rig["role"] = role
	root.set_meta("pose_rig",rig)
	root.scale = Vector3.ONE*1.45
	pose_villager(root,0.)
	return root

static func pose_villager(model: Node3D, seconds: float) -> void:
	var rig: Dictionary = model.get_meta("pose_rig")
	var beat := sin(seconds*2.1)
	var breathe := sin(seconds*1.7)
	var arms: Array = rig.arms
	var elbows: Array = rig.elbows
	rig.chest.rotation.x = .035 + breathe*.022
	rig.head.rotation.y = .12*sin(seconds*1.17)
	arms[0].rotation.z = -.12
	arms[1].rotation.z = .12
	elbows[0].rotation.x = -.29
	# The Tripo sculpts carry their tools on the model's left side.
	const TOOL_ARM := 0
	const FREE_ARM := 1
	match rig.role:
		"ferryman":
			arms[TOOL_ARM].rotation.x = -.35+.24*beat
			elbows[TOOL_ARM].rotation.x = -.20-.19*beat
			rig.chest.rotation.z = .044*beat
		"cook":
			arms[TOOL_ARM].rotation = Vector3(-.60+.11*beat,.34*cos(seconds*2.1),.19)
			elbows[TOOL_ARM].rotation.x = -.66+.18*beat
			elbows[FREE_ARM].rotation.x = -1.02
		"apprentice":
			var lift := smoothstep(-.45,.82,beat)
			arms[TOOL_ARM].rotation.x = -.22-.56*lift
			elbows[TOOL_ARM].rotation.x = -.16-.58*lift
			rig.head.rotation.z = -.083*lift
		"mason":
			var strike := pow(.5+.5*cos(seconds*3.8),3.)
			arms[TOOL_ARM].rotation.x = -.29-.56*strike
			elbows[TOOL_ARM].rotation.x = -.32-.91*strike
			elbows[FREE_ARM].rotation.x = -.90
		"veteran":
			arms[TOOL_ARM].rotation.x = -.09+.035*beat
			elbows[TOOL_ARM].rotation.x = -.12
			elbows[FREE_ARM].rotation.x = -.48-.32*beat
			rig.head.rotation.x = .08+.058*beat
	if rig.has("skeleton"):
		pose_skeleton(rig)

static func pose_villager_reward(model: Node3D, seconds: float, quest: String) -> void:
	var rig: Dictionary = model.get_meta("pose_rig")
	var arms: Array = rig.arms
	var elbows: Array = rig.elbows
	var nod := sin(clampf(seconds / 1.08, 0.0, 1.0) * PI)
	rig.chest.rotation = Vector3(.03 + .10 * nod, 0.0, 0.0)
	rig.head.rotation = Vector3(.20 * nod, 0.0, 0.0)
	# Each profession answers with its free hand. The motion is intentionally
	# broad enough to read at the field camera, then returns to rest for dialogue.
	match quest:
		"bell":
			arms[1].rotation = Vector3(-.78 * nod, 0.0, .22)
			elbows[1].rotation.x = -.72 * nod
		"hearth":
			arms[0].rotation = Vector3(-.46 * nod, .18, .16)
			elbows[0].rotation.x = -.62 * nod
		"crystals":
			arms[1].rotation = Vector3(-.68 * nod, 0.0, .25)
			elbows[1].rotation.x = -.78 * nod
		"pilings":
			arms[1].rotation = Vector3(-.54 * nod, 0.0, .18)
			elbows[1].rotation.x = -.66 * nod
		"mud_tags":
			arms[1].rotation = Vector3(-.50 * nod, 0.0, .24)
			elbows[1].rotation.x = -.57 * nod
	if rig.has("skeleton"):
		pose_skeleton(rig)
