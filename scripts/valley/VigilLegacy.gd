extends RefCounted

const SKILLS := {"blade":"长刃","ring":"巡火环","lamp":"四照提灯"}
const LESSONS := {"blade":["延长剑锋","横扫宽弧","迅捷连斩"],"ring":["铜环绕身","扩大环径","错相双环"],"lamp":["远距聚光","侧灯照敌","四向照明"]}
const STYLE := {"blade":"迎面横扫，斩开前排","ring":"沿敌群绕行，用铜环掠过敌人","lamp":"举灯揭开暗影，灼烧光束中的敌人"}
const AFFINITY := {"blade":["SWORE","NEAR","DUST","FAST","STOP"],"ring":["DUST","WRAP","MARK","FAST","STOP","WILL"],"lamp":["MIGHT","MARK","CAMP","FIGHT","BOND","SHARK"]}
var levels := {"blade":0,"ring":0,"lamp":0}
var primary := "blade"
var secondary := "lamp"
var xp := 0
var learned := 0
var pending := 0
var seed_value := 0
var claims := {}
var checkpoint := {}
var credits := 0
var file_path := ""

func setup() -> void:
	file_path = OS.get_environment("NIGHTWATCH_PROFILE")
	if file_path.is_empty() and DisplayServer.get_name() != "headless":
		file_path = "user://river_vigil_v1.save"
	if not file_path.is_empty() and FileAccess.file_exists(file_path):
		var file := FileAccess.open(file_path,FileAccess.READ)
		if file:
			var data = file.get_var(false)
			if data is Dictionary and data.get("version",0) == 1:
				for key in ["levels","primary","secondary","xp","learned","pending","seed_value","claims","checkpoint","credits"]:
					set(key,data[key])
	if seed_value == 0:
		new_seed()

func save() -> void:
	if file_path.is_empty():
		return
	var data := {"version":1}
	for key in ["levels","primary","secondary","xp","learned","pending","seed_value","claims","checkpoint","credits"]:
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

func new_seed() -> void:
	seed_value = maxi(1,RandomNumberGenerator.new().randi())
	claims.clear()
	checkpoint.clear()
	credits = 0

func stream(tag: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d/%s"%[seed_value,tag]).sha256_text().left(15).hex_to_int()
	return rng

func threshold() -> int:
	return 12 + 8 * mini(learned + pending,9)

func award(identity: String, amount: int) -> void:
	if identity.is_empty() or claims.has(identity):
		return
	claims[identity] = true
	xp += amount
	while xp >= threshold():
		xp -= threshold()
		if learned + pending < 9:
			pending += 1
		else:
			credits += 1
	save()

func learn(skill: String) -> bool:
	if pending <= 0 or not levels.has(skill) or levels[skill] >= 3:
		return false
	levels[skill] += 1
	pending -= 1
	learned += 1
	save()
	return true

func strength(skill: String) -> int:
	if skill == primary:
		return levels[skill]
	return mini(levels[skill],1) if skill == secondary else 0

func offers(owned: Array,forced: String,tag: String,previous: Array = []) -> Array[String]:
	var rng := stream("oath/"+tag+str(previous))
	var affinity: Array = AFFINITY[primary]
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
