extends MeshInstance3D
## A riveted steel kestrel. The beak points along +Z, the projectile's local axis.
const Builder := preload("res://scripts/model/MeshBuilder.gd")
const IRON := Color("#4d6070")
const STEEL := Color("#96a8aa")
const EDGE := Color("#c4c8bb")
const PATINA := Color("#78533a")
const BRASS := Color("#c6985d")
const CORE_IDLE := Color("#f68c41")
const CORE_PRIMED := Color("#fff2ad")
const WING_ROOT := Vector3(.063,.023,-.006)

var wings: Array[MeshInstance3D] = []
var fire: MeshInstance3D
var embers := StandardMaterial3D.new()

static func build_parts() -> Dictionary:
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true
	metal.metallic = .26
	metal.roughness = .46
	return {"body":body_mesh(), "left":wing_mesh(-1.), "right":wing_mesh(1.),
		"fire":fire_mesh(), "metal":metal}

func assemble(parts: Dictionary) -> void:
	mesh = parts.body
	material_override = parts.metal
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for hand in [-1.,1.]:
		var wing := MeshInstance3D.new()
		wing.mesh = parts.left if hand < 0. else parts.right
		wing.material_override = parts.metal
		wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wing.position = Vector3(hand*WING_ROOT.x,WING_ROOT.y,WING_ROOT.z)
		add_child(wing)
		wings.append(wing)
	fire = MeshInstance3D.new()
	fire.mesh = parts.fire
	embers.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	embers.vertex_color_use_as_albedo = true
	embers.vertex_color_is_srgb = true
	fire.material_override = embers
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fire)
	pose(0.,0.)

func pose(phase: float, heat: float) -> void:
	# A measured downstroke and a longer glide. The paired feathers brace for a shot.
	var beat := maxf(0.,cos(phase)) ** 3
	var flap := lerpf(.24-.48*beat,.46,heat)
	for i in wings.size():
		var hand := -1. if i == 0 else 1.
		wings[i].rotation.z = hand*flap
		wings[i].rotation.y = hand*(.04*beat+.16*heat)
	embers.albedo_color = CORE_IDLE.lerp(CORE_PRIMED,heat)

# MeshBuilder also serves single-sided scenery. Here every plate is a closed shell
# with an outward normal and Godot's clockwise front face on both mirrored wings.
static func face(art: Builder, a: Vector3, b: Vector3, c: Vector3, outside: Vector3, tint: Color) -> void:
	var normal := (b-a).cross(c-a).normalized()
	if normal.dot(outside) > 0.:
		art.triangle(a,c,b,tint,normal)
	else:
		art.triangle(a,b,c,tint,-normal)

static func plate(art: Builder, rim: PackedVector3Array, crest: Vector3,
		thickness: float, top: Color, edge: Color) -> void:
	var drop := Vector3.DOWN*thickness
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i+1)%rim.size()]
		var outward := (a+b)*.5-crest
		outward.y = 0.
		face(art,a,b,crest,Vector3.UP,top if i%3 else top.lightened(.12))
		face(art,a,a+drop,b,outward,edge)
		face(art,b,a+drop,b+drop,outward,edge)
		face(art,a+drop,b+drop,crest+drop*2.,Vector3.DOWN,edge)

# Width and height change independently along the spine. The flat crown leaves
# room for the inset fire channel, and the underside narrows to a breast keel.
static func hull(art: Builder, stations: Array[Vector4], pigment: Color) -> void:
	var prev := PackedVector3Array()
	for s in stations:
		var ring := PackedVector3Array()
		for p in [Vector2(-.64,.85),Vector2(.64,.85),Vector2(1.,.18),
				Vector2(.68,-.65),Vector2(0.,-1.),Vector2(-.68,-.65),Vector2(-1.,.18)]:
			ring.append(Vector3(p.x*s.z,s.y+p.y*s.w,s.x))
		if not prev.is_empty():
			for i in ring.size():
				var j := (i+1)%ring.size()
				var outside := (ring[i]+ring[j])*.5 - Vector3(0.,s.y,s.x)
				var tint := pigment.lightened(.12) if i==0 else pigment.darkened(.17) if i in [2,3,4] else pigment
				face(art,prev[i],ring[i],ring[j],outside,tint)
				face(art,prev[i],ring[j],prev[j],outside,tint)
		var is_back := prev.is_empty()
		if is_back or s==stations.back():
			for i in range(1,ring.size()-1):
				face(art,ring[0],ring[i],ring[i+1],Vector3.FORWARD if is_back else Vector3.BACK,pigment)
		prev = ring

static func body_mesh() -> ArrayMesh:
	var art := Builder.new()
	# Fanned vanes pivot out of the ferrule at the narrow end of the body.
	for hand in [-1.,1.]:
		plate(art,[Vector3(hand*.014,.016,-.14),Vector3(hand*.079,.025,-.14),
			Vector3(hand*.126,.006,-.32),Vector3(hand*.139,-.002,-.378),
			Vector3(hand*.068,.004,-.336)],Vector3(hand*.068,.037,-.238),.018,STEEL,IRON)
	hull(art,[Vector4(-.214,.016,.035,.033),Vector4(-.137,.018,.074,.063),
		Vector4(-.034,.018,.092,.084),Vector4(.074,.030,.083,.086),
		Vector4(.129,.057,.055,.062)],IRON)
	# Raised cheek plates frame the flint. Their tips make a continuous brow line.
	for hand in [-1.,1.]:
		plate(art,[Vector3(hand*.020,.061,-.169),Vector3(hand*.070,.050,-.114),
			Vector3(hand*.087,.067,-.026),Vector3(hand*.064,.105,.065),
			Vector3(hand*.039,.092,.047),Vector3(hand*.052,.081,-.037)],
			Vector3(hand*.068,.093,-.012),.014,BRASS,PATINA)
	hull(art,[Vector4(.052,.100,.043,.040),Vector4(.109,.109,.069,.055),
		Vector4(.169,.095,.057,.043),Vector4(.190,.077,.038,.029)],STEEL)
	# A hooked upper bill over a dark lower jaw; flame exits at z=.25.
	hull(art,[Vector4(.155,.084,.047,.029),Vector4(.198,.082,.046,.035),
		Vector4(.231,.055,.025,.025),Vector4(.249,.028,.008,.011)],BRASS)
	hull(art,[Vector4(.166,.050,.034,.017),Vector4(.205,.047,.031,.015),
		Vector4(.233,.041,.010,.008)],IRON)
	for hand in [-1.,1.]:
		var brow := Vector3(hand*.066,.118,.128)
		face(art,Vector3(hand*.055,.116,.088),brow,Vector3(hand*.052,.097,.172),
			Vector3(hand,.25,.2),PATINA)
		# Set a copper-ringed eye into the side of the hood, under a low brow.
		var sight := Vector3(hand*.96,.26,.11).normalized()
		stud(art,Vector3(hand*.065,.111,.129),sight,.023,BRASS)
	# A narrower face plate gives the bill a light-catching ridge all the way to its hook.
	plate(art,[Vector3(0.,.123,.163),Vector3(.031,.113,.182),Vector3(.020,.088,.218),
		Vector3(.002,.053,.239),Vector3(-.013,.087,.220),Vector3(-.030,.110,.182)],
		Vector3(0.,.123,.189),.005,BRASS.lightened(.26),PATINA)
	return art.build()

# Each vane has a raised quill, curved shoulders and a thin burnished edge.
# Forming it in stations keeps the swept plates from reading as flat spikes.
static func feather(art: Builder, hand: float, root: Vector3, tip: Vector3,
		width: float, pigment: Color) -> void:
	var direction := tip-root
	var across := Vector3(-direction.z,0.,direction.x).normalized()
	var previous := PackedVector3Array()
	var tones := [pigment.darkened(.37),pigment,EDGE,pigment.lightened(.13),pigment.darkened(.24),IRON]
	for station: Vector3 in [Vector3(0.,.12,0.),Vector3(.16,.66,.015),Vector3(.38,1.,.028),
			Vector3(.61,.85,.023),Vector3(.84,.48,.010),Vector3(1.,.012,0.)]:
		var t: float = station.x
		var girth: float = width*station.y
		var center := root.lerp(tip,t) + Vector3.UP*station.z + across*sin(t*PI)*width*.30
		var section := PackedVector3Array()
		# Closed hexagonal section. The narrow third facet catches the light on the quill.
		for profile in [Vector2(-.97,-.10),Vector2(-1.,.01),Vector2(-.08,.42),
				Vector2(.015,.43),Vector2(.70,.08),Vector2(.65,-.12)]:
			var v: Vector3 = center+across*(girth*profile.x)+Vector3.UP*(girth*profile.y)
			v.x *= hand
			section.append(v)
		if not previous.is_empty():
			var mirrored_center := Vector3(hand*center.x,center.y,center.z)
			for i in section.size():
				var j := (i+1)%section.size()
				var outside := (section[i]+section[j])*.5-mirrored_center
				if i in [1,2,3]: outside = Vector3.UP
				if i == 5: outside = Vector3.DOWN
				face(art,previous[i],section[i],section[j],outside,tones[i])
				face(art,previous[i],section[j],previous[j],outside,tones[i])
		previous = section

static func stud(art: Builder, center: Vector3, up: Vector3, radius: float, metal: Color) -> void:
	# A blackened socket, raised brass rim and domed pin.
	var along := up.cross(Vector3.BACK).normalized()
	var across := along.cross(up).normalized()
	for i in 10:
		var a := TAU*i/10.
		var b := TAU*(i+1)/10.
		var first := (cos(a)*along+sin(a)*across)*radius
		var second := (cos(b)*along+sin(b)*across)*radius
		var inner_a := center+first*.69+up*radius*.20
		var inner_b := center+second*.69+up*radius*.20
		face(art,center+first,center+second,inner_b,up,PATINA.darkened(.39))
		face(art,center+first,inner_b,inner_a,up,PATINA.darkened(.39))
		face(art,inner_a,inner_b,center+up*radius*.44,up,metal)

static func wing_mesh(hand: float) -> ArrayMesh:
	var art := Builder.new()
	feather(art,hand,Vector3(.035,.005,-.010),Vector3(.172,-.025,-.25),.051,IRON)
	feather(art,hand,Vector3(.086,.019,.005),Vector3(.265,-.027,-.265),.056,STEEL)
	feather(art,hand,Vector3(.154,.042,.021),Vector3(.353,-.022,-.232),.058,IRON.lightened(.18))
	feather(art,hand,Vector3(.192,.055,.042),Vector3(.424,-.008,-.165),.055,EDGE)
	var leading := PackedVector3Array([Vector3(.003,.002,-.033),Vector3(.0,.033,.064),
		Vector3(.147,.088,.116),Vector3(.213,.081,.101),Vector3(.355,.039,-.009),
		Vector3(.443,.012,-.100),Vector3(.291,.034,-.036),Vector3(.178,.037,.015),
		Vector3(.092,.013,-.055)])
	for i in leading.size(): leading[i].x *= hand
	plate(art,leading,Vector3(hand*.171,.115,.071),.027,STEEL,IRON)
	# Gilded knuckle and chased front edge, legible above the silver primaries.
	var shoulder := PackedVector3Array([Vector3(0.,.041,.047),Vector3(.119,.095,.111),
		Vector3(.177,.100,.094),Vector3(.135,.094,.061),Vector3(.046,.051,-.002)])
	for i in shoulder.size(): shoulder[i].x *= hand
	plate(art,shoulder,Vector3(hand*.112,.111,.078),.011,BRASS,PATINA)
	# Short overlapping coverts bridge the wrist and the long flight feathers.
	feather(art,hand,Vector3(.053,.050,.050),Vector3(.148,.037,-.069),.043,STEEL.lightened(.13))
	feather(art,hand,Vector3(.119,.080,.081),Vector3(.225,.043,-.045),.038,STEEL)
	stud(art,Vector3(hand*.106,.108,.077),Vector3.UP,.024,EDGE)
	stud(art,Vector3(hand*.151,.101,.083),Vector3.UP,.011,BRASS)
	return art.build()

static func fire_mesh() -> ArrayMesh:
	var art := Builder.new()
	# The flint is cracked, black along its edges and incandescent inside the split.
	var rim := PackedVector3Array([Vector3(0.,.077,-.151),Vector3(.043,.088,-.076),
		Vector3(.038,.100,.011),Vector3(.012,.108,.042),Vector3(-.030,.102,.024),
		Vector3(-.045,.092,-.064)])
	var seams := PackedVector3Array([Vector3(-.002,.090,-.125),
		Vector3(.014,.114,-.074),Vector3(.004,.119,-.046),Vector3(.013,.118,-.022),
		Vector3(-.005,.116,.023)])
	var hot_edge := PackedVector3Array()
	for i in seams.size():
		var width := sin(PI*i/(seams.size()-1))*.008+.001
		hot_edge.append(seams[i]+Vector3.LEFT*width)
	var skins := [Color("#83351e"),Color("#ac4d25"),Color("#c33314"),
		Color("#eb7538"),Color("#9a3015"),Color("#793025")]
	for i in rim.size():
		var neighbor := (i+1)%rim.size()
		var center := Vector3(0.,.097,-.048)
		var inner_a := rim[i].lerp(center,.16)+Vector3.UP*.007
		var inner_b := rim[neighbor].lerp(center,.16)+Vector3.UP*.007
		face(art,rim[i],rim[neighbor],inner_a,Vector3.UP,Color("#522820"))
		face(art,inner_a,rim[neighbor],inner_b,Vector3.UP,Color("#6e3826"))
		face(art,inner_a,inner_b,seams[2],Vector3.UP,skins[i])
	for i in range(seams.size()-1):
		face(art,hot_edge[i],seams[i],seams[i+1],Vector3.UP,Color("#fff3a9"))
		face(art,hot_edge[i],seams[i+1],hot_edge[i+1],Vector3.UP,Color("#ffec98"))
	face(art,seams[2],seams[2]+Vector3(-.004,0.,-.005),Vector3(-.025,.110,-.070),
		Vector3.UP,Color("#ffc478"))
	for hand in [-1.,1.]:
		var eye := Vector3(hand*.075,.113,.130)
		face(art,eye+Vector3(0,.009,-.009),eye+Vector3(0.,-.006,.006),
			eye+Vector3(0,.004,.013),Vector3(hand,.26,.1),Color("#fff0aa"))
	return art.build()
