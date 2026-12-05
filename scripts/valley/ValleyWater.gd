extends Node

## The water plane, ground collision and signed wet shoreline are sampled on
## the same terrain triangles. Heights are metres in valley world space.
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Backwater: JSON = preload("res://scripts/valley/keep_backwater.json")
const SurfaceShader = preload("res://scripts/valley/crossings/river.gdshader")
const WADE_LIMIT := .62
const WADING_FLOOR_LAYER := 2
const WADING_DEPTH := .48
const BUCKET_METRES := 9.0
const SURVEY_MARGIN := 3.6
const RIPPLE_COUNT := 6
const RIPPLE_DURATION := 1.65

class Reach:
	var start: Vector2
	var tangent: Vector2
	var length: float
	var width: float
	var width_change: float
	var oxbow: float

static var _reaches: Dictionary[Vector2i, Array] = {}
static var _vertices: Dictionary[Vector2i, Vector4] = {}
var _material: ShaderMaterial
var _ripples := PackedVector4Array()
var _next_ripple := 0
var _stride := 0.0
var _foot_side := 1.0
var _was_wet := false


static func _index_waterways() -> void:
	if not _reaches.is_empty():
		return
	Relief._open_field()
	_register(Layout.LAYOUT.data.river, 0.)
	_register(Backwater.data, 1.)


static func _register(stations: Array, oxbow: float) -> void:
	for i in range(1, stations.size()):
		var a: Array = stations[i-1]
		var b: Array = stations[i]
		var first := Layout.pixels_to_world(Vector2(a[0], a[1]))
		var last := Layout.pixels_to_world(Vector2(b[0], b[1]))
		var reach := Reach.new()
		reach.start = first
		reach.length = first.distance_to(last)
		if reach.length < .001:
			continue
		reach.tangent = (last - first) / reach.length
		reach.width = float(a[2]) * Layout.METERS_PER_PIXEL
		reach.width_change = (float(b[2]) - float(a[2])) * Layout.METERS_PER_PIXEL
		reach.oxbow = oxbow
		# Grades and the actual bed define the bank. The corridor only stops
		# unrelated below-datum hollows from becoming isolated phantom lakes.
		var radius := maxf(reach.width, reach.width + reach.width_change) + SURVEY_MARGIN + Relief._spacing * 2.
		var lo := Vector2i(((first.min(last) - Vector2.ONE * radius) / BUCKET_METRES).floor())
		var hi := Vector2i(((first.max(last) + Vector2.ONE * radius) / BUCKET_METRES).floor())
		for row in range(lo.y, hi.y + 1):
			for col in range(lo.x, hi.x + 1):
				var key := Vector2i(col, row)
				if not _reaches.has(key):
					_reaches[key] = []
				_reaches[key].append(reach)


# x = signed water depth in metres, yz = flow direction, w = backwater blend.
static func _vertex(grid: Vector2i) -> Vector4:
	if _vertices.has(grid):
		return _vertices[grid]
	var point := Relief._origin + Vector2(grid) * Relief._spacing
	var key := Vector2i((point / BUCKET_METRES).floor())
	var margin := -INF
	var weighted_flow := Vector2.ZERO
	var weighted_backwater := 0.0
	var total := 0.0
	for reach: Reach in _reaches.get(key, []):
		var along := clampf((point - reach.start).dot(reach.tangent), 0., reach.length)
		var d := point.distance_to(reach.start + reach.tangent * along)
		var width := reach.width + reach.width_change * along / reach.length
		margin = maxf(margin, width + SURVEY_MARGIN - d)
		# Blend adjoining reaches through bends without interpolating a distance
		# coordinate across the oxbow confluence.
		var weight := 1. / (.2 + pow(d / maxf(width, .2), 2.8))
		weight *= maxf(.02, 1. - smoothstep(width * .7, width + SURVEY_MARGIN, d))
		weighted_flow += reach.tangent * weight
		weighted_backwater += reach.oxbow * weight
		total += weight
	var bed_depth := Relief.water_height_at(point) - Relief.height_at(point)
	var signed_depth := minf(maxf(margin, -1000.), bed_depth)
	var direction := weighted_flow.normalized()
	var result := Vector4(signed_depth, direction.x, direction.y, weighted_backwater / maxf(.0001, total))
	_vertices[grid] = result
	return result


static func _depth_on_triangle(xz: Vector2) -> float:
	_index_waterways()
	if not _reaches.has(Vector2i((xz / BUCKET_METRES).floor())):
		return -2.
	var coordinates := (xz - Relief._origin) / Relief._spacing
	var cell := Vector2i(coordinates.floor())
	var f := coordinates - Vector2(cell)
	var a := _vertex(cell + Vector2i.RIGHT).x
	var b := _vertex(cell + Vector2i.DOWN).x
	if f.x + f.y <= 1.:
		var c := _vertex(cell).x
		return c + (a-c)*f.x + (b-c)*f.y
	var d := _vertex(cell + Vector2i.ONE).x
	return d + (a-d)*(1.-f.y) + (b-d)*(1.-f.x)


static func surface_at(xz: Vector2) -> float:
	if _depth_on_triangle(xz) <= 0.:
		return -INF
	return Relief.water_height_at(xz)


static func depth_at(feet: Vector3) -> float:
	var xz := Vector2(feet.x, feet.z)
	var depth := Relief.water_height_at(xz) - feet.y
	# Both waterways use the same water plane. Above it, the bank mask
	# cannot change the result of a movement or navigation probe.
	if depth <= 0.:
		return 0.
	return depth if _depth_on_triangle(xz) > 0. else 0.


## In deep channels a bridge, gallery or exposed reef can still support a walker.
static func has_foothold(body: CharacterBody3D, xz: Vector2, probe_y: float, surface: float) -> bool:
	var wet_limit := surface - WADE_LIMIT
	if Relief.height_at(xz) >= wet_limit:
		return true
	if probe_y <= wet_limit:
		return false
	var query := PhysicsRayQueryParameters3D.create(Vector3(xz.x, probe_y, xz.y),
			Vector3(xz.x, wet_limit - .002, xz.y), body.collision_mask, [body.get_rid()])
	var support := body.get_world_3d().direct_space_state.intersect_ray(query)
	return not support.is_empty() and support.normal.y >= cos(body.floor_max_angle)


static func speed_scale(depth: float) -> float:
	return lerpf(1., .48, smoothstep(.025, WADE_LIMIT, depth))


# The authoring generator bakes this into the existing crossing scene. Only
# query points touched by the walking controller are evaluated during play.
static func make_surface() -> MeshInstance3D:
	_index_waterways()
	var drawn_cells: Dictionary[Vector2i, bool] = {}
	var lookup: Dictionary[Vector2i, int] = {}
	var points := PackedVector3Array()
	var directions := PackedVector2Array()
	var depths := PackedVector2Array()
	var indices := PackedInt32Array()
	for bucket: Vector2i in _reaches:
		var min_world := Vector2(bucket) * BUCKET_METRES
		var lo := Vector2i(((min_world - Relief._origin) / Relief._spacing).floor())
		var hi := Vector2i(((min_world + Vector2.ONE * BUCKET_METRES - Relief._origin) / Relief._spacing).ceil())
		for row in range(lo.y, hi.y):
			for col in range(lo.x, hi.x):
				var cell := Vector2i(col, row)
				if drawn_cells.has(cell):
					continue
				drawn_cells[cell] = true
				var corners := [cell, cell+Vector2i.RIGHT, cell+Vector2i.DOWN, cell+Vector2i.ONE]
				var a := _vertex(corners[0]).x
				var b := _vertex(corners[1]).x
				var c := _vertex(corners[2]).x
				var d := _vertex(corners[3]).x
				if maxf(maxf(a,b), maxf(c,d)) <= 0.:
					continue
				for corner: Vector2i in corners:
					if lookup.has(corner):
						continue
					var xz := Relief._origin + Vector2(corner) * Relief._spacing
					var field := _vertex(corner)
					lookup[corner] = points.size()
					points.append(Vector3(xz.x, Relief.water_height_at(xz), xz.y))
					directions.append(Vector2(field.y, field.z))
					depths.append(Vector2(field.x, field.w))
				if maxf(a,maxf(b,c)) > 0.:
					indices.append_array(PackedInt32Array([lookup[corners[0]],lookup[corners[1]],lookup[corners[2]]]))
				if maxf(d,maxf(b,c)) > 0.:
					indices.append_array(PackedInt32Array([lookup[corners[3]],lookup[corners[2]],lookup[corners[1]]]))
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = directions
	arrays[Mesh.ARRAY_TEX_UV2] = depths
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var water := ShaderMaterial.new()
	water.shader = SurfaceShader
	mesh.surface_set_material(0, water)
	var surface := MeshInstance3D.new()
	surface.name = "River"
	surface.mesh = mesh
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return surface


func bind_to(crossings: Node3D) -> void:
	var river := crossings.get_node("River") as MeshInstance3D
	_material = river.get_active_material(0).duplicate() as ShaderMaterial
	river.material_override = _material
	# The walker can follow the riverbed into the channel, then wade at thigh depth.
	# Use the baked water footprint so bridges, rocks and higher ground still take precedence.
	var support := StaticBody3D.new()
	support.name = "WadingFloor"
	support.collision_layer = WADING_FLOOR_LAYER
	support.collision_mask = 0
	support.position.y = -WADING_DEPTH
	var collision := CollisionShape3D.new()
	collision.shape = river.mesh.create_trimesh_shape()
	support.add_child(collision)
	river.add_child(support)
	reset_contact()


func reset_contact() -> void:
	_ripples.resize(RIPPLE_COUNT)
	_ripples.fill(Vector4(0, 0, RIPPLE_DURATION, 0))
	_next_ripple = 0
	_stride = 0.
	_was_wet = false
	_upload()
	set_process(false)


func update_contact(feet: Vector3, horizontal_step: Vector2, delta: float) -> void:
	if not _material or delta <= 0.:
		return
	var depth := depth_at(feet)
	var moving := horizontal_step.length()
	if depth <= .009 or depth > WADE_LIMIT + .04 or moving > 1.0:
		_was_wet = false
		_stride = 0.
		return
	if moving < .0002:
		return
	_stride += moving
	var spacing := lerpf(.52, .74, clampf((moving / delta - 1.2) / 3.2, 0., 1.))
	if _was_wet and _stride < spacing:
		return
	var direction := horizontal_step / moving
	var point := Vector2(feet.x, feet.z)
	var alternate := point + Vector2(direction.y,-direction.x) * _foot_side * .102
	if surface_at(alternate) > -INF:
		point = alternate
	var strength := clampf(.32 + depth*.55 + moving/delta*.09, .35, 1.)
	_ripples[_next_ripple] = Vector4(point.x, point.y, 0., strength)
	_next_ripple = (_next_ripple+1) % RIPPLE_COUNT
	_foot_side *= -1.
	_stride = 0. if not _was_wet else fmod(_stride, spacing)
	_was_wet = true
	_upload()
	set_process(true)


func _process(delta: float) -> void:
	var active := false
	for i in _ripples.size():
		var ripple := _ripples[i]
		if ripple.w <= 0.:
			continue
		ripple.z += delta
		if ripple.z >= RIPPLE_DURATION:
			ripple.w = 0.
		else:
			active = true
		_ripples[i] = ripple
	_upload()
	set_process(active)


func _upload() -> void:
	if _material:
		_material.set_shader_parameter("foot_ripples", _ripples)
