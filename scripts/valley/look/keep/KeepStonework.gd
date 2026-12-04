extends RefCounted
## Coursed masonry contouring the bank. Only full-height sections carry merlons;
## gaps are cut on the two traversable alignments and at collapsed bays.
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Postern := preload("res://scripts/valley/look/keep/KeepPostern.gd")
const Court := preload("res://scripts/valley/look/keep/HearthCourt.gd")
const Roots := preload("res://scripts/valley/look/keep/ButtressRoots.gd")
const CENTER := Vector2(1091, 663)
const RADIUS := Vector2(141, 108)
var stone := SurfaceTool.new()
var body := StaticBody3D.new()
var wall_mat: Material
var rng := RandomNumberGenerator.new()
var close_routes := PackedVector2Array()


func build(parent: Node3D, material: Material) -> void:
	rng.seed = 2812
	wall_mat = material
	if wall_mat is ShaderMaterial:
		Postern.bind_pigments(wall_mat as ShaderMaterial)
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	stone.set_material(material)
	body.name = "MasonryFootings"
	body.collision_layer = 1
	parent.add_child(body)
	var mid := Layout.pixels_to_world(CENTER)
	for route: PackedVector2Array in Layout.routes():
		for px: Vector2 in route:
			var p := Layout.pixels_to_world(px)
			if p.distance_to(mid) < 55.0:
				close_routes.append(p)
	var sectors := 132
	for i in sectors:
		if i >= Postern.FIRST_BAY and i < Postern.END_BAY:
			continue
		var a := TAU*float(i)/sectors
		var b := TAU*float(i+1)/sectors
		var center_angle := (a+b)*.5
		var pa := _place(a)
		var pb := _place(b)
		var flat := Vector2((pa.x+pb.x)*.5,(pa.z+pb.z)*.5)
		if _road_distance(flat) < 3.45 or (center_angle > 1.05 and center_angle < 1.21) or (center_angle>.39 and center_angle<.91) or (center_angle>3.78 and center_angle<4.33):
			continue
		var h0 := _height(a)
		var h1 := _height(b)
		if absf(angle_difference(center_angle,5.48))<.192:
			# Each remaining masonry course ends in a broken step.
			h0=_height(center_angle)
			h1=h0 + .08*sin(i*2.7)
		var outer_a := Vector3(cos(a),0,sin(a)).normalized()
		var outer_b := Vector3(cos(b),0,sin(b)).normalized()
		_wall_bay(pa,pb,outer_a,outer_b,h0,h1,a,b)
		if i%3 == 0 and i%7 != 0 and minf(h0,h1)>3.0:
			var top_a := pa.lerp(pb,.12)
			var top_b := pa.lerp(pb,.84)
			top_a.y += lerpf(h0,h1,.12)
			top_b.y += lerpf(h0,h1,.84)
			_block(top_a,top_b,outer_a, .52, rng.randf_range(.47,.73))
		var breadth := pa.distance_to(pb)
		var raised := maxf(.65,minf(h0,h1))
		var block := BoxShape3D.new()
		block.size = Vector3(1.90,raised+.55,breadth+.08)
		var hit := CollisionShape3D.new()
		hit.shape = block
		hit.position = (pa+pb)*.5 + Vector3.UP*(raised*.5-.22)
		hit.rotation.y = atan2(pb.x-pa.x,pb.z-pa.z)
		body.add_child(hit)
	var step := TAU/sectors
	var middle := _place(Postern.AXIS_BAY*step)
	var gate_direction := _place((Postern.AXIS_BAY+.25)*step)-_place((Postern.AXIS_BAY-.25)*step)
	Postern.new().build(parent,middle,_place(Postern.FIRST_BAY*step),_place(Postern.END_BAY*step),gate_direction)
	# Masons built two heavy piers either side of the active channels; missing
	# wall sectors already determine the width of both southern approaches.
	for angle: float in [2.69,4.49,.20]:
		var p := _place(angle)
		var flat := Vector2(p.x,p.z)
		if _road_distance(flat)<3.9:
			continue
		_tower(p,angle)
	# Individual displaced stones fill the old inner lip of the curtain at the root plate.
	var stem := Layout.pixels_to_world(Roots.STEM)
	var radial := (stem-Layout.pixels_to_world(CENTER)).normalized()
	var course := radial.orthogonal()
	var fire_pit := Layout.pixels_to_world(Court.HEARTH_PIXEL)
	for i in 49:
		var p := stem+course*rng.randfn(.24,2.1)+radial*rng.randfn(-.6,.54)
		var grade := Relief.height_at(p)
		var tangent:=Vector3(course.x,0,course.y).rotated(Vector3.UP,rng.randf_range(-.85,.85))
		var out:=tangent.cross(Vector3.UP)
		var base:=Vector3(p.x,grade-rng.randf_range(.06,.15),p.y)
		var width:=rng.randf_range(.21,.48)
		var thickness := rng.randf_range(.15,.35)
		var height := rng.randf_range(.24,.54)
		if p.distance_to(fire_pit)>1.65+maxf(width,thickness):
			_block(base-tangent*width,base+tangent*width,out,thickness,height)
	_galleries(.39,.91,4)
	_galleries(3.78,4.33,4)
	_square_watch(1.69,5.5,2.45)
	_square_watch(5.15,7.1,2.85)
	_archway(Vector2(959,683), 2.98)
	_archway(Vector2(1097,557), 4.73)
	var visible := MeshInstance3D.new()
	visible.name = "RootBoundCurtain"
	visible.mesh = stone.commit()
	parent.add_child(visible)


func _place(a: float) -> Vector3:
	var radius := RADIUS * (1.0+.019*sin(a*3.0+.6)+.008*cos(a*7.0))
	var p := Layout.pixels_to_world(CENTER + Vector2(cos(a),sin(a))*radius)
	# Bend the short stretch on both sides of the postern around the hearth court.
	var postern_angle := TAU * Postern.AXIS_BAY / 132.
	var setback := 1. - smoothstep(.09, .32, absf(angle_difference(a, postern_angle)))
	p += Vector2(3.2, -3.5) * setback
	return Vector3(p.x, Relief.height_at(p)-.22, p.y)


func _height(a: float) -> float:
	var crown := 4.30 + .45*sin(a*3.0+.4) + .20*cos(a*6.0)
	var collapse := maxf(pow(maxf(0.0,cos(a-1.14)),20.0),pow(maxf(0.0,cos(a-3.61)),31.0))
	# The northeast curtain has subsided where the old tree took root in its core.
	var tree_gap := absf(angle_difference(a,5.48))
	var seam_index := 0 if tree_gap<.044 else (1 if tree_gap<.093 else (2 if tree_gap<.148 else 3))
	var losses := PackedFloat32Array([3.48,2.30,1.03,.0])
	var slumped := losses[seam_index]
	return maxf(.63,crown - 2.65*collapse - slumped)


func _road_distance(p: Vector2) -> float:
	var closest := INF
	for point in close_routes:
		closest = minf(closest,p.distance_squared_to(point))
	return sqrt(closest)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: PackedVector2Array) -> void:
	var normal := (c-a).cross(b-a).normalized()
	var corners := [a,b,c,d]
	for id: int in [0,1,2,0,2,3]:
		stone.set_normal(normal)
		stone.set_uv(uv[id])
		stone.add_vertex(corners[id])


func _band(pa: Vector3,pb: Vector3,na: Vector3,nb: Vector3,
		w0: float,w1: float,a0: float,b0: float,a1: float,b1: float,u: float,v: float) -> void:
	var corners := [pa+na*w0+Vector3.UP*a0, pb+nb*w0+Vector3.UP*b0,
		pb+nb*w1+Vector3.UP*b1,pa+na*w1+Vector3.UP*a1]
	_quad(corners[0],corners[1],corners[2],corners[3],PackedVector2Array([
		Vector2(u,-a0*.32),Vector2(v,-b0*.32),Vector2(v,-b1*.32),Vector2(u,-a1*.32)]))


func _wall_bay(a: Vector3,b: Vector3,na: Vector3,nb: Vector3,h0: float,h1: float,t0: float,t1: float) -> void:
	var u := t0*12.7
	var v := t1*12.7
	_band(a,b,na,nb,1.36,1.04,-.65,-.65,.80,.80,u,v)
	_band(a,b,na,nb,1.04,.85,.80,.80,h0-.30,h1-.30,u,v)
	_band(a,b,na,nb,.85,1.00,h0-.30,h1-.30,h0-.17,h1-.17,u,v)
	_band(a,b,na,nb,1.,.91,h0-.17,h1-.17,h0,h1,u,v)
	_band(b,a,-nb,-na,1.11,.79,-.65,-.65,h1-.19,h0-.19,-v,-u)
	_band(b,a,-nb,-na,.79,.86,h1-.19,h0-.19,h1,h0,-v,-u)
	var aa:=a+Vector3.UP*h0
	var bb:=b+Vector3.UP*h1
	var p0:=aa+na*.91
	var p1:=bb+nb*.91
	var p2:=bb-nb*.86
	var p3:=aa-na*.86
	_quad(p0,p1,p2,p3,PackedVector2Array([Vector2(u,0),Vector2(v,0),Vector2(v,.55),Vector2(u,.55)]))
	var ends:=PackedVector2Array([Vector2(0,1),Vector2(.6,1),Vector2(.6,0),Vector2(0,0)])
	_quad(a-na,a+na,aa+na*.91,aa-na*.86,ends)
	_quad(b+nb,b-nb,bb-nb*.86,bb+nb*.91,ends)


func _block(a: Vector3,b: Vector3,outward:Vector3,half:float,height:float) -> void:
	var width := a.distance_to(b)
	if width<.04: return
	var across := (b-a)/width
	var middle := (a+b)*.5
	var seed_phase:=sin(middle.x*.93+middle.z*1.77)
	var chips:=minf(half*.63,width*.19)
	var pts:=PackedVector2Array([Vector2(-width*.5+chips,-half),Vector2(width*.5-chips*.48,-half),
		Vector2(width*.5,-half+chips*.58),Vector2(width*.5,half-chips*1.39),
		Vector2(width*.5-chips*.84,half),Vector2(-width*.5+chips*.52,half),
		Vector2(-width*.5,half-chips*.55),Vector2(-width*.5,-half+chips*.88)])
	var base:=PackedVector3Array()
	var edge:=PackedVector3Array()
	var cap:=PackedVector3Array()
	var bv:=minf(.105,height*.29)
	for i in pts.size():
		var xy:=pts[i]
		var foot:=middle+across*xy.x+outward*xy.y
		var top:=foot+Vector3.UP*(height+.62*bv*sin(i*2.17+seed_phase*2.7))
		var towards:=((middle-foot)*Vector3(1,0,1)).normalized()
		base.append(foot)
		edge.append(top+towards*bv*.24-Vector3.UP*bv)
		cap.append(top+towards*bv)
	var top_center:=middle+Vector3.UP*(height+.03*bv)
	var uv:=PackedVector2Array([Vector2(0,0),Vector2(1,0),Vector2(1,.44),Vector2(0,.44)])
	for i in pts.size():
		var j:=(i+1)%pts.size()
		var face_dir := ((base[i]+base[j])*.5-middle)*Vector3(1,0,1)
		if (edge[j]-base[i]).cross(base[j]-base[i]).dot(face_dir)>0.0:
			_quad(base[i],base[j],edge[j],edge[i],uv)
			_quad(edge[i],edge[j],cap[j],cap[i],uv)
		else:
			_quad(base[j],base[i],edge[i],edge[j],uv)
			_quad(edge[j],edge[i],cap[i],cap[j],uv)
		var p0:=cap[i]
		var p1:=cap[j]
		var normal:=(p1-top_center).cross(p0-top_center).normalized()
		if normal.y < 0.0:
			p0=cap[j]
			p1=cap[i]
			normal=-normal
		for point:Vector3 in [top_center,p0,p1]:
			stone.set_normal(normal)
			stone.set_uv(Vector2(point.x,point.z))
			stone.add_vertex(point)


func _tower(p:Vector3,a:float) -> void:
	var sides:=14
	var radius:=2.0
	var h:=_height(a)+1.45
	for i in sides:
		var t0:=TAU*i/sides
		var t1:=TAU*(i+1)/sides
		var na:=Vector3(cos(t0),0,sin(t0))
		var nb:=Vector3(cos(t1),0,sin(t1))
		var pa:=p+na*radius
		var pb:=p+nb*radius
		_wall_bay(pa,pb,na,nb,h,h,t0*.15,t1*.15)
		if i%2==0:
			_block(pa+Vector3.UP*h,pb+Vector3.UP*h,(na+nb).normalized(),.46,.55)
	var hit:=CollisionShape3D.new()
	var shape:=CylinderShape3D.new()
	shape.radius=radius+1.0
	shape.height=h+.5
	hit.shape=shape
	hit.position=p+Vector3.UP*(h*.5-.1)
	body.add_child(hit)

func _archway(px:Vector2,a:float) -> void:
	var p:=Layout.pixels_to_world(px)
	var floor_y:=Relief.height_at(p)
	var origin:=Vector3(p.x,floor_y,p.y)
	var radial:=Vector3(cos(a),0,sin(a))
	var across:=Vector3(-sin(a),0,cos(a))
	var half_depth:=1.15
	var span:=3.8
	var spring:=2.5
	var uv:=PackedVector2Array([Vector2(0,0),Vector2(.35,0),Vector2(.35,.55),Vector2(0,.55)])
	for side:float in [-1.,1.]:
		var pier:=origin+across*side*(span+.54)
		var foot:=Relief.height_at(Vector2(pier.x,pier.z))
		var bottom:=Vector3(pier.x,foot-.25,pier.z)
		_block(bottom-across*.62,bottom+across*.62,radial,1.3,spring+floor_y-foot+.25)
		var cap:=Vector3(pier.x,floor_y+spring-.25,pier.z)
		_block(cap-across*.79,cap+across*.79,radial,1.5,.29)
		if _road_distance(Vector2(pier.x,pier.z))>2.3:
			var hit:=CollisionShape3D.new()
			var shape:=BoxShape3D.new()
			shape.size=Vector3(1.2,spring+.3,2.25)
			hit.shape=shape
			hit.position=bottom+Vector3.UP*(spring*.5)
			hit.rotation.y=atan2(radial.x,radial.z)
			body.add_child(hit)
	var tn:=15
	for i in tn:
		var t0:=PI*i/tn+.004
		var t1:=PI*(i+1)/tn-.004
		var rise:=3.0
		var rim:=.86 if i!=7 else 1.15
		var rim_points:=[Vector2(cos(t0)*span,sin(t0)*rise),Vector2(cos(t1)*span,sin(t1)*rise),
			Vector2(cos(t1)*(span+rim),sin(t1)*(rise+rim)),Vector2(cos(t0)*(span+rim),sin(t0)*(rise+rim))]
		var face:Array[Vector3]=[]
		var back:Array[Vector3]=[]
		for point:Vector2 in rim_points:
			var pos:=origin+across*point.x+Vector3.UP*(point.y+spring)
			face.append(pos+radial*half_depth)
			back.append(pos-radial*half_depth)
		_quad(face[0],face[1],face[2],face[3],uv)
		_quad(back[3],back[2],back[1],back[0],uv)
		for j in 4:
			var k:=(j+1)%4
			_quad(face[j],back[j],back[k],face[k],uv)

func _galleries(start:float,finish:float,count:int) -> void:
	for i in count:
		var a:=lerpf(start,finish,i/float(count))
		var b:=lerpf(start,finish,(i+1)/float(count))
		var pa:=_place(a)
		var pb:=_place(b)
		var radial:=Vector3(cos((a+b)*.5),0,sin((a+b)*.5))
		if _road_distance(Vector2(pa.x,pa.z))<4.8 or _road_distance(Vector2(pb.x,pb.z))<4.8:
			continue
		var mid:=(pa+pb)*.5
		var along:=pb-pa
		along.y=0
		var span:=along.length()
		along=along.normalized()
		var bottom:=minf(pa.y,pb.y)-.19
		mid.y=bottom
		_arc_panel(mid,along,radial,span*.5,1.1,1.70,2.05,4.43)
		_block(mid-along*span*.45+Vector3.UP*4.35,mid+along*span*.45+Vector3.UP*4.35,radial,1.21,.41)
		if i!=1:
			_block(mid-along*.15+Vector3.UP*4.7,mid+along*.83+Vector3.UP*4.7,radial,.63,.67)
		var track:=CollisionShape3D.new()
		var box:=BoxShape3D.new()
		box.size=Vector3(2.02,.54,span)
		track.shape=box
		track.position=mid+Vector3.UP*4.32
		track.rotation.y=atan2(along.x,along.z)
		body.add_child(track)
		_post_hit(pa,.68,3.5)


func _arc_panel(o:Vector3,along:Vector3,radial:Vector3,half:float,depth:float,
		spring:float,rise:float,top:float) -> void:
	var open:=half-.47
	var uv:=PackedVector2Array([Vector2(0,0),Vector2(.35,0),Vector2(.35,.48),Vector2(0,.48)])
	for dir_i in [-1.,1.]:
		var dir:=float(dir_i)
		var p:=o+along*dir*(half-.24)
		_block(p-along*.23,p+along*.23,radial,depth,top)
	var last:=o+along*open+Vector3.UP*spring
	for i in range(1,12):
		var a:=PI*i/11.
		var next:=o+along*(cos(a)*open)+Vector3.UP*(spring+sin(a)*rise)
		var high0:=last
		var high1:=next
		high0.y=o.y+top
		high1.y=o.y+top
		_quad(last+radial*depth,next+radial*depth,high1+radial*depth,high0+radial*depth,uv)
		_quad(next-radial*depth,last-radial*depth,high0-radial*depth,high1-radial*depth,uv)
		_quad(next+radial*depth,last+radial*depth,last-radial*depth,next-radial*depth,uv)
		# Narrow, protruding voussoirs introduce real rims, with a recessed soffit behind.
		var c:=o+Vector3.UP*spring
		var lip0:=last+(last-c).normalized()*.31
		var lip1:=next+(next-c).normalized()*.31
		var front:=radial*(depth+.075)
		_quad(last+front,next+front,lip1+front,lip0+front,uv)
		last=next


func _square_watch(a:float,height:float,radius:float) -> void:
	var p:=_place(a)
	if _road_distance(Vector2(p.x,p.z))<radius+3.5:
		return
	var yaw:=a+.13
	var right:=Vector3(cos(yaw),0,sin(yaw))
	var front:=Vector3(-sin(yaw),0,cos(yaw))
	_block(p-right*(radius+.23),p+right*(radius+.23),front,radius+.23,.70)
	_block(p-right*radius+Vector3.UP*.56,p+right*radius+Vector3.UP*.56,front,radius,height-.6)
	var upper:=p+Vector3.UP*(height-.12)
	_block(upper-right*(radius+.15),upper+right*(radius+.15),front,radius+.15,.33)
	upper.y+=.27
	for f:Vector3 in [right,front,-right,-front]:
		var tangent:=Vector3(-f.z,0,f.x)
		_arc_panel(upper+f*(radius-.41),tangent,f,radius-.40,.39,.78,1.40,2.65)
		if (f.dot(front)>.8 and height>6.0) or f.dot(right)>.8:
			continue
		for sign_i in [-1.,1.]:
			var c:=upper+f*(radius-.40)+tangent*float(sign_i)*(radius-.86)+Vector3.UP*2.61
			_block(c-tangent*.45,c+tangent*.45,f,.44,.71)
	_post_hit(p,radius,height+2.15)


func _post_hit(p:Vector3,r:float,height:float) -> void:
	var hit:=CollisionShape3D.new()
	var shape:=CylinderShape3D.new()
	shape.radius=r
	shape.height=height
	hit.shape=shape
	hit.position=p+Vector3.UP*(height*.5)
	body.add_child(hit)
