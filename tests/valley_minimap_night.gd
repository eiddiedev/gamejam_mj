extends SceneTree

const Enemy := preload("res://scripts/entities/EnemyController.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func run() -> void:
	var profile := OS.get_cache_dir().path_join("minimap-night-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready:
		await world.startup_prepared
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	var campaign = world.campaign
	campaign.select_site(campaign.Sites.index_of("ossuary_hunt"))
	var field = campaign.current
	field.begin_guard(1)
	var normal = field.combat.spawn(Enemy.CRAWLER, 0)
	check(normal != null, "A normal enemy can be spawned for minimap coverage")
	var boss_index: int = field.spawner.schedule.find_custom(func(row): return row[3])
	check(boss_index >= 0, "The boss camp has an authored boss entry")
	field.spawner.cursor = boss_index
	check(field.scheduled_spawn(field.spawner.schedule[boss_index][1], field.spawner.schedule[boss_index][2]), "The authored boss enters the minimap regression")
	var second_boss = field.combat.spawn(Enemy.COLOSSUS, 1)
	check(second_boss != null, "A simultaneous boss can enter the minimap regression")
	if second_boss != null:
		second_boss.boss_title = "双巨尸首领"
	campaign.present(1.0 / 60.0)
	var minimap = world.minimap
	var boss = field.active_boss()
	check(minimap.night_combat, "The minimap enters combat-only render mode at night")
	check(minimap.enemy_worlds.size() == 1, "Only ordinary enemies become red combat markers")
	check(minimap.boss_worlds.size() == 2 and minimap.boss_world.is_finite() and boss != null, "Every living boss uses a dedicated boss marker")
	world.trail_guide.set_all_filters(false)
	campaign.present(1.0 / 60.0)
	check(minimap.night_combat and minimap.enemy_worlds.size() == 1 and minimap.boss_worlds.size() == 2, "Night combat markers ignore daytime map-layer filters")
	field.night = false
	campaign.present(1.0 / 60.0)
	check(not minimap.night_combat and minimap.enemy_worlds.is_empty() and minimap.boss_worlds.is_empty(), "Daytime restores ordinary minimap rendering and clears combat-only markers")
	print("Night minimap regression: ", failures, " failures")
	world.queue_free()
	await process_frame
	if FileAccess.file_exists(profile):
		DirAccess.remove_absolute(profile)
	quit(1 if failures else 0)
