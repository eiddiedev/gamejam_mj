extends RefCounted

# Signed yield (bones positive, embers negative), followed by surveyed dry spots
# around a landmark. Pick a spot once per expedition, shared across all camps.
const LANDMARKS := [
	[2, Vector2(289,680), Vector2(298,677)],
	[-2, Vector2(785,589), Vector2(797,592)],
	[3, Vector2(382,850), Vector2(370,821), Vector2(381,850)],
	[3, Vector2(344,756), Vector2(348,774), Vector2(346,754)],
	[-2, Vector2(294,823), Vector2(285,820), Vector2(266,806)],
	[2, Vector2(303,791), Vector2(296,786), Vector2(294,826)],
	[1, Vector2(291,882), Vector2(266,883), Vector2(294,874)],
	[-3, Vector2(393,885), Vector2(391,885), Vector2(397,880)],
	[2, Vector2(468,889), Vector2(475,887)],
	[-1, Vector2(498,832), Vector2(502,853), Vector2(512,855)],
	[-2, Vector2(393,881), Vector2(392,882), Vector2(392,884)],
	[1, Vector2(383,489)],
	[-2, Vector2(426,492), Vector2(434,488), Vector2(434,495)],
	[2, Vector2(460,481), Vector2(458,495), Vector2(451,496)],
	[-2, Vector2(1170,632), Vector2(1159,638), Vector2(1177,641)],
	[1, Vector2(1182,632), Vector2(1195,624), Vector2(1189,632)],
	[2, Vector2(1166,598), Vector2(1174,588), Vector2(1181,597)],
	[1, Vector2(1112,445)],
	[-2, Vector2(1161,414), Vector2(1140,401), Vector2(1156,408)],
	[-2, Vector2(880,241), Vector2(903,237), Vector2(889,242)],
	[2, Vector2(952,220), Vector2(950,228), Vector2(962,227)],
	[1, Vector2(393,127), Vector2(404,126), Vector2(405,133)],
	[-2, Vector2(408,168), Vector2(428,154), Vector2(416,147)],
	[3, Vector2(1114,102), Vector2(1090,109)],
	[-2, Vector2(1148,116), Vector2(1134,125), Vector2(1138,132)],
	# Progressive mid/late-biome salvage along R6 south bank, R4 north ridge, R1 canal & North Wall
	[3, Vector2(610,805), Vector2(624,804)],
	[-3, Vector2(732,806), Vector2(746,808)],
	[3, Vector2(845,757), Vector2(850,758)],
	[-3, Vector2(510,276), Vector2(525,274)],
	[3, Vector2(615,286), Vector2(630,288)],
	[-3, Vector2(726,296), Vector2(742,297)],
	[3, Vector2(910,618), Vector2(924,610)],
	[-3, Vector2(1044,612), Vector2(1062,608)],
	[3, Vector2(1136,520), Vector2(1144,506)],
	[-3, Vector2(972,248), Vector2(960,238)],
	[3, Vector2(890,264), Vector2(878,270)],
	[-3, Vector2(1004,174), Vector2(1010,166)],
]

static func roll(rng := RandomNumberGenerator.new()) -> Array:
	var result := []
	for group: Array in LANDMARKS:
		var point: Vector2 = group[rng.randi_range(1,group.size()-1)]
		var amount: int = group[0]
		if amount > 0:
			result.append([point,"骨材 ×%d" % amount,amount,0,"loose_bone"])
		else:
			result.append([point,"余烬 ×%d" % -amount,0,-amount,"loose_ember"])
	return result

# Loose finds use surveyed ground around each camp. Reserve points for the entire
# expedition so two neighbouring camps cannot generate overlapping piles.
static func camp_find(hearth: Vector2, occupied: Dictionary, rng: RandomNumberGenerator) -> Array:
	var candidates: Array[Vector2] = []
	for group: Array in LANDMARKS:
		for point: Vector2 in group.slice(1):
			if not occupied.has(point): candidates.append(point)
	if candidates.is_empty(): return []
	candidates.sort_custom(func(a: Vector2,b: Vector2):return hearth.distance_squared_to(a)<hearth.distance_squared_to(b))
	var at := candidates[rng.randi_range(0,mini(3,candidates.size()-1))]
	occupied[at] = true
	var amount := rng.randi_range(1,3)
	if rng.randi_range(0,1)==0: return [at,"散落的骨材",amount,0,"loose_bone"]
	return [at,"散落的余烬",0,amount,"loose_ember"]
