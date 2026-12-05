extends Node

const Route = preload("res://scripts/valley/Route.gd")
const RelicDef = preload("res://scripts/data/RelicData.gd")
const TOWERS := { "brazier": "烽火盆", "ballista": "骨弩台", "barricade": "誓言路障", "oil": "火油槽" }
const RELICS := {
	"守火铜环": "每场胜利后额外补回十二点基准火势。",
	"巡夜油芯": "每场守夜开始前补充十六点提灯油。",
	"骨匠契印": "每场胜利额外收获十份骨材。",
	"极北余辉": "每场胜利额外收获十点余烬。",
	"寒铁护心": "每场守夜开始时，守夜人生命上限 +20 并回满生命。",
	"灯油石瓶": "深夜提灯耗油速度降低 30%，续航更持久。",
	"残薪灰钵": "每场守夜补给堆额外产出 4 点余烬与 3 份骨材。",
	"长夜断笛": "每场守夜开局自带 6 点传承经验，更快习得首项传承本领。",
	"重铸铁砧": "▲ 工事伤害与反伤 +35%、耐久 +30%；▼ 自身挥剑伤害 -25%。",
	"嗜血断刃": "▲ 挥剑与冲刺伤害 +40%、击杀回 2 血；▼ 敌人击中篝火时伤害 +25%。",
	"焦油灯罩": "▲ 提灯光照半径 +35% 并灼伤敌人；▼ 提灯耗油速度 +35%。",
	"空壳骨匣": "▲ 每次黎明额外获得 +18 余烬、+12 骨材；▼ 守夜人生命上限 -20。",
}
const DOUBLE_EDGED_RELICS := ["重铸铁砧", "嗜血断刃", "焦油灯罩", "空壳骨匣"]

var relic_defs: Dictionary[String, RelicDef] = {}
var cycle := 1
signal materials_gained(ember_amount: int, bone_amount: int)

signal materials_spent(ember_amount: int, bone_amount: int)

func gain_materials(ember_amount: int, bone_amount: int) -> void:
	embers += ember_amount
	bone += bone_amount
	if ember_amount > 0 or bone_amount > 0:
		materials_gained.emit(ember_amount, bone_amount)

var embers := 68
var bone := 38
const MAX_POTIONS := 4
var potions := 1
var oaths: Array[String] = []
var blueprints: Dictionary = {}
var relics: Array[String] = []
var fire_start := 100.0
var oil_start := 100.0
var ally := false
var speed_bonus := 0.0
var nodes: Array[Dictionary] = []
var visited: Array[int] = []
var current_node := -1
var active_node := -1
var victories := 0
var battle_reserve: Dictionary = {}
const MUSIC_MIX_DB := -4.5
var ambience_volume := 1.0
var sfx_volume := 1.0

func _init() -> void:
	for id: String in RELICS:
		relic_defs[id] = RelicDef.create(id, RELICS[id])
	relic_defs["北墙誓物"] = RelicDef.create("北墙誓物","黎明前斩杀永夜先驱获得，之后每夜提灯耗油降低 15%。")

func set_volume(channel: String, value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	match channel:
		"music":
			var bus := AudioServer.get_bus_index(&"Music")
			AudioServer.set_bus_mute(bus, clamped == 0.)
			AudioServer.set_bus_volume_db(bus, -80.0 if clamped == 0. else MUSIC_MIX_DB + linear_to_db(clamped))
		"ambience":
			ambience_volume = clamped
		"sfx":
			sfx_volume = clamped

func ambience_gain_db() -> float:
	return -80.0 if ambience_volume <= 0.001 else linear_to_db(ambience_volume)

func sfx_gain_db() -> float:
	return -80.0 if sfx_volume <= 0.001 else linear_to_db(sfx_volume)

func get_relic_data(id: String) -> RelicDef:
	return relic_defs[id] if relic_defs.has(id) else null

func start_new() -> void:
	cycle = 1
	embers = 68
	bone = 38
	potions = 1
	oaths.clear()
	blueprints.clear()
	relics.clear()
	_reset_route()

func start_valley_expedition(number: int, learned_plans: Dictionary = {}) -> void:
	cycle = maxi(1, number)
	embers = 9
	bone = 7
	potions = 1
	oaths.clear()
	relics.clear()
	blueprints = learned_plans.duplicate()
	_reset_route()

func start_next_cycle() -> void:
	cycle += 1
	embers = maxi(embers, 68)
	bone = maxi(bone, 38)
	potions = maxi(potions, 1)
	_reset_route()

func _reset_route() -> void:
	nodes = Route.generate(cycle)
	visited.clear()
	current_node = -1
	active_node = -1
	victories = 0
	battle_reserve.clear()
	fire_start = 100.0
	oil_start = 100.0
	ally = false
	speed_bonus = 0.0

func get_node_data(id: int) -> Dictionary:
	for node in nodes:
		if node.id == id:
			return node
	return {}

func available_nodes() -> Array[Dictionary]:
	var available: Array[Dictionary] = []
	if active_node >= 0 or nodes.is_empty():
		return available
	if current_node < 0:
		available.append(nodes[0])
	else:
		for id in get_node_data(current_node).next:
			available.append(get_node_data(id))
	return available

func begin_node(id: int) -> bool:
	for node in available_nodes():
		if node.id == id:
			active_node = id
			return true
	return false

func complete_node() -> void:
	if active_node >= 0:
		current_node = active_node
		visited.append(active_node)
		active_node = -1

func prepare_battle() -> void:
	battle_reserve = { "embers": embers, "bone": bone, "oil": oil_start }
	if relics.has("巡夜油芯"):
		oil_start = minf(100.0, oil_start + 16.0)

func abandon_node() -> void:
	if not battle_reserve.is_empty():
		embers = battle_reserve.embers
		bone = battle_reserve.bone
		oil_start = battle_reserve.oil
		battle_reserve.clear()
	active_node = -1

func settle_battle(health: float, elite: bool) -> String:
	battle_reserve.clear()
	var repair := 12.0 if relics.has("守火铜环") else 0.0
	fire_start = clampf(health + repair, 30.0, 100.0)
	oil_start = 100.0
	ally = false
	speed_bonus = 0.0
	embers += (30 if elite else 20) + (10 if relics.has("极北余辉") else 0) + (18 if relics.has("空壳骨匣") else 0)
	bone += (20 if elite else 12) + (10 if relics.has("骨匠契印") else 0) + (12 if relics.has("空壳骨匣") else 0)
	victories += 1
	if not elite:
		return ""
	return grant_next_relic()

func has_unowned_relic() -> bool:
	return not RELICS.keys().filter(func(id): return not relics.has(id)).is_empty()

func is_double_edged_relic(id: String) -> bool:
	return id in DOUBLE_EDGED_RELICS

func pick_double_edged_relic(seed_val := 0) -> String:
	var pool := DOUBLE_EDGED_RELICS.filter(func(id): return not relics.has(id))
	if pool.is_empty():
		return ""
	return pool[posmod(seed_val, pool.size())]

func grant_next_relic() -> String:
	var remaining := RELICS.keys().filter(func(id): return not relics.has(id))
	if remaining.is_empty():
		return ""
	var gained: String = remaining[0]
	relics.append(gained)
	return gained

func has_upgradeable_blueprint() -> bool:
	for kind in TOWERS:
		if int(blueprints.get(kind, 1)) < 3:
			return true
	return false

func spend_embers(amount: int) -> bool:
	return spend_materials(amount, 0)

func spend_materials(ember_amount: int, bone_amount: int) -> bool:
	if ember_amount < 0 or bone_amount < 0 or embers < ember_amount or bone < bone_amount:
		return false
	embers -= ember_amount
	bone -= bone_amount
	if ember_amount > 0 or bone_amount > 0:
		materials_spent.emit(ember_amount, bone_amount)
	return true

func add_oath(id: String) -> void:
	if not id.is_empty() and not oaths.has(id):
		oaths.append(id)

func rest_fire() -> void:
	fire_start = minf(100.0, fire_start + 40.0)

func upgrade_blueprint(tower: String) -> bool:
	if not TOWERS.has(tower):
		return false
	var level: int = blueprints.get(tower, 1)
	if level >= 3:
		return false
	blueprints[tower] = level + 1
	return true
