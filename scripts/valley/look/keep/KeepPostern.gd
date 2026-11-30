extends RefCounted
## A postern cut through the actual northeast curtain. All coordinates below
## are in metres, measured across the jambs, upward, and in toward the ward.
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const FIRST_BAY := 117
const END_BAY := 122
const AXIS_BAY := 118.5
const SPAN := 1.26
const SPRING := 1.50
const RISE := 1.25
const STONES := [Color("#8cabb4"),Color("#66808e"),Color("#adaa85"),Color("#809daa"),Color("#a7a879"),Color("#728c89")]
const GREENS := [Color("#667b60"),Color("#788b63"),Color("#4a6757")]
var origin: Vector3
var along: Vector3
var inward: Vector3
var surface := SurfaceTool.new()
var solid := PackedVector3Array()
var rng := RandomNumberGenerator.new()


const STONE_WASH := preload("res://scripts/valley/look/keep/ashen_slate_wash.jpg")
const WEATHER := preload("res://scripts/valley/look/keep/ashen_weather_mask.jpg")
var tile_shift := Vector2.ZERO


static func bind_pigments(material:ShaderMaterial) -> void:
	material.set_shader_parameter("stone_wash",STONE_WASH)
	material.set_shader_parameter("weather_mask",WEATHER)


func build(parent: Node3D, middle: Vector3, end_a: Vector3, end_b: Vector3, tangent: Vector3) -> void:
	rng.seed = 201378
	origin = middle
	origin.y = Relief.height_at(Vector2(middle.x,middle.z))
	along = Vector3(tangent.x,0,tangent.z).normalized()
	inward = Vector3(-along.z,0,along.x)
	var pigment := ShaderMaterial.new()
	pigment.shader=preload("res://scripts/valley/look/keep/etched_masonry.gdshader")
	bind_pigments(pigment)
	pigment.set_shader_parameter("separate_stones",true)
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(pigment)
	var left := (end_a-origin).dot(along)-.12
	var right := (end_b-origin).dot(along)+.12

	# Separate rubble cores and the finished sandstone surround. The wall
	# drops to a ragged pile on the right and climbs back to the old curtain.
	_wing(left,-1.73,0.02,PackedFloat32Array([1.42,2.08]))
	_wing(1.72,right,-.05,PackedFloat32Array([2.14,1.49,1.04,2.15,3.52]))
	for side: float in [-1.,1.]:
		var foot := _ground(side*(SPAN+.26),0.)-.13
		for j in 4:
			var low := lerpf(foot,SPRING,j*.25)
			var high := lerpf(foot,SPRING,(j+1)*.25)
			var outer := SPAN+.54+(.18 if j==0 else (.095 if j==3 else 0.)) + rng.randf_range(-.06,.05)
			_ashlar(minf(side*SPAN,side*outer),maxf(side*SPAN,side*outer),low,high,1.05+.08*int(j==3),-.96)
	var rings := 15
	for i in rings:
		var lo := i*PI/rings+.003
		var hi := (i+1)*PI/rings-.003
		var key := i==rings/2
		var rim := rng.randf_range(.35,.46) + (.18 if key else 0.)
		_voussoir(0.,SPRING,0.,SPAN,RISE,lo,hi,rim,1.15+(.09 if key else rng.randf_range(-.045,.05)),-.96)
	# Only a handful of the core stones remain over the springing.
	_ashlar(-2.01,-1.29,SPRING+.01,SPRING+.46,.82,-.85)
	_ashlar(1.26,1.99,SPRING+.01,SPRING+.37,.79,-.91)
	_buried_crown()
	_threshold()
	_rear_remnant()
	# A seam of humus caught in the arch and two patches on the collapsed
	# shoulders. A few stalks fall over the front face into the joints.
	_moss_arc(-.05,SPRING,.12,SPAN+.45,RISE+.42,.21,1.49)
	_ivy(.41,3.08,1.18,.87,7)
	_ivy(.24,3.09,1.16,.60,5)
	_ivy(-1.12,2.80,1.16,.82,6)
	_ivy(-1.39,2.55,1.15,.61,5)
	_ivy(right-.36,_ground(right-.36,0.)+3.03,.90,.91,7)

	var visible := MeshInstance3D.new()
	visible.name = "RuinedPosternAndMoss"
	visible.mesh = surface.commit()
	parent.add_child(visible)
	var body := StaticBody3D.new()
	body.name = "PosternJambsAndThreshold"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(solid)
	var hit := CollisionShape3D.new()
	hit.shape = shape
	body.add_child(hit)
	parent.add_child(body)


func _point(x: float, y: float, z: float) -> Vector3:
	return origin + along*x + inward*(z+.010*x*x) + Vector3.UP*y


func _ground(x: float,z: float) -> float:
	var p := _point(x,0,z)
	return Relief.height_at(Vector2(p.x,p.z))-origin.y


func _wing(left: float,right: float,z: float,profile: PackedFloat32Array) -> void:
	# Stagger the broken headers. Successive courses may disappear, exposing
	# a broad ledge rather than a row of battlements.
	var course := .44
	for j in 9:
		var x := left
		while x < right-.045:
			var width := rng.randf_range(.75,1.27)
			if is_equal_approx(x,left) and j%2==1:
				width *= .57
			var end := minf(x+width,right)
			if right-end < .24: end=right
			var t := clampf(((x+end)*.5-left)/(right-left),0.,1.)*(profile.size()-1)
			var k := mini(floori(t),profile.size()-2)
			var crown := lerpf(profile[k],profile[k+1],t-k)
			var low := -.19 + j*course
			var grade := _ground((x+end)*.5,z)
			if low < crown-.14:
				var high := minf(crown+rng.randf_range(-.08,.035),low+course)
				_ashlar(x+.008,end-.008,grade+low,grade+high,z+.85+rng.randf_range(-.07,.06),z-.82)
			x = end


func _ashlar(x0: float,x1:float,y0:float,y1:float,front:float,back:float) -> void:
	var w:=x1-x0
	var h:=y1-y0
	if w<.05 or h<.05:return
	var chip := minf(w*.18,h*.33)
	var pts := PackedVector2Array([Vector2(x0+chip*.57,y0),Vector2(x1-chip,y0+.015),
		Vector2(x1,y0+chip*.48),Vector2(x1-.013,y1-chip*.66),Vector2(x1-chip*.61,y1),
		Vector2(x0+chip*rng.randf_range(.6,1.65),y1-.025),Vector2(x0,y1-chip),Vector2(x0+.014,y0+chip*.48)])
	_dressed_piece(pts,front,back,.035,STONES[rng.randi_range(0,STONES.size()-1)])


func _voussoir(cx:float,cy:float,z:float,rx:float,ry:float,a:float,b:float,
		rim:float,front:float,back:float) -> void:
	var center := Vector2(cx,cy)
	var inner := Vector2(rx,ry)
	var outer := inner+Vector2(rim,rim)
	var pts := PackedVector2Array([center+Vector2(cos(a),sin(a))*inner,
		center+Vector2(cos(b),sin(b))*inner,center+Vector2(cos(b),sin(b))*(outer-Vector2(.08,.08)),
		center+Vector2(cos(b-.033),sin(b-.033))*outer,
		center+Vector2(cos(a+.022),sin(a+.022))*outer,center+Vector2(cos(a),sin(a))*(outer-Vector2(.055,.055))])
	_dressed_piece(pts,z+front,z+back,.029,STONES[rng.randi_range(0,STONES.size()-1)].lightened(.085))


func _dressed_piece(pts:PackedVector2Array,front:float,back:float,bevel:float,col:Color) -> void:
	var center := Vector2.ZERO
	for pt:Vector2 in pts: center+=pt
	center/=pts.size()
	var hub:=_point(center.x,center.y,(front+back)*.5)
	tile_shift=Vector2(sin(center.x*8.11+center.y*.64),cos(center.y*5.67+center.x*.81))*4.22
	var lip:=PackedVector3Array()
	var face:=PackedVector3Array()
	var rear:=PackedVector3Array()
	for pt:Vector2 in pts:
		var rim:=pt.move_toward(center,bevel)
		lip.append(_point(pt.x,pt.y,front-bevel))
		face.append(_point(rim.x,rim.y,front))
		rear.append(_point(pt.x,pt.y,back))
	var front_center:=_point(center.x,center.y,front)
	var rear_center:=_point(center.x,center.y,back)
	for i in pts.size():
		var j:=(i+1)%pts.size()
		_tri(front_center,face[i],face[j],inward,col,true)
		_tri(rear_center,rear[j],rear[i],-inward,col.darkened(.07),true)
		var outward:Vector3=(lip[i]+lip[j]+rear[j]+rear[i])*.25-hub
		_tri(lip[i],rear[i],rear[j],outward,col.darkened(.045),true)
		_tri(lip[i],rear[j],lip[j],outward,col.darkened(.045),true)
		_tri(lip[i],lip[j],face[j],outward.normalized()+inward,col.lightened(.025),true,.50)
		_tri(lip[i],face[j],face[i],outward.normalized()+inward,col.lightened(.025),true,.50)


func _threshold() -> void:
	# Embedded sandstone treads follow the bank. A shallow continuous ramp
	# over their 4–9 cm lips lets the walking capsule cross in either direction.
	var stops := PackedFloat32Array([2.26,1.84,1.26,.67,-.65,-1.20])
	var lifts := PackedFloat32Array([.015,.045,.077,.105,.063,.012])
	for i in range(stops.size()-1):
		var z0:=stops[i]
		var z1:=stops[i+1]
		var spread:=1.03+(1.-i*.18)*.19
		var left:=_point(-spread,_ground(-spread,z0)+lifts[i],z0)
		var right:=_point(spread,_ground(spread,z0)+lifts[i],z0)
		var left_back:=_point(-spread,_ground(-spread,z1)+lifts[i+1],z1)
		var right_back:=_point(spread,_ground(spread,z1)+lifts[i+1],z1)
		_tri(left,right,right_back,Vector3.UP,Color("#788780"),true)
		_tri(left,right_back,left_back,Vector3.UP,Color("#788780"),true)
		if i<3:
			var top_col:=Color("#91a08d")
			var lip0:=left+Vector3.UP*.019
			var lip1:=right+Vector3.UP*.019
			_tri(lip0,lip1,right.lerp(right_back,.13)+Vector3.UP*.018,Vector3.UP,top_col,false)
			_tri(lip0,right.lerp(right_back,.13)+Vector3.UP*.018,left.lerp(left_back,.13)+Vector3.UP*.018,Vector3.UP,top_col,false)


func _buried_crown() -> void:
	# The dressed front ring survives, but the rear half lies under collapsed
	# rubble, soil and a continuous lip of hanging turf. Its ragged outline
	# runs across the joints instead of repeating each radial voussoir.
	var samples:=[Vector4(.05,-.16,.70,.14),Vector4(.28,.20,.82,.30),
		Vector4(.55,.42,1.04,.23),Vector4(.77,.23,.69,.44),
		Vector4(1.07,.46,.95,.52),Vector4(1.31,.23,.87,.41),
		Vector4(1.58,.07,.58,.26),Vector4(1.87,.04,.76,.17),
		Vector4(2.12,.25,.65,.28),Vector4(2.40,-.13,.38,.19),
		Vector4(2.65,-.30,.18,.06)]
	for i in samples.size()-1:
		var a:Vector4=samples[i]
		var b:Vector4=samples[i+1]
		var lf:=_roof_point(a.x,a.z,a.w*.30)
		var rf:=_roof_point(b.x,b.z,b.w*.30)
		var lc:=_roof_point(a.x,a.y,a.w)
		var rc:=_roof_point(b.x,b.y,b.w)
		var lb:=_roof_point(a.x,-1.00,a.w*.56)
		var rb:=_roof_point(b.x,-1.00,b.w*.56)
		var green:Color=GREENS[i%3]
		var stale:Color=Color("#9a8866") if i==7 or i==8 else green
		_tri(lf,rf,rc,Vector3.UP,stale,false,.91)
		_tri(lf,rc,lc,Vector3.UP,green,false,.91)
		_tri(lc,rc,rb,Vector3.UP,green,false,.91)
		_tri(lc,rb,lb,Vector3.UP,stale,false,.91)
		_tri(lf,lf-Vector3.UP*.17,rf-Vector3.UP*.16,inward,Color("#524e39"),false,.74)
		_tri(lf,rf-Vector3.UP*.16,rf,inward,Color("#616347"),false,.74)
		_tri(lb,rb,rb-Vector3.UP*.22,-inward,Color("#485744"),false,.76)
		_tri(lb,rb-Vector3.UP*.22,lb-Vector3.UP*.22,-inward,Color("#525e46"),false,.76)
	for mark:Vector3 in [Vector3(.41,.39,.51),Vector3(.67,.53,.69),Vector3(1.29,.26,.44),Vector3(2.24,.02,.39)]:
		var base:=_roof_point(mark.x,mark.y,.14)
		for j in 7:
			var a:=j*TAU/7.
			var tip:=base+along*cos(a)*mark.z*.32+inward*sin(a)*mark.z*.27+Vector3.UP*mark.z*rng.randf_range(.25,.58)
			var root0:=base+along*(.03*cos(a)-.032)
			_tri(root0,root0+along*.062,tip,inward,GREENS[j%3],false,.96)


func _roof_point(angle:float,depth:float,rise:float) -> Vector3:
	return _point(cos(angle)*(SPAN+.51+rise*.25),SPRING+sin(angle)*(RISE+.51)+rise,depth)


func _rear_remnant() -> void:
	var x:=2.05
	var z:=-5.62
	var grade:=_ground(x,z)
	for j in 3:
		_ashlar(x+.81,x+1.31,grade-.12+j*.44,grade+.31+j*.44,z+.30,z-.38)
	for j in 2:
		_ashlar(x-1.43,x-.86,grade-.16+j*.32,grade+.15+j*.32,z+.28,z-.41)
	for j in 6:
		var a:=j*PI/13.
		_voussoir(x,grade+1.18,z,.86,.94,a+.008,a+PI/13.-.008,.29,.35,-.39)
	_ashlar(x+1.31,x+2.21,grade-.18,grade+.43,z+.24,z-.32)
	_ashlar(x+1.27,x+1.93,grade+.42,grade+.82,z+.22,z-.35)
	_ivy(x+.81,grade+1.80,z+.37,.54,5)


func _moss_arc(cx:float,cy:float,z:float,rx:float,ry:float,start:float,finish:float) -> void:
	for i in 14:
		var a:=lerpf(start,finish,i/14.)
		var b:=lerpf(start,finish,(i+1)/14.)
		var p:=_point(cx+cos(a)*rx,cy+sin(a)*ry+.045,z+rng.randf_range(-.06,.04))
		var q:=_point(cx+cos(b)*rx,cy+sin(b)*ry+.045,z+.08)
		var near:=inward*rng.randf_range(.40,.77)
		_tri(p,q,q+near,Vector3.UP,GREENS[i%3],false,.94)
		_tri(p,q+near,p+near,Vector3.UP,GREENS[i%3],false,.94)


func _ivy(x:float,y:float,z:float,length_m:float,count:int) -> void:
	var p:=_point(x,y,z+.02)
	for i in count:
		var direction:=1. if i%2==0 else -1.
		var t:=(i+1)/float(count)
		var q:=_point(x+.065*sin(t*6.)+.04*t,y-length_m*t,z+.035+.016*sin(t*PI))
		_tri(p-along*.012,p+along*.012,q+along*.009,inward,GREENS[2],false,.94)
		_tri(p-along*.012,q+along*.009,q-along*.009,inward,GREENS[2],false,.94)
		var mid:=q+along*direction*.084-Vector3.UP*.025+inward*.016
		var tip:=q+along*direction*rng.randf_range(.11,.19)-Vector3.UP*rng.randf_range(.08,.15)
		var bulb:=mid+Vector3.UP*.060
		_tri(q,bulb,tip,inward,GREENS[i%3],false,.94)
		_tri(q,tip,mid-Vector3.UP*.042,inward,GREENS[(i+1)%3],false,.94)
		p=q


func _tri(a:Vector3,b:Vector3,c:Vector3,normal_hint:Vector3,tint:Color,collide:bool,kind:float=0.) -> void:
	var normal:=(c-a).cross(b-a)
	if normal.length_squared()<.00000001:return
	if normal.dot(normal_hint)<0:
		var swap:=b
		b=c
		c=swap
		normal=-normal
	normal=normal.normalized()
	for pt:Vector3 in [a,b,c]:
		surface.set_normal(normal)
		surface.set_color(tint)
		var local:=pt-origin
		var coords:=Vector2(local.dot(along),-local.y)
		if absf(normal.y)>.67:
			coords=Vector2(local.dot(along),local.dot(inward))
		elif absf(normal.dot(inward))<.52:
			coords.x=local.dot(inward)
		surface.set_uv(coords*.48+tile_shift)
		surface.set_uv2(Vector2(kind,0.))
		surface.add_vertex(pt)
		if collide:solid.append(pt)
