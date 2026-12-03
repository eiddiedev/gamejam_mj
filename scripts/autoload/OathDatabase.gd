extends Node

const OathDef = preload("res://scripts/data/OathData.gd")
const COMMON := "common"
const RARE := "rare"
const EPIC := "epic"

const OATHS := {
	"SWORE": {"base": "SWORD", "letter": 4, "rarity": EPIC, "title": "金色誓约",
		"effect": "剑刃命中敌人后，守夜人周围 220 范围内的弩床攻速提高 35%，暴击率增加 20 个百分点，持续 4 秒。"},
	"CAMP": {"base": "LAMP", "letter": 0, "rarity": RARE, "title": "提灯营地",
		"effect": "原地站立 1.5 秒后，开启的提灯光照半径翻倍，并修复附近的防御塔和路障。"},
	"STOP": {"base": "STEP", "letter": 2, "rarity": RARE, "title": "残影信标",
		"effect": "冲刺在起点留下残影，使 140 范围内的敌人定身 2.5 秒。"},
	"NEAR": {"base": "FEAR", "letter": 0, "rarity": COMMON, "title": "孤身赴暗",
		"effect": "离营火越远，剑伤与移动速度越高，最多增加 60%。"},
	"MIGHT": {"base": "LIGHT", "letter": 0, "rarity": EPIC, "title": "光焰威能",
		"effect": "所有光源都会灼烧照亮的敌人，伤害随光强增加。"},
	"FIGHT": {"base": "LIGHT", "letter": 0, "rarity": RARE, "title": "沸腾战意",
		"effect": "受光弩床的射击间隔缩短 25%，暴击时额外获得 1 点余烬。"},
	"SHARK": {"base": "SPARK", "letter": 1, "rarity": RARE, "title": "噬暗火灵",
		"effect": "烽火盆熄灭或火油燃尽时，释放 5 道追踪火灵扑向最近的敌人。"},
	"ASK": {"base": "ASH", "letter": 2, "rarity": COMMON, "title": "余烬祈愿",
		"effect": "花余烬给营火添火或修补受损工事时，挥剑和冲刺立即恢复。每座可用弩床会朝射程内已照亮的目标额外射一箭。"},
	"WILL": {"base": "WALL", "letter": 1, "rarity": EPIC, "title": "不屈壁垒",
		"effect": "路障损毁时化为无敌光墙，继续阻敌 5 秒。每座路障每晚触发一次。"},
	"BOND": {"base": "BONE", "letter": 3, "rarity": EPIC, "title": "金色羁绊",
		"effect": "每座工事会与 260 范围内的其他工事呼应。敌人从两座工事之间穿过时，会显形、减速并受到电击。"},
	"WRAP": {"base": "TRAP", "letter": 0, "rarity": RARE, "title": "焦土荆棘",
		"effect": "引燃火油时，油槽内的地面敌人定身 3 秒，其间受到的火焰伤害翻倍。"},
	"POWER": {"base": "TOWER", "letter": 0, "rarity": RARE, "title": "破晓穿甲炮",
		"effect": "弩床停射满 3 秒，下一箭造成 3.5 倍伤害。射中敌人时，爆炸还会波及其周围 65 范围内的敌人。"},
	"GOLD": {"base": "COLD", "letter": 0, "rarity": EPIC, "title": "余烬之金",
		"effect": "守夜过半、南谷起苔雾或身处极北严寒时，击杀掉落的余烬和骨材翻倍。"},
	"MARK": {"base": "DARK", "letter": 0, "rarity": RARE, "title": "破暗印记",
		"effect": "敌人从暗处进入亮处，或被提灯照到时会留下标记，5 秒内受到的所有伤害增加 40%。"},
	"DUST": {"base": "RUST", "letter": 0, "rarity": COMMON, "title": "铁锈尘爆",
		"effect": "敌人死亡时炸出锈尘，对周围敌人造成 18 点伤害。死者身上带火时，还会让它们燃烧 2.4 秒。"},
	"FAST": {"base": "LAST", "letter": 0, "rarity": EPIC, "title": "绝境疾风",
		"effect": "营火火势低于 30 时，守夜人的移速、出剑速度和弩床射速翻倍，每次击杀恢复 1 点火势。"},
}

const MEANINGS := {
	"SWORD": "剑",
	"SWORE": "立下了誓言",
	"LAMP": "提灯",
	"CAMP": "营地",
	"STEP": "脚步",
	"STOP": "停下",
	"FEAR": "恐惧",
	"NEAR": "靠近",
	"LIGHT": "光",
	"MIGHT": "力量",
	"FIGHT": "战斗",
	"SPARK": "火星",
	"SHARK": "鲨鱼",
	"ASH": "灰烬",
	"ASK": "祈求",
	"WALL": "墙",
	"WILL": "意志",
	"BONE": "骨",
	"BOND": "联结",
	"TRAP": "陷阱",
	"WRAP": "缠住",
	"TOWER": "塔",
	"POWER": "力量",
	"COLD": "寒冷",
	"GOLD": "黄金",
	"DARK": "黑暗",
	"MARK": "印记",
	"RUST": "铁锈",
	"DUST": "尘土",
	"LAST": "最后",
	"FAST": "迅疾",
}

const VOWS := {
	"SWORE": "我以此剑守火。每一剑命中，都是身旁弩手放箭的号令。",
	"CAMP": "提灯停在哪里，哪里就能扎营。灯下的工事也能得到修整。",
	"STOP": "石碑记住你离开的那一步。追兵踏进残影，脚步便会停住。",
	"NEAR": "你立誓迎着黑暗走去。离火越远，这份勇气越强。",
	"MIGHT": "灯光有了火的力量，照在敌人身上便能灼伤它。",
	"FIGHT": "你把灯光当作开战的信号。光里的弩手会加快射击。",
	"SHARK": "最后一粒火星熄灭时，火灵便循着敌人的气息追去。",
	"ASK": "添进火里的余烬送出了祈求。营火回应你，弩手也随你出击。",
	"WILL": "木墙会倒，守住缺口的意志仍会撑起一道光墙。",
	"BOND": "散骨原本各自为战。这道誓言把相邻的工事连在一起。",
	"WRAP": "燃起的油槽像荆棘，能把踏进去的敌人缠在火里。",
	"POWER": "弩床静候时会积蓄力量，把它尽数压进下一箭。",
	"GOLD": "你许下苦寒中也要守火的誓言。越是难熬的时刻，收获越多。",
	"MARK": "提灯扫过黑暗，会在敌人身上留下一道可供瞄准的印记。",
	"DUST": "敌人一倒，身上的铁锈便碎成尘，溅向身旁的同伴。",
	"FAST": "眼看最后一点火光就要熄灭，你和弩手都加快了动作。",
}

const USAGE := {
	"SWORE": "挥剑击中敌人后，附近的弩床射得更快，也更容易打出暴击，持续 4 秒。",
	"CAMP": "举灯站定片刻，灯光会照得更远，还会修复身边的工事。",
	"STOP": "冲刺时，你的残影会将起步处的敌人定在原地。",
	"NEAR": "主动迎上去。离营火越远，你跑得越快，剑也砍得越重。",
	"MIGHT": "把敌人引进亮处。光越强，敌人受到的灼烧伤害越高。",
	"FIGHT": "让灯光照着弩床，它会射得更快。受光弩床每次暴击还能带回 1 点余烬。",
	"SHARK": "火盆一熄，或火油烧尽，五道火灵便像闻到血的鲨鱼一样追向附近的敌人。",
	"ASK": "花余烬添火或修补受损工事，挥剑和冲刺会立即恢复。有亮处目标可射的弩床还会各射一箭。",
	"WILL": "路障被击碎时，一道光墙会替它再挡 5 秒。每座路障每夜只能化作一次光墙。",
	"BOND": "相邻工事之间形成一道防线。敌人穿过时会显形、减速并受到电击。",
	"WRAP": "等地面敌人踏进油槽，再点燃火油。它们会被定住 3 秒，其间受到的火焰伤害翻倍。",
	"POWER": "弩床停射满 3 秒，下一箭就有 3.5 倍伤害。把敌人引到一块，射中一个就能炸伤周围的同伴。",
	"GOLD": "守夜过半，杀敌所得的骨材和余烬翻倍。南谷起雾时、极北守夜时，也有同样收益。",
	"MARK": "把提灯照向暗处的敌人，或引它走进亮处，它就会留下印记。趁这 5 秒出手，每一击都更痛。",
	"DUST": "敌人倒下时会炸出一团锈尘，伤到身旁的同伴。如果它身上有火，火也会跟着传过去。",
	"FAST": "营火火势低于 30 时，你跑得更快，出剑和弩床射击也更快。每杀一敌，营火就回 1 点火势。",
}

func meaning(word: String) -> String:
	return MEANINGS.get(word, "")

func usage(id: String) -> String:
	return USAGE.get(id, "")

var oath_defs: Dictionary[String, OathDef] = {}


func _init() -> void:
	for id: String in OATHS:
		var entry: Dictionary = OATHS[id]
		oath_defs[id] = OathDef.create(id, entry["base"], entry["letter"], entry["rarity"], entry["title"], entry["effect"])


func get_oath_data(id: String) -> OathDef:
	return oath_defs[id] if oath_defs.has(id) else null


func get_oath(id: String) -> Dictionary:
	var data := get_oath_data(id)
	return data.to_dict() if data != null else {}

func has_oath(owned: Array, id: String) -> bool:
	return id in owned

func epic_unowned(owned: Array) -> Array[String]:
	var choices: Array[String] = []
	for id: String in OATHS:
		if OATHS[id]["rarity"] == EPIC and not has_oath(owned, id):
			choices.append(id)
	return choices

func draw_oaths(owned: Array, force_id := "", previous: Array = []) -> Array[String]:
	var picks: Array[String] = []
	if OATHS.has(force_id) and not has_oath(owned, force_id):
		picks.append(force_id)
	var fresh: Array[String] = []
	var rest: Array[String] = []
	for id: String in OATHS:
		if id in owned or id in picks:
			continue
		if id in previous:
			rest.append(id)
		else:
			fresh.append(id)
	for pool in [fresh, rest]:
		for id: String in pool:
			if picks.size() >= 3:
				break
			picks.append(id)
	return picks

func player_modifiers(owned: Array, distance_to_fire: float, fire_hp: float) -> Dictionary:
	var range_bonus := clampf(distance_to_fire / 450.0, 0.0, 1.0) * 0.60 if has_oath(owned, "NEAR") else 0.0
	var haste := 2.0 if fast_active(owned, fire_hp) else 1.0
	return {"move": (1.0 + range_bonus) * haste, "melee": 1.0 + range_bonus, "attack_speed": haste}

func tower_modifiers(owned: Array, lit: bool, sworn: bool, idle: float, fire_hp: float) -> Dictionary:
	var interval := 0.75 if lit and has_oath(owned, "FIGHT") else 1.0
	var speed := (1.35 if sworn else 1.0) * (2.0 if fast_active(owned, fire_hp) else 1.0)
	return {"attack_speed": speed, "attack_interval": interval, "crit": 0.20 if sworn else 0.0,
		"power": 3.50 if idle >= 3.0 and has_oath(owned, "POWER") else 1.0}

func lantern_modifiers(owned: Array, still: float) -> Dictionary:
	var active := still >= 1.5 and has_oath(owned, "CAMP")
	return {"radius": 2.0 if active else 1.0, "repair": 7.0 if active else 0.0}

func on_player_slash(owned: Array) -> Dictionary:
	return {"radius": 220.0, "seconds": 4.0, "attack_speed": 1.35, "crit": 0.20} if has_oath(owned, "SWORE") else {}

func on_dash(owned: Array) -> Dictionary:
	return {"radius": 140.0, "seconds": 2.5} if has_oath(owned, "STOP") else {}

func light_damage(owned: Array, strength: float) -> float:
	return 8.0 * maxf(0.0, strength) if has_oath(owned, "MIGHT") else 0.0

func on_tower_attack(owned: Array, lit: bool, critical: bool) -> Dictionary:
	var ember_reward := 1 if lit and critical and has_oath(owned, "FIGHT") else 0
	return {"embers": ember_reward}

func on_light_gone(owned: Array) -> Dictionary:
	return {"count": 5, "damage": 18.0, "radius": 320.0} if has_oath(owned, "SHARK") else {}

func on_ember_spend(owned: Array, reason: String) -> Dictionary:
	if reason in ["fuel", "repair"] and has_oath(owned, "ASK"):
		return {"reset_skills": true, "salvo": true}
	return {}

func on_barricade_break(owned: Array, used_this_night: bool) -> Dictionary:
	return {"seconds": 5.0} if has_oath(owned, "WILL") and not used_this_night else {}

func bond_modifiers(owned: Array) -> Dictionary:
	return {"range": 260.0, "width": 17.0, "dps": 6.5, "slow": 0.23} if has_oath(owned, "BOND") else {}

func on_oil_ignite(owned: Array) -> Dictionary:
	return {"seconds": 3.0, "fire_scale": 2.0} if has_oath(owned, "WRAP") else {}

func on_enemy_lit(owned: Array, previously_lit: bool, currently_lit: bool) -> Dictionary:
	if not previously_lit and currently_lit and has_oath(owned, "MARK"):
		return {"seconds": 5.0, "damage_scale": 1.40}
	return {}

func damage_modifier(marked: bool, wrapped: bool, flame: bool) -> float:
	var exposure := 1.40 if marked else 1.0
	var oil := 2.0 if wrapped and flame else 1.0
	return exposure * oil

func on_enemy_killed(owned: Array, fire_hp: float, night_fraction: float, harsh_weather: bool,
		was_burning := false) -> Dictionary:
	var gilded := has_oath(owned, "GOLD") and (night_fraction >= 0.5 or harsh_weather)
	var dust := {}
	if has_oath(owned, "DUST"):
		dust = {"radius": 56.0, "damage": 18.0, "burn_seconds": 2.4 if was_burning else 0.0}
	return {"loot_scale": 2 if gilded else 1, "fire_heal": 1.0 if fast_active(owned, fire_hp) else 0.0,
		"dust": dust}

func fast_active(owned: Array, fire_hp: float) -> bool:
	return fire_hp > 0.0 and fire_hp < 30.0 and has_oath(owned, "FAST")
