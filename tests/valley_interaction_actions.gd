extends SceneTree
## Exercise each interaction path that must visibly move the watcher.

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var profile := OS.get_cache_dir().path_join("valley-interaction-actions-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready:
		await world.startup_prepared
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	var campaign = world.campaign
	var field = campaign.current
	var watcher = world.walker.figure

	var cache: Dictionary = campaign.works[campaign.active].caches[0]
	world.walker.place_at_world(cache.node.global_position)
	check(campaign.collect(0) and watcher.pickup_left > 0.0, "Picking up supplies reaches for the cache")

	campaign.run.embers = 20
	field.fire_hp = 40.0
	watcher.pickup_left = 0.0
	campaign._tend_fire(false)
	check(watcher.pickup_left > 0.0, "Tending the campfire reaches toward it")

	# The camp machine is normally used at night beside a completed first fixture.
	field.night = true
	field.manifest["industry"] = "bellows"
	field.combat.towers[0].level = 1
	field.combat.towers[0].health = 100.0
	field.player = field.combat.towers[0].position
	watcher.pickup_left = 0.0
	check(campaign._operate_machine() and watcher.pickup_left > 0.0,
		"Operating a camp machine reaches for its fixture")
	field.night = false
	field.manifest.erase("industry")

	watcher.pickup_left = 0.0
	campaign.discoveries.finish(1, "test")
	check(watcher.pickup_left > 0.0, "Resolving an investigated landmark reaches for the discovery")

	campaign.run.bone = 30
	world.walker.place_at_world(campaign.safe_camp_stand(field))
	campaign._set_build_mode(true, true)
	watcher.pickup_left = 0.0
	check(campaign._try_place_ring_slot(field.ring_slot_indices[0]) and watcher.pickup_left > 0.0,
		"Building a ring segment reaches toward the selected span")
	campaign._set_build_mode(false, true)

	watcher.pickup_left = 0.0
	campaign._record_side_clue(8)
	check(watcher.pickup_left > 0.0, "Recording a side clue reaches for its marker or campfire")

	campaign.ending_seen = true
	campaign.legacy.levels["vitality"] = 1
	world.walker.place_at_world(campaign._stele_point())
	watcher.pickup_left = 0.0
	campaign._confirm_stele_respec()
	check(watcher.pickup_left > 0.0, "Opening the respec monument reaches for the stele")
	campaign._close_settings(false)

	var living = world.living_world
	var altar_count := 0
	for shrine in living.actions:
		if shrine.kind != "ghost_shrine": continue
		altar_count += 1
		var position: Vector3 = shrine.visual.global_position
		var before := Vector2i(campaign.run.embers, campaign.run.bone)
		var clue: Dictionary = living.get_prompt(position, false, false)
		check(clue.get("cat", "") != "living_ghost_shrine" and not shrine.visual.visible and shrine.visual.collision_layer == 0,
			"Unrescued companion shrines have no model, collision or resonance prompt")
		check(not living.map_markers().any(func(marker): return marker.title == shrine.title or marker.world == shrine.xz), "Hidden shrines are absent from the map")
		check(not shrine.outline.visible and not shrine.badge.visible, "A dormant shrine has no interaction rim or button")
		check(not living.try_interact_e(position, campaign, true) and not shrine.done, "A shrine cannot be consumed before the rescue")
		campaign.unlock_ghost_upgrade(shrine.upgrade, shrine.title)
		check(not campaign.get("ghost_" + str(shrine.upgrade)), "A locked upgrade cannot be granted directly")
		check(Vector2i(campaign.run.embers, campaign.run.bone) == before, "A dormant shrine grants no materials")
	check(altar_count == 3, "All three companion shrines were tested")
	campaign.legacy.unlock_ghost_companion(false)
	campaign.sync_ghost_companion(true)
	for shrine in living.actions:
		if shrine.kind != "ghost_shrine": continue
		var position: Vector3 = shrine.visual.global_position
		check(shrine.visual.visible and shrine.visual.collision_layer != 0 and living.get_prompt(position, false, false).get("cat") == "living_ghost_shrine", "Rescuing the companion enables resonance")
		check(living.try_interact_e(position, campaign, true) and shrine.done and campaign.get("ghost_" + str(shrine.upgrade)), "An unlocked shrine grants its own upgrade")
		var after := Vector2i(campaign.run.embers, campaign.run.bone)
		living.try_interact_e(position, campaign, true)
		check(Vector2i(campaign.run.embers, campaign.run.bone) == after, "A shrine cannot grant a second payout")

	print("Interaction action coverage: %d failures" % failures)
	world.queue_free()
	await process_frame
	if FileAccess.file_exists(profile):
		DirAccess.remove_absolute(profile)
	quit(0 if failures == 0 else 1)
