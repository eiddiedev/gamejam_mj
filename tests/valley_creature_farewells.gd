extends SceneTree

const TICK := 1.0 / 60.0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var profile := OS.get_cache_dir().path_join("creature-farewells-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	root.get_node("RunState").sfx_volume = 0.
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready: await world.startup_prepared
	world.set_process(false)
	world.set_physics_process(false)
	var walker = world.walker
	walker.set_process(false)
	walker.set_physics_process(false)
	var living = world.living_world
	var campaign = world.campaign
	var moth: Dictionary
	var raven: Dictionary
	for animal in living.creatures:
		if animal.id == "wisp_r4": moth = animal
		if animal.id == "raven_bridge": raven = animal
	world.trail_guide.open_ground.append(6)
	campaign._clear_announcements()
	walker.place_at_world(moth.node.position)
	living.step(TICK, walker.position, true, false, false, campaign)
	check(moth.state == "following" and "领着" in campaign.chronicle.dispatch.text, "Lamp starts the escort")
	campaign.notice("危急警钟", "营火受击", "", 4)
	var before: int = campaign.run.embers
	walker.place_at_world(moth.extra_node.position + Vector3(2, 0, 0))
	for i in 240:
		living.step(TICK, walker.position, true, false, false, campaign)
		if moth.state == "farewell": break
	check(moth.state == "farewell" and moth.shrine_light.visible and moth.node.visible and not moth.outline.visible, "Shrine lights before departure without a stale interaction rim")
	check(campaign.chronicle.headline.text == "暗灯龛已点亮" and "领着" not in campaign.chronicle.dispatch.text, "The shrine completion replaces the alarm")
	check(campaign.notice_key == "quest/wisp_r4", "The completion notice immediately replaces the active alarm")
	var saved: Dictionary = living.snapshot()
	check(saved.creatures.wisp_r4.state == "done", "Save records reward during farewell")
	var faded := false
	for i in 225:
		living.step(TICK, walker.position, true, false, false, campaign)
		walker.figure.present_pose(TICK)
		if not moth.fade_materials.is_empty():
			var alpha: float = moth.fade_materials[0].albedo_color.a
			if moth.node.visible and alpha > .1 and alpha < .8: faded = true
	check(faded and moth.done and not moth.node.visible, "Moths gradually fade")
	living.restore_snapshot(saved)
	check(moth.done and moth.shrine_light.visible and campaign.run.embers == before + 10 + 3 * int(moth.biome), "Restored shrine pays once")
	campaign._clear_announcements()
	walker.place_at_world(raven.node.position)
	for i in 210: living.step(TICK, walker.position, true, false, false, campaign)
	check(raven.state == "landed", "Raven reveals cache")
	walker.place_at_world(raven.extra_node.position)
	living.try_interact_e(walker.position, campaign, true)
	check(raven.state == "farewell" and campaign.chronicle.headline.text == "渡鸦暗匣已开启" and not raven.outline.visible, "Opening cache replaces the raven instruction and clears its rim")
	var takeoff_y: float = raven.node.position.y
	for i in 120: living.step(TICK, walker.position, true, false, false, campaign)
	check(raven.done and raven.node.position.y > takeoff_y + 2. and not raven.node.visible, "Raven departs after cache opens")
	print("Creature farewells, HUD replacement, save and reward: ", failures, " failures")
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	quit(int(failures > 0))
