extends SceneTree
## March the left flank, center and right flank through every campaign road.
const DT := 1. / 30.
var failures := 0
var entrances := 0
var arrivals := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var profile := OS.get_cache_dir().path_join("valley-roads-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	var campaign = world.campaign
	if not campaign:
		push_error("Campaign failed to start")
		quit(1)
		return
	for i in campaign.encounters.size():
		var hearth: Vector3 = campaign.encounters[i].floor_at(Vector2.ZERO,.11)
		world.walker.place_at_world(hearth)
		world.focus = world.walker.position
		world.update_camera(1.)
		campaign.select_site(i)
		var field = campaign.current
		if field.manifest.has("corridor_heading") and not field.has_tangent_corridor:
			failures += 1
			push_error("%s must have two usable corridor entrances" % field.manifest.id)
		if not world.camera.is_position_in_frustum(hearth) or not world.guide_camera.is_position_in_frustum(hearth):
			failures += 1
			push_error("%s: the real campaign camera must frame the defended hearth" % field.manifest.id)
		field.begin_guard(1)
		# The march tests the fire as an unattended objective.
		field.player = Vector2(5000., 5000.)
		field.refresh_lights()
		# Use each camp's widest actual formation, including the first night's
		# wider vanguard and the narrow ranks designed for the bridges.
		var spacing := 0.
		for row: Array in field.spawner.schedule:
			if row.size() > 4:
				spacing = maxf(spacing, absf(float(row[4])))
		# The three optional camps spawn single-file patrols. Also exercise
		# their left and right verges at the normal 20-unit reinforcement width.
		if is_zero_approx(spacing): spacing = 20.
		for lane in field.paths.size():
			check_march(field, lane, spacing)
		field.night = false
	world.free()
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	if entrances != 31: failures += 1
	print("Campaign roads: %d entrances, %d/%d confirmed hearth hits, %d failures" % [entrances,arrivals,entrances * 3,failures])
	quit(1 if failures else 0)

func check_march(field, lane: int, spacing: float) -> void:
	entrances += 1
	field.combat.clear_enemies()
	var road: PackedVector2Array = field.enemy_path(lane)
	var fight = field.combat
	var schedule: Array = field.spawner.schedule
	var kinds := [field.CampWaves.C, field.CampWaves.C, field.CampWaves.C]
	if field.manifest.id in ["root_keep","high_bridge","obsidian_wall"]:
		kinds.assign([field.CampWaves.G, field.CampWaves.B, field.CampWaves.G])
	field.spawner.schedule = []
	for i in kinds.size():
		field.spawner.schedule.append(field.CampWaves.rank_member(0.,kinds,lane,i,spacing))
	field.spawner.cursor = 0
	var length := 0.
	for j in range(1,road.size()):
		length += road[j-1].distance_to(road[j])
	var speed: float = fight.enemy_sys.get_def(kinds[0]).base_speed
	var steps := ceili((length / speed * 1.8 + 45.) / DT)
	var outward := road[1].direction_to(road[0])
	var hits := 0
	var spawned := 0
	var bridge_samples := 0
	for tick in steps:
		field.spawner.release(tick * DT,field.scheduled_spawn)
		if tick == 15 and spawned < kinds.size():
			failures += 1
			push_error("%s lane %d: only %d/3 scheduled enemies could enter from their road" % [field.manifest.id,lane,spawned])
			break
		for foe in fight.enemies:
			if foe.removed: continue
			if foe.age == 0.:
				spawned += 1
				var offset: Vector2 = foe.position - road[0]
				var shoulder: float = absf(offset.dot(outward.orthogonal()))
				if foe.lane != lane or offset.dot(outward) < -1. or shoulder > spacing + .55 * field.UNITS + 1.:
					failures += 1
					push_error("%s lane %d: enemy appeared outside its entrance corridor at %s" % [field.manifest.id,lane,foe.position])
				if not field.outside_spawn_view(foe.position) or field.light_manager.strength_at(foe.position) > 0.:
					failures += 1
					push_error("%s lane %d: enemy appeared on camera or in a light" % [field.manifest.id,lane])
			field.fire_hp = 100.
			fight.enemy_sys.step_enemy(foe,DT)
			if field.manifest.id == "high_bridge" and tick % 12 == 0:
				var feet: Vector3 = field.floor_at(foe.position)
				var xz := Vector2(feet.x, feet.z)
				# The initial march crosses open arches before reaching the bridgehead.
				if xz.distance_to(field.high_bridge.get_point_position(0)) > 5.:
					var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 4., feet - Vector3.UP * 9., 1)
					var hit: Dictionary = field.stage.get_world_3d().direct_space_state.intersect_ray(ray)
					if hit.is_empty() or hit.collider.name != &"BridgeAndFordCollision" or absf(hit.position.y - feet.y) > .15:
						failures += 1
						push_error("High bridge lane %d left the physical deck at %s: %s" % [lane, feet, hit.get("position")])
						return
					bridge_samples += 1
			if field.fire_hp < 100.:
				# A front-rank monster vacates its spot only after landing a real hit.
				foe.removed = true
				hits += 1
		fight.enemy_sys.space_ground_enemies(DT)
		if hits == 3: break
	if field.manifest.id == "high_bridge" and bridge_samples == 0:
		failures += 1
		push_error("High bridge enemies never crossed the deck")
	field.spawner.schedule = schedule
	arrivals += hits
	if hits != 3:
		failures += 1
		for foe in fight.enemies:
			if foe.removed: continue
			var pixel: Vector2 = field.Layout.world_to_pixels(field.xz_origin+foe.position/field.UNITS)
			push_error("%s lane %d: stalled at %s, waypoint %d/%d" % [field.manifest.id,lane,pixel,foe.waypoint,road.size()])
	print("%s entrance %d: %d/3 reached and hit the hearth" % [field.manifest.id,lane,hits])
