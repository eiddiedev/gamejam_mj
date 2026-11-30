extends RefCounted

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const Cover := preload("res://scripts/valley/look/GroundCover.gd")
const Channel: JSON = preload("res://scripts/valley/keep_backwater.json")


static func build(parent:Node3D) -> void:
	var samples:=Cover.catalog()
	var groups:Dictionary={}
	var rng:=RandomNumberGenerator.new()
	rng.seed=7147
	var stations:Array=Channel.data
	# Reed beds establish on the inner edge of slower bends, broken by open slips
	# and higher gravel banks. Their bases can stand in the shallow water.
	for i in range(2,stations.size()-1,2):
		var p:=Vector2(stations[i][0],stations[i][1])
		var next:=Vector2(stations[i+1][0],stations[i+1][1])
		var forward:=(next-p).normalized()
		var side:=forward.orthogonal()
		for sign_i in [-1,1]:
			var rhythm:=sin(i*.23+float(sign_i))+cos(i*.43-float(sign_i)*2.0)
			if rhythm < -.44:
				continue
			for k in rng.randi_range(13,28):
				var shift:=float(sign_i)*(float(stations[i][2])*rng.randf_range(.73,1.77)+rng.randf_range(-2,2))
				var at:=Layout.pixels_to_world(p+side*shift+forward*rng.randfn(0,5.2))
				var height:=Relief.height_at(at)
				var above:=height-Relief.water_height_at(at)
				if above < -.40 or above > 1.12:
					continue
				var species:=9+rng.randi_range(0,2)
				var size:=Vector3(1.92,2.85,1.92)*rng.randf_range(.82,1.64)
				if above>.49 and rng.randf()<.24:
					species=rng.randi_range(0,2)
					size=Vector3.ONE*rng.randf_range(.19,.47)
				if Roads.verge_distance(at) >= size.x*.16:
					_add(groups,species,at,height-.015,size,rng)
	# Low broken flags and cobbles remain embedded in the courtyard walk.
	var center:=Layout.pixels_to_world(Vector2(1091,663))
	for route in Layout.routes():
		for i in range(1,route.size()-1,2):
			var at:=Layout.pixels_to_world(route[i])
			if ((at-center)/Vector2(38,27)).length()>1:
				continue
			var tangent:=(route[i+1]-route[i-1]).normalized()
			var shoulder:=tangent.orthogonal()
			for j in rng.randi_range(1,3):
				var v:=at+shoulder*rng.randf_range(-1.45,1.45)+tangent*rng.randf_range(-.50,.50)
				var h:=Relief.height_at(v)
				var scale:=rng.randf_range(1.8,3.5)
				_add(groups,3+rng.randi_range(0,2),v,h-.04,Vector3(scale,.45,scale*.82),rng)
	for i in 52:
		var a:=rng.randf_range(.09,TAU)
		var rad:=Vector2(141,108)*rng.randf_range(.94,1.12)
		var p:=Layout.pixels_to_world(Vector2(1091,663)+Vector2(cos(a),sin(a))*rad)
		if Roads.verge_distance(p)<.5:
			continue
		var h:=Relief.height_at(p)
		if h<Relief.water_height_at(p)-.16:
			continue
		for j in rng.randi_range(2,5):
			var loc:=p+Vector2(rng.randfn(0,.57),rng.randfn(0,.57))
			var sc:=rng.randf_range(.19,.63)
			if Roads.verge_distance(loc)>=sc*.25:
				_add(groups,rng.randi_range(0,2),loc,Relief.height_at(loc)-.05,Vector3(sc,sc*.7,sc),rng)
	for index:int in groups:
		var info:Dictionary=samples[index]
		var matrices:Array=groups[index]
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=info.mesh
		batch.instance_count=matrices.size()
		for i in matrices.size():
			batch.set_instance_transform(i,matrices[i])
		var visual:=MultiMeshInstance3D.new()
		visual.name="KeepBank"+str(index)
		visual.multimesh=batch
		visual.material_override=info.material
		if index>=6:
			visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(visual)


static func _add(groups:Dictionary,id:int,p:Vector2,h:float,size:Vector3,rng:RandomNumberGenerator) -> void:
	var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled_local(size)
	if not groups.has(id):
		groups[id]=[]
	groups[id].append(Transform3D(basis,Vector3(p.x,h,p.y)))
