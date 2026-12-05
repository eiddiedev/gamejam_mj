extends Node3D
## Night-only meshes and brief strokes driven by the same field-space samples as combat.
const Lessons := preload("res://scripts/valley/VigilLessons.gd")
const RIM := Color("#d7a351")
const PATINA := Color("#513a31")
const ENGRAVED := Color("#ffe2a1")
const EDGE := Color("#ae8050")
const INLAY := Color("#35504b")
const TAIL_SAMPLES := 8
const MAX_STROKES := 80
const MAX_IMPRINTS := 14

var look: Node3D
var field: Node2D
var rings: Array[MeshInstance3D] = []
var histories: Array[Array] = []
var next_sample := PackedFloat64Array()
var loose_strokes: Array[Dictionary] = []
var imprints: Array[Dictionary] = []
var ink := MultiMesh.new()
var stamp_serial := 0
var debut_ring := -1
var debut_left := 0.0
var debut_imprint: MeshInstance3D

func setup(renderer: Node3D, attached: Node2D) -> void:
	look = renderer
	field = attached
	var sheet := QuadMesh.new()
	var pigment := ShaderMaterial.new()
	pigment.shader = preload("res://scripts/valley/look/ring_cut_rune.gdshader")
	sheet.material = pigment
	ink.transform_format = MultiMesh.TRANSFORM_3D
	ink.use_custom_data = true
	ink.mesh = sheet
	ink.instance_count = MAX_IMPRINTS
	ink.visible_instance_count = 0
	var ink_view := MultiMeshInstance3D.new()
	ink_view.name = "RingCutRunes"
	ink_view.multimesh = ink
	ink_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ink_view)
	var mesh := cast_ring()
	var ring_capacity := Lessons.ring_count(Lessons.MAX_RANK)
	next_sample.resize(ring_capacity)
	for i in ring_capacity + 1:
		var prop := MeshInstance3D.new()
		prop.mesh = mesh
		prop.name = "FireRing%d" % i
		prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.set_meta("occlusion_opaque", true)
		prop.hide()
		add_child(prop)
		if i < ring_capacity:
			rings.append(prop)
			histories.append([])
		else:
			debut_imprint = prop
	field.ring_debut.connect(begin_debut)
	field.ring_contact.connect(contact)
	field.combat.dash_started.connect(dash_start)
	field.combat.dash_path.connect(dash_path)
	field.combat.dash_landed.connect(dash_end)

static func point(angle: float, radius: float, height: float) -> Vector3:
	return Vector3(cos(angle)*radius, height, sin(angle)*radius)

static func quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	tool.set_color(tint)
	for vertex in [a,b,c, a,c,d]:
		tool.add_vertex(vertex)

static func cast_ring() -> ArrayMesh:
	var bronze := ShaderMaterial.new()
	bronze.shader = preload("res://scripts/valley/look/patrol_bronze.gdshader")
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(bronze)
	const N := 48
	for i in N:
		# A cut in the band, a dark inner wall, and raised, worn shoulders.
		var a := 0.14 + (TAU-0.28) * float(i) / N
		var b := 0.14 + (TAU-0.28) * float(i+1) / N
		var profile := [Vector2(0.205,-0.054),Vector2(0.205,0.026),Vector2(0.236,0.063),Vector2(0.325,0.063),Vector2(0.374,0.012),Vector2(0.347,-0.054)]
		for j in profile.size():
			var lip: Vector2 = profile[j]
			var back: Vector2 = profile[(j+1) % profile.size()]
			var tint: Color = [PATINA, RIM, EDGE, RIM, PATINA, EDGE][j]
			quad(tool,point(a,lip.x,lip.y),point(a,back.x,back.y),point(b,back.x,back.y),point(b,lip.x,lip.y),tint)
		if i in [0,N-1]:
			var end := a if i==0 else b
			quad(tool,point(end,.205,-.054),point(end,.205,.064),point(end,.349,.058),point(end,.349,-.054),RIM)
		if i % 12 == 5:
			# Four riveted, swept flanges break the round silhouette at game scale.
			quad(tool,point(a-.18,.324,.062),point(a-.06,.299,.086),point(a+.10,.424,.017),point(a+.16,.348,.032),RIM)
			quad(tool,point(a+.10,.424,.017),point(a+.10,.419,-.032),point(a+.16,.343,-.044),point(a+.16,.348,.032),PATINA)
		if i % 6 == 2:
			# Dark chevrons sit inside bright hairlines across the face of the cast band.
			quad(tool,point(a-.09,.237,.065),point(a-.034,.237,.065),point(a+.11,.323,.065),point(a+.006,.323,.065),INLAY)
			quad(tool,point(a-.122,.237,.066),point(a-.09,.237,.066),point(a+.006,.323,.066),point(a-.027,.323,.066),ENGRAVED)
	tool.generate_normals()
	return tool.commit()

func clear_transients() -> void:
	for prop in rings:
		prop.hide()
	debut_imprint.hide()
	for history: Array in histories:
		history.clear()
	next_sample.fill(0.0)
	loose_strokes.clear()
	imprints.clear()
	ink.visible_instance_count = 0
	debut_left = 0.0

func begin_debut(which: int) -> void:
	histories[which].clear()
	next_sample[which] = 0.
	debut_ring = which
	debut_left = 0.25

func add_streak(a: Vector3,b: Vector3,width: float,color: Color,life: float) -> void:
	if loose_strokes.size() >= MAX_STROKES:
		loose_strokes.pop_front()
	loose_strokes.append({"a":a,"b":b,"width":width,"color":color,"life":life,"total":life})

func contact(at: Vector2,tangent: Vector2,target: Vector2,snared: bool) -> void:
	var burst: bool = field.spoke_phase(field.night_age) >= 0.
	# Close contacts share one impression, without repeatedly resetting its life.
	# A returning spoke or a pursuit can still leave its own distinct cut.
	var style := 1.0 if burst else (0.5 if snared else 0.0)
	for mark in imprints:
		var elapsed: float = field.night_age - mark.born
		if mark.style == style and elapsed >= 0. and elapsed < .13 and at.distance_squared_to(mark.at) < 30.0 ** 2:
			return
	var budget := 8 if look.valley.power_saver else MAX_IMPRINTS
	if imprints.size() >= budget:
		imprints.pop_front()
	var origin: Vector3 = look.screen_floor(at,.72)
	var direction := tangent if not tangent.is_zero_approx() else at.direction_to(target)
	stamp_serial += 1
	imprints.append({"at":at,"origin":origin,"direction":Vector3(direction.x,0.,direction.y),
		"born":field.night_age,"duration":.57 if burst else (.51 if snared else .45),
		"style":style,"variation":fposmod(stamp_serial*.381966,1.)})

func draw_imprints() -> void:
	if imprints.is_empty():
		return
	var camera_axes: Basis = look.camera.global_basis.orthonormalized()
	for i in range(imprints.size()-1,-1,-1):
		var mark := imprints[i]
		var elapsed: float = field.night_age - mark.born
		if elapsed >= mark.duration or elapsed < 0.:
			imprints.remove_at(i)
	for i in imprints.size():
		var mark := imprints[i]
		var span := 3.55 + float(mark.style)*.94
		var direction: Vector3 = mark.direction
		var bearing := atan2(direction.dot(camera_axes.y),direction.dot(camera_axes.x))
		var pose := Transform3D(camera_axes.scaled_local(Vector3.ONE*span),mark.origin+camera_axes.z*.17)
		ink.set_instance_transform(i,pose)
		var phase: float = (field.night_age-mark.born)/mark.duration
		ink.set_instance_custom_data(i,Color(phase,mark.variation,mark.style,fposmod(bearing/TAU,1.)))
	ink.visible_instance_count = imprints.size()

func dash_start(at: Vector2,dir: Vector2, first_use: bool) -> void:
	var center: Vector3 = look.screen_floor(at,.07)
	var forward := Vector3(dir.x,0,dir.y)
	for i: float in [-1.0,1.0]:
		var side := forward.cross(Vector3.UP)*i
		if first_use:
			add_streak(center+side*.20,center-forward*.90+side*.32+Vector3.UP*.16,.055,ENGRAVED,.23)
		add_streak(center+side*.10,center-forward*.58+side*.28+Vector3.UP*.045,.063,Color("#c7a878"),.15)

func dash_path(from: Vector2,to: Vector2) -> void:
	if from.distance_squared_to(to) < .16: return
	var start: Vector3 = look.screen_floor(from, .06)
	var end: Vector3 = look.screen_floor(to, .06)
	var kick := end.direction_to(start)
	add_streak(start, start + kick * .26 + Vector3.UP * .04, .035, Color("#b3997552"), .08)

func dash_end(at: Vector2,dir: Vector2) -> void:
	var center: Vector3 = look.screen_floor(at,.10)
	var forward := Vector3(dir.x,0,dir.y)
	for i: float in [-1.0,1.0]:
		var side := forward.cross(Vector3.UP)*i
		add_streak(center+side*.12,center+side*.42+forward*.18+Vector3.UP*.08,.042,Color("#c9b18b"),.14)

func draw(delta: float) -> void:
	var age: float = field.night_age
	var count: int = field.ring_count()
	draw_imprints()
	for i in rings.size():
		var prop := rings[i]
		prop.visible = i < count
		if not prop.visible: continue
		var tip: Vector2 = field.ring_tip(i,age)
		prop.position = look.screen_floor(tip,.68)
		prop.rotation = Vector3(.42, -age*5.7 + PI*i,.22)
		var releasing: bool = field.spoke_phase(age) >= 0.
		var samples := TAIL_SAMPLES if releasing else 5
		if look.valley.power_saver: samples = maxi(2,samples/2)
		var history: Array = histories[i]
		if age >= next_sample[i]:
			next_sample[i] = age + .026
			history.push_front(prop.position)
			history.resize(mini(history.size(),samples))
		var wake := Color("#975ae4") if i % 2 == 0 else Color("#ce93fa")
		var head := prop.position
		# A brass ring sheds two curved edge wakes; its center and open hole stay clear.
		prop.set_instance_shader_parameter("blade_heat",1. if releasing else .12)
		for j in history.size():
			var rear: Vector3 = history[j]
			var travel := head-rear
			if travel.length_squared() < .0004: continue
			var side := travel.normalized().cross(Vector3.UP)
			var strength := 1.-float(j)/(samples+1)
			if releasing:
				for wing: float in [-1.,1.]:
					var flare := .25*strength
					var lip := head + side*wing*flare
					var tail := rear + side*wing*flare*.63
					var color := Color(wake,strength*strength*.68)
					look.effect_triangle(lip,lip-side*wing*.13*strength,tail,color)
					if j<3: look.stroke(lip,tail,.025*strength,Color("#f5dfff",strength*.9))
			else:
				var rim := side * .22
				# Ink behind the polished edge keeps the wake legible on lit stone.
				look.effect_triangle(head+rim,head+rim-side*.17*strength,rear+rim*.86,Color("#321c4b",strength*.77))
				look.stroke(head+rim, rear+rim,.058*strength,Color(wake,strength*strength*.84))
				if j < 3: look.stroke(head+rim*1.17,rear+rim*1.17,.018*strength,Color("#eed6ff",strength*.83))
			head = rear
		var turn: float = field.spoke_phase(age)
		if turn>.38 and turn<.65:
			var t := (turn-.38)/.27
			var tangent := Vector3(cos(age*4.+i),0.,sin(age*4.+i))
			for k in 2:
				var axis := tangent.rotated(Vector3.UP,k*2.4)
				var chip := prop.position+axis*(.26+t*.77)+Vector3.UP*(.1+.27*sin(t*PI))
				look.stroke(chip,chip+axis*.13,.021,Color("#e5c0ff",1.-t))
	debut_left = maxf(0.0, debut_left-delta)
	debut_imprint.visible = debut_left > 0.0 and debut_ring >= 0 and debut_ring < count
	if debut_imprint.visible:
		var progress := smoothstep(0.0,1.0,1.0-debut_left/.25)
		var origin: Vector3 = look.screen_floor(field.player,.78)
		debut_imprint.position = origin.lerp(rings[debut_ring].position,progress)
		debut_imprint.rotation = rings[debut_ring].rotation
		debut_imprint.scale = Vector3.ONE*lerpf(.36,1.0,progress)
	for i in range(loose_strokes.size()-1,-1,-1):
		var mark: Dictionary = loose_strokes[i]
		mark.life -= delta
		if mark.life <= 0.0:
			loose_strokes.remove_at(i)
			continue
		var strength := float(mark.life)/float(mark.total)
		var color: Color = mark.color
		color.a *= strength
		var tail: Vector3 = mark.a
		look.stroke(tail.lerp(mark.b,(1.0-strength)*.65),mark.b,mark.width*strength,color)
