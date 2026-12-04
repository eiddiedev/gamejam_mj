extends RefCounted

signal vitality_changed(rank: int)

const Lessons := preload("res://scripts/valley/VigilLessons.gd")
const Specials := preload("res://scripts/valley/VigilSpecialMaterials.gd")
const AFFINITY := {"blade":["SWORE","NEAR","DUST","FAST","STOP"],"ring":["DUST","WRAP","MARK","FAST","STOP","WILL"],"lamp":["MIGHT","MARK","CAMP","FIGHT","BOND","SHARK"],"spark":["DUST","MIGHT","MARK","FIGHT"],"step":["FAST","STOP","NEAR","WRAP"]}
# Godot dictionaries preserve insertion order, which is also the order of the five slots.
var levels := {}
var finale_unlocked := false
var last_family := ""
var camp_id := ""
var expedition_picks := 0
var xp := 0
var learned := 0
var pending := 0
var seed_value := 0
var claims := {}
var journal := {}
var explored := {}
var challenges := {}
var oath_archive := {}
var blueprint_archive := {}
var special_materials := {}
var active_skin := "default"
var ghost_companion := false
var auto_attack := false
var music_volume := 1.0
var checkpoint := {}
var manual_save := {}
var history: Array = []
var credits := 0
var file_path := ""
var fresh_start := "--fresh-start" in OS.get_cmdline_user_args()

func setup() -> void:
	if fresh_start:
		new_seed()
		return
	file_path = OS.get_environment("NIGHTWATCH_PROFILE")
	if file_path.is_empty() and DisplayServer.get_name() != "headless":
		file_path = "user://river_vigil_v1.save"
	if not file_path.is_empty() and FileAccess.file_exists(file_path):
		var file := FileAccess.open(file_path,FileAccess.READ)
		if file:
			var data = file.get_var(false)
			file.close()
			if data is Dictionary and data.get("version", 0) in [1, 2, 3, 4, 5]:
				for key in ["finale_unlocked","blueprint_archive","explored","challenges","oath_archive","journal","levels","xp","learned","pending","seed_value","claims","checkpoint","manual_save","history","credits","special_materials","active_skin","ghost_companion","auto_attack"]:
					set(key, data.get(key, get(key)))
				music_volume = clampf(float(data.get("music_volume", 1.0 if data.get("music_enabled", true) else 0.0)), 0.0, 1.0)
				last_family = data.get("last_family", data.get("primary", ""))
				expedition_picks = data.get("expedition_picks", 0)
				if data.version < 3 and (not checkpoint.is_empty() or learned > 0):
					journal["oath"] = true
					if learned > 0: journal["upgrade"] = true
				if data.version < 5:
					levels = migrate_levels(levels)
					for snapshot: Dictionary in [checkpoint, manual_save]:
						var expedition: Dictionary = snapshot.get("expedition", {})
						if expedition.has("levels"):
							expedition.levels = migrate_levels(expedition.levels)
				if data.version == 1:
					if learned == 0:
						last_family = ""
					bank_experience()
				if data.version < 5: save()
	if seed_value == 0:
		seed_value = maxi(1,RandomNumberGenerator.new().randi())

static func migrate_levels(old: Dictionary) -> Dictionary:
	var ranks := {}
	for id: String in old:
		var gear := Lessons.family(id)
		if gear in Lessons.NAMES and old[id] > 0 and not id.ends_with("_temper"):
			ranks[gear] = mini(Lessons.MAX_RANK, int(ranks.get(gear, 0)) + int(old[id]))
	return ranks

func save() -> void:
	if file_path.is_empty():
		return
	var data := {"version":5}
	for key in ["finale_unlocked","blueprint_archive","explored","challenges","oath_archive","journal","levels","last_family","expedition_picks","xp","learned","pending","seed_value","claims","checkpoint","manual_save","history","credits","special_materials","active_skin","ghost_companion","auto_attack","music_volume"]:
		data[key] = get(key)
	var file := FileAccess.open(file_path+".tmp",FileAccess.WRITE)
	if file == null:
		push_error("营火存档写入失败")
		return
	file.store_var(data)
	file.flush()
	var err := file.get_error()
	file.close()
	if err != OK or DirAccess.rename_absolute(file_path+".tmp",file_path) != OK:
		push_error("营火存档替换失败")

func has_manual_save() -> bool:
	return not manual_save.is_empty()

func record_run(entry: Dictionary) -> void:
	history.push_front(entry.duplicate(true))
	if history.size() > 20:
		history.resize(20)
	save()

func new_seed() -> void:
	finale_unlocked = false
	seed_value = maxi(1,RandomNumberGenerator.new().randi())
	claims.clear()
	checkpoint.clear()
	credits = 0
	expedition_picks = 0
	last_family = ""

const EXPEDITION_KEYS := ["finale_unlocked", "levels", "last_family", "expedition_picks", "xp", "learned", "pending", "seed_value", "claims", "credits"]

func expedition_snapshot() -> Dictionary:
	var result := {}
	for key: String in EXPEDITION_KEYS:
		result[key] = get(key)
	return result.duplicate(true)

func restore_expedition(data: Dictionary) -> void:
	for key: String in EXPEDITION_KEYS:
		if data.has(key):
			set(key, data[key].duplicate(true) if data[key] is Dictionary else data[key])
	if data.has("levels"):
		vitality_changed.emit(strength("vitality"))

func remember_blueprints(learned_plans: Dictionary) -> void:
	for kind in learned_plans:
		blueprint_archive[kind] = maxi(int(blueprint_archive.get(kind,1)), int(learned_plans[kind]))

func start_expedition() -> void:
	new_seed()
	levels.clear()
	vitality_changed.emit(0)
	xp = 0
	learned = 0
	pending = 0
	manual_save.clear()

func stream(tag: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d/%s"%[seed_value,tag]).sha256_text().left(15).hex_to_int()
	return rng

func threshold() -> int:
	var selections := expedition_picks + pending
	if selections == 0:
		return 40
	return mini(160, 74 + 8 * selections)

func bank_experience() -> void:
	if fully_trained():
		xp = 0
		pending = 0
		return
	while xp >= threshold():
		xp -= threshold()
		pending += 1

func award(identity: String, amount: int, persist := true) -> void:
	if identity.is_empty() or claims.has(identity):
		return
	claims[identity] = true
	xp += amount
	bank_experience()
	if persist: save()

func strength(id: String) -> int:
	return levels.get(id, 0)

func fully_trained() -> bool:
	if levels.size() < Lessons.SLOT_COUNT: return false
	for rank: int in levels.values():
		if rank < Lessons.MAX_RANK: return false
	return true

func eligible() -> Array[String]:
	var pool: Array[String] = []
	for gear: String in Lessons.FORMS:
		var rank := strength(gear)
		if rank == 0 and levels.size() >= Lessons.SLOT_COUNT: continue
		if rank >= (Lessons.MAX_RANK if finale_unlocked else Lessons.MAX_RANK - 1): continue
		pool.append(gear)
	return pool

func can_train() -> bool:
	return pending > 0 and not eligible().is_empty()

func lesson_offers() -> Array[String]:
	var pool := eligible()
	var rng := stream("lessons/%d" % learned)
	for i in range(pool.size()-1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := pool[i]
		pool[i] = pool[j]
		pool[j] = swap
	var hand: Array[String] = []
	# Reserve the most advanced evolution, then a held upgrade and a free-slot option.
	for id in pool:
		if strength(id) == Lessons.MAX_RANK - 1:
			hand.append(last_family if last_family in pool and strength(last_family) == Lessons.MAX_RANK - 1 else id)
			break
	if last_family in pool and strength(last_family) > 0 and last_family not in hand:
		hand.append(last_family)
	if hand.is_empty():
		for id in pool:
			if strength(id) > 0:
				hand.append(id)
				break
	if camp_id == "fallen_king" and learned == 0 and "bolt" in pool and "bolt" not in hand:
		hand.append("bolt")
	elif hand.size() < 3:
		for id in pool:
			if strength(id) == 0:
				hand.append(id)
				break
	for id in pool:
		if hand.size() == 3: break
		if id not in hand: hand.append(id)
	return hand

func learn(id: String) -> bool:
	if pending <= 0 or id not in lesson_offers():
		return false
	levels[id] = strength(id) + 1
	last_family = Lessons.family(id)
	pending -= 1
	learned += 1
	expedition_picks += 1
	if fully_trained():
		pending = 0
		xp = 0
	journal["upgrade"] = true
	if id == "vitality":
		vitality_changed.emit(strength(id))
	save()
	return true

func offers(owned: Array,forced: String,tag: String,previous: Array = []) -> Array[String]:
	var rng := stream("oath/"+tag+str(previous))
	var affinity: Array = AFFINITY.get(last_family, [])
	var buckets := [[],[],[],[]]
	var picks: Array[String] = []
	if forced != "" and forced not in owned:
		picks.append(forced)
	for id in OathDatabase.OATHS:
		if id not in owned and id not in picks:
			buckets[int(id in previous)*2 + int(id not in affinity)].append(id)
	for bucket: Array in buckets:
		for i in range(bucket.size()-1,0,-1):
			var j := rng.randi_range(0,i)
			var swap = bucket[i]
			bucket[i] = bucket[j]
			bucket[j] = swap
	if picks.is_empty() or picks[0] not in affinity:
		for group in [0,2]:
			if not buckets[group].is_empty():
				picks.append(buckets[group].pop_back())
				break
	var fresh: Array = buckets[0]+buckets[1]
	while picks.size()<3 and not fresh.is_empty():
		picks.append(fresh.pop_at(rng.randi_range(0,fresh.size()-1)))
	for id in buckets[2]+buckets[3]:
		if picks.size()==3: break
		picks.append(id)
	return picks

func grant_special_material(id: String, persist := true) -> bool:
	if Specials.get_item(id).is_empty() or special_materials.has(id):
		return false
	special_materials[id] = true
	if persist: save()
	return true

func has_special_material(id: String) -> bool:
	return id == "default" or special_materials.has(id)

func equip_skin(id: String, persist := true) -> bool:
	if not Specials.SKINS.has(id) or not has_special_material(id):
		return false
	active_skin = id
	if persist: save()
	return true

func unlock_ghost_companion(persist := true) -> bool:
	if ghost_companion:
		return false
	ghost_companion = true
	if persist: save()
	return true

func stat_bonus_blade_damage() -> float:
	var total := 0.0
	for id: String in Specials.STATS:
		if special_materials.has(id):
			total += float(Specials.STATS[id].get("blade_damage", 0.0))
	return total

func stat_bonus_ghost_damage() -> float:
	var total := 0.0
	for id: String in Specials.STATS:
		if special_materials.has(id):
			total += float(Specials.STATS[id].get("ghost_damage", 0.0))
	return total

func stat_bonus_barricade_scale() -> float:
	var total := 1.0
	for id: String in Specials.STATS:
		if special_materials.has(id):
			total += float(Specials.STATS[id].get("barricade_scale", 0.0))
	return total

func stat_bonus_move_speed() -> float:
	var total := 0.0
	for id: String in Specials.STATS:
		if special_materials.has(id):
			total += float(Specials.STATS[id].get("move_speed", 0.0))
	return total

func stat_bonus_camp_heal() -> float:
	var total := 0.0
	for id: String in Specials.STATS:
		if special_materials.has(id):
			total += float(Specials.STATS[id].get("camp_heal", 0.0))
	return total

func stat_bonus_fire_mitigation() -> float:
	var total := 0.0
	for id: String in Specials.STATS:
		if special_materials.has(id):
			total += float(Specials.STATS[id].get("fire_mitigation", 0.0))
	return clampf(total, 0.0, 0.5)

func stat_bonus_fuel_bonus() -> float:
	var total := 0.0
	for id: String in Specials.STATS:
		if special_materials.has(id):
			total += float(Specials.STATS[id].get("fuel_bonus", 0.0))
	return total
