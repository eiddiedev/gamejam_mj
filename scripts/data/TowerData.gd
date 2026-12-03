class_name TowerData
extends Resource

@export var base_price: Vector2i = Vector2i.ZERO
@export var health_by_level: PackedFloat32Array = PackedFloat32Array()


static func create(price: Vector2i, health: Array[float]) -> TowerData:
	var data := TowerData.new()
	data.base_price = price
	data.health_by_level = PackedFloat32Array(health)
	return data


func cost_at(level: int = 1) -> Vector2i:
	var multiplier := 1.0 + float(level - 1) * 0.52
	return Vector2i(ceili(base_price.x * multiplier), ceili(base_price.y * multiplier))


func health_at(level: int) -> float:
	if health_by_level.is_empty():
		return 0.0
	return health_by_level[clampi(level - 1, 0, health_by_level.size() - 1)]
