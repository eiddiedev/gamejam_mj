extends Node3D

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Flags := preload("res://scripts/valley/look/keep/KeepFlagstones.gd")
const HearthCourt := preload("res://scripts/valley/look/keep/HearthCourt.gd")
const Bank := preload("res://scripts/valley/look/keep/KeepBank.gd")
const Mason := preload("res://scripts/valley/look/keep/KeepStonework.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const BranchBark := preload("res://scripts/valley/look/field/woodland_branch.gdshader")
const Sprays := preload("res://scripts/valley/look/field/crown_sprays.gdshader")
const Rootwork := preload("res://scripts/valley/look/keep/ButtressRoots.gd")
const OAK := preload("res://scripts/valley/look/keep/tripo/ruin_oak.glb")
const DEAD := preload("res://scripts/valley/look/keep/deadking_tree.glb")
const BANK := preload("res://scripts/valley/look/keep/grove.glb")
const BARK := preload("res://scripts/valley/look/keep/withering_bark.gdshader")
# Replant these four canopy trees away from the bridge lamp and ferry stores.
const GROVE_TRANSPLANTS := {
	Vector2i(350,856):Vector2(314,848), Vector2i(372,843):Vector2(403,864),
	Vector2i(354,866):Vector2(419,910), Vector2i(377,926):Vector2(396,938)
}
const MATERIALS := {
	"wall":[preload("res://scripts/valley/look/keep/mossy_stone_wall_color.jpg"),preload("res://scripts/valley/look/keep/mossy_stone_wall_normal.jpg")],
	"RootCollar":[preload("res://scripts/valley/look/keep/rootcollar_a.jpg"),preload("res://scripts/valley/look/keep/rootcollar_n.jpg")],
	"DriftTimber":[preload("res://scripts/valley/look/keep/timber_a.jpg"),preload("res://scripts/valley/look/keep/timber_n.jpg")],
	"GroveTrunk":[preload("res://scripts/valley/look/keep/grove_trunk_a.jpg"),preload("res://scripts/valley/look/keep/grove_trunk_n.jpg")],
	"GroveBranches":[preload("res://scripts/valley/look/keep/grove_branch_a.jpg"),preload("res://scripts/valley/look/keep/grove_branch_n.jpg")],
	"GroveLeaves":[preload("res://scripts/valley/look/keep/grove_leaf_a.png"),preload("res://scripts/valley/look/keep/grove_leaf_n.jpg")]
}
@export var bank_groves := true
var palette: Dictionary = {}
var samples: Dictionary = {}


func _ready() -> void:
	name="WitheredRootKeep"
	for id:String in MATERIALS:
		var mat:=StandardMaterial3D.new()
		mat.albedo_texture=MATERIALS[id][0]
		mat.normal_enabled=true
		mat.normal_texture=MATERIALS[id][1]
		mat.normal_scale=.68 if id=="wall" else .57
		mat.roughness=.93
		mat.metallic_specular=.12
		mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		palette[id]=mat
		if id=="GroveLeaves":
			var paint := ShaderMaterial.new()
			paint.shader = Sprays
			paint.set_shader_parameter("leaf_map", MATERIALS[id][0])
			paint.set_shader_parameter("cut", .44)
			palette[id]=paint
			continue
		if id=="GroveBranches":
			var branch := ShaderMaterial.new()
			branch.shader = BranchBark
			branch.set_shader_parameter("bark_color",MATERIALS[id][0])
			branch.set_shader_parameter("bark_normal",MATERIALS[id][1])
			palette[id]=branch
			continue
		if id=="wall":
			var masonry := ShaderMaterial.new()
			masonry.shader = preload("res://scripts/valley/look/keep/etched_masonry.gdshader")
			palette[id] = masonry
		if id == "RootCollar":
			var wood := ShaderMaterial.new()
			wood.shader=BARK
			wood.set_shader_parameter("bark_color",MATERIALS[id][0])
			wood.set_shader_parameter("bark_normal",MATERIALS[id][1])
			wood.set_shader_parameter("weathered",.66)
			wood.set_shader_parameter("living_fissures",preload("res://scripts/valley/look/keep/jolcham_oak_bark_01_color.jpg"))
			wood.set_shader_parameter("ridged_base",.0)
			palette[id]=wood
	for lib:PackedScene in [DEAD,BANK]:
		var atlas:=lib.instantiate()
		for mesh: MeshInstance3D in atlas.find_children("*","MeshInstance3D",true,false):
			samples[String(mesh.name)]=mesh.mesh
		atlas.free()
	Mason.new().build(self,palette.wall)
	var origin:=_grounded(Rootwork.STEM)
	origin.y-=.32
	var oak := OAK.instantiate() as Node3D
	oak.name = "TripoAncientOak"
	oak.position = origin
	# Open the view from the water gate to the northern flag span.
	oak.rotation.y = deg_to_rad(-148.6)
	var tree_paint := ShaderMaterial.new()
	tree_paint.shader = preload("res://scripts/valley/look/keep/ink_oak.gdshader")
	tree_paint.set_shader_parameter("pigment", preload("res://scripts/valley/look/keep/tripo/ruin_oak_AncientOakBark.jpg"))
	tree_paint.set_shader_parameter("relief", preload("res://scripts/valley/look/keep/tripo/ruin_oak_AncientOakRelief.jpg"))
	for limb: MeshInstance3D in oak.find_children("*", "MeshInstance3D", true, false):
		var pieces := spread_oak(limb.mesh)
		limb.mesh = pieces[0]
		limb.material_override = tree_paint
		limb.set_meta("occlusion_opaque",true)
		var branches := MeshInstance3D.new()
		branches.name = "AncientOakOverhang"
		branches.mesh = pieces[1]
		branches.material_override = tree_paint
		branches.transform = limb.transform
		branches.set_meta("reveal_only_from_below",true)
		limb.get_parent().add_child(branches)
	add_child(oak)
	Rootwork.build(self,samples.RootCollar,palette.RootCollar)
	_fallen_timber()
	Bank.build(self)
	Flags.new().build(self)
	HearthCourt.new().build(self)
	var trunk:=StaticBody3D.new()
	trunk.name="AncientHeartwood"
	trunk.position=origin
	add_child(trunk)
	_cylinder(trunk,2.02,8.9)
	if bank_groves:
		_broadleaf_pockets()

func spread_oak(source: Mesh) -> Array[ArrayMesh]:
	var trunk := ArrayMesh.new()
	var branches := ArrayMesh.new()
	const HEIGHT_SCALE := 1.46
	const BASE_SPREAD := 1.13
	const CROWN_SPREAD := 2.02
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var can_overhang := PackedByteArray()
		can_overhang.resize(vertices.size())
		for i in vertices.size():
			var p := vertices[i]
			# Start the stretch above the buttress roots, where the footpath
			# meets the trunk. The upper branches fan out over the courtyard.
			var t := clampf((p.y-1.2)/5.4,0.,1.)
			var spread := lerpf(BASE_SPREAD,CROWN_SPREAD,t*t*(3.-2.*t))
			var spread_rate := (CROWN_SPREAD-BASE_SPREAD)*6.*t*(1.-t)/5.4
			var lean := -.12*maxf(p.y-1.2,0.)
			var tangent_y := Vector3(spread_rate*p.x,HEIGHT_SCALE,
				spread_rate*p.z+(-.12 if p.y>1.2 else 0.))
			var deformation := Basis(Vector3(spread,0,0),tangent_y,Vector3(0,0,spread))
			vertices[i] = Vector3(p.x*spread,p.y*HEIGHT_SCALE,p.z*spread+lean)
			# Split outside the leaning heartwood. The cut follows existing triangles
			# so both pieces keep the same skin, normals and UVs.
			can_overhang[i] = int(p.y > 2.55 and p.x*p.x+p.z*p.z > 2.35*2.35)
			if not normals.is_empty():
				normals[i] = (deformation.inverse().transposed()*normals[i]).normalized()
			if not tangents.is_empty():
				var j := i*4
				var tangent := (deformation*Vector3(tangents[j],tangents[j+1],tangents[j+2])).normalized()
				tangents[j] = tangent.x
				tangents[j+1] = tangent.y
				tangents[j+2] = tangent.z
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var bole_triangles := PackedInt32Array()
		var branch_triangles := PackedInt32Array()
		for i in range(0,indices.size(),3):
			var a := indices[i]
			var b := indices[i+1]
			var c := indices[i+2]
			if can_overhang[a] and can_overhang[b] and can_overhang[c]:
				branch_triangles.append_array(PackedInt32Array([a,b,c]))
			else:
				bole_triangles.append_array(PackedInt32Array([a,b,c]))
		arrays[Mesh.ARRAY_INDEX] = bole_triangles
		trunk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		arrays[Mesh.ARRAY_INDEX] = branch_triangles
		branches.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return [trunk,branches]


func _grounded(pixel:Vector2) -> Vector3:
	var at:=Layout.pixels_to_world(pixel)
	return Vector3(at.x,Relief.height_at(at),at.y)


func _place(id:String,t:Transform3D) -> void:
	var piece:=MeshInstance3D.new()
	piece.name=id
	piece.mesh=samples[id]
	piece.material_override=palette[id]
	piece.transform=t
	add_child(piece)


func _cylinder(parent:Node3D,r:float,h:float) -> void:
	var shape:=CylinderShape3D.new()
	shape.radius=r
	shape.height=h
	var col:=CollisionShape3D.new()
	col.shape=shape
	col.position.y=h*.5
	parent.add_child(col)


func _fallen_timber() -> void:
	for site in [[1220,710,1.16,1.36],[1203,579,.45,1.80],[1036,735,-.54,1.32],[891,650,.22,1.55],[567,827,-.31,1.12]]:
		var p:=_grounded(Vector2(site[0],site[1]))
		var t:=float(site[3])
		_place("DriftTimber",Transform3D(Basis(Vector3.UP,float(site[2])).scaled(Vector3(t,t*.74,t)),p))


func _broadleaf_pockets() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=9157
	var clusters:=[
		Vector2(119,591),Vector2(179,638),Vector2(336,641),Vector2(487,686),Vector2(551,732),
		Vector2(349,856),Vector2(485,786),Vector2(370,754),Vector2(393,920),Vector2(175,951),Vector2(573,903),Vector2(794,927),Vector2(927,874),
		Vector2(1220,803),Vector2(1311,690),Vector2(1296,528),Vector2(877,452),Vector2(1274,770),Vector2(1196,488),Vector2(868,804)]
	var groves:Dictionary={}
	var roots:=StaticBody3D.new()
	roots.name="BroadleafTrunks"
	add_child(roots)
	for anchor:Vector2 in clusters:
		for j in rng.randi_range(7,15):
			var p:=anchor+Vector2(rng.randfn(0,17),rng.randfn(0,12))
			var f:=Layout.pixels_to_world(p)
			var mask:=Relief.surface_weights_at(f)
			var h:=Relief.height_at(f)
			if mask.b>.30 or mask.r>.58 or h < Relief.water_height_at(f)+.82:
				continue
			if Roads.verge_distance(f)<2.9:
				continue
			var scale_factor:=rng.randf_range(1.24,2.18)
			var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(scale_factor,scale_factor*rng.randf_range(.93,1.10),scale_factor))
			var planted := Vector2i(p.round())
			if GROVE_TRANSPLANTS.has(planted):
				f = Layout.pixels_to_world(GROVE_TRANSPLANTS[planted])
				h = Relief.height_at(f)
			if Layout.in_wreck_clearing(Layout.world_to_pixels(f)):
				continue
			var t:=Transform3D(basis,Vector3(f.x,h-.12,f.y))
			var cell:=Vector2i(floori(f.x/48.),floori(f.y/48.))
			if not groves.has(cell):
				groves[cell]=[]
			groves[cell].append(t)
			var shape:=CylinderShape3D.new()
			shape.radius=.13*scale_factor
			shape.height=2.20
			var hit:=CollisionShape3D.new()
			hit.shape=shape
			hit.position=t.origin+Vector3.UP*(shape.height*.5)
			roots.add_child(hit)
	for cell:Vector2i in groves:
		var trees:Array=groves[cell]
		var center:=Vector2(cell)*48.+Vector2(24,24)
		var anchor:=Vector3(center.x,Relief.height_at(center),center.y)
		for id:String in ["GroveTrunk","GroveBranches","GroveLeaves"]:
			var inst:=MultiMesh.new()
			inst.transform_format=MultiMesh.TRANSFORM_3D
			inst.mesh=samples[id]
			inst.instance_count=trees.size()
			for i in trees.size():
				var local:Transform3D=trees[i]
				local.origin-=anchor
				inst.set_instance_transform(i,local)
			var patch:=MultiMeshInstance3D.new()
			patch.name=id+"_%d_%d"%[cell.x,cell.y]
			patch.multimesh=inst
			patch.material_override=palette[id]
			if id=="GroveTrunk":
				patch.set_meta("occlusion_opaque",true)
			patch.position=anchor
			patch.lod_bias=.45 if id=="GroveLeaves" else .65
			patch.visibility_range_end=108.
			patch.visibility_range_end_margin=10.
			add_child(patch)
