extends Node3D

const Figures := preload("res://scripts/model/CombatPuppets.gd")
const Flame := preload("res://scripts/valley/look/ember_fire.gdshader")
const Day := Color("#d3d1b6")
const Moon := Color("#7891be")
const Haze := Color("#8d9c9a")
var valley: Node3D
var field: Node2D
const Impact := preload("res://scripts/model/BattleImpact.gd")
const Orbit := preload("res://scripts/valley/look/VigilOrbit.gd")
const Marks := preload("res://scripts/valley/look/VigilSkillMarks.gd")
var marks: Marks
var orbit: Orbit
var impact: Impact
var camera: Camera3D
var figures: Node3D
var torch: SpotLight3D
var lamp_camp: OmniLight3D
var side_lamps: Array[SpotLight3D] = []
var hearth: OmniLight3D
var effects := ImmediateMesh.new()
var writing_strokes := false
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
var last_terrain := Vector2(-1., -1.)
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
	lamp_camp = OmniLight3D.new()
	lamp_camp.light_color = torch.light_color
	lamp_camp.light_energy = 2.8
	lamp_camp.hide()
	add_child(lamp_camp)
	for i in 3:
		var side := torch.duplicate() as SpotLight3D
		add_child(side)
		side.shadow_enabled = false
		side_lamps.append(side)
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
		impact.clear_impulse()
		impact.hide()
		impact.queue_free()
	if echo_drawn:
		_paint_echo(-1.)
	echo_surfaces.clear()
	field = attached
	if orbit:
		orbit.hide()
		orbit.queue_free()
	orbit = Orbit.new()
	add_child(orbit)
	orbit.setup(self,field)
	if marks:
		marks.hide()
		marks.queue_free()
	marks = Marks.new()
	add_child(marks)
	marks.setup(self,field)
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
	var at_forge := is_instance_valid(valley.campaign.forge)
	if at_forge:
		stars = 1.0
	elif valley.campaign.retreat_left > 0.0:
		stars = 1.0
	elif valley.campaign.dawn_left > 0.0:
		stars = smoothstep(0.0, valley.campaign.DAWN_SECONDS, valley.campaign.dawn_left)
	else:
		stars = move_toward(stars,float(field.night),delta/2.8)
	var flash: float = field.weather_left
	var is_night: bool = field.night
	var night_sky := is_night or at_forge
	var foot: Vector3 = valley.walker.global_position
	var ground := preload("res://scripts/valley/ValleyRelief.gd").surface_weights_at(Vector2(foot.x, foot.z))
	var terrain := Vector2(smoothstep(.08,.9,ground.r), smoothstep(.06,.93,ground.b))
	var mist: float = field.mist_strength()*stars
	if stars != last_stars or not terrain.is_equal_approx(last_terrain) or mist != last_mist:
		last_stars = stars
		last_terrain = terrain
		last_mist = mist
		var palette := Color("#dee5a0").lerp(Color("#ffe0a9"), terrain.x).lerp(Color("#e1edfa"),terrain.y)
		base_environment.ambient_light_color = Day.lerp(Color("#cfd7df"),terrain.y).lerp(Moon,stars)
		base_environment.ambient_light_energy = lerpf(.73,.29,stars)
		base_environment.fog_light_color = Haze.lerp(Color("#bdc9cf"),terrain.y).lerp(Color("#293955"),stars)
		base_environment.fog_density = lerpf(.0014 + terrain.y * .0007,.0052,stars) + .007*mist
		primary.light_color = palette.lerp(Color("#94b5e2"),stars)
		primary.light_energy = lerpf(1.73,.23,stars)
		fill.light_energy = lerpf(.44,.057,stars)
	hearth.visible = stars>.07 and field.fire_hp>0. and not valley.campaign.next_camp
	if hearth.visible:
		hearth.global_position = field.floor_at(Vector2.ZERO,1.25)
		hearth.light_energy = 5.1*(.20+.80*field.fire_hp/100.)*stars*(1.+.10*sin(field.clock*13.)+.042*sin(field.clock*23.))
	var feet: Vector3 = valley.walker.render_feet()
	var weather: int = field.biome if night_sky and (field.biome==3 or field.biome==1 and flash>0.) else -1
	if weather >= 0:
		squall.global_position = feet+Vector3.UP*5.
	if weather != weather_kind:
		weather_kind = weather
		squall.emitting = weather >= 0
		squall.initial_velocity_min = 3.2 if weather==1 else .85
		squall.initial_velocity_max = 6.3 if weather==1 else 2.0
		flake.albedo_color = Color("#c4a47778") if weather==1 else Color("#d0e8fba3")
	var lantern_lit: bool = night_sky and field.lantern_on and field.oil>0.
	var icy: bool = field.skill("lamp_frost") > 0
	var fiery: bool = field.skill("lamp_brand") > 0
	var tint := Color("#e5b3a6") if icy and fiery else (Color("#a5d9dc") if icy else (Color("#ff995b") if fiery else Color("#ffbc73")))
	torch.light_color = tint
	lamp_camp.light_color = tint
	var lantern_rule := OathDatabase.lantern_modifiers(field.run.oaths,field.still)
	lamp_camp.visible = lantern_lit and lantern_rule.radius>=2.
	if lamp_camp.visible:
		lamp_camp.global_position = feet+Vector3.UP*1.2
		lamp_camp.omni_range = field.lamp_reach(lantern_rule.radius)/field.UNITS
		lamp_camp.shadow_enabled = not valley.power_saver
	torch.visible = lantern_lit and not lamp_camp.visible
	if torch.visible:
		var direction: Vector2 = field.aim
		torch.shadow_enabled = not valley.power_saver
		torch.spot_range = field.lamp_reach(lantern_rule.radius)/field.UNITS
		torch.global_position = feet+Vector3(direction.x*.39,1.26,direction.y*.39)
		if not direction.is_zero_approx():
			torch.look_at(feet+Vector3(direction.x*4.0,.30,direction.y*4.0),Vector3.UP)
	var fans: Array = field.lamp_fans()
	for i in side_lamps.size():
		var light := side_lamps[i]
		light.visible = torch.visible and fans.size()>i+1
		if light.visible:
			var direction: Vector2 = field.aim.rotated(fans[i+1])
			light.global_position = feet+Vector3.UP*1.2
			light.spot_range = torch.spot_range
			light.light_energy = 2.8
			light.light_color = tint
			light.look_at(feet+Vector3(direction.x*3.8,.2,direction.y*3.8),Vector3.UP)
	figures.visible = is_night
	valley.walker.figure.global_position = feet
	valley.walker.figure.work_time = valley.campaign.work_elapsed if valley.campaign.work_site >= 0 else -1.0
	valley.walker.figure.set_battle_pose(is_night,field.combat)
	valley.walker.present_facing()
	valley.walker.figure.present_pose(delta)
	if is_night: valley.walker.figure.sword.scale.y = 1.46 if field.skill("blade")>0 else 1.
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
	draw_effects(delta)

func strike_jaw() -> void:
	var center: Vector3 = field.floor_at(field.echo_center)
	preload("res://scripts/valley/look/RelicFire.gd").bone_dust(self,center)
	impact.kick_on_kill(Vector2(.32,.95),12.)

func _paint_echo(age: float) -> void:
	echo_drawn = age >= 0.
	var center: Vector3 = field.floor_at(field.echo_center)
	var radius: float = field.echo_fraction(age)*field.ECHO_REACH if echo_drawn else -3.
	for mesh in echo_surfaces:
		mesh.set_instance_shader_parameter("bone_echo",Vector3(center.x,center.z,radius))

func draw_effects(delta: float = 0.0) -> void:
	if effects.get_surface_count() > 0:
		effects.clear_surfaces()
	var active: Array = field.combat.effects_layer.effects
	var lift := marks.place_emitter()
	if not field.night:
		orbit.clear_transients()
		return
	var original: bool = Engine.get_meta("vigil_original_feedback", false)
	if original:
		orbit.clear_transients()
	if (field.bone_drops.is_empty() and field.skill("spark") == 0 and field.combat.enemies.is_empty() and not orbit.rings[0].visible and orbit.loose_strokes.is_empty() and field.ring_count()==0 and not field.combat.blade_is_released() and field.echo_age < 0. and active.is_empty() and field.combat.links.is_empty() and field.combat.effects_layer.spirits.is_empty()):
		return
	writing_strokes = false
	marks.draw(lift)
	if not original:
		orbit.draw(delta)
	for i in (field.ring_count() if original else 0):
		var tip: Vector2 = field.ring_tip(i,field.night_age)
		var center := screen_floor(tip,.68)
		for k in 16:
			var a := Vector2.from_angle(k*TAU/16.)*.33
			var b := Vector2.from_angle((k+1)*TAU/16.)*.33
			stroke(center+Vector3(a.x,a.y*.6,a.y),center+Vector3(b.x,b.y*.6,b.y),.045,Color("#ffcc77"))
		stroke(screen_floor(field.ring_tip(i,field.night_age-.17),.66),center,.06,Color("#d6924b95"))
	if original and field.skill("blade")>0 and field.combat.blade_is_released():
		var heavy: bool = field.combat.strike_heavy
		var arc := acos((-.12 if heavy else .24)-(.48 if field.skill("blade")>=2 else 0.))
		var dir: Vector2 = field.combat.strike_facing*(132. if heavy else 102.)*1.46
		for i in 18:
			var p: Vector2 = field.player+dir.rotated(lerpf(-arc,arc,i/18.))
			var q: Vector2 = field.player+dir.rotated(lerpf(-arc,arc,(i+1)/18.))
			stroke(screen_floor(p,.75),screen_floor(q,.75),.026,Color("#f6d39796"))
	if field.echo_age >= 0.:
		var fraction: float = field.echo_fraction(field.echo_age)
		var radius: float = maxf(.08,fraction*field.ECHO_REACH)
		var color := Color("#cfb98a")
		color.a = .53*(1.-smoothstep(.69,1.,fraction))
		var previous: Vector3 = field.floor_at(field.echo_center + Vector2.RIGHT*radius*field.UNITS,.13)
		for i in range(1,49):
			var offset := Vector2.from_angle(TAU*i/48.)*radius*float(field.UNITS)
			var next: Vector3 = field.floor_at(field.echo_center+offset,.13)
			if i%6 != 0:
				stroke(previous,next,.12*(1.-.58*fraction),color)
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
	if writing_strokes: effects.surface_end()

func stroke(a: Vector3,b: Vector3,width: float,color: Color) -> void:
	var line := b-a
	if line.length_squared()<.00001:
		return
	if not writing_strokes:
		effects.surface_begin(Mesh.PRIMITIVE_TRIANGLES,traces)
		writing_strokes = true
	var cross := line.cross(Vector3.UP).normalized()*width
	effects.surface_set_color(color)
	for point in [a+cross,a-cross,b+cross,a-cross,b-cross,b+cross]:
		effects.surface_add_vertex(point)
