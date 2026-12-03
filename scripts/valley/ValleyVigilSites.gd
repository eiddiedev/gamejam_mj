extends RefCounted

const MAIN_COUNT := 8
# Atlas pixels share the terrain survey, the illustrated map and the walking graph.
# Ring plots are clockwise after the gateway: atlas X, atlas Y, yaw in radians.
# Empty sectors stay open. Replaced fence IDs also locate their historical save rows.
const CAMPS := [
	{"id":"fallen_king","title":"锈剑营火","biome":0,"nights":1,"fire":Vector2(413,819),
	 "ring_plots":[Vector3(416.01, 809.71, 0.036), Vector3(424.52, 809.65, -0.889), Vector3(427.82, 819.50, -1.605),
		Vector3(423.86, 829.11, -2.320), Vector3(414.56, 833.75, -3.036), Vector3(404.50, 831.16, 2.532), Vector3(398.61, 822.60, 1.816)],
	 "old_rails":{"bone_rail":7},
	 "entries":[Vector2(330,761),Vector2(365,815),Vector2(444,851)],
	 "approaches":{
		0:[Vector2(353,814),Vector2(372,816),Vector2(385,818),Vector2(403,820),Vector2(413,819)],
		1:[Vector2(351,831),Vector2(369,827),Vector2(377,825),Vector2(385,818),Vector2(413,819)],
		2:[Vector2(351,814),Vector2(374,816),Vector2(383,817),Vector2(396,817),Vector2(413,819)]},
	 "story":"巨人战争三百年后，你接替父亲点起西路第一座烽火，山脊上的北墙却一片漆黑。捡起原初陨王断剑旁的散骨修好西路围栏，守住起点烽火。",
	 "sites":[
		["bone_rail",Vector2(385,818),"barricade","断剑骨围栏","gate",1.57,"",0.],
		["watch_bow",Vector2(388,802),"ballista","断剑侧旧弩床","battery",-.38,"弩机零件",.74],
		["bridge_bowl",Vector2(376,826),"brazier","苔桥旧灯盆","beacon",0.,"",0.]],
	 "cache":[[Vector2(334,771),"弩机零件",0,0,"bow_part"],[Vector2(391,821),"骨材 ×1",1,0,"loose_bone"]],
	 "uses":{"bone_rail":"拦住西路地面敌人","watch_bow":"自动射击亮处的敌人",
		"bridge_bowl":"照亮桥口，使影潜者显形"},
	 "mud":[[Vector2(388,831),Vector2(7,3.8)],[Vector2(428,846),Vector2(6,4.4)]]},
	{"id":"ossuary_hunt","salvage_piles":2,"title":"巨骨猎场","biome":0,"nights":1,"elite":true,"fire":Vector2(260,753),
	 "ring_plots":[Vector3(263.11, 767.50, -2.930), Vector3(254.26, 768.04, 2.777), Vector3(252.53, 759.29, 1.922),
		Vector3(250.32, 735.61, 0.857), Vector3(258.31, 729.36, 0.421), Vector3(269.62, 735.58, -0.504), Vector3(275.85, 745.91, -1.150)],
	 "old_rails":{"rib_rail":1},
	 "entries":[Vector2(311,786),Vector2(265,714),Vector2(283,806)],
	 "approaches":{
		0:[Vector2(311,786),Vector2(285,779),Vector2(270,768),Vector2(260,753)],
		1:[Vector2(265,714),Vector2(267,728),Vector2(261,740),Vector2(260,753)],
		2:[Vector2(283,806),Vector2(275,791),Vector2(269,771),Vector2(260,753)]},
	 "echo_origin":Vector2(236,750),
	 "uses":{"rib_cord":"拉绳能震晕附近的地面敌人，也能震开骸将的盾。","rib_rail":"拦住从南路逼近营火的地面敌人。","rib_bowl":"照出从北路潜入的隐身敌人。"},
	 "story":"儿时父亲曾带你在这具百米陨王肋骨下扎营北望。捡回肩旁旧军绳接上颌骨鸣索，夜里拉响骨鸣震退来敌，迎战巨裔先锋副将「断剑骸将」。",
	 "sites":[
		["rib_cord",Vector2(251,751),"barricade","颌骨鸣索","capstan",1.1,"旧军绳",0.],
		["rib_rail",Vector2(269,770),"barricade","肋间骨桩","gate",-.6,"",0.],
		["rib_bowl",Vector2(261,739),"brazier","骨缝避风火","beacon",.0,"",0.]],
	 "cache":[[Vector2(285,779),"旧军绳",8,4],[Vector2(292,852),"旧陷阱遗骨",12,4],[Vector2(279,875),"猎人退路余烬",3,13]],
	 "mud":[[Vector2(262,836),Vector2(7,4.)]]},
	{"id":"charcoal_kilns","title":"灰炭窑场","biome":0,"nights":1,"fire":Vector2(304,653),
	 "ring_plots":[Vector3(291.91, 659.16, 2.042), Vector3(291.10, 648.81, 1.257), Vector3(297.84, 640.91, 0.471),
		Vector3.ZERO, Vector3(316.09, 646.84, -1.100), Vector3(316.90, 657.19, -1.885), Vector3(310.16, 665.09, -2.670)],
	 "old_rails":{"kiln_gate":3},
	 "entries":[Vector2(291,693),Vector2(337,626)],
	 "approaches":{0:[Vector2(291,693),Vector2(291,681),Vector2(294,669),Vector2(298,663),Vector2(304,653)],
		1:[Vector2(337,626),Vector2(324,636),Vector2(312,645),Vector2(304,653)]},
	 "industry":"bellows","building":Vector2(271,640),
	 "story":"河谷炭工借十五米巨裔军团遗落的铁箍油瓮改建双窑，平日烧炭炼焦油，战时鼓风成火墙。找回风箱皮，亲手把热浪送进窑道。",
	 "sites":[["kiln_bellows",Vector2(297,655),"brazier","旧窑风箱","bellows",0.,"风箱皮",0.],["kiln_gate",Vector2(312,641),"barricade","运炭车挡","gate",.7,"",0.]],
	 "uses":{"kiln_bellows":"守夜时消耗 3 余烬，喷火烧伤所选窑道上的敌人。","kiln_gate":"拦住沿东北窑道进营的地面敌人。"},
	 "cache":[[Vector2(294,669),"风箱皮",2,3],[Vector2(319,629),"炭工的遗炭",0,9]]},
	{"id":"sandstone","salvage_piles":2,"title":"风口驿营","biome":1,"nights":1,"fire":Vector2(412,456),
	 "ring_plots":[Vector3(397.40, 465.95, 2.169), Vector3(393.49, 453.82, 1.454), Vector3(401.17, 444.09, 0.738),
		Vector3(411.67, 441.17, 0.023), Vector3(423.10, 442.64, -0.344), Vector3(435.39, 452.17, -1.409), Vector3(429.62, 465.25, -2.054)],
	 "old_rails":{"wind_wall":7, "rear_rail":1},
	 "entries":[Vector2(406,507),Vector2(354,485),Vector2(450,507)],
	 "story":"石匠用砂岩与巨王崩碎的攻城盾片围起高台驿堡，将引水渠改成火油沟。守住风沙高台，后半夜提防首领「鸣钟沙主」敲钟催兵。",
	 "sites":[
		["wind_wall",Vector2(416,475),"barricade","迎风矮墙","gate",.16,"挡风石",0.],
		["wind_bowl",Vector2(423,474),"brazier","迎风火盆","beacon",0.,"",0.],
		["cut_bow",Vector2(425,453),"ballista","砂岩砦高台箭位","battery",-.65,"箭塔转轴",3.4],
		["step_oil",Vector2(410,484),"oil","石阶脚火油渠","tar",.17,"",0.],
		["rear_rail",Vector2(404,466),"barricade","背坡木拒马","gate",.1,"",0.],
		["dune_bowl",Vector2(398,458),"brazier","驿营内侧火盆","beacon",0.,"",0.],
		["west_bow",Vector2(394,471),"ballista","西崖旧射台","battery",.32,"",1.2]],
	 "cache":[[Vector2(349,493),"挡风石",10,4],[Vector2(406,478),"箭塔转轴",6,5],
		[Vector2(449,511),"破炭篓",0,18],[Vector2(364,530),"战后骨材",14,2]]},
	{"id":"watermill","title":"断桨水磨","biome":2,"nights":1,"fire":Vector2(766,585),
	 "ring_plots":[Vector3(757.63, 562.83, 0.012), Vector3(769.97, 566.79, -0.564), Vector3(776.55, 574.57, -0.791),
		Vector3(776.93, 583.52, -1.786), Vector3(774.29, 592.28, -2.292), Vector3(765.93, 597.30, 3.136), Vector3(757.04, 595.19, 2.421)],
	 "entries":[Vector2(771,520),Vector2(809,590),Vector2(784,615)],
	 "approaches":{0:[Vector2(771,520),Vector2(753,534),Vector2(742,551),Vector2(734,568),Vector2(731,577),Vector2(735,587),Vector2(753,584),Vector2(766,585)],1:[Vector2(809,590),Vector2(785,587),Vector2(766,585)],2:[Vector2(784,615),Vector2(776,600),Vector2(766,585)]},
	 "industry":"clutch","mill_intake":Vector2(735,587),"building":Vector2(754,573),
	 "story":"运河镇的碾粮水磨，也是阻敌的绞盘机关。接回木齿让水轮重新转动，开闸把河岸敌群拖回下游。",
	 "sites":[["mill_clutch",Vector2(760,582),"barricade","水轮离合绞盘","clutch",.4,"木齿",0.],["mill_lamp",Vector2(775,599),"brazier","磨工引航灯","beacon",0.,"",0.]],
	 "uses":{"mill_clutch":"启动水轮，用粮链把河岸的地面敌人往回拖。","mill_lamp":"照出南岸的隐身敌人。"},
	 "cache":[[Vector2(781,586),"木齿",8,4],[Vector2(794,600),"搁浅的磨工货箱",12,8]]},
	{"id":"root_keep","salvage_piles":2,"title":"水门营火","biome":2,"nights":1,"fire":Vector2(1191,598),
	 "ring_plots":[Vector3(1175.05, 588.37, 1.028), Vector3(1186.49, 572.16, 0.522), Vector3(1198.76, 575.60, -0.682),
		Vector3(1206.61, 581.89, -0.770), Vector3.ZERO, Vector3(1199.03, 611.96, -2.620), Vector3.ZERO],
	 "old_rails":{"postern":4, "west_rail":1},
	 "entries":[Vector2(1151,621),Vector2(1121,538),Vector2(1174,566)],
	 "story":"护城河与水门环堡是河谷领地的最后内城。找回吊桥铁链控住水门与泄水口，后半夜点亮灯火逼出首领「渡潮影魁」。",
	 "sites":[
		["postern",Vector2(1205,598),"barricade","东门落闸","gate",1.3,"旧梁",0.],
		["court_bow",Vector2(1211,602),"ballista","披根角楼箭位","battery",.55,"备用弩臂",2.1],
		["gate_oil",Vector2(1199,600),"oil","水门导油沟","tar",.3,"",0.],
		["west_rail",Vector2(1174,620),"barricade","残墙木栅","gate",-.33,"",0.],
		["bridge_lamp",Vector2(1183,622),"brazier","泊船信火","beacon",0.,"",0.],
		["postern_lamp",Vector2(1209,592),"brazier","门楣火盆","beacon",0.,"",0.],
		["sluice",Vector2(1184,612),"oil","庭院泄水口","sluice",0.,"",0.],
		["hearth_coal",Vector2(1196,608),"brazier","旧窑","kiln",0.,"",0.]],
	 "cache":[[Vector2(1144,631),"旧梁",14,6],[Vector2(1197,565),"备用弩臂",10,6],
		[Vector2(1208,590),"吊桥铁链",6,8],[Vector2(1158,547),"弃置炭袋",0,22]],
	 "lever":Vector2(1206,602)},
	{"id":"high_bridge","title":"双像高桥","biome":2,"nights":1,"fire":Vector2(1125,421),
	 "ring_plots":[Vector3(1138.13, 402.81, -0.625), Vector3(1143.56, 413.81, -1.550), Vector3(1141.71, 425.73, -1.498),
		Vector3(1137.27, 435.02, -2.423), Vector3(1130.55, 440.11, -2.859), Vector3.ZERO, Vector3(1111.56, 419.16, 1.434)],
	 "entries":[Vector2(1103,392),Vector2(1154,391),Vector2(1099,444)],
	 "approaches":{1:[Vector2(1156,397),Vector2(1139,414),Vector2(1139,415),Vector2(1132,422),
		Vector2(1130,423),Vector2(1129,423),Vector2(1128,422),Vector2(1126,422),Vector2(1125,421)]},
	 "story":"连接运河内堡与极北关隘的双像石桥。两尊守望石像脚边留着警钟、链闸与火油，替北上的守夜人照亮桥头。",
	 "uses":{"bridge_chain":"落下链闸，拦住西北桥头的地面敌人 6 秒。"},
	 "sites":[
		["bridge_chain",Vector2(1120,424),"barricade","桥头链闸","gate",1.2,"旧链轴",0.],
		["bridge_bell",Vector2(1132,421),"brazier","守望像警钟","alarm",0.,"",0.],
		["bridge_trough",Vector2(1122,419),"oil","桥垛火油沟","tar",1.35,"",0.],
		["parapet_bow",Vector2(1127,415),"ballista","桥垛低位弩架","battery",.6,"",.84],
		["bridge_post",Vector2(1135,429),"brazier","军道避风火盆","beacon",0.,"",0.],
		["west_chain",Vector2(1114,432),"barricade","旧石桩绞索","capstan",-.8,"",0.]],
	 "cache":[[Vector2(1100,442),"旧链轴",12,6],[Vector2(1158,394),"桥栏弃置骨材",14,4],[Vector2(1096,385),"信号油布",0,22,"upper_deck"]]},
	{"id":"obsidian_wall","salvage_piles":2,"title":"北墙烽台","biome":3,"nights":1,"fire":Vector2(909,219),
	 "ring_plots":[Vector3(906.30, 234.87, 2.973), Vector3(901.53, 227.12, 2.048), Vector3(895.63, 212.58, 1.123),
		Vector3(903.92, 210.66, 0.198), Vector3(912.34, 208.49, 0.041), Vector3(923.41, 208.78, -0.605), Vector3(926.66, 219.50, -1.599)],
	 "old_rails":{"west_gate":7, "ice_rail":1},
	 "entries":[Vector2(931,250),Vector2(955,168),Vector2(925,202)],
	 "story":"山脊上的北墙烽台一片漆黑，三百年前的寒潮残怨化作永夜先驱盘踞于此。扛柴重燃北墙主烽火并守到黎明，让西路再度看见北墙的亮灯回应！",
	 "uses":{"snow_kiln":"守夜时在这里取柴，带回营火添火。"},
	 "sites":[
		["west_gate",Vector2(915,224),"barricade","西门石堡落闸","gate",.02,"军车铁件",0.],
		["wall_bow",Vector2(922,214),"ballista","西门旧箭垛","battery",.32,"",1.30],
		["wall_lamp",Vector2(920,225),"brazier","墙垛风灯","beacon",0.,"灯罩",0.],
		["snow_kiln",Vector2(894,224),"brazier","守夜人储柴仓","kiln",.11,"仓门铁销",0.],
		["ice_oil",Vector2(915,231),"oil","雪阶火油渠","tar",.03,"",0.],
		["ice_rail",Vector2(902,230),"barricade","撤退道木栅","gate",.14,"",0.],
		["ridge_bow",Vector2(940,233),"ballista","墙外射台","battery",.32,"",1.3],
		["north_beacon",Vector2(900,217),"brazier","北风信火","beacon",0.,"",0.]],
	 "cache":[[Vector2(932,258),"军车铁件",16,8],[Vector2(935,179),"灯罩",10,8],
		[Vector2(851,255),"仓门铁销",0,26],[Vector2(979,158),"遗落骨片",18,4]],
	 "crystals":[Vector2(933,235),Vector2(916,240)]},
	{"id":"wreck","title":"废渡口","biome":0,"optional":true,"nights":1,"fire":Vector2(474,904),
	 "ring_plots":[Vector3(470.89, 885.63, -0.181), Vector3(480.39, 889.22, -0.408), Vector3(488.52, 897.04, -1.124),
		Vector3(491.02, 907.43, -1.770), Vector3(483.83, 916.75, -2.485), Vector3(473.12, 918.81, 3.082), Vector3(462.91, 913.85, 2.297)],
	 "old_rails":{"dock_gate":1},
	 "entries":[Vector2(420,897),Vector2(447,864),Vector2(404,879)],
	 "story":"父亲独自北上查探长墙失联前，曾乘这艘补给船渡河搁浅；舱壁刻着他留给你的字迹：「北墙未亮，我先往北查探。取走船中路障图谱守好后路。」",
	 "sites":[
		["stern_light",Vector2(475,905),"brazier","船尾信号火盆","beacon",0.,"",0.],
		["dock_gate",Vector2(464,887),"barricade","码头横栏","gate",1.24,"船板",0.],
		["stern_oil",Vector2(473,901),"oil","船坞导油槽","tar",.23,"",0.],
		["wreck_bow",Vector2(473,899),"ballista","守夜船旧弩架","battery",.0,"",1.65]],
	 "cache":[[Vector2(463,885),"船板",7,6],[Vector2(505,840),"散落货箱",0,15],
		[Vector2(392,883),"骨材和军粮",10,5]],
	 "mud":[[Vector2(453,904),Vector2(5,3.0)]]},
	{"id":"wood_outpost","title":"旧烽火台","biome":1,"optional":true,"nights":1,"fire":Vector2(391,136),
	 "ring_plots":[Vector3(392.92, 153.26, -2.682), Vector3(384.68, 160.15, 3.235), Vector3(376.63, 139.67, 1.821),
		Vector3(372.97, 131.28, 1.664), Vector3(397.09, 125.31, -0.169), Vector3(402.61, 131.93, -1.233), Vector3(401.97, 134.78, -1.460)],
	 "old_rails":{"bridge_gate":1},
	 "entries":[Vector2(426,164),Vector2(415,153),Vector2(402,148)],
	 "story":"林线后的旧圆塔留着父亲染血的披风与半壶鲸油——他曾在此独守石桥掩护斥候南撤，临行前将一枚「巡夜油芯」封入塔龛留给你。",
	 "sites":[
		["round_tower",Vector2(383,126),"ballista","林中旧圆塔箭位","battery",-.33,"弩轴",3.45],
		["bridge_gate",Vector2(400,144),"barricade","林桥拒马","gate",1.4,"",0.],
		["round_lamp",Vector2(387,141),"brazier","塔门灯盆","beacon",0.,"",0.],
		["ditch_oil",Vector2(406,148),"oil","岩径旧油渠","tar",0.,"",0.]],
	 "cache":[[Vector2(412,156),"弩轴",8,7],[Vector2(448,171),"塌棚余烬",0,19],
		[Vector2(476,183),"旧营骨片",12,4]]},
	{"id":"snow_stele","title":"雪盆孤碑","biome":3,"optional":true,"nights":1,"fire":Vector2(1123,114),
	 "ring_plots":[Vector3(1114.76, 104.87, 0.386), Vector3(1119.76, 103.45, 0.298), Vector3(1143.15, 104.13, -1.115),
		Vector3(1140.36, 113.67, -1.901), Vector3(1135.01, 122.70, -2.198), Vector3(1125.14, 127.40, -2.983), Vector3(1115.04, 124.99, 2.515)],
	 "old_rails":{"stele_rail":1},
	 "entries":[Vector2(1073,122),Vector2(1109,114),Vector2(1097,120)],
	 "story":"雪碑下埋着父亲折断的旧剑与绝笔石匣：「寒潮并非恶魔，只是三百年前迷途的亡魂。取出匣中誓文点亮北墙，送他们与故乡一同迎来黎明。」",
	 "sites":[
		["stele_lamp",Vector2(1122,108),"brazier","石碑引火龛","beacon",0.,"旧誓匣",0.],
		["stele_rail",Vector2(1112,118),"barricade","碑道防风木栏","gate",.65,"",0.],
		["stele_bed",Vector2(1124,121),"oil","祭坛旧油槽","tar",.25,"",0.],
		["stele_hearth",Vector2(1131,115),"brazier","供火盆","kiln",0.,"",0.]],
	 "cache":[[Vector2(1093,118),"旧誓匣",8,14],[Vector2(1068,124),"锁冻木柴",0,24],[Vector2(1036,130),"碑脚旧军骨",18,4]]}
]

const STARTER_STORES := {
	"fallen_king": [
		[Vector2(377,815),"西路修栅料箱",48,20],
		[Vector2(342,777),"弩手的备用物资",46,31]],
	"ossuary_hunt": [
		[Vector2(274,780),"猎人的修桩料箱",33,20],
		[Vector2(261,733),"旧营地的储备",34,36]]
}

# Supply tuple: atlas point, readable name, bone, embers, optional deck.
# Fixture tuple: stable id, atlas point, rule, readable name, trait, yaw, local part, elevation.


# Eight first clears, three optional fires and five named hard watches cover the complete inscription book.
const FIRST_OATHS := ["SWORE", "BOND", "WRAP", "FIGHT", "SHARK", "MARK", "WILL", "MIGHT", "POWER", "CAMP", "GOLD"]
const HARD_OATHS := {0:"ASK", 1:"DUST", 3:"STOP", 5:"NEAR", 7:"FAST"}
const SIDE_CLUES := {
	8: [0, Vector2(315, 870), "南岸礁台", "礁石下露出搁浅船桅，废渡口已标在地图上。"],
	9: [3, Vector2(425, 453), "驿营高台", "林中旧烽号回应了驿营，旧烽火台已标在地图上。"],
	10: [6, Vector2(1132, 421), "桥头巡夜记录", "旧巡夜记录指出雪盆中的孤碑，碑龛已标在地图上。"]
}
const DISCOVERY_OATHS := {0:"NEAR", 2:"ASK", 6:"STOP"}

static func oath_for(index: int, hard := false) -> String:
	if index < 0 or index >= FIRST_OATHS.size():
		return ""
	return str(HARD_OATHS.get(index, "")) if hard else str(FIRST_OATHS[index])

static func challenge_title(index: int) -> String:
	return "双巨尸 · 击倒两只巨尸并守到天明" if index == 1 else "增援敌潮 · 守到天明"

static func oath_source(id: String) -> String:
	var site := FIRST_OATHS.find(id)
	if site >= 0:
		return str(CAMPS[site].title) + " · 首次守成"
	for index: int in HARD_OATHS:
		if HARD_OATHS[index] == id:
			var source := str(CAMPS[index].title) + " · " + challenge_title(index)
			match id:
				"ASK": source += "；也可调查旧烽火台铸誓祭坛"
				"NEAR": source += "；也可调查巨骨低语的剑痕"
				"STOP": source += "；也可引燃雪盆孤碑后的旧冢"
			return source
	return ""

static func index_of(id: String) -> int:
	for index in CAMPS.size():
		if CAMPS[index].id == id:
			return index
	return -1
