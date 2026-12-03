extends Node3D
## Shoulder-mounted fire hawks and batched, actor-relative strokes for status effects.
const Hawk := preload("res://scripts/valley/look/EmberHawk.gd")
const Arms := preload("res://scripts/valley/VigilPrimaryArms.gd")
var elements := preload("res://scripts/valley/look/VigilElementMarks.gd").new()
var emitter: Hawk
var flints: Array[Hawk] = []
var blade_surface := ImmediateMesh.new()
var blade_view := MeshInstance3D.new()
var blade_material := ShaderMaterial.new()
var missile_marks: Array[Dictionary] = []
var field: Node2D
var look: Node3D

func setup(renderer: Node3D, level: Node2D) -> void:
	blade_material.shader = preload("res://scripts/valley/look/vigil_crescent.gdshader")
	blade_view.mesh = blade_surface
	blade_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blade_view)
	add_child(elements)
	elements.setup()
	look = renderer
	field = level
	field.missile_contact.connect(mark_missile_hit)
	var parts := Hawk.build_parts()
	for i in Arms.FLINT_OFFSETS.size():
		var hawk := Hawk.new()
		hawk.assemble(parts)
		hawk.hide()
		add_child(hawk)
		flints.append(hawk)
	emitter = flints[0]

func place_emitter() -> void:
	elements.begin_frame(field.night_age)
	if not field.night or field.ended:
		missile_marks.clear()
	else:
		while not missile_marks.is_empty():
			var elapsed: float = field.night_age - missile_marks.front().time
			if elapsed >= 0. and elapsed <= .34: break
			missile_marks.pop_front()
	if blade_surface.get_surface_count()>0: blade_surface.clear_surfaces()
	var count: int = field.primary.spark_count() if field.night and not field.ended else 0
	for i in flints.size():
		var hawk := flints[i]
		hawk.visible = i < count
		if not hawk.visible: continue
		var phase: float = field.clock*5.4+i*1.8
		var lift := 1.33+.052*sin(phase)+(.14 if i>=2 else 0.)
		var point: Vector2 = field.primary.mount(i)
		hawk.position = look.screen_floor(point,lift)
		hawk.position.y = field.stage.walker.render_feet().y+lift
		var heat := 0.
		for charge in field.primary.charges:
			if charge.stone==i and is_instance_valid(charge.target):
				heat = clampf(1.-float(charge.left)/Arms.SPARK_WINDUP,0.,1.)
				break
		hawk.rotation = Vector3(.045*sin(phase),PI*.5-field.primary.hawk_angle(i),.07*cos(phase)+field.primary.hawk_bank(i))
		hawk.pose(phase,heat)

func draw_blade_front(wave: Dictionary) -> void:
	var subdivisions := 12 if look.valley.power_saver else 22
	var dir := Vector2(wave.dir)
	var axis := Vector3(dir.x,0.,dir.y)
	var age := float(wave.age)
	var fade := (1.-smoothstep(.7,1.,age))*.95
	blade_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,blade_material)
	var previous := Vector3.ZERO
	var back := Vector3.ZERO
	for i in range(subdivisions+1):
		var side := float(i)*2./subdivisions-1.
		var bulge := maxf(0.,1.-side*side)
		var pos := preload("res://scripts/valley/VigilPrimaryArms.gd").front(wave,age,side)
		var edge: Vector3 = look.screen_floor(pos,.51+.35*bulge)
		var breadth := 1.84 if wave.terminal else .98 if wave.heavy else .72
		var inner := edge - axis * (.035 + bulge * breadth) + Vector3.UP * (.14 * bulge)
		blade_surface.surface_set_color(Color(1.,age,0.,fade))
		blade_surface.surface_set_uv(Vector2((side+1.)*.5,0.))
		blade_surface.surface_add_vertex(edge)
		blade_surface.surface_set_uv(Vector2((side+1.)*.5,1.))
		blade_surface.surface_add_vertex(inner)
		if i>0:
			look.stroke(previous,edge,.025+bulge*(.085 if wave.terminal else .04),Color("#e6f4ff",fade))
			if i%3==0 and age > .08:
				var drift := .5 + .5 * sin(i * 7.3 + age * 6.)
				var fleck := inner - axis * (.14 + age * .55 + drift * .28)
				var torn := (inner - back) * .32
				look.effect_triangle(fleck-torn,fleck+torn,fleck-axis*(.16+.48*bulge),Color("#aac9ff",fade*(.38+.38*drift)))
		previous = edge
		back = inner
	blade_surface.surface_end()
	if wave.terminal:
		# Newly exposed ground spits chips up in sequence beneath the advancing blade.
		for i in (8 if look.valley.power_saver else 16):
			var t := age-i/18.
			if t<0. or t>.39: continue
			var flight := t/.39
			var flank := -1. if i%2 else 1.
			var spread := dir.orthogonal()*flank*(6.+27.*flight)
			var foot: Vector3 = look.screen_floor(wave.origin + dir*(24.+wave.distance*i/18.) + spread,.06)
			var chip := foot + Vector3.UP*sin(PI*flight)*(.3+i%4*.15)
			var across := axis.cross(Vector3.UP)*.09
			look.effect_triangle(chip-across,chip+across,chip+Vector3.UP*.19+axis*.1,Color("#b5946e",1.-flight))
			look.stroke(foot,chip,.027,Color("#afcff5",1.-flight))

func mark_missile_hit(at: Vector2, direction: Vector2, ember: bool, heavy: bool) -> void:
	if not field.night: return
	for i in range(missile_marks.size()-1,-1,-1):
		var prev := missile_marks[i]
		if field.night_age - prev.time > .075: break
		if prev.ember == ember and at.distance_squared_to(prev.at) < 24.**2:
			prev.heavy = prev.heavy or heavy
			return
	if missile_marks.size() >= 12: missile_marks.pop_front()
	missile_marks.append({"at":at,"center":look.screen_floor(at,.71),"time":field.night_age,
		"axis":Vector3(direction.x,0.,direction.y),"ember":ember,"heavy":heavy})

func draw_missile_hit(hit: Dictionary) -> void:
	var t := clampf((float(field.night_age)-float(hit.time))/.34,0.,1.)
	var spread := 1. - (1.-t)*(1.-t)
	var center: Vector3 = hit.center
	var axis: Vector3 = hit.axis
	var side := axis.cross(Vector3.UP)
	var ink := Color("#852e43") if hit.ember else Color("#254873")
	var glow := Color("#ff9953") if hit.ember else Color("#8be3fc")
	var scale_factor := 1.55 if hit.heavy else 1.
	var facing: Vector3 = look.camera.global_basis.x
	# A short white fracture gives way to pieces that travel past the hit body.
	if t < .27:
		var flash := (1.-t/.27)*scale_factor
		var crossbar := side*.13*flash
		look.effect_triangle(center-crossbar,center+crossbar,center+axis*.80*flash,Color("#fff2d7",.95))
	var count := 7 if hit.heavy else 4
	for i in count:
		var angle := TAU*float(i)/count + sin(center.x*1.3+center.z)*.7
		var ray := (axis*.85+side*cos(angle)*.92+Vector3.UP*(.18+sin(angle)*.68)).normalized()
		var tip := center+ray*(.12+spread*(.85+.22*(i%3)))*scale_factor
		tip.y -= .22*t*t
		var across := facing*(.024+.041*(1.-t))*scale_factor
		var tail := tip-ray*(.10+.45*(1.-t))*scale_factor
		look.effect_triangle(tip,tail-across*1.6,tail+across*1.6,Color(ink,1.-t))
		look.effect_triangle(tip,tail,tail+across,Color(glow,1.-t*t))

func draw() -> void:
	for hit in missile_marks:
		draw_missile_hit(hit)
	for wave in field.primary.waves:
		draw_blade_front(wave)
	for bolt in field.primary.bolts:
		var at: Vector2 = bolt.at
		var dir: Vector2 = bolt.dir
		var height := .74 if bolt.branch else lerpf(1.35,.74,clampf(at.distance_to(bolt.start)/92.,0.,1.))
		var head: Vector3 = look.screen_floor(at,height)
		var axis := Vector3(dir.x,0.,dir.y)
		var side := axis.cross(Vector3.UP)
		var width := .19 if bolt.salvo else .105
		var tail := head-axis*(1.95 if bolt.salvo else 1.08 if not bolt.branch else .54)
		# A layered kite head and a forked, tapered tail keep sparks legible among ring wakes.
		look.effect_triangle(tail,head-side*width,head+side*width,Color("#d03b26",.78))
		look.effect_triangle(head-side*width,head+side*width,head+axis*.27,Color("#ffdca8"))
		look.effect_triangle(tail.lerp(head,.27),head+axis*.16,head+side*width*.41,Color("#ff713a"))
		if bolt.salvo:
			var flicker := sin(float(field.night_age)*50.+at.x*.13)*.07
			look.effect_triangle(head-axis*.21,tail-axis*.28+side*(flicker+.14),head+side*width,Color("#e65426",.58))
			look.effect_triangle(head+axis*.12,head-axis*.47+Vector3.UP*.13,head-side*width*.83,Color("#ffe2ab"))
	for foe in field.combat.enemies:
		if foe.removed or (foe.kind == field.combat.Enemy.SHADE and not foe.lit):
			continue
		if foe.burned <= 0. and foe.lamp_brand_left <= 0. and foe.lamp_frost_left <= 0. and foe.frozen_left <= 0. and foe.thaw_left <= 0.: continue
		draw_affliction(foe)
	for drop: Dictionary in field.bone_drops:
		var t: float = drop.age
		var p: Vector2 = drop.at.lerp(field.player,smoothstep(.51,.96,t))
		var lift := .12+.32*absf(sin(minf(t/.46,1.)*PI))+.65*smoothstep(.57,.96,t)
		var center: Vector3 = look.screen_floor(p,lift)
		for i in 3:
			var d := Vector3(cos(i*2.1),.5,sin(i*2.1))
			look.stroke(center+d*.035,center+d*(.14+i*.035),.037,Color("#eeddb7"))

func draw_affliction(foe) -> void:
	elements.draw_actor(look,foe,look.figures.actors.get(foe,{}))
