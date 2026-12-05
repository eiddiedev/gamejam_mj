extends SceneTree
## Verify the old beacon's night opens on the visible fighting apron while
## every assault reaches it through one of the two right-side approaches.

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var profile := OS.get_cache_dir().path_join("outpost-night-assault-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	var campaign = world.campaign
	var index: int = campaign.Sites.index_of("wood_outpost")
	var field = campaign.encounters[index]
	campaign.place_at_camp_spawn(index)
	world.focus = world.walker.position
	world.update_camera(1.0)
	campaign.select_site(index)
	field = campaign.current
	check(campaign.begin_night(), "Campfire start enters the old beacon night")
	check(field.manifest.entries.size() == 2, "Old beacon has only the road-right and rear-hill-right entrances")
	check(not field.has_tangent_corridor, "Old beacon uses its authored right-side roads instead of a tangent corridor")
	check(field.player.distance_to(field.fire_point) >= 8.5 * field.UNITS, "Watcher opens night on an apron away from the hearth")
	check(world.camera.is_position_in_frustum(field.floor_at(field.player, 1.0)), "Opening fighting apron stays visible in the field camera")
	check(camera_has_clear_view(world.camera, world.walker, field.floor_at(field.player, .2)), "Opening apron boots stay clear of foreground terrain")
	check(camera_has_clear_view(world.camera, world.walker, field.floor_at(field.player, 1.35)), "Opening apron torso stays clear of foreground terrain")
	for row: Array in field.spawner.schedule:
		check(int(row[2]) >= 0 and int(row[2]) < 2, "Every authored assault uses a right-side entrance")
	spawn_each_kind(field, world.camera)
	campaign.hard_mode = true
	field.combat.clear_enemies()
	field.begin_guard(1)
	for row: Array in field.spawner.schedule:
		if row.size() > 3 and row[3] == true:
			check_spawn(field, world.camera, int(row[1]), int(row[2]), "Hard-watch boss")
			break
	field.night = false
	world.free()
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	print("Outpost night assault: %d failures" % failures)
	quit(1 if failures else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		return
	failures += 1
	push_error(label)

func spawn_each_kind(field, camera: Camera3D) -> void:
	var seen := {}
	for row: Array in field.spawner.schedule:
		var kind: int = int(row[1])
		var lane: int = int(row[2])
		var key := "%d/%d" % [kind, lane]
		if seen.has(key):
			continue
		seen[key] = true
		check_spawn(field, camera, kind, lane, "Night kind %d" % kind)
	field.combat.clear_enemies()

func check_spawn(field, camera: Camera3D, kind: int, lane: int, label: String) -> void:
	var road: PackedVector2Array = field.enemy_path(lane)
	var authored: Vector2 = field.to_field(field.manifest.entries[lane])
	check(road[0].is_equal_approx(authored), label + " begins at its authored right-side road")
	var foe = field.combat.spawn(kind, lane)
	check(foe != null, label + " spawns")
	if foe == null:
		return
	var pixel: Vector2 = field.Layout.world_to_pixels(field.xz_origin + foe.position / field.UNITS)
	var screen: Vector2 = camera.unproject_position(field.floor_at(foe.position, 1.0))
	check(pixel.x > float(field.manifest.fire.x), label + " arrives from camera-right world side")
	check(foe.path[-1].is_equal_approx(field.fire_point), label + " reaches the real hearth")
	check(field.outside_spawn_view(foe.position), label + " enters beyond camera view")
	check(field.light_manager.strength_at(foe.position) <= 0.0, label + " enters from darkness")
	print("%s lane %d: atlas %s, screen %s, route %d points" % [label, lane, pixel, screen, foe.path.size()])

func camera_has_clear_view(camera: Camera3D, walker: Node3D, target: Vector3) -> bool:
	var ray_start := target + camera.global_basis.z * 35.0
	var ray := PhysicsRayQueryParameters3D.create(ray_start, target, 1)
	ray.exclude = [walker.get_rid()]
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty()
