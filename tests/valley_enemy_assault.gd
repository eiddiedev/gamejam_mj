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
	await kiln_gate()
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

func kiln_gate() -> void:
	var field = world.campaign.encounters[2]
	var works = world.campaign.works[2]
	field.night = true
	field.player = Vector2(9000., 9000.)
	var durability: float = field.combat.tower_sys.get_def("barricade").health_at(1)
	check(field.ring_slot_indices.size() == 6, "Expected the six buildable kiln rails")
	for index: int in field.ring_slot_indices:
		field.combat.towers[index].install("barricade", 1, durability)
	works.sync()
	await physics_frame
	await physics_frame
	# A walker displaced from its column to the outside face of this rail has
	# a shorter route through it. Leave target selection and every hit to the AI.
	var lane := 1
	var hit_slot := -1
	field.navigation.sync_walls()
	var rail = field.combat.towers[field.ring_slot_indices[0]]
	var approach: Vector2 = rail.position + rail.position.normalized() * 80.0
	for attempt in 2:
		field.fire_hp = 100.
		var foe = field.combat.spawn(Enemy.COLOSSUS if attempt == 0 else Enemy.CRAWLER, lane)
		check(foe != null, "Kiln northeast lane admits a spawn")
		if not foe: return
		foe.position = approach
		foe.route_revision = -1
		var at_spawn: Vector2 = foe.position
		var damaged := false
		var breached := false
		for tick in 3600:
			field.combat.enemy_sys.tick_all(DT)
			for index: int in field.ring_slot_indices:
				var wall = field.combat.towers[index]
				if attempt == 0 and wall.health < durability:
					if hit_slot < 0: hit_slot = index
					damaged = true
					if wall.level == 0 and not breached:
						breached = true
						works.sync()
						await physics_frame
						await physics_frame
				elif attempt == 1 and index != hit_slot and wall.health < durability:
					damaged = true
			if field.fire_hp < 100.: break
		check(foe.position.distance_to(at_spawn) > 80. and field.fire_hp < 100.,
			"Kiln northeast approach failed to reach and damage the hearth on attempt %d" % attempt)
		check(damaged and breached if attempt == 0 else not damaged,
			"An intact rail must take damage and break; its open breach must admit the next crawler")
		field.combat.clear_enemies()
	print("Kiln assault crossed rail ", hit_slot, " and reused its breach")

func kiln_column() -> void:
	var field = world.campaign.encounters[2]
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
