extends Node3D

const Figures := preload("res://scripts/model/CombatPuppets.gd")
const Flame := preload("res://scripts/valley/look/ember_fire.gdshader")
const Day := Color("#d3d1b6")
const Moon := Color("#7891be")
const Haze := Color("#8d9c9a")
var valley: Node3D
var field: Node2D
const Impact := preload("res://scripts/model/BattleImpact.gd")
var impact: Impact
var camera: Camera3D
var figures: Node3D
var torch: SpotLight3D
var hearth: OmniLight3D
var effects := ImmediateMesh.new()
var stars := 0.0
var effect_mesh: MeshInstance3D
var traces := StandardMaterial3D.new()
var base_environment: Environment
var primary: DirectionalLight3D
var fill: DirectionalLight3D
var squall: CPUParticles3D
var flake := StandardMaterial3D.new()
var weather_kind := -1
var last_stars := -1.0
var last_daylight_biome := -1
var echo_surfaces: Array[Node] = []
var echo_drawn := false
var last_mist := -1.

func setup(world: Node3D) -> void:
	valley = world
	camera = world.camera
	var scene_light: WorldEnvironment = world.get_node("Daylight/ValleyAtmosphere")
	scene_light.environment = scene_light.environment.duplicate()
	base_environment = scene_light.environment
	primary = world.get_node("Daylight/ValleyMoonlight")
	fill = world.get_node("Daylight/WesternSkyBounce")
	torch = SpotLight3D.new()
	torch.light_color = Color("#ffbc73")
	torch.light_energy = 4.40
	torch.spot_angle = 47.
	torch.spot_angle_attenuation = .73
	torch.spot_range = 5.4
	torch.shadow_enabled = true
	torch.shadow_bias = .13
	add_child(torch)
	torch.hide()
	hearth = OmniLight3D.new()
	hearth.light_color = Color("#ff994c")
	hearth.omni_range = 8.5
	hearth.light_energy = 6.6
	hearth.omni_attenuation = 1.06
	hearth.shadow_enabled = true
	hearth.shadow_bias = .10
	add_child(hearth)
	hearth.hide()
	traces.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	traces.vertex_color_use_as_albedo = true
	traces.cull_mode = BaseMaterial3D.CULL_DISABLED
	traces.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	effect_mesh = MeshInstance3D.new()
	effect_mesh.mesh = effects
	effect_mesh.material_override = traces
	effect_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	effect_mesh.set_meta("occlusion_opaque",true)
	add_child(effect_mesh)
	squall = CPUParticles3D.new()
	squall.name = "Weather above the lanes"
	squall.emitting = false
	squall.amount = 140
	squall.lifetime = 4.
	squall.local_coords = false
	squall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	squall.emission_box_extents = Vector3(13,1,13)
	squall.direction = Vector3(.8,-.4,.15)
	squall.spread = 28.
	squall.scale_amount_min = .44
	squall.scale_amount_max = 1.12
	squall.gravity = Vector3(.19,-.22,.10)
	var flecks := QuadMesh.new()
	flecks.size = Vector2(.067,.05)
	flake.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flake.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flecks.material = flake
	squall.mesh = flecks
	squall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(squall)

func bind(attached: Node2D) -> void:
	if figures:
		figures.hide()
		figures.queue_free()
	if impact:
		impact.hide()
		impact.queue_free()
	if echo_drawn:
		_paint_echo(-1.)
	echo_surfaces.clear()
	field = attached
	if field.manifest.has("echo_origin"):
		var king := valley.find_child("TheBuriedKing",true,false)
		for part_name in ["TripoCrownedCranium","TripoRibCageAndSpine","CervicalShoulderAndHipJoints","TripoForearms"]:
			echo_surfaces.append_array(king.get_node(part_name).find_children("*","MeshInstance3D",true,false))
	figures = Figures.new()
	add_child(figures)
	figures.setup(self,field,false)
	valley.walker.figure.equip_sword(figures)
	impact = Impact.new()
	add_child(impact)
	impact.setup(self,field.combat,field.audio_sys)
	impact.hide()
	figures.hide()

func screen_floor(point: Vector2,height := 0.) -> Vector3:
	if point.distance_squared_to(field.player) < .25:
		return valley.walker.render_feet()+Vector3.UP*height
	return field.floor_at(point,height)

func paint_textured_prop(prop: Node3D) -> void:
	for mesh: MeshInstance3D in prop.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func step(delta: float) -> void:
	if not is_instance_valid(field):
		return
	stars = move_toward(stars,float(field.night),delta/2.8)
	var flash: float = field.weather_left
	var is_night: bool = field.night
	var daylight_biome: int = clampi(valley.nearest,0,3)
	var mist: float = field.mist_strength()*stars
	if stars != last_stars or daylight_biome != last_daylight_biome or mist != last_mist:
		last_stars = stars
		last_daylight_biome = daylight_biome
		last_mist = mist
		var palette: Color = [Color("#dee5a0"),Color("#ffe0a9"),Color("#e6e2af"),Color("#e1edfa")][daylight_biome]
		base_environment.ambient_light_color = Day.lerp(Moon,stars)
		base_environment.ambient_light_energy = lerpf(.73,.29,stars)
		base_environment.fog_light_color = Haze.lerp(Color("#293955"),stars)
		base_environment.fog_density = lerpf(.0014,.0052,stars) + .007*mist
		primary.light_color = palette.lerp(Color("#94b5e2"),stars)
		primary.light_energy = lerpf(1.73,.23,stars)
		fill.light_energy = lerpf(.44,.057,stars)
	hearth.visible = stars>.07 and field.fire_hp>0. and not valley.campaign.next_camp
	if hearth.visible:
		hearth.global_position = field.floor_at(Vector2.ZERO,1.25)
		hearth.light_energy = 5.1*(.20+.80*field.fire_hp/100.)*stars*(1.+.10*sin(field.clock*13.)+.042*sin(field.clock*23.))
	var feet: Vector3 = valley.walker.render_feet()
	var weather: int = field.biome if is_night and (field.biome==3 or field.biome==1 and flash>0.) else -1
	if weather >= 0:
		squall.global_position = feet+Vector3.UP*5.
	if weather != weather_kind:
		weather_kind = weather
		squall.emitting = weather >= 0
		squall.initial_velocity_min = 3.2 if weather==1 else .85
		squall.initial_velocity_max = 6.3 if weather==1 else 2.0
		flake.albedo_color = Color("#c4a47778") if weather==1 else Color("#d0e8fba3")
	torch.visible = is_night and field.lantern_on
	if torch.visible:
		var direction: Vector2 = field.aim
		torch.shadow_enabled = not valley.power_saver
		torch.spot_range = 5.5*field.light_radius_scale()*(1.+.16*field.perks.lamp)
		torch.global_position = feet+Vector3(direction.x*.39,1.26,direction.y*.39)
		if not direction.is_zero_approx():
			torch.look_at(feet+Vector3(direction.x*4.0,.30,direction.y*4.0),Vector3.UP)
	figures.visible = is_night
	valley.walker.figure.global_position = feet
	valley.walker.figure.set_battle_pose(is_night,field.combat,delta)
	valley.occlusion_view.actor = valley.walker.figure
	if is_night:
		impact.show()
		figures.sync(delta)
		impact.step(delta)
		impact.trace_blade(delta,valley.walker.figure.sword,field.combat.watcher.swing > 0.,field.combat.strike_heavy)

	elif impact.visible:
		figures.clear_night_actors()
		impact.clear_night_effects()
		impact.hide()
	if field.echo_age >= 0. or echo_drawn:
		_paint_echo(field.echo_age)
	draw_effects()

func _paint_echo(age: float) -> void:
	echo_drawn = age >= 0.
	var center: Vector3 = field.floor_at(field.echo_center)
	var radius: float = age/field.ECHO_DURATION*field.ECHO_REACH if echo_drawn else -3.
	for mesh in echo_surfaces:
		mesh.set_instance_shader_parameter("bone_echo",Vector3(center.x,center.z,radius))

func draw_effects() -> void:
	if effects.get_surface_count() > 0:
		effects.clear_surfaces()
	var active: Array = field.combat.effects_layer.effects
	if not field.night or (field.echo_age < 0. and active.is_empty() and field.combat.links.is_empty() and field.combat.effects_layer.spirits.is_empty()):
		return
	effects.surface_begin(Mesh.PRIMITIVE_TRIANGLES,traces)
	if field.echo_age >= 0.:
		var fraction: float = field.echo_age/field.ECHO_DURATION
		var radius: float = maxf(.08,fraction*field.ECHO_REACH)
		var color := Color("#cfb98a")
		color.a = .53*(1.-smoothstep(.69,1.,fraction))
		var previous: Vector3 = field.floor_at(field.echo_center + Vector2.RIGHT*radius*field.UNITS,.13)
		for i in range(1,49):
			var offset := Vector2.from_angle(TAU*i/48.)*radius*float(field.UNITS)
			var next: Vector3 = field.floor_at(field.echo_center+offset,.13)
			if i%6 != 0:
				stroke(previous,next,.04,color)
			previous = next
	for entry: Dictionary in active:
		var paint: Color = entry.tint
		paint.a *= clampf(entry.left/entry.duration,0.,1.)*.82
		if entry.has("b"):
			var start := screen_floor(entry.a,.96)
			var finish := screen_floor(entry.b,.76)
			stroke(start,finish,.037,paint)
		else:
			var scale_factor: float = 1.-float(entry.left)/entry.duration
			var radius: float = entry.radius/field.UNITS*lerpf(.61,1.0,scale_factor)
			var center := screen_floor(entry.a,.11)
			for i in 24:
				var a := Vector2.from_angle(i*TAU/24.)*radius
				var b := Vector2.from_angle((i+1)*TAU/24.)*radius
				stroke(center+Vector3(a.x,0,a.y),center+Vector3(b.x,0,b.y),.035,paint)
	for link: Dictionary in field.combat.links:
		stroke(screen_floor(link.from,.70),screen_floor(link.to,.70),.047,Color("#ffc879c9"))
	for spirit: Dictionary in field.combat.effects_layer.spirits:
		stroke(screen_floor(spirit.tail,.52),screen_floor(spirit.at,.64),.063,Color("#ff974fdd"))
	effects.surface_end()

func stroke(a: Vector3,b: Vector3,width: float,color: Color) -> void:
	var line := b-a
	if line.length_squared()<.00001:
		return
	var cross := line.cross(Vector3.UP).normalized()*width
	effects.surface_set_color(color)
	for point in [a+cross,a-cross,b+cross,a-cross,b-cross,b+cross]:
		effects.surface_add_vertex(point)
