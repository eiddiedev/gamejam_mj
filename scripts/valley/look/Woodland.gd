extends RefCounted

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Cover := preload("res://scripts/valley/look/GroundCover.gd")
const SURVEY := preload("res://scripts/valley/look/keep/woodland.glb")
const DISTANT := preload("res://scripts/valley/look/keep/woodland_distance.glb")
const BranchBark := preload("res://scripts/valley/look/field/woodland_branch.gdshader")
const Sprays := preload("res://scripts/valley/look/field/crown_sprays.gdshader")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const Sites := preload("res://scripts/valley/ValleyVigilSites.gd")
const Reeds := preload("res://scripts/valley/look/Reedbed.gd")
const BEDROCK := preload("res://scripts/valley/look/keep/outcrops.glb")
const STONE := preload("res://scripts/valley/look/outcrops.gdshader")
const CELL := 35.0
const TREE_MID_RANGE := 49.0
const TREE_FAR_RANGE := 105.0
const CANOPY_SHADER := preload("res://scripts/valley/look/distant_canopy.gdshader")
const CANOPY_ALBEDO := preload("res://scripts/valley/look/keep/far_canopy_albedo.png")
const CANOPY_NORMAL := preload("res://scripts/valley/look/keep/far_canopy_normals.jpg")
const TREE_TEXTURES := {
	"Trunk": [preload("res://scripts/valley/look/keep/bole_a.jpg"), preload("res://scripts/valley/look/keep/bole_n.jpg")],
	"Branch": [preload("res://scripts/valley/look/keep/crown_a.jpg"), preload("res://scripts/valley/look/keep/crown_n.jpg")],
	"Foliage": [preload("res://scripts/valley/look/keep/woodland_sprays.png")]
}

# These are the forest masses and talus belts seen on the atlas. Points are in
# atlas space so a sculpted camp or a bend in the river does not move with a seed.
const WOODS := [
	[96,753,82,138,20],[125,599,103,55,27],[235,615,122,46,18],[350,645,56,60,15],
	[476,664,77,76,21],[521,749,82,59,15],[525,886,68,115,20],[393,947,100,62,17],
	[125,960,91,68,15],[677,919,139,70,20],[811,860,72,95,12],[898,952,142,64,18],
	[1034,905,94,79,16],[1240,831,104,52,18],[1339,683,65,122,23],[1305,526,71,70,12],
	[871,432,103,57,18],[698,369,64,57,10],[621,242,83,40,12],[531,207,54,38,8]
]
# Surveyed transplants keep crowns clear of facilities and every salvage roll.
# Their original seed positions still control forest spacing and undergrowth.
const CAMP_EDGE_TREES := {
	Vector2i(325,658):Vector2(352,690), Vector2i(318,684):Vector2(355,712),
	Vector2i(420,926):Vector2(363,1010), Vector2i(435,948):Vector2(391,925),
	Vector2i(348,878):Vector2(312,965), Vector2i(266,637):Vector2(243,627),
	Vector2i(358,935):Vector2(358,996), Vector2i(307,949):Vector2(291,986),
	Vector2i(762,868):Vector2(799,883), Vector2i(769,845):Vector2(800,845),
	Vector2i(777,834):Vector2(799,834), Vector2i(811,817):Vector2(854,846),
	Vector2i(816,781):Vector2(825,826), Vector2i(843,804):Vector2(864,818),
	Vector2i(742,376):Vector2(757,413), Vector2i(680,317):Vector2(705,317),
	Vector2i(449,195):Vector2(432,221)
}
const FIXED_CANOPY := [
	Vector2(365,801),Vector2(424,776),Vector2(454,816),Vector2(348,878),
	Vector2(304,811),Vector2(299,737),Vector2(334,705),Vector2(395,657),Vector2(458,663)]
const LEDGES := [
	# x, y, spread along the outcrop, width of belt, number of groups, facies
	[356,771,67,18,9,0],[432,798,37,24,7,0],[457,856,52,25,8,0],[322,927,78,22,10,0],
	[273,710,62,27,10,0],[447,652,117,31,12,0],[207,595,105,35,12,0],
	[329,561,98,19,10,1],[518,539,74,24,9,1],[524,459,69,30,9,1],[268,456,72,24,8,1],
	[206,322,133,45,15,1],[413,367,96,21,8,1],[594,311,74,28,10,1],[650,503,61,32,8,1],
	[729,343,86,32,8,0],[986,823,73,31,9,0],[1262,756,51,26,7,0],[1325,571,60,30,8,0],
	[964,505,68,26,8,0],[799,225,93,28,11,2],[852,128,106,34,14,2],
	[710,99,105,38,11,2],[1049,146,79,21,10,2],[1181,112,82,29,12,2],[1216,224,72,38,8,2],
	[438,111,107,25,8,2]]
var rng:=RandomNumberGenerator.new()
var groups:Dictionary={}
var assets:Dictionary={}
var hulls:Dictionary={}
var blockers:StaticBody3D
var _watch_sight_points: PackedVector2Array = PackedVector2Array()
const CAM_XZ := Vector2(-0.601815, 0.798636) # Horizontal projection of FIELD_YAW (-37 deg)

func _build_watch_sight_points() -> void:
	_watch_sight_points.clear()
	for camp: Dictionary in Sites.CAMPS:
		var fire_w: Vector2 = Layout.pixels_to_world(camp.fire)
		_watch_sight_points.append(fire_w)
		for entry_px: Vector2 in camp.entries:
			var entry_w: Vector2 = Layout.pixels_to_world(entry_px)
			var dist := minf(22.0, fire_w.distance_to(entry_w))
			var dir := fire_w.direction_to(entry_w)
			var steps := maxi(1, int(ceilf(dist / 3.2)))
			for s in range(1, steps + 1):
				_watch_sight_points.append(fire_w + dir * (dist * float(s) / float(steps)))

func _blocks_watch_sightline(tree_pos: Vector2) -> bool:
	for s: Vector2 in _watch_sight_points:
		var rel := tree_pos - s
		var along := rel.dot(CAM_XZ)
		if along >= -2.5 and along <= 13.5:
			var perp := absf(rel.x * CAM_XZ.y - rel.y * CAM_XZ.x)
			if perp <= 4.2:
				return true
	return false


func build(parent:Node3D) -> void:
	rng.seed=882743
	var output:=Node3D.new()
	output.name="WoodlandEdgesAndRockShelf"
	parent.add_child(output)
	blockers=StaticBody3D.new()
	blockers.name="TrunksAndBedrock"
	blockers.collision_layer=1
	output.add_child(blockers)
	_load_samples()
	_build_watch_sight_points()
	var anchors:=PackedVector2Array()
	for pixel:Vector2 in FIXED_CANOPY:
		_plant(Layout.pixels_to_world(pixel),rng.randf_range(.51,.70),false,anchors)
	for belt:Array in WOODS:
		for i in int(belt[4])*3:
			var center:=Vector2(float(belt[0]),float(belt[1]))
			var local:=Vector2(rng.randfn(0,.54),rng.randfn(0,.51))
			if local.length()>1.04:
				continue
			var at:=Layout.pixels_to_world(center+local*Vector2(float(belt[2]),float(belt[3])))
			_plant(at,rng.randf_range(.38,.82),false,anchors)
	for i in 55:
		var px:=Vector2(rng.randf_range(404,1314),rng.randf_range(154,298))
		_plant(Layout.pixels_to_world(px),rng.randf_range(.24,.48),true,anchors)
	for belt:Array in LEDGES:
		_talus(belt)
	_shore_beds(Layout.river(),Layout.river_half_widths())
	_emit(output)


func _load_samples() -> void:
	var survey:=SURVEY.instantiate()
	for key:String in TREE_TEXTURES:
		var mesh:=survey.find_child(key,true,false) as MeshInstance3D
		var mat:=StandardMaterial3D.new()
		mat.albedo_texture=TREE_TEXTURES[key][0]
		mat.vertex_color_use_as_albedo=true
		mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mat.roughness=.94
		mat.metallic_specular=.12
		if key=="Foliage":
			var paint := ShaderMaterial.new()
			paint.shader = Sprays
			paint.set_shader_parameter("leaf_map", TREE_TEXTURES[key][0])
			assets[key]=[mesh.mesh,paint]
		elif key=="Branch":
			var bark := ShaderMaterial.new()
			bark.shader = BranchBark
			bark.set_shader_parameter("bark_color",TREE_TEXTURES[key][0])
			bark.set_shader_parameter("bark_normal",TREE_TEXTURES[key][1])
			assets[key]=[mesh.mesh,bark]
		else:
			mat.normal_enabled=true
			mat.normal_texture=TREE_TEXTURES[key][1]
			mat.normal_scale=.57
			assets[key]=[mesh.mesh,mat]
	survey.free()
	var distance:=DISTANT.instantiate()
	for pair in [["Trunk","DistantTrunk"],["Branch","DistantBranch"],["Foliage","DistantSprays"]]:
		var scan:=distance.find_child(pair[1],true,false) as MeshInstance3D
		assets["Far"+str(pair[0])]=[scan.mesh,assets[pair[0]][1]]
	distance.free()
	assets["Rushes"]=[Reeds.new().build(),null]
	var catalog:=Cover.catalog()
	var boulders:=BEDROCK.instantiate()
	for facies in 3:
		var mat:=ShaderMaterial.new()
		mat.shader=STONE
		mat.set_shader_parameter("rock_color",preload("res://scripts/valley/crossings/rock_face_03_diff.jpg"))
		mat.set_shader_parameter("stone_grain",preload("res://scripts/valley/crossings/rock_face_03_nor_gl.jpg"))
		mat.set_shader_parameter("moss",preload("res://scripts/valley/look/ground/moss_color.jpg"))
		mat.set_shader_parameter("snow",preload("res://scripts/valley/look/ground/frost_color.jpg"))
		mat.set_shader_parameter("field",preload("res://scripts/valley/look/ground/weathering.png"))
		mat.set_shader_parameter("facies",facies)
		for v in 3:
			var sample:=boulders.find_child("Bedrock"+str(v+1),true,false) as MeshInstance3D
			var mesh:Mesh=sample.mesh
			assets["Rock%d%d"%[facies,v]]=[mesh,mat]
			assets["FarRock%d%d"%[facies,v]]=[catalog[v].mesh,mat]
			if not hulls.has(v):
				hulls[v]=_support_points(mesh)
	boulders.free()
	for v in range(6,12):
		assets["Cover%d"%v]=[catalog[v].mesh,catalog[v].material]


func _support_points(mesh:Mesh) -> PackedVector3Array:
	var vertices:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var hull:=PackedVector3Array()
	for row in [-.84,0.,.84]:
		for j in 8:
			var a:=j*TAU/8.
			var direction:=Vector3(cos(a),row,sin(a))
			var furthest:=-INF
			var support:=Vector3.ZERO
			for v in vertices:
				if v.dot(direction)>furthest:
					furthest=v.dot(direction)
					support=v
			hull.append(support)
	return hull


func _plant(p:Vector2,size:float,bare:bool,trees:PackedVector2Array) -> void:
	var px:=Layout.world_to_pixels(p)
	var masks:=Relief.surface_weights_at(p)
	var h:=Relief.height_at(p)
	if (px-Vector2(1091,663)).length()<128. or ((px-Vector2(222,802))/Vector2(92,123)).length()<1.0:
		return
	if px.x<18 or px.x>1432 or px.y<30 or px.y>1050 or h<Relief.water_height_at(p)+.62:
		return
	if Roads.verge_distance(p)<maxf(1.5,size*4.0) or Relief.normal_at(p).y<.68:
		return
	if not bare and (masks.b>.33 or masks.r>.58):
		return
	for camp in Layout.camps():
		if Layout.pixels_to_world(camp).distance_squared_to(p)<35.0:
			return
	for planted in trees:
		if planted.distance_squared_to(p)<(size*8.4)**2:
			return
	trees.append(p)
	var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled_local(Vector3(size*rng.randf_range(.83,1.10),size*rng.randf_range(.92,1.18),size))
	var tree_pos := p
	var survey_point := Vector2i(px.round())
	if CAMP_EDGE_TREES.has(survey_point):
		tree_pos = Layout.pixels_to_world(CAMP_EDGE_TREES[survey_point])
	if _blocks_watch_sightline(tree_pos):
		return
	var t:=Transform3D(basis,Vector3(tree_pos.x,Relief.height_at(tree_pos)-.16,tree_pos.y))
	var tone:=Color.from_hsv(rng.randf_range(.17,.28),rng.randf_range(.025,.21),rng.randf_range(.72,.96))
	if not bare:
		_thicket(p, size, true)
	if Layout.in_wreck_clearing(Layout.world_to_pixels(tree_pos)):
		return
	_batch("Trunk",t,Color.WHITE)
	_batch("Branch",t,Color.WHITE)
	if not bare:
		_batch("Foliage",t,tone)
	var shape:=CylinderShape3D.new()
	shape.radius=size*.64
	shape.height=4.2*size
	var hit:=CollisionShape3D.new()
	hit.shape=shape
	hit.position=t.origin+Vector3.UP*shape.height*.5
	blockers.add_child(hit)


func _talus(belt:Array) -> void:
	var kind:=int(belt[5])
	var px:=Vector2(float(belt[0]),float(belt[1]))
	var strike:=rng.randf_range(-.55,.55)
	for i in int(belt[4]):
		var local:=Vector2(rng.randfn(0,.55),rng.randfn(0,.45))
		if local.length()>1:
			continue
		var p:=Layout.pixels_to_world(px+(local*Vector2(float(belt[2]),float(belt[3]))).rotated(strike))
		var spread:=rng.randf_range(.92,2.2)
		for member in rng.randi_range(3,7):
			var shift:=Vector2(rng.randfn(0,2.3),rng.randfn(0,.93)).rotated(strike)
			var at:=p+shift*spread
			var water:=Relief.water_height_at(at)
			var height:=Relief.height_at(at)
			var v:=rng.randi_range(0,2)
			var size:=rng.randf_range(.35,1.65)*spread
			if member==0:
				size*=1.35
			var sy:=rng.randf_range(.48,.93)*size
			var sx:=rng.randf_range(1.1,1.55)*size
			if height<water-.48 or Roads.verge_distance(at)<.25+sx*1.64:
				continue
			var atlas:=Layout.world_to_pixels(at)
			if ((atlas-Vector2(405,422))/Vector2(104,80)).length()<1.03 or ((atlas-Vector2(1091,663))/Vector2(146,112)).length()<1.0:
				continue
			if ((atlas-Vector2(218,807))/Vector2(94,109)).length()<1.0:
				continue
			if kind==2 and Relief.surface_weights_at(at).b<.30:
				continue
			var factor:=Vector3(sx,sy,size)
			var pitch:=rng.randf_range(-.16,.16)
			var yaw:=strike+rng.randf_range(-.55,.55)
			var roll:=rng.randf_range(-.19,.19)
			var heading:=Basis.from_euler(Vector3(pitch,yaw,roll))
			var t:=Transform3D(heading.scaled_local(factor),Vector3(at.x,height-.13*sy,at.y))
			_batch("Rock%d%d"%[kind,v],t,Color.WHITE)
			if sy>.57:
				var points:=PackedVector3Array()
				for vertex:Vector3 in hulls[v]:
					points.append(vertex*factor)
				var form:=ConvexPolygonShape3D.new()
				form.points=points
				var hit:=CollisionShape3D.new()
				hit.shape=form
				hit.transform=Transform3D(heading,t.origin)
				blockers.add_child(hit)
			if kind==0 and member%2==0:
				_thicket(at, .55, false)


func _thicket(p:Vector2,scale_factor:float,canopy:bool) -> void:
	var count:=rng.randi_range(16,39) if canopy else rng.randi_range(4,10)
	for i in count:
		var ang:=rng.randf_range(0,TAU)
		var loc:=p+Vector2(cos(ang),sin(ang))*rng.randf_range(.55,4.3)*scale_factor
		var h:=Relief.height_at(loc)
		if h<Relief.water_height_at(loc)-.06:
			continue
		var fern:=i%3!=0
		var id:=rng.randi_range(6,8) if fern else rng.randi_range(9,11)
		var size:=rng.randf_range(1.10,2.0) if fern else rng.randf_range(2.6,4.8)
		if Roads.verge_distance(loc) < size*(.48 if fern else .14):
			continue
		var b:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled_local(Vector3(size,size*rng.randf_range(.85,1.25),size))
		_batch("Cover%d"%id,Transform3D(b,Vector3(loc.x,h-.016,loc.y)),Color.WHITE)


func _batch(key:String,xf:Transform3D,tint:Color) -> void:
	var cell:=Vector2i(floori(xf.origin.x/CELL),floori(xf.origin.z/CELL))
	if key.begins_with("Cover"):
		var group_start:=6 if key.trim_prefix("Cover").to_int()<9 else 9
		key="Cover%d"%(group_start+posmod(cell.x*7+cell.y*13+group_start,3))
	if not groups.has(cell):
		groups[cell]={}
	if not groups[cell].has(key):
		groups[cell][key]=[]
	groups[cell][key].append([xf,tint])


func _emit(parent:Node3D) -> void:
	var distant_crowns: Array = []
	for cell:Vector2i in groups:
		var center:=Vector2(cell)*CELL+Vector2.ONE*CELL*.5
		var anchor:=Vector3(center.x,Relief.height_at(center),center.y)
		if groups[cell].has("Trunk"):
			var leaf_tints := {}
			for item: Array in groups[cell].get("Foliage", []):
				leaf_tints[item[0].origin] = item[1]
			for item: Array in groups[cell]["Trunk"]:
				var t: Transform3D = item[0]
				distant_crowns.append([t, leaf_tints.get(t.origin,Color.WHITE),
					Color(anchor.x,anchor.y+8.0,anchor.z,float(not leaf_tints.has(t.origin)))])
		for key:String in groups[cell]:
			var rows:Array=groups[cell][key]
			var info:Array=assets[key]
			var batch:=MultiMesh.new()
			batch.transform_format=MultiMesh.TRANSFORM_3D
			batch.use_colors=key=="Foliage"
			batch.mesh=info[0]
			batch.instance_count=rows.size()
			for i in rows.size():
				var t:Transform3D=rows[i][0]
				t.origin-=anchor
				batch.set_instance_transform(i,t)
				if batch.use_colors:
					batch.set_instance_color(i,rows[i][1])
			var piece:=MultiMeshInstance3D.new()
			piece.name="%s_%d_%d"%[key,cell.x,cell.y]
			piece.multimesh=batch
			piece.material_override=info[1]
			piece.position=anchor
			if key=="Trunk":
				piece.set_meta("occlusion_opaque",true)
			if assets.has("Far"+key):
				var rock := key.begins_with("Rock")
				var threshold := 44.0 if rock else TREE_MID_RANGE
				piece.visibility_range_end=threshold
				# On the first visible frame, separate ranges with hysteresis can both reject a tree.
				piece.visibility_range_end_margin = 2.5 if rock else 0.0
				var low:=MultiMesh.new()
				low.transform_format=MultiMesh.TRANSFORM_3D
				low.use_colors=batch.use_colors
				low.mesh=assets["Far"+key][0]
				low.instance_count=batch.instance_count
				for i in rows.size():
					var xf:Transform3D=rows[i][0]
					xf.origin-=anchor
					low.set_instance_transform(i,xf)
					if low.use_colors:
						low.set_instance_color(i,rows[i][1])
				var far:=MultiMeshInstance3D.new()
				far.name=piece.name+"_Distant"
				far.position=anchor
				far.multimesh=low
				far.material_override=info[1]
				if key=="Trunk":
					far.set_meta("occlusion_opaque",true)
				far.visibility_range_begin=threshold
				far.visibility_range_begin_margin = piece.visibility_range_end_margin
				far.visibility_range_end = 170.0 if rock else TREE_FAR_RANGE
				far.visibility_range_end_margin = 8.0 if rock else 0.0
				if rock or key == "Branch":
					far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if not rock:
					# The same center controls all tree surfaces and the atlas above.
					# Its extent includes crowns crossing the cell boundary and sloping ground.
					var bounds := AABB(Vector3(-34,-39,-34),Vector3(68,94,68))
					piece.custom_aabb = bounds
					far.custom_aabb = bounds
				parent.add_child(far)
			if key=="Rushes":
				piece.visibility_range_end=110.
				piece.visibility_range_end_margin=5.
				piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if key.begins_with("Cover"):
				piece.visibility_range_end=60.
				piece.visibility_range_end_margin=5.
				piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(piece)
	_distant_crowns(parent,distant_crowns)

func _distant_crowns(parent: Node3D, rows: Array) -> void:
	if rows.is_empty():
		return
	var material := ShaderMaterial.new()
	material.shader = CANOPY_SHADER
	material.set_shader_parameter("canopy_atlas",CANOPY_ALBEDO)
	material.set_shader_parameter("normal_atlas",CANOPY_NORMAL)
	material.set_shader_parameter("start_distance",TREE_FAR_RANGE)
	var quad := QuadMesh.new()
	quad.size = Vector2(32,32)
	quad.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = rows.size()
	var bounds := AABB()
	for i in rows.size():
		var t: Transform3D = rows[i][0]
		var local_bounds := t * AABB(Vector3(-17,-7,-17),Vector3(34,34,34))
		bounds = local_bounds if i == 0 else bounds.merge(local_bounds)
		batch.set_instance_transform(i,t)
		batch.set_instance_color(i,rows[i][1])
		batch.set_instance_custom_data(i,rows[i][2])
	var instance := MultiMeshInstance3D.new()
	instance.name = "DistantWoodlandCanopies"
	instance.multimesh = batch
	instance.custom_aabb = bounds
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

func _shore_beds(centerline:PackedVector2Array,widths:PackedFloat32Array) -> void:
	for i in range(1,centerline.size()-1):
		var p:=centerline[i]
		if p.y<273 or widths[i]<6.:
			continue
		var forward:=(centerline[i+1]-centerline[i-1]).normalized()
		var normal:=forward.orthogonal()
		for bank in [-1,1]:
			var wave:=sin(float(i)*.48+.53*bank)+.73*sin(float(i)*.19+bank)
			if wave<-.16:
				continue
			for j in 28:
				var lateral:=widths[i]*rng.randf_range(.63,1.58)*float(bank)
				var px:=p+normal*lateral+forward*rng.randfn(0,6.1)
				var at:=Layout.pixels_to_world(px)
				var y:=Relief.height_at(at)
				var relative:=y-Relief.water_height_at(at)
				if relative<-.50 or relative>.95:
					continue
				var size:=rng.randf_range(.64,1.41)
				if Roads.verge_distance(at)<size*.94:
					continue
				var rotation:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled_local(Vector3(size,size*rng.randf_range(.87,1.20),size))
				_batch("Rushes",Transform3D(rotation,Vector3(at.x,y,at.y)),Color.WHITE)
