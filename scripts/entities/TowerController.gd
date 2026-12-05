extends Node2D


var site_trait := ""
# Field-space half-span and depth of the built rail's actual collision box.
var rail_half_span := Vector2.ZERO
var rail_half_depth := 0.0
var signal_glow := 0.0
var kind := ""
var level := 0
var max_health := 0.0
var health := 0.0
var lit := false
var high_ground := false
var disabled := 0.0
var burn := 0.0
var spent := false
var will_time := 0.0
var will_used := false
var sworn := 0.0
var cooldown := 0.0
var idle := 0.0
var flash := 0.0
var look := Vector2.UP

func rail_contact(from: Vector2) -> Vector2:
	if rail_half_span.is_zero_approx():
		return position
	var centerline := Geometry2D.get_closest_point_to_segment(from, position - rail_half_span, position + rail_half_span)
	return centerline.move_toward(from, rail_half_depth)

func install(type: String, rank: int, vitality: float) -> void:
	kind = type
	level = rank
	max_health = vitality
	health = vitality
	lit = type == "brazier"
	burn = 0.0
	spent = false
	disabled = 0.0
	cooldown = 0.0
	idle = 0.0
	will_time = 0.0

func is_destroyed() -> bool:
	return level == 0 and max_health > 0.0

func clear() -> void:
	kind = ""
	level = 0
	lit = false
	health = 0.0
	will_time = 0.0
