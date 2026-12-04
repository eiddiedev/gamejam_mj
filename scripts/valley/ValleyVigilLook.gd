extends Node3D

const Figures := preload("res://scripts/model/CombatPuppets.gd")
const Look := preload("res://scripts/valley/ValleyLook.gd")
const BuildBudget := preload("res://scripts/valley/VigilBuildBudget.gd")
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
var primary: DirectionalLight3D
var fill: DirectionalLight3D
var squall: CPUParticles3D
var lantern_sparks: CPUParticles3D
var hearth_embers: CPUParticles3D
var weather_kind := -1
var echo_surfaces: Array[Node] = []
var echo_drawn := false

func setup(world: Node3D) -> void:
	valley = world
	camera = world.camera
	primary = world.field_look.key
	fill = world.field_look.bounce
	torch = SpotLight3D.new()
	torch.light_color = Color("#ffbc73")
	torch.light_energy = 5.4
	torch.spot_attenuation = 1.15
	torch.light_specular = .78
	torch.spot_angle = 47.
	torch.spot_angle_attenuation = .91
	torch.spot_range = 5.4
	torch.shadow_caster_mask &= ~preload("res://scripts/valley/ValleyVigilField.gd").RAIL_RENDER_LAYER
	torch.shadow_enabled = true
	torch.shadow_bias = .12
	torch.shadow_blur = 1.28
	add_child(torch)
	torch.hide()
	lamp_camp = OmniLight3D.new()
	lamp_camp.shadow_caster_mask = torch.shadow_caster_mask
	lamp_camp.light_color = torch.light_color
	lamp_camp.omni_attenuation = 1.23
	lamp_camp.light_specular = .76
	lamp_camp.hide()
	add_child(lamp_camp)
	for i in 3:
		var side := torch.duplicate() as SpotLight3D
		add_child(side)
		side.shadow_enabled = false
		side_lamps.append(side)
	hearth = OmniLight3D.new()
	hearth.light_color = Color("#ff9b53")
	hearth.omni_range = 9.6
	hearth.light_energy = 6.6
	hearth.omni_attenuation = 1.28
	hearth.shadow_blur = 1.38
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
	squall = Look.flecks("LaneWeather", 140, 4., Vector2(.09,.085))
	squall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	squall.emission_box_extents = Vector3(13,1,13)
	add_child(squall)
	hearth_embers = Look.flecks("HearthEmbers", 24, 2.3, Vector2(.066,.096))
	hearth_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	hearth_embers.emission_sphere_radius = .32
	hearth_embers.spread = 19.
	hearth_embers.direction = Vector3.UP
	hearth_embers.initial_velocity_min = .65
	hearth_embers.initial_velocity_max = 1.45
	hearth_embers.gravity = Vector3(.18,.22,-.08)
	hearth_embers.color = Color(2.2,.77,.22,.92)
	add_child(hearth_embers)
	lantern_sparks = Look.flecks("LanternSparks", 7, .95, Vector2(.038,.058))
	lantern_sparks.direction = Vector3.UP
	lantern_sparks.spread = 24.
	lantern_sparks.initial_velocity_min = .34
	lantern_sparks.initial_velocity_max = .68
	lantern_sparks.gravity = Vector3(.10,.12,0.)
	add_child(lantern_sparks)

# Must stay synchronous when budget is null; live site switches rely on it.
func bind(attached: Node2D, budget: BuildBudget = null) -> void:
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
	if budget: await budget.checkpoint()
	if field.manifest.has("echo_origin"):
		var king := valley.find_child("TheBuriedKing",true,false)
		for part_name in ["TripoCrownedCranium","TripoRibCageAndSpine","CervicalShoulderAndHipJoints","TripoForearms"]:
			echo_surfaces.append_array(king.get_node(part_name).find_children("*","MeshInstance3D",true,false))
	figures = Figures.new()
	add_child(figures)
	figures.prepare_blocker_faces = valley.occlusion_view.picker.prepare_faces
	figures.setup(self,field)
	if budget: await budget.checkpoint()
	impact = Impact.new()
	add_child(impact)
	impact.setup(self,field.combat,field.audio_sys)
	field.blade_wave_impact.connect(impact.blade_wave_touch)
	field.weapon_impact.connect(impact.weapon_touch)
	field.element_fracture.connect(impact.fracture_touch)
	valley.occlusion_view.picker.triangles_for(impact.fragments[0].body.mesh)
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
	var flash: float = field.hazards.weather_left
	var is_night: bool = field.night
	var biome: int = field.biome if is_night else valley.nearest
	var night_sky := is_night or at_forge
	var mist: float = field.mist_strength()*stars
	var feet: Vector3 = valley.walker.render_feet()
	valley.field_look.update_field(feet, biome, stars, mist, delta)
	var detailed: bool = valley.field_look.detailed
	var flicker: float = 1. + .075*sin(field.clock*7.7) + .035*sin(field.clock*16.9)
	hearth.visible = stars>.07 and field.fire_hp>0. and not valley.campaign.next_camp
	hearth_embers.visible = hearth.visible and detailed
	hearth_embers.emitting = hearth_embers.visible
	if hearth.visible:
		hearth.global_position = field.floor_at(Vector2.ZERO,1.25)
		hearth.shadow_enabled = detailed
		hearth.light_energy = 6.8*(.20+.80*field.fire_hp/100.)*stars*flicker
		hearth_embers.global_position = hearth.global_position + Vector3.UP*.28
	var weather: int = field.biome if night_sky and (field.biome==3 or field.biome==1 and flash>0.) else -1
	if weather >= 0:
		squall.global_position = feet + Vector3.UP * (2.4 if weather==1 else 5.)
	var count := 140 if detailed else 48
	if weather != weather_kind or squall.amount != count:
		weather_kind = weather
		squall.amount = count
		squall.visible = weather >= 0
		squall.emitting = squall.visible
		var sand := weather == 1
		squall.direction = Vector3(.94,-.10,.25) if sand else Vector3(.32,-1.,.18)
		squall.spread = 16. if sand else 36.
		squall.gravity = Vector3(.36,-.13,.08) if sand else Vector3(.09,-.31,.05)
		squall.initial_velocity_min = 2.8 if sand else .68
		squall.initial_velocity_max = 5.4 if sand else 1.6
		squall.color = Color("#cba87d80") if sand else Color("#cfdef2c2")
		var quad := squall.mesh as QuadMesh
		quad.size = Vector2(.19,.052) if sand else Vector2(.095,.085)
	var lantern_lit: bool = night_sky and field.lantern_on and field.oil>0.
	var icy: bool = field.skill("lamp") >= 4
	var fiery: bool = field.skill("lamp") >= 5
	var tint := Color("#aba8ed") if icy and fiery else (Color("#9dccf1") if icy else Color("#ffbc73"))
	var lamp_pulse: float = 1. + .036*sin(field.clock*8.1) + .019*sin(field.clock*15.7)
	torch.light_energy = 5.4*lamp_pulse
	lamp_camp.light_energy = 3.7*lamp_pulse
	lantern_sparks.visible = lantern_lit and detailed
	lantern_sparks.emitting = lantern_sparks.visible
	if lantern_sparks.visible:
		lantern_sparks.global_position = feet + Vector3(field.aim.x*.39,1.26,field.aim.y*.39)
		lantern_sparks.color = tint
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
			light.light_energy = 2.8*lamp_pulse
			light.light_color = tint
			light.look_at(feet+Vector3(direction.x*3.8,.2,direction.y*3.8),Vector3.UP)
	figures.visible = is_night
	valley.walker.figure.global_position = feet
	valley.walker.figure.work_time = valley.campaign.active_hammer_time()
	valley.walker.figure.set_battle_pose(is_night,field.combat)
	valley.walker.present_facing()
	valley.walker.figure.present_pose(delta)
	if is_night: valley.walker.figure.sword.scale.y = field.combat.player_sys.sword_length_scale()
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
	marks.place_emitter()
	if not field.night:
		orbit.clear_transients()
		return
	var original: bool = Engine.get_meta("vigil_original_feedback", false)
	if original:
		orbit.clear_transients()
	if (marks.missile_marks.is_empty() and field.primary.waves.is_empty() and not field.arsenal.active() and field.bone_drops.is_empty() and field.skill("spark") == 0 and field.combat.enemies.is_empty() and not orbit.rings[0].visible and orbit.loose_strokes.is_empty() and orbit.imprints.is_empty() and field.ring_count()==0 and not field.combat.blade_is_released() and field.echo_age < 0. and active.is_empty() and field.combat.effects_layer.spirits.is_empty()):
		return
	writing_strokes = false
	marks.draw()
	if field.arsenal.active(): preload("res://scripts/valley/look/VigilArsenalMarks.gd").draw(self)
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
		var arc := acos(field.combat.player_sys.sword_cone(heavy,field.combat.combo))
		var dir: Vector2 = field.combat.strike_facing*field.combat.player_sys.sword_reach(heavy,field.combat.combo)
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
		match entry.get("element",&""):
			&"shatter":
				marks.elements.draw_shatter(self,entry)
				continue
			&"transfer":
				marks.elements.draw_transfer(self,entry)
				continue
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
	for spirit: Dictionary in field.combat.effects_layer.spirits:
		stroke(screen_floor(spirit.tail,.52),screen_floor(spirit.at,.64),.063,Color("#ff974fdd"))
	marks.elements.finish_frame()
	if writing_strokes: effects.surface_end()

func effect_triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	if not writing_strokes:
		effects.surface_begin(Mesh.PRIMITIVE_TRIANGLES,traces)
		writing_strokes = true
	effects.surface_set_color(color)
	effects.surface_add_vertex(a)
	effects.surface_add_vertex(b)
	effects.surface_add_vertex(c)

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
