extends RefCounted

const NAMES := {"blade":"长剑", "ring":"巡火环", "lamp":"提灯", "spark":"飞烬", "step":"守夜靴"}
const LORE := {
	"blade":"守夜骑士团制式阔刃长剑",
	"ring":"刻铭誓言的黄铜护身火环",
	"lamp":"防风黑铁与鲸油守夜提灯",
	"spark":"提灯底槽迸射的黑曜燧石",
	"step":"钉有寒铁防滑齿的巡夜长靴"
}
# Each equipment opens with three changes to its behaviour, then offers two independent techniques.
const FORMS := {
	"blade":[["延长剑锋","剑的触及距离增加 46%。"],["宽弧横扫","挥剑的两翼展开，一刀能扫过身侧的敌人。"],["迅捷连斩","挥剑速度提高 36%，轻击与蓄力斩均生效。"]],
	"ring":[["铜环绕身","一枚铜环在身边旋转，擦过敌人时造成伤害。"],["外圈巡行","铜环的轨道半径从 2 米扩大到约 2.9 米。"],["错相双环","第二枚铜环加入，从对面同时攻击。"]],
	"lamp":[["远照灯芯","提灯向前照远 45%，能更早发现暗影。"],["双侧灯窗","两侧各打开一束光，行进时也能照见侧翼。"],["四面灯窗","灯光覆盖前后左右。按 V 可收回为远射聚光。"]],
	"spark":[["引火石","每 3.2 秒向身边最近的可见敌人射出一枚飞烬。"],["远引灯捻","飞烬索敌半径从约 4 米扩大到约 5.4 米。"],["接火铜线","飞烬命中后再跳向附近一个敌人。"]],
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
		return [data[0], effect]
	return [NAMES[gear] + "精进", "%s的额外加成从 %d%% 提高到 %d%%。" % [TEMPER[gear], 5*(rank-1), 5*rank]]
