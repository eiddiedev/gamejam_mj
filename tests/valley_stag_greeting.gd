extends SceneTree
## Exercise the shipped stag, visible Tripo hand, campaign reward and save boundaries.
const TICK := 1.0 / 60.0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	# Fixed-FPS contact checks can finish before the mixer drains its footstep sounds.
	root.get_node("RunState").sfx_volume = 0.
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready: await world.startup_prepared
	world.set_physics_process(false)
	world.set_process(false)
	var campaign = world.campaign
	var walker = world.walker
	var living = world.living_world
	walker.set_physics_process(false)
	walker.set_process(false)
	world.trail_guide.open_ground.append(8)
	var deer: Dictionary
	for animal in living.creatures:
		if animal.id == "stag_r6": deer = animal
	var initial := living.snapshot() as Dictionary
	var wrist := BoneAttachment3D.new()
	walker.figure.skeleton.add_child(wrist)
	wrist.bone_name = &"L_Hand"
	var bones: int = campaign.run.bone
	var embers: int = campaign.run.embers
	for side in [Vector2(6, 2), Vector2(-6, -2)]:
		living.restore_snapshot(initial)
		walker.place_at(living.Layout.world_to_pixels(deer.xz) + side)
		walker.reading_atlas = false
		walker.input_enabled = false
		for i in 45: walker._physics_process(TICK)
		var closest := INF
		var fading := false
		var fade_save := {}
		for tick in 290:
			walker._physics_process(TICK)
			living.step(TICK, walker.global_position, false, false, false, campaign)
			walker.present_facing()
			walker.figure.present_pose(TICK)
			if deer.state == "calming" and deer.timer > .62 and deer.timer < .95:
				closest = minf(closest, wrist.global_position.distance_to(deer.forehead.global_position))
				check(living.snapshot().creatures.stag_r6.state == "idle" and campaign.run.bone == bones,
						"Interrupted contact must remain replayable before the reward")
			if deer.state == "fading" and deer.timer > .6 and deer.timer < 1.:
				fading = deer.node.visible and not deer.fade_materials.is_empty()
				if fading:
					var alpha: float = deer.fade_materials[0].albedo_color.a
					fading = alpha > .15 and alpha < .8
				fade_save = living.snapshot()
				check(fade_save.creatures.stag_r6.state == "done", "Save during fade must include completion")
		check(closest < .09, "Visible hand must touch the bowed forehead; error %s" % closest)
		check(fading and deer.done and not deer.node.visible, "The deer must fade before it disappears")
		bones += 8
		embers += 4
		check(campaign.run.bone == bones and campaign.run.embers == embers, "Award the antler gift once")
		check(not walker.stag_stand.is_finite(), "Release the walker after contact")
		if not fade_save.is_empty():
			living.restore_snapshot(fade_save)
			living.step(TICK, walker.global_position, false, false, false, campaign)
			check(deer.done and not deer.node.visible and campaign.run.bone == bones and campaign.run.embers == embers,
					"Reloading the fade must keep the gift claimed")
	print("Stag greeting: two approaches, skin contact, save, fade and reward; failures ", failures)
	quit(int(failures > 0))
