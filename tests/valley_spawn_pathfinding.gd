extends SceneTree

const Enemy := preload("res://scripts/entities/EnemyController.gd")
const River := preload("res://scripts/valley/ValleyWater.gd")
var world
var field
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)

func run() -> void:
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	field = world.campaign.current
	await physics_frame
	for test in [test_spawns, test_closed_entrance, test_navigation, test_targets, test_moths, test_water, test_mill_bridge, test_bridge, test_all_camps, test_northern_herald, test_root_keep_retry]:
		check(await test.call() == true, "%s finished" % test.get_method())
	world.queue_free()
	await process_frame
	print("Valley enemy spawning and navigation: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)

func focus_camera(at: Vector2) -> void:
	world.focus = field.floor_at(at)
	world.update_camera(0.0)

func check_hidden(foe: Enemy, label: String, at := Vector2.INF) -> void:
	check(foe != null, label + " spawned")
	if not foe:
		return
	if not at.is_finite():
		at = foe.position
	for camera: Camera3D in [world.camera, world.guide_camera]:
		var screen := camera.get_viewport().get_visible_rect().grow(field.SPAWN_MARGIN)
		var point: Vector3 = field.floor_at(at)
		check(camera.is_position_behind(point) or not screen.has_point(camera.unproject_position(point)), label + " outside camera margin")
	check(field.light_manager.strength_at(at) <= 0.0, label + " in darkness")
	check(River.depth_at(field.floor_at(at)) <= River.WADE_LIMIT and field.navigation.walkable(at, foe.radius), label + " on clear ground")

func test_spawns() -> bool:
	field.begin_guard(1)
	var entry: Vector2 = field.enemy_path(0)[0]
	focus_camera(entry)
	for tick in 26:
		field.step_guard(1.0 / 60.0)
	check(field.combat.enemies.size() == 3, "All three scheduled tutorial crawlers entered")
	for foe: Enemy in field.combat.enemies:
		check_hidden(foe, "tutorial vanguard", foe.path[0])
		check(foe.lane == 0 and foe.position.normalized().dot(entry.normalized()) > 0.8, "Vanguard extrapolates along the western road")
	field.combat.clear_enemies()
	focus_camera(Vector2.ZERO)
	var sources: Array[Dictionary] = [{"position":entry, "radius":220.0, "ignore_occlusion":true}]
	var links: Array[Dictionary] = []
	field.light_manager.set_sources(sources, links)
	check(field.light_manager.strength_at(entry) > 0.0 and field.outside_spawn_view(entry), "Authored entry is offscreen but illuminated")
	var boss: Enemy = field.combat.spawn(Enemy.HERALD, 0)
	check_hidden(boss, "lit entry replacement")
	if not boss:
		return false
	boss.position = Vector2.ZERO
	boss.special = 0.0
	field.combat.enemy_sys.herald_cycle(boss, 0.01)
	check(field.combat.enemies.size() == 3, "Herald summoned two crawlers")
	for foe: Enemy in field.combat.enemies:
		if foe != boss:
			check_hidden(foe, "herald minion")
	var moth: Enemy = field.combat.spawn(Enemy.MOTH, 0)
	check_hidden(moth, "moth")
	field.combat.clear_enemies()
	# The atlas covers the entire camp. Keep the receipt pending and retry
	# after returning to field view, including on the first tutorial beat.
	field.begin_guard(1)
	world.set_atlas_open(true)
	field.step_guard(0.42)
	check(field.spawner.cursor == 0 and field.combat.count_enemies() == 0, "No legal cell defers the wave without consuming a receipt")
	world.set_atlas_open(false)
	focus_camera(Vector2.ZERO)
	field.step_guard(1.01)
	check(field.spawner.cursor == 3 and field.combat.count_enemies() == 3, "Deferred tutorial wave retries exactly once")
	field.combat.clear_enemies()
	field.night = false
	return true

func test_closed_entrance() -> bool:
	# An offscreen, dark patch on the opposite side of camp cannot replace
	# the assigned road, even if the patch is otherwise valid for spawning.
	var nav = field.navigation
	var original: Rect2i = nav.region
	nav.region = Rect2i(0, -3, 15, 7)
	nav.invalidate_terrain()
	focus_camera(Vector2(-950, 40))
	var empty: Array[Dictionary] = []
	field.light_manager.set_sources(empty, empty)
	var other_side := Vector2(192, 0)
	check(field.outside_spawn_view(other_side) and nav.walkable(other_side, 8.0), "Opposite camp side would otherwise allow spawning")
	check(field.combat.spawn(Enemy.MOTH, 0) == null, "Unavailable west entrance defers spawning on the opposite side")
	nav.region = original
	nav.invalidate_terrain()
	focus_camera(Vector2.ZERO)
	field.combat.clear_enemies()
	return true

func add_box(at: Vector2, size: Vector3, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	body.add_child(shape)
	body.position = field.floor_at(at, 0.75)
	body.rotation.y = yaw
	world.add_child(body)
	return body

func route_crosses_rail(start: Vector2, route: PackedVector2Array, radius: float) -> bool:
	var prior := start
	for p in route:
		if field.navigation.wall_on_segment(prior, p, radius) >= 0:
			return true
		prior = p
	return false

func test_navigation() -> bool:
	# Use a flag span with clear ground on both sides.
	var index: int = field.ring_slot_indices[2]
	var slot = field.combat.towers[index]
	var rail: Vector2 = slot.position
	var outward := rail.normalized()
	var a := rail + outward * 84.0
	var b := rail - outward * 72.0
	var yaw: float = field.manifest.sites[index][5]
	var route: PackedVector2Array = field.find_motion_path(a, b, 10.0)
	check(route == PackedVector2Array([b]), "Open terrain pulls to one straight segment")
	var block := add_box(rail, Vector3(2.4, 4.0, 0.55), yaw)
	await physics_frame
	field.navigation.invalidate_terrain()
	route = field.find_motion_path(a, b, 10.0)
	check(route.size() >= 2 and route[-1].is_equal_approx(b), "Layer-1 obstacle produces a complete detour")
	var nav = field.navigation
	nav.invalidate_terrain()
	var map = nav.map_for(Enemy.INFANTRY_RADIUS)
	for _cell in nav.region.get_area():
		nav.warm_walkability(Enemy.INFANTRY_RADIUS)
		if map.warm_cursor == nav.region.get_area():
			break
	check(map.warm_cursor == nav.region.get_area() and map.sampled.is_empty(), "Daytime warmup records terrain without expanding the active search grid")
	check(field.find_motion_path(a, b, Enemy.INFANTRY_RADIUS) == route, "Warmed terrain keeps the same obstacle detour")
	var pursuit: Enemy = field.combat.spawn(Enemy.CRAWLER, 0)
	if not pursuit:
		return false
	pursuit.position = a
	field.player = b
	field.combat.damage_enemy(pursuit, 1.0, false, false, true)
	for i in 360:
		field.combat.enemy_sys.step_enemy(pursuit, 1.0 / 60.0)
		if pursuit.attack_target == Enemy.TARGET_PLAYER:
			break
	check(pursuit.objective == Enemy.TARGET_PLAYER and pursuit.attack_target == Enemy.TARGET_PLAYER, "A provoked crawler follows the detour into attack range")
	field.combat.clear_enemies()
	var prior := a
	for p in route:
		var ray := PhysicsRayQueryParameters3D.create(field.floor_at(prior, 0.55), field.floor_at(p, 0.55), 1, [world.walker.get_rid()])
		check(world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "Smoothed segment stays outside solid geometry")
		prior = p
	block.free()
	await physics_frame
	field.navigation.invalidate_terrain()
	slot.install("barricade", 1, 2.0)
	world.campaign.works[0].sync()
	await physics_frame
	route = field.find_motion_path(a, b, 10.0)
	check(not route.is_empty() and not route_crosses_rail(a, route, 10.0), "A nearby opening beats breaching an isolated ring rail")
	var side: Vector2 = slot.rail_half_span.normalized()
	var wall_normal := side.orthogonal()
	var defender := Enemy.new()
	defender.position = rail + wall_normal * 13.0
	field.player = rail - wall_normal * 13.0
	var hp_before: float = field.combat.player_hp
	field.combat.enemy_sys.step_camp_walker(defender, 0., 0.02)
	check(defender.attack_target != Enemy.TARGET_PLAYER, "The adjacent watcher behind a solid wall cannot trigger a direct attack")
	field.combat.enemy_sys.prepare_enemy_attack(defender, Enemy.TARGET_PLAYER, field.player)
	field.combat.enemy_sys.update_enemy_attack(defender, 0.4)
	check(field.combat.player_hp == hp_before, "A blocked swing cannot hit through an intact wall at impact")
	defender.free()
	var attacker := Enemy.new()
	attacker.radius = 10.
	attacker.power = 1.
	attacker.position = rail + outward * 23.
	field.player = attacker.position - outward * 18.
	var fire_before: float = field.fire_hp
	field.combat.enemy_sys.step_camp_walker(attacker, attacker.speed, .02)
	check(attacker.attack_target == Enemy.TARGET_WALL and attacker.attack_slot == index,
		"A ground enemy in reach of the blocking rail hits it even with a watcher beside it")
	field.combat.enemy_sys.update_enemy_attack(attacker, .4)
	check(slot.health < 2. and field.fire_hp == fire_before and field.combat.player_hp == hp_before,
		"The blocking rail takes the hit while the watcher and hearth keep their health")
	attacker.tell = 0.0
	attacker.attack_pose = 0.0
	attacker.attack_target = Enemy.TARGET_NONE
	attacker.cooldown = 0.0
	field.player = attacker.position + outward * 18.0
	field.night = true
	field.combat.player_hp = field.combat.player_hp_max
	field.combat.player_sys.safety_grace = 0.0
	hp_before = field.combat.player_hp
	fire_before = field.fire_hp
	field.combat.enemy_sys.step_camp_walker(attacker, attacker.speed, .02)
	check(attacker.attack_target == Enemy.TARGET_PLAYER, "A wall attacker retargets a visible player on its side of the rail")
	field.combat.enemy_sys.update_enemy_attack(attacker, .5)
	check(field.combat.player_hp < hp_before and field.fire_hp == fire_before,
		"A retargeted attacker damages the player instead of the hearth")
	attacker.free()
	slot.install("barricade", 1, 2.)
	var wall_center: float = slot.rail_half_span.length() + 4.0 * field.UNITS - 3.0
	var left := add_box(rail + side * wall_center, Vector3(8.0, 5.0, 0.62), yaw)
	var right := add_box(rail - side * wall_center, Vector3(8.0, 5.0, 0.62), yaw)
	await physics_frame
	field.navigation.invalidate_terrain()
	route = field.find_motion_path(a, b, 10.0)
	check(not route.is_empty() and not route_crosses_rail(a, route, 10.0), "A long but open detour still takes precedence over attacking a rail")
	var foe: Enemy = field.combat.spawn(Enemy.COLOSSUS, 0)
	if not foe:
		return false
	foe.position = a
	foe.route_revision = -1
	foe.cooldown = 0
	field.player = Vector2(5000, 5000)
	# Confine the approach so the two permanent obstacles meet its boundaries.
	var original: Rect2i = field.navigation.region
	field.navigation.region = Rect2i(field.navigation.cell_at(a), Vector2i.ONE).expand(field.navigation.cell_at(field.fire_point)).grow(2)
	field.navigation.invalidate_terrain()
	route = field.find_motion_path(a, b, foe.radius)
	check(not route.is_empty() and route_crosses_rail(a, route, foe.radius), "A sealed corridor yields a route to the blocking rail")
	for i in 580:
		field.combat.enemy_sys.step_enemy(foe, 1.0 / 60.0)
		if slot.level == 0:
			break
	check(slot.level == 0, "A walker physically reaches and destroys the blocking fence")
	route = field.find_motion_path(a, b, 10.0)
	check(route == PackedVector2Array([b]), "Destruction immediately restores the straight route")
	field.navigation.region = original
	world.campaign.works[0].sync()
	field.combat.clear_enemies()
	left.free()
	right.free()
	await physics_frame
	field.navigation.invalidate_terrain()
	return true

func test_targets() -> bool:
	var system = field.combat.enemy_sys
	var foe: Enemy = field.combat.spawn(Enemy.CRAWLER, 0)
	if not foe:
		return false
	var at := Vector2(-560, -40)
	foe.position = at
	field.player = at + Vector2.RIGHT * 500.0
	system.step_camp_walker(foe, 0, 0.6)
	check(foe.objective == Enemy.TARGET_FIRE, "Distant watcher leaves the hearth as objective")
	field.player = at + Vector2.RIGHT * 150.0
	system.step_camp_walker(foe, 0, 0.6)
	check(foe.objective == Enemy.TARGET_PLAYER, "Crawler acquires a reachable nearby watcher without taking damage")
	for distance in [185.0, 171.0, 190.0, 176.0]:
		field.player = at + Vector2.RIGHT * distance
		system.step_camp_walker(foe, 0, 0.6)
		check(foe.objective == Enemy.TARGET_PLAYER, "Alert-boundary oscillation preserves pursuit")
	field.player = at + Vector2.RIGHT * 350.0
	system.step_camp_walker(foe, 0, 0.6)
	check(foe.objective == Enemy.TARGET_FIRE, "Breaking the leash resumes assault")
	field.player = at + Vector2.RIGHT * 100.0
	system.step_camp_walker(foe, 0, 0.6)
	check(foe.objective == Enemy.TARGET_PLAYER, "A visible player immediately reacquires a crawler")
	for kind in [Enemy.SHADE, Enemy.COLOSSUS, Enemy.HEXER, Enemy.BELL]:
		foe.kind = kind
		foe.boss_title = "测试首领" if kind == Enemy.COLOSSUS else ""
		foe.position = at
		foe.objective = Enemy.TARGET_FIRE
		foe.route_revision = -1
		foe.decision_left = 0.0
		foe.target_lock = 0.0
		foe.aggro_player = 0.0
		system.step_camp_walker(foe, 0, 0.6)
		check(foe.objective == Enemy.TARGET_PLAYER, "%s prioritizes a visible player" % system.get_def(kind).display_name)
	foe.boss_title = ""
	foe.position = at
	foe.objective = Enemy.TARGET_PLAYER
	foe.route_revision = -1
	foe.decision_left = 0.0
	field.player = Vector2(5000, 5000)
	system.step_camp_walker(foe, 0, 0.6)
	check(foe.objective == Enemy.TARGET_FIRE and not foe.path.is_empty() and foe.path[-1].is_equal_approx(field.fire_point), "Losing sight restores the assault route")
	foe.kind = Enemy.CRAWLER
	foe.position = Vector2.LEFT * 34.0
	field.player = foe.position + Vector2.RIGHT * 60.0
	foe.aggro_player = 5.5
	system.step_camp_walker(foe, 0, 1.2)
	check(foe.objective == Enemy.TARGET_PLAYER, "A nearby watcher defending the hearth takes priority")
	foe.cooldown = 0.
	field.player = foe.position + Vector2.RIGHT * 20.0
	system.step_camp_walker(foe, 0, 0.01)
	check(foe.attack_target == Enemy.TARGET_PLAYER, "A walker actually strikes the watcher in reach by the hearth")
	foe.tell = 0.
	foe.attack_target = Enemy.TARGET_NONE
	# Repelling a swing in progress must also protect the fire on impact.
	foe.position = field.fire_point + Vector2.LEFT * 16.0
	system.prepare_enemy_attack(foe, Enemy.TARGET_FIRE, field.fire_point)
	foe.position += Vector2.LEFT * 60.0
	var fire_before: float = field.fire_hp
	system.update_enemy_attack(foe, 0.5)
	check(field.fire_hp == fire_before, "A repelled attacker cannot hit the hearth from outside its reach")
	foe.attack_pose = 0.0
	# Put the player inside an actual layer-1 obstacle.
	foe.position = at
	field.player = at + Vector2.RIGHT * 110.0
	var box := add_box(field.player, Vector3(1.8, 4, 1.8))
	await physics_frame
	system.step_camp_walker(foe, 0, 1.2)
	check(foe.objective == Enemy.TARGET_FIRE, "Unreachable watcher cannot draw aggro")
	box.free()
	# A long solid wall leaves a possible but prohibitively long chase.
	foe.aggro_player = 0.0
	var partition := add_box(at.lerp(field.player, 0.5), Vector3(0.6, 5.0, 10.0))
	await physics_frame
	field.navigation.invalidate_terrain()
	var around: PackedVector2Array = field.find_motion_path(at, field.player, foe.radius)
	var length := 0.0
	var from := at
	for p in around:
		length += from.distance_to(p)
		from = p
	system.step_camp_walker(foe, 0, 1.2)
	check(length > 260.0 and foe.objective == Enemy.TARGET_FIRE, "Reachable watcher with an excessive detour loses to the hearth")
	partition.free()
	field.navigation.invalidate_terrain()
	field.combat.clear_enemies()
	return true

func test_moths() -> bool:
	field.night = true
	var bowl = field.combat.towers[2]
	bowl.install("brazier", 1, 100.0)
	var works = world.campaign.works[0]
	var basin: Dictionary = works.sites[2]
	works.sync()
	focus_camera(bowl.position)
	check(basin.flame.is_visible_in_tree() and basin.lamp.is_visible_in_tree()
		and world.camera.global_position.distance_to(basin.lamp.global_position) < basin.lamp.distance_fade_begin,
		"The repaired basin burns at full brightness in the field camera")
	field.lantern_on = true
	field.oil = 75.0
	field.combat.player_sys.safety_grace = 0.0
	var player_target: Vector2 = field.fire_point + Vector2.RIGHT * 310.0
	field.player = player_target
	var hunter := Enemy.new()
	hunter.kind = Enemy.MOTH
	hunter.speed = 96.0
	field.combat.add_child(hunter)
	field.lantern_on = false
	field.player = player_target
	hunter.position = field.player + Vector2.RIGHT * 8.0
	var player_before: float = field.combat.player_hp
	var hunter_fire: float = field.fire_hp
	field.combat.enemy_sys.move_moth(hunter, hunter.speed, .1)
	check(hunter.removed and field.combat.player_hp < player_before and field.fire_hp == hunter_fire,
		"A moth that sees the watcher prioritizes the player over camp lights")
	hunter.queue_free()
	field.lantern_on = true
	field.combat.player_sys.safety_grace = 0.0
	field.combat.player_hp = field.combat.player_hp_max
	var destinations := PackedVector2Array([bowl.position, player_target, field.fire_point])
	for i in destinations.size():
		field.player = player_target if i == 1 else Vector2(5000.0, 5000.0)
		var moth: Enemy = field.combat.spawn(Enemy.MOTH, 0)
		if not moth:
			return false
		moth.position = destinations[i] + Vector2.RIGHT * 8.0
		var fire_before: float = field.fire_hp
		var hp_before: float = field.combat.player_hp
		field.combat.enemy_sys.move_moth(moth, moth.speed, 1.0 / 60.0)
		check(moth.removed, "Moth reached its nearest light")
		match i:
			0:
				check(not bowl.lit and field.oil == 75.0, "Moth extinguished the nearest brazier")
				works.sync()
				check(not basin.flame.visible and not basin.lamp.visible, "Extinguishing the basin removes both flame and light")
			1: check(field.combat.player_hp < hp_before and field.oil == 75.0, "Moth hits the player before draining the lantern")
			2: check(field.fire_hp < fire_before, "Moth hit the nearest hearth")
	field.combat.clear_enemies()
	field.night = false
	return true

func test_water() -> bool:
	var mill = world.campaign.encounters[4]
	var bank := Vector2(0., 8. * mill.UNITS)
	var wet := Vector2.INF
	for x in range(0, -1450, -16):
		var p := Vector2(x, bank.y)
		if River.depth_at(mill.floor_at(p)) > River.WADE_LIMIT:
			wet = p
			break
	check(wet.is_finite(), "Watermill fixture contains a deep channel")
	if not wet.is_finite():
		return false
	check(mill.find_motion_path(bank, wet, 10.0).is_empty(), "Deep water cannot be a ground destination")
	var far_bank := Vector2.INF
	for x in range(roundi(wet.x) - 12, -1500, -12):
		var p := Vector2(x, wet.y)
		if mill.navigation.walkable(p, 10.0):
			far_bank = p
			break
	check(far_bank.is_finite(), "Both banks of the channel have a dry endpoint")
	if far_bank.is_finite():
		var path: PackedVector2Array = mill.find_motion_path(bank, far_bank, 10.0)
		check(path != PackedVector2Array([far_bank]), "Ground path cannot shortcut over intermediate deep water")
		var prior := bank
		var dry := true
		for p in path:
			var steps := maxi(1, ceili(prior.distance_to(p) / 5.0))
			for i in range(1, steps + 1):
				dry = dry and River.depth_at(mill.floor_at(prior.lerp(p, float(i) / steps))) <= River.WADE_LIMIT
			prior = p
		check(dry, "Every returned segment stays on dry or wadeable ground")
	check(mill.find_motion_path(bank, wet, 8.0, true) == PackedVector2Array([wet]), "Flying moths can cross the channel")
	return true

func test_mill_bridge() -> bool:
	var mill = world.campaign.encounters[4]
	var west: Vector2 = mill.to_field(mill.Layout.MILL_BRIDGE.front())
	var east: Vector2 = mill.to_field(mill.Layout.MILL_BRIDGE.back())
	var space = world.get_world_3d().direct_space_state
	for fraction: float in [.2, .5, .8]:
		for side: float in [-1.0, 0.0, 1.0]:
			var point := west.lerp(east, fraction) + west.direction_to(east).orthogonal() * side * float(mill.UNITS)
			var feet: Vector3 = mill.floor_at(point)
			var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * .25, feet - Vector3.UP * .25, 1)
			var hit: Dictionary = space.intersect_ray(ray)
			check(not hit.is_empty() and hit.collider.name == "BridgeAndFordCollision" and absf(hit.position.y - feet.y) < .04, "Enemy feet align to the physical timber deck across its width")
	for lane in mill.paths.size():
		var foe: Enemy = mill.combat.spawn(Enemy.COLOSSUS if lane == 1 else Enemy.CRAWLER, lane)
		if not foe: return false
		check(foe.position.x < west.x, "Ground lane %d starts on the far bank" % lane)
		var crossed_middle := false
		var on_bridge := true
		var previous := foe.position
		for point in foe.path:
			var steps := maxi(1, ceili(previous.distance_to(point) / mill.UNITS))
			for i in range(1, steps + 1):
				var at := previous.lerp(point, float(i) / steps)
				if at.x < west.x + mill.UNITS or at.x > east.x - mill.UNITS: continue
				crossed_middle = true
				var deck := Geometry2D.get_closest_point_to_segment(at, west, east)
				on_bridge = on_bridge and deck.distance_to(at) < mill.Layout.MILL_BRIDGE_HALF_WIDTH * mill.UNITS
			previous = point
		check(crossed_middle and on_bridge, "The real spawn route crosses the timber deck on lane %d" % lane)
		if lane == 0:
			mill.player = mill.fire_point
			var clutch: Vector2 = mill.to_field(mill.manifest.mill_intake)
			for tick in 900:
				mill.combat.enemy_sys.step_camp_walker(foe, foe.speed, .1)
				if foe.position.x > clutch.x + mill.UNITS: break
			check(foe.position.x > clutch.x and foe.position.x < east.x, "A walking attacker reaches the wheel on the bridge deck")
			var before := foe.position
			mill.machine_active = 1.
			mill.work_pulse = 0.
			mill._step_machine(.02)
			check(foe.position.x < before.x and foe.rooted > 0., "The active wheel pulls the attacker back toward the far bank")
	mill.combat.clear_enemies()
	return true

func test_bridge() -> bool:
	for i in [5, 6]:
		var camp = world.campaign.encounters[i]
		if camp.manifest.has("lever"):
			var marching: Enemy = camp.combat.spawn(Enemy.CRAWLER, 1)
			if not marching:
				return false
			var before := marching.position
			check(camp.toggle_crossing(), "Root keep lever switches roads")
			world.campaign.works[i].sync()
			camp.player = Vector2(5000, 5000)
			camp.combat.enemy_sys.step_camp_walker(marching, 0, 0.01)
			check(marching.position == before and not marching.path.is_empty() and marching.path[-1].is_equal_approx(camp.fire_point)
				and marching.route_revision == camp.navigation.revision, "An enemy already marching replans from its position after lever use")
		var lane := 1 if i == 5 else 0
		var foe: Enemy = camp.combat.spawn(Enemy.CRAWLER, lane)
		if not foe:
			return false
		var road: PackedVector2Array = camp.enemy_path(lane)
		check(foe.lane == lane and foe.position.is_equal_approx(road[0]), "Clear authored bridgehead or redirected entry has priority")
		camp.combat.clear_enemies()
	return true


func test_all_camps() -> bool:
	world.zoom_size = world.MAX_ZOOM
	for camp in world.campaign.encounters:
		world.focus = camp.floor_at(camp.fire_point)
		world.update_camera(0.0)
		camp.player = camp.fire_point
		camp.refresh_lights()
		for lane in camp.paths.size():
			var kind := Enemy.COLOSSUS if lane == 1 else Enemy.CRAWLER
			var foe: Enemy = camp.combat.spawn(kind, lane)
			check(foe != null, "%s lane %d has a ground spawn at maximum zoom" % [camp.manifest.id, lane])
			if foe:
				check(camp.outside_spawn_view(foe.position) and camp.light_manager.strength_at(foe.position) <= 0
					and foe.path[-1].is_equal_approx(camp.fire_point), "%s lane %d enters from darkness with a route to the hearth" % [camp.manifest.id, lane])
		camp.combat.clear_enemies()
	return true

func test_northern_herald() -> bool:
	world.campaign.select_site(7)
	field = world.campaign.current
	focus_camera(Vector2.ZERO)
	for tier in 3:
		world.campaign.hard_mode = tier >= 1
		world.campaign.extreme_mode = tier == 2
		field.begin_guard(1)
		var rows: Array = field.spawner.schedule
		field.spawner.cursor = rows.find_custom(func(row): return row[1] == Enemy.HERALD)
		var row: Array = rows[field.spawner.cursor]
		if not field.scheduled_spawn(row[1], row[2]): return false
		var boss: Enemy = field.combat.enemies.back()
		var start := boss.position
		field.player = start + Vector2(120, 0)
		boss.decision_left = 0.0
		field.combat.enemy_sys.step_camp_walker(boss, 0, 0.04)
		check(boss.objective == Enemy.TARGET_PLAYER, "Northern herald prioritizes a visible player on tier %d" % tier)
		# The player runs out along the same approach, then changes direction.
		for offset: Vector2 in [Vector2(120, 0), Vector2(0, 135)]:
			field.player = start + offset
			var before := boss.position.distance_to(field.player)
			for tick in 45:
				field.combat.enemy_sys.step_camp_walker(boss, boss.speed, 1.0 / 30.0)
			check(boss.objective == Enemy.TARGET_PLAYER and boss.position.distance_to(field.player) < before - 5, "Herald follows the moving player on tier %d" % tier)
		field.player = boss.position + Vector2(4, 0)
		boss.cooldown = 0
		boss.tell = 0.0
		boss.attack_pose = 0.0
		boss.attack_target = Enemy.TARGET_NONE
		field.combat.player_hp = field.combat.player_hp_max
		field.combat.player_sys.safety_grace = 0.0
		var hp_before: float = field.combat.player_hp
		var fire_before: float = field.fire_hp
		field.combat.enemy_sys.step_camp_walker(boss, boss.speed, 0.04)
		check(boss.attack_target == Enemy.TARGET_PLAYER, "Herald directs its melee attack at the player")
		field.combat.enemy_sys.update_enemy_attack(boss, 1.0)
		check(field.combat.player_hp < hp_before and field.fire_hp == fire_before,
			"Herald's committed attack damages the player instead of the hearth")
		field.combat.clear_enemies()
	return true

func test_root_keep_retry() -> bool:
	var campaign = world.campaign
	var index: int = campaign.Sites.index_of("root_keep")
	campaign.chapter = index
	campaign.hard_mode = false
	campaign.extreme_mode = false
	world.trail_guide.set_difficulty_tier(0)
	campaign.select_site(index)
	field = campaign.current
	if index not in campaign.visited_camps:
		campaign.visited_camps.append(index)
	world.walker.place_at_world(campaign.safe_camp_stand(field))
	focus_camera(field.field_point(world.walker.global_position))
	var old_works: Node3D = campaign.works[index]
	for slot_index: int in field.ring_slot_indices:
		field.combat.towers[slot_index].install("barricade", 1, 100.0)
	old_works.sync()
	await physics_frame
	if not campaign.begin_night():
		return false
	field.step_guard(1.0)
	check(field.combat.count_enemies() > 0, "Water gate first watch releases its opening enemies")
	field.hurt_fire(1000.0)
	campaign.retry()
	check(not old_works.is_inside_tree(), "Retry removes old camp colliders before rebuilding navigation")
	await process_frame
	await physics_frame
	field = campaign.current
	if not campaign.begin_night():
		return false
	field.step_guard(1.0)
	check(field.combat.count_enemies() > 0 and field.spawner.cursor > 0, "Water gate second watch releases its opening enemies")
	return true
