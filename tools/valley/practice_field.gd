extends "res://scripts/valley/ValleyVigilField.gd"
## Real field combat on a level, rehearsable court. Each station owns its own clock.
const Enemy := preload("res://scripts/entities/EnemyController.gd")
const Sites := preload("res://scripts/valley/ValleyVigilSites.gd")
const STATIONS := [
	[Enemy.CRAWLER,"fallen_king",false], [Enemy.SHADE,"fallen_king",false],
	[Enemy.MOTH,"fallen_king",false], [Enemy.COLOSSUS,"ossuary_hunt",false],
	[Enemy.HEXER,"charcoal_kilns",false], [Enemy.BELL,"sandstone",false],
	[Enemy.COLOSSUS,"ossuary_hunt",true], [Enemy.BELL,"sandstone",true],
	[Enemy.SHADE,"root_keep",true], [Enemy.HERALD,"obsidian_wall",true],
]
const FLOOR_Y := 24.0
const WAKE_RADIUS := 188.0
const RESPAWN_TIME := 1.0
var homes: Array[Vector2] = []
var occupants: Array[Node2D] = []
var respawn_left: Array[float] = []
var titles: Array[String] = []

func prepare(owner_stage: Node3D) -> void:
	configure(owner_stage,Sites.CAMPS[0])
	manifest.sites = []
	manifest.erase("crystals")
	xz_origin = Vector2.ZERO
	for i in STATIONS.size():
		var home := Vector2((i % 5 - 2) * 320., -212. if i < 5 else 212.)
		homes.append(home)
		paths.append(PackedVector2Array([home, Vector2(home.x,0.)]))
		occupants.append(null)
		respawn_left.append(-1.)
	navigation.setup(self)

func spawn_route(lane: int, _radius: float, _flying: bool, _siege := false, _lateral := 0.0) -> PackedVector2Array:
	return paths[clampi(lane, 0, paths.size() - 1)]

func find_motion_path(from: Vector2, to: Vector2, _radius: float, _airborne := false) -> PackedVector2Array:
	return PackedVector2Array([from, to])

func assault_path(from: Vector2, _lane: int, _radius: float, _siege := false) -> PackedVector2Array:
	return PackedVector2Array([from, player])

func start_drill() -> void:
	fire_point = Vector2(2000,2000)
	fire_hp = 0.
	night = true
	lantern_on = true
	combat.enemy_felled.connect(_vacate)
	combat.moth_contact.connect(func(_at,_dir,_where,foe): _vacate(foe))
	for i in STATIONS.size(): spawn_station(i)
	refresh_lights()

func spawn_station(index: int) -> void:
	if is_instance_valid(occupants[index]) and not occupants[index].removed: return
	# Reuse the authored wave's boss promotion, armour, health and default scaling.
	var spec: Array = STATIONS[index]
	var site: Dictionary = Sites.CAMPS[Sites.index_of(spec[1])]
	var previous := manifest
	manifest = site
	biome = site.biome
	elite = site.get("elite", false)
	var foe_before: int = combat.enemies.size()
	stage_boss_spawned = false
	spawner.cursor = 0
	spawner.schedule.assign([[0.,spec[0],index,spec[2]]])
	scheduled_spawn(spec[0], index)
	manifest = previous
	biome = 0
	elite = false
	if foe_before == combat.enemies.size(): return
	var foe = combat.enemies.back()
	foe.receipt = ""
	foe.reward = Vector2i.ZERO
	foe.position = homes[index]
	foe.facing = Vector2.DOWN if index < 5 else Vector2.UP
	foe.set_meta("practice_station",index)
	occupants[index] = foe
	respawn_left[index] = -1.
	if titles.size() == index:
		titles.append(Enemy.NAMES[foe.kind] if foe.boss_title.is_empty() else foe.boss_title.get_slice(" · ",1))

func _vacate(foe: Node2D) -> void:
	var index := int(foe.get_meta("practice_station",-1))
	if index >= 0 and occupants[index] == foe:
		occupants[index] = null
		respawn_left[index] = RESPAWN_TIME

func floor_at(at: Vector2,height := 0.) -> Vector3:
	return Vector3(at.x / UNITS,FLOOR_Y + height,at.y / UNITS)

func teaching_watch() -> bool:
	return false

func record_defeat(foe, _amount: int) -> void:
	arsenal.shatter(foe)

func hurt_fire(_amount: float,_enemy_hit := false) -> void:
	pass

func watcher_fell() -> void:
	combat.player_hp = combat.player_hp_max
	combat.player_sys.safety_grace = 1.

func step_guard(delta: float) -> void:
	clock += delta
	night_age += delta
	player = field_point(stage.walker.global_position)
	still = still + delta if player.distance_squared_to(previous_player)<.16 else 0.
	previous_player = player
	oil = 100.
	for i in homes.size():
		if respawn_left[i] >= 0.:
			respawn_left[i] -= delta
			if respawn_left[i] <= .000001: spawn_station(i)
		var foe = occupants[i]
		if not is_instance_valid(foe): continue
		if homes[i].distance_squared_to(player) > WAKE_RADIUS * WAKE_RADIUS:
			# The field still evaluates damage, light, frost and every hit reaction.
			# Only locomotion and offensive decisions wait for a nearby watcher.
			foe.hit_hold = maxf(foe.hit_hold,delta)
			foe.tell = 0.
			foe.attack_target = Enemy.TARGET_NONE
			foe.acting = false
			foe.position = foe.position.move_toward(homes[i],delta * 118.)
		else:
			foe.path = PackedVector2Array([foe.position, player])
			foe.waypoint = 1
	# The herald keeps its real summons in combat. Leaving its station clears the adds.
	for minion in combat.enemies:
		if minion.has_meta("practice_station") or minion.removed: continue
		var home := homes[minion.lane]
		if not is_instance_valid(occupants[minion.lane]) or home.distance_to(player) > WAKE_RADIUS:
			minion.removed = true
		else:
			minion.reward = Vector2i.ZERO
			minion.path = PackedVector2Array([minion.position, player])
			minion.waypoint = 1
	_advance_skills(delta)
	arsenal.advance(delta)
	refresh_lights()
	combat.tick(delta)
