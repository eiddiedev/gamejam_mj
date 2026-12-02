extends RefCounted

const Lessons := preload("res://scripts/valley/VigilLessons.gd")
const AFFINITY := {"blade":["SWORE","NEAR","DUST","FAST","STOP"],"ring":["DUST","WRAP","MARK","FAST","STOP","WILL"],"lamp":["MIGHT","MARK","CAMP","FIGHT","BOND","SHARK"],"spark":["DUST","MIGHT","MARK","FIGHT"],"step":["FAST","STOP","NEAR","WRAP"]}
var levels := {}
var last_family := ""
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
			if data is Dictionary and data.get("version", 0) in [1, 2, 3, 4]:
				for key in ["blueprint_archive","explored","challenges","oath_archive","journal","levels","xp","learned","pending","seed_value","claims","checkpoint","manual_save","history","credits"]:
					set(key, data.get(key, get(key)))
				last_family = data.get("last_family", data.get("primary", ""))
				expedition_picks = data.get("expedition_picks", 0)
				if data.version < 3 and (not checkpoint.is_empty() or learned > 0):
					journal["oath"] = true
					if learned > 0: journal["upgrade"] = true
				if data.version == 1:
					if learned == 0:
						last_family = ""
					bank_experience()
					save()
	if seed_value == 0:
		seed_value = maxi(1,RandomNumberGenerator.new().randi())

func save() -> void:
	if file_path.is_empty():
		return
	var data := {"version":4}
	for key in ["blueprint_archive","explored","challenges","oath_archive","journal","levels","last_family","expedition_picks","xp","learned","pending","seed_value","claims","checkpoint","manual_save","history","credits"]:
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
	seed_value = maxi(1,RandomNumberGenerator.new().randi())
	claims.clear()
	checkpoint.clear()
	credits = 0
	expedition_picks = 0
	last_family = ""

const EXPEDITION_KEYS := ["levels", "last_family", "expedition_picks", "xp", "learned", "pending", "seed_value", "claims", "credits"]

func expedition_snapshot() -> Dictionary:
	var result := {}
	for key: String in EXPEDITION_KEYS:
		result[key] = get(key)
	return result.duplicate(true)

func restore_expedition(data: Dictionary) -> void:
	for key: String in EXPEDITION_KEYS:
		if data.has(key):
			set(key, data[key].duplicate(true) if data[key] is Dictionary else data[key])

func remember_blueprints(learned_plans: Dictionary) -> void:
	for kind in learned_plans:
		blueprint_archive[kind] = maxi(int(blueprint_archive.get(kind,1)), int(learned_plans[kind]))

func start_expedition() -> void:
	new_seed()
	levels.clear()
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

func eligible() -> Array[String]:
	var pool: Array[String] = []
	for gear: String in Lessons.FORMS:
		if strength(gear) < 3:
			pool.append(gear)
			continue
		var branches: Array = Lessons.SIDES[gear]
		for id: String in branches:
			if strength(id) < 3:
				pool.append(id)
		if strength(branches[0]) == 3 and strength(branches[1]) == 3:
			pool.append(gear + "_temper")
	return pool

func lesson_offers() -> Array[String]:
	var pool := eligible()
	var rng := stream("lessons/%d" % learned)
	for i in range(pool.size()-1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := pool[i]
		pool[i] = pool[j]
		pool[j] = swap
	var hand: Array[String] = []
	var sides: Array = Lessons.SIDES.get(last_family, [])
	if sides.size() == 2 and sides[0] in pool and sides[1] in pool and strength(sides[0]) + strength(sides[1]) == 0:
		hand.assign(sides)
	else:
		var deepening := ""
		for id in pool:
			if Lessons.family(id) == last_family and (deepening.is_empty() or strength(id) > strength(deepening)):
				deepening = id
		if not deepening.is_empty():
			hand.append(deepening)
	for id in pool:
		if Lessons.family(id) != last_family:
			hand.append(id)
			break
	for id in pool:
		if hand.size() == 3:
			break
		if id not in hand:
			hand.append(id)
	return hand

func learn(id: String) -> bool:
	if pending <= 0 or id not in lesson_offers():
		return false
	levels[id] = strength(id) + 1
	last_family = Lessons.family(id)
	pending -= 1
	learned += 1
	expedition_picks += 1
	journal["upgrade"] = true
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
