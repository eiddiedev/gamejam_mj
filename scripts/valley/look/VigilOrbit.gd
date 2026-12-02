extends Node3D
## Night-only meshes and brief strokes driven by the same field-space samples as combat.
const RIM := Color("#d7a351")
const PATINA := Color("#513a31")
const ENGRAVED := Color("#ffe2a1")
const EDGE := Color("#ae8050")
const INLAY := Color("#35504b")
const TAIL_SAMPLES := 8
const MAX_STROKES := 80

var look: Node3D
var field: Node2D
var rings: Array[MeshInstance3D] = []
var histories: Array = [[], []]
var next_sample := PackedFloat64Array([0.0, 0.0])
var loose_strokes: Array[Dictionary] = []
var debut_ring := -1
var debut_left := 0.0
var debut_imprint: MeshInstance3D

func setup(renderer: Node3D, attached: Node2D) -> void:
	look = renderer
	field = attached
	var mesh := cast_ring()
	for i in 3:
		var prop := MeshInstance3D.new()
		prop.mesh = mesh
		prop.name = "FireRing%d" % i
		prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.set_meta("occlusion_opaque", true)
		prop.hide()
		add_child(prop)
		if i < 2:
			rings.append(prop)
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
	var center: Vector3 = look.screen_floor(at,.63)
	var along := Vector3(tangent.x,0,tangent.y)
	for i in 3:
		var dir := along.rotated(Vector3.UP,(i-1)*.38)
		var offset := dir * (.07+.045*i)
		add_streak(center+offset, center+offset+dir*(.23+.06*i)+Vector3.UP*(.09+.045*i),.025,ENGRAVED,.10+.024*i)
	if snared:
		var foot: Vector3 = look.screen_floor(target,.10)
		for i in 2:
			var d := along.rotated(Vector3.UP,i*1.6)
			add_streak(foot-d*.23,foot+d*.23+Vector3.UP*.11,.033,Color("#a9c8b6"),.25)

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
	for i in rings.size():
		var prop := rings[i]
		prop.visible = i < count
		if not prop.visible: continue
		var tip: Vector2 = field.ring_tip(i,age)
		prop.position = look.screen_floor(tip,.68)
		prop.rotation = Vector3(.42, -age*(4.8+.03*float(field.skill_value("ring_spin"))) + PI*i,.22)
		var history: Array = histories[i]
		if age >= next_sample[i]:
			next_sample[i] = age + .026
			history.push_front(prop.position)
			if history.size() > TAIL_SAMPLES: history.pop_back()
		var head := prop.position
		for j in history.size():
			var fraction := 1.0-float(j+1)/(TAIL_SAMPLES+1)
			var tint := Color("#e7af60")
			tint.a = fraction*fraction*.65
			look.stroke(head,history[j],.075*fraction,tint)
			head = history[j]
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
