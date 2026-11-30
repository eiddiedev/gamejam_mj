extends Node3D

const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const Flame = preload("res://scripts/valley/look/ember_fire.gdshader")
const Survey = preload("res://scripts/valley/look/field/riverbank_surveys.glb")
const HearthCourt = preload("res://scripts/valley/look/keep/HearthCourt.gd")
const FIRE_ENERGY := 5.4

var fires: Array[OmniLight3D] = []
var hearth_ratios := PackedFloat32Array()
var clock := 0.0
var next_sample := 0.0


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

	var flame := ShaderMaterial.new()
	flame.shader = Flame
	var flame_card := QuadMesh.new()
	flame_card.size = Vector2(1.90,2.32)
	flame_card.center_offset = Vector3.UP * flame_card.size.y * .5
	var rng := RandomNumberGenerator.new()
	rng.seed = 31415
	var camps := Layout.camps()
	# Inside the keep the fire is tucked against the tree and broken inner curb.
	var fire_sites := [camps[0]+Vector2(1,-1),camps[1]+Vector2(4,-2),HearthCourt.HEARTH_PIXEL,camps[3]+Vector2(-15,10)]
	for i in fire_sites.size():
		var hearth := Node3D.new()
		hearth.name = "Hearth%d" % (i+1)
		var xz := Layout.pixels_to_world(fire_sites[i])
		hearth.position = Vector3(xz.x,Relief.height_at(xz),xz.y)
		add_child(hearth)

		var logs := _instances(hearth,"CharredSplitWood",log_mesh,bark,6)
		for j in logs.instance_count:
			var r := rng.randf_range(.081,.124)
			var angle := j*2.38
			var axis := Basis(Vector3.UP,angle) * Basis(Vector3.BACK,rng.randf_range(1.37,1.64))
			var scale_factor := Vector3(r,rng.randf_range(.83,1.10),r*.82)
			var p := Vector3(sin(angle)*.14,.12+j*.027,cos(angle)*.13)
			logs.set_instance_transform(j,Transform3D(axis.scaled_local(scale_factor),p))
			logs.set_instance_color(j,Color.WHITE.darkened(rng.randf_range(.09,.47)))

		var embers := _instances(hearth,"GlowingCoals",coal,clinker,14)
		for j in embers.instance_count:
			var r := rng.randf_range(.10,.19)
			var p := Vector3(rng.randf_range(-.32,.32),.08,rng.randf_range(-.3,.30))
			embers.set_instance_transform(j,Transform3D(Basis.from_scale(Vector3(r,.39*r,r*.82)),p))

		var ring := _instances(hearth,"RiverStoneFireRing",shingle,stone,11)
		for j in ring.instance_count:
			var a := TAU*(j+rng.randf_range(-.10,.10))/ring.instance_count
			var radial_distance := rng.randf_range(.62,.72)
			var p := Vector3(cos(a)*radial_distance,0,sin(a)*radial_distance)
			p.y = Relief.height_at(xz+Vector2(p.x,p.z))-hearth.position.y-.035
			var size_m := Vector3(rng.randf_range(.32,.40),rng.randf_range(.14,.26),rng.randf_range(.29,.40))
			var rotation_axis := Basis(Vector3.UP,-a+rng.randf_range(-.25,.25))
			var shape := rotation_axis.scaled_local(size_m/edges.size)
			var contact := edges.get_center()
			contact.y = edges.position.y
			ring.set_instance_transform(j,Transform3D(shape,p-shape*contact))
			ring.set_instance_color(j,Color.WHITE.darkened(rng.randf_range(.08,.30)))

		var tongues := MeshInstance3D.new()
		tongues.name = "Flame"
		tongues.mesh = flame_card
		tongues.material_override = flame
		tongues.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tongues.position.y = .16
		hearth.add_child(tongues)

		var light := OmniLight3D.new()
		light.name = "Firelight"
		light.light_color = Color("#ff974b")
		light.light_energy = FIRE_ENERGY
		light.light_specular = .15
		light.omni_range = 10.5
		light.omni_attenuation = 1.2
		light.distance_fade_enabled = true
		light.distance_fade_begin = 32.0
		light.distance_fade_length = 16.0
		# This fire sits one metre off the curtain. Move the effective light a little
		# toward its open face so the broken wall catches a rim instead of a hotspot.
		light.position = Vector3(-.38,.69,.51) if i == 2 else Vector3.UP*.75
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
			bounce.distance_fade_begin = 32.0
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
			light.light_energy = FIRE_ENERGY * hearth_ratios[i] * (1.0 + .029*sin(clock*6.7+i*2.1) + .018*sin(clock*11.3+i))

func set_fuel(index: int,ratio: float) -> void:
	hearth_ratios[index] = ratio
	var hearth := fires[index].get_parent()
	fires[index].visible = ratio > 0.
	hearth.get_node("Flame").visible = ratio > 0.
	hearth.get_node("GlowingCoals").visible = ratio > 0.
	var bounce := hearth.get_node_or_null("CourtReflectedFirelight") as SpotLight3D
	if bounce:
		bounce.visible = ratio > 0.
		bounce.light_energy = ratio*5.
