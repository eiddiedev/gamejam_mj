extends SceneTree
## Fast-forward an isolated campaign to the champion’s scheduled entry.

func _initialize() -> void:
	start.call_deferred()

func start() -> void:
	if "--fresh-start" not in OS.get_cmdline_user_args():
		push_error("请用巨骨猎场首领试玩启动，或传入 -- --fresh-start。")
		quit(1)
		return
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await physics_frame
	var c = world.campaign
	c.guide.close_story()
	c.guide.enabled = false
	c.chapter = c.Sites.index_of("ossuary_hunt")
	var field = c.encounters[c.chapter]
	world.walker.place_at(field.manifest.fire)
	c.select_site(c.chapter)
	c.legacy.levels = {"ring":1, "spark":1}
	c.legacy.learned = 2
	c.legacy.expedition_picks = 2
	c.run.oaths.assign(["SWORE"])
	c.run.embers = 28
	field.combat.towers[0].install("barricade",1,160.)
	field.combat.towers[1].install("barricade",1,160.)
	if not c.begin_night():
		push_error("无法启动巨骨猎场守夜")
		quit(1)
		return
	var waves = field.spawner
	for i in waves.schedule.size():
		var row: Array = waves.schedule[i]
		if not row[3]: continue
		field.night_age = row[0] - 3.
		field.wave_warned = true
		while waves.schedule[waves.cursor][0] < field.night_age:
			waves.cursor += 1
		var road: PackedVector2Array = field.enemy_path(row[2])
		var feet: Vector2 = road[0].move_toward(road[1], 225.)
		world.walker.place_at_world(field.floor_at(feet,.11))
		world.focus = world.walker.position
		world.update_camera(1.)
		world.set_foreground(true)
		c.notice("巨骨猎场", "断剑骸将即将从前方进场。", "wave")
		print("OSSUARY_REPLAY_READY ", row[0], " ", field.watch_length, " ", c.legacy.file_path)
		return
	push_error("找不到首领波次")
	quit(1)
