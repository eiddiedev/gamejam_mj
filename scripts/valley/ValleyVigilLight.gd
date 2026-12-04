extends Node

var sources: Array[Dictionary] = []
var links: Array[Dictionary] = []
var shadow_ray := PhysicsRayQueryParameters3D.new()
var field: Node2D

func _ready() -> void:
	shadow_ray.collision_mask = 1

func is_blocked(a: Vector2, b: Vector2, height := .93) -> bool:
	if a.distance_squared_to(b) < 9.0:
		return false
	shadow_ray.from = field.floor_at(a,height)
	shadow_ray.to = field.floor_at(b, .85)
	shadow_ray.exclude = [field.stage.walker.get_rid()]
	return not field.stage.get_world_3d().direct_space_state.intersect_ray(shadow_ray).is_empty()

func light_blocked(a: Vector2, b: Vector2, height := .93, through_rails := true) -> bool:
	if not through_rails:
		return is_blocked(a, b, height)
	return a.distance_squared_to(b) >= 9. and field.rail_transparent_ray_blocked(field.floor_at(a,height),field.floor_at(b,.85))

func set_sources(active: Array[Dictionary], chains: Array[Dictionary]) -> void:
	sources = active
	links = chains

func is_position_lit(point: Vector2, ignore_occlusion := false) -> bool:
	return strength_at(point, ignore_occlusion) > 0.0

func strength_at(point: Vector2, ignore_occlusion := false) -> float:
	var strongest := 0.0
	for source in sources:
		var origin: Vector2 = source["position"]
		var distance_sq := point.distance_squared_to(origin)
		var radius: float = source["radius"]
		if distance_sq > radius * radius:
			continue
		if source.has("aim") and distance_sq > 225.0:
			var facing: Vector2 = source["aim"]
			if facing.dot(origin.direction_to(point)) < 0.72:
				continue
		if not ignore_occlusion and not source.get("ignore_occlusion", false):
			if light_blocked(origin, point, source.get("height", 0.93), source.get("through_rails", false)):
				continue
		strongest = maxf(strongest, 1.0 - 0.75 * sqrt(distance_sq) / radius)
	for chain in links:
		var width: float = chain.get("width", 16.0)
		if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point, chain["from"], chain["to"])) <= width * width:
			strongest = maxf(strongest, 0.65)
	return strongest
