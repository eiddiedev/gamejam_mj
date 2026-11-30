extends RefCounted

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
var stone:=SurfaceTool.new()
var rng:=RandomNumberGenerator.new()


func build(parent:Node3D) -> void:
	rng.seed=37337
	var material:=StandardMaterial3D.new()
	material.albedo_texture=preload("res://scripts/valley/crossings/rock_face_03_diff.jpg")
	material.normal_enabled=true
	material.normal_texture=preload("res://scripts/valley/crossings/rock_face_03_nor_gl.jpg")
	material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.cull_mode=BaseMaterial3D.CULL_BACK
	material.normal_scale=.44
	material.roughness=.87
	material.vertex_color_use_as_albedo=true
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	stone.set_material(material)
	# The floodplain road, the older northern road, and the branch up to the
	# hearth share one junction. Worn courses follow the surveyed dirt tracks.
	var roads := Layout.routes()
	_lane(roads[1].slice(89),4,.29)
	_lane(roads[2].slice(3,14),3,.18)
	var first_hero_flag := int(Layout.KEEP_APPROACH.data.hearth_paving[0])
	_lane(Layout.keep_approach().slice(0,first_hero_flag+1),3,.20)
	var result:=MeshInstance3D.new()
	result.name="SunkenCourtyardPaving"
	result.mesh=stone.commit()
	parent.add_child(result)


func _lane(sites:PackedVector2Array,rows:int,integrity:float) -> void:
	var spine:=Curve2D.new()
	for i in sites.size():
		var p:=Layout.pixels_to_world(sites[i])
		var prev:=Layout.pixels_to_world(sites[maxi(i-1,0)])
		var next:=Layout.pixels_to_world(sites[mini(i+1,sites.size()-1)])
		spine.add_point(p,(prev-next)*.12,(next-prev)*.12)
	var distance:=spine.get_baked_length()
	for row in rows:
		var t:=rng.randf_range(.03,.77)
		while t<distance:
			var size:=rng.randf_range(.68,1.44)
			var center:=spine.sample_baked(minf(t+.5*size,distance))
			var direction:=(spine.sample_baked(minf(t+size,distance))-spine.sample_baked(maxf(t-.19,0))).normalized()
			var side:=direction.orthogonal()
			var erosion:=.45*sin(t*.32-row*.49)+.26*cos(t*.78+row*.65)
			var edge:=absf(row+.5-rows*.5)/rows
			if erosion<integrity-.48*edge and rng.randf()>.07:
				var p:=center+side*((row+.5-rows*.5)*.61+rng.randf_range(-.05,.05))
				_flag(p,direction.rotated(rng.randf_range(-.065,.065)),size-.05,rng.randf_range(.49,.67))
			t+=size+.045


func _flag(center:Vector2,forward:Vector2,wide:float,deep:float) -> void:
	var sideways:=forward.orthogonal()
	var bevel:=rng.randf_range(.07,.18)
	var points:=PackedVector2Array([Vector2(-.5+bevel,-.5),Vector2(.5-bevel*.6,-.5),
		Vector2(.5,-.5+bevel),Vector2(.5,.5-bevel),Vector2(.5-bevel,.5),
		Vector2(-.5+bevel,.5),Vector2(-.5,.5-bevel*.5),Vector2(-.5,-.5+bevel)])
	var shade:=rng.randf_range(.56,.79)
	var warm:=rng.randf_range(.93,1.0)
	var color:=Color(shade*warm,shade,shade*.91)
	var coast:=rng.randf_range(.025,.073)
	var corners:=PackedVector3Array()
	var normals:=PackedVector3Array()
	for uv in points:
		var loc:=center+forward*(uv.x*wide)+sideways*(uv.y*deep)
		corners.append(Vector3(loc.x,Relief.height_at(loc)+coast+rng.randf_range(-.012,.012),loc.y))
		normals.append(Relief.normal_at(loc))
	var middle:=Vector3(center.x,Relief.height_at(center)+coast+.012,center.y)
	var n:=Relief.normal_at(center)
	for i in points.size():
		var j:=(i+1)%points.size()
		_vertex(middle,n,color)
		_vertex(corners[j],normals[j],color)
		_vertex(corners[i],normals[i],color)
		var down0:=corners[i]-Vector3.UP*.09
		var down1:=corners[j]-Vector3.UP*.09
		var outside:=(corners[i]-middle).normalized()
		for c:Vector3 in [corners[j],down1,corners[i],down1,down0,corners[i]]:
			_vertex(c,outside,color.darkened(.12))


func _vertex(p:Vector3,n:Vector3,c:Color) -> void:
	stone.set_normal(n)
	stone.set_color(c)
	stone.set_uv(Vector2(p.x,p.z)*.74)
	stone.add_vertex(p)
