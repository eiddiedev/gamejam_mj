extends RefCounted
## Joint-local meshes for the named campaign opponents. The calling rig supplies
## its own wound/frost/reveal material so metal and cloth follow the body.
const Builder := preload("res://scripts/model/MeshBuilder.gd")
const BRONZE := Color("#a97740")
const GOLD := Color("#e7bf79")
const IRON := Color("#333947")
const SAND := Color("#ad5236")
const JADE := Color("#3c847e")
const FOAM := Color("#a2d4c2")
const WINE := Color("#672738")
const SILVER := Color("#bcc4cc")

# Creased metal leaves and folded cloth. Each edge meets the same raised spine.
static func leaf(mesh: Builder, top: Vector3, left: Vector3, tip: Vector3, right: Vector3, ridge: Vector3, tint: Color) -> void:
	mesh.triangle(top, left, ridge, tint.darkened(.16))
	mesh.triangle(left, tip, ridge, tint)
	mesh.triangle(tip, right, ridge, tint.lightened(.14))
	mesh.triangle(right, top, ridge, tint)

static func band(mesh: Builder, center: Vector3, rx: float, rz: float, gauge: float, tint: Color) -> void:
	var loop := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 21:
		var a := TAU * (i % 20) / 20.
		loop.append(center + Vector3(cos(a)*rx,0,sin(a)*rz))
		radii.append(gauge)
	mesh.tube(loop, radii, tint, 6, 0.)

# Sewn panels follow an open-front arc below the belt. Alternate panel lengths
# leave space for the footwork, and the coloured hem follows each fabric fold.
static func split_robe(cloth: Color, hem: Color, length: float) -> Builder:
	var mesh := Builder.new()
	for i in 9:
		var a := lerpf(.42, TAU-.42, i/9.)
		var b := lerpf(.42, TAU-.42, (i+1)/9.)
		var mid := (a+b)*.5
		var depth := length * (.88+.12*cos(i*2.45))
		var waist_l := Vector3(sin(a)*.19,.105,cos(a)*.161)
		var waist_r := Vector3(sin(b)*.19,.105,cos(b)*.161)
		var end_l := Vector3(sin(a)*.271,-depth,cos(a)*.22)
		var end_r := Vector3(sin(b)*.271,-depth+.022,cos(b)*.22)
		var pleat := Vector3(sin(mid)*.308,-depth-.03,cos(mid)*.258)
		var waist := (waist_l+waist_r)*.5
		var tint := cloth.lightened(.07) if i%3 == 0 else cloth
		mesh.quad(waist_l,waist,pleat,end_l,tint)
		mesh.quad(waist,waist_r,end_r,pleat,tint.darkened(.22))
		mesh.quad(end_l.lerp(waist_l,.085),pleat.lerp(waist,.085),pleat,end_l,hem)
		mesh.quad(pleat.lerp(waist,.085),end_r.lerp(waist_r,.085),end_r,pleat,hem.darkened(.23))
	return mesh

static func bell_hardware() -> Builder:
	var mesh := Builder.new()
	band(mesh, Vector3.DOWN*.24,.17,.17,.016,BRONZE)
	band(mesh, Vector3.DOWN*.37,.23,.23,.014,GOLD)
	band(mesh, Vector3.DOWN*.405,.261,.261,.019,BRONZE)
	mesh.tube(PackedVector3Array([Vector3.DOWN*.12,Vector3.DOWN*.37,Vector3.DOWN*.42,Vector3.DOWN*.49,Vector3.DOWN*.51]),
		PackedFloat32Array([.018,.018,.052,.042,.012]),IRON,10,0.)
	for i in 8:
		var a := i * TAU/8.
		var axis := Vector3(sin(a),0,cos(a))
		var tangent := Vector3(axis.z,0,-axis.x)
		var center := axis*.207 + Vector3.DOWN*.32
		leaf(mesh,axis*.167+Vector3.DOWN*.24,center-tangent*.031,axis*.238+Vector3.DOWN*.37,
			center+tangent*.031,center+axis*.014,GOLD)
	# A jagged casting fracture crosses the forward face of the flared bell.
	mesh.tube(PackedVector3Array([Vector3(.04,-.24,.17),Vector3(.007,-.29,.194),Vector3(.036,-.32,.21),Vector3(.01,-.405,.265)]),
		PackedFloat32Array([.002,.009,.01,.014]),IRON,5,0.)
	return mesh

static func sun_mask() -> Builder:
	var mesh := Builder.new()
	band(mesh,Vector3.UP*.24,.16,.15,.022,BRONZE)
	for i in range(-3,4):
		var a := float(i)*.42
		var axis := Vector3(sin(a),0,-cos(a))
		var tangent := Vector3(axis.z,0,-axis.x)
		var base := axis*.14 + Vector3.UP*.22
		var rim := axis*.26 + Vector3.UP*(.36+.09*cos(a))
		leaf(mesh,base-tangent*.047,base+tangent*.047,rim+tangent*.035,rim-tangent*.035,
			(base+rim)*.5+axis*.022, GOLD if i%2 == 0 else BRONZE)
	for side: float in [-1.,1.]:
		leaf(mesh,Vector3(side*.02,.22,.136),Vector3(side*.13,.23,.11),Vector3(side*.115,.035,.135),
			Vector3(side*.048,.09,.147),Vector3(side*.095,.14,.164),BRONZE)
	return mesh

static func bell_vestments() -> Builder:
	var mesh := Builder.new()
	for side: float in [-1.,1.]:
		leaf(mesh,Vector3(0,.48,.13),Vector3(side*.21,.48,.066),Vector3(side*.28,.20,.12),
			Vector3(side*.12,.31,.175),Vector3(side*.14,.41,.19),GOLD)
		leaf(mesh,Vector3(side*.15,.33,.135),Vector3(side*.068,.31,.17),Vector3(side*.12,-.39,.19),
			Vector3(side*.207,-.24,.154),Vector3(side*.147,.04,.203),SAND)
	return mesh

static func tide_mask() -> Builder:
	var mesh := Builder.new()
	for side: float in [-1.,1.]:
		leaf(mesh,Vector3(0,.27,.105),Vector3(side*.15,.24,.115),Vector3(side*.11,.10,.143),
			Vector3(side*.027,.185,.149),Vector3(side*.084,.217,.175),FOAM)
		leaf(mesh,Vector3(side*.14,.22,0),Vector3(side*.155,.12,.06),Vector3(side*.26,.28,-.12),
			Vector3(side*.18,.25,-.06),Vector3(side*.178,.195,-.012),JADE)
	leaf(mesh,Vector3(0,.223,.153),Vector3(-.045,.143,.15),Vector3(0,.027,.167),
		Vector3(.045,.143,.15),Vector3(0,.154,.196),JADE)
	return mesh

static func tide_mantle() -> Builder:
	var mesh := Builder.new()
	for side: float in [-1.,1.]:
		for i in 4:
			var t := i / 3.
			var root := Vector3(side*(.06+.13*t),.15,.025-.11*t)
			var rim := Vector3(side*(.24+.13*t),.19-.11*t,-.08-.20*t)
			var fold := Vector3(side*(.23+.10*t),-.10-.07*t,-.15-.22*t)
			var tail := Vector3(side*(.17+.10*t),-.38-.22*t,-.19-.19*t)
			leaf(mesh,root,rim,tail,root+Vector3(0,-.16,.025),fold,JADE.darkened(t*.40))
			mesh.tube(PackedVector3Array([root,rim,fold,tail]),PackedFloat32Array([.018,.024,.014,.003]),FOAM.darkened(.26*t),6)

	return mesh

static func anchor_flukes() -> Builder:
	var mesh := Builder.new()
	var base := Vector3(.05,-.35,.03)
	mesh.tube(PackedVector3Array([base,base+Vector3(0,-.16,0),base+Vector3(0,-.37,0)]),
		PackedFloat32Array([.027,.035,.052]),IRON,8)
	for side: float in [-1.,1.]:
		leaf(mesh,base+Vector3(0,-.25,0),base+Vector3(side*.13,-.26,0),base+Vector3(side*.23,-.075,0),
			base+Vector3(side*.15,-.35,0),base+Vector3(side*.10,-.30,.04),FOAM)
	return mesh

static func herald_crown() -> Builder:
	var mesh := Builder.new()
	for side: float in [-1.,1.]:
		leaf(mesh,Vector3(0,.265,.143),Vector3(side*.152,.218,.108),Vector3(side*.106,.08,.132),
			Vector3(side*.049,.173,.162),Vector3(side*.09,.20,.175),SILVER.darkened(.32))
		leaf(mesh,Vector3(side*.096,.138,.136),Vector3(side*.145,.156,.095),Vector3(side*.086,.022,.126),
			Vector3(0,.076,.16),Vector3(side*.074,.096,.164),IRON)
	band(mesh,Vector3.UP*.25,.153,.136,.019,SILVER)
	for i in 7:
		var a := TAU*i/7.
		var axis := Vector3(sin(a),0,cos(a))
		var tangent := Vector3(axis.z,0,-axis.x)
		var base := axis*.136+Vector3.UP*.24
		var tip := axis*.23+Vector3.UP*(.43+.13*(1.-absf(sin(a))))
		leaf(mesh,base,base-tangent*.065+Vector3.UP*.055,tip,base+tangent*.065+Vector3.UP*.055,
			base+axis*.057+Vector3.UP*.13,SILVER)
	return mesh

static func herald_plate() -> Builder:
	var mesh := Builder.new()
	for side: float in [-1.,1.]:
		for i in 3:
			var y := .42-i*.11
			leaf(mesh,Vector3(side*.03,y+.04,.17),Vector3(side*.22,y+.05,.09),
				Vector3(side*.15,y-.115,.165),Vector3(side*.022,y-.045,.18),
				Vector3(side*.12,y,.225),SILVER.darkened(.18*i+.13))
			mesh.block(Vector3(side*.13,y+.010,.215),.018,.017,.016,0.,GOLD,.004,0.,false)
		leaf(mesh,Vector3(side*.07,.13,.161),Vector3(side*.18,.10,.121),Vector3(side*.23,-.36,.145),
			Vector3(side*.065,-.27,.18),Vector3(side*.12,-.10,.22),WINE)
	leaf(mesh,Vector3(0,.49,.165),Vector3(-.055,.35,.224),Vector3(0,.15,.199),
		Vector3(.055,.35,.224),Vector3(0,.34,.255),Color("#e495ac"))
	return mesh

static func herald_pauldron(side: float) -> Builder:
	var mesh := Builder.new()
	for i in 3:
		var t := float(i)
		var base := Vector3(side*.045,-.052*t,-.016)
		leaf(mesh,base+Vector3(0,.14,0),base+Vector3(0,.02,.12),
			base+Vector3(side*(.29-.04*t),.12-.03*t,-.09),base+Vector3(0,.04,-.15),
			base+Vector3(side*.14,.105,.018),SILVER.darkened(.16+t*.14))
	for i in 2:
		var base := Vector3(side*.12,.07,-.07-i*.055)
		var tip := base+Vector3(side*(.12+i*.065),.18+i*.12,-.055)
		leaf(mesh,base,base+Vector3(-.058,0,.02),tip,base+Vector3(.058,0,-.02),
			(base+tip)*.5+Vector3(0,0,.03),IRON.lightened(.12))
	return mesh

static func sword_fittings() -> Builder:
	var mesh := Builder.new()
	for side: float in [-1.,1.]:
		leaf(mesh,Vector3(side*.015,.14,.018),Vector3(side*.10,.11,.02),Vector3(side*.208,.213,.008),
			Vector3(side*.139,.07,.012),Vector3(side*.094,.113,.042),SILVER)
		leaf(mesh,Vector3(0,.30,.022),Vector3(side*.051,.25,.015),Vector3(0,.173,.026),
			Vector3(side*.011,.24,.031),Vector3(side*.023,.236,.041),WINE)
	leaf(mesh,Vector3(0,.163,.036),Vector3(-.035,.10,.037),Vector3(0,.045,.035),
		Vector3(.035,.10,.037),Vector3(0,.10,.056),Color("#e495ac"))
	return mesh
