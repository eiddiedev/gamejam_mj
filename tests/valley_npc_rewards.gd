extends SceneTree
## NPC rewards must read as a short exchange before their completion card opens.

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	OS.set_environment("NIGHTWATCH_PROFILE", OS.get_cache_dir().path_join("npc-rewards-%d.save" % OS.get_process_id()))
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
	walker.place_at_world(Vector3(9999.0, 0.0, 9999.0))
	var poses := {}
	for npc: Dictionary in living.npcs:
		walker.place_at_world(Vector3(9999., 0., 9999.))
		campaign.dismiss_tip_card()
		var outline = npc.outline
		check(not outline.originals.is_empty() and outline.is_visible_in_tree(), "%s has a visible rim while conversation is available" % npc.id)
		var before_bone := int(campaign.run.bone)
		var before_embers := int(campaign.run.embers)
		npc.state = "active"
		living._ready_npc_turnin(npc, campaign)
		check(npc.state == "turn_in", "%s returns to the giver before receiving thanks" % npc.id)
		check(int(campaign.run.bone) == before_bone and int(campaign.run.embers) == before_embers, "%s has no reward before turn-in" % npc.id)
		living._complete_npc_quest(npc, campaign)
		check(npc.state == "turn_in", "%s cannot turn in from across the map" % npc.id)
		walker.place_at_world(npc.node.global_position + Vector3.RIGHT * 2.1)
		living.step(.01, walker.global_position, false, false, false, campaign)
		check(npc.state == "returning" and not walker.input_enabled, "%s locks input as soon as the watcher returns" % npc.id)
		var before_walk: Vector3 = walker.global_position
		var reached_scene := false
		for tick in 80:
			var held := InputEventKey.new()
			held.physical_keycode = KEY_W
			held.pressed = true
			Input.parse_input_event(held)
			walker._physics_process(.05)
			living.step(.05, walker.global_position, false, false, false, campaign)
			if npc.state == "rewarding":
				reached_scene = true
				break
		var released := InputEventKey.new()
		released.physical_keycode = KEY_W
		released.pressed = false
		Input.parse_input_event(released)
		check(reached_scene and npc.state == "rewarding", "%s reaches the paired thank-you scene without pressing E" % npc.id)
		check(walker.global_position.distance_to(npc.get("turnin_stand", Vector3.INF)) < .2 and walker.global_position.distance_to(before_walk) > .2, "%s automatically walks to the fixed two-person staging mark" % npc.id)
		check(not walker.input_enabled and int(campaign.run.bone) == before_bone and int(campaign.run.embers) == before_embers, "%s ignores continuous movement input and has no early payout" % npc.id)
		living.step(.88, walker.global_position, false, false, false, campaign)
		check(npc.state == "rewarding" and int(campaign.run.bone) == before_bone, "%s holds the reward until the paired performance completes" % npc.id)
		var rig: Dictionary = (npc.model as Node3D).get_meta("pose_rig")
		var signature := str([rig.chest.rotation, rig.arms[0].rotation, rig.arms[1].rotation, rig.elbows[1].rotation])
		check(not poses.has(signature) and walker.figure._reply_gesture == npc.quest, "%s has its own paired gesture" % npc.id)
		poses[signature] = true
		living.step(1.80, walker.global_position, false, false, false, campaign)
		check(npc.state == "done" and walker.input_enabled, "%s pays out after the gesture and returns control" % npc.id)
		check(int(campaign.run.bone) == before_bone + int(npc.bone) and int(campaign.run.embers) == before_embers + int(npc.embers), "%s reward is granted exactly once at completion" % npc.id)
		check(not outline.is_visible_in_tree(), "%s loses its rim after the completed conversation" % npc.id)
		var saved: Dictionary = living.snapshot()
		check(saved.npcs[npc.id].state == "done", "%s completed reward remains done in the snapshot" % npc.id)
		campaign.dismiss_tip_card()
	living.reset_all()
	var pending: Dictionary = living.npcs[0]
	living._begin_npc_quest(pending, campaign)
	check(walker.figure.pickup_left > 0.0, "Opening an NPC commission gives the watcher a greeting action")
	var pending_bone := int(campaign.run.bone)
	living._ready_npc_turnin(pending, campaign)
	var pending_save: Dictionary = living.snapshot()
	living.restore_snapshot(pending_save)
	check(pending.state == "turn_in" and int(campaign.run.bone) == pending_bone, "A saved completed task remains awaiting turn-in without duplicating rewards")
	walker.place_at_world(pending.node.global_position + Vector3.RIGHT * 2.0)
	living.step(.01, walker.global_position, false, false, false, campaign)
	check(pending.state == "returning", "A restored pending task restarts its return scene automatically")
	var during_scene: Dictionary = living.snapshot()
	check(during_scene.npcs[pending.id].state == "turn_in" and int(campaign.run.bone) == pending_bone, "Saving mid-scene retries safely without granting early")
	living.restore_snapshot(during_scene)
	check(pending.state == "turn_in" and walker.input_enabled, "Reload releases the cinematic lock and preserves the pending return")
	living.reset_all()
	living.sync_region_locks(world.trail_guide, false)
	for npc: Dictionary in living.npcs:
		check(not npc.outline.is_visible_in_tree(), "%s hides its rim during the night watch" % npc.id)
	for animal: Dictionary in living.creatures:
		check(not animal.outline.is_visible_in_tree(), "%s hides its rim during the night watch" % animal.id)
	world.queue_free()
	print("NPC reward performances: %d failures" % failures)
	quit(1 if failures else 0)
