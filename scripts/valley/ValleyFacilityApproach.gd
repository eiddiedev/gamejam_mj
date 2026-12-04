extends RefCounted
## Sample the ground and the actual facility mesh once per hold. Steep entry edges
## cost more than walking around, while low steps can connect separate platforms.
const CELL := .55
const HALF_GRID := 15
const HOLD := .16
class ApproachGraph extends AStar3D:
	func _compute_cost(from_id: int, to_id: int) -> float:
		var a := get_point_position(from_id)
		var b := get_point_position(to_id)
		var rise := absf(a.y - b.y)
		var flat := Vector2(a.x - b.x, a.z - b.z).length()
		var bridge_pen := 1.8 if flat > 0.85 else 1.0
		return a.distance_to(b) * bridge_pen * (1. + 6. * rise * rise if rise >= .4 else 1.)

var facility: Node3D
var goal := Vector3.ZERO
var held := 0.
var route := PackedVector3Array()
var cursor := 0
var stall_time := 0.
var best_distance := INF

func clear() -> void:
	facility = null
	held = 0.
	route.clear()
	cursor = 0
	stall_time = 0.
	best_distance = INF

func begin(root: Node3D, top: Vector3) -> void:
	clear()
	facility = root
	goal = top

func plan(walker: CharacterBody3D) -> bool:
	var graph := ApproachGraph.new()
	var cells: Dictionary[Vector2i, int] = {}
	var surfaces := PackedByteArray()
	var start := -1
	var finish := -1
	var start_dist := INF
	var finish_dist := INF
	var space := walker.get_world_3d().direct_space_state
	var clearance := PhysicsShapeQueryParameters3D.new()
	var body_cap := CapsuleShape3D.new()
	body_cap.radius = .28
	body_cap.height = 1.56
	clearance.shape = body_cap
	clearance.collision_mask = walker.collision_mask
	clearance.exclude = [walker.get_rid()]
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1, [walker.get_rid()])
	for z in range(-HALF_GRID, HALF_GRID + 1):
		for x in range(-HALF_GRID, HALF_GRID + 1):
			if x * x + z * z > HALF_GRID * HALF_GRID:
				continue
			var at := goal + Vector3(x * CELL, 0., z * CELL)
			ray.from = at + Vector3.UP * 3.
			ray.to = at - Vector3.UP * 9.
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or hit.normal.y < .68: continue
			var point: Vector3 = hit.position
			var on_prop: bool = facility.is_ancestor_of(hit.collider) or facility == hit.collider
			if not on_prop and not walker.can_wade_to(Vector2(point.x, point.z)): continue
			clearance.transform.origin = point + Vector3.UP * .92
			if not space.intersect_shape(clearance, 1).is_empty(): continue
			var id := surfaces.size()
			surfaces.append(int(on_prop))
			cells[Vector2i(x, z)] = id
			graph.add_point(id, point)
			var d := point.distance_to(walker.global_position)
			if d < start_dist:
				start_dist = d
				start = id
			d = point.distance_to(goal)
			if on_prop and d < finish_dist:
				finish_dist = d
				finish = id
	if start_dist > 1.2 or finish < 0: return false
	for cell: Vector2i in cells:
		var idx := cells[cell]
		var here := graph.get_point_position(idx)
		for offset: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var other: int = cells.get(cell + offset, -1)
			if other < 0: continue
			var there := graph.get_point_position(other)
			var rise := absf(here.y - there.y)
			var upper := idx if here.y > there.y else other
			if rise < .42 or (surfaces[upper] and rise < 4.5):
				graph.connect_points(idx, other)
		# Diagonal ground move only when both shared orthogonal cells are open (never cut corners into colliders).
		for offset: Vector2i in [Vector2i(1, 1), Vector2i(-1, 1)]:
			var other: int = cells.get(cell + offset, -1)
			if other < 0: continue
			var there := graph.get_point_position(other)
			var rise := absf(here.y - there.y)
			var upper := idx if here.y > there.y else other
			if rise < .42:
				if cells.has(cell + Vector2i(offset.x, 0)) and cells.has(cell + Vector2i(0, offset.y)):
					graph.connect_points(idx, other)
			elif surfaces[upper] and rise >= .26 and rise < 4.5:
				graph.connect_points(idx, other)
		# Bridge sloped rock skirts / overhanging rims (up to ~1.25m) onto or between facility ledges.
		for offset: Vector2i in [
			Vector2i(2, 0), Vector2i(0, 2), Vector2i(2, 1), Vector2i(1, 2),
			Vector2i(-2, 1), Vector2i(-1, 2)
		]:
			var other: int = cells.get(cell + offset, -1)
			if other < 0: continue
			if not (surfaces[idx] or surfaces[other]): continue
			var there := graph.get_point_position(other)
			var rise := absf(here.y - there.y)
			var upper := idx if here.y > there.y else other
			if surfaces[upper] and rise >= .26 and rise < 4.5:
				graph.connect_points(idx, other)
	route = graph.get_point_path(start, finish)
	return not route.is_empty()

func steer(walker, delta: float) -> Vector2:
	var feet: Vector3 = walker.global_position
	while cursor < route.size():
		var target := route[cursor]
		var offset := Vector2(target.x - feet.x, target.z - feet.z)
		var rise := target.y - feet.y
		# The capsule can reach a corner while its centre stays one radius from the mesh.
		var tolerance := .38 if cursor + 1 < route.size() else .26
		if offset.length() < tolerance and rise < .38:
			cursor += 1
			best_distance = INF
			stall_time = 0.
			continue
		var distance := feet.distance_to(target)
		if distance < best_distance - .025:
			best_distance = distance
			stall_time = 0.
		else:
			stall_time += delta
		if stall_time > 1.2: break
		var dir := offset.normalized()
		if rise > .30 and offset.length() < 1.55 and walker.is_on_floor():
			if walker.climbing.try_facility_step(facility, target, Vector3(dir.x, 0., dir.y)):
				walker._begin_traversal()
		return dir
	clear()
	return Vector2.ZERO
