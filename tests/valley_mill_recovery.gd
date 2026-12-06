extends SceneTree
const TestSupport := preload("res://tests/ValleyTestSupport.gd")

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	OS.set_environment("NIGHTWATCH_PROFILE", OS.get_cache_dir().path_join("mill-recovery-%d.save" % OS.get_process_id()))
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready:
		await world.startup_prepared
	await physics_frame
	var campaign = world.campaign
	var index: int = campaign.Sites.index_of("watermill")
	campaign.select_site(index)
	var field = campaign.current
	var safe: Vector3 = campaign.safe_camp_stand(field)
	check(field.field_point(safe).length() <= campaign.HEARTH_REACH, "Watermill daytime arrival stays inside hearth reach")
	var walker = world.walker
	walker.place_at_world(field.floor_at(Vector2.ZERO, .11))
	field.combat.towers[0].install("barricade", 1, 160.0)
	field.combat.towers[1].install("barricade", 1, 160.0)
	TestSupport.prepare_complete_ring(field)
	check(campaign.begin_night(), "Watermill starts from the player position")
	check(field.night, "Watermill is guarding before recovery")
	var rescue: Vector3 = campaign.safe_camp_stand(field)
	campaign._open_settings()
	campaign._request_watcher_reset()
	await physics_frame
	var destination: Vector3 = walker.global_position
	check(destination.distance_to(rescue) < .25, "Watermill recovery selects the clear bank instead of the mill-side camp stand")
	check(field.night, "Watermill recovery preserves the current watch")
	walker.input_enabled = false
	walker.travel = Vector2(1., 0.)
	for i in 60:
		walker._physics_process(1.0 / 60.0)
	check(walker.global_position.distance_to(destination) > 1.0, "Recovered watcher can leave the watermill rescue stand")
	world.queue_free()
	print("Watermill recovery: %d failures" % failures)
	quit(1 if failures else 0)
