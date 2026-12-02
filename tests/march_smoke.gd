extends SceneTree

var game
var run
var failures := 0
var checks := 0
var preview_folder := ""
var largest_step := 0.0

func _initialize() -> void:
	play.call_deferred()

func check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		printerr("FAILED ", label)
	return value

func play() -> void:
	root.size = Vector2i(1280,800)
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and DisplayServer.get_name() != "headless":
		preview_folder = args[0]
		DirAccess.make_dir_recursive_absolute(preview_folder)
	run = root.get_node("RunState")
	run.start_new()
	game = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	await physics_frame
	game.set_physics_process(false)
	if not check(game.regions.size() == 4 and game.stage == 0 and game.day_left > 0, "entry loads one four-region journey"):
		await finish(1)
		return
	var identities := []
	for region in game.regions:
		identities.append(region.get_instance_id())
	game.refresh_navigation()
	await photo("valley-dawn")
	var start_owner: int = game.owner_index
	var local = game.regions[start_owner]
	local.hud.toggle_march_map()
	check(local.hud.is_march_map_open(), "walking atlas opens")
	await photo("march-atlas")
	local.hud.toggle_march_map()

	# All four physical camps must already be accessible on day one in both directions.
	for target in [1,2,3,2,1,0]:
		if not follow_road(target):
			await finish(1)
			return
		check(game.owner_index == target and game.stage == 0 and not game.defending, "freely entered region %d before first night" % target)
		check(game.regions[game.owner_index].hud.visible, "single active player HUD")
		check(game.regions.map(func(r): return r.get_instance_id()) == identities, "same four regions across a border")
	if not check(largest_step <= 6.01, "physical traversal never teleports"):
		await finish(1)
		return
	await test_restoration()
	var supplies_left: int = game.regions[0].supplies.filter(func(s): return s.available).size()
	var wallet: int = run.embers
	game.start_early()
	check(game.defending and game.regions[0].march_defending, "early night at its designated camp")
	game.regions[0].hurt_fire(1000)
	await process_frame
	await process_frame
	check(game.locked and game.modal != null, "extinguished fire opens retry in the same world")
	game.retry_night()
	check(not game.defending and not game.locked and run.embers == wallet and game.regions[0].fire_hp > 0 and
		game.regions[0].supplies.filter(func(s): return s.available).size() == supplies_left, "retry restores the last dusk")
	# At a different camp, Enter cannot swap the assignment. Time still summons a wave at the assigned camp.
	if not follow_road(1):
		await finish(1)
		return
	game.start_early()
	check(not game.defending, "cannot select a different fire for the night")
	game.day_left = 0.01
	game._physics_process(0.02)
	check(game.defending and game.regions[0].march_defending and not game.regions[1].march_defending, "deadline attacks the named camp when player is away")
	var hp: float = game.regions[0].fire_hp
	game._physics_process(0.2)
	check(game.regions[0].fire_hp < hp, "unattended camp really loses fire")
	if not follow_road(0):
		await finish(1)
		return
	for stage in 4:
		if stage > 0:
			if not follow_road(stage):
				await finish(1)
				return
			game.start_early()
		var tile = game.regions[stage]
		check(tile.march_defending and game.regions.filter(func(r): return r.march_defending).size() == 1, "only designated camp spawns enemies")
		var wave = tile.spawner.schedule
		check(wave.any(func(row): return row[1] == 5) == (stage == 3), "Herald only in final northern camp")
		var at_before: Vector2 = game.position_world
		var beats := 0
		while game.defending and beats < 150:
			tile._physics_process(0.5)
			for enemy in tile.combat.enemies.duplicate():
				if not enemy.removed:
					tile.combat.damage_enemy(enemy, 50000, false, true)
			await process_frame
			if tile.perk_open:
				tile.choose_night_perk("edge")
			beats += 1
		await process_frame
		await process_frame
		if not check(game.forge != null and not game.forge.offers.is_empty() and tile.night and game.daylight.color.is_equal_approx(Color("#a3b3c9")), "the inscription opens over the night camp"):
			await finish(1)
			return
		var id: String = game.forge.offers[0]
		game.forge.chosen.emit(id)
		await create_timer(1.6).timeout
		check(game.daylight.color.r > Color("#a3b3c9").r and game.daylight.color.r < Color("#ececdb").r and game.locked,"the camp brightens gradually after forging")
		await create_timer(1.8).timeout
		if stage == 2 and game.modal != null:
			game._advance_march()
		check(game.position_world.distance_to(at_before) < 1.0, "dawn never transfers the player to tomorrow's camp")
		check(run.oaths.has(id), "oath persists")
	check(run.victories == 4 and game.locked and game.modal != null, "four fires and final victory")
	game.next_cycle()
	check(run.cycle == 2 and game.stage == 0 and run.oaths.size() >= 4 and game.regions.size() == 4, "next cycle carries the build")
	print("Continuous march: %d checks, %d failed, largest travel step %.3f" % [checks, failures, largest_step])
	await finish(int(failures > 0))

func finish(exit_code: int) -> void:
	game.queue_free()
	var settle := Time.get_ticks_msec() + 300
	while Time.get_ticks_msec() < settle:
		await process_frame
		OS.delay_msec(8)
	quit(exit_code)

func follow_road(target: int) -> bool:
	var destination: Vector2 = game.camps[target]
	var stalls := 0
	for step in 2500:
		var from: Vector2 = game.position_world
		if from.distance_to(destination) < 44.0:
			return true
		var next: Vector2 = game.terrain.guidance(from, target, game.regions)
		var motion := from.direction_to(next) * minf(6, from.distance_to(next))
		var owner = game.regions[game.owner_index]
		var allowed: Vector2 = owner.move_watcher_in_world(owner.player, motion, owner.PLAYER_RADIUS)
		var arrival: Vector2 = owner.position + allowed
		largest_step = maxf(largest_step, arrival.distance_to(from))
		if arrival.distance_to(from) < 0.05:
			stalls += 1
		else:
			stalls = 0
		game.locate_watcher(arrival)
		if stalls >= 10:
			printerr("stalled stage ", target, " at ", from, " next ", next, " tile ", game.owner_index)
			break
	return check(false, "fully walkable physical route to camp %d" % target)

func test_restoration() -> void:
	var tile = game.regions[0]
	for index in tile.slot_points.size():
		var site: Array = tile.Maps.SUPPORTS[0][index]
		check(not (site[3] as String).contains("眼") and not (site[3] as String).contains("指骨"), "valley facilities are separate from the giant's eye and fingers")
	var index: int = tile.support_kind.find("ballista")
	var life_before: int = run.embers
	tile.open_build(index)
	var menu: Control = tile.hud.menu
	if check(is_instance_valid(menu), "derelict structure opens its restoration panel"):
		var commands := menu.find_children("*", "Button", true, false).filter(func(button): return button.text != "×")
		if check(commands.size() == 1 and commands[0].text == "修复弩车" and not commands[0].disabled,
				"derelict ballista offers only its own repair"):
			commands[0].pressed.emit()
	check(tile.combat.towers[index].level == 1 and run.embers < life_before, "repair consumes existing materials and reuses the installation")
	tile.scenery.reliquary.sync(tile.clock)
	var item: Dictionary = tile.supplies[0]
	var at: Vector2 = game.position_world
	game.locate_watcher(item.position + tile.position)
	tile.interact()
	tile.scenery.update_art()
	check(not item.available, "3D salvage can be harvested from the ground")
	game.locate_watcher(at)

func photo(label: String) -> void:
	if preview_folder.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(preview_folder.path_join(label+".png"))
