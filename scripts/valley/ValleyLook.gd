extends RefCounted

# The baked rig supplies the neutral atlas and packed rear cameras. Install the
# field grade on its own Environment after those cameras have taken their copies.
const VALLEY_SUN := Color("#dee5a0")
const SAND_SUN := Color("#ffe0a9")
const SNOW_SUN := Color("#d3e6fa")
const MOON_KEYS := [Color("#9dbbe8"), Color("#b3bbdc"), Color("#93bfdb"), Color("#b6d2f6")]
const DAY_FILL := Color("#aac1dd")
const NIGHT_FILL := Color("#9cb1d7")
var environment: Environment
var rear: Environment
var key: DirectionalLight3D
var bounce: DirectionalLight3D
var ink: ShaderMaterial
var motes: CPUParticles3D
var moon_key: Color = MOON_KEYS[0]
var last_terrain := Vector2.INF
var last_air := Vector2.INF
var detailed := false


func setup(daylight: Node3D, plate: Environment, illustration: ShaderMaterial, saver: bool) -> void:
	var world: WorldEnvironment = daylight.get_node("ValleyAtmosphere")
	environment = world.environment.duplicate()
	world.environment = environment
	rear = plate
	ink = illustration
	key = daylight.get_node("ValleyMoonlight")
	bounce = daylight.get_node("WesternSkyBounce")
	# At full zoom-out, level ground at the top of the field view is about
	# 55 m from the camera. Leave room for slopes in the same shadow map.
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 64.0
	key.shadow_blur = 1.42
	key.shadow_normal_bias = .44
	bounce.light_specular = .20
	bounce.rotation_degrees = Vector3(-29., -81., 0.)
	for env: Environment in [environment, rear]:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.fog_height = 3.1 # River datum, in world metres.
		env.fog_sun_scatter = .07
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	if forward:
		environment.tonemap_mode = Environment.TONE_MAPPER_AGX
		environment.adjustment_enabled = true
		environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		environment.glow_hdr_threshold = 1.08
		environment.glow_hdr_scale = 1.35
		environment.set_glow_level(0, .12)
		environment.set_glow_level(1, .52)
		environment.set_glow_level(2, .30)
		environment.set_glow_level(3, .12)
	motes = flecks("ValleyMotes", 66, 5.5, Vector2(.083, .083))
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(11, 1.7, 9)
	motes.direction = Vector3(.65, .38, -.12)
	motes.spread = 46.
	motes.initial_velocity_min = .12
	motes.initial_velocity_max = .44
	motes.gravity = Vector3(.016, .026, -.013)
	daylight.add_child(motes)
	set_quality(saver)
	update_field(Vector3.ZERO, 0, 0., 0., 0.)


func set_quality(saver: bool) -> void:
	detailed = not saver and RenderingServer.get_current_rendering_method() == "forward_plus"
	environment.glow_enabled = detailed
	environment.ssao_enabled = detailed
	rear.ssao_enabled = detailed
	motes.visible = detailed
	motes.emitting = detailed


func update_field(feet: Vector3, biome: int, night: float, mist: float, delta: float) -> void:
	preload("res://scripts/valley/look/VigilMark.gd").set_field_lighting(feet, night, mist)
	motes.global_position = feet + Vector3.UP * 1.9
	var ground := preload("res://scripts/valley/ValleyRelief.gd").surface_weights_at(Vector2(feet.x, feet.z))
	var terrain := Vector2(smoothstep(.08, .9, ground.r), smoothstep(.06, .93, ground.b))
	var moonlight: Color = MOON_KEYS[clampi(biome, 0, MOON_KEYS.size() - 1)]
	var air := Vector2(night, mist)
	if last_air == air and last_terrain == terrain and moon_key == moonlight:
		return
	last_air = air
	last_terrain = terrain
	var blend := 1. - exp(-2.6 * delta)
	moon_key = moonlight if moon_key.is_equal_approx(moonlight) else moon_key.lerp(moonlight, blend)
	var daylight := VALLEY_SUN.lerp(SAND_SUN, terrain.x).lerp(SNOW_SUN, terrain.y)
	key.light_color = daylight.lerp(moon_key, night)
	key.light_energy = lerpf(1.84, .42, night)
	# The moon sits across the river from the fixed walking camera. Wave
	# crests tilt into its reflection while the calm troughs stay blue.
	key.rotation_degrees = Vector3(-38., 76., 0.).lerp(Vector3(-39., 129., 0.), night)
	key.shadow_opacity = lerpf(.91, .77, night)
	bounce.light_color = DAY_FILL.lerp(NIGHT_FILL, night)
	bounce.light_energy = lerpf(.44, .14, night)
	var haze := Color("#8d9c9a").lerp(Color("#bdc9cf"), terrain.y)
	for env: Environment in [environment, rear]:
		env.ambient_light_color = Color("#a8b5c0").lerp(Color("#728db8"), night)
		env.ambient_light_energy = lerpf(.66, .39, night)
		env.ambient_light_sky_contribution = lerpf(.48, .20, night)
		env.background_energy_multiplier = lerpf(.94, .32, night)
		env.fog_light_color = haze.lerp(Color("#40577b"), night)
		env.fog_light_energy = lerpf(.62, .39, night)
		env.fog_density = lerpf(.0014 + .0007 * terrain.y, .0036, night) + .006 * mist
		env.fog_height_density = lerpf(.016, .031, night)
	environment.adjustment_saturation = lerpf(1.15, .97, night)
	environment.adjustment_contrast = lerpf(1.035, 1.045, night)
	environment.tonemap_exposure = lerpf(1.14, 1.02, night)
	environment.glow_intensity = lerpf(.16, .29, night)
	ink.set_shader_parameter("night_amount", night)
	motes.color = Color("#ffe0a552").lerp(Color("#c9edbca4"), night)


# A feathered sprite and lifetime fade keep tiny particles readable at
# orthographic zooms. The illustration layer is excluded from all captures.
static func flecks(label: String, count: int, life: float, size: Vector2) -> CPUParticles3D:
	var radial := GradientTexture2D.new()
	radial.width = 32
	radial.height = 32
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(.5, .5)
	radial.fill_to = Vector2(1., .5)
	radial.gradient = Gradient.new()
	radial.gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0)])
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = radial
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = material
	var emitter := CPUParticles3D.new()
	emitter.name = label
	emitter.emitting = false
	emitter.amount = count
	emitter.lifetime = life
	emitter.local_coords = false
	emitter.layers = preload("res://scripts/valley/ValleyOcclusion.gd").PAPER_LAYER
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.mesh = quad
	emitter.scale_amount_min = .55
	emitter.scale_amount_max = 1.2
	emitter.color_ramp = Gradient.new()
	emitter.color_ramp.offsets = PackedFloat32Array([0., .14, .65, 1.])
	emitter.color_ramp.colors = PackedColorArray([Color(1,1,1,0), Color.WHITE, Color.WHITE, Color(1,1,1,0)])
	return emitter


static func terrain_material() -> ShaderMaterial:
	var paint := load("res://scripts/valley/look/ground_material.tres").duplicate() as ShaderMaterial
	var hearth: Vector2 = load("res://scripts/valley/look/keep/HearthCourt.gd").HEARTH_PIXEL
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
	load("res://scripts/valley/look/GroundCover.gd").populate(parent, relief)
	load("res://scripts/valley/look/Woodland.gd").new().build(parent)
