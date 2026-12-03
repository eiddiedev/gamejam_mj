class_name BiomeHazardSystem
extends RefCounted

var battle: Node2D
var weather_age := 0.0
var weather_left := 0.0
var crystal_power := 0.0
var bridge_cooldown := 0.0


func setup(level: Node2D) -> void:
	battle = level
	reset_weather()
	crystal_power = 0.0
	bridge_cooldown = 0.0


func reset_weather() -> void:
	weather_age = 0.0
	weather_left = 0.0


func tick(delta: float) -> void:
	weather_left = maxf(0.0, weather_left - delta)
	crystal_power = maxf(0.0, crystal_power - delta)
	bridge_cooldown = maxf(0.0, bridge_cooldown - delta)
	if not battle.night or battle.biome == 2:
		return
	weather_age += delta
	var period: float = [40.0, 45.0, 0.0, 30.0][battle.biome]
	if weather_age < period:
		return
	weather_age -= period
	match battle.biome:
		0:
			weather_left = 8.0
			battle.announce("苔沼迷雾升起 · 所有光照半径缩小 30%")
		1:
			weather_left = 7.0
			for index in battle.outer_slots:
				var outer: Vector2 = battle.slot_points[index]
				var shielded: bool = battle.combat.towers.any(func(tower): return tower.kind == "barricade" and tower.health > 0.0 and tower.position.distance_to(outer) <= 110.0)
				if not shielded:
					battle.combat.extinguish_index(index)
			battle.announce("沙暴抵达 · 无路障挡风的外侧火盆熄灭")
		3:
			crystal_power = 7.0
			weather_left = 7.0
			battle.announce("裂隙脉冲 · 晶簇附近的怪物得到移速与护甲强化")


func is_harsh_weather() -> bool:
	return (battle.biome == 0 and weather_left > 0.0) or battle.biome == 3


func crystal_buff_at(at: Vector2) -> bool:
	if crystal_power <= 0.0:
		return false
	for crystal in battle.crystals:
		if crystal["hp"] > 0.0 and at.distance_squared_to(crystal["position"]) <= 162.0 ** 2:
			return true
	return false


func damage_crystal(index: int, damage: float) -> void:
	var crystal: Dictionary = battle.crystals[index]
	if crystal["hp"] <= 0.0:
		return
	crystal["hp"] = maxf(0.0, crystal["hp"] - damage)
	if crystal["hp"] == 0.0:
		battle.run.gain_materials(0, 5)
		battle.announce("裂隙晶簇已摧毁")


func damage_crystals_at(origin: Vector2, facing: Vector2, reach: float, damage: float) -> void:
	for index in range(battle.crystals.size()):
		var delta: Vector2 = battle.crystals[index]["position"] - origin
		if delta.length() <= reach and (delta.length() < 20.0 or facing.dot(delta.normalized()) > 0.33):
			damage_crystal(index, damage)
