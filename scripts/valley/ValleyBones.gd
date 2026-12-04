extends Node3D

const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const Skull = preload("res://assets/props/fallen_king/valley_tripo_cranium.glb")
const Thorax = preload("res://assets/props/fallen_king/valley_tripo_ribs.glb")
const Forearms = preload("res://assets/props/fallen_king/valley_tripo_arm.glb")
const Circlet = preload("res://assets/maps/valley/relics/corroded_circlet.glb")
const Weapon = preload("res://assets/maps/valley/relics/fallen_greatsword.glb")
const Joints = preload("res://assets/maps/valley/relics/axial_joints.glb")
const Ribs = preload("res://assets/maps/valley/relics/windworn_ribs.glb")
const Crystal = preload("res://assets/maps/valley/relics/rift_malachite.glb")
const GroundCover = preload("res://scripts/valley/look/GroundCover.gd")
const BoneShader = preload("res://scripts/valley/relics/lithified_bone.gdshader")
const MetalShader = preload("res://scripts/valley/relics/weathered_metal.gdshader")
const WEATHER = preload("res://scripts/valley/look/ground/weathering.png")


func _ready() -> void:
	_fallen_king()
	_sandstone()
	_ice_relic()


func _seat(pixel: Vector2, vertical := 0.0) -> Vector3:
	var p := Layout.pixels_to_world(pixel)
	return Vector3(p.x, Relief.height_at(p)+vertical, p.y)


func _part(source: PackedScene, parent: Node3D, title: StringName) -> Node3D:
	var part := source.instantiate() as Node3D
	part.name = title
	parent.add_child(part)
	return part


func _meshes(part: Node3D) -> Array[MeshInstance3D]:
	var output: Array[MeshInstance3D] = []
	if part is MeshInstance3D:
		output.append(part)
	for child in part.find_children("*", "MeshInstance3D", true, false):
		output.append(child)
	return output


func _fallen_king() -> void:
	var king := Node3D.new()
	king.name = "TheBuriedKing"
	add_child(king)
	# Base the common pose on the surveyed shoulder, where both scapulae
	# lie in the silt. A quantile of the whole torso overcompensated for a
	# higher pelvis and left the downstream arm hovering over the lower bank.
	king.position = _seat(Vector2(221, 786), -1.25)
	king.scale = Vector3.ONE * 5.15
	var chest := _part(Thorax, king, "TripoRibCageAndSpine")
	chest.scale.y = .76
	chest.position.y = -.05

	var skull := _part(Skull, king, "TripoCrownedCranium")
	# The local axes of the three source scans are shared; position the
	# atlanto-occipital joint directly above the top of the cervical column.
	skull.position = Vector3(.70,.04,-1.18)
	skull.rotation = Vector3(-.82,-.27,.31)
	_settle(skull,.805,-.22,skull)
	_finish_king_bone(chest)
	_finish_king_bone(skull)
	_collision(chest)
	_collision(skull)
	var crown := _part(Circlet, skull, "HammeredFuneraryCirclet")
	_treat_metal(crown)
	var arms := _part(Forearms, king, "TripoForearms")
	for part in _meshes(arms):
		if "Buried hand" in String(part.name):
			# This auxiliary palm came from the old emplacement fixture.
			part.hide()
		elif "Northern" in String(part.name):
			var palm := Vector3(-3.06,.46,-3.31)
			part.rotation.y = -.74
			part.position += palm - part.basis * palm
		elif "Eastern" in String(part.name):
			# Fold the far forearm into the higher inner bank, pivoting from
			# the elbow so the wrist and fingers sit on the earth beside the path.
			var elbow := Vector3(1.14,.54,1.84)
			part.rotation = Vector3(-.005,-.55,.014)
			part.position += Vector3(1.40,-.03,.18) + elbow - part.basis*elbow
	_finish_king_bone(arms)
	_collision(arms)
	var joints := _part(Joints, king, "CervicalShoulderAndHipJoints")
	_finish_king_bone(joints)
	_collision(joints)
	var sword := _part(Weapon, king, "GreatswordInTheNearHand")
	# Pommel and guard bracket the palm. The fuller runs obliquely into the bog.
	sword.position = Vector3(-3.36,.42,-2.88)
	sword.rotation = Vector3(.016,-.328,.065)
	sword.scale = Vector3(1.14,1.10,1.25)
	_treat_metal(sword)
	_collision(sword)
	_reclaimed_ground(king)


func _reclaimed_ground(king: Node3D) -> void:
	# Sedges occupy deep sediment pockets. Fern crowns are sparse around the
	# rib margins, taking root from the earth beneath the overhanging bones.
	var rng := RandomNumberGenerator.new()
	rng.seed = 48217
	var sites := [
		Vector2(-3.70,7.44),Vector2(-3.17,7.11),Vector2(-4.20,6.20),Vector2(-2.24,6.69),
		Vector2(-3.12,5.62),Vector2(-4.33,4.69),Vector2(-2.45,4.07),Vector2(-2.12,2.74),
		Vector2(-1.82,2.60),Vector2(-.53,4.45),Vector2(-.03,3.87),Vector2(.16,3.15),
		Vector2(-1.89,.88),Vector2(-2.30,.38),Vector2(-.68,-.34),
		Vector2(1.80,-1.63),Vector2(1.99,-.75),Vector2(-5.01,-2.32),
		Vector2(.21,-2.49),Vector2(1.31,-2.74),Vector2(1.52,-.37),Vector2(.09,-1.42),
		Vector2(2.51,2.76),Vector2(2.43,3.46),Vector2(1.71,4.93)]
	var groups := {}
	var catalog: Dictionary = GroundCover.catalog()
	var rubble := StaticBody3D.new()
	rubble.name = "SiltBankErratics"
	add_child(rubble)
	var stone_shapes := {}
	var hearth := Layout.pixels_to_world(preload("res://scripts/valley/ValleyVigilSites.gd").CAMPS[1].fire)
	for site: Vector2 in sites:
		var patch := king.to_global(Vector3(site.x,0,site.y))
		for i in 14:
			var at := Vector2(patch.x+rng.randfn(0,1.13),patch.z+rng.randfn(0,.86))
			var species := (6 if i < 2 else 9) + rng.randi_range(0,2)
			var size := rng.randf_range(1.75,3.5) if i < 2 else rng.randf_range(1.4,2.77)
			var vertical := 1.0
			if i >= 9:
				# A few rounded stones breach the fine alluvium against each
				# large bone; most of each boulder remains embedded at the bank.
				species = rng.randi_range(0,2)
				size = rng.randf_range(.16,.49)
				vertical = rng.randf_range(.63,.89)
			if species < 3 and at.distance_to(hearth) < 3.7:
				at = hearth + hearth.direction_to(at) * 3.7
			var tr := Transform3D(Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(size,size*vertical,size)),
				Vector3(at.x,Relief.height_at(at)-.055,at.y))
			if species < 3 and size > .37:
				if not stone_shapes.has(species):
					stone_shapes[species] = catalog[species].mesh.create_convex_shape(true,true)
				var collision := CollisionShape3D.new()
				collision.shape = stone_shapes[species]
				collision.transform = tr
				rubble.add_child(collision)
			if not groups.has(species):
				groups[species] = []
			groups[species].append(tr)
	for key: int in groups:
		var field := MultiMesh.new()
		field.transform_format = MultiMesh.TRANSFORM_3D
		field.mesh = catalog[key].mesh
		field.instance_count = groups[key].size()
		for i in field.instance_count:
			field.set_instance_transform(i,groups[key][i])
		var colony := MultiMeshInstance3D.new()
		colony.name = "MarshGrowth"+str(key)
		colony.multimesh = field
		colony.material_override = catalog[key].material
		colony.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key < 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		colony.visibility_range_end = 156
		add_child(colony)


func _sandstone() -> void:
	var tusks := _part(Ribs, self, "WindWhitenedRibs")
	tusks.position = _seat(Vector2(502,353), -.19)
	tusks.rotation.y = -.91
	tusks.scale = Vector3.ONE * 1.91
	_settle(tusks,.89,-.23,tusks)
	_treat_bone(tusks,0.0,1.0)
	_collision(tusks)


func _ice_relic() -> void:
	var face := _part(Skull,self,"GlacialCranium")
	face.position = _seat(Vector2(794,90))
	face.rotation = Vector3(-.48,.38,-.39)
	face.scale = Vector3.ONE*6.6
	_settle(face,.62,-.08,face)
	_treat_bone(face, 1.0, 0.0, -1.0)
	_collision(face)
	var cleft := _part(Skull,self,"ExposedFracture")
	cleft.transform = face.transform
	cleft.position += face.basis.x.normalized()*.34 + Vector3.DOWN*.16
	_treat_bone(cleft, 1.0, 0.0, 1.0)
	for spec: Vector3 in [Vector3(813,98,1.40),Vector3(770,116,1.16),Vector3(800,112,.83)]:
		var sprout := _part(Crystal,self,"MalachiteVein")
		sprout.position = _seat(Vector2(spec.x,spec.y),-.07)
		sprout.rotation.y = spec.x*.14
		sprout.scale = Vector3.ONE*spec.z
		for m in _meshes(sprout):
			var mineral := StandardMaterial3D.new()
			mineral.albedo_color = Color("#328b86")
			mineral.metallic = .31
			mineral.roughness = .34
			mineral.emission_enabled = true
			mineral.emission = Color("#256666")
			mineral.emission_energy_multiplier = .19
			m.material_override = mineral
		_collision(sprout)


## Sample the actual lower envelope rather than using an enclosing box, which
## would leave overhangs floating on an uneven hillside. Burial is in metres.
func _settle(geometry: Node3D, quantile: float, burial: float, move: Node3D) -> void:
	var offsets := PackedFloat32Array()
	for mesh in _meshes(geometry):
		for surface in mesh.mesh.get_surface_count():
			var points: PackedVector3Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			var stride := maxi(1, floori(points.size()/1000.0))
			for i in range(0,points.size(),stride):
				var p: Vector3 = mesh.global_transform * points[i]
				offsets.append(Relief.height_at(Vector2(p.x,p.z))-p.y)
	if not offsets.is_empty():
		offsets.sort()
		move.global_position.y += offsets[roundi((offsets.size()-1)*quantile)] + burial


func _finish_king_bone(part: Node3D) -> void:
	_treat_bone(part,0.,0.,0.,true)
	for mesh in _meshes(part):
		# The skeleton has real collision. Only bone that can overhang the
		# standing player participates in the dotted visibility effect.
		mesh.set_meta("reveal_only_from_below",true)


func _treat_bone(part: Node3D, snow := 0.0, chalk := 0.0, fissure := 0.0,
		shared_fossil := false) -> void:
	for m in _meshes(part):
		if not m.visible:
			continue
		for surface in m.mesh.get_surface_count():
			var source := m.mesh.surface_get_material(surface) as BaseMaterial3D
			var coat := ShaderMaterial.new()
			coat.shader = BoneShader
			coat.set_shader_parameter("weather",WEATHER)
			coat.set_shader_parameter("ivory",Color("#e5dabf") if chalk > .5 else Color("#d9cdb1"))
			var pigment: Texture2D = source.albedo_texture if source else null
			coat.set_shader_parameter("original_amount",1.0 if pigment else 0.0)
			if pigment:
				coat.set_shader_parameter("original_pigment",pigment)
			coat.set_shader_parameter("snow",snow)
			coat.set_shader_parameter("old_chalk",chalk)
			coat.set_shader_parameter("shared_fossil",shared_fossil)
			coat.set_shader_parameter("fissure_side",fissure)
			var p := m.global_position
			coat.set_shader_parameter("burial_level",Relief.height_at(Vector2(p.x,p.z)))
			m.set_surface_override_material(surface,coat)


func _treat_metal(part: Node3D) -> void:
	for m in _meshes(part):
		for surface in m.mesh.get_surface_count():
			var source := m.mesh.surface_get_material(surface) as BaseMaterial3D
			if source == null or "hide" in source.resource_name.to_lower():
				continue
			var iron := "blade" in source.resource_name.to_lower()
			var metal := ShaderMaterial.new()
			metal.shader = MetalShader
			metal.set_shader_parameter("weather",WEATHER)
			metal.set_shader_parameter("iron",1.0 if iron else 0.0)
			metal.set_shader_parameter("alloy",source.albedo_color)
			m.set_surface_override_material(surface,metal)


func _collision(part: Node3D) -> void:
	for m in _meshes(part):
		if m.visible and m.mesh:
			m.create_trimesh_collision()
