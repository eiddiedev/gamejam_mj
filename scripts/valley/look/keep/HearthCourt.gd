extends RefCounted
## Remains of a circular stone settle inside the northeast curtain.
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const HEARTH_PIXEL := Vector2(1191, 598)
# Axes of the fixed field view on the ground. The gap faces the approach from the ward.
const RIGHT := Vector2(.7986355, .6018150)
const NEAR := Vector2(-.6018150, .7986355)
const WET_GREEN := Color("#315d47")
const MOSS := Color("#70894b")
const SAGE := Color("#a6ad64")
const PARCHED := Color("#c1b67d")
const SAND_CHIP := Color("#ab9169")
var center := Layout.pixels_to_world(HEARTH_PIXEL)
var masonry := SurfaceTool.new()
var foliage := SurfaceTool.new()
var footing := StaticBody3D.new()
var rng := RandomNumberGenerator.new()


func build(parent: Node3D) -> void:
	rng.seed = 128809
	footing.name = "BrokenSettleFootings"
	parent.add_child(footing)
	for tool: SurfaceTool in [masonry, foliage]:
		var pigment := StandardMaterial3D.new()
		pigment.vertex_color_use_as_albedo = true
		pigment.vertex_color_is_srgb = true
		pigment.roughness = .96
		pigment.metallic_specular = .14
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(preload("res://scripts/valley/look/hewn_stone.tres") if tool == masonry else pigment)
		if tool == foliage:
			pigment.cull_mode = BaseMaterial3D.CULL_DISABLED
			pigment.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	# Two stones were lowered into the postern's approach. The surviving
	# upright seats resume to its right, clear of the arch's walkable opening.
	_slab(-21, -4, 2.74, .73, .026, .061, Color("#788475"), false)
	_slab(-3, 15, 2.70, .80, .055, .068, Color("#879084"), true)
	_slab(16, 33, 3.63, .77, .49, .42, Color("#738579"), false)
	_slab(34, 54, 3.60, .69, .39, .18, Color("#7d897a"), true)
	_slab(115, 131, 2.83, .59, .15, .22, Color("#657769"), false)
	_slab(132, 152, 3.54, .63, .24, .28, Color("#748576"), true)
	_slab(156, 166, 2.98, .50, .18, .06, Color("#65776c"), false)

	# A few broad, nearly buried flags continue the curve into the path.
	_slab(54, 66, 2.83, .61, .042, .015, Color("#708077"), false)
	_slab(71, 84, 3.45, .52, .024, .052, Color("#65776c"), true)
	_slab(92, 103, 3.72, .46, .035, .020, Color("#748277"), false)
	_slab(108, 118, 4.04, .58, .044, .023, Color("#66786f"), false)

	# Place growth at earth joints and the back of the seats, leaving the warm clearing open.
	for mark: Vector3 in [Vector3(3.12,.60,.56),Vector3(2.96,1.35,.61),Vector3(2.12,2.31,.47),
			Vector3(-1.30,2.96,.56),Vector3(-2.02,2.64,.71),Vector3(-2.64,2.20,.65),
			Vector3(-3.02,1.48,.47),Vector3(-3.54,.76,.58),Vector3(-3.87,.43,.42),
			Vector3(1.7,3.86,.48),Vector3(-.85,4.26,.52)]:
		_tuft(Vector2(mark.x,mark.y), mark.z)
	_foreground_sill()
	_broken_processional()
	_herb_banks()
	_publish(parent,masonry,"FracturedHearthSettle")
	_publish(parent,foliage,"InkGrassInStoneJoints")


func _ground(uv: Vector2, rise: float) -> Vector3:
	var xz := center + RIGHT*uv.x + NEAR*uv.y
	return Vector3(xz.x,Relief.height_at(xz)+rise,xz.y)


func _ring_point(angle: float, radius: float) -> Vector2:
	return Vector2(cos(angle), sin(angle)) * radius


func _slab(start_deg: float, end_deg: float, radius: float, breadth: float, h0: float,
		h1: float, pigment: Color, cracked: bool, pivot := Vector2.ZERO) -> void:
	var a := deg_to_rad(start_deg)
	var b := deg_to_rad(end_deg)
	var span := b-a
	var mid := (a+b)*.5
	var outer := radius+breadth*.5
	var inner := radius-breadth*.5
	# A clipped corner and slight taper carry the fracture across the face of each slab.
	var foot := PackedVector2Array([
		_ring_point(a+.08*span, outer-.09), _ring_point(a+.38*span, outer+.018),
		_ring_point(b-.11*span,outer), _ring_point(b,outer-.14),
		_ring_point(b-.036*span,inner+.060), _ring_point(b-.15*span,inner-.028),
		_ring_point(mid-.07*span,inner), _ring_point(a,inner+.042), _ring_point(a,outer-.22)])
	var hub := _ring_point(mid,radius)
	var crown := PackedVector3Array()
	var bevel := PackedVector3Array()
	var base := PackedVector3Array()
	for p in foot:
		var t := clampf((p.angle()-a)/span,0,1)
		var h := lerpf(h0,h1,t)
		var inset := p.lerp(hub, .102)
		base.append(_ground(pivot+p.lerp(hub,.05),-.11))
		bevel.append(_ground(pivot+p,h-minf(.064,h*.5)))
		crown.append(_ground(pivot+inset,h))
	var cap := _ground(pivot+hub,(h0+h1)*.5+.013)
	for i in foot.size():
		var j := (i+1)%foot.size()
		var face := (bevel[i]+bevel[j])*.5 - cap
		face.y = 0
		var damp := WET_GREEN.lerp(pigment,.19)
		var face_color := pigment.lerp(WET_GREEN,.32+.051*sin(2.2*i))
		_wash(masonry,base[i],bevel[i],bevel[j],face,damp,face_color,face_color)
		_wash(masonry,bevel[j],base[j],base[i],face,face_color,damp,damp)
		var chipped := SAND_CHIP if i in [2,3,7] else pigment.lerp(MOSS,.36)
		_tri(masonry,bevel[i],crown[i],crown[j],face+Vector3.UP,chipped)
		_tri(masonry,crown[j],bevel[j],bevel[i],face+Vector3.UP,chipped)
		var stain := pigment.lerp(MOSS,.58) if i in [0,7,8] else pigment
		_wash(masonry,crown[i],cap,crown[j],Vector3.UP,stain,pigment,stain)
	if maxf(h0,h1) > .24:
		# Part of an old bedding joint breaks through the exposed inner lip.
		var e0 := bevel[5].lerp(base[5],.46)
		var e1 := bevel[6].lerp(base[6],.50)
		var e2 := bevel[7].lerp(base[7],.45)
		var towards := cap - e1
		towards.y = 0
		towards = towards.normalized()*.012
		_tri(masonry,e0+towards,e1+towards+Vector3.UP*.018,e1+towards-Vector3.UP*.014,towards,Color("#53614a"))
		_tri(masonry,e1+towards+Vector3.UP*.018,e2+towards,e1+towards-Vector3.UP*.014,towards,Color("#53614a"))
	if cracked:
		_fleck(crown[3].lerp(cap,.23),.15)
		var tip := crown[1].lerp(crown[2],.34)
		var elbow := tip.lerp(cap,.54).lerp(crown[3],.12)
		var end := cap.lerp(crown[6],.49)
		_ink(tip,elbow,end,.020 if maxf(h0,h1)>.2 else .014)
	if maxf(h0,h1)>.31:
		var envelope := PackedVector3Array()
		envelope.append_array(base)
		envelope.append_array(crown)
		var shape := ConvexPolygonShape3D.new()
		shape.points = envelope
		var collider := CollisionShape3D.new()
		collider.shape = shape
		footing.add_child(collider)


func _ink(a: Vector3, b: Vector3, c: Vector3, width: float) -> void:
	var up := Vector3.UP*.009
	var side := Vector3.UP.cross(c-a).normalized()*width
	var color := Color("#48513e")
	_tri(masonry,a+up,b+up+side,b+up-side,Vector3.UP,color)
	_tri(masonry,b+up-side,b+up+side,c+up,Vector3.UP,color)


func _tuft(uv: Vector2, height: float) -> void:
	if Roads.verge_distance(center+RIGHT*uv.x+NEAR*uv.y) < height*.39:
		return
	var count := rng.randi_range(7,11)
	for i in count:
		var lean := rng.randf_range(-.82,.85)
		var from := _ground(uv + Vector2(rng.randf_range(-.13,.13),rng.randf_range(-.13,.13)),.015)
		var h := height*rng.randf_range(.54,1.14)
		var wide := rng.randf_range(.026,.055)
		var screen_x := Vector3(RIGHT.x,0,RIGHT.y)
		var screen_z := Vector3(NEAR.x,0,NEAR.y)
		var sweep := screen_x*lean + screen_z*rng.randf_range(-.30,.25)
		var bend := from+Vector3.UP*h*.53+sweep*h*.30
		var tip := from+Vector3.UP*h*(1.-.24*absf(lean))+sweep*h
		var ridge := bend+screen_z*.024
		var color := MOSS.lerp(SAGE, rng.randf_range(.12,.85))
		var sun_tip := color.lerp(PARCHED,rng.randf_range(.38,.82))
		var rim := bend-screen_x*wide
		var mid_tone := WET_GREEN.lerp(color,.63)
		_wash(foliage,from-screen_x*wide*.46,bend+screen_x*wide,from+screen_x*wide*.46,screen_z,WET_GREEN,mid_tone,WET_GREEN)
		_wash(foliage,from-screen_x*wide*.46,rim,bend+screen_x*wide,screen_z,WET_GREEN,mid_tone,color)
		_wash(foliage,rim,tip,ridge,screen_z,mid_tone,sun_tip,color)
		_wash(foliage,ridge,tip,bend+screen_x*wide,screen_z,color,sun_tip,color)


# One former paved approach bends from the floodplain into the shelter of the tree.
# The widths and lengths are measured along the course, in metres.
func _broken_processional() -> void:
	var path := Curve2D.new()
	var knots := PackedVector2Array()
	var route := Layout.keep_approach()
	var paving: Array = Layout.KEEP_APPROACH.data.hearth_paving
	for i in range(int(paving[1]),int(paving[0])-1,-1):
		var at := Layout.pixels_to_world(route[i]) - center
		knots.append(Vector2(at.dot(RIGHT),at.dot(NEAR)))
	for i in knots.size():
		var tangent := (knots[mini(i+1,knots.size()-1)]-knots[maxi(0,i-1)])*.165
		path.add_point(knots[i],-tangent,tangent)
	var lengths := PackedFloat32Array([.78,.97,1.17,.66,.84,1.15,.81,1.27,.92,.77,1.09,.94,1.16,.82,1.20,1.15,.86,.93])
	var run := .17
	for i in lengths.size():
		if run > path.get_baked_length()-.25:
			break
		var length_m := lengths[i]
		var f := path.sample_baked(run+.50*length_m)
		var tangent := (path.sample_baked(minf(path.get_baked_length(),run+length_m))-path.sample_baked(run)).normalized()
		var side := Vector2(tangent.y,-tangent.x)
		var span := 1.64+.30*sin(i*.72)
		var split := rng.randf_range(.42,.63)
		# A missing side in several courses reveals earth and increasingly large grass islands.
		if i not in [2,5,11,14]:
			_path_flag(f-side*(span*(1.-split)*.5+.045),tangent,span*split,length_m*.95,i)
		if i not in [0,3,7,9,15]:
			_path_flag(f+side*(span*split*.5+.045),tangent,span*(1.-split),length_m*.91,i+3)
		if i in [4,8,10,15]:
			_path_flag(f+side*(span*.5+.36),tangent.rotated(.36),.46,length_m*.59,i+5)
		run += length_m + rng.randf_range(.06,.19)

	# Slipped pieces carry the old pavement underneath the root and along the wall.
	for chip: Vector3 in [Vector3(-4.4,1.8,.56),Vector3(-4.91,1.68,.37),Vector3(4.3,1.8,.62),
			Vector3(5.1,2.0,.38),Vector3(7.35,2.44,.70),Vector3(7.99,2.64,.43),Vector3(8.57,2.92,.50)]:
		_path_flag(Vector2(chip.x,chip.y),Vector2(.86,.50),chip.z,chip.z*1.49,4)


func _path_flag(uv: Vector2, heading: Vector2, width: float, length_m: float, variant: int) -> void:
	var normal := Vector2(heading.y,-heading.x)
	var cuts := PackedVector2Array([Vector2(-.43,-.48),Vector2(-.12,-.52),Vector2(.27,-.46),
		Vector2(.49,-.31),Vector2(.47,.10),Vector2(.35,.44),Vector2(.04,.48),Vector2(-.29,.45),
		Vector2(-.48,.21),Vector2(-.50,-.18)])
	var palette := [Color("#859677"),Color("#a69f7b"),Color("#638477"),Color("#b0a789"),Color("#889472")]
	var color: Color = palette[variant%palette.size()]
	var top := PackedVector3Array()
	var lip := PackedVector3Array()
	var foot := PackedVector3Array()
	var high := .090+.065*rng.randf()
	var sink := rng.randf_range(-.065,.045)
	var mid := _ground(uv,high+.009)
	for cut in cuts:
		var local := normal*(cut.x+rng.randf_range(-.045,.045))*width + heading*(cut.y+rng.randf_range(-.024,.024))*length_m
		foot.append(_ground(uv+local,.001))
		lip.append(_ground(uv+local,high+cut.y*sink-.036))
		top.append(_ground(uv+local*.93,high+cut.y*sink))
	for i in cuts.size():
		var j := (i+1)%cuts.size()
		var out := lip[i].lerp(lip[j],.5)-mid
		out.y=0
		var damp := color.lerp(WET_GREEN,.66)
		var shoulder := color.lerp(SAND_CHIP,.72) if (i+variant)%7<2 else color.lerp(MOSS,.33)
		var stain := color.lerp(MOSS,.66) if i in [0,8,9] else color
		_wash(masonry,mid,top[i],top[j],Vector3.UP,color,stain,stain)
		_tri(masonry,top[i],top[j],lip[i],out+Vector3.UP,shoulder)
		_tri(masonry,top[j],lip[j],lip[i],out+Vector3.UP,shoulder)
		_wash(masonry,lip[i],lip[j],foot[i],out,shoulder,shoulder,damp)
		_wash(masonry,lip[j],foot[j],foot[i],out,shoulder,damp,damp)
	if variant%3 != 1:
		var a := top[7].lerp(top[8],.55)
		var b := a.lerp(mid,.46)
		var c := mid.lerp(top[3],.22)
		_ink(a,b,c,.022)
		if variant%3==2:
			_ink(b,b.lerp(top[6],.33),b.lerp(top[5],.44),.012)
	if variant%4 == 1:
		_fleck(top[0].lerp(mid,.22),.12)
		_fleck(top[9].lerp(mid,.27),.072)


func _fleck(at: Vector3, radius: float) -> void:
	var center_pt := at+Vector3.UP*.018
	var points := PackedVector3Array()
	var shade := SAGE.lerp(Color("#77944b"),rng.randf_range(.28,.65))
	for i in 9:
		var angle := TAU*i/9.
		var edge := radius*rng.randf_range(.40,1.0)
		points.append(center_pt+Vector3(cos(angle)*edge,0,sin(angle)*edge*.76))
	for i in points.size():
		_tri(masonry,center_pt,points[i],points[(i+1)%points.size()],Vector3.UP,shade)


func _herb_banks() -> void:
	# Long patches follow the lowered margins of the flags. Deliberate gaps reveal their broken joints.
	var drifts := [
		[Vector2(-2.8,2.5),Vector2(-5.9,1.36),.66,11], [Vector2(-5.8,1.32),Vector2(-8.5,.68),.45,8],
		[Vector2(2.96,1.52),Vector2(5.37,1.72),.57,10], [Vector2(6.6,2.04),Vector2(10.9,3.37),.64,17],
		[Vector2(1.65,3.65),Vector2(2.39,5.02),.53,7], [Vector2(2.26,5.43),Vector2(1.21,7.51),.74,11],
		[Vector2(-.03,4.66),Vector2(-.65,6.38),.41,7], [Vector2(-1.03,6.47),Vector2(-2.81,7.73),.78,13],
		[Vector2(-3.31,8.10),Vector2(-5.62,9.61),.63,12], [Vector2(.05,8.49),Vector2(-2.12,10.17),.49,10],
		[Vector2(-2.70,10.36),Vector2(-4.35,12.40),.82,15], [Vector2(-5.98,10.31),Vector2(-6.88,12.35),.84,10],
		[Vector2(-6.82,12.68),Vector2(-6.78,15.45),.70,12], [Vector2(-4.52,13.72),Vector2(-3.67,15.38),.54,8],
		[Vector2(3.09,8.66),Vector2(5.75,10.05),.68,11], [Vector2(6.51,10.12),Vector2(8.03,9.60),.38,7]]
	for drift: Array in drifts:
		var a: Vector2 = drift[0]
		var b: Vector2 = drift[1]
		var peak: float = drift[2]
		var amount: int = drift[3]
		var side := (b-a).orthogonal().normalized()
		for i in amount:
			var t := (i+rng.randf_range(.12,.88))/amount
			var bulge := sin(t*PI)
			var bed := a.lerp(b,t)+side*(bulge*.26+rng.randfn(0,.14+.18*bulge))
			var rise := peak*(.40+.61*bulge)*rng.randf_range(.63,1.18)
			_tuft(bed,rise)
			if i%3==1:
				_pen_sprig(bed+side*rng.randf_range(.19,.39),rise)
	# Waxy broad leaves read at smaller screen scales amid the narrow grass.
	for fan: Vector3 in [Vector3(-4.56,1.89,.86),Vector3(-5.23,1.69,.57),Vector3(3.69,1.87,.72),
			Vector3(6.76,2.19,.83),Vector3(7.15,2.42,.49),Vector3(1.88,5.95,.79),Vector3(-2.69,7.64,.85),
			Vector3(-3.21,7.93,.64),Vector3(-5.66,9.66,.69),Vector3(-3.88,11.65,1.11),
			Vector3(-4.14,11.91,.73),Vector3(-6.60,12.26,.92),Vector3(4.09,9.40,.90),Vector3(4.68,9.66,.55)]:
		_leaf_fan(Vector2(fan.x,fan.y),fan.z)


func _pen_sprig(uv: Vector2, scale_m: float) -> void:
	if Roads.verge_distance(center+RIGHT*uv.x+NEAR*uv.y) < scale_m*.20:
		return
	var dark := WET_GREEN.lerp(MOSS,.36)
	for i in rng.randi_range(3,6):
		var root := _ground(uv+Vector2(rng.randf_range(-.15,.15),rng.randf_range(-.08,.08)),.018)
		var lean := rng.randf_range(-.54,.66)
		var h := scale_m*rng.randf_range(.25,.72)
		var left := Vector3(RIGHT.x,0,RIGHT.y)
		var bend := root+Vector3.UP*h*.72+left*lean*h*.47
		var tip := root+Vector3.UP*h+left*lean*h
		_tri(foliage,root,bend-left*.012,bend+left*.008,Vector3.UP,dark)
		_tri(foliage,bend-left*.012,tip,bend+left*.008,Vector3.UP,dark)


func _leaf_fan(uv: Vector2, size_m: float) -> void:
	if Roads.verge_distance(center+RIGHT*uv.x+NEAR*uv.y) < size_m*.70:
		return
	var foot := _ground(uv,.027)
	var count := rng.randi_range(7,10)
	var shift := rng.randf_range(-.4,.4)
	for i in count:
		var a := TAU*i/count + shift+rng.randf_range(-.14,.14)
		var radial := Vector3(cos(a),0,sin(a))
		var side := Vector3(-sin(a),0,cos(a))
		var length_m := size_m*rng.randf_range(.69,1.18)
		var broad := length_m*rng.randf_range(.14,.24)
		var lift := size_m*rng.randf_range(.48,.92)
		var ridge := foot+radial*length_m*.43+Vector3.UP*lift*.86
		var end := foot+radial*length_m+Vector3.UP*lift*.77
		var edge := PackedVector3Array([foot,foot+radial*length_m*.20+side*broad*.47+Vector3.UP*lift*.54,
			foot+radial*length_m*.46+side*broad+Vector3.UP*lift*.73,foot+radial*length_m*.59+side*broad*.57+Vector3.UP*lift*.83,
			foot+radial*length_m*.67+side*broad*.67+Vector3.UP*lift*.83,end,
			foot+radial*length_m*.60-side*broad*.83+Vector3.UP*lift*.83,foot+radial*length_m*.31-side*broad*.90+Vector3.UP*lift*.62])
		var tint := Color("#74954f").lerp(Color("#a0ae62"),rng.randf())
		var cool := WET_GREEN.lerp(Color("#668e5b"),.64)
		for j in edge.size():
			var face := tint if j<5 else cool
			var next := (j+1)%edge.size()
			var outer := SAGE if j in [3,4,5] else face
			var adjacent := SAGE if next in [3,4,5] else face
			_wash(foliage,ridge,edge[j],edge[next],Vector3.UP,tint,outer if j else WET_GREEN,adjacent if next else WET_GREEN)
		var vein := SAGE.lerp(PARCHED,.50)
		_wash(foliage,foot+Vector3.UP*.008,ridge+side*.016+Vector3.UP*.014,end+Vector3.UP*.01,Vector3.UP,WET_GREEN,vein,vein)


func _foreground_sill() -> void:
	# The remaining 4.7 metres of a second enclosure enter the near-left corner.
	# The open walking lane follows the other side of this planted bank.
	var hub := Vector2(-5.66,5.40)
	_slab(112.0,121.0,5.79,.74,.16,.41,Color("#9c9477"),true,hub)
	_slab(121.7,131.0,5.81,.88,.43,.62,Color("#819170"),true,hub)
	_slab(131.5,141.0,5.82,.86,.63,.53,Color("#9b9f80"),false,hub)
	_slab(142.2,149.1,5.78,.71,.37,.26,Color("#788971"),true,hub)
	_slab(151.6,159.0,5.84,.58,.21,.08,Color("#978965"),false,hub)
	for i in 24:
		var angle := deg_to_rad(rng.randf_range(111,161))
		var uv := hub+_ring_point(angle,rng.randf_range(5.96,6.46))
		_tuft(uv,rng.randf_range(.39,.74))
	for angle: float in [115.0,125.0,146.0]:
		var uv := hub+_ring_point(deg_to_rad(angle),6.21)
		_leaf_fan(uv,.71)
		_pen_sprig(uv+Vector2(.21,.09),.49)
	_path_flag(hub+_ring_point(deg_to_rad(155),5.23),Vector2(.32,.94),.38,.57,9)


func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, facing: Vector3, color: Color) -> void:
	_wash(tool,a,b,c,facing,color,color,color)


func _wash(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, facing: Vector3,
		ca: Color, cb: Color, cc: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	var corners := [a,b,c]
	var colors := [ca,cb,cc]
	if normal.dot(facing)<.0:
		normal = -normal
		corners = [a,c,b]
		colors = [ca,cc,cb]
	# The thin upper blades catch skylight on both sides. Keeping those normals
	# close together lets the illustrated wash follow the leaf, across its vein.
	if tool==foliage:
		normal=normal.lerp(Vector3.UP,.72).normalized()
	for i in 3:
		tool.set_normal(normal)
		tool.set_color(colors[i])
		tool.add_vertex(corners[i])

func _publish(parent: Node3D, tool: SurfaceTool, title: String) -> void:
	tool.index()
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = tool.commit()
	if tool == foliage:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
