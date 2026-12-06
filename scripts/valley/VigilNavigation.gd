extends RefCounted
## Coordinates and radii are in combat units. Each camp samples only the tiles
## requested by a route, after its 3D scenery has entered the physics world.
const River := preload("res://scripts/valley/ValleyWater.gd")
const CELL := 24.0
const TILE := 12
const RAIL_DEPTH_M := 0.44
const INVALID_CELL := Vector2i(2147483647, 2147483647)
const WARMUP_USEC := 1_500

# A thin collider may separate two walkable cell centres. Remember such
# edges when validating a route so the next search can go around either end.
class TerrainGrid extends AStarGrid2D:
	var blocked_edges := {}
	var rail_edges := {}

	func _compute_cost(a: Vector2i, b: Vector2i) -> float:
		var edge := Vector4i(a.x, a.y, b.x, b.y)
		if blocked_edges.has(edge):
			return INF
		if rail_edges.has(edge):
			# One breach costs more than walking any simple open route on this grid.
			return 2.0 * region.get_area()
		return Vector2(a).distance_to(Vector2(b))

	func block_edge(a: Vector2i, b: Vector2i) -> void:
		blocked_edges[Vector4i(a.x, a.y, b.x, b.y)] = true
		blocked_edges[Vector4i(b.x, b.y, a.x, a.y)] = true

class Map:
	var grid := TerrainGrid.new()
	var sampled := {}
	var components: Dictionary[Vector2i, int] = {}
	var full := false
	var radius: float
	var warm_cursor := 0
	var warm_cells := PackedByteArray()

class Rail:
	var start: Vector2
	var end: Vector2
	var bounds: Rect2

	func _init(a: Vector2, b: Vector2) -> void:
		start = a
		end = b
		bounds = Rect2(a, Vector2.ZERO).expand(b)

var field: Node2D
var region := Rect2i(-64, -64, 129, 129)
var maps := {}
var revision := 0
var wall_open_frame := -1
var wall_mask := 0
var wall_segments: Dictionary[int, Rail] = {}
var sphere := SphereShape3D.new()
var probe := PhysicsShapeQueryParameters3D.new()
var excludes: Array[RID] = []
var _route_frame := -1
var _routes: Dictionary[Array, PackedVector2Array] = {}

func setup(owner_field: Node2D) -> void:
	field = owner_field
	for road: PackedVector2Array in field.paths:
		for point in road:
			region = region.expand(cell_at(point) + Vector2i.ONE * 3)
			region = region.expand(cell_at(point) - Vector2i.ONE * 3)
	probe.shape = sphere
	probe.collision_mask = 1
	excludes.append(field.stage.walker.get_rid())
	probe.exclude = excludes

func exclude_rail(body: StaticBody3D) -> void:
	# Destructible rails are represented by the weighted footprints below.
	excludes.append(body.get_rid())
	probe.exclude = excludes

func invalidate_terrain() -> void:
	maps.clear()
	_routes.clear()
	wall_open_frame = -1
	revision += 1

func rail_dimensions(index: int) -> Vector3:
	var spec: Array = field.manifest.sites[index]
	return Vector3(float(spec[8]) if spec[4] == "ring_gate" else 3.38, 1.32, RAIL_DEPTH_M)

func sync_walls() -> void:
	var mask := 0
	for i in field.combat.towers.size():
		var slot = field.combat.towers[i]
		if slot.kind == "barricade" and slot.site_trait in ["gate", "ring_gate"] and slot.level > 0 and (slot.health > 0.0 or slot.will_time > 0.0):
			mask |= 1 << i
	if mask == wall_mask:
		return
	var changed := wall_mask ^ mask
	wall_mask = mask
	_routes.clear()
	wall_open_frame = Engine.get_physics_frames() if (changed & mask) == 0 else -1
	for i in field.combat.towers.size():
		if (changed & (1 << i)) == 0:
			continue
		var slot = field.combat.towers[i]
		var yaw: float = field.manifest.sites[i][5]
		var half_length: float = rail_dimensions(i).x * 0.5 * field.UNITS
		var half_span := Vector2(cos(yaw), -sin(yaw)) * half_length
		if mask & (1 << i):
			slot.rail_half_span = half_span
			slot.rail_half_depth = RAIL_DEPTH_M * 0.5 * field.UNITS
			wall_segments[i] = Rail.new(slot.position - half_span, slot.position + half_span)
		else:
			wall_segments.erase(i)
		for map: Map in maps.values():
			refresh_rail_edges(map, slot.position - half_span, slot.position + half_span)
	revision += 1

func wall_on_segment(a: Vector2, b: Vector2, radius: float) -> int:
	if wall_segments.is_empty():
		return -1
	var clearance: float = radius + RAIL_DEPTH_M * 0.5 * field.UNITS
	var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(clearance)
	var clearance_sq := clearance * clearance
	var first := -1
	var nearest := INF
	for i: int in wall_segments:
		var rail := wall_segments[i]
		if not bounds.intersects(rail.bounds, true):
			continue
		var pair := Geometry2D.get_closest_points_between_segments(a, b, rail.start, rail.end)
		if pair[0].distance_squared_to(pair[1]) <= clearance_sq:
			var distance := a.distance_squared_to(pair[0])
			if distance < nearest:
				first = i
				nearest = distance
	return first

func pursuit_distance(start: Vector2, route: PackedVector2Array, radius: float) -> float:
	var length := 0.0
	var prior := start
	for point in route:
		if wall_on_segment(prior, point, radius) >= 0:
			return INF
		length += prior.distance_to(point)
		prior = point
	return length

func refresh_rail_edges(map: Map, a: Vector2, b: Vector2) -> void:
	var padding: float = map.radius + CELL * 2.0 + RAIL_DEPTH_M * field.UNITS
	var bounds := Rect2i(cell_at(a.min(b) - Vector2.ONE * padding), Vector2i.ONE)
	bounds = bounds.expand(cell_at(a.max(b) + Vector2.ONE * padding)).intersection(region)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var from := Vector2i(x, y)
			for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i(1, 1), Vector2i(-1, 1)]:
				var to := from + step
				var forward := Vector4i(x, y, to.x, to.y)
				var reverse := Vector4i(to.x, to.y, x, y)
				if wall_on_segment(Vector2(from) * CELL, Vector2(to) * CELL, map.radius) >= 0:
					map.grid.rail_edges[forward] = true
					map.grid.rail_edges[reverse] = true
				else:
					map.grid.rail_edges.erase(forward)
					map.grid.rail_edges.erase(reverse)

func cell_at(p: Vector2) -> Vector2i:
	return Vector2i((p / CELL).round())

func prepare_probe(radius: float) -> void:
	var metres := maxf(0.025, radius / field.UNITS)
	if not is_equal_approx(sphere.radius, metres):
		sphere.radius = metres
	probe.motion = Vector3.ZERO

func walkable(p: Vector2, radius: float) -> bool:
	var feet: Vector3 = field.floor_at(p)
	if River.depth_at(feet) > River.WADE_LIMIT:
		return false
	prepare_probe(radius)
	probe.transform.origin = feet + Vector3.UP * (sphere.radius + 0.34)
	return field.stage.get_world_3d().direct_space_state.intersect_shape(probe, 1).is_empty()

func clear_segment(a: Vector2, b: Vector2, radius: float) -> bool:
	prepare_probe(radius)
	var lift := Vector3.UP * (sphere.radius + 0.34)
	var prior: Vector3 = field.floor_at(a) + lift
	var space: PhysicsDirectSpaceState3D = field.stage.get_world_3d().direct_space_state
	# Drape the sweep over the terrain and check water between the endpoints.
	var steps := maxi(1, ceili(a.distance_to(b) / (CELL * 0.5)))
	for i in range(1, steps + 1):
		var feet: Vector3 = field.floor_at(a.lerp(b, float(i) / steps))
		if River.depth_at(feet) > River.WADE_LIMIT:
			return false
		var next := feet + lift
		probe.transform.origin = prior
		probe.motion = next - prior
		if space.cast_motion(probe)[0] < 1.0:
			return false
		prior = next
	return true

func map_for(radius: float) -> Map:
	var key := ceili(radius)
	if maps.has(key):
		return maps[key]
	var map := Map.new()
	map.radius = key
	map.grid.region = region
	map.grid.cell_size = Vector2.ONE * CELL
	map.grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	map.grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	map.grid.update()
	map.grid.fill_solid_region(region, true)
	for rail: Rail in wall_segments.values():
		refresh_rail_edges(map, rail.start, rail.end)
	maps[key] = map
	return map

func warm_walkability(radius: float) -> void:
	var map := map_for(radius)
	var cell_count := region.get_area()
	if map.full or map.warm_cursor >= cell_count:
		return
	if map.warm_cells.is_empty():
		map.warm_cells.resize(cell_count)
	var deadline := Time.get_ticks_usec() + WARMUP_USEC
	while map.warm_cursor < cell_count:
		var index := map.warm_cursor
		var row := floori(float(index) / region.size.x)
		var cell := region.position + Vector2i(index % region.size.x, row)
		# Keep grid activation in sample() so the search order and routes stay the same.
		map.warm_cells[index] = int(walkable(Vector2(cell) * CELL, map.radius))
		map.warm_cursor += 1
		if map.warm_cursor % 16 == 0 and Time.get_ticks_usec() >= deadline:
			return

func sample(map: Map, area: Rect2i) -> void:
	var bounds := area.intersection(region)
	if not bounds.has_area():
		return
	var low := Vector2i((Vector2(bounds.position) / TILE).floor())
	var high := Vector2i((Vector2(bounds.end - Vector2i.ONE) / TILE).floor())
	var expanded := false
	for ty in range(low.y, high.y + 1):
		for tx in range(low.x, high.x + 1):
			var tile := Vector2i(tx, ty)
			if map.sampled.has(tile):
				continue
			map.sampled[tile] = true
			expanded = true
			var cells := Rect2i(tile * TILE, Vector2i.ONE * TILE).intersection(region)
			for y in range(cells.position.y, cells.end.y):
				for x in range(cells.position.x, cells.end.x):
					var id := Vector2i(x, y)
					var index := (y - region.position.y) * region.size.x + x - region.position.x
					var clear := bool(map.warm_cells[index]) if index < map.warm_cursor else walkable(Vector2(id) * CELL, map.radius)
					if clear:
						map.grid.set_point_solid(id, false)
	if expanded:
		_routes.clear()

func connected_cell(map: Map, p: Vector2) -> Vector2i:
	var center := cell_at(p)
	var best := INVALID_CELL
	var shortest := INF
	for y in range(center.y - 1, center.y + 2):
		for x in range(center.x - 1, center.x + 2):
			var id := Vector2i(x, y)
			var at := Vector2(id) * CELL
			var distance := at.distance_squared_to(p)
			if wall_on_segment(p, at, map.radius) >= 0:
				distance += CELL * CELL * 100.0
			if distance < shortest and region.has_point(id) and not map.grid.is_point_solid(id) and clear_segment(p, at, map.radius):
				best = id
				shortest = distance
	return best

func path(a: Vector2, b: Vector2, radius: float, _siege := false) -> PackedVector2Array:
	sync_walls()
	# Share exact requests only while the physics snapshot and search grid agree.
	var frame := Engine.get_physics_frames()
	if _route_frame != frame:
		_route_frame = frame
		_routes.clear()
	var key := [a, b, radius]
	if _routes.has(key):
		return _routes[key]
	var route := _find_path(a, b, radius)
	if not route.is_empty():
		_routes[key] = route
	return route

func _find_path(a: Vector2, b: Vector2, radius: float) -> PackedVector2Array:
	if not region.has_point(cell_at(a)) or not region.has_point(cell_at(b)):
		return []
	if not walkable(a, radius) or not walkable(b, radius):
		return []
	if wall_on_segment(a, b, radius) < 0 and clear_segment(a, b, radius):
		return [b]
	var map := map_for(radius)
	var area := Rect2i(cell_at(a), Vector2i.ONE).expand(cell_at(b)).grow(5)
	sample(map, area)
	var start := connected_cell(map, a)
	var goal := connected_cell(map, b)
	if start == INVALID_CELL or goal == INVALID_CELL:
		return []
	if not map.components.is_empty() and map.components[start] != map.components[goal]:
		return []
	var raw := checked_grid_path(map, start, goal)
	if not map.full and (raw.is_empty() or (wall_mask != 0 and not is_finite(pursuit_distance(a, raw, radius)))):
		sample(map, region)
		map.full = true
		raw = checked_grid_path(map, start, goal)
	if raw.is_empty():
		if map.components.is_empty():
			index_components(map)
		return []
	raw.append(b)
	return pull_string(a, raw, radius)

# With corner cutting disabled, every legal diagonal has a four-connected
# alternative in the solid-cell mask. Index this conservative connectivity
# once, so fallback candidates on a disconnected riverbank fail cheaply.
func index_components(map: Map) -> void:
	var component := 0
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var start := Vector2i(x, y)
			if map.grid.is_point_solid(start) or map.components.has(start):
				continue
			component += 1
			var pending: Array[Vector2i] = [start]
			map.components[start] = component
			while not pending.is_empty():
				var at: Vector2i = pending.pop_back()
				for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var next := at + step
					if region.has_point(next) and not map.grid.is_point_solid(next) and not map.components.has(next):
						map.components[next] = component
						pending.append(next)

func checked_grid_path(map: Map, start: Vector2i, goal: Vector2i) -> PackedVector2Array:
	while true:
		# Search outwards from the hearth. A sealed ring has a tiny interior.
		var route := map.grid.get_point_path(goal, start)
		route.reverse()
		if route.is_empty():
			return []
		var valid := true
		for i in range(1, route.size()):
			if not clear_segment(route[i-1], route[i], map.radius):
				var a := cell_at(route[i-1])
				var b := cell_at(route[i])
				if map.grid.blocked_edges.has(Vector4i(a.x, a.y, b.x, b.y)):
					return []
				map.grid.block_edge(a, b)
				_routes.clear()
				valid = false
		if valid:
			return route
	return []

func pull_string(start: Vector2, raw: PackedVector2Array, radius: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	var anchor := start
	var i := 0
	while i < raw.size():
		# The adjacent grid edge is already verified. Pull only across open
		# ground so a shortcut cannot undo a weighted detour through a gap.
		var lo := i
		var hi := raw.size() - 1
		while lo < hi:
			var mid := ceili((lo + hi) * 0.5)
			if wall_on_segment(anchor, raw[mid], radius) < 0 and clear_segment(anchor, raw[mid], radius):
				lo = mid
			else:
				hi = mid - 1
		anchor = raw[lo]
		if not anchor.is_equal_approx(start) or lo == raw.size() - 1:
			result.append(anchor)
		i = lo + 1
	return result
