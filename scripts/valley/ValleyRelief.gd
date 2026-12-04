extends Node3D

## Continuous terrain in atlas coordinates. The draw mesh, height queries and
## physics shape share vertices and the same northeast–southwest cell diagonal.
const FIELD = preload("res://assets/maps/valley/RiverValleyField.tres")
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const CELLS_PER_CHUNK := 64
const TERRAIN_LODS := [Vector2(2,.045),Vector2(4,.14),Vector2(8,.42)]
const MASK_CHANNELS := 6
const TERRAIN_BODY := &"RiverValleyGround"
const WALK_ANGLE := deg_to_rad(70.)
static var _width: int
static var _depth: int
static var _spacing: float
static var _origin: Vector2
static var _heights := PackedFloat32Array()
static var _masks := PackedByteArray()

@export var ground_material: Material
var _ground := Node3D.new()


static func _open_field() -> void:
	if not _heights.is_empty():
		return
	_width = FIELD.get_meta("width")
	_depth = FIELD.get_meta("depth")
	_spacing = float(FIELD.get_meta("step")) * Layout.METERS_PER_PIXEL
	_origin = Layout.pixels_to_world(Vector2(FIELD.get_meta("atlas_origin")))
	var count := _width * _depth
	var compressed_heights: PackedByteArray = FIELD.get_meta("elevation_mm")
	var millimetres := compressed_heights.decompress(count * 4, FileAccess.COMPRESSION_DEFLATE).to_int32_array()
	var compressed_masks: PackedByteArray = FIELD.get_meta("material_weights")
	_masks = compressed_masks.decompress(count * MASK_CHANNELS, FileAccess.COMPRESSION_DEFLATE)
	assert(millimetres.size() == count and _masks.size() == count * MASK_CHANNELS)
	_heights.resize(count)
	for i in count:
		_heights[i] = millimetres[i] * .001


static func _grid_coords(world_xz: Vector2) -> Vector2:
	_open_field()
	return ((world_xz - _origin) / _spacing).clamp(Vector2.ZERO, Vector2(_width - 1, _depth - 1))


static func height_at(world_xz: Vector2) -> float:
	var g := _grid_coords(world_xz)
	var ix := mini(floori(g.x), _width - 2)
	var iz := mini(floori(g.y), _depth - 2)
	var f := g - Vector2(ix, iz)
	var i := ix + iz * _width
	if f.x + f.y <= 1.0:
		return _heights[i] + (_heights[i+1] - _heights[i]) * f.x + (_heights[i+_width] - _heights[i]) * f.y
	var corner := _heights[i+_width+1]
	return corner + (_heights[i+_width] - corner) * (1.0 - f.x) + (_heights[i+1] - corner) * (1.0 - f.y)


static func water_height_at(world_xz: Vector2) -> float:
	return 2.4 - world_xz.y * (.005 / Layout.METERS_PER_PIXEL)


static func normal_at(world_xz: Vector2) -> Vector3:
	var flat_x := Vector2(.65, 0)
	var flat_z := Vector2(0, .65)
	return Vector3(height_at(world_xz-flat_x) - height_at(world_xz+flat_x), 1.3,
		height_at(world_xz-flat_z) - height_at(world_xz+flat_z)).normalized()


static func _mask_color(index: int) -> Color:
	var i := index * MASK_CHANNELS
	return Color(_masks[i] / 255.0, _masks[i+1] / 255.0, _masks[i+2] / 255.0, _masks[i+3] / 255.0)


static func surface_weights_at(world_xz: Vector2) -> Color:
	var g := _grid_coords(world_xz)
	var ix := mini(floori(g.x), _width - 2)
	var iz := mini(floori(g.y), _depth - 2)
	var i := ix + iz * _width
	var u := g.x - ix
	return _mask_color(i).lerp(_mask_color(i+1), u).lerp(
		_mask_color(i+_width).lerp(_mask_color(i+_width+1), u), g.y - iz)


static func _shore_rock(index: int) -> Vector2:
	var i := index * MASK_CHANNELS + 4
	return Vector2(_masks[i], _masks[i+1]) / 255.0


static func shore_rock_at(world_xz: Vector2) -> Vector2:
	var g := _grid_coords(world_xz)
	var ix := mini(floori(g.x), _width - 2)
	var iz := mini(floori(g.y), _depth - 2)
	var i := ix + iz * _width
	var u := g.x - ix
	return _shore_rock(i).lerp(_shore_rock(i+1), u).lerp(
		_shore_rock(i+_width).lerp(_shore_rock(i+_width+1), u), g.y - iz)


func set_ground_material(material: Material) -> void:
	ground_material = material
	for tile: MeshInstance3D in _ground.get_children():
		tile.material_override = material


func _ready() -> void:
	_open_field()
	_ground.name = "Ground"
	add_child(_ground)
	for z0 in range(0, _depth - 1, CELLS_PER_CHUNK):
		for x0 in range(0, _width - 1, CELLS_PER_CHUNK):
			var cols := mini(CELLS_PER_CHUNK + 1, _width - x0)
			var rows := mini(CELLS_PER_CHUNK + 1, _depth - z0)
			var tile := MeshInstance3D.new()
			tile.name = "Ground_%02d_%02d" % [x0 / CELLS_PER_CHUNK, z0 / CELLS_PER_CHUNK]
			tile.mesh = _make_chunk(x0, z0, cols, rows)
			tile.material_override = ground_material
			_ground.add_child(tile)
	_create_collision()


func _make_chunk(x0: int, z0: int, cols: int, rows: int) -> ArrayMesh:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var coords := PackedVector2Array()
	var shore_rock := PackedVector2Array()
	var n := cols * rows
	positions.resize(n)
	normals.resize(n)
	colors.resize(n)
	coords.resize(n)
	shore_rock.resize(n)
	for row in rows:
		var iz := z0 + row
		for col in cols:
			var ix := x0 + col
			var i := ix + _width * iz
			var t := col + cols * row
			var p := _origin + Vector2(ix, iz) * _spacing
			positions[t] = Vector3(p.x, _heights[i], p.y)
			coords[t] = p
			# Neighbours come from the full field, including across chunk boundaries.
			var left := maxi(0, ix-1)
			var right := mini(_width-1, ix+1)
			var up := maxi(0, iz-1)
			var down := mini(_depth-1, iz+1)
			var dx := (_heights[right + iz*_width] - _heights[left + iz*_width]) / ((right-left)*_spacing)
			var dz := (_heights[ix + down*_width] - _heights[ix + up*_width]) / ((down-up)*_spacing)
			normals[t] = Vector3(-dx, 1.0, -dz).normalized()
			colors[t] = _mask_color(i)
			shore_rock[t] = _shore_rock(i)
	var indices := PackedInt32Array()
	indices.resize((cols-1) * (rows-1) * 6)
	var offset := 0
	for z in rows-1:
		for x in cols-1:
			var a := x + cols * z
			indices[offset] = a
			indices[offset+1] = a+1
			indices[offset+2] = a+cols
			indices[offset+3] = a+1
			indices[offset+4] = a+1+cols
			indices[offset+5] = a+cols
			offset += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_TEX_UV2] = shore_rock
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	# Levels reuse the original vertices, normals and biome masks. The outer edge
	# always uses every original elevation, even when neighbours choose a different LOD.
	var lods := {}
	var previous_error := 0.0
	for level: Vector2 in TERRAIN_LODS:
		var step := int(level.x)
		# A cliff lip keeps its finer mesh longer than a flat piece of riverbank.
		var error := maxf(level.y, .45 * _lod_height_error(positions,cols,rows,step))
		error = maxf(error, previous_error+.001)
		lods[error] = _coarse_indices(cols,rows,step)
		previous_error = error
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	return mesh

static func _lod_height_error(positions: PackedVector3Array, cols: int, rows: int, step: int) -> float:
	var worst := 0.0
	for z in range(0,rows-1,step):
		for x in range(0,cols-1,step):
			var width := mini(step,cols-1-x)
			var depth := mini(step,rows-1-z)
			var a := positions[z*cols+x].y
			var b := positions[z*cols+x+width].y
			var c := positions[(z+depth)*cols+x+width].y
			var d := positions[(z+depth)*cols+x].y
			for dz in range(depth+1):
				var fz := float(dz)/depth
				for dx in range(width+1):
					var fx := float(dx)/width
					var y := a + (b-a)*fx + (d-a)*fz if fx+fz <= 1.0 else c + (d-c)*(1.0-fx) + (b-c)*(1.0-fz)
					worst = maxf(worst,absf(y-positions[(z+dz)*cols+x+dx].y))
	return worst


static func _coarse_indices(cols: int, rows: int, step: int) -> PackedInt32Array:
	var indices := PackedInt32Array()
	for z in range(0, rows-1, step):
		for x in range(0, cols-1, step):
			var x1 := mini(x+step, cols-1)
			var z1 := mini(z+step, rows-1)
			var a := z*cols+x
			var b := z*cols+x1
			var c := z1*cols+x1
			var d := z1*cols+x
			if x > 0 and z > 0 and x1 < cols-1 and z1 < rows-1:
				indices.append_array(PackedInt32Array([a,b,d, b,c,d]))
				continue
			var ring := PackedInt32Array([a])
			if z == 0:
				for ix in range(x+1,x1):
					ring.append(z*cols+ix)
			ring.append(b)
			if x1 == cols-1:
				for iz in range(z+1,z1):
					ring.append(iz*cols+x1)
			ring.append(c)
			if z1 == rows-1:
				for ix in range(x1-1,x,-1):
					ring.append(z1*cols+ix)
			ring.append(d)
			if x == 0:
				for iz in range(z1-1,z,-1):
					ring.append(iz*cols+x)
			var center := floori((z+z1)*0.5)*cols + floori((x+x1)*0.5)
			for i in ring.size():
				indices.append_array(PackedInt32Array([center,ring[i],ring[(i+1)%ring.size()]]))
	return indices


func _create_collision() -> void:
	var shape := HeightMapShape3D.new()
	shape.map_width = _width
	shape.map_depth = _depth
	var local_heights := PackedFloat32Array()
	local_heights.resize(_heights.size())
	for i in _heights.size():
		local_heights[i] = _heights[i] / _spacing
	shape.map_data = local_heights
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.scale = Vector3.ONE * _spacing
	var center := _origin + Vector2(_width - 1, _depth - 1) * _spacing * .5
	collider.position = Vector3(center.x, 0, center.y)
	var ground_body := StaticBody3D.new()
	ground_body.name = TERRAIN_BODY
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	ground_body.add_child(collider)
	add_child(ground_body)
	# Boundaries sit in the terrain apron, beyond all routes and landmarks.
	# Their invisible guards keep a free-roaming character on physical ground.
	var half := Vector2((_width-1) * _spacing, (_depth-1) * _spacing) * .5
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var box := BoxShape3D.new()
		box.size = Vector3(2, 130, half.y * 2) if direction.x != 0.0 else Vector3(half.x * 2, 130, 2)
		var guard := CollisionShape3D.new()
		var edge := center + direction * (half - Vector2.ONE * 1.5)
		guard.position = Vector3(edge.x, 38, edge.y)
		guard.shape = box
		ground_body.add_child(guard)
