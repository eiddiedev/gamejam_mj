extends SceneTree
## Exercises real valley physics, the walking AI and the damage events.
const Enemy := preload("res://scripts/entities/EnemyController.gd")
const DT := 1.0 / 30.0
var world
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var profile := OS.get_cache_dir().path_join("valley-assault-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if world.campaign == null:
		push_error("Campaign failed to start")
		quit(1)
		return
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	await physics_frame
	await camp_perimeters()
	await kiln_column()
	ossuary_crowd()
	check_mechanism_footprints()
	world.free()
	if FileAccess.file_exists(profile):
		DirAccess.remove_absolute(profile)
	print("Valley ground assault failures: ", failures)
	quit(1 if failures else 0)

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func camp_perimeters() -> void:
	var campaign = world.campaign
	var openings := 0
	var expected_openings := 0
	var approaches := 0
	for camp in campaign.encounters.size():
		var field = campaign.encounters[camp]
		var works = campaign.works[camp]
		expected_openings += field.ring_slot_indices.size()
		world.walker.place_at(field.manifest.fire)
		world.focus = world.walker.position
		world.update_camera(1.0)
		campaign.select_site(camp)
		field.begin_guard(1)
		field.player = Vector2(9000., 9000.)
		var walls: Array = field.combat.towers
		var durability: float = field.combat.tower_sys.get_def("barricade").health_at(1)
		# Approach from every authored entrance. The attacker chooses which wall
		# to destroy, then must pass that breach before striking the hearth.
		var before := failures
		for lane in field.paths.size():
			for index: int in field.ring_slot_indices:
				walls[index].install("barricade", 1, durability)
			await sync_fences(field, works)
			await assault_perimeter(field, works, lane, -1, durability)
			approaches += 1
		for sector in field.ring_slot_indices.size():
			var missing: int = field.ring_slot_indices[sector]
			for index: int in field.ring_slot_indices:
				if index == missing:
					walls[index].clear()
				else:
					walls[index].install("barricade", 1, durability)
			await sync_fences(field, works)
			# Rotate which real entry an attacker comes from to exercise detours
			# around the ring, including gaps on the far side of the approach.
			await assault_perimeter(field, works, sector % field.paths.size(), missing, durability)
			openings += 1
		for index: int in field.ring_slot_indices: walls[index].clear()
		await sync_fences(field, works)
		field.night = false
		print("%s perimeter: full ring and %d individual gaps, %d failures" % [
			field.manifest.id, field.ring_slot_indices.size(), failures - before])
	check(approaches == 32, "Expected a sealed-ring assault from all 32 entrances")
	check(openings == expected_openings and openings > 0, "Expected a single-gap assault at every flag span")
	campaign.select_site(0)

func sync_fences(field, works) -> void:
	works.sync()
	field.navigation.sync_walls()
	await physics_frame
	await physics_frame

func assault_perimeter(field, works, lane: int, missing: int, durability: float) -> void:
	field.fire_hp = 100.
	var label := "%s lane %d, missing %d" % [field.manifest.id, lane, missing]
	var kind := Enemy.COLOSSUS if lane == 1 and missing == -1 else Enemy.CRAWLER
	var foe = field.combat.spawn(kind, lane)
	check(foe != null, label + ": must spawn at its entrance")
	if not foe: return
	var intact: int = field.ring_progress().x
	var initial_path: PackedVector2Array = foe.path.duplicate()
	var first_contact := Vector2.INF
	var first_struck := -1
	var hit_wall := false
	var destroyed := false
	for tick in 4500:
		field.combat.enemy_sys.step_enemy(foe, DT)
		for index: int in field.ring_slot_indices:
			if index != missing and field.combat.towers[index].health < durability:
				if not hit_wall:
					first_contact = foe.position
					first_struck = index
				hit_wall = true
		if field.ring_progress().x < intact and not destroyed:
			destroyed = true
			await sync_fences(field, works)
		if field.fire_hp < 100.: break
	if field.fire_hp >= 100.0 or (missing >= 0 and hit_wall):
		print("ASSAULT ", label, ": initial path ", initial_path, "; ended ", foe.position, " waypoint ", foe.waypoint, "/", foe.path.size(), " final segment ", foe.path, "; first strike ", first_struck, " at ", first_contact)
	check(field.fire_hp < 100., label + ": reaches and actually damages the fire")
	if missing == -1:
		check(hit_wall and destroyed, label + ": must destroy a wall before hitting the fire")
	else:
		check(not hit_wall and not destroyed, label + ": enters through the gap without hitting another wall")
	field.combat.clear_enemies()

func kiln_column() -> void:
	var field = world.campaign.encounters[2]
	field.night = true
	field.player = Vector2(9000., 9000.)
	var works = world.campaign.works[2]
	var durability: float = field.combat.tower_sys.get_def("barricade").health_at(1)
	for index: int in field.ring_slot_indices:
		field.combat.towers[index].install("barricade", 1, durability)
	works.sync()
	await physics_frame
	await physics_frame
	var kinds := [Enemy.CRAWLER, Enemy.SHADE, Enemy.COLOSSUS]
	var pack: Array[Enemy] = []
	var struck := 0
	for i in 12:
		var foe = field.combat.spawn(kinds[i % 3], i % 2, (i % 3 - 1) * 23.)
		check(foe != null, "Kiln column %d can enter its assigned road" % i)
		if foe: pack.append(foe)
	var intact: int = field.ring_slot_indices.size()
	for tick in 2400:
		for foe in pack:
			if foe.removed: continue
			field.fire_hp = 100.
			field.combat.enemy_sys.step_enemy(foe, DT)
			if field.fire_hp < 100.:
				# Clear the front rank after a confirmed hit to let the next rank in.
				foe.removed = true
				struck += 1
		field.combat.enemy_sys.space_ground_enemies(DT)
		var standing: int = field.ring_progress().x
		if standing < intact:
			intact = standing
			works.sync()
			await physics_frame
		if struck == pack.size(): break
	check(struck == 12,
		"Two kiln columns: %d/%d hit the fire, %d rails standing" % [struck,pack.size(),intact])
	field.combat.clear_enemies()
	print("Kiln columns: ", struck, "/", pack.size(), " hit the fire")

func ossuary_crowd() -> void:
	var field = world.campaign.encounters[1]
	field.night = true
	field.player = Vector2(9000., 9000.)
	field.fire_hp = 100.
	var skull = world.find_child("TripoCrownedCranium", true, false)
	var jaw: Vector2 = field.field_point(skull.global_position)
	var pack: Array[Enemy] = []
	for i in 4:
		var foe = field.combat.spawn(Enemy.CRAWLER, 0)
		check(foe != null, "Ossuary western lane admits crawler %d" % i)
		if not foe: continue
		# A pack pushed west of its road must physically walk around the scanned
		# cranium to regain the approach. Cluster the bodies like the reported jam.
		var from := jaw + Vector2(-320. - 8. * i, -120. + 12. * i)
		foe.position = from
		foe.path = PackedVector2Array([field.fire_point])
		foe.waypoint = 0
		pack.append(foe)
	var detoured := false
	var arrived := 0
	for tick in 1800:
		for foe in pack:
			if foe.removed: continue
			field.fire_hp = 100.
			field.combat.enemy_sys.step_enemy(foe, DT)
			if foe.path.size() > 1:
				detoured = true
			if field.fire_hp < 100.:
				foe.removed = true
				arrived += 1
		field.combat.enemy_sys.space_ground_enemies(DT)
		if arrived == pack.size(): break
	check(detoured and arrived == 4,
		"West-jaw crowd: %d/4 actually struck the hearth, detoured %s" % [arrived, detoured])
	print("Ossuary jaw: ", arrived, "/", pack.size(), " attackers struck the hearth")

func check_mechanism_footprints() -> void:
	for field in world.campaign.encounters:
		for i: int in field.combat.towers.size():
			var slot = field.combat.towers[i]
			if slot.site_trait not in ["capstan", "clutch"]: continue
			slot.install("barricade", 1, 160.)
			field.navigation.sync_walls()
			check(not field.navigation.wall_segments.has(i),
				"%s machinery must not add an invisible rail" % field.manifest.sites[i][3])
