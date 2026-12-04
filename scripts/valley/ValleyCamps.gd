extends Node3D

const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const Fire := preload("res://scripts/valley/look/RelicFire.gd")
const Survey = preload("res://scripts/valley/look/field/riverbank_surveys.glb")
const Sites := preload("res://scripts/valley/ValleyVigilSites.gd")
const BUILT_IN_SITES := [0, 3, 5, 7]
const LABEL_FONT: Font = preload("res://heading.tres")
const FIRE_ENERGY := 5.4
const HEARTH_SPECS := [
	{"title":"锈剑营火","tier":"主线烽台","boss":false,"plinth_r":2.12,"pillar_h":2.65,"flame":Vector2(2.75,3.35)},
	{"title":"风口驿营","tier":"★ 境域主烽台","boss":true,"plinth_r":2.58,"pillar_h":3.20,"flame":Vector2(3.30,4.05)},
	{"title":"水门营火","tier":"★ 境域主烽台","boss":true,"plinth_r":2.52,"pillar_h":3.15,"flame":Vector2(3.25,3.95)},
	{"title":"北墙烽台","tier":"★ 终局主烽台","boss":true,"plinth_r":2.75,"pillar_h":3.45,"flame":Vector2(3.55,4.35)}
]

var fires: Array[OmniLight3D] = []
var hearth_ratios := PackedFloat32Array()
var shrine_lit_groups: Array[Array] = []
var clock := 0.0
var next_sample := 0.0


static func pennant_material(tint: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/valley/look/camp_pennant.gdshader")
	material.set_shader_parameter("cloth_color", tint)
	return material

static func attach_pennant(post: Node3D, height: float, large: bool, material: ShaderMaterial) -> void:
	var cloth := QuadMesh.new()
	cloth.size = Vector2(1.12, .72) if large else Vector2(.90, .59)
	cloth.subdivide_width = 14
	cloth.subdivide_depth = 5
	var flag := MeshInstance3D.new()
	flag.mesh = cloth
	flag.material_override = material
	flag.extra_cull_margin = .30
	flag.rotation.y = .24 - post.rotation.y
	flag.position = flag.basis.x * (.045 + cloth.size.x * .5) + Vector3.UP * (height - .12 - cloth.size.y * .5)
	post.add_child(flag)

static func attach_post_fire(post: Node3D, height: float, large: bool, iron: Material, flame: ShaderMaterial, tint: Color) -> OmniLight3D:
	var rim := .24 if large else .20
	var bowl := CylinderMesh.new()
	bowl.top_radius = rim
	bowl.bottom_radius = rim * .46
	bowl.height = rim * .72
	bowl.radial_segments = 10
	var cup := MeshInstance3D.new()
	cup.mesh = bowl
	cup.material_override = iron
	cup.position.y = height + bowl.height * .5
	post.add_child(cup)
	var light := Fire.fixture_light(post, Vector3.UP * (height + bowl.height + .14), tint, height + 1.0, 1.45)
	Fire.attach_flame(light, Vector3.DOWN * .14, Vector2(rim * 3.0, rim * 3.1), flame)
	return light

func _ready() -> void:
	name = "CampHearths"
	var bark := StandardMaterial3D.new()
	bark.albedo_texture = preload("res://scripts/valley/look/keep/jolcham_oak_bark_01_color.jpg")
	bark.albedo_color = Color("#817266")
	bark.roughness = .95
	bark.vertex_color_use_as_albedo = true
	var log_mesh := CylinderMesh.new()
	log_mesh.radial_segments = 12
	log_mesh.rings = 1
	log_mesh.top_radius = .86
	log_mesh.bottom_radius = 1.0
	log_mesh.height = 1.0

	var clinker := StandardMaterial3D.new()
	clinker.albedo_color = Color("#573527")
	clinker.emission_enabled = true
	clinker.emission = Color("#ff6328")
	clinker.emission_energy_multiplier = 1.7
	var coal := SphereMesh.new()
	coal.radial_segments = 8
	coal.rings = 3
	coal.radius = .5
	coal.height = 1.0

	var survey := Survey.instantiate()
	var shingle: Mesh = (survey.find_child("Shale1",true,false) as MeshInstance3D).mesh
	survey.free()
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = preload("res://scripts/valley/look/field/shale_color.jpg")
	stone.albedo_color = Color("#b4aca3")
	stone.normal_enabled = true
	stone.normal_texture = preload("res://scripts/valley/look/field/shale_normal.jpg")
	stone.normal_scale = .65
	stone.vertex_color_use_as_albedo = true
	stone.roughness = .86
	var edges := shingle.get_aabb()

	var flame := Fire.flame_material()
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#34393c")
	iron_mat.metallic = 0.52
	iron_mat.roughness = 0.56
	var rng := RandomNumberGenerator.new()
	rng.seed = 31415
	shrine_lit_groups.clear()
	for i in BUILT_IN_SITES.size():
		var site: Dictionary = Sites.CAMPS[BUILT_IN_SITES[i]]
		var spec: Dictionary = HEARTH_SPECS[i]
		var is_boss: bool = bool(spec.boss)
		var plinth_r: float = float(spec.plinth_r)
		var pillar_h: float = float(spec.pillar_h)
		var flame_sz: Vector2 = spec.flame
		var lit_group: Array[Node3D] = []

		var hearth := Node3D.new()
		hearth.name = "Hearth%d" % (i+1)
		var xz := Layout.pixels_to_world(site.fire)
		hearth.position = Vector3(xz.x,Relief.height_at(xz),xz.y)
		add_child(hearth)

		# Stepped octagonal masonry beacon altar (pure visual, open center sky!)
		var plinth := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = plinth_r
		pm.bottom_radius = plinth_r + 0.25
		pm.height = 0.16
		pm.radial_segments = 8
		plinth.mesh = pm
		plinth.material_override = stone
		plinth.position.y = 0.03
		hearth.add_child(plinth)

		var logs := _instances(hearth,"CharredSplitWood",log_mesh,bark,10)
		for j in logs.instance_count:
			var r := rng.randf_range(.11,.16)
			var angle := j*2.15
			var axis := Basis(Vector3.UP,angle) * Basis(Vector3.BACK,rng.randf_range(1.32,1.62))
			var scale_factor := Vector3(r,rng.randf_range(1.15,1.52),r*.84)
			var p := Vector3(sin(angle)*.26,.16+j*.025,cos(angle)*.24)
			logs.set_instance_transform(j,Transform3D(axis.scaled_local(scale_factor),p))
			logs.set_instance_color(j,Color.WHITE.darkened(rng.randf_range(.09,.45)))

		var embers := _instances(hearth,"GlowingCoals",coal,clinker,22)
		for j in embers.instance_count:
			var r := rng.randf_range(.14,.26)
			var p := Vector3(rng.randf_range(-.58,.58),.11,rng.randf_range(-.56,.56))
			embers.set_instance_transform(j,Transform3D(Basis.from_scale(Vector3(r,.42*r,r*.85)),p))

		var ring := _instances(hearth,"RiverStoneFireRing",shingle,stone,15)
		for j in ring.instance_count:
			var a := TAU*(j+rng.randf_range(-.08,.08))/ring.instance_count
			var radial_distance := rng.randf_range(1.02,1.18) if is_boss else rng.randf_range(.88,1.02)
			var p := Vector3(cos(a)*radial_distance,0,sin(a)*radial_distance)
			p.y = Relief.height_at(xz+Vector2(p.x,p.z))-hearth.position.y-.02
			var size_m := Vector3(rng.randf_range(.46,.56),rng.randf_range(.22,.34),rng.randf_range(.42,.54))
			var rotation_axis := Basis(Vector3.UP,-a+rng.randf_range(-.20,.20))
			var shape := rotation_axis.scaled_local(size_m/edges.size)
			var contact := edges.get_center()
			contact.y = edges.position.y
			ring.set_instance_transform(j,Transform3D(shape,p-shape*contact))
			ring.set_instance_color(j,Color.WHITE.darkened(rng.randf_range(.06,.26)))

		# Forged iron fire-basket cradling the hearth
		var basket := MeshInstance3D.new()
		var bm := TorusMesh.new()
		bm.inner_radius = 0.86 if is_boss else 0.72
		bm.outer_radius = 1.08 if is_boss else 0.92
		bm.rings = 16
		bm.ring_segments = 8
		basket.mesh = bm
		basket.material_override = iron_mat
		basket.position.y = 0.34
		hearth.add_child(basket)

		var rune_col := Color("#ffd070") if is_boss else Color("#f5b96a")
		var gold_emit := StandardMaterial3D.new()
		gold_emit.albedo_color = rune_col
		gold_emit.emission_enabled = true
		gold_emit.emission = rune_col
		gold_emit.emission_energy_multiplier = 2.05 if is_boss else 1.65
		var banner_mat := pennant_material(Color("#8a2f2a") if is_boss else Color("#274954"))

		# Glowing inlaid oath-rune floor ring(s)
		var rune1 := MeshInstance3D.new()
		var tm1 := TorusMesh.new()
		tm1.inner_radius = plinth_r - 0.34
		tm1.outer_radius = plinth_r - 0.22
		tm1.rings = 32
		tm1.ring_segments = 8
		rune1.mesh = tm1
		rune1.material_override = gold_emit
		rune1.position.y = 0.12
		hearth.add_child(rune1)
		lit_group.append(rune1)
		if is_boss:
			var rune2 := MeshInstance3D.new()
			var tm2 := TorusMesh.new()
			tm2.inner_radius = plinth_r + 0.18
			tm2.outer_radius = plinth_r + 0.30
			tm2.rings = 32
			tm2.ring_segments = 8
			rune2.mesh = tm2
			rune2.material_override = gold_emit
			rune2.position.y = 0.08
			hearth.add_child(rune2)
			lit_group.append(rune2)

		# Perimeter tall wrought-iron Watchman standards + war pennants + top lanterns
		var flags := Sites.flag_posts(site)
		for k in flags.size():
			var offset := flags[k]
			var post := Node3D.new()
			post.name = "CampFlag%d" % (k + 1)
			post.position = Vector3(offset.x, Relief.height_at(xz + offset) - hearth.position.y, offset.y)
			post.rotation.y = -offset.angle()
			hearth.add_child(post)
			var pole := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.058
			cm.bottom_radius = 0.090
			cm.height = pillar_h
			cm.radial_segments = 8
			pole.mesh = cm
			pole.material_override = iron_mat
			pole.position.y = pillar_h * 0.5
			post.add_child(pole)
			attach_pennant(post, pillar_h, is_boss, banner_mat)
			lit_group.append(attach_post_fire(post, pillar_h, is_boss, iron_mat, flame, rune_col))

		shrine_lit_groups.append(lit_group)
		Fire.attach_flame(hearth, Vector3.UP * .20, flame_sz, flame)

		var light := OmniLight3D.new()
		light.name = "Firelight"
		light.light_color = Color("#ff974b")
		light.light_energy = FIRE_ENERGY * (1.2 if is_boss else 1.0)
		light.light_specular = .24
		light.omni_range = 17.5 if is_boss else 14.0
		light.omni_attenuation = 1.02
		light.distance_fade_enabled = true
		light.distance_fade_begin = 52.0
		light.distance_fade_length = 16.0
		# This fire sits one metre off the curtain. Move the effective light a little
		# toward its open face so the broken wall catches a rim instead of a hotspot.
		light.position = Vector3(-.38,.95,.51) if i == 2 else Vector3.UP*1.15
		hearth.add_child(light)
		fires.append(light)
		hearth_ratios.append(1.)

		# Light scattered from the keep's inner curb reaches the clearing.
		# A diffuse lobe lets moss, earth and bare stone keep their local colors.
		if i == 2:
			var bounce := SpotLight3D.new()
			bounce.name = "CourtReflectedFirelight"
			bounce.light_color = Color("#e8aa66")
			bounce.light_energy = 5.0
			bounce.light_specular = 0.0
			bounce.spot_range = 9.0
			bounce.spot_attenuation = .94
			bounce.spot_angle = 70.0
			bounce.spot_angle_attenuation = .92
			bounce.distance_fade_enabled = true
			bounce.distance_fade_begin = 52.0
			bounce.distance_fade_length = 13.0
			bounce.position = Vector3(-.12,1.24,.21)
			hearth.add_child(bounce)
			bounce.look_at(bounce.global_position+Vector3(-.58,-.53,.82),Vector3.UP)


func _instances(parent: Node3D, title: String, mesh: Mesh, material: Material, count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.name = title
	instance.multimesh = batch
	instance.material_override = material
	# At this scale the directional sun cannot resolve individual coals or twigs in a shadow map.
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return batch


func _process(delta: float) -> void:
	clock += delta
	if clock < next_sample:
		return
	next_sample = clock + 1.0/12.0
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	for i in fires.size():
		var light := fires[i]
		if camera.global_position.distance_squared_to(light.global_position) < 48.0*48.0:
			light.light_energy = FIRE_ENERGY * (1.2 if HEARTH_SPECS[i].boss else 1.0) * hearth_ratios[i] * (1.0 + .059*sin(clock*5.3+i*2.1) + .025*sin(clock*9.7+i))

func set_fuel(index: int,ratio: float) -> void:
	hearth_ratios[index] = ratio
	var hearth := fires[index].get_parent()
	fires[index].visible = ratio > 0.
	hearth.get_node("Flame").visible = ratio > 0.
	hearth.get_node("GlowingCoals").visible = ratio > 0.
	if index < shrine_lit_groups.size():
		for n: Node3D in shrine_lit_groups[index]:
			if is_instance_valid(n):
				n.visible = ratio > 0.
	var bounce := hearth.get_node_or_null("CourtReflectedFirelight") as SpotLight3D
	if bounce:
		bounce.visible = ratio > 0.
		bounce.light_energy = ratio*5.

func apply_skin(skin_id: String) -> void:
	var skin: Dictionary = preload("res://scripts/valley/VigilSpecialMaterials.gd").skin_data(skin_id)
	for i in fires.size():
		var light := fires[i]
		if is_instance_valid(light):
			light.light_color = skin.light
		var hearth := light.get_parent()
		if not is_instance_valid(hearth):
			continue
		var flame := hearth.get_node_or_null("Flame") as MeshInstance3D
		if flame and flame.material_override is ShaderMaterial:
			var mat := flame.material_override as ShaderMaterial
			mat.set_shader_parameter("flame_outer", skin.flame_outer)
			mat.set_shader_parameter("flame_mid", skin.flame_mid)
			mat.set_shader_parameter("flame_core", skin.flame_core)
			mat.set_shader_parameter("spark_color", skin.spark)
		var bounce := hearth.get_node_or_null("CourtReflectedFirelight") as SpotLight3D
		if bounce:
			bounce.light_color = skin.light
		if i < shrine_lit_groups.size():
			for n: Node3D in shrine_lit_groups[i]:
				if n is Light3D:
					n.light_color = skin.light
				elif n is MeshInstance3D and n.material_override is StandardMaterial3D:
					var sm := n.material_override as StandardMaterial3D
					sm.albedo_color = skin.rune
					sm.emission = skin.rune
