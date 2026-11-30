extends RefCounted
## Offline index trimming for static, opaque scene landmarks. Static bodies and
## source models keep their original geometry. The same surface remains valid
## from every above-ground camera, including the orthographic valley overview.

const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const CLEARANCE := 0.10

var floors := PackedFloat32Array()
var width: int
var depth: int
var origin: Vector2
var block_size: float


func _init() -> void:
	Relief._open_field()
	origin = Relief._origin
	block_size = Relief._spacing
	width = Relief._width-1
	depth = Relief._depth-1
	floors.resize(width*depth)
	var heights := Relief._heights
	for z in depth:
		for x in width:
			var i := z*Relief._width+x
			floors[z*width+x] = minf(minf(heights[i],heights[i+1]),
				minf(heights[i+Relief._width],heights[i+Relief._width+1]))
	# The camera may switch each patch independently. Include the lowest skin
	# of every LOD and its stitched edge triangles in the occlusion bound.
	var templates := {}
	for z in range(0,depth,Relief.CELLS_PER_CHUNK):
		for x in range(0,width,Relief.CELLS_PER_CHUNK):
			var cols := mini(Relief.CELLS_PER_CHUNK,width-x)+1
			var rows := mini(Relief.CELLS_PER_CHUNK,depth-z)+1
			var shape := Vector2i(cols,rows)
			if not templates.has(shape):
				var triangles := PackedInt32Array()
				for level: Vector2 in Relief.TERRAIN_LODS:
					triangles.append_array(Relief._coarse_indices(cols,rows,int(level.x)))
				templates[shape] = triangles
			var patch: PackedInt32Array = templates[shape]
			for t in range(0,patch.size(),3):
				var a := Vector2i(x+patch[t]%cols,z+patch[t]/cols)
				var b := Vector2i(x+patch[t+1]%cols,z+patch[t+1]/cols)
				var c := Vector2i(x+patch[t+2]%cols,z+patch[t+2]/cols)
				_bound_triangle(a,b,c,heights)


func _bound_triangle(a: Vector2i, b: Vector2i, c: Vector2i, heights: PackedFloat32Array) -> void:
	var ab := b-a
	var ac := c-a
	var ya := heights[a.y*Relief._width+a.x]
	var yb := heights[b.y*Relief._width+b.x]
	var yc := heights[c.y*Relief._width+c.x]
	var area := float(ab.x*ac.y-ab.y*ac.x)
	var slope := Vector2(((yb-ya)*ac.y-(yc-ya)*ab.y)/area,
		(ab.x*(yc-ya)-ac.x*(yb-ya))/area)
	var lowest_corner := minf(0.,slope.x)+minf(0.,slope.y)
	var triangle_min := minf(ya,minf(yb,yc))
	for z in range(mini(a.y,mini(b.y,c.y)),maxi(a.y,maxi(b.y,c.y))):
		for x in range(mini(a.x,mini(b.x,c.x)),maxi(a.x,maxi(b.x,c.x))):
			# Minima over a cell and over a triangle are both lower bounds on
			# their overlap. Including nonintersecting cells is conservative.
			var floor_y := maxf(triangle_min,ya+slope.x*(x-a.x)+slope.y*(z-a.y)+lowest_corner)
			var key := z*width+x
			floors[key] = minf(floors[key],floor_y)


func trim_stage(stage: Node3D, stage_name: String) -> Vector2i:
	var stats := Vector2i.ZERO
	for item: MeshInstance3D in stage.find_children("*","MeshInstance3D",true,false):
		if not item.is_visible_in_tree() or item.skin or item.get_node_or_null(item.skeleton) is Skeleton3D:
			continue
		# Water, ropes and flags can move above their rest pose. Only solid
		# masonry in this stage is eligible.
		if stage_name == "RiverCrossings" and item.name != &"Masonry":
			continue
		var mesh := item.mesh as ArrayMesh
		if mesh == null or mesh.get_surface_count() != 1 or mesh.get_blend_shape_count() != 0:
			continue
		if mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		stats += _trim_instance(item,mesh)
	return stats


func _trim_instance(item: MeshInstance3D, mesh: ArrayMesh) -> Vector2i:
	var arrays := mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = item.global_transform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
	else:
		indices.resize(positions.size())
		for i in indices.size():
			indices[i] = i
	var kept := _visible_indices(positions,indices)
	var removed := (indices.size()-kept.size())/3
	if removed < 96 or removed < indices.size()/3*.025:
		return Vector2i.ZERO # Tiny differences do not merit a placement-specific mesh.
	if kept.is_empty():
		item.mesh = null
		return Vector2i(1,removed)
	arrays[Mesh.ARRAY_INDEX] = kept
	var lods := {}
	var surface := RenderingServer.mesh_get_surface(mesh.get_rid(),0)
	var index_bytes := 2 if positions.size() <= 65536 else 4
	for lod: Dictionary in surface.get("lods",[]):
		var data: PackedByteArray = lod.index_data
		var lod_indices := PackedInt32Array()
		lod_indices.resize(data.size()/index_bytes)
		for i in lod_indices.size():
			lod_indices[i] = data.decode_u16(i*2) if index_bytes == 2 else data.decode_u32(i*4)
		var retained := _visible_indices(positions,lod_indices)
		if not retained.is_empty():
			lods[lod.edge_length] = retained
	var clipped := ArrayMesh.new()
	clipped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],lods,mesh.surface_get_format(0))
	clipped.surface_set_material(0,mesh.surface_get_material(0))
	clipped.surface_set_name(0,mesh.surface_get_name(0))
	clipped.shadow_mesh = mesh.shadow_mesh
	item.mesh = clipped
	return Vector2i(1,removed)


func _visible_indices(positions: PackedVector3Array, indices: PackedInt32Array) -> PackedInt32Array:
	var kept := PackedInt32Array()
	for i in range(0,indices.size(),3):
		var a := positions[indices[i]]
		var b := positions[indices[i+1]]
		var c := positions[indices[i+2]]
		var x0 := floori((minf(a.x,minf(b.x,c.x))-origin.x)/block_size)
		var x1 := floori((maxf(a.x,maxf(b.x,c.x))-origin.x)/block_size)
		var z0 := floori((minf(a.z,minf(b.z,c.z))-origin.y)/block_size)
		var z1 := floori((maxf(a.z,maxf(b.z,c.z))-origin.y)/block_size)
		var top := maxf(a.y,maxf(b.y,c.y))+CLEARANCE
		if _below_every_block(top,x0,x1,z0,z1):
			continue
		kept.append(indices[i])
		kept.append(indices[i+1])
		kept.append(indices[i+2])
	return kept


func _below_every_block(top: float, x0: int, x1: int, z0: int, z1: int) -> bool:
	if x0<0 or z0<0 or x1>=width or z1>=depth:
		return false
	for z in range(z0,z1+1):
		for x in range(x0,x1+1):
			if top >= floors[z*width+x]:
				return false
	return true
