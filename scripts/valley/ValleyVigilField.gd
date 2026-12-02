extends "res://scripts/battle/BattleLevel.gd"

signal report(message: String)
signal vigil_finished(won: bool)
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const River := preload("res://scripts/valley/ValleyWater.gd")
const NativeLight := preload("res://scripts/valley/ValleyVigilLight.gd")
const UNITS := 40.0
const WATCH_LENGTH := {"fallen_king":300., "ossuary_hunt":315., "charcoal_kilns":330., "watermill":360., "sandstone":345., "root_keep":375.,
	"high_bridge":390., "obsidian_wall":420., "wreck":300., "wood_outpost":330., "snow_stele":375.}
const BOW_READY := 49.
const FIRST_WATCH := [[1,0,0],[10,0,0],[17,0,0],
	[29,1,1],[38,1,1],[46,0,0],
	[54,0,2],[64,1,1],[73,0,2],[82,0,0],
	[92,1,1],[104,0,2],[115,0,0],[126,1,1],[138,0,2],
	[150,0,0],[162,1,1],[174,0,2],[186,2,1],[198,0,0],
	[210,1,2],[222,0,0],[234,2,1],[246,1,2],[258,0,0],
	[268,0,2],[276,1,1],[284,0,0],[290,1,2]]
var rescued := false
var herald_slain := false
var stage_boss_spawned := false
var main_lane := 0
var threat := 0
var four_way := true
var ring_origin := Vector2.INF
var spark_wait := 0.0
var dash_hits := {}
var machine_phase := 0.
var machine_wait := 0.
var machine_active := 0.
var channel := 0
var work_pulse := 0.
var watch_length := 100.
var horn_dread_left := 0.0
var wine_flame_left := 0.0
var cauldron_regen_active := false
var crisis_warned := false
var dawn_warned := false
var millstone_stacks := 0

const ECHO_REACH := 16.
const ECHO_DURATION := 1.6
var echo_age := -1.
var echo_cooldown := 0.
var echo_center := Vector2.ZERO
var echo_hits := {}

var stage: Node3D
var manifest: Dictionary
var xz_origin := Vector2.ZERO
var previous_player := Vector2.ZERO
var detour_open := false
var optional := false
var decks := PackedVector3Array()


func configure(valley: Node3D, site: Dictionary) -> void:
	stage = valley
	manifest = site.duplicate()
	biome = site.biome
	optional = site.get("optional",false)
	elite = optional or site.get("elite",false)
	xz_origin = Layout.pixels_to_world(site.fire)
	if site.has("echo_origin"):
		echo_center = to_field(site.echo_origin)
	set_physics_process(false)

func _ready() -> void:
	hide()
	set_process_input(false)
	set_process_unhandled_input(false)
	set_physics_process(false)
	run = get_node("/root/RunState")
	input_sys.setup(self)
	for fixture: Array in manifest.sites:
		slot_points.append(to_field(fixture[1]))
		support_kind.append(fixture[2])
		support_name.append(fixture[3])
		if fixture[7] > 2.:
			high_slots.append(slot_points.size()-1)
		if fixture[0] == "wind_bowl":
			outer_slots.append(slot_points.size()-1)
	for crystal: Vector2 in manifest.get("crystals",[]):
		crystals.append({"position":to_field(crystal),"hp":90.})
	player = field_point(stage.walker.global_position)
	hazards.setup(self)
	var lights := NativeLight.new()
	lights.field = self
	lights.terrain = stage
	add_child(lights)
	light_manager = lights
	combat = Combat.new()
	add_child(combat)
	combat.setup(self)

func field_point(world_point: Vector3) -> Vector2:
	return (Vector2(world_point.x,world_point.z)-xz_origin)*UNITS

func to_field(pixel: Vector2) -> Vector2:
	return (Layout.pixels_to_world(pixel)-xz_origin)*UNITS

func floor_at(at: Vector2, height := 0.0) -> Vector3:
	var xz := xz_origin+at/UNITS
	var bed := Relief.height_at(xz)
	var nearest := .80**2
	var deck_height := bed
	for tread in decks:
		var range_sq := xz.distance_squared_to(Vector2(tread.x,tread.z))
		if range_sq < nearest:
			nearest = range_sq
			deck_height = tread.y
	return Vector3(xz.x,maxf(bed,deck_height)+height,xz.y)

func installation_price(index: int,level: int,base: Vector2i) -> Vector2i:
	var site: Array = manifest.sites[index]
	if site[0] == "watch_bow" and level == 1 and base.y == 14:
		return Vector2i(0,6)
	if level >= 3 and site[0] in ["sluice","bridge_chain","wall_bow"]:
		return base
	if site[0] == "snow_kiln" or site[4] in ["gate","battery","capstan","alarm","sluice"]:
		return Vector2i(0,base.y)
	return Vector2i(base.x,0)

func support_trait(index: int) -> String:
	return manifest.sites[index][4]

func support_muzzle(index: int) -> Vector2:
	return slot_points[index]

func install_lanes() -> void:
	var graph: AStar3D = stage.trail_guide.network
	var hearth := floor_at(Vector2.ZERO)
	var end := graph.get_closest_point(hearth)
	for index in manifest.entries.size():
		var entrance: Vector2 = manifest.entries[index]
		var lane := PackedVector2Array()
		if manifest.get("approaches",{}).has(index):
			var beads: Array = manifest.approaches[index]
			lane.append(to_field(beads[0]))
			for point in range(1,beads.size()):
				var a := to_field(beads[point-1])
				var b := to_field(beads[point])
				var steps := maxi(1,ceili(a.distance_to(b)/(UNITS*.46)))
				for i in range(1,steps+1):
					lane.append(a.lerp(b,float(i)/steps))
			paths.append(lane)
			continue
		var a := floor_at(to_field(entrance))
		if manifest.id=="high_bridge" and index==0:
			a.y += 8.0
		var start := graph.get_closest_point(a)
		var road := graph.get_point_path(start,end)
		for step in road:
			if lane.is_empty() or lane[-1].distance_squared_to(field_point(step)) > 36.:
				lane.append(field_point(step))
				if step.y > Relief.height_at(Vector2(step.x,step.z))+.21:
					decks.append(step)
		if lane.size() < 2:
			lane.append(to_field(entrance))
		lane.append(Vector2.ZERO)
		paths.append(lane)
	# The postern route is closed at the bridge gate. Attackers that have not
	# crossed take the west tread, while the foot route through the ward remains.
	if manifest.has("lever"):
		detours.assign([paths[0],paths[0],paths[0]])

func enemy_path(lane: int) -> PackedVector2Array:
	var index := posmod(lane,paths.size())
	return detours[index] if detour_open and index > 0 else paths[index]

func route_for_actor(lane: int, _radius := 15.) -> PackedVector2Array:
	return enemy_path(lane)

func motion_against_world(start: Vector2, motion: Vector2, _radius: float, airborne := false) -> Vector2:
	if airborne or motion.length_squared() < .001:
		return start+motion
	var finish := start+motion
	var ray := PhysicsRayQueryParameters3D.create(floor_at(start,.37),floor_at(finish,.37),1,[stage.walker.get_rid()])
	var hit := stage.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		return start
	if River.depth_at(floor_at(finish)) > River.WADE_LIMIT:
		return start
	return finish

func preview_watcher_motion(start: Vector2, motion: Vector2, _radius: float) -> Vector2:
	var walker = stage.walker
	var step := Vector3(motion.x, 0.0, motion.y) / UNITS
	var target: Vector3 = walker.global_position + step
	if not walker.can_wade_to(Vector2(target.x, target.z)):
		return start
	var hit: KinematicCollision3D = walker.move_and_collide(step, true)
	return field_point(walker.global_position + hit.get_travel()) if hit else start + motion


func move_watcher_in_world(start: Vector2,motion: Vector2,_radius: float) -> Vector2:
	if start.distance_squared_to(field_point(stage.walker.global_position)) > 200.:
		return start
	return field_point(stage.walker.apply_combat_motion(Vector3(motion.x,0,motion.y)/UNITS))

func can_walk(at: Vector2) -> bool:
	return River.depth_at(floor_at(at)) <= River.WADE_LIMIT

func find_motion_path(from: Vector2, to: Vector2, radius: float, airborne := false) -> PackedVector2Array:
	return PackedVector2Array([to]) if motion_against_world(from,to-from,radius,airborne).is_equal_approx(to) else PackedVector2Array()

func pace_factor(at: Vector2) -> float:
	for patch: Array in manifest.get("mud",[]):
		var center := to_field(patch[0])
		var span: Vector2 = patch[1]*UNITS*Layout.METERS_PER_PIXEL
		if ((at-center)/span).length_squared() < 1.:
			return .75
	return 1.

func night_fraction() -> float:
	return clampf(night_age/watch_length,0.,1.)

func toggle_crossing() -> bool:
	if biome != 2 or hazards.bridge_cooldown > 0.:
		return false
	detour_open = not detour_open
	hazards.bridge_cooldown = 15.
	combat.reroute()
	return true

func announce(words: String) -> void:
	report.emit(words)

func play_cue(cue_name: String) -> void:
	if is_instance_valid(audio_sys):
		audio_sys.play_cue(cue_name)

func sync_hud() -> void:
	stage.campaign.next_hud_tick = 0.

func refresh_view() -> void:
	refresh_lights()
	sync_hud()

func cancel_pointer_attack() -> void:
	stage.campaign.cancel_pointer_charge()

func begin_guard(number: int) -> void:
	rescued = false
	herald_slain = false
	stage_boss_spawned = false
	crisis_warned = false
	dawn_warned = false
	ring_origin = Vector2.INF
	spark_wait = 0.
	dash_hits.clear()
	machine_wait = 0.
	machine_active = 0.
	prepare_sign(number)
	_clear_echo()
	hazards.reset_weather()
	combat.reset_night()
	night_age = 0.
	night = true
	ended = false
	watch_length = float(WATCH_LENGTH[manifest.id]) + (number-1)*15. + mini(run.cycle-1,4)*10.
	if teaching_watch():
		spawner.schedule = FIRST_WATCH.duplicate(true)
		spawner.cursor = 0
		# The abandoned winch winds its first bolt while the west fence holds.
		combat.towers[1].cooldown = BOW_READY
	else:
		spawner.prepare(biome,number,elite,manifest.id=="obsidian_wall",run.cycle)
		if manifest.id == "ossuary_hunt" and number == 2:
			spawner.schedule.append([48.,3,2])
			spawner.schedule.sort_custom(func(a,b):return a[0]<b[0])
		var chapter: int = stage.campaign.chapter
		var rng: RandomNumberGenerator = stage.campaign.legacy.stream("packs/"+stage.campaign.night_key())
		for row in spawner.schedule:
			row[2] = (int(row[2])+main_lane)%3
		for pack in range(2+chapter+biome):
			var time := rng.randf_range(5.,48.)
			var lane := main_lane if pack%2==0 else (main_lane+1)%3
			spawner.schedule.append([time,[3,2,1][threat],lane])
			for j in 2+floori((chapter+biome)*.5):
				spawner.schedule.append([time+.55*(j+1),0,lane])
		if manifest.id=="high_bridge":
			for i in 5:
				spawner.schedule.append([31.+.65*i,0,main_lane])
				spawner.schedule.append([38.+.65*i,1 if i==0 else 0,(main_lane+1)%3])
		if manifest.id=="sandstone" and number==2: spawner.schedule.append([25.,6,main_lane])
		if manifest.id=="root_keep" and number==2: spawner.schedule.append([42.,1,main_lane])
		spawner.schedule.sort_custom(func(a,b):return a[0]<b[0])
		var last_spawn: float = spawner.schedule.back()[0]
		for arrival in spawner.schedule:
			arrival[0] = float(arrival[0])*(watch_length-10.)/last_spawn
			if number == 1 and not elite and arrival[0]<watch_length*.18:
				arrival[2] = main_lane
	play_cue("wave")

func teaching_watch() -> bool:
	return manifest.id == "fallen_king" and run.cycle == 1

func mist_strength() -> float:
	if biome != 0:
		return 0.
	return smoothstep(0.,2.5,8.-weather_left)*smoothstep(0.,2.5,weather_left)

func light_radius_scale() -> float:
	return 1.-.30*mist_strength() if biome == 0 else super.light_radius_scale()

func _physics_process(delta: float) -> void:
	step_guard(delta)

func step_guard(delta: float) -> void:
	if paused or ended:
		return
	clock += delta
	if manifest.has("industry") and combat.towers[0].level>0:
		machine_phase = fmod(machine_phase+delta*(2.1 if machine_active>0. else .32),TAU)
	player = field_point(stage.walker.global_position)
	still = still+delta if player.distance_squared_to(previous_player)<.16 else 0.
	previous_player = player
	if night:
		var prior_age := night_age
		delta = minf(delta,maxf(0.,watch_length-night_age))
		night_age = minf(watch_length,night_age+delta)
		tick_environment(delta)
		hurt_fire(delta*18./watch_length*(1.25 if "嗜血断刃" in run.relics else 1.))
		if ended:
			return
		if night_age >= watch_length:
			finish_guard(true)
			return
		spawner.release(night_age,scheduled_spawn)
		if horn_dread_left > 0.0:
			horn_dread_left = maxf(0.0, horn_dread_left - delta)
			for foe in combat.enemies:
				if not foe.removed:
					chill(foe, 0.25, 0.35)
		if wine_flame_left > 0.0:
			wine_flame_left = maxf(0.0, wine_flame_left - delta)
		if cauldron_regen_active and combat.player_hp > 0.0 and combat.player_hp < combat.player_hp_max:
			combat.player_hp = minf(combat.player_hp_max, combat.player_hp + 1.5 * delta)
		var dawn_mark := watch_length - 15.0
		if not dawn_warned and dawn_mark > 10.0 and prior_age < dawn_mark and night_age >= dawn_mark:
			dawn_warned = true
			announce("东方河谷泛起微白 · 再守十五秒即是破晓！")
		_advance_skills(delta)
		_step_machine(delta)
		if teaching_watch():
			if prior_age < 29. and night_age >= 29.:
				announce("苔桥有暗影 · 引到灯盆前显形" if combat.towers[2].lit else "苔桥有暗影 · 用手里的提灯照它")
			elif prior_age < BOW_READY and night_age >= BOW_READY:
				announce("旧弩床已上弦 · 把敌人引进光里" if combat.towers[1].level > 0 else "西路与桥口同时来敌 · 提灯迎战")
		if manifest.has("echo_origin"):
			_step_echo(delta)
		if lantern_on:
			oil = maxf(0.,oil-.58*delta*(1.55 if skill("lamp")==3 and four_way else 1.)*(.85 if "北墙誓物" in run.relics else 1.)*(.70 if "灯油石瓶" in run.relics else 1.)*(1.35 if "焦油灯罩" in run.relics else 1.))
			lantern_on = oil > 0.
	refresh_lights()
	combat.tick(delta)
	if combat.player_sys.dash_travel > 0. or player.distance_squared_to(field_point(stage.walker.global_position)) > 12. ** 2:
		var point := floor_at(player)
		stage.walker.place_at(Layout.world_to_pixels(Vector2(point.x,point.z)))

func can_ring_jaw() -> bool:
	if not night or not manifest.has("echo_origin"):
		return false
	var winch = combat.towers[0]
	return winch.level > 0 and winch.health > 0. and player.distance_to(winch.position) <= stage.campaign.HAND_REACH

func ring_jaw() -> bool:
	if not can_ring_jaw() or echo_cooldown > 0.:
		return false
	echo_hits.clear()
	echo_age = 0.
	echo_cooldown = 16.
	play_cue("bone")
	play_cue("rite")
	announce("颌骨震鸣 · 趁地面敌人失衡出剑")
	return true

func _clear_echo() -> void:
	echo_age = -1.
	echo_cooldown = 0.
	echo_hits.clear()

func _step_echo(delta: float) -> void:
	echo_cooldown = maxf(0.,echo_cooldown-delta)
	if echo_age < 0.:
		return
	var inner := echo_age/ECHO_DURATION*ECHO_REACH*UNITS
	echo_age = minf(ECHO_DURATION,echo_age+delta)
	var outer := echo_age/ECHO_DURATION*ECHO_REACH*UNITS
	for foe in combat.enemies:
		if foe.removed or foe.kind == combat.Enemy.MOTH or echo_hits.has(foe.get_instance_id()):
			continue
		var distance: float = foe.position.distance_to(echo_center)
		if distance >= inner-foe.radius and distance <= outer+foe.radius:
			echo_hits[foe.get_instance_id()] = true
			foe.tell = 0.
			foe.attack_target = combat.Enemy.TARGET_NONE
			foe.stagger = maxf(foe.stagger,1.45+.25*combat.towers[0].level)
			combat.add_ring(foe.position,19.,Color("#dcc48c"),.32)
	if echo_age >= ECHO_DURATION:
		echo_age = -1.

func hurt_fire(amount: float,_enemy_hit := false) -> void:
	if not night or ended:
		return
	fire_hp = maxf(0.,fire_hp-amount)
	if fire_hp <= 0.:
		finish_guard(false)
	elif not crisis_warned and fire_hp < 30.0:
		crisis_warned = true
		play_cue("wave")
		announce("危急警钟 · 营火将熄！寒雾逼近火塘，速回营心按 Q 添火死守")

func finish_guard(won: bool) -> void:
	if ended:
		return
	ended = true
	night = false
	cauldron_regen_active = false
	_clear_echo()
	if won:
		combat.clear_enemies()
		combat.effects_layer.effects.clear()
		combat.effects_layer.spirits.clear()
	play_cue("dawn" if won else "lost")
	vigil_finished.emit(won)

func refresh_lights() -> void:
	var radius_scale := light_radius_scale()
	var sources: Array[Dictionary] = []
	if fire_hp > 0.:
		sources.append({"position":fire_point,"radius":lerpf(62.,219.,fire_hp/100.)*radius_scale,"energy":1.33,"height":1.15})
	if lantern_on and oil > 0.:
		var rule: Dictionary = OathDatabase.lantern_modifiers(run.oaths,still)
		var lamp := {"position":player,"radius":lamp_reach(rule.radius),"energy":.70,"height":1.15}
		if rule.radius < 2.:
			for angle: float in lamp_fans():
				var beam := lamp.duplicate()
				beam.aim = aim.rotated(angle)
				sources.append(beam)
		else: sources.append(lamp)
	for source in combat.light_sources():
		var copy: Dictionary = source.duplicate()
		copy.radius *= radius_scale
		sources.append(copy)
	combat.refresh_links()
	light_manager.set_sources(sources,combat.light_links())

func skill(id: String) -> int:
	return stage.campaign.legacy.strength(id)

func skill_value(id: String) -> float:
	var level := skill(id)
	return float(preload("res://scripts/valley/VigilLessons.gd").NODES[id][2][level-1]) if level > 0 else 0.

func record_defeat(foe, amount: int) -> void:
	if ended or not night: return
	if foe.kind == combat.Enemy.HERALD:
		herald_slain = true
		announce("永夜先驱随晨风消散：「北山……终于不再冷了……」")
	elif not foe.boss_title.is_empty():
		run.embers += 16
		run.bone += 10
		play_cue("dawn")
		var echo := "斩杀%s · 夺回余烬 +16、骨材 +10！" % foe.boss_title
		if "断剑骸将" in foe.boss_title:
			echo = "断剑骸将轰然跪倒（+16 余烬 / +10 骨材）：「重链已断……族人快退回北谷……」"
		elif "鸣钟沙主" in foe.boss_title:
			echo = "鸣钟沙主铜钟碎裂（+16 余烬 / +10 骨材）：「雾散了……听见归乡的钟声了吗……」"
		elif "渡潮影魁" in foe.boss_title:
			echo = "渡潮影魁沉归河底（+16 余烬 / +10 骨材）：「水门开了……别再困在黑水里了……」"
		announce(echo)
	if foe.receipt != "":
		stage.campaign.legacy.award(stage.campaign.night_key()+"/"+foe.receipt,amount)

func watcher_fell() -> void:
	if rescued or fire_hp <= 25.:
		finish_guard(false)
		return
	rescued = true
	stage.campaign.cancel_pointer_charge()
	combat.player_sys.begin_recovery()
	fire_hp -= 25.
	combat.player_hp = .5*combat.player_hp_max
	stage.walker.place_at(manifest.fire)
	player = field_point(stage.walker.global_position)
	combat.player_sys.safety_grace = 2.
	combat.add_ring(player,69.,Color("#ffc17c"),.6)
	play_cue("rite")
	announce("营火挽回了你 · 火势 −25，本夜救援已用尽")

func prepare_sign(number: int) -> void:
	var rng: RandomNumberGenerator = stage.campaign.legacy.stream("threat/%d/%s/%d"%[run.cycle,manifest.id,number])
	main_lane = rng.randi_range(0,2)
	threat = rng.randi_range(0,2)
	if manifest.id=="watermill":
		# The grain chain crosses the western plankway, the decoy lamp the southern bank.
		if threat==0: main_lane=0
		elif threat==1: main_lane=2

func sign_text() -> String:
	var offset: Vector2 = paths[main_lane][0]
	var bearing := ("东" if offset.x>0. else "西") if absf(offset.x)>absf(offset.y) else ("南" if offset.y>0. else "北")
	return bearing+"侧"+["泥地留下沉重拖痕","废灯罩上沾满蛾粉","碎石上有两列细长足印"][threat]

func scheduled_spawn(kind: int,lane: int) -> void:
	var foe = combat.spawn(kind,lane)
	if not foe: return
	foe.receipt = str(spawner.cursor)
	if biome > 0:
		var tier_scale := 1.0 + float(biome) * 0.17
		foe.max_health *= tier_scale
		foe.health = foe.max_health
	if kind == combat.Enemy.HERALD:
		foe.boss_title = "终局首领 · 永夜先驱"
		stage_boss_spawned = true
		announce("终局首领「永夜先驱」降临北墙 · 护住火盆并伺机斩杀")
	elif not stage_boss_spawned and stage.campaign.night_number == manifest.nights:
		if manifest.id == "ossuary_hunt" and kind == combat.Enemy.COLOSSUS:
			stage_boss_spawned = true
			foe.boss_title = "第一境首领 · 断剑骸将"
			foe.max_health *= 1.55
			foe.health = foe.max_health
			foe.elite = true
			announce("第一境首领「断剑骸将」踏出巨骨 · 绕背或拉响颌骨鸣索破甲")
		elif manifest.id == "sandstone" and kind == combat.Enemy.BELL:
			stage_boss_spawned = true
			foe.boss_title = "第二境首领 · 鸣钟沙主"
			foe.max_health *= 1.40
			foe.health = foe.max_health
			foe.elite = true
			announce("第二境首领「鸣钟沙主」现身沙暴 · 切入近战打断钟声")
		elif manifest.id == "root_keep" and kind == combat.Enemy.SHADE:
			stage_boss_spawned = true
			foe.boss_title = "第三境首领 · 渡潮影魁"
			foe.max_health = 240.0
			foe.health = 240.0
			foe.armor = 0.12
			foe.elite = true
			announce("第三境首领「渡潮影魁」潜入水门 · 点亮火盆或开闸泄水逼出真身")

func lamp_fans() -> Array:
	if skill("lamp")==3: return [0.,PI*.5,PI,-PI*.5] if four_way else [0.]
	if skill("lamp")>=2: return [0.,PI*.46,-PI*.46]
	return [0.]

func lamp_range() -> float:
	return (1.45 if skill("lamp")>0 else 1.) * (.82 if skill("lamp")==3 and four_way else 1.)

func lamp_reach(oath_radius: float) -> float:
	return 152.*(1.+.05*skill("lamp_temper"))*lamp_range()*light_radius_scale()*oath_radius*(1.+.16*perks.lamp)*(1.35 if "焦油灯罩" in run.relics else 1.)

func ring_count() -> int:
	return 2 if skill("ring")==3 else int(skill("ring")>0)

func ring_tip(which: int,time: float) -> Vector2:
	var radius := 115. if skill("ring")>=2 else 80.
	return player + Vector2.from_angle(time*2.75*(1.+.01*skill_value("ring_spin")) + PI*which)*radius

func _advance_skills(delta: float) -> void:
	if delta<=0.: return
	var count := ring_count()
	for i in count:
		var tip := ring_tip(i,night_age)
		var before := ring_tip(i,night_age-delta) + (ring_origin-player if ring_origin!=Vector2.INF else Vector2.ZERO)
		for foe in combat.enemies:
			if foe.removed or (foe.kind==combat.Enemy.SHADE and not foe.lit): continue
			var closest := Geometry2D.get_closest_point_to_segment(foe.position,before,tip)
			if closest.distance_squared_to(foe.position)>(17.+foe.radius)**2: continue
			if night_age < foe.ring_ready[i] or light_manager.is_blocked(player,foe.position): continue
			foe.ring_ready[i] = night_age+.65
			if skill("ring_catch") > 0:
				chill(foe, .01*skill_value("ring_catch"), 1.4)
			combat.damage_enemy(foe,(30.+6.*skill("ring"))*(1.+.05*skill("ring_temper")),true)
			combat.add_shot(before,foe.position,Color("#f1aa53"),.17)
			play_cue("shear")
	ring_origin = player
	if skill("spark") > 0:
		spark_wait -= delta
		if spark_wait <= 0.:
			spark_wait = 3.2 if shoot_spark() else .2
	var frost := skill_value("lamp_frost")
	var tar_hood: bool = "焦油灯罩" in run.relics
	var brand := maxf(skill_value("lamp_brand"), 6. if tar_hood else 0.)
	if (frost == 0. and brand == 0.) or not lantern_on or oil <= 0.: return
	var rule: Dictionary = OathDatabase.lantern_modifiers(run.oaths,still)
	var reach_squared := lamp_reach(rule.radius)**2
	var directions: Array = lamp_fans().map(func(angle: float): return aim.rotated(angle))
	for foe in combat.enemies:
		if foe.removed: continue
		var offset: Vector2 = foe.position-player
		if offset.length_squared()>reach_squared: continue
		var covered: bool = rule.radius>=2. or offset.length_squared()<=225.
		if not covered:
			var bearing := offset.normalized()
			for direction: Vector2 in directions:
				if direction.dot(bearing)>=.72:
					covered=true
					break
		if covered and not light_manager.is_blocked(player,foe.position,1.15):
			if frost > 0.:
				chill(foe, frost * .01, .7)
			if brand > 0.:
				foe.lamp_brand_left = maxf(foe.lamp_brand_left, (1. + skill("lamp_brand")) if skill("lamp_brand") > 0 else 1.5)
				foe.lamp_brand_dps = maxf(foe.lamp_brand_dps, brand)

func chill(foe, fraction: float, duration: float) -> void:
	if foe.chill_left <= 0. or fraction >= foe.chill_fraction:
		foe.chill_fraction = fraction
		foe.chill_left = duration

func reachable_target(foe, origin: Vector2) -> bool:
	return not foe.removed and (foe.kind != combat.Enemy.SHADE or foe.lit) and not light_manager.is_blocked(origin, foe.position)

func shoot_spark() -> bool:
	var origin := player
	var reach := 215. if skill("spark") >= 2 else 155.
	var hits := {}
	var jumps := 1 + int(skill("spark") >= 3) + int(skill_value("spark_chain"))
	for i in jumps:
		var nearest = null
		var best := reach * reach
		for foe in combat.enemies:
			var dist: float = origin.distance_squared_to(foe.position)
			if dist < best and not hits.has(foe) and reachable_target(foe, origin):
				nearest = foe
				best = dist
		if nearest == null:
			break
		hits[nearest] = true
		combat.add_shot(origin, nearest.position, Color("#ffc377"), .21)
		origin = nearest.position
		combat.damage_enemy(nearest, (24. if i == 0 else 18.) * (1.+.05*skill("spark_temper")), true)
		reach = 100.
	if hits.is_empty():
		return false
	var burst := skill_value("spark_burst")
	if burst > 0.:
		combat.add_ring(origin, 65., Color("#ffb774"), .36)
		for foe in combat.enemies:
			if origin.distance_squared_to(foe.position) <= 65.**2 and reachable_target(foe, origin):
				combat.damage_enemy(foe, burst, true)
	return true

func dash_sweep(start: Vector2, end: Vector2) -> void:
	if skill("step") < 3 or start.is_equal_approx(end):
		return
	for foe in combat.enemies:
		var contact := Geometry2D.get_closest_point_to_segment(foe.position, start, end)
		if dash_hits.has(foe) or contact.distance_squared_to(foe.position) > (20.+foe.radius)**2 or not reachable_target(foe, contact):
			continue
		if dash_hits.is_empty():
			oil = minf(100., oil + skill_value("step_oil"))
		dash_hits[foe] = true
		combat.add_shot(start, foe.position, Color("#bbd9c9"), .20)
		combat.damage_enemy(foe, (18.+skill_value("step_edge"))*(1.+.05*skill("step_temper"))*(1.40 if "嗜血断刃" in run.relics else 1.))


func near_machine() -> bool:
	if not night or not manifest.has("industry"): return false
	var slot = combat.towers[0]
	return slot.level>0 and slot.health>0 and player.distance_to(slot.position)<stage.campaign.HAND_REACH

func machine_lane() -> int:
	if manifest.get("industry","")=="clutch": return 0
	var dir0 := player.direction_to(paths[0][0])
	var dir1 := player.direction_to(paths[1][0])
	return int(aim.dot(dir1)>aim.dot(dir0))

func machine_hint() -> String:
	if machine_wait>0.: return "机关回息  %d 秒"%ceili(machine_wait)
	return "R  向%s窑道鼓风 · 3 余烬"%["西南" if machine_lane()==0 else "东北"] if manifest.industry=="bellows" else "R  接合水轮 · 回拖粮链"

func operate_industry() -> bool:
	if not near_machine(): return false
	if machine_wait>0.: return true
	var hot: bool = manifest.industry=="bellows"
	if hot and not run.spend_embers(3):
		announce("窑口缺燃料 · 需要 3 余烬")
		return true
	machine_active = 2.8
	machine_wait = 11.
	channel = machine_lane()
	work_pulse = 0.
	play_cue("burn" if hot else "wall")
	announce("热浪沿窑道涌出" if hot else "水轮咬合，粮链开始回拖")
	return true

func _step_machine(delta: float) -> void:
	machine_wait = maxf(0.,machine_wait-delta)
	if machine_active<=0.: return
	machine_active -= delta
	work_pulse -= delta
	if work_pulse>0.: return
	work_pulse = .2
	var route: PackedVector2Array = paths[channel]
	var hot: bool = manifest.industry=="bellows"
	var tint := Color("#f29a47" if hot else "#89bcbb")
	for i in range(0,route.size()-1,8):
		combat.add_shot(route[mini(i+8,route.size()-1)],route[i],tint,.23)
	for foe in combat.enemies:
		if foe.removed or (not hot and foe.kind==combat.Enemy.MOTH): continue
		var nearest_distance := INF
		var upstream := Vector2.ZERO
		for i in range(route.size()-1):
			var nearest := Geometry2D.get_closest_point_to_segment(foe.position,route[i],route[i+1])
			var distance := nearest.distance_squared_to(foe.position)
			if distance<nearest_distance:
				nearest_distance=distance
				upstream=route[i+1].direction_to(route[i])
		if nearest_distance>72.**2: continue
		if hot:
			foe.burned=maxf(foe.burned,2.)
			combat.damage_enemy(foe,9.,true)
		else:
			foe.position = combat.move_in_world(foe.position,upstream*17.,foe.radius)
			foe.rooted = .36
