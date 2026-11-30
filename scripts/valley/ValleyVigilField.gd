extends "res://scripts/battle/BattleLevel.gd"

signal report(message: String)
signal vigil_finished(won: bool)
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const River := preload("res://scripts/valley/ValleyWater.gd")
const NativeLight := preload("res://scripts/valley/ValleyVigilLight.gd")
const UNITS := 40.0
const WATCH_LENGTH := {"fallen_king":100., "ossuary_hunt":120., "sandstone":135., "root_keep":150.,
	"high_bridge":165., "obsidian_wall":180., "wreck":115., "wood_outpost":130., "snow_stele":150.}
const BOW_READY := 49.
const FIRST_WATCH := [[1,0,0],[10,0,0],[17,0,0],
	[29,1,1],[36,1,1],[43,0,0],
	[50,0,2],[55,1,1],[61,0,2],[65,0,0],
	[72,1,1],[76,0,2],[82,0,0],[87,1,1],[91,0,2]]
var watch_length := 100.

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
var capture := {}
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
	combat.enemy_slain.connect(on_enemy_slain)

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
	var index := posmod(lane+run.cycle-1,paths.size())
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
	capture = {"embers":run.embers,"bone":run.bone,"fire":fire_hp,"oil":oil,"hp":combat.player_hp,
		"kills":combat.enemy_sys.kills,"xp":combat.enemy_sys.xp,"crossing":detour_open,"crystals":crystals.duplicate(true)}
	capture.perks = perks.duplicate()
	capture.rank = Vector3i(night_rank,rank_previous,rank_target)
	capture.hp_max = combat.player_hp_max
	var installations: Array[Dictionary] = []
	for slot in combat.towers:
		installations.append({"kind":slot.kind,"level":slot.level,"health":slot.health,"max_health":slot.max_health,"lit":slot.lit})
	capture.towers = installations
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
		var last_spawn: float = spawner.schedule.back()[0]
		for arrival in spawner.schedule:
			arrival[0] = float(arrival[0])*(watch_length-10.)/last_spawn
			if number == 1 and not elite and arrival[2] == 2 and arrival[0] < watch_length*.48:
				arrival[2] = 0
	play_cue("wave")

func teaching_watch() -> bool:
	return manifest.id == "fallen_king" and run.cycle == 1

func mist_strength() -> float:
	if biome != 0:
		return 0.
	return smoothstep(0.,2.5,8.-weather_left)*smoothstep(0.,2.5,weather_left)

func light_radius_scale() -> float:
	return 1.-.30*mist_strength() if biome == 0 else super.light_radius_scale()

func restore_guard() -> void:
	if capture.is_empty():
		return
	combat.clear_enemies()
	combat.effects_layer.effects.clear()
	combat.effects_layer.spirits.clear()
	combat.enemy_sys.kills = capture.kills
	combat.enemy_sys.xp = capture.xp
	combat.player_sys.reset_cooldowns()
	combat.player_hp_max = capture.hp_max
	combat.player_hp = capture.hp
	perks = capture.perks.duplicate()
	night_rank = capture.rank.x
	rank_previous = capture.rank.y
	rank_target = capture.rank.z
	run.embers = capture.embers
	run.bone = capture.bone
	fire_hp = capture.fire
	oil = capture.oil
	detour_open = capture.crossing
	hazards.bridge_cooldown = 0.
	crystals.assign(capture.crystals.duplicate(true))
	for i in capture.towers.size():
		var slot = combat.towers[i]
		var saved: Dictionary = capture.towers[i]
		if saved.level <= 0:
			slot.clear()
		else:
			slot.install(saved.kind,saved.level,saved.max_health)
			slot.health = saved.health
			slot.lit = saved.lit
	night = false
	ended = false
	refresh_lights()

func _physics_process(delta: float) -> void:
	step_guard(delta)

func step_guard(delta: float) -> void:
	if paused or ended:
		return
	clock += delta
	player = field_point(stage.walker.global_position)
	still = still+delta if player.distance_squared_to(previous_player)<.16 else 0.
	previous_player = player
	if night:
		var prior_age := night_age
		delta = minf(delta,maxf(0.,watch_length-night_age))
		night_age = minf(watch_length,night_age+delta)
		tick_environment(delta)
		hurt_fire(delta*18./watch_length)
		if ended:
			return
		if night_age >= watch_length:
			finish_guard(true)
			return
		spawner.release(night_age,func(kind: int,lane: int): combat.spawn(kind,lane))
		if teaching_watch():
			if prior_age < 29. and night_age >= 29.:
				announce("苔桥有暗影 · 引到灯盆前显形" if combat.towers[2].lit else "苔桥有暗影 · 用手里的提灯照它")
			elif prior_age < BOW_READY and night_age >= BOW_READY:
				announce("旧弩床已上弦 · 把敌人引进光里" if combat.towers[1].level > 0 else "西路与桥口同时来敌 · 提灯迎战")
		if manifest.has("echo_origin"):
			_step_echo(delta)
		if lantern_on:
			oil = maxf(0.,oil-.58*delta*(.70 if "灯油石瓶" in run.relics else 1.))
			lantern_on = oil > 0.
	refresh_lights()
	combat.tick(delta)
	if player.distance_squared_to(field_point(stage.walker.global_position)) > 12. ** 2:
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

func finish_guard(won: bool) -> void:
	if ended:
		return
	ended = true
	night = false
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
		var lamp := {"position":player,"radius":152.*radius_scale*rule.radius*(1.+.16*perks.lamp),"energy":.70,"height":1.15}
		if rule.radius < 2.:
			lamp.aim = aim
		sources.append(lamp)
	for source in combat.light_sources():
		var copy: Dictionary = source.duplicate()
		copy.radius *= radius_scale
		sources.append(copy)
	combat.refresh_links()
	light_manager.set_sources(sources,combat.light_links())
