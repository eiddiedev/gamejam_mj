extends "res://scripts/battle/LightManager.gd"

var field: Node2D

func _ready() -> void:
	shadow_ray.collision_mask = 1

func is_blocked(a: Vector2, b: Vector2, height := .93) -> bool:
	if a.distance_squared_to(b) < 9.0:
		return false
	shadow_ray.from = field.floor_at(a,height)
	shadow_ray.to = field.floor_at(b, .85)
	shadow_ray.exclude = [field.stage.walker.get_rid()]
	return not terrain.get_world_3d().direct_space_state.intersect_ray(shadow_ray).is_empty()

func light_blocked(a: Vector2, b: Vector2, height := .93) -> bool:
	return a.distance_squared_to(b) >= 9. and field.rail_transparent_ray_blocked(field.floor_at(a,height),field.floor_at(b,.85))
