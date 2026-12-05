extends RefCounted

const SKINS := {
	"default": {
		"id": "default",
		"name": "暖金旧火",
		"category": "skin",
		"source": "初始自带（大地图西北「旧烽火台」解救烛影小灵后默认装扮）",
		"desc": "守夜人世代相传的暖金炉火与古铜灯芒。",
		"flame_outer": Vector3(1.08, 0.17, 0.016),
		"flame_mid": Vector3(1.98, 0.59, 0.077),
		"flame_core": Vector3(3.25, 1.57, 0.48),
		"spark": Vector3(2.6, 0.71, 0.13),
		"light": Color("#ff9d4c"),
		"rune": Color("#f5b96a"),
		"banner": Color("#274954"),
		"ghost_flame": Color("#ffd873"),
		"ghost_body": Color("#f7f1e3"),
		"ghost_cloak": Color("#4a6274"),
		"ghost_accent": Color("#ffd56b"),
	},
	"sakura_blush": {
		"id": "sakura_blush",
		"name": "樱粉灯霞",
		"category": "skin",
		"source": "大地图西北「旧烽火台」支线 · 守成解救铁笼中的烛影小灵即解锁",
		"desc": "如春樱落灯般柔和的桃粉灵焰，小鬼魂换上樱红小帽与玫瑰金铃铛。",
		"flame_outer": Vector3(0.95, 0.28, 0.48),
		"flame_mid": Vector3(1.95, 0.72, 1.05),
		"flame_core": Vector3(3.15, 2.05, 2.45),
		"spark": Vector3(2.65, 1.15, 1.65),
		"light": Color("#ff96b8"),
		"rune": Color("#ffb5ce"),
		"banner": Color("#7d3852"),
		"ghost_flame": Color("#ff9ec4"),
		"ghost_body": Color("#fff0f5"),
		"ghost_cloak": Color("#c8587a"),
		"ghost_accent": Color("#ffe08a"),
	},
	"lavender_mist": {
		"id": "lavender_mist",
		"name": "紫藤星雾",
		"category": "skin",
		"source": "大地图西北「旧烽火台」支线 · 守成解救铁笼中的烛影小灵即解锁",
		"desc": "揉入紫藤花雾与星尘的丁香灵焰，小鬼魂戴上深紫星芒小尖帽。",
		"flame_outer": Vector3(0.45, 0.20, 0.92),
		"flame_mid": Vector3(1.15, 0.62, 1.95),
		"flame_core": Vector3(2.45, 1.95, 3.20),
		"spark": Vector3(1.75, 1.15, 2.65),
		"light": Color("#b892ff"),
		"rune": Color("#d0b3ff"),
		"banner": Color("#46356b"),
		"ghost_flame": Color("#c9a6ff"),
		"ghost_body": Color("#f4efff"),
		"ghost_cloak": Color("#5d448f"),
		"ghost_accent": Color("#e8d9ff"),
	},
	"mint_wisp": {
		"id": "mint_wisp",
		"name": "薄荷萤露",
		"category": "skin",
		"source": "大地图西北「旧烽火台」支线 · 守成解救铁笼中的烛影小灵即解锁",
		"desc": "清凉透亮的翡翠萤火，小鬼魂披上青黛小披肩与薄荷星环。",
		"flame_outer": Vector3(0.08, 0.72, 0.48),
		"flame_mid": Vector3(0.32, 1.68, 1.15),
		"flame_core": Vector3(1.75, 3.05, 2.55),
		"spark": Vector3(0.85, 2.45, 1.85),
		"light": Color("#72f0b8"),
		"rune": Color("#95f7cb"),
		"banner": Color("#245c50"),
		"ghost_flame": Color("#78f7c4"),
		"ghost_body": Color("#ebfff7"),
		"ghost_cloak": Color("#2d7564"),
		"ghost_accent": Color("#ffe985"),
	},
	"honey_pumpkin": {
		"id": "honey_pumpkin",
		"name": "蜜糖南瓜灯",
		"category": "skin",
		"source": "大地图西北「旧烽火台」支线 · 守成解救铁笼中的烛影小灵即解锁",
		"desc": "秋夜万圣风味的蜜橘灯火，小鬼魂戴上墨绿叶帽与琥珀小铃铛。",
		"flame_outer": Vector3(1.12, 0.34, 0.04),
		"flame_mid": Vector3(2.15, 0.85, 0.14),
		"flame_core": Vector3(3.30, 2.10, 0.65),
		"spark": Vector3(2.80, 1.20, 0.22),
		"light": Color("#ffaa44"),
		"rune": Color("#ffc66d"),
		"banner": Color("#3b5c34"),
		"ghost_flame": Color("#ffbe55"),
		"ghost_body": Color("#fff2dc"),
		"ghost_cloak": Color("#3f6e38"),
		"ghost_accent": Color("#ff9b3d"),
	},
	"azure_flame": {
		"id": "azure_flame",
		"name": "苍青幽焰",
		"category": "skin",
		"source": "大地图西南河口「废渡口」支线（第 1 关南岸礁台线索解锁）首通获得",
		"desc": "搁浅补给船底封存的青磷魂油。营火、旗灯、提灯与小鬼魂头火化作苍青幽焰。",
		"flame_outer": Vector3(0.08, 0.52, 0.92),
		"flame_mid": Vector3(0.24, 1.35, 1.65),
		"flame_core": Vector3(1.45, 2.75, 2.95),
		"spark": Vector3(0.55, 2.15, 2.35),
		"light": Color("#63e6e2"),
		"rune": Color("#7df0e6"),
		"banner": Color("#1f5a68"),
		"ghost_flame": Color("#6ef5f0"),
		"ghost_body": Color("#e2fbfa"),
		"ghost_cloak": Color("#216b7a"),
		"ghost_accent": Color("#9efdf8"),
	},
	"crimson_ember": {
		"id": "crimson_ember",
		"name": "赤烬朱火",
		"category": "skin",
		"source": "大地图任意已通关营火 · 切换「困难」模式累计守成第 2 次解锁",
		"desc": "灰炭深窑炼出的朱红赤烬。营火烈焰如晚霞燃壁，战旗与灵火染上朱红。",
		"flame_outer": Vector3(0.95, 0.06, 0.14),
		"flame_mid": Vector3(1.95, 0.24, 0.34),
		"flame_core": Vector3(3.15, 1.15, 0.95),
		"spark": Vector3(2.65, 0.45, 0.55),
		"light": Color("#ff5b6c"),
		"rune": Color("#ff8b7e"),
		"banner": Color("#7a222b"),
		"ghost_flame": Color("#ff7a88"),
		"ghost_body": Color("#ffeae8"),
		"ghost_cloak": Color("#8f2934"),
		"ghost_accent": Color("#ffd07a"),
	},
	"frost_gold": {
		"id": "frost_gold",
		"name": "霜金星火",
		"category": "skin",
		"source": "【极困难专属】大地图任意已通关营火 · 切换「极困难」模式首胜解锁",
		"desc": "极北冰晶混以旧王金粉燃起的霜金圣焰，清冷鎏光照澈长夜。",
		"flame_outer": Vector3(0.62, 0.54, 0.18),
		"flame_mid": Vector3(1.65, 1.52, 0.65),
		"flame_core": Vector3(2.85, 2.95, 2.25),
		"spark": Vector3(2.25, 2.15, 1.35),
		"light": Color("#f7e8a1"),
		"rune": Color("#ffe99c"),
		"banner": Color("#4d5d6b"),
		"ghost_flame": Color("#fff1a8"),
		"ghost_body": Color("#f7f6ea"),
		"ghost_cloak": Color("#55697a"),
		"ghost_accent": Color("#fff0a6"),
	},
	"moonlight_pearl": {
		"id": "moonlight_pearl",
		"name": "月白珠光",
		"category": "skin",
		"source": "【极困难专属】大地图任意已通关营火 · 切换「极困难」模式累计第 3 胜解锁",
		"desc": "凝结北境月华的冷白珠光，小鬼魂披上靛蓝星夜斗篷与银月光环。",
		"flame_outer": Vector3(0.22, 0.44, 0.98),
		"flame_mid": Vector3(0.75, 1.25, 2.15),
		"flame_core": Vector3(2.35, 2.75, 3.30),
		"spark": Vector3(1.45, 1.95, 2.85),
		"light": Color("#a8d4ff"),
		"rune": Color("#cbe5ff"),
		"banner": Color("#2a3f66"),
		"ghost_flame": Color("#bfe0ff"),
		"ghost_body": Color("#f5f9ff"),
		"ghost_cloak": Color("#2f4a7a"),
		"ghost_accent": Color("#e6f2ff"),
	},
}

const STATS := {
	"frost_marrow": {
		"id": "frost_marrow",
		"name": "霜星魂髓",
		"category": "stat",
		"source": "隐藏支线 · 雪盆孤碑",
		"desc": "永久强化：剑击伤害 +12 · 小鬼魂灵火伤害 +8 · 营火受击减伤 15%。",
		"blade_damage": 12.0,
		"ghost_damage": 8.0,
		"fire_mitigation": 0.15,
	},
	"titan_rivet": {
		"id": "titan_rivet",
		"name": "巨骸铆钉",
		"category": "stat",
		"source": "任意已通关营火重返/困难守夜 · 累计第 1 次解锁",
		"desc": "永久强化：环营围栏与路障最大耐久 +18%。",
		"barricade_scale": 0.18,
	},
	"whale_wick": {
		"id": "whale_wick",
		"name": "沉船鲸油芯",
		"category": "stat",
		"source": "任意已通关营火重返/困难守夜 · 累计第 4 次解锁",
		"desc": "永久强化：守夜人移动速度 +10% · 营火旁回血速度 +40%。",
		"move_speed": 0.10,
		"camp_heal": 0.40,
	},
	"ember_heart": {
		"id": "ember_heart",
		"name": "古窑烬核",
		"category": "stat",
		"source": "大地图任意已通关营火 · 重返/困难模式累计第 5 次解锁",
		"desc": "永久强化：剑击伤害 +6 · 营火添火回复 +15%。",
		"blade_damage": 6.0,
		"fuel_bonus": 0.15,
	},
	"abyss_ember": {
		"id": "abyss_ember",
		"name": "深渊圣火核",
		"category": "stat",
		"source": "【极困难专属】大地图任意已通关营火 · 切换「极困难」模式累计第 2 胜解锁",
		"desc": "极难专属强化：剑击伤害 +10 · 小灵灵火伤害 +6 · 营火受击减伤 +10%。",
		"blade_damage": 10.0,
		"ghost_damage": 6.0,
		"fire_mitigation": 0.10,
	},
}

const LORES := {
	"father_log_wreck": {
		"id": "father_log_wreck",
		"name": "搁浅船舱刻字",
		"category": "lore",
		"source": "隐藏支线 · 废渡口",
		"summary": "父亲渡河搁浅时留在舱壁的暗刻。",
		"body": "「南岸水浅，补给船撞上巨人肋礁。我把青磷魂油封在底舱留给后来人——如果北墙真的灭了，别只顾着赶路，去林子后面的旧圆塔看看，那里还躲着一团怕黑的小东西。」",
	},
	"father_cloak_outpost": {
		"id": "father_cloak_outpost",
		"name": "旧圆塔染血披风",
		"category": "lore",
		"source": "隐藏支线 · 旧烽火台",
		"summary": "父亲在林中旧圆塔收留迷途灯灵「烛影小灵」的旧事。",
		"body": "「我在圆塔守了三夜，风雪把最后一盏油灯吹熄时，一只圆滚滚的小灯灵钻进我披风里借暖。它不伤人，只是讨厌漆黑，夜里还会吐小火球帮我赶影怪。我把旧披风留在这里——孩子，你提着我的灯来，它一定认得你。」",
	},
	"father_oath_stele": {
		"id": "father_oath_stele",
		"name": "雪碑绝笔石匣",
		"category": "lore",
		"source": "隐藏支线 · 雪盆孤碑",
		"summary": "揭开三百年前寒潮与陨王真相的父亲终极遗书。",
		"body": "「我终于读懂碑阴的古字：寒潮不是天灾，而是三百年前没等到黎明的守夜亡魂。北墙熄火，他们才越过山脊寻找火光。别恨他们——把北墙点亮，送这些迷路的旧日同袍，一起回家。」",
	},
	"warden_echo_revisit": {
		"id": "warden_echo_revisit",
		"name": "三百年前守夜名录",
		"category": "lore",
		"source": "任意已通关营火重返/困难守夜 · 累计第 3 次解锁",
		"summary": "残存于旧烽火台灰堆下的历代守夜人名册。",
		"body": "「名册最后一页没有写英雄功绩，只记着一串琐碎叮嘱：‘修墙要一圈一起修，留一口热汤给赶路的人，别让小灯灵饿着火光。’每一代守夜人都在为下一代多留一点火种。」",
	},
	"eternal_crown_lore": {
		"id": "eternal_crown_lore",
		"name": "永夜王冠秘录",
		"category": "lore",
		"source": "【极困难专属】大地图任意已通关营火 · 切换「极困难」模式累计第 4 胜解锁",
		"summary": "在极难长夜中重现的远古铭文，揭示原初陨王与北墙火种的真正起源。",
		"body": "「陨王并非死于刀剑，而是自愿将断剑钉入河谷，以自身残骸为骨、以王冠余温为种，换取河谷三百年不冻。当你能在极难永夜中独自守住这份火光，你便真正接过了他的王冠。」",
	},
}

const GHOST_COMPANION_SKINS := [
	"sakura_blush",
	"lavender_mist",
	"mint_wisp",
	"honey_pumpkin",
]

const REVISIT_POOL := [
	"titan_rivet",
	"crimson_ember",
	"warden_echo_revisit",
	"whale_wick",
	"ember_heart",
]

const EXTREME_POOL := [
	"frost_gold",
	"abyss_ember",
	"moonlight_pearl",
	"eternal_crown_lore",
]

static func all_items() -> Dictionary:
	var merged := {}
	for k in SKINS: merged[k] = SKINS[k]
	for k in STATS: merged[k] = STATS[k]
	for k in LORES: merged[k] = LORES[k]
	return merged

static func get_item(id: String) -> Dictionary:
	if SKINS.has(id): return SKINS[id]
	if STATS.has(id): return STATS[id]
	if LORES.has(id): return LORES[id]
	return {}

static func skin_data(id: String) -> Dictionary:
	return SKINS.get(id, SKINS["default"])

static func category_label(cat: String) -> String:
	match cat:
		"skin": return "换肤材料"
		"stat": return "属性材料"
		"lore": return "隐藏叙事"
		_: return "特殊材料"

static func side_camp_rewards(camp_id: String) -> Array[String]:
	match camp_id:
		"wreck":
			return ["azure_flame", "father_log_wreck"]
		"wood_outpost":
			return ["father_cloak_outpost", "sakura_blush", "lavender_mist", "mint_wisp", "honey_pumpkin"]
		"snow_stele":
			return ["frost_marrow", "father_oath_stele"]
		_:
			return []

static func next_revisit_reward(owned: Dictionary) -> String:
	for id: String in REVISIT_POOL:
		if not owned.has(id):
			return id
	return ""

static func next_extreme_reward(owned: Dictionary) -> String:
	for id: String in EXTREME_POOL:
		if not owned.has(id):
			return id
	return ""
