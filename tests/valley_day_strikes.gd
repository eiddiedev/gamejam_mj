extends SceneTree
## Exercise delayed contact for each daytime hammer interaction.

const DT := 1.0 / 60.0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func strike_until_contact(living, campaign, walker, target: Node3D, record: Dictionary) -> void:
	walker.place_at_world(target.global_position + Vector3(0.8, 0.0, 0.0))
	var before := float(record.get("strike_left", 0.0))
	check(living._try_daytime_salvage(walker.global_position, campaign), "E queues the nearby daytime strike")
	check(not record.get("done", false) and float(record.get("strike_left", 0.0)) > before,
		"Target remains present until the hammer contact")
	walker.figure.present_pose(DT)
	check(walker.figure.layer.action == &"HeavyAttack", "Queued daytime strike presents the hammer swing")
	living.step(.26, walker.global_position, false, false, false, campaign)

func run() -> void:
	OS.set_environment("NIGHTWATCH_PROFILE", OS.get_cache_dir().path_join("day-strikes-%d.save" % OS.get_process_id()))
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready:
		await world.startup_prepared
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	var living = world.living_world
	var campaign = world.campaign
	var walker = world.walker
	var apprentice: Dictionary
	for npc: Dictionary in living.npcs:
		if npc.id == "npc_apprentice":
			apprentice = npc
			break
	var crystal: Dictionary = apprentice.subs[0]
	strike_until_contact(living, campaign, walker, crystal.node, crystal)
	check(crystal.done and not crystal.node.visible, "Apprentice frost crystal breaks at hammer contact")
	var frost: Dictionary
	var crate: Dictionary
	for action: Dictionary in living.actions:
		if action.kind == "frost" and frost.is_empty(): frost = action
		if action.kind == "crate" and crate.is_empty(): crate = action
	for action: Dictionary in [frost, crate]:
		var hits := int(action.hits)
		strike_until_contact(living, campaign, walker, action.visual, action)
		check(int(action.hits) == hits + 1, "%s receives its hit at hammer contact" % action.id)
	world.queue_free()
	print("Daytime hammer interactions: %d failures" % failures)
	quit(1 if failures else 0)
