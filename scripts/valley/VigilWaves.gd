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
# Three-minute opening watch. Times are seconds from lighting the hearth.
const FIRST_SHADE := 29.
const FIRST_BEATS := [
	[.2,0,[C,C,C]], [2.5,0,[C,C,C]], [12.,2,[C,C,C]], [21.,0,[C,C]],
	[FIRST_SHADE,1,[S,S,S]], [40.,0,FOOT], [49.,1,[C,S,C]],
	[62.,2,FOOT], [75.,0,[C,C,C,C,C]], [86.,1,[M,M,C]],
	[97.,2,[S,C,S,C]], [108.,3,[C,C,C]], [120.,0,[C,C,C,C,C]],
	[131.,1,[M,S,M,C]], [143.,2,FOOT], [154.,0,[C,C,C,C,C]],
	[159.,1,[S,C,S,C]], [164.,2,[M,M,C]]]
# A beat specifies time as a fraction of the watch, approach, and marching order.
# Lane 3 is the night's seeded side route. Marked bosses have their own timed entry.
const BEATS := {
	"fallen_king":FIRST_BEATS,
	"ossuary_hunt":[[.015,2,FOOT],[.12,3,[C,S,C]],[.23,0,FOOT],[.31,1,[S,S,S]],[.36,1,SHADOW],
		[.48,1,[S,S,S]],[.58,3,FOOT],[.68,0,[G],true],[.72,0,FOOT],[.82,2,[C,C,S,S,C]],[.90,3,FOOT]],
	"charcoal_kilns":[[.01,0,FOOT],[.10,1,[C,S,C]],[.20,0,[C,C,C,M]],[.31,0,[C,C,C,C,C,C]],
		[.33,1,[C,C,S]],[.47,2,[C,S,C,M]],[.58,0,[C,C,G,C,C]],[.69,3,[S,C,S,C]],
		[.79,0,[C,C,C,C,C,C]],[.83,1,[S,C,C,C]],[.90,2,FOOT]],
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
	"wood_outpost":[[.01,0,FOOT],[.13,1,[H,C,C]],[.26,3,[S,M,C,C]],[.38,0,[H,C,H,C]],
		[.52,1,[G,C,C,C]],[.64,3,[M,S,M,S]],[.76,0,[H,H,C,C]],[.88,2,[S,C,C,G,C]]],
	"snow_stele":[[.01,0,[S,C,S,C]],[.13,3,[G,C,C]],[.25,1,[M,H,M]],[.39,2,SHADOW],
		[.53,3,[G,C,C,C]],[.65,1,[H,S,C,M]],[.76,0,[S,S,S,S,S]],[.89,2,[C,G,C,S,C]]]
}
const WARNINGS := {
	"fallen_king":[.81,"最后一波逼近了。先截住西路爬尸，再回火边拦下飞蛾。"],
	"ossuary_hunt":[.276,"骨缝里有脚步声。举灯照住颌北入口，把影潜者引向颅前。"],
	"charcoal_kilns":[.285,"尸群正挤进窑道。等它们聚齐再鼓风，留心侧坡。"],
	"sandstone":[.285,"风沙里有步兵列队。先守住石阶，听见钟声再出击。"],
	"watermill":[.435,"水面传来翅声。噬火蛾将飞越水轮，回到引航灯旁。"],
	"root_keep":[.265,"西道先响，侧道随后。用吊桥改变来路，守住水门。"],
	"high_bridge":[.345,"一侧桥头有重靴声，另一端随后有暗影。用链闸守住一路。"],
	"obsidian_wall":[.275,"咒术师正在逼近。守住墙垛风灯，趁先驱现身出击。"],
	"wreck":[.51,"船尾信火招来飞蛾。回码头护灯。"],
	"wood_outpost":[.35,"林下有人吟咒。离开箭塔，打断灰烬咒术师。"],
	"snow_stele":[.36,"碑后的雪地留下脚印。举灯扫过碑龛。"]
}
const WATCH_XP := {"fallen_king":124,"ossuary_hunt":106,"charcoal_kilns":111,"sandstone":115,
	"watermill":128,"root_keep":139,"high_bridge":157,"obsidian_wall":169,
	"wreck":82,"wood_outpost":102,"snow_stele":122}
static func arrange(field, rng: RandomNumberGenerator, hard: bool) -> Array:
	var camp: String = field.manifest.id
	var opening := camp == "fallen_king"
	var result: Array = []
	var side := rng.randi_range(0,2)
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
	var previous := 0.
	for i in march.size():
		var beat: Array = march[i]
		var start: float = beat[0] if opening else beat[0] * field.watch_length
		if start-previous > 23.:
			var at := (start + previous)*.5
			var lane: int = (side + i)%3
			var mix := [C,S,C,M]
			if (camp == "ossuary_hunt" and beat[0] == .31) or (camp == "watermill" and beat[0] == .465):
				previous = start
				continue
			if camp == "ossuary_hunt" and at > .28*field.watch_length and at < .55*field.watch_length:
				mix = [S,S,S]
				lane = 1
			elif camp == "watermill" and at > .445*field.watch_length and at < .68*field.watch_length:
				mix = [M,M,M]
				lane = 2
			elif camp == "snow_stele" and at > .34*field.watch_length and at < .47*field.watch_length:
				mix = [S,S,S]
			for j in (2 if camp in ["ossuary_hunt","wreck"] else 3+int(field.biome >= 2)):
				result.append([at+.49*j,mix[(j+i)%mix.size()],lane,false])
		previous = start
	# Keep a last, fast-arriving squad in play near dawn even on short approach routes.
	var final_lane := distances.find(distances.min())
	var approach_time := distances[final_lane] / float(field.combat.enemy_sys.get_def(C).base_speed)
	if not opening:
		for j in 5:
			result.append([field.watch_length - approach_time - 8. + .44*j,C,final_lane,false])
	for row: Array in result:
		if row[0] < field.watch_length * .70: continue
		var speed: float = field.combat.enemy_sys.get_def(row[1]).base_speed
		var travel := maxf(4., distances[row[2]] / speed + 5.)
		row[0] = minf(row[0], field.watch_length - travel + fmod(float(row[0]), 1.))
	result.sort_custom(func(a,b): return a[0] < b[0])
	return result

static func xp_shares(field, schedule: Array) -> PackedInt32Array:
	var reward := PackedInt32Array()
	var budget: int = WATCH_XP[field.manifest.id]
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
