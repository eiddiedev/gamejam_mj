extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func check_journey(c, walker) -> void:
	var start: Vector3 = walker.global_position
	var ghost_start: Vector3 = c.ghost_companion.global_position
	for tick in 90:
		c.step(1.0 / 60.0)
		walker._physics_process(1.0 / 60.0)
		await physics_frame
	check(start.distance_to(walker.global_position) > 2.0, "The escort moves the watcher")
	check(ghost_start.distance_to(c.ghost_companion.global_position) > 1.0, "A rescued ghost travels alongside the moving watcher")
	check(c.ghost_companion.global_position.distance_to(walker.global_position) < 4.0, "The ghost remains within sight during travel")

func run() -> void:
	var profile := OS.get_cache_dir().path_join("ghost-travel-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready: await world.startup_prepared
	world.set_physics_process(false)
	world.set_process(false)
	world.walker.set_physics_process(false)
	var c = world.campaign
	c.select_site(1, true)
	var perch: Vector3 = c.ghost_companion.global_position
	c.step(0.05)
	check(c.ghost_companion.global_position == perch, "A captive ghost stays at its cage")
	c.legacy.unlock_ghost_companion()
	c.sync_ghost_companion(true)
	await check_journey(c, world.walker)
	c._finish_march_at_fire()
	check(c.ghost_companion.global_position.distance_to(world.walker.global_position) < 3.0, "Direct camp arrival brings the ghost")
	c._begin_stele_walk()
	await check_journey(c, world.walker)
	c._show_stele_ending()
	check(c.ghost_companion.global_position.distance_to(world.walker.global_position) < 3.0, "The ghost arrives at the ending stele with the watcher")
	print("Ghost travel failures: ", failures)
	world.queue_free()
	await process_frame
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	quit(1 if failures else 0)
