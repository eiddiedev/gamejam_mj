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
		living._complete_npc_quest(npc, campaign)
		check(npc.state == "rewarding", "%s enters the thank-you performance" % npc.id)
		check(int(campaign.run.bone) == before_bone + int(npc.bone) and int(campaign.run.embers) == before_embers + int(npc.embers), "%s reward is granted once at completion" % npc.id)
		living._complete_npc_quest(npc, campaign)
		check(int(campaign.run.bone) == before_bone + int(npc.bone), "%s cannot grant a second reward during its gesture" % npc.id)
		living.step(2.4, walker.global_position, false, false, false, campaign)
		check(npc.reward_elapsed == 0. and living.snapshot().npcs[npc.id].state == "rewarding", "%s waits for the watcher to see the exchange" % npc.id)
		walker.place_at_world(npc.node.global_position + Vector3.RIGHT)
		living.step(.88, walker.global_position, false, false, false, campaign)
		check(npc.state == "rewarding" and not is_instance_valid(campaign.tip_overlay), "%s has no early completion dialog" % npc.id)
		var rig: Dictionary = (npc.model as Node3D).get_meta("pose_rig")
		var signature := str([rig.chest.rotation, rig.arms[0].rotation, rig.arms[1].rotation, rig.elbows[1].rotation])
		check(not poses.has(signature) and walker.figure._reply_gesture == npc.quest, "%s has its own paired gesture" % npc.id)
		poses[signature] = true
		living.step(1.36, walker.global_position, false, false, false, campaign)
		check(npc.state == "done" and is_instance_valid(campaign.tip_overlay), "%s opens its completion dialog after the gesture" % npc.id)
		check(not outline.is_visible_in_tree(), "%s loses its rim after the completed conversation" % npc.id)
		var saved: Dictionary = living.snapshot()
		check(saved.npcs[npc.id].state == "done", "%s snapshot converts an interrupted reward safely to done" % npc.id)
		campaign.dismiss_tip_card()
	living.reset_all()
	living.sync_region_locks(world.trail_guide, false)
	for npc: Dictionary in living.npcs:
		check(not npc.outline.is_visible_in_tree(), "%s hides its rim during the night watch" % npc.id)
	for animal: Dictionary in living.creatures:
		check(not animal.outline.is_visible_in_tree(), "%s hides its rim during the night watch" % animal.id)
	world.queue_free()
	print("NPC reward performances: %d failures" % failures)
	quit(1 if failures else 0)
