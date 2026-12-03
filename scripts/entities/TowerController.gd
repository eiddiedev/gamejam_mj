extends Node2D


var site_trait := ""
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

func clear() -> void:
	kind = ""
	level = 0
	lit = false
	health = 0.0
	will_time = 0.0
