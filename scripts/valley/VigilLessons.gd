extends RefCounted

const NAMES := {"blade":"长剑", "ring":"巡火环", "lamp":"提灯", "spark":"飞烬", "step":"守夜靴"}
const LORE := {
	"blade":"守夜骑士团制式阔刃长剑",
	"ring":"刻铭誓言的黄铜护身火环",
	"lamp":"防风黑铁与鲸油守夜提灯",
	"spark":"肩侧铜架悬起的黑曜燧石",
	"step":"钉有寒铁防滑齿的巡夜长靴"
}
# Each equipment opens with three changes to its behaviour, then offers two independent techniques.
const FORMS := {
	"blade":[["延长剑锋","剑的触及距离增加 46%。"],["宽弧横扫","挥剑的两翼展开，一刀能扫过身侧的敌人。"],["迅捷连斩","挥剑速度提高 36%，轻击与蓄力斩均生效。"]],
	"ring":[["铜环绕身","一枚铜环在身边旋转，擦过敌人时造成伤害。"],["外圈巡行","铜环的轨道半径从 2 米扩大到约 2.9 米。"],["错相双环","第二枚铜环加入，从对面同时攻击。"]],
	"lamp":[["远照灯芯","提灯向前照远 45%，能更早发现暗影。"],["双侧灯窗","两侧各打开一束光，行进时也能照见侧翼。"],["四面灯窗","灯光覆盖前后左右。按 Shift + F 可收回为远射聚光。"]],
	"spark":[["引火石","肩侧燧石蓄火，向最近的可见敌人射出飞烬。间隔约 3.2 秒。"],["远引灯捻","飞烬索敌半径从约 4 米扩大到约 5.4 米。"],["接火铜线","飞烬命中后再跳向附近一个敌人。"]],
	"step":[["轻底守夜靴","冲刺冷却从 1.9 秒缩短到 1.5 秒。"],["大步越阵","冲刺距离从 2.8 米延长到 3.6 米。"],["踏火靴钉","冲刺擦过敌人造成 18 点基础伤害，每次冲刺每个敌人只受击一次。"]]
}
const SIDES := {"blade":["blade_quick","blade_heavy"], "ring":["ring_spin","ring_catch"], "lamp":["lamp_frost","lamp_brand"], "spark":["spark_chain","spark_burst"], "step":["step_edge","step_oil"]}
const NODES := {
	"blade_quick":["快剑","轻击攻速额外提高 %d%%。",[12,24,36]],
	"blade_heavy":["破阵重斩","蓄力斩伤害额外提高 %d%%。",[22,44,66]],
	"ring_spin":["疾转铜环","铜环转速提高 %d%%，更快扫过下一个目标。",[18,36,54]],
	"ring_catch":["缠足铜环","铜环擦过的敌人减速 %d%%，持续 1.4 秒。",[22,34,46]],
	"lamp_frost":["寒灯芯","光束内的敌人减速 %d%%，离光后持续 0.7 秒。",[25,40,55]],
	"lamp_brand":["余烬灯芯","点燃照到的敌人，每秒造成 %d 点伤害。",[8,14,20]],
	"spark_chain":["传火","每枚飞烬最多额外跳向 %d 个相邻目标。",[1,2,3]],
	"spark_burst":["爆芯","最后一跳炸开，对落点附近敌人造成 %d 点基础伤害。",[12,22,32]],
	"step_edge":["穿阵靴刺","冲刺命中的每个敌人额外受到 %d 点基础伤害。",[15,30,45]],
	"step_oil":["借火步","冲刺擦中敌人时回收 %d 点灯油，每次冲刺结算一次。",[2,4,6]]
}
const TEMPER := {"blade":"挥剑伤害", "ring":"铜环伤害", "lamp":"提灯射程", "spark":"飞烬直击伤害", "step":"冲刺伤害"}

# Short, qualitative text for choosing while combat is paused.
const FORM_COPY := {
	"blade":["能斩中更远的敌人。", "挥剑能扫到身侧敌人。", "挥剑更快，连斩更紧。"],
	"ring":["铜环绕身，擦伤敌人。", "铜环扫过更远的敌人。", "双环同时扫过前后。"],
	"lamp":["提灯照出更远的暗影。", "打开侧窗，照亮两翼。", "打开灯窗，照亮四周。"],
	"spark":["飞烬自动射向近敌。", "飞烬能击中更远的敌人。", "飞烬命中后跳向近敌。"],
	"step":["两次冲刺间隔更短。", "每次冲刺更远。", "冲刺时靴钉擦伤敌人。"]
}
const TECHNIQUE_COPY := {
	"blade_quick":"连续轻击更快。", "blade_heavy":"蓄力斩劈得更重。",
	"ring_spin":"铜环转得更快。", "ring_catch":"铜环擦过时拖慢敌人。",
	"lamp_frost":"灯光使敌人减速。", "lamp_brand":"灯光点燃照到的敌人。",
	"spark_chain":"飞烬跳向更多敌人。", "spark_burst":"飞烬在最后的落点炸开。",
	"step_edge":"冲刺命中时伤害更高。", "step_oil":"冲刺命中可回收灯油。"
}

static func choice_effect(id: String, rank: int) -> String:
	if FORM_COPY.has(id):
		return FORM_COPY[id][rank - 1]
	if rank == 3 and id in ["ring_spin","ring_catch"]:
		return "一环内追，一环守外。"
	if rank == 3 and id == "lamp_frost":
		return "持续照射能冻住敌人。"
	if TECHNIQUE_COPY.has(id):
		return TECHNIQUE_COPY[id]
	return "%s持续提升。" % TEMPER[family(id)]

static func family(id: String) -> String:
	return id.get_slice("_", 0)

static func card(id: String, rank: int) -> Array:
	var gear := family(id)
	if FORMS.has(id):
		return FORMS[id][rank - 1]
	if NODES.has(id):
		var data: Array = NODES[id]
		var effect: String = data[1] % data[2][rank - 1]
		if id == "lamp_brand":
			effect += "离光后仍燃烧 %d 秒。" % (rank + 1)
		if rank == 3 and id in ["ring_spin","ring_catch"]:
			effect += "一枚铜环会脱轨追击贴身可见敌人，另一枚继续守外圈。"
		if rank == 3 and id == "lamp_frost":
			effect += "持续照射 1.2 秒会冻结敌人，首领短暂停招。"
		return [data[0], effect]
	return [NAMES[gear] + "精进", "%s的额外加成从 %d%% 提高到 %d%%。" % [TEMPER[gear], 5*(rank-1), 5*rank]]
