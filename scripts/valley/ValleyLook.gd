extends RefCounted

const GROUND := preload("res://scripts/valley/look/ground_material.tres")
const Woodland := preload("res://scripts/valley/look/Woodland.gd")
const GroundCover := preload("res://scripts/valley/look/GroundCover.gd")


static func terrain_material() -> ShaderMaterial:
	var paint := GROUND.duplicate() as ShaderMaterial
	var hearth := preload("res://scripts/valley/look/keep/HearthCourt.gd").HEARTH_PIXEL
	paint.set_shader_parameter("keep_hearth", preload("res://scripts/valley/ValleyLayout.gd").pixels_to_world(hearth))
	return paint


static func light_world(parent: Node3D) -> void:
	var atmosphere := Environment.new()
	atmosphere.background_mode = Environment.BG_COLOR
	atmosphere.background_color = Color("#253042")
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = preload("res://scripts/valley/look/daylight/morning_mist.hdr")
	sky_material.energy_multiplier = .28
	sky_material.filter = true
	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.sky_material = sky_material
	atmosphere.sky = sky
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_sky_contribution = 0.0
	atmosphere.ambient_light_color = Color("#8299b6")
	atmosphere.ambient_light_energy = .53
	atmosphere.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	atmosphere.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	atmosphere.tonemap_exposure = .98
	atmosphere.fog_enabled = true
	atmosphere.fog_light_color = Color("#748496")
	atmosphere.fog_light_energy = .59
	atmosphere.fog_density = .0016
	atmosphere.fog_sky_affect = .0
	atmosphere.fog_aerial_perspective = .0
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		atmosphere.ssao_enabled = true
		atmosphere.ssao_radius = 1.05
		atmosphere.ssao_intensity = 1.23
		atmosphere.ssao_power = 1.16
		atmosphere.ssao_detail = .26
		atmosphere.ssao_light_affect = .10
	var world := WorldEnvironment.new()
	world.name = "ValleyAtmosphere"
	world.environment = atmosphere
	parent.add_child(world)

	# Blue sky fills the shelters. The remaining pale band of evening light
	# reaches the stone caps and one side of each branch from across the valley.
	var sun := DirectionalLight3D.new()
	sun.name = "ValleyMoonlight"
	sun.light_color = Color("#f0dfc1")
	sun.light_energy = 1.62
	sun.rotation_degrees = Vector3(-39.0, 78.0, 0.0)
	sun.shadow_enabled = true
	sun.shadow_bias = .12
	sun.shadow_normal_bias = .48
	sun.shadow_opacity = .94
	sun.shadow_blur = 1.18
	sun.directional_shadow_max_distance = 84.0
	sun.directional_shadow_fade_start = .80
	sun.directional_shadow_split_1 = .31
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	parent.add_child(sun)

	# The open western sky picks out the camera-facing rolls of bark within
	# the key's shadow. Its broad diffuse contribution casts no second shadow.
	var western_sky := DirectionalLight3D.new()
	western_sky.name = "WesternSkyBounce"
	western_sky.light_color = Color("#aac1dd")
	western_sky.light_energy = .44
	western_sky.light_specular = .12
	western_sky.rotation_degrees = Vector3(-25.0, -96.0, 0.0)
	parent.add_child(western_sky)


static func dress_ground(parent: Node3D, relief: Node3D) -> void:
	GroundCover.populate(parent, relief)
	Woodland.new().build(parent)
