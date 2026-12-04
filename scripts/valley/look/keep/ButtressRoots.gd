extends RefCounted
## The roots visible above grade are pieces of a real, tangled root plate.
## Most of each plate is buried in soil or hidden in the broken wall core.
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const Cover := preload("res://scripts/valley/look/GroundCover.gd")
const STEM := Vector2(1191,576)
const WARD_CENTER := Vector2(1091,663)

static func build(parent:Node3D, root_mesh:Mesh, bark:Material) -> void:
	var center := Layout.pixels_to_world(STEM)
	var outward := (center-Layout.pixels_to_world(WARD_CENTER)).normalized()
	var along := outward.orthogonal()
	var growth := Basis(Vector3(along.x,0,along.y),Vector3.UP,Vector3(-outward.x,0,-outward.y))
	# West side of the living flare: only a raised crest breaks the forest floor.
	var welt := center + along*.3 - outward*.63
	_root(parent,root_mesh,bark,"BuriedRootFlare",growth.rotated(Vector3.UP,.41),welt,-.56,Vector3(1.28,.87,1.32))
	# A detached part of the same root plate curls through the collapsed masonry.
	# Its tips turn back into the breach; the ordered bedding remains visible.
	var seam := center - along*1.92 + outward*.53
	var inwall := growth.rotated(Vector3(along.x,0,along.y),-.62)
	_root(parent,root_mesh,bark,"RootsInMortar",inwall,seam,-.34,Vector3(1.25,.92,1.30))
	_rootbed(parent,center,outward,along)

static func _root(parent:Node3D, mesh:Mesh, bark:Material, label:String, orientation:Basis,
		at:Vector2, burial:float, size:Vector3) -> void:
	var roots := MeshInstance3D.new()
	roots.name=label
	roots.mesh=mesh
	roots.material_override=bark
	roots.set_meta("occlusion_opaque",true)
	roots.transform=Transform3D(orientation.scaled_local(size),Vector3(at.x,Relief.height_at(at)+burial,at.y))
	parent.add_child(roots)
	roots.create_trimesh_collision()

static func _rootbed(parent:Node3D,center:Vector2,outward:Vector2,along:Vector2) -> void:
	# Fronds, moss stones and broken spalls settle in the joint rather than radiating from the tree.
	var scans := Cover.catalog()
	var rng := RandomNumberGenerator.new()
	rng.seed=34591
	var patches:Dictionary={}
	for i in 80:
		var shift:=rng.randfn(-.5,2.05)
		var depth:=rng.randfn(-1.12,.80)
		var p:=center+along*shift+outward*depth
		var h:=Relief.height_at(p)
		var pebble:=i%5==0
		var variant:=rng.randi_range(0,2) if pebble else rng.randi_range(6,8)
		var size:=rng.randf_range(.28,.83) if pebble else rng.randf_range(.65,1.84)
		if Roads.verge_distance(p)<size*(.20 if pebble else .48):
			continue
		var base:=Vector3(p.x,h-(size*.12 if pebble else .034),p.y)
		var t:=Transform3D(Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled_local(Vector3(size,.83*size,size)),base)
		if not patches.has(variant):
			patches[variant]=[]
		patches[variant].append(t)
	for variant:int in patches:
		var sample:Dictionary=scans[variant]
		var transforms:Array=patches[variant]
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=sample.mesh
		batch.instance_count=transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i,transforms[i])
		var bed:=MultiMeshInstance3D.new()
		bed.name="MossAtTreefoot"+str(variant)
		bed.set_meta("occlusion_opaque",true)
		bed.multimesh=batch
		bed.material_override=sample.material
		parent.add_child(bed)
