extends RefCounted
## Sample walkable ground and treads on this facility, then route between them.
const CELL := .55
const HALF_GRID := 15
const HOLD := .18
const Climb := preload("res://scripts/valley/ValleyClimbing.gd")
const WALK_STEP := .38
const TRANSFER_CELLS := 3
const TRANSFER_REACH := CELL * TRANSFER_CELLS
const WALK_NEIGHBORS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE, Vector2i(-1, 1)]
enum Action { WALK, MANTLE, CLIMB }

class ApproachGraph extends AStar3D:
	func _compute_cost(from_id: int, to_id: int) -> float:
		var a := get_point_position(from_id)
		var b := get_point_position(to_id)
		var rise := absf(a.y - b.y)
		return a.distance_to(b) * (1. + 6. * rise * rise if rise >= .4 else 1.)

var facility: Node3D
var goal := Vector3.ZERO
var held := 0.
var route := PackedInt64Array()
var graph := ApproachGraph.new()
var finish := -1
var needs_validation := false
var cursor := 0
var stall_time := 0.
var best_distance := INF

func clear() -> void:
	facility = null
	held = 0.
	route.clear()
	graph.clear()
	needs_validation = false
	cursor = 0
	stall_time = 0.
	best_distance = INF

func begin(root: Node3D, top: Vector3) -> void:
	clear()
	facility = root
	goal = top

func plan(walker: CharacterBody3D) -> bool:
	var cells: Dictionary[Vector2i, int] = {}
	var treads: Array[Vector2i] = []
	var start := -1
	finish = -1
	var start_dist := INF
	var finish_dist := INF
	var space := walker.get_world_3d().direct_space_state
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = walker.capsule
	clearance.collision_mask = walker.collision_mask
	clearance.exclude = [walker.get_rid()]
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1, [walker.get_rid()])
	for z in range(-HALF_GRID, HALF_GRID + 1):
		for x in range(-HALF_GRID, HALF_GRID + 1):
			var at := goal + Vector3(x * CELL, 0., z * CELL)
			ray.from = at + Vector3.UP * 3.
			ray.to = at - Vector3.UP * 9.
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or hit.normal.y < .68: continue
			var point: Vector3 = hit.position
			var on_prop: bool = facility.is_ancestor_of(hit.collider) or facility == hit.collider
			if not on_prop and not walker.can_wade_to(Vector2(point.x, point.z)): continue
			clearance.transform.origin = point + Vector3.UP * (walker.capsule.height * .5 + .12)
			if not space.intersect_shape(clearance, 1).is_empty(): continue
			var cell := Vector2i(x, z)
			var id := cells.size()
			if on_prop: treads.append(cell)
			cells[cell] = id
			graph.add_point(id, point)
			var d := point.distance_to(walker.global_position)
			if d < start_dist:
				start_dist = d
				start = id
			d = point.distance_to(goal)
			# The marker can be above a tilted drumhead. Only nearby treads
			# at deck height count as a destination.
			if on_prop and absf(point.y - goal.y) < .85 and d < minf(1., finish_dist):
				finish_dist = d
				finish = id
	if finish < 0 or start < 0: return false
	if start_dist > 1.:
		# Standing on a narrow rock may leave the nearest usable cell just below.
		var drop := walker.global_position - graph.get_point_position(start)
		if drop.y <= 0. or drop.y > Climb.MAX_LEDGE or Vector2(drop.x, drop.z).length() > 1.: return false
	# Bevels and gaps between steps can leave a grid cell with no safe standing
	# position. A mantle can cross such a cell, but ordinary walking cannot.
	for cell: Vector2i in cells:
		var idx := cells[cell]
		var height := graph.get_point_position(idx).y
		for offset: Vector2i in WALK_NEIGHBORS:
			var other: int = cells.get(cell + offset, -1)
			if other < 0: continue
			var rise := graph.get_point_position(other).y - height
			if absf(rise) <= WALK_STEP:
				graph.connect_points(idx, other)
			elif rise > 0. and rise <= Climb.MAX_LEDGE:
				graph.connect_points(other, idx, false)
			elif rise < 0. and rise >= -Climb.MAX_LEDGE:
				graph.connect_points(idx, other, false)
	for cell in treads:
		var to_id := cells[cell]
		var target := graph.get_point_position(to_id)
		for dz in range(-TRANSFER_CELLS, TRANSFER_CELLS + 1):
			for dx in range(-TRANSFER_CELLS, TRANSFER_CELLS + 1):
				var offset := Vector2i(dx, dz)
				if offset.length_squared() > TRANSFER_CELLS * TRANSFER_CELLS: continue
				var from_id: int = cells.get(cell + offset, -1)
				if from_id < 0: continue
				var source := graph.get_point_position(from_id)
				var rise := target.y - source.y
				if rise <= WALK_STEP or rise > 4.5: continue
				if rise > Climb.MAX_LEDGE and walker.climbing.facility_wall_plan(facility, source, target).is_empty():
					continue
				graph.connect_points(from_id, to_id, false)
	return _route_from(start)

func _route_from(start: int) -> bool:
	route = graph.get_id_path(start, finish)
	needs_validation = true
	cursor = 0
	best_distance = INF
	stall_time = 0.
	return not route.is_empty()

func _action(index: int) -> Action:
	if index == 0: return Action.WALK
	var rise := graph.get_point_position(route[index]).y - graph.get_point_position(route[index - 1]).y
	if rise > Climb.MAX_LEDGE: return Action.CLIMB
	if rise > WALK_STEP: return Action.MANTLE
	return Action.WALK

func _validate_route(walker) -> bool:
	# Limit replanning to one candidate per physics tick. The live move will
	# check the same capsule again at the actual takeoff position.
	for i in range(1, route.size()):
		if _action(i) != Action.MANTLE: continue
		var takeoff: Transform3D = walker.global_transform
		takeoff.origin = graph.get_point_position(route[i - 1]) + Vector3.UP * .02
		var target := graph.get_point_position(route[i])
		if walker.climbing.plan_facility_mantle(facility, takeoff, target).is_empty():
			graph.disconnect_points(route[i - 1], route[i], false)
			if not _route_from(route[0]): clear()
			return false
	needs_validation = false
	return true

func retry(feet: Vector3) -> void:
	if cursor > 0:
		graph.disconnect_points(route[cursor - 1], route[cursor], false)
		if _route_from(graph.get_closest_point(feet)): return
	clear()

func _stalled(distance: float, delta: float) -> bool:
	if distance < best_distance - .025:
		best_distance = distance
		stall_time = 0.
	else:
		stall_time += delta
	return stall_time > .55

func monitor_wall(walker, delta: float) -> void:
	var distance: float = walker.global_position.distance_to(graph.get_point_position(route[cursor]))
	if _stalled(distance, delta):
		walker.climbing.release()
		retry(walker.global_position)

func steer(walker, delta: float) -> Vector2:
	if needs_validation and not _validate_route(walker): return Vector2.ZERO
	var feet: Vector3 = walker.global_position
	while cursor < route.size():
		var target := graph.get_point_position(route[cursor])
		var offset := Vector2(target.x - feet.x, target.z - feet.z)
		var rise := target.y - feet.y
		var tolerance := .30 if cursor + 1 < route.size() else .19
		if offset.length() < tolerance and absf(rise) < WALK_STEP:
			if cursor == route.size() - 1 and not walker.is_on_floor(): return Vector2.ZERO
			cursor += 1
			best_distance = INF
			stall_time = 0.
			continue
		if _stalled(feet.distance_to(target), delta):
			retry(feet)
			return Vector2.ZERO
		var action := _action(cursor)
		if action != Action.WALK and rise > WALK_STEP and offset.length() <= TRANSFER_REACH and walker.is_on_floor():
			if walker.climbing.try_facility_step(facility, target, action == Action.CLIMB):
				walker._begin_traversal()
		return offset.normalized()
	clear()
	return Vector2.ZERO
