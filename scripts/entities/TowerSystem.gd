class_name TowerSystem
extends RefCounted

const Slot = preload("res://scripts/entities/TowerController.gd")
const Enemy = preload("res://scripts/entities/EnemyController.gd")
const TowerDef = preload("res://scripts/data/TowerData.gd")
const FIELD_GOLD := Color("#e8b578")
const BARRICADE_LIGHT := 76.0
const MAX_LEVEL := 3
const BALLISTA_DAMAGE := [18.0, 24.0, 30.0]

var combat: Node2D
var battle: Node2D
var oath_book: Node
var tower_defs: Dictionary[String, TowerDef] = {}
var towers: Array[Slot] = []
var links: Array[Dictionary] = []
var crit_gauge := 0.0


func _init() -> void:
	tower_defs["brazier"] = TowerDef.create(Vector2i(13, 4), [95.0, 128.0, 157.0])
	tower_defs["ballista"] = TowerDef.create(Vector2i(23, 14), [87.0, 119.0, 152.0])
	tower_defs["barricade"] = TowerDef.create(Vector2i(12, 8), [158.0, 235.0, 315.0])
	tower_defs["oil"] = TowerDef.create(Vector2i(11, 6), [55.0, 68.0, 78.0])


func get_def(kind: String) -> TowerDef:
	return tower_defs[kind] if tower_defs.has(kind) else null


func setup(owner_combat: Node2D, level: Node2D, oaths: Node) -> void:
	combat = owner_combat
	battle = level
	oath_book = oaths
	towers.clear()
	links.clear()
	crit_gauge = 0.0
	for index: int in range(battle.slot_points.size()):
		var slot := Slot.new()
		slot.position = battle.slot_points[index]
		slot.site_trait = battle.support_trait(index)
		slot.high_ground = index in battle.high_slots
		slot.name = "Slot %02d" % (index + 1)
		combat.add_child(slot)
		towers.append(slot)


func cost(kind: String, level := 1, index := -1) -> Vector2i:
	var data := get_def(kind)
	if data == null:
		return Vector2i.ZERO
	var base := data.cost_at(level)
	if index >= 0 and index < towers.size():
		return battle.installation_price(index,level,base)
	return base


func affordable(price: Vector2i) -> bool:
	return battle.run.embers >= price.x and battle.run.bone >= price.y


func price_text(price: Vector2i) -> String:
	if price.x == 0:
		return "%d 骨材" % price.y
	if price.y == 0:
		return "%d 余烬" % price.x
	return "%d 余烬  /  %d 骨材" % [price.x, price.y]


func spend(price: Vector2i) -> bool:
	if not battle.run.spend_materials(price.x, price.y):
		battle.announce("材料不足 · " + price_text(price))
		return false
	return true


func ballista_radius(slot: Slot) -> float:
	return 320.0 * (1.25 if slot.high_ground else 1.0)


func brazier_radius(rank: int) -> float:
	return 180.0 if rank == 1 else 240.0


func oil_radius(rank: int) -> float:
	return 46.0 if rank == 1 else 61.0


func build(index: int, kind: String) -> bool:
	var data := get_def(kind)
	if battle.night or index < 0 or index >= towers.size() or data == null:
		return false
	var slot := towers[index]
	if slot.level > 0 or not spend(cost(kind,1,index)):
		return false
	var rank: int = clampi(battle.run.blueprints.get(kind, 1), 1, 3)
	var hp_scale: float = battle.barricade_hp_scale() if (kind == "barricade" and battle.has_method("barricade_hp_scale")) else (1.30 if battle.run.relics.has("重铸铁砧") else 1.0)
	slot.install(kind, rank, data.health_at(rank) * hp_scale)
	refresh_links()
	battle.play_cue("wall")
	if slot.site_trait != "ring_gate":
		var purpose: String = battle.fixture_purpose(index) if battle.has_method("fixture_purpose") else "等级 %d" % rank
		battle.announce("%s已修复 · %s" % [battle.support_name[index], purpose])
	combat.add_ring(slot.position, 36.0, FIELD_GOLD, 0.52)
	return true


func upgrade_ring_bulk(reserve_bone := 0) -> Dictionary:
	if not battle.has_method("ring_upgrade_plan"):
		return {"ok": false}
	var plan: Dictionary = battle.ring_upgrade_plan(reserve_bone)
	var gained := int(plan.get("levels_gained", 0))
	if gained <= 0:
		plan["ok"] = false
		return plan
	var total_cost: Vector2i = plan.get("total_cost", Vector2i.ZERO)
	if not spend(total_cost):
		plan["ok"] = false
		return plan
	var target_level := int(plan.get("target_level", 1))
	var data := get_def("barricade")
	var hp_scale: float = battle.barricade_hp_scale() if battle.has_method("barricade_hp_scale") else (1.30 if battle.run.relics.has("重铸铁砧") else 1.0)
	var target_hp := data.health_at(target_level) * hp_scale
	var built_count := 0
	for idx: int in battle.ring_slot_indices:
		if idx >= 0 and idx < towers.size() and towers[idx].level > 0 and towers[idx].health > 0.0:
			built_count += 1
	var raise_all: bool = built_count >= 2 or battle.ring_slot_indices.size() <= 1
	for idx: int in battle.ring_slot_indices:
		if idx < 0 or idx >= towers.size():
			continue
		var slot := towers[idx]
		if not raise_all and (slot.level == 0 or slot.health <= 0.0):
			continue
		if battle.night and slot.level > 0 and slot.health > 0.0:
			slot.level = maxi(slot.level, target_level)
			slot.max_health = maxf(slot.max_health, target_hp)
			slot.health = slot.max_health
		else:
			var next_lv := maxi(slot.level, target_level)
			var next_hp := data.health_at(next_lv) * hp_scale
			slot.install("barricade", next_lv, next_hp)
		combat.add_ring(slot.position, 48.0, FIELD_GOLD, 0.57)
	refresh_links()
	battle.play_cue("wall")
	var from_lv := int(plan.get("from_level", 1))
	var msg := ""
	if gained >= 2:
		msg = "营火环营整体连升 Lv.%d → Lv.%d（消耗 %s）" % [from_lv, target_level, price_text(total_cost)]
	else:
		msg = "营火环营整体升至 Lv.%d（消耗 %s）" % [target_level, price_text(total_cost)]
	if bool(plan.get("maxed", false)):
		msg += " · 已满级"
	else:
		var short: Vector2i = plan.get("shortage", Vector2i.ZERO)
		var miss := PackedStringArray()
		if short.x > 0: miss.append("余烬 ×%d" % short.x)
		if short.y > 0: miss.append("骨材 ×%d" % short.y)
		if not miss.is_empty():
			msg += " · 升至 Lv.%d 还差 %s" % [int(plan.get("next_level", target_level + 1)), " / ".join(miss)]
	battle.announce(msg)
	plan["ok"] = true
	return plan


func upgrade_plan(index: int, reserve_bone := 0) -> Dictionary:
	if index < 0 or index >= towers.size():
		return {"from_level": 0, "target_level": 0, "levels_gained": 0, "total_cost": Vector2i.ZERO, "next_level": 1, "shortage": Vector2i.ZERO, "maxed": false}
	if battle.has_method("ring_upgrade_plan") and index in battle.ring_slot_indices:
		return battle.ring_upgrade_plan(reserve_bone)
	var slot := towers[index]
	var data := get_def(slot.kind)
	if slot.level == 0 or slot.health <= 0.0 or data == null:
		return {"from_level": 0, "target_level": 0, "levels_gained": 0, "total_cost": Vector2i.ZERO, "next_level": 1, "shortage": Vector2i.ZERO, "maxed": false}
	var cur := int(slot.level)
	if cur >= MAX_LEVEL:
		return {"from_level": cur, "target_level": cur, "levels_gained": 0, "total_cost": Vector2i.ZERO, "next_level": cur, "shortage": Vector2i.ZERO, "maxed": true}
	var rem_embers := int(battle.run.embers)
	var rem_bone := int(battle.run.bone)
	var target := cur
	var total_cost := Vector2i.ZERO
	var next_lv := cur + 1
	var shortage := Vector2i.ZERO
	for lv in range(cur + 1, MAX_LEVEL + 1):
		var step: Vector2i = cost(slot.kind, lv, index)
		if rem_embers >= step.x and rem_bone - step.y >= reserve_bone:
			rem_embers -= step.x
			rem_bone -= step.y
			total_cost += step
			target = lv
			next_lv = lv + 1
		else:
			next_lv = lv
			shortage = Vector2i(maxi(0, step.x - rem_embers), maxi(0, step.y - maxi(0, rem_bone - reserve_bone)))
			break
	return {
		"from_level": cur,
		"target_level": target,
		"levels_gained": target - cur,
		"total_cost": total_cost,
		"next_level": next_lv,
		"shortage": shortage,
		"maxed": target >= MAX_LEVEL,
	}


func upgrade_bulk(index: int, reserve_bone := 0) -> Dictionary:
	if index < 0 or index >= towers.size():
		return {"ok": false}
	if battle.has_method("ring_upgrade_plan") and index in battle.ring_slot_indices:
		return upgrade_ring_bulk(reserve_bone)
	var slot := towers[index]
	var data := get_def(slot.kind)
	if slot.level == 0 or slot.level >= MAX_LEVEL or slot.health <= 0.0 or data == null:
		return {"ok": false}
	if battle.night and night_work(index) != &"upgrade":
		return {"ok": false}
	var plan := upgrade_plan(index, reserve_bone)
	var gained := int(plan.get("levels_gained", 0))
	if gained <= 0:
		plan["ok"] = false
		return plan
	var total_cost: Vector2i = plan.get("total_cost", Vector2i.ZERO)
	if not spend(total_cost):
		plan["ok"] = false
		return plan
	var from_lv := int(plan.get("from_level", slot.level))
	var target_lv := int(plan.get("target_level", from_lv + 1))
	var effects := PackedStringArray()
	var old_hp := slot.max_health
	var ratio: float = (slot.max_health / data.health_at(from_lv)) if battle.night else (battle.barricade_hp_scale() if (slot.kind == "barricade" and battle.has_method("barricade_hp_scale")) else (1.30 if battle.run.relics.has("重铸铁砧") else 1.0))
	for lv in range(from_lv + 1, target_lv + 1):
		var e := upgrade_effect_for_rank(slot, lv)
		if not e.is_empty():
			effects.append(e)
	var next_health := data.health_at(target_lv) * ratio
	if battle.night:
		slot.level = target_lv
		slot.max_health = next_health
		slot.health = next_health
	else:
		slot.install(slot.kind, target_lv, next_health)
	refresh_links()
	battle.play_cue("wall")
	var dur_str := "耐久 +%d" % roundi(next_health - old_hp)
	var effect_summary := ("；".join(effects) + " · " + dur_str) if not effects.is_empty() else dur_str
	var msg := ""
	if gained >= 2:
		msg = "%s一键连升 Lv.%d → Lv.%d（消耗 %s）· %s" % [battle.support_name[index], from_lv, target_lv, price_text(total_cost), effect_summary]
	else:
		msg = "%s已升级至 Lv.%d（消耗 %s）· %s" % [battle.support_name[index], target_lv, price_text(total_cost), effect_summary]
	if bool(plan.get("maxed", false)):
		msg += " · 已满级"
	else:
		var short: Vector2i = plan.get("shortage", Vector2i.ZERO)
		var miss := PackedStringArray()
		if short.x > 0: miss.append("余烬 ×%d" % short.x)
		if short.y > 0: miss.append("骨材 ×%d" % short.y)
		if not miss.is_empty():
			msg += " · 升至 Lv.%d 还差 %s" % [int(plan.get("next_level", target_lv + 1)), " / ".join(miss)]
	battle.announce(msg)
	combat.add_ring(slot.position, 48.0, FIELD_GOLD, 0.57)
	plan["ok"] = true
	return plan


func upgrade(index: int) -> bool:
	if index < 0 or index >= towers.size():
		return false
	var slot := towers[index]
	var data := get_def(slot.kind)
	if slot.level == 0 or slot.level >= MAX_LEVEL or slot.health <= 0.0 or data == null:
		return false
	if battle.night and night_work(index) != &"upgrade":
		return false
	var next := slot.level + 1
	if not spend(cost(slot.kind,next,index)):
		return false
	var effect := upgrade_effect(index)
	var next_health := upgraded_health(slot, data)
	if battle.night:
		# Keep the night's cooldowns and one-use effects when raising a rank.
		slot.level = next
		slot.max_health = next_health
		slot.health = next_health
	else:
		slot.install(slot.kind, next, next_health)
	refresh_links()
	battle.play_cue("wall")
	battle.announce("%s已升级至 Lv.%d · %s" % [battle.support_name[index], slot.level, effect])
	combat.add_ring(slot.position, 48.0, FIELD_GOLD, 0.57)
	return true


func upgraded_health(slot: Slot, data: TowerDef) -> float:
	var next := data.health_at(slot.level + 1)
	if battle.night:
		return next * (slot.max_health / data.health_at(slot.level))
	return next * (1.30 if battle.run.relics.has("重铸铁砧") else 1.0)


func upgrade_label(index: int) -> String:
	var level := towers[index].level
	return "已满级 Lv.%d" % MAX_LEVEL if level >= MAX_LEVEL else "升级至 Lv.%d" % (level + 1)


func upgrade_effect_for_rank(slot: Slot, next: int) -> String:
	match slot.site_trait:
		"kiln": return "每次产出多 1 余烬"
		"alarm": return "警戒半径 +14"
		"capstan": return "拘束半径 +12，拘束延长 0.28 秒"
		"sluice": return "洪流半径 +12，击退力度 +12"
		_:
			match slot.kind:
				"ballista":
					var extra := "穿透身后 1 名敌人" if next == 2 else "优先狙击精英或重敌，对护甲目标破甲暴击"
					return "单发伤害 +%d，%s" % [BALLISTA_DAMAGE[next - 1] - BALLISTA_DAMAGE[next - 2], extra]
				"brazier":
					return "照明半径 +60，灼烧照亮的敌人" if next == 2 else "和邻近灯盆连光，减速经过的敌人"
				"barricade":
					return "反伤 10 点" if next == 2 else "每秒恢复 3.2 耐久，照亮周围"
				"oil":
					return "火圈半径 +15，每秒伤害 +3，灼烧破甲" if next == 2 else "火圈多燃烧 4 秒，点燃时击退并伤敌"
	return ""


func upgrade_effect(index: int) -> String:
	var slot := towers[index]
	var next := slot.level + 1
	var durability := "耐久 +%d" % roundi(upgraded_health(slot, get_def(slot.kind)) - slot.max_health)
	var effect := upgrade_effect_for_rank(slot, next)
	return durability if effect.is_empty() else "%s · %s" % [effect, durability]


func night_work(index: int) -> StringName:
	var slot := towers[index]
	if slot.level == 0 or slot.health <= 0.0:
		return &""
	if slot.health < slot.max_health - 0.01:
		return &"repair"
	return &"upgrade" if slot.level < MAX_LEVEL else &""


func slot_hint(index: int, night: bool) -> String:
	var slot := towers[index]
	var label: String = battle.support_name[index]
	if not night:
		return "E  查看" + label if slot.level == 0 else "E  %s · Lv.%d" % [label, slot.level]
	match night_work(index):
		"repair": return "E  修复 %s（%s）" % [label,price_text(repair_price(index))]
		"upgrade": return "E  %s %s" % [label,upgrade_label(index)]
	return service_hint(index)


func service_hint(index: int) -> String:
	var label: String = battle.support_name[index]
	match service_action(index):
		"sluice": return "E  开闸放水"
		"relight": return "E  恢复%s（5 余烬）" % label
		"ignite": return "E  用提灯引燃火油"
	return ""


func service_action(index: int) -> StringName:
	var slot := towers[index]
	if slot.level == 0 or slot.health <= 0.0:
		return &""
	if slot.site_trait == "sluice":
		if slot.cooldown <= 0.0:
			return &"sluice"
	elif slot.kind == "brazier" and not slot.lit:
		return &"relight"
	elif slot.kind == "oil" and not slot.spent:
		return &"ignite"
	return &"repair" if slot.health < slot.max_health - 0.01 else &""


func service_slot(index: int) -> bool:
	match service_action(index):
		"sluice": return release_sluice(towers[index],combat.enemies)
		"relight": return relight(index)
		"ignite":
			if not battle.lantern_on or battle.oil <= 0.0:
				battle.announce("引燃火油需要开启提灯")
				return false
			return ignite_oil(index)
		"repair": return repair(index)
	return false


func repair_price(index: int) -> Vector2i:
	return battle.installation_price(index,1,Vector2i(8,6))


func repair(index: int) -> bool:
	if index < 0 or index >= towers.size():
		return false
	var slot := towers[index]
	if slot.health <= 0.0 or slot.health >= slot.max_health - 0.01 or not spend(repair_price(index)):
		return false
	slot.health = minf(slot.max_health, slot.health + 58.0)
	if repair_price(index).x > 0:
		combat.ember_spent("repair")
	battle.play_cue("wood")
	battle.announce("工事已修复")
	combat.add_ring(slot.position, 31.0, FIELD_GOLD, 0.48)
	return true


func relight(index: int) -> bool:
	if index < 0 or index >= towers.size():
		return false
	var slot := towers[index]
	if slot.kind != "brazier" or slot.lit or slot.health <= 0.0 or not spend(Vector2i(5, 0)):
		return false
	slot.lit = true
	refresh_links()
	battle.play_cue("fuel")
	combat.add_ring(slot.position, 37.0, FIELD_GOLD, 0.62)
	battle.announce("烽火盆重新点燃")
	return true


func extinguish_index(index: int) -> bool:
	if index < 0 or index >= towers.size():
		return false
	return extinguish(towers[index])


func extinguish_near(position_value: Vector2, radius: float) -> PackedVector2Array:
	var affected := PackedVector2Array()
	for slot: Slot in towers:
		if slot.position.distance_squared_to(position_value) <= radius * radius and extinguish(slot):
			affected.append(slot.position)
	return affected


func extinguish(slot: Slot) -> bool:
	if slot.kind != "brazier" or not slot.lit:
		return false
	slot.lit = false
	refresh_links()
	combat.light_lost(slot.position)
	combat.add_ring(slot.position, 31.0, Color("#ae91a4"), 0.7)
	return true


func light_sources() -> Array[Dictionary]:
	var sources: Array[Dictionary] = []
	for slot in towers:
		if slot.site_trait == "alarm" and slot.level > 0:
			if slot.signal_glow > 0.0:
				sources.append({"position": slot.position, "radius": 150.0 + 14.0 * slot.level, "energy": 0.48, "ignore_occlusion": true})
		elif slot.site_trait == "kiln" and slot.level > 0 and slot.lit:
			sources.append({"position": slot.position, "radius": 64.0, "energy": 0.4})
		elif slot.kind == "brazier" and slot.lit and slot.health > 0.0:
			sources.append({"position": slot.position, "radius": brazier_radius(slot.level), "ignore_occlusion": slot.high_ground,
				"energy": 0.66 if slot.level == 1 else 0.74})
		elif slot.kind == "barricade" and (slot.level >= 3 or slot.will_time > 0.0):
			sources.append({"position": slot.position, "radius": BARRICADE_LIGHT, "energy": 0.50})
		elif slot.kind == "oil" and slot.burn > 0.0:
			sources.append({"position": slot.position, "radius": oil_radius(slot.level), "energy": 0.49})
	return sources


func refresh_links() -> void:
	links.clear()
	var bond: Dictionary = oath_book.bond_modifiers(combat.owned_oaths())
	if not bond.is_empty():
		for first in range(towers.size()):
			var a := towers[first]
			if a.level == 0:
				continue
			for second in range(first + 1, towers.size()):
				var b := towers[second]
				if b.level != 0 and a.position.distance_to(b.position) <= bond.range:
					links.append({"from": a.position, "to": b.position, "width": bond.width,
						"dps": bond.dps, "slow": bond.slow})
	for a in towers:
		if a.kind != "brazier" or not a.lit or a.level < 3:
			continue
		var adjacent: Slot
		var radius := 400.0
		for b in towers:
			var distance := a.position.distance_to(b.position)
			if b != a and b.kind == "brazier" and b.lit and distance < radius:
				adjacent = b
				radius = distance
		if adjacent != null:
			links.append({"from": a.position, "to": adjacent.position, "width": 16.0, "dps": 0.0, "slow": 0.25})


func reset_night() -> void:
	for slot in towers:
		slot.will_used = false
		slot.spent = false
		slot.burn = 0.0
		slot.cooldown = 12.0 if slot.site_trait == "kiln" else 0.0
		slot.signal_glow = 0.0
	refresh_links()


func step_all(delta: float, repair_rate: float, enemies: Array[Enemy]) -> void:
	refresh_links()
	for slot: Slot in towers:
		step_slot(slot, delta, repair_rate, enemies)


func step_slot(slot: Slot, delta: float, repair_rate: float, enemies: Array[Enemy]) -> void:
	if slot.level == 0:
		return
	slot.flash = maxf(0.0, slot.flash - delta)
	slot.signal_glow = maxf(0.0, slot.signal_glow - delta)
	slot.disabled = maxf(0.0, slot.disabled - delta)
	slot.sworn = maxf(0.0, slot.sworn - delta)
	slot.cooldown = maxf(0.0, slot.cooldown - delta)
	if slot.kind == "ballista":
		slot.idle += delta
	if slot.will_time > 0.0:
		slot.will_time = maxf(0.0, slot.will_time - delta)
		if slot.will_time == 0.0:
			slot.clear()
		return
	var repair_amount := 3.2 if slot.kind == "barricade" and slot.level == 3 else 0.0
	if repair_rate > 0.0 and slot.position.distance_squared_to(battle.player) <= 170.0 ** 2:
		repair_amount += repair_rate
	slot.health = minf(slot.max_health, slot.health + repair_amount * delta)
	if not battle.night:
		return
	if slot.site_trait in ["alarm", "capstan", "kiln", "sluice"]:
		if slot.cooldown <= 0.0 and slot.disabled <= 0.0:
			operate_works(slot, enemies)
		return
	match slot.kind:
		"ballista":
			if slot.disabled <= 0.0 and slot.cooldown == 0.0:
				fire_ballista(slot, enemies)
		"brazier":
			if slot.lit and slot.level >= 2:
				var radius: float = brazier_radius(slot.level) * battle.light_radius_scale()
				for foe in enemies:
					if not foe.removed and foe.position.distance_squared_to(slot.position) <= radius ** 2 and battle.light_manager.is_position_lit(foe.position, slot.high_ground):
						combat.damage_enemy(foe, 3.5 * delta, true, true)
		"oil":
			update_oil(slot, delta, enemies)


func operate_works(slot: Slot, enemies: Array[Enemy]) -> void:
	match slot.site_trait:
		"kiln":
			if slot.lit:
				battle.run.gain_materials(2 + slot.level, 0)
				slot.cooldown = 12.0
				combat.add_ring(slot.position, 24.0, FIELD_GOLD, 0.4)
		"alarm":
			var radius := 150.0 + slot.level * 14.0
			var incoming: Enemy
			for foe in enemies:
				if not foe.removed and foe.position.distance_to(slot.position) <= radius:
					foe.marked = maxf(foe.marked, 2.5)
					if incoming == null or foe.position.distance_squared_to(slot.position) < incoming.position.distance_squared_to(slot.position):
						incoming = foe
					slot.signal_glow = 2.5
			if slot.signal_glow > 0.0:
				if incoming != null:
					battle.sound_bridge_alarm(incoming.lane)
				slot.cooldown = 6.0
				combat.add_ring(slot.position, radius, Color("#cbb780"), 0.60)
		"capstan":
			var victim: Enemy
			var nearest := 102.0 + 12.0 * slot.level
			for foe in enemies:
				var distance := foe.position.distance_to(slot.position)
				if not foe.removed and foe.kind != Enemy.MOTH and distance < nearest:
					nearest = distance
					victim = foe
			if victim != null:
				victim.knock += victim.position.direction_to(slot.position) * minf(42.0, nearest)
				victim.rooted = maxf(victim.rooted, 1.1 + 0.28 * slot.level)
				slot.cooldown = 4.5
				combat.add_shot(slot.position, victim.position, Color("#ad9c78"), 0.28)


func release_sluice(slot: Slot, enemies: Array[Enemy]) -> bool:
	var reach := 105.0 + 12.0 * slot.level
	for foe in enemies:
		if foe.removed or foe.kind == Enemy.MOTH or foe.position.distance_to(slot.position) > reach:
			continue
		var downstream: Vector2 = battle.fire_point.direction_to(foe.position)
		foe.knock += downstream * (52.0 + 12.0 * slot.level)
		foe.stagger = maxf(foe.stagger, 0.65)
		foe.burned = 0.0
		foe.lamp_brand_left = 0.
		if foe.kind == Enemy.SHADE:
			foe.revealed_left = maxf(foe.revealed_left,3.)
			foe.lit = true
	slot.cooldown = 9.0
	battle.play_cue("wall")
	combat.add_ring(slot.position, reach, Color("#a3c5c1"), 0.62)
	battle.announce("水闸已开 · 洪流冲退近处的地面敌人")
	return true


func update_oil(slot: Slot, delta: float, enemies: Array[Enemy]) -> void:
	if slot.burn > 0.0:
		slot.burn = maxf(0.0, slot.burn - delta)
		for foe in enemies:
			if not foe.removed and foe.kind != Enemy.MOTH and foe.position.distance_squared_to(slot.position) <= oil_radius(slot.level) ** 2:
				foe.burned = maxf(foe.burned, 1.2)
				if slot.level >= 2:
					foe.sundered = maxf(foe.sundered, 1.3)
				combat.damage_enemy(foe, (16.0 if slot.level == 1 else 19.0) * delta, true, true)
		if slot.burn == 0.0:
			combat.light_lost(slot.position)
	elif not slot.spent and ground_target_in(slot.position, oil_radius(slot.level), enemies):
		var player_pos: Vector2 = battle.player
		var lamp_radius := 106.4 if battle.biome == 0 and battle.hazards.is_harsh_weather() else 152.0
		var near_lamp: bool = battle.lantern_on and battle.oil > 0.0 and player_pos.distance_to(slot.position) <= lamp_radius
		var direction: Vector2 = battle.aim
		if near_lamp and (player_pos.distance_squared_to(slot.position) <= 20.0 ** 2 or direction.dot(player_pos.direction_to(slot.position)) >= 0.72):
			ignite(slot, enemies)


func ground_target_in(point: Vector2, radius: float, enemies: Array[Enemy]) -> bool:
	for foe in enemies:
		if not foe.removed and foe.kind != Enemy.MOTH and foe.position.distance_squared_to(point) <= radius * radius:
			return true
	return false


func ignite_oil(index: int) -> bool:
	return ignite(towers[index], combat.enemies) if index >= 0 and index < towers.size() else false


func ignite(slot: Slot, enemies: Array[Enemy]) -> bool:
	if slot.kind != "oil" or slot.site_trait == "sluice" or slot.spent:
		return false
	slot.spent = true
	slot.burn = 10.0 if slot.level == 3 else 6.0
	battle.play_cue("burn")
	var wrap: Dictionary = oath_book.on_oil_ignite(combat.owned_oaths())
	combat.add_ring(slot.position, oil_radius(slot.level), Color("#fa9c64"), 0.47)
	for foe in enemies:
		if foe.removed or foe.kind == Enemy.MOTH or foe.position.distance_squared_to(slot.position) > oil_radius(slot.level) ** 2:
			continue
		if not wrap.is_empty():
			foe.wrapped = maxf(foe.wrapped, wrap.seconds)
		if slot.level == 3:
			foe.knock += slot.position.direction_to(foe.position) * 39.0
			combat.damage_enemy(foe, 17.0, true, true)
	return true


func fire_ballista(slot: Slot, enemies: Array[Enemy], is_salvo := false) -> bool:
	if slot.disabled > 0.0:
		return false
	var radius := ballista_radius(slot)
	var chosen: Enemy
	var chosen_priority := false
	var best := INF
	for foe: Enemy in enemies:
		if foe.removed or foe.position.distance_squared_to(slot.position) > radius * radius:
			continue
		if foe.kind == Enemy.SHADE and not foe.lit:
			continue
		if not battle.light_manager.is_position_lit(foe.position, slot.high_ground):
			continue
		var threat: float = foe.position.distance_squared_to(battle.fire_point)
		if foe.kind == Enemy.MOTH:
			threat -= 10500.0
		var priority := slot.level == MAX_LEVEL and (foe.elite or foe.kind == Enemy.COLOSSUS)
		if (priority and not chosen_priority) or (priority == chosen_priority and threat < best):
			chosen = foe
			chosen_priority = priority
			best = threat
	var is_lit: bool = battle.light_manager.is_position_lit(slot.position, slot.high_ground)
	var modifiers: Dictionary = oath_book.tower_modifiers(combat.owned_oaths(), is_lit, slot.sworn > 0.0, slot.idle, battle.fire_hp)
	var damage: float = BALLISTA_DAMAGE[slot.level - 1]
	var muzzle := slot.position
	if chosen == null:
		for i in range(battle.crystals.size()):
			var crystal: Dictionary = battle.crystals[i]
			if crystal.hp <= 0.0 or slot.position.distance_squared_to(crystal.position) > radius * radius:
				continue
			if not battle.light_manager.is_position_lit(crystal.position, slot.high_ground):
				continue
			slot.look = slot.position.direction_to(crystal.position)
			battle.hazards.damage_crystal(i, damage * modifiers.power)
			combat.add_shot(muzzle, crystal.position - Vector2(0.0, 7.0), FIELD_GOLD, 0.19)
			record_attack(slot, modifiers, false, is_lit, is_salvo)
			return true
		return false
	var heavy := slot.level == 3 and chosen.armor >= 0.13
	var critical := heavy
	if not critical and modifiers.crit > 0.0:
		crit_gauge += modifiers.crit
		if crit_gauge >= 1.0:
			crit_gauge -= 1.0
			critical = true
	if critical:
		damage *= 1.8
	damage *= modifiers.power * (1.35 if battle.run.relics.has("重铸铁砧") else 1.0)
	slot.look = slot.position.direction_to(chosen.position)
	combat.add_shot(muzzle, chosen.position - Vector2(0.0, 15.0), Color("#ffc582") if critical else Color("#ddc3a0"), 0.20)
	combat.damage_enemy(chosen, damage, false, heavy)
	if modifiers.power > 1.0:
		combat.add_ring(chosen.position, 65.0, Color("#ffbc6a"), 0.58)
		for foe in enemies:
			if foe != chosen and not foe.removed and foe.position.distance_squared_to(chosen.position) <= 65.0 ** 2:
				combat.damage_enemy(foe, damage)
	elif slot.level >= 2:
		pierce(slot, chosen, damage, radius, enemies)
	record_attack(slot, modifiers, critical, is_lit, is_salvo)
	return true


func pierce(slot: Slot, chosen: Enemy, damage: float, radius: float, enemies: Array[Enemy]) -> void:
	var direction := slot.position.direction_to(chosen.position)
	var near := slot.position.distance_to(chosen.position)
	var next: Enemy
	var best := radius
	for foe in enemies:
		if foe == chosen or foe.removed or not battle.light_manager.is_position_lit(foe.position, slot.high_ground):
			continue
		if foe.kind == Enemy.SHADE and not foe.lit:
			continue
		var distance := foe.position - slot.position
		var along := distance.dot(direction)
		if along > near and along < best and absf(distance.cross(direction)) <= 19.0:
			next = foe
			best = along
	if next != null:
		combat.damage_enemy(next, damage * 0.72)
		combat.add_shot(chosen.position, next.position, FIELD_GOLD, 0.22)


func record_attack(slot: Slot, modifiers: Dictionary, critical: bool, is_lit: bool, is_salvo: bool) -> void:
	slot.flash = 0.14
	slot.idle = 0.0
	battle.play_cue("bowstring")
	if not is_salvo:
		slot.cooldown = 1.2 * modifiers.attack_interval / modifiers.attack_speed
	var effects_rule: Dictionary = oath_book.on_tower_attack(combat.owned_oaths(), is_lit, critical)
	battle.run.gain_materials(effects_rule.embers, 0)


func salvo(enemies: Array[Enemy]) -> void:
	for slot in towers:
		if slot.kind == "ballista":
			fire_ballista(slot, enemies, true)


func hit_barricade(slot: Slot, foe: Enemy) -> void:
	if slot.level >= 2:
		combat.damage_enemy(foe, 10.0 * (1.35 if battle.run.relics.has("重铸铁砧") else 1.0))
	if slot.will_time > 0.0 or foe.removed:
		return
	slot.health = maxf(0.0, slot.health - foe.power * (3.0 if foe.kind == Enemy.COLOSSUS else 1.0))
	combat.add_shot(foe.position, slot.rail_contact(foe.position), Color("#be8a6f"), 0.12)
	if slot.health <= 0.0:
		var will: Dictionary = oath_book.on_barricade_break(combat.owned_oaths(), slot.will_used)
		if will.is_empty():
			slot.clear()
			refresh_links()
		else:
			slot.will_time = will.seconds
			slot.will_used = true
			combat.add_ring(slot.position, 48.0, FIELD_GOLD, 0.58)
