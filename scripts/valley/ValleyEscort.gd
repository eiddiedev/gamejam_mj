extends RefCounted

# Keep the route independent of the atlas pin the player can change mid-march.
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const CELL := .72
const RADIUS := 12
const STALL_SECONDS := 8.0
var stall_anchor := Vector3.ZERO
var stalled_for := 0.0
var last_progress := Vector2.ZERO
var progress_time := 0.
var path := PackedVector3Array()
var cursor := 0
var destination := Vector3.ZERO
var previous_input := true
var ring_center := Vector2.ZERO
var ring_radius := 0.0
var ring_exit_dir := Vector2.ZERO
var ring_escape_time := 0.0
var avoid_center := Vector2.INF
var avoid_radius := 0.0
var consecutive_stalls := 0

func start(walker: CharacterBody3D, guide: Control, hearth: Vector3, index: int, origin_center := Vector2.INF, origin_ring_radius := 0.0) -> void:
	previous_input = walker.input_enabled
	walker.input_enabled = false
	walker.travel = Vector2.ZERO
	walker.allow_sprint = false
	walker.speed_multiplier = 1.65
	destination = hearth
	ring_center = Vector2.ZERO
	ring_radius = 0.0
	ring_exit_dir = Vector2.ZERO
	ring_escape_time = 0.0
	avoid_center = Vector2.INF
	avoid_radius = 0.0
	consecutive_stalls = 0
	# If the watcher starts perched on top of a fence/railing, step them down onto clear ground first.
	var initial_feet := Vector2(walker.global_position.x, walker.global_position.z)
	var rough_dir := (Vector2(hearth.x, hearth.z) - initial_feet).normalized()
	if origin_center.is_finite() and origin_ring_radius > 0.5 and initial_feet.distance_to(origin_center) >= origin_ring_radius - 0.35:
		avoid_center = origin_center
		avoid_radius = origin_ring_radius + 0.45
		var out_dir := (initial_feet - origin_center).normalized()
		if not out_dir.is_zero_approx():
			rough_dir = (rough_dir + out_dir).normalized()
	_rescue_if_perched(walker, rough_dir, false)
	stall_anchor = walker.global_position
	stalled_for = 0.
	var graph: AStar3D = guide.network
	var feet := Vector2(walker.global_position.x, walker.global_position.z)
	var outside_origin := origin_center.is_finite() and origin_ring_radius > 0.5 and feet.distance_to(origin_center) >= origin_ring_radius - 0.15
	var entry := graph.get_closest_point(walker.global_position)
	var entry_p := graph.get_point_position(entry)
	var entry_in_origin := outside_origin and Vector2(entry_p.x, entry_p.z).distance_to(origin_center) < origin_ring_radius + 0.75
	if guide.crosses_deep_water(walker.global_position, entry_p) or entry_in_origin:
		var shortest := INF
		for id in graph.get_point_ids():
			var p := graph.get_point_position(id)
			if outside_origin and Vector2(p.x, p.z).distance_to(origin_center) < origin_ring_radius + 0.75:
				continue
			var gap := walker.global_position.distance_squared_to(p)
			if gap < shortest and not guide.crosses_deep_water(walker.global_position, p):
				entry = id
				shortest = gap
	path = graph.get_point_path(entry, guide.camp_ids[index])
	path.append(hearth)
	if outside_origin:
		avoid_center = origin_center
		avoid_radius = origin_ring_radius + 0.45
		var clean := PackedVector3Array()
		for pt: Vector3 in path:
			if Vector2(pt.x, pt.z).distance_to(origin_center) >= origin_ring_radius + 0.65:
				clean.append(pt)
		if clean.is_empty():
			clean.append(hearth)
		path = clean
	cursor = 0
	# If the watcher finished the night inside a fenced campfire ring, guide them cleanly
	# around the hearth to a fence face so they vault out smoothly before marching along the road.
	if origin_center.is_finite() and origin_ring_radius > 0.5 and not outside_origin:
		if feet.distance_to(origin_center) < origin_ring_radius:
			ring_center = origin_center
			ring_radius = origin_ring_radius
			var road_target := Vector2(hearth.x, hearth.z)
			for pt: Vector3 in path:
				var p2 := Vector2(pt.x, pt.z)
				if p2.distance_to(origin_center) > origin_ring_radius + 1.8:
					road_target = p2
					break
			ring_exit_dir = (road_target - origin_center).normalized()
			if ring_exit_dir.is_zero_approx():
				ring_exit_dir = Vector2.RIGHT
			var outside_xz := origin_center + ring_exit_dir * (origin_ring_radius + 1.15)
			var prepend := PackedVector3Array()
			# If the central hearth lies directly between the watcher and the exit fence,
			# step tangentially around the hearth first so the vault faces straight outward.
			var from_center := feet - origin_center
			if from_center.length() > 0.25 and from_center.normalized().dot(ring_exit_dir) < 0.15:
				var perp := Vector2(-ring_exit_dir.y, ring_exit_dir.x)
				if perp.dot(from_center) < 0.0:
					perp = -perp
				var side_xz := origin_center + perp * maxf(1.35, minf(origin_ring_radius - 0.85, 1.75))
				prepend.append(Vector3(side_xz.x, Relief.height_at(side_xz), side_xz.y))
			prepend.append(Vector3(outside_xz.x, Relief.height_at(outside_xz), outside_xz.y))
			var trimmed := PackedVector3Array()
			for pt: Vector3 in path:
				if Vector2(pt.x, pt.z).distance_to(origin_center) > origin_ring_radius + 1.2:
					trimmed.append(pt)
			if trimmed.is_empty():
				trimmed.append(hearth)
			prepend.append_array(trimmed)
			path = prepend
	last_progress = Vector2(walker.position.x,walker.position.z)
	progress_time = 0.

func is_stalled(feet: Vector3, delta: float) -> bool:
	if path.is_empty(): return false
	if stall_anchor.distance_squared_to(feet) > 2.0 ** 2:
		stall_anchor = feet
		stalled_for = 0.0
	else:
		stalled_for += delta
	return stalled_for >= STALL_SECONDS

func advance(walker: CharacterBody3D, delta: float) -> bool:
	if walker.climbing.state != walker.Climbing.State.FREE:
		return false
	var here := walker.global_position
	var feet := Vector2(here.x,here.z)
	if feet.distance_to(Vector2(destination.x,destination.z)) <= 1.65 and absf(here.y-destination.y)<1.65:
		var eye := Vector3.UP * .8
		var ray := PhysicsRayQueryParameters3D.create(here + eye, destination + eye, walker.collision_mask, [walker.get_rid()])
		var ahead := walker.get_world_3d().direct_space_state.intersect_ray(ray)
		if ahead.is_empty() or not ahead.collider.is_in_group(walker.Climbing.VAULTABLE_RAIL):
			return true
	if path.is_empty(): return false
	while cursor < path.size()-1:
		var next := path[cursor]
		if feet.distance_to(Vector2(next.x,next.z)) > .48:
			break
		cursor += 1
	var target := path[cursor]
	walker.travel = feet.direction_to(Vector2(target.x,target.z))
	if ring_radius > 0.5:
		if feet.distance_to(ring_center) >= ring_radius + 0.35:
			avoid_center = ring_center
			avoid_radius = ring_radius + 0.45
			ring_radius = 0.0
			ring_escape_time = 0.0
			while cursor < path.size() - 1 and Vector2(path[cursor].x, path[cursor].z).distance_to(avoid_center) < avoid_radius:
				cursor += 1
		else:
			ring_escape_time += delta
			var outward := (feet - ring_center).normalized()
			if outward.is_zero_approx():
				outward = ring_exit_dir
			# Proactively vault outward over the ring fence as soon as we reach the perimeter.
			if walker.is_on_floor() and feet.distance_to(ring_center) >= maxf(1.05, ring_radius - 1.35):
				for ang_deg: float in [0.0, 22.0, -22.0, 45.0, -45.0]:
					var vdir := outward.rotated(deg_to_rad(ang_deg))
					if walker.climbing.try_grab(Vector3(vdir.x, 0.0, vdir.y), true):
						while cursor < path.size() - 1 and Vector2(path[cursor].x, path[cursor].z).distance_to(ring_center) < ring_radius + 0.4:
							cursor += 1
						progress_time = 0.0
						return false
			# Safety net: if squeezed inside a tight corner and unable to vault after 2.2s,
			# step cleanly outside the fence and continue the walking march to the next campfire.
			if ring_escape_time >= 2.2:
				var out_xz := ring_center + ring_exit_dir * (ring_radius + 1.15)
				walker.place_at_world(Vector3(out_xz.x, Relief.height_at(out_xz) + 0.11, out_xz.y))
				while cursor < path.size() - 1 and Vector2(path[cursor].x, path[cursor].z).distance_to(ring_center) < ring_radius + 0.4:
					cursor += 1
				avoid_center = ring_center
				avoid_radius = ring_radius + 0.45
				ring_radius = 0.0
				ring_escape_time = 0.0
				progress_time = 0.0
				return false
	if walker.is_on_floor() and walker.is_on_wall():
		for index in walker.get_slide_collision_count():
			var hit := walker.get_slide_collision(index)
			var obstacle := hit.get_collider() as Node
			if not is_instance_valid(obstacle) or not obstacle.is_in_group(walker.Climbing.VAULTABLE_RAIL): continue
			var face := hit.get_normal()
			var inward := -Vector3(face.x,0.,face.z).normalized()
			var in2 := Vector2(inward.x, inward.z)
			if walker.travel.dot(in2) < .15: continue
			if _vault_enters_avoid_ring(feet, in2): continue
			if walker.climbing.try_grab(inward, true):
				# A road waypoint can fall on the crest itself. Resume beyond it.
				while cursor < path.size()-1 and Vector2(path[cursor].x,path[cursor].z).distance_to(feet) < 1.35:
					cursor += 1
				progress_time = 0.
				return false
	progress_time += delta
	if progress_time >= .65:
		if feet.distance_squared_to(last_progress) < .28 ** 2:
			consecutive_stalls += 1
			var toward: Vector2 = walker.travel if walker.travel.length_squared() > 0.01 else Vector2.RIGHT
			if _rescue_if_perched(walker, toward, false):
				consecutive_stalls = 0
				_detour(walker, Vector2(walker.global_position.x, walker.global_position.z))
			elif not _try_vault_any_rail(walker, feet):
				_detour(walker, feet)
		else:
			consecutive_stalls = 0
		progress_time = 0.
		last_progress = Vector2(walker.global_position.x, walker.global_position.z)
	return false

func _vault_enters_avoid_ring(feet: Vector2, dir: Vector2) -> bool:
	if not avoid_center.is_finite() or avoid_radius <= 0.5:
		return false
	var landing := feet + dir.normalized() * 1.4
	return landing.distance_to(avoid_center) < avoid_radius

func _rescue_if_perched(walker: CharacterBody3D, prefer_dir: Vector2, force_unstick: bool) -> bool:
	var here := walker.global_position
	var feet := Vector2(here.x, here.z)
	var space := walker.get_world_3d().direct_space_state
	var perched := force_unstick
	if not perched:
		var down_ray := PhysicsRayQueryParameters3D.create(here + Vector3.UP * 0.45, here - Vector3.UP * 0.85, walker.collision_mask, [walker.get_rid()])
		var down_hit := space.intersect_ray(down_ray)
		if not down_hit.is_empty():
			var col := down_hit.collider as Node
			if is_instance_valid(col) and col.is_in_group(walker.Climbing.VAULTABLE_RAIL):
				perched = true
	if not perched:
		return false
	var base := prefer_dir.normalized() if prefer_dir.length_squared() > 0.01 else Vector2.RIGHT
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.37
	capsule.height = 1.4
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = capsule
	clearance.collision_mask = walker.collision_mask
	clearance.exclude = [walker.get_rid()]
	for radius: float in [1.35, 2.1, 2.9]:
		for deg: float in [0.0, 35.0, -35.0, 75.0, -75.0, 120.0, -120.0, 180.0]:
			var candidate := feet + base.rotated(deg_to_rad(deg)) * radius
			if avoid_center.is_finite() and avoid_radius > 0.5 and candidate.distance_to(avoid_center) < avoid_radius + 0.35:
				continue
			if not walker.can_wade_to(candidate):
				continue
			var ground := Relief.height_at(candidate)
			var ray := PhysicsRayQueryParameters3D.create(Vector3(candidate.x, ground + 1.2, candidate.y), Vector3(candidate.x, ground - 1.2, candidate.y), walker.collision_mask, [walker.get_rid()])
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or hit.normal.y < cos(walker.floor_max_angle):
				continue
			var col := hit.collider as Node
			if is_instance_valid(col) and col.is_in_group(walker.Climbing.VAULTABLE_RAIL):
				continue
			clearance.transform.origin = hit.position + Vector3.UP * 1.08
			if not space.intersect_shape(clearance, 1).is_empty():
				continue
			walker.velocity = Vector3.ZERO
			walker.place_at_world(hit.position + Vector3.UP * 0.08)
			return true
	return false

func _try_vault_any_rail(walker: CharacterBody3D, feet: Vector2) -> bool:
	if not walker.is_on_floor() or path.is_empty():
		return false
	var base_dir: Vector2 = walker.travel if walker.travel.length_squared() > 0.01 else Vector2.RIGHT
	for deg: float in [0.0, 28.0, -28.0, 55.0, -55.0]:
		var d: Vector2 = base_dir.rotated(deg_to_rad(deg))
		if _vault_enters_avoid_ring(feet, d):
			continue
		if walker.climbing.try_grab(Vector3(d.x, 0.0, d.y), true):
			while cursor < path.size() - 1 and Vector2(path[cursor].x, path[cursor].z).distance_to(feet) < 1.35:
				cursor += 1
			return true
	return false

# A repaired barricade or a player finishing behind a ruin can block the
# connection to the road. Only then survey the nearby floor and head clearance.
func _detour(walker: CharacterBody3D, feet: Vector2) -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-RADIUS,-RADIUS,RADIUS*2+1,RADIUS*2+1)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .37
	capsule.height = 1.4
	var space := walker.get_world_3d().direct_space_state
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = capsule
	clearance.collision_mask = walker.collision_mask
	clearance.exclude = [walker.get_rid()]
	var floor_ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO,Vector3.DOWN,walker.collision_mask,[walker.get_rid()])
	var ground := Relief.height_at(feet)
	var on_deck := walker.position.y-ground > .65
	for z in range(-RADIUS,RADIUS+1):
		for x in range(-RADIUS,RADIUS+1):
			var id := Vector2i(x,z)
			var p := feet + Vector2(id)*CELL
			var bed := Relief.height_at(p)
			var estimate := maxf(walker.position.y,bed) if on_deck else bed
			floor_ray.from = Vector3(p.x,estimate+.41,p.y)
			floor_ray.to = Vector3(p.x,estimate-.92,p.y)
			var floor_hit := space.intersect_ray(floor_ray)
			var solid: bool = floor_hit.is_empty() or floor_hit.normal.y < cos(walker.floor_max_angle) or not walker.can_wade_to(p)
			if not solid:
				clearance.transform.origin = floor_hit.position + Vector3.UP*1.08
				solid = not space.intersect_shape(clearance,1).is_empty()
			grid.set_point_solid(id,solid)
	grid.set_point_solid(Vector2i.ZERO,false)
	var end := cursor
	while end+1 < path.size() and feet.distance_to(Vector2(path[end+1].x,path[end+1].z)) < (RADIUS-1)*CELL:
		end += 1
	for rejoin in range(end,cursor-1,-1):
		var target := Vector2(path[rejoin].x,path[rejoin].z)
		var offset := (target-feet)/CELL
		var span := maxf(absf(offset.x),absf(offset.y))
		var goal := Vector2i((offset / maxf(1.,span/RADIUS)).round())
		if grid.is_point_solid(goal) or goal == Vector2i.ZERO:
			continue
		var steps := grid.get_id_path(Vector2i.ZERO,goal)
		if steps.size() < 2:
			continue
		var bypass := PackedVector3Array()
		for k in range(1,steps.size()):
			var p := feet+Vector2(steps[k])*CELL
			bypass.append(Vector3(p.x,walker.position.y,p.y))
		bypass.append_array(path.slice(rejoin))
		path = bypass
		cursor = 0
		return

func stop(walker: CharacterBody3D) -> void:
	walker.travel = Vector2.ZERO
	walker.velocity.x = 0.
	walker.velocity.z = 0.
	walker.input_enabled = previous_input
	walker.speed_multiplier = 1.
	walker.allow_sprint = true
	path.clear()
