extends RefCounted
## Groups enter together; the gaps between groups leave time to move or repair.
const Foe := preload("res://scripts/entities/EnemyController.gd")
const C := Foe.CRAWLER
const S := Foe.SHADE
const M := Foe.MOTH
const G := Foe.COLOSSUS
const H := Foe.HEXER
const B := Foe.BELL
const KING := Foe.HERALD
const FOOT := [C,C,C,C]
const SHADOW := [S,S,S,S,S,S]
const AIR := [M,M,M,M,M,M]
const COLUMN := [C,C,C,C,C,C,C,C]
const ESCORT := [C,C,S,C,C,S]
# Successive infantry slots across the watch, including patrols and reinforcement ranks.
const LATE_INFANTRY := {
	"root_keep": [G,C,G,B,G,C],
	"high_bridge": [G,G,B,G,C,G,B,G],
	"obsidian_wall": [G,G,G,B,G,G,G,B],
}
# Opening watch in seconds (90s): western road, bridge mouth, then a mixed assault.
const FIRST_SHADE := 28.
const FIRST_MOTHS := 58.
const FIRST_BEATS := [
	[.2,0,[C,C,C]], [4.,0,FOOT], [10.,0,FOOT], [17.,0,FOOT], [23.,0,[C,C,C,C,C]],
	[FIRST_SHADE,1,[S,S,S,S,S]], [35.,1,[S,S,S,S,S]],
	[43.,1,[S,S,S,S,S]], [51.,1,[S,S,S,S,S]],
	[FIRST_MOTHS,2,[M,M,C,C]], [64.,0,FOOT],
	[70.,1,[M,M,S,S,C]], [76.,0,[C,C,C,C,C,C,C]]]
# Northern shadows own the warned section. The south and east columns regroup
# before the champion, then return in two-sided sorties through dawn.
const OSSUARY_BEATS := [
	[.005,2,COLUMN], [.021,1,FOOT], [.061,0,ESCORT], [.099,0,COLUMN], [.108,2,FOOT],
	[.147,2,COLUMN], [.167,1,ESCORT], [.199,0,COLUMN], [.226,2,COLUMN], [.247,0,FOOT],
	[.300,1,SHADOW], [.338,1,SHADOW], [.372,1,[S,S,S,S,S,S,S,S]], [.411,1,SHADOW],
	[.451,1,[S,S,S,S,S,S,S,S]], [.487,1,SHADOW], [.508,1,SHADOW],
	[.520,0,COLUMN], [.539,2,ESCORT], [.573,3,ESCORT], [.605,0,COLUMN], [.620,2,FOOT],
	[.655,1,ESCORT], [.68,0,[G],true], [.685,2,FOOT], [.722,0,COLUMN], [.744,1,ESCORT],
	[.780,2,COLUMN], [.812,3,ESCORT], [.844,0,COLUMN], [.862,2,FOOT],
	[.898,1,ESCORT], [.927,0,COLUMN], [.948,2,FOOT]]
# Reinforcements leave each site's actual entrances at these seconds. The main
# watch below still supplies its local specialists, warning, boss and dawn patrol.
const REINFORCEMENTS := {
	# Alternate the two kiln roads covered by the bellows.
	"charcoal_kilns":[[2,0,COLUMN],[15,1,ESCORT],[29,0,COLUMN],[46,1,ESCORT],
		[59,0,COLUMN],[75,1,FOOT],[88,1,ESCORT],[101,0,COLUMN],[104,1,FOOT],
		[119,0,COLUMN],[134,1,ESCORT],[150,1,COLUMN],[164,0,COLUMN],[181,1,ESCORT],
		[198,0,COLUMN],[208,1,FOOT],[223,1,ESCORT],[239,0,COLUMN],[255,1,ESCORT],
		[267,0,COLUMN],[272,1,FOOT],[287,0,COLUMN],[303,1,ESCORT],[314,1,FOOT]],
	# Distant flanks march ahead of the stair column. Leave the bell master's approach open.
	"sandstone":[[1,1,COLUMN],[8,0,ESCORT],[22,2,COLUMN],[38,0,COLUMN],
		[50,1,ESCORT],[65,2,COLUMN],[77,0,FOOT],[91,1,ESCORT],[102,0,COLUMN],
		[114,2,COLUMN],[129,0,COLUMN],[147,1,ESCORT],[158,2,COLUMN],[174,0,COLUMN],
		[185,1,FOOT],[201,2,ESCORT],[214,0,COLUMN],[233,1,ESCORT],[245,0,COLUMN],
		[256,2,ESCORT],[270,1,COLUMN],[284,0,COLUMN],[301,2,ESCORT],[314,0,COLUMN],
		[329,0,FOOT]],
	# Stop ground reinforcements before the mill warning. Wings cross the wheel
	# for the entire feature; ground troops return behind it from the sluice.
	"watermill":[[2,0,COLUMN],[18,1,ESCORT],[32,2,COLUMN],[49,0,COLUMN],
		[63,1,ESCORT],[78,2,COLUMN],[91,0,COLUMN],[107,1,FOOT],[116,0,COLUMN],
		[132,2,ESCORT],[145,0,COLUMN],[161,2,AIR],[179,2,AIR],[197,1,AIR],[208,2,[M,M,M,M]],
		[218,2,AIR],[231,0,COLUMN],[244,1,ESCORT],[258,2,COLUMN],[273,0,COLUMN],
		[286,1,ESCORT],[300,2,COLUMN],[313,0,COLUMN],[322,1,FOOT],[336,2,COLUMN],
		[345,0,ESCORT]],
	# The west road and postern converge near the gate. Launch its long detour
	# early, offsetting short-route ranks so the lever can separate them.
	"root_keep":[[1,1,COLUMN],[3,0,ESCORT],[17,2,COLUMN],[32,1,ESCORT],
		[45,0,COLUMN],[58,2,COLUMN],[71,1,ESCORT],[76,0,FOOT],[83,0,COLUMN],[96,2,COLUMN],
		[105,0,COLUMN],[112,1,FOOT],[127,2,ESCORT],[144,1,COLUMN],[154,0,ESCORT],
		[168,2,COLUMN],[181,1,COLUMN],[196,0,COLUMN],[209,2,ESCORT],[222,1,COLUMN],
		[237,0,COLUMN],[248,2,FOOT],[263,1,COLUMN],[279,0,ESCORT],[291,2,COLUMN],
		[304,1,COLUMN],[318,0,ESCORT],[335,2,COLUMN],[352,0,COLUMN]],
	# Keep the bridgeheads distinct. Foot soldiers on the west tread alternate
	# with shadows by the eastern alarm and oil trough.
	"high_bridge":[[2,0,COLUMN],[12,1,ESCORT],[28,0,COLUMN],[45,1,COLUMN],
		[58,0,ESCORT],[74,1,COLUMN],[88,0,COLUMN],[104,1,ESCORT],[116,0,COLUMN],
		[130,1,ESCORT],[142,0,COLUMN],[148,1,FOOT],[162,1,COLUMN],[178,0,COLUMN],
		[192,1,ESCORT],[207,0,COLUMN],[220,1,COLUMN],[237,0,COLUMN],[251,1,ESCORT],
		[263,0,COLUMN],[280,1,ESCORT],[292,0,COLUMN],[307,1,COLUMN],[324,0,ESCORT],
		[339,1,COLUMN],[351,0,COLUMN],[361,1,FOOT],[375,0,COLUMN]],
	# Foot columns screen the casters and bell. Stagger both gates around the
	# herald's entrance, then commit the last ranks down the short snow stair.
	"obsidian_wall":[[1,1,COLUMN],[4,2,ESCORT],[19,0,COLUMN],[31,2,COLUMN],
		[46,1,ESCORT],[62,0,COLUMN],[74,2,COLUMN],[85,2,FOOT],[88,1,ESCORT],[103,0,COLUMN],
		[118,2,COLUMN],[128,1,ESCORT],[143,0,COLUMN],[158,2,ESCORT],[172,0,COLUMN],
		[183,1,COLUMN],[198,2,COLUMN],[213,0,COLUMN],[227,1,ESCORT],[240,2,COLUMN],
		[253,0,FOOT],[268,1,ESCORT],[281,2,COLUMN],[295,0,COLUMN],[308,1,ESCORT],
		[323,2,COLUMN],[337,0,COLUMN],[349,1,ESCORT],[365,2,COLUMN],[378,0,COLUMN],
		[390,1,ESCORT],[404,2,COLUMN]]
}
# A beat specifies time as a fraction of the watch, approach, and marching order.
# Lane 3 is the night's seeded side route. Marked bosses have their own timed entry.
const BEATS := {
	"fallen_king":FIRST_BEATS,
	"ossuary_hunt":OSSUARY_BEATS,
	"charcoal_kilns":[[.01,0,FOOT],[.10,1,[C,S,C]],[.20,0,[C,C,C,M]],[.31,0,[C,C,C,C,C,C]],
		[.33,1,[C,C,S]],[.47,1,[C,S,C,M]],[.58,0,[C,C,G,C,C]],[.69,3,[S,C,S,C]],
		[.79,0,[C,C,C,C,C,C]],[.83,1,[S,C,C,C]],[.90,1,FOOT]],
	"sandstone":[[.01,0,FOOT],[.10,3,[S,C,M,C]],[.19,1,[C,C,G,C]],[.31,0,[C,C,C,C,C,C]],
		[.34,1,FOOT],[.47,3,[H,S,C]],[.56,2,[G,C,C]],[.65,0,[B],true],
		[.67,0,FOOT],[.77,1,[C,S,C,S,C]],[.87,3,[M,C,C,H,C]]],
	"watermill":[[.01,0,FOOT],[.10,2,[S,C,C,C]],[.20,1,[S,S,C,M]],[.30,0,[G,C,C,C,C,C]],
		[.39,0,FOOT],[.465,2,[M,M,M]],[.52,2,AIR],[.60,1,[M,M,M,M]],[.71,0,[G,C,C,C,C]],
		[.79,3,[H,S,C,C]],[.89,0,[C,S,C,M,C,C]]],
	"root_keep":[[.01,0,FOOT],[.09,2,[C,S,C,C]],[.167,2,[S,C,S]],[.18,1,[G,C,C,C,C]],[.29,0,[C,C,C,G,C,C]],
		[.33,2,[S,S,C,M]],[.43,3,[M,C,H,C]],[.55,1,[G,C,C,C,C]],[.68,2,[S],true],
		[.70,0,FOOT],[.80,1,[C,H,C,G,C]],[.86,2,[S,S,C,M,C]]],
	"high_bridge":[[.01,0,FOOT],[.09,1,[S,C,S,C]],[.17,0,[G,C,C,C]],[.27,1,[C,S,C,M,S]],
		[.37,0,[C,C,G,C,C,C,C]],[.48,1,[S,S,C,S,C,C]],[.58,0,[C,C,B,C,C]],
		[.68,1,[S,H,S,C,M]],[.77,0,[C,G,C,C,C,C]],[.87,1,[S,C,S,M,C,C]]],
	"obsidian_wall":[[.01,0,[C,H,C,C]],[.10,3,[M,S,C,M,C]],[.20,1,[C,G,C,C,C]],
		[.30,2,[H,C,H,C,C]],[.40,3,[S,S,C,M,C]],[.50,0,[B,C,C,G,C]],
		[.61,0,[KING],true],[.65,1,[C,C,H,C]],[.75,2,[M,S,C,M,S,C]],
		[.85,0,[G,C,H,C,C,C]],[.89,1,[C,M,S,C]]],
	"wreck":[[.01,0,FOOT],[.15,3,[S,C,C]],[.29,1,[M,M,C]],[.42,0,[C,C,C,C,C]],
		[.54,1,AIR],[.69,0,[G,C,C]],[.80,2,[S,C,C,M]],[.89,3,FOOT]],
	"wood_outpost":[[.01,0,FOOT],[.13,0,[H,C,C]],[.26,0,[S,M,C,C]],[.38,1,[H,C,H,C]],
		[.52,0,[G,C,C,C]],[.64,1,[M,S,M,S]],[.76,0,[H,H,C,C]],[.88,1,[S,C,C,G,C]]],
	"snow_stele":[[.01,0,[S,C,S,C]],[.13,3,[G,C,C]],[.25,1,[M,H,M]],[.39,2,SHADOW],
		[.53,3,[G,C,C,C]],[.65,1,[H,S,C,M]],[.76,0,[S,S,S,S,S]],[.89,2,[C,G,C,S,C]]]
}
const WARNINGS := {
	"fallen_king":[.62,"噬火蛾正飞向营火。先回火边拦下飞蛾，再迎击西路最后一拨爬尸。"],
	"ossuary_hunt":[.276,"骨缝里有脚步声。举灯照住颌北入口，把影潜者引向颅前。"],
	"charcoal_kilns":[.285,"尸群将沿西南、东北两条窑道进营。修好的风箱会轮流朝两路喷火。"],
	"sandstone":[.285,"风沙里有步兵列队。先守住石阶，听见钟声再出击。"],
	"watermill":[.435,"水面传来翅声。噬火蛾将飞越水轮，回到引航灯旁。"],
	"root_keep":[.265,"西道的锤兵已列队，负钟者会催它们加速。开闸分兵，趁举钟时打断。"],
	"high_bridge":[.345,"桥面上响起重靴声，暗影紧随其后。用链闸守住桥头。"],
	"obsidian_wall":[.275,"锤阵掩护咒术师逼近北墙。打断战钟，守住墙垛风灯。"],
	"wreck":[.51,"船尾信火招来飞蛾。回码头护灯。"],
	"wood_outpost":[.35,"林下有人吟咒。离开箭塔，打断灰烬咒术师。"],
	"snow_stele":[.36,"碑后的雪地留下脚印。举灯扫过碑龛。"]
}
const WATCH_XP := {"fallen_king":160,"ossuary_hunt":256,"charcoal_kilns":325,"sandstone":495,
	"watermill":512,"root_keep":495,"high_bridge":582,"obsidian_wall":640,
	"wreck":82,"wood_outpost":102,"snow_stele":122}
# Ember and bone budgets for ordinary troops, on normal and hard watches.
const PACK_SALVAGE := {
	"fallen_king":[Vector2i(20,26),Vector2i(28,38)],
	"ossuary_hunt":[Vector2i(14,18),Vector2i(18,24)]
}
const LATE_SALVAGE_BUDGET := {
	"charcoal_kilns":[Vector2i(18,23),Vector2i(22,29)], "sandstone":[Vector2i(16,20),Vector2i(21,25)],
	"watermill":[Vector2i(18,25),Vector2i(23,30)], "root_keep":[Vector2i(18,24),Vector2i(23,27)],
	"high_bridge":[Vector2i(19,27),Vector2i(23,32)], "obsidian_wall":[Vector2i(19,26),Vector2i(22,30)]
}
# Later camps add a rearguard to existing formations. Keep the same roads,
# warning windows and XP/salvage budgets as the original watch.
const REARGUARDS := {
	"sandstone":[C], "watermill":[C], "root_keep":[C,S],
	"high_bridge":[S,C], "obsidian_wall":[C,S,H]
}
# Hard/Extreme mode tactical specialist mixes & exclusive Boss kinds for camps without a normal Boss.
const HARD_SPECIALISTS := {
	"fallen_king": [S, H, B, G],
	"ossuary_hunt": [H, M, G, B],
	"charcoal_kilns": [G, B, H, S],
	"sandstone": [H, G, B, M],
	"watermill": [H, B, G, M],
	"root_keep": [G, H, B, S],
	"high_bridge": [G, H, B, M],
	"obsidian_wall": [G, H, B, S],
	"wreck": [G, M, H, B],
	"wood_outpost": [H, G, B, S],
	"snow_stele": [S, H, G, B],
}
const HARD_EXCLUSIVE_BOSS := {
	"fallen_king": G,
	"charcoal_kilns": G,
	"watermill": S,
	"high_bridge": G,
	"wreck": G,
	"wood_outpost": H,
	"snow_stele": S,
}
const LEGACY_WATCH_LENGTH := {"fallen_king":90., "ossuary_hunt":315., "charcoal_kilns":330., "watermill":360., "sandstone":345., "root_keep":375.,
	"high_bridge":390., "obsidian_wall":420., "wreck":300., "wood_outpost":330., "snow_stele":375.}

static func arrange(field, rng: RandomNumberGenerator, hard: bool) -> Array:
	var camp: String = field.manifest.id
	var opening := camp == "fallen_king"
	var ranked_packs := PACK_SALVAGE.has(camp)
	var result: Array = []
	var lane_count: int = field.paths.size()
	var side := rng.randi_range(0,lane_count-1)
	var march: Array = BEATS[camp]
	for i in march.size():
		var beat: Array = march[i]
		var lane: int = side if beat[1] == 3 else beat[1]
		var kinds: Array = beat[2].duplicate()
		if beat[1] == 3:
			kinds.append([C,S,M][rng.randi_range(0,2)])
		if hard and kinds.size() >= 3 and not (opening and i == 0):
			# Keep the pure shade and moth sections pure on a replay.
			kinds.append(kinds[0])
			kinds.append(kinds[-2])
		for j in kinds.size():
			var at: float = beat[0] if opening else field.watch_length * beat[0]
			if opening and i == 0:
				result.append([at + .09 * j, C, lane, false, float(j - 1) * 34.])
			elif ranked_packs and kinds.size() >= 3:
				result.append(rank_member(at,kinds,lane,j,23.))
			else:
				result.append([at + .42 * j,kinds[j],lane,beat.size() > 3])
		if hard and camp == "ossuary_hunt" and beat.size() > 3:
			result.append([field.watch_length * beat[0] + 1.8,G,(lane+1)%3,false])
	# The long northwestern approach takes longer than the short postern. Space two
	# vanguard pairs through the near gate while those columns are still marching.
	if camp == "root_keep":
		for fraction in [.547,.802]:
			result.append([field.watch_length*fraction,S,2,false])
			result.append([field.watch_length*fraction+.55,C,2,false])
	# A distant approach or a slow colossus needs time to reach the defense before dawn.
	var distances: Array[float] = []
	for lane in field.paths.size():
		var length := 0.
		var path: PackedVector2Array = field.enemy_path(lane)
		for i in range(1,path.size()):
			length += path[i-1].distance_to(path[i])
		distances.append(length)
	# Put small patrols between assaults. Inside a pure-wave window use the same enemy.
	var legacy_len: float = float(LEGACY_WATCH_LENGTH.get(camp, field.watch_length))
	var previous := 0.
	var legacy_prev := 0.
	for i in march.size():
		var beat: Array = march[i]
		var start: float = beat[0] if opening else beat[0] * field.watch_length
		var legacy_start: float = beat[0] if opening else beat[0] * legacy_len
		if not ranked_packs and legacy_start - legacy_prev > 23.:
			var at := (start + previous)*.5
			var lane: int = (side + i)%lane_count
			var mix := [C,S,C,M]
			if camp == "watermill" and beat[0] == .465:
				previous = start
				legacy_prev = legacy_start
				continue
			if camp == "watermill" and at > .445*field.watch_length and at < .68*field.watch_length:
				mix = [M,M,M]
				lane = 2
			elif camp == "snow_stele" and at > .34*field.watch_length and at < .47*field.watch_length:
				mix = [S,S,S]
			for j in (2 if camp == "wreck" else 3+int(field.biome >= 2)):
				result.append([at+.49*j,mix[(j+i)%mix.size()],lane,false])
		previous = start
		legacy_prev = legacy_start
	# Keep a last, fast-arriving squad in play near dawn even on short approach routes.
	var final_lane := distances.find(distances.min())
	var approach_time := distances[final_lane] / float(field.combat.enemy_sys.get_def(C).base_speed)
	var final_lead := clampf(approach_time * 0.55 + 4.0, 7.0, 13.0)
	if not opening:
		for j in 5:
			result.append([field.watch_length - final_lead + .44*j,C,final_lane,false])
	var roster: Array = LATE_INFANTRY.get(camp, [])
	var infantry_slot := 0
	for row: Array in result:
		if not roster.is_empty() and row[1] == C and not row[3]:
			row[1] = roster[infantry_slot % roster.size()]
			infantry_slot += 1
			# Replacements carry the ordinary patrol's assigned salvage.
			if row.size() < 5: row.append(0.)
		if row[0] < field.watch_length * .70: continue
		var speed: float = field.combat.enemy_sys.get_def(row[1]).base_speed
		var travel := clampf(distances[row[2]] / speed * 0.45 + 3.0, 5.0, 11.0)
		var adjusted := minf(row[0], field.watch_length - travel + fmod(float(row[0]), 1.))
		# Even along the longer bridge approach, late ground troops follow the moth wave.
		if camp == "watermill" and row[1] != M:
			adjusted = maxf(adjusted, .62 * field.watch_length)
		row[0] = adjusted
	result.sort_custom(func(a,b): return a[0] < b[0])
	if ranked_packs:
		_cap_wave_density(field, result, hard)
		distribute_salvage(result,PACK_SALVAGE[camp][int(hard)])
	elif REINFORCEMENTS.has(camp):
		reinforce(field,result,distances,hard)
	_apply_difficulty_roster(field, result, hard)
	_unify_phase_lanes(field, result, hard)
	_ensure_schedule_coverage(field, result, hard)
	return result


static func _cap_wave_density(field, schedule: Array, hard: bool) -> void:
	var camp: String = field.manifest.id
	if camp == "fallen_king":
		return
	var extreme: bool = hard and is_instance_valid(field.stage) and field.stage.campaign.extreme_mode
	var per_sec := 1.20 if extreme else (0.92 if hard else 0.72)
	var min_cap := 105 if extreme else (82 if hard else 68)
	var max_cap := 196 if extreme else (150 if hard else 118)
	var max_total: int = clampi(int(round(float(field.watch_length) * per_sec)), min_cap, max_cap)
	if schedule.size() <= max_total:
		return
	var keep_ratio: float = float(max_total) / float(schedule.size())
	var retained: Array = []
	# Thin per enemy kind and always keep the first 2 units of every species so monster diversity is never lost.
	var seen_by_kind: Dictionary[int, int] = {}
	for row: Array in schedule:
		var is_boss: bool = row.size() > 3 and row[3] == true
		var kind: int = int(row[1])
		var keep_hard_giant: bool = hard and camp == "ossuary_hunt" and kind == G
		if is_boss or keep_hard_giant:
			retained.append(row)
			continue
		var seen: int = int(seen_by_kind.get(kind, 0)) + 1
		seen_by_kind[kind] = seen
		if seen <= 2 or floori(float(seen) * keep_ratio) > floori(float(seen - 1) * keep_ratio):
			retained.append(row)
	schedule.assign(retained)


static func _apply_difficulty_roster(field, schedule: Array, hard: bool) -> void:
	if not hard:
		return
	var camp: String = field.manifest.id
	var extreme: bool = is_instance_valid(field.stage) and field.stage.campaign.extreme_mode
	var pool: Array = HARD_SPECIALISTS.get(camp, [G, H, B])
	var stride := 2 if extreme else 3
	var slot := 0
	for row: Array in schedule:
		if row.size() > 3 and row[3]:
			continue
		var kind: int = int(row[1])
		# Preserve pure air/shadow showcase segments on watermill/ossuary while upgrading infantry packs.
		if kind == C:
			slot += 1
			if slot % stride == 0:
				row[1] = pool[(slot / stride) % pool.size()]
	# Ensure Hard & especially Extreme mode late camps (e.g. obsidian_wall) have thrilling extra wave density!
	var target_total: int = clampi(int(round(float(field.watch_length) * (1.10 if extreme else 0.84))), 96 if extreme else 74, 190 if extreme else 144)
	if camp != "fallen_king" and schedule.size() < target_total:
		var extra_need := mini(target_total - schedule.size(), 60 if extreme else 28)
		var wl := float(field.watch_length)
		for ei in extra_need:
			var t := lerpf(wl * 0.08, wl * 0.94, float(ei) / float(maxi(1, extra_need - 1)))
			var k: int = pool[ei % pool.size()] if (ei % 3 == 0) else C
			var ln := 0 if (camp == "wood_outpost" and t <= 22.0) else (ei % 2)
			schedule.append([t, k, ln, false])
	if HARD_EXCLUSIVE_BOSS.has(camp):
		var boss_kind: int = int(HARD_EXCLUSIVE_BOSS[camp])
		var boss_time: float = float(field.watch_length) * (0.62 if extreme else 0.66)
		schedule.append([boss_time, boss_kind, 0, true])
	schedule.sort_custom(func(a, b): return a[0] < b[0])


static func _unify_phase_lanes(field, schedule: Array, hard: bool) -> void:
	var use_corridor: bool = field.get("has_tangent_corridor") == true
	var lane_count: int = 2 if use_corridor else field.paths.size()
	var wl: float = float(field.watch_length)
	var phases: Array[Dictionary] = []
	if lane_count <= 1:
		phases.append({"at": 0.0, "lane": 0, "warned": false})
		field.wave_phases = phases
		return
	var camp: String = field.manifest.id
	if camp == "fallen_king":
		phases = [
			{"at": 0.0, "lane": 0, "warned": false},
			{"at": FIRST_SHADE, "lane": 1, "warned": false},
			{"at": FIRST_MOTHS, "lane": 2, "warned": false},
		]
		field.wave_phases = phases
		return
	var cuts: Array[float] = [0.0, wl * 0.34, wl * 0.66, wl * 0.88]
	var phase_lanes: Array[int] = [0, 1 % lane_count, 0 if use_corridor else 2 % lane_count]
	if not use_corridor:
		for p in range(3):
			var start_t: float = cuts[p]
			var end_t: float = cuts[p + 1]
			var votes: Dictionary[int, int] = {}
			for row: Array in schedule:
				var t: float = float(row[0])
				if t >= start_t and t < end_t and not (row.size() > 3 and row[3]):
					var ln: int = posmod(int(row[2]), lane_count)
					votes[ln] = int(votes.get(ln, 0)) + 1
			var best_lane := p % lane_count
			var best_count := -1
			for ln in range(lane_count):
				var c: int = int(votes.get(ln, 0))
				if p > 0 and ln == phase_lanes[p - 1] and lane_count >= 2:
					c -= 999
				if c > best_count:
					best_count = c
					best_lane = ln
			if camp == "ossuary_hunt" and p == 1 and lane_count > 1:
				best_lane = 1
			elif camp == "watermill" and p == 1 and lane_count > 2:
				best_lane = 2
			phase_lanes[p] = best_lane
	var extreme: bool = is_instance_valid(field.stage) and field.stage.campaign.extreme_mode
	var idx := 0
	for row: Array in schedule:
		idx += 1
		if row.size() > 3 and row[3]:
			if use_corridor:
				row[2] = posmod(int(row[2]), 2)
			continue
		var t: float = float(row[0])
		if camp == "wood_outpost" and t <= 22.0:
			row[2] = 0
			continue
		if t >= cuts[3]:
			if use_corridor or lane_count >= 2:
				row[2] = idx % lane_count
			continue
		var p := 0 if t < cuts[1] else (1 if t < cuts[2] else 2)
		var main_ln: int = phase_lanes[p]
		# Keep watermill moth wave on its authored bridge lane; spread squads across main + flanking lanes.
		if not (camp == "watermill" and int(row[1]) == M):
			var flank := false
			if lane_count >= 2:
				if extreme:
					flank = (p == 0 and t >= wl * 0.08 and (idx % 5 == 1 or idx % 5 == 3)) \
						or (p == 1 and idx % 2 == 1) \
						or p == 2
				elif hard:
					flank = (p == 0 and t >= wl * 0.22 and idx % 4 == 0) \
						or (p == 1 and idx % 3 == 0) \
						or (p == 2 and idx % 2 == 1)
				else:
					flank = (p == 1 and idx % 4 == 0) \
						or (p == 2 and idx % 3 == 0)
			if flank:
				var shift := (1 + (idx % maxi(1, lane_count - 1))) if (lane_count >= 3 and (extreme or p == 2)) else 1
				row[2] = (main_ln + shift) % lane_count
			else:
				row[2] = main_ln
		# Create a clean ~5.5s breather before each phase front-shift so players can reposition/kite.
		if p > 0:
			var boundary: float = cuts[p]
			if t >= boundary - 4.0 and t < boundary + 1.5:
				row[0] = boundary + 1.5 + fmod(t, 0.7)
	schedule.sort_custom(func(a, b): return a[0] < b[0])
	phases = [
		{"at": cuts[0], "lane": phase_lanes[0], "warned": false},
		{"at": cuts[1], "lane": phase_lanes[1], "warned": false},
		{"at": cuts[2], "lane": phase_lanes[2], "warned": false},
		{"at": cuts[3], "lane": -1, "warned": false},
	]
	field.wave_phases = phases

static func _ensure_schedule_coverage(field, schedule: Array, hard: bool) -> void:
	var camp: String = field.manifest.id
	if camp == "fallen_king" and not hard:
		return
	var wl := float(field.watch_length)
	if wl <= 20.0:
		return
	var use_corridor: bool = field.get("has_tangent_corridor") == true
	var lane_count: int = 2 if use_corridor else maxi(1, field.paths.size())
	var extreme: bool = hard and is_instance_valid(field.stage) and field.stage.campaign.extreme_mode
	var squad_size := 5 if extreme else (4 if hard else 3)
	var pool: Array = HARD_SPECIALISTS.get(camp, [C, S, H])
	var times: Array[float] = []
	for row: Array in schedule:
		if not (row.size() > 3 and row[3]):
			times.append(float(row[0]))
	times.sort()
	var end_t := wl - 5.5
	times.append(end_t)
	var additions: Array = []
	var prev_t := 4.0
	var squad_idx := 0
	for next_t in times:
		if next_t > end_t:
			next_t = end_t
		var is_tail := is_equal_approx(next_t, end_t)
		var max_gap := 6.5 if is_tail else 8.5
		if next_t - prev_t > max_gap:
			var cursor_t := prev_t + 6.5
			var limit_t := end_t if is_tail else next_t - 2.0
			while cursor_t <= limit_t:
				var lane := squad_idx % lane_count
				if field.wave_phases.size() > 0:
					var active_lane := int(field.wave_phases[0].lane)
					for ph: Dictionary in field.wave_phases:
						if cursor_t >= float(ph.at):
							active_lane = int(ph.lane)
					if active_lane >= 0:
						lane = posmod(active_lane, lane_count)
				var moth_window: bool = camp == "watermill" and cursor_t >= 0.45 * wl and cursor_t <= 0.66 * wl
				for j in squad_size:
					var kind := M if moth_window else C
					if not moth_window:
						if hard and (j % 2 == 1):
							kind = int(pool[(squad_idx + j) % pool.size()])
						elif not hard and j == 0 and field.biome >= 1:
							kind = S if squad_idx % 2 == 0 else H
						elif not hard and j == 1:
							kind = S
					var spawn_lane := lane
					if lane_count >= 2 and not (camp == "watermill" and moth_window) and not (camp == "wood_outpost" and cursor_t <= 22.0):
						if (cursor_t >= 0.34 * wl or (hard and cursor_t >= 0.22 * wl)) and (j % 2 == 1):
							spawn_lane = (lane + 1) % lane_count
					additions.append([cursor_t + 0.38 * float(j), kind, spawn_lane, false, 0.0, Vector2i.ZERO])
				squad_idx += 1
				cursor_t += 7.0
		if next_t > prev_t:
			prev_t = next_t
	if not additions.is_empty():
		schedule.append_array(additions)
		schedule.sort_custom(func(a, b): return a[0] < b[0])

static func rank_member(at: float, kinds: Array, lane: int, j: int, spacing: float) -> Array:
	var rank_start := j - j % 3
	var width := mini(3,kinds.size()-rank_start)
	var lateral := (j % 3 - (width - 1) * .5) * spacing
	return [at + floori(j/3.) * .84 + (j % 3) * .12,kinds[j],lane,false,lateral]

static func patrol_salvage(cursor: int) -> Vector2i:
	return Vector2i(int(cursor%4 == 0),int(cursor%3 == 0))

static func reinforce(field, schedule: Array, distances: Array[float], hard := false) -> void:
	# The authored watch has already been sorted, so its original cursor-based
	# drops can be recovered exactly, including those of a marked shade boss.
	var budget := Vector2i.ZERO
	for i in schedule.size():
		var original: Array = schedule[i]
		if original[1] not in [C,S,M]: continue
		var share := patrol_salvage(i)
		if original[3]:
			original.append(0.)
			original.append(share)
		else:
			budget += share
	var camp: String = field.manifest.id
	if LATE_SALVAGE_BUDGET.has(camp):
		budget = LATE_SALVAGE_BUDGET[camp][int(hard)]
	var spacing := 12. if camp in ["high_bridge","root_keep","obsidian_wall","sandstone"] else 20.
	var ratio: float = clampf(field.watch_length / float(LEGACY_WATCH_LENGTH.get(camp, field.watch_length)), 0.25, 1.0)
	var stride := 2 if ratio < 0.65 else 1
	var groups: Array = REINFORCEMENTS[camp]
	var roster: Array = LATE_INFANTRY.get(camp, [])
	var infantry_slot := 0
	for gi in groups.size():
		var group: Array = groups[gi]
		var kinds: Array = group[2].duplicate()
		if gi % stride != 0 and not (camp == "watermill" and M in kinds):
			continue
		if REARGUARDS.has(camp):
			var extra: Array = REARGUARDS[camp]
			for member: int in extra:
				if member == H and gi % (stride * 4) != 0:
					member = S
				kinds.append(M if kinds[0] == M else member)
		var lane: int = group[1]
		var speed: float = field.combat.enemy_sys.get_def(kinds[0]).base_speed
		if not roster.is_empty():
			for j in kinds.size():
				if kinds[j] == C:
					kinds[j] = roster[infantry_slot % roster.size()]
					infantry_slot += 1
				speed = minf(speed, field.combat.enemy_sys.get_def(kinds[j]).base_speed)
		var latest: float = maxf(6.0, field.watch_length - clampf(distances[lane] / speed * 0.45 + 4.0, 6.0, 12.0))
		var at := minf(float(group[0]) * ratio, latest)
		for j in kinds.size():
			schedule.append(rank_member(at,kinds,lane,j,spacing))
	schedule.sort_custom(func(a,b): return a[0] < b[0])
	if not roster.is_empty():
		# Thin each troop type across the whole watch so the heavy/light mix survives.
		var counts: Dictionary[int, int] = {}
		var retained := []
		for row: Array in schedule:
			if not row[3]:
				var kind: int = row[1]
				var seen: int = counts.get(kind, 0)
				counts[kind] = seen + 1
				if roundi((seen + 1) * 0.70) == roundi(seen * 0.70):
					continue
			retained.append(row)
		schedule.assign(retained)
	_cap_wave_density(field, schedule, hard)
	distribute_salvage(schedule,budget)

# Share each watch's materials across the ordinary troops, excluding marked bosses.
static func distribute_salvage(schedule: Array, budget: Vector2i) -> void:
	var ordinary := schedule.filter(func(row):
		# Heavy infantry take the salvage share of the foot soldiers they replace.
		return not row[3] and (row[1] in [C,S,M] or row[1] in [G,B] and row.size() == 5))
	var previous := Vector2i.ZERO
	for i in ordinary.size():
		var row: Array = ordinary[i]
		var share := float(i+1)/ordinary.size()
		var cumulative := Vector2i(roundi(share*budget.x),roundi(share*budget.y))
		if row.size() < 5: row.append(0.)
		row.append(cumulative-previous)
		previous = cumulative

static func xp_shares(field, schedule: Array) -> PackedInt32Array:
	if field.manifest.id == "fallen_king":
		# Reward the 14th and 34th defeats with enough XP for the two early choices.
		var opening := PackedInt32Array()
		var paid := 0
		for n in range(1,schedule.size()+1):
			var cumulative: int
			if n <= 14: cumulative = floori(40.*n/14.)
			elif n <= 34: cumulative = 40 + floori(82.*(n-14)/20.)
			else: cumulative = 122 + floori((WATCH_XP.fallen_king-122.)*(n-34)/(schedule.size()-34))
			opening.append(cumulative-paid)
			paid = cumulative
		return opening
	var reward := PackedInt32Array()
	var hard: bool = is_instance_valid(field.stage) and field.stage.campaign.get("hard_mode") == true
	var extreme: bool = is_instance_valid(field.stage) and field.stage.campaign.extreme_mode
	var xp_mult := 1.35 if extreme else (1.18 if hard else 1.0)
	var budget: int = roundi(float(WATCH_XP[field.manifest.id]) * xp_mult)
	var total := 0
	for i in schedule.size():
		var base: int = field.combat.enemy_sys.get_def(schedule[i][1]).xp
		total += base
	var sum := 0
	var distributed := 0
	for i in schedule.size():
		var base: int = field.combat.enemy_sys.get_def(schedule[i][1]).xp
		sum += base
		var target := roundi(float(sum * budget)/maxi(1,total))
		reward.append(target-distributed)
		distributed = target
	return reward

var schedule: Array = []
var cursor := 0

func remaining() -> int:
	return schedule.size() - cursor

## Leave a blocked arrival pending so the field can retry it next tick.
func release(age: float, spawn: Callable) -> bool:
	while remaining() > 0 and age >= float(schedule[cursor][0]):
		var arrival: Array = schedule[cursor]
		if not spawn.call(int(arrival[1]), int(arrival[2])):
			return false
		cursor += 1
	return true
