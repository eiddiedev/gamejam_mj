extends Node3D
## One shoulder mesh and batched, actor-relative strokes for living status effects.
const Builder := preload("res://scripts/model/MeshBuilder.gd")
var emitter := MeshInstance3D.new()
var coal := MeshInstance3D.new()
var glow := StandardMaterial3D.new()
var field: Node2D
var look: Node3D

func setup(renderer: Node3D, level: Node2D) -> void:
	look = renderer
	field = level
	var art := Builder.new()
	var bronze := Color("#bf9254")
	var soot := Color("#35353a")
	for side in [-1.,1.]:
		var rail: float = side * .13
		art.tube([Vector3(rail,-.06,-.21),Vector3(rail*1.35,.01,-.06),Vector3(rail,.08,.13),Vector3(rail*.68,.015,.24)],
			[.036,.035,.029,.027],bronze,6)
		art.tube([Vector3(rail,-.06,-.21),Vector3(rail*.20,.12,-.11)], [.039,.018],bronze,5)
	art.tube([Vector3(0,-.02,-.19),Vector3(0,.025,-.07),Vector3(0,.065,.10),Vector3(0,.02,.18)],
		[.055,.132,.114,.055],soot,5,.67)
	art.tube([Vector3(0,.015,.11),Vector3(0,.015,.19),Vector3(0,.015,.25)],
		[.062,.081,.040],bronze,8)
	emitter.mesh = art.build()
	var aged := StandardMaterial3D.new()
	aged.vertex_color_use_as_albedo = true
	aged.cull_mode = BaseMaterial3D.CULL_DISABLED
	aged.metallic = .48
	aged.roughness = .58
	emitter.material_override = aged
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emitter)
	var core := SphereMesh.new()
	core.radius = .086
	core.height = .20
	core.radial_segments = 7
	core.rings = 3
	coal.mesh = core
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coal.material_override = glow
	coal.position = Vector3(0,.076,.035)
	coal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.add_child(coal)
	emitter.hide()

func place_emitter() -> float:
	emitter.visible = field.skill("spark") > 0 and not field.ended
	if not emitter.visible: return 0.
	var age: float = field.clock
	var charge := 1.-float(field.spark_charge)/.22 if field.night and field.spark_charge > 0. else 0.
	var lift := 1.29 + .073*sin(age*2.15)
	emitter.position = look.screen_floor(field.spark_mount(),lift)
	emitter.position.y = field.stage.walker.render_feet().y+lift
	var dir: Vector2 = field.spark_heading if field.night and (field.spark_charge > 0. or field.spark_flying) else field.aim
	emitter.rotation = Vector3(.09*sin(age*2.),atan2(dir.x,dir.y),.10*cos(age*2.1))
	coal.scale = Vector3.ONE*(.8+.85*charge)
	glow.albedo_color = Color("#c87840").lerp(Color("#fff0af"),charge)
	return lift

func draw(shoulder_height: float) -> void:
	if emitter.visible and field.spark_flying and is_instance_valid(field.spark_target):
		var at: Vector2 = field.spark_position
		var toward: Vector2 = at.direction_to(field.spark_target.position)
		var scalar := 1.-clampf(at.distance_to(field.spark_departure)/95.,0.,1.) if field.spark_hits.is_empty() else 0.
		var height := lerpf(.73,shoulder_height,scalar)
		var head: Vector3 = look.screen_floor(at,height)
		var tail: Vector3 = look.screen_floor(at-toward*22.,height+.035)
		look.stroke(tail,head,.057,Color("#ffc16e"))
		look.stroke(tail.lerp(head,.65),head+.085*Vector3(toward.x,0,toward.y),.085,Color("#fff0b1"))
	for foe in field.combat.enemies:
		if foe.removed or (foe.kind == field.combat.Enemy.SHADE and not foe.lit):
			continue
		if foe.lamp_brand_left <= 0. and foe.lamp_frost_left <= 0. and foe.frozen_left <= 0. and foe.thaw_left <= 0.: continue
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
	var body: Vector3 = look.screen_floor(foe.position,.50 if foe.kind == field.combat.Enemy.MOTH else .12)
	var size := 1.42 if foe.kind in [field.combat.Enemy.COLOSSUS,field.combat.Enemy.HERALD] or not foe.boss_title.is_empty() else 1.
	if foe.lamp_brand_left > 0.:
		for i in 3:
			var t := fposmod(float(field.night_age)*2.4 + i*.37,1.)
			var a := i*2.15+t*.9
			var flame := body + Vector3(cos(a)*.21,.15+t*.48,sin(a)*.21)*size
			var tip := flame+Vector3(.08*sin(a+t*4.),(.28-.12*t)*size,.07*cos(a))
			var tint := Color("#ff943c")
			tint.a = minf(1.,float(foe.lamp_brand_left)*4.)*(1.-.35*t)
			look.stroke(flame,tip,.071*(1.-.42*t),tint)
			look.stroke(flame,flame.lerp(tip,.54),.034,Color("#ffe59e", tint.a))
	if foe.lamp_frost_left > 0. or foe.frozen_left > 0. or foe.thaw_left > 0.:
		var frost := 1. if foe.frozen_left > 0. else clampf(float(foe.frost_exposure)/1.2,.15,1.)
		var thaw := 1.-float(foe.thaw_left)/.28 if foe.thaw_left > 0. else 0.
		for i in (5 if frost > .65 or foe.thaw_left > 0. else 2):
			var d := Vector3(cos(i*2.4),0,sin(i*2.4))
			var foot := body + d*(.21+thaw*.55)*size + Vector3.UP*(.15+fmod(i*.28,.66)-thaw*.13)*size
			var tip := foot + (d*.11+Vector3.UP*(.13+.29*frost-thaw*.22))*size
			look.stroke(foot,tip,.032+.037*frost,Color("#b4e7ef",1.-thaw))
			look.stroke(foot.lerp(tip,.48),tip + d*.08,.023,Color("#e5f6f1",1.-thaw))
