extends Node2D

const Maps = preload("res://scripts/battle/BattleMaps.gd")
const ORIGINS := [Vector2.ZERO, Vector2(-640, -800), Vector2(640, -800), Vector2(0, -1600)]
const BORDERS := [
	[0, 1, Vector2(0, 0), Vector2(640, 0), Vector2.UP],
	[0, 2, Vector2(640, 0), Vector2(1280, 0), Vector2.UP],
	[1, 2, Vector2(640, -800), Vector2(640, 0), Vector2.RIGHT],
	[1, 3, Vector2(0, -800), Vector2(640, -800), Vector2.UP],
	[2, 3, Vector2(640, -800), Vector2(1280, -800), Vector2.UP],
]
const WAYSTATIONS := [Vector2(300, -145), Vector2(574, -287), Vector2(686, -697)]
const APPROACH := 100.0
const CHECK_STEP := 6.0
const WATCHER_RADIUS := 12.0

var navigation_key := Vector3i(-1, -1, -1)
var navigation_start := Vector2.ZERO
var navigation_step := Vector2.ZERO
var navigation_goal := Vector2.ZERO
var crossing_key := Vector3i(-1, -1, -1)
var crossing: Dictionary = {}
var crossing_start := Vector2.ZERO
var clearance: Dictionary = {}
var walking_graphs: Dictionary[AStarGrid2D, AStar2D] = {}
var last_visited := -1

func region_origin(index: int) -> Vector2:
	return ORIGINS[index]

func region_at(at: Vector2) -> int:
	for index in ORIGINS.size():
		if tile_bounds(index).has_point(at):
			return index
	return -1

func tile_bounds(index: int) -> Rect2:
	return Rect2(ORIGINS[index], Maps.SIZE)

func world_bounds() -> Rect2:
	var bounds := tile_bounds(0)
	for index in range(1, ORIGINS.size()):
		bounds = bounds.merge(tile_bounds(index))
	return bounds

func camp_position(index: int) -> Vector2:
	return region_origin(index) + Maps.point(Maps.MAPS[index]["fire"])

func waystation_position(index: int) -> Vector2:
	return WAYSTATIONS[index]

func resolve_motion(from: Vector2, motion: Vector2, radius: float, regions: Array) -> Vector2:
	if motion.is_zero_approx():
		return from
	var destination := from + motion
	var owner := region_at(from)
	if owner >= 0 and owner == region_at(destination):
		var collision = regions[owner].collision
		var origin: Vector2 = ORIGINS[owner]
		var core: Rect2 = collision.area.grow(-radius)
		if core.has_point(from - origin) and core.has_point(destination - origin):
			return origin + collision.sweep(from - origin, motion, radius)

	# Strip only the old viewport limits near a border, retaining both districts' real
	# terrain, raised bridges, impassable water and mounted world geometry.
	var count := maxi(1, ceili(motion.length() / CHECK_STEP))
	var at := from
	for i in range(1, count + 1):
		destination = from + motion * float(i) / count
		if not supports(destination, radius):
			break
		var fraction := 1.0
		var delta := destination - at
		var movement := Rect2(at, Vector2.ZERO).expand(destination).grow(radius + 1.0)
		for tile in ORIGINS.size():
			if not tile_bounds(tile).intersects(movement):
				continue
			var collision = regions[tile].collision
			var origin: Vector2 = ORIGINS[tile]
			var stored: Rect2 = collision.area
			# sweep() insets its bounds by the body radius. Keep a full disk and
			# one step beyond the seam while its footprint still touches this tile.
			collision.area = Rect2(Vector2.ZERO, Maps.SIZE).grow(2.0 * radius + CHECK_STEP + 2.0)
			var safe: Vector2 = collision.sweep(at - origin, delta, radius)
			collision.area = stored
			fraction = minf(fraction, (safe + origin - at).dot(delta) / delta.length_squared())
		at += delta * clampf(fraction, 0.0, 1.0)
		if fraction < 0.995:
			break
	return at

func supports(at: Vector2, radius: float) -> bool:
	var owner := region_at(at)
	if owner < 0:
		return false
	if tile_bounds(owner).grow(-radius).has_point(at):
		return true
	for i in 8:
		if region_at(at + Vector2.from_angle(float(i) * TAU / 8.0) * radius) < 0:
			return false
	return true

func guidance(from: Vector2, target_index: int, regions: Array) -> Vector2:
	var owner := region_at(from)
	if owner < 0 or target_index < 0 or target_index >= regions.size():
		return from
	var origin: Vector2 = ORIGINS[owner]
	var local := from - origin
	var collision = regions[owner].collision
	var core: Rect2 = collision.area.grow(-WATCHER_RADIUS)

	if not core.has_point(local):
		if crossing_key.y == target_index and not crossing.is_empty() and (
				owner == crossing_key.x or owner == int(crossing["next"])):
			var corridor := Geometry2D.get_closest_point_to_segment(from, crossing["outside"], crossing["inside"])
			if from.distance_squared_to(corridor) <= 13.0 ** 2 and can_walk_segment(from, crossing["inside"], regions):
				return crossing["inside"]
		var inset := core.grow(-13.0)
		var recover := Vector2(clampf(local.x, inset.position.x, inset.end.x),
			clampf(local.y, inset.position.y, inset.end.y))
		return origin + recover

	var key := Vector3i(owner, target_index, regions[2].collision.closed_bridge)
	var goal: Vector2 = regions[target_index].fire_point
	if owner != target_index:
		if key != crossing_key or crossing_start.distance_squared_to(from) > 690.0 ** 2:
			crossing = choose_crossing(from, owner, target_index, regions)
			crossing_key = key
			crossing_start = from
		if crossing.is_empty():
			return from
		var outside: Vector2 = crossing["outside"]
		var inside: Vector2 = crossing["inside"]
		var gate: Vector2 = crossing["seam"]
		var across := outside.direction_to(inside)
		if absf((from - gate).dot(across.orthogonal())) <= 13.0 and (
				from.distance_squared_to(outside) < 16.0 ** 2 or (from - outside).dot(across) >= 0.0):
			if can_walk_segment(from, inside, regions):
				return inside
		goal = outside - origin

	if last_visited != owner:
		navigation_key = Vector3i(-1, -1, -1)
		last_visited = owner
	var projected := Geometry2D.get_closest_point_to_segment(local, navigation_start, navigation_step)
	if navigation_key == key and navigation_goal == goal and projected.distance_squared_to(local) < 26.0 ** 2 and (
			navigation_step.distance_squared_to(local) > 1.5 ** 2 and can_follow(collision, local, navigation_step)):
		return origin + navigation_step
	navigation_key = key
	navigation_goal = goal
	navigation_start = local
	navigation_step = find_region_step(collision, local, goal)
	return origin + navigation_step

func choose_crossing(from: Vector2, owner: int, target: int, regions: Array) -> Dictionary:
	var candidates: Array[Dictionary] = []
	var camp := camp_position(target)
	for border: Array in BORDERS:
		if owner != int(border[0]) and owner != int(border[1]):
			continue
		var next := int(border[1]) if owner == int(border[0]) else int(border[0])
		var across: Vector2 = border[4] if owner == int(border[0]) else -border[4]
		var a: Vector2 = border[2]
		var b: Vector2 = border[3]
		var count := ceili(a.distance_to(b) / 22.0)
		for sample in range(2, count - 1):
			var seam := a.lerp(b, float(sample) / count)
			var entry := seam + across * APPROACH
			var exit := seam - across * APPROACH
			var score := from.distance_to(exit) + entry.distance_to(camp) + (0.0 if next == target else 630.0)
			candidates.append({"next": next, "outside": exit, "inside": entry, "seam": seam, "score": score})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) < float(b["score"]))
	var collision = regions[owner].collision
	var local := from - ORIGINS[owner] as Vector2
	for candidate: Dictionary in candidates:
		var seam: Vector2 = candidate["seam"]
		var outer: Vector2 = candidate["outside"]
		var inner: Vector2 = candidate["inside"]
		var next: int = candidate["next"]
		var bridge: int = regions[2].collision.closed_bridge if owner == 2 or next == 2 else -2
		var clear_key := Vector3(seam.x, seam.y, bridge)
		if not clearance.has(clear_key):
			clearance[clear_key] = (collision.can_stand(outer - ORIGINS[owner], WATCHER_RADIUS)
					and regions[next].collision.can_stand(inner - ORIGINS[next], WATCHER_RADIUS)
					and can_walk_segment(outer, inner, regions) and can_walk_segment(inner, outer, regions))
		if not bool(clearance[clear_key]):
			continue
		var goal := outer - ORIGINS[owner] as Vector2
		if find_region_step(collision, local, goal).distance_squared_to(local) <= 1.0 and local.distance_squared_to(goal) > 16.0 ** 2:
			continue
		if next == target:
			var target_collision = regions[target].collision
			var arrival := inner - ORIGINS[target] as Vector2
			var fire: Vector2 = regions[target].fire_point
			if find_region_step(target_collision, arrival, fire).distance_squared_to(arrival) <= 1.0:
				continue
		return candidate
	return {}

func can_walk_segment(from: Vector2, to: Vector2, regions: Array) -> bool:
	var cursor := from
	var count := maxi(1, ceili(from.distance_to(to) / CHECK_STEP))
	for i in range(1, count + 1):
		var end := from.lerp(to, float(i) / count)
		cursor = resolve_motion(cursor, end - cursor, WATCHER_RADIUS, regions)
		if cursor.distance_squared_to(end) > 0.20 ** 2:
			return false
	return true

func find_region_step(collision, local: Vector2, goal: Vector2) -> Vector2:
	if can_follow(collision, local, goal):
		return goal
	var cells: AStarGrid2D = collision.grid(WATCHER_RADIUS)
	var start: Vector2i = collision.nearby_cell(cells, local, WATCHER_RADIUS)
	var finish: Vector2i = collision.nearby_cell(cells, goal, WATCHER_RADIUS)
	if not cells.is_in_boundsv(start) or not cells.is_in_boundsv(finish):
		return local
	var graph := walking_graph(cells)
	var width := cells.region.size.x
	var start_id := start.y * width + start.x
	var finish_id := finish.y * width + finish.x
	var ids := graph.get_id_path(start_id, finish_id)
	while not ids.is_empty():
		# Two free cell centres can have a rock lip or a thin prop between them.
		# Discard the blocked edge and ask for another route through the same cells.
		var clear := true
		for i in range(1, ids.size()):
			var a := graph.get_point_position(ids[i - 1])
			var b := graph.get_point_position(ids[i])
			if not can_follow(collision, a, b):
				graph.disconnect_points(ids[i - 1], ids[i])
				clear = false
				break
		if not clear:
			ids = graph.get_id_path(start_id, finish_id)
			continue
		for i in range(ids.size() - 1, -1, -1):
			var point := graph.get_point_position(ids[i])
			if point.distance_squared_to(local) > 1.5 ** 2 and can_follow(collision, local, point):
				return point
		return local
	return local


func walking_graph(cells: AStarGrid2D) -> AStar2D:
	if walking_graphs.has(cells):
		return walking_graphs[cells]
	var graph := AStar2D.new()
	var width := cells.region.size.x
	for y in range(cells.region.size.y):
		for x in range(width):
			var cell := Vector2i(x, y)
			if cells.is_point_solid(cell):
				continue
			var id := y * width + x
			graph.add_point(id, cells.get_point_position(cell))
			for offset: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i(-1, -1), Vector2i(1, -1)]:
				var peer := cell + offset
				if not cells.is_in_boundsv(peer) or cells.is_point_solid(peer):
					continue
				if offset.x != 0 and offset.y != 0 and (
						cells.is_point_solid(Vector2i(cell.x, peer.y)) or cells.is_point_solid(Vector2i(peer.x, cell.y))):
					continue
				graph.connect_points(id, peer.y * width + peer.x)
	walking_graphs[cells] = graph
	return graph


func can_follow(collision, from: Vector2, to: Vector2) -> bool:
	var motion := to - from
	if not collision.traverse_clear(from, to, WATCHER_RADIUS):
		return false
	var probe := motion.limit_length(CHECK_STEP)
	return collision.sweep(from, probe, WATCHER_RADIUS).distance_squared_to(from + probe) <= 0.25 ** 2
