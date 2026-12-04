extends SceneTree

const Legacy := preload("res://scripts/valley/VigilLegacy.gd")

var world
var campaign
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(passed: bool, label: String) -> bool:
	checks += 1
	if not passed:
		failed += 1
		push_error(label)
	return passed

func hp(expected: float, reason: String) -> void:
	var actual: float = campaign.current.combat.player_hp
	check(absf(actual - expected) < 0.025, "%s (HP %.3f, expected %.3f)" % [reason, actual, expected])

func ticks(frames: int) -> void:
	var combat = campaign.current.combat
	for frame in frames:
		combat.player_sys.tick(1.0 / 60.0, combat.enemies)

func hit(damage: float) -> bool:
	var field = campaign.current
	return field.combat.hurt_player(damage, field.player)

func check_pool() -> void:
	var book := Legacy.new()
	check(book.eligible().size() == 9 and "vitality" in book.eligible(), "nine equipment families")
	book.levels = {"blade": 1, "ring": 1, "spark": 1, "step": 1, "lamp": 1}
	check(book.eligible().size() == 5 and "vitality" not in book.eligible(), "a sixth item cannot enter a full rack")
	book.levels.erase("lamp")
	book.levels["vitality"] = 5
	check("vitality" not in book.eligible() and "lamp" not in book.eligible(), "fifth slot occupied, final rank gated")
	book.finale_unlocked = true
	check(book.eligible().size() == 5 and "vitality" in book.lesson_offers(), "final rank offered in a full rack")

func choose_charm(rank: int) -> bool:
	var book = campaign.legacy
	book.pending = 1
	for seed_number in range(1, 128):
		book.seed_value = seed_number
		if "vitality" in book.lesson_offers(): break
	campaign.current.night_age = maxf(campaign.current.night_age, campaign.current.next_training_at)
	campaign.open_training()
	var panel = campaign.training
	if not check(is_instance_valid(panel) and panel.cards.has("vitality"), "rank %d can be selected in training" % rank):
		return false
	for frame in 120:
		if not panel.presenting: break
		await process_frame
	panel.choose("vitality")
	for frame in 120:
		if not is_instance_valid(campaign.training): break
		await process_frame
	return check(book.strength("vitality") == rank and not is_instance_valid(campaign.training), "rank %d equipped by card" % rank)

func leave_hearth() -> void:
	var field = campaign.current
	world.walker.place_at_world(field.floor_at(Vector2(260, 0), 0.11))
	field.player = field.field_point(world.walker.global_position)

func check_growth() -> void:
	var field = campaign.current
	var combat = field.combat
	leave_hearth()
	for rank in range(1, 7):
		if rank == 6:
			check("vitality" not in campaign.legacy.eligible(), "rank six blocked before reaching camp five")
			field.night = false
			campaign.select_site(4, true)
			world.walker.place_at_world(campaign.current.floor_at(Vector2.ZERO, 0.11))
			campaign._arrive()
			check(campaign.chapter == 4 and campaign.travel_to_site(0) and campaign.begin_night(), "reaching camp five opens the final rank")
			leave_hearth()
		combat.player_hp = 80.0
		if not await choose_charm(rank): return
		var cap: int = 100 + 20 * mini(rank, 3)
		check(is_equal_approx(combat.player_hp_max, cap), "rank %d cap is %d" % [rank, cap])
		hp(100 if rank <= 3 else 80, "rank %d grants only its cap increase" % rank)
		combat.player_hp = 115.0
		check(hit(40), "rank %d takes real damage" % rank)
		var delay := 2 if rank == 6 else 4
		ticks(delay * 60)
		hp(75, "rank %d calm period" % rank)
		var recover := maxi(0, rank - 3) * 10.0
		ticks(120)
		hp(75 + recover * 0.5, "rank %d recovery midpoint" % rank)
		ticks(240)
		hp(75 + recover, "rank %d recovery stops" % rank)

func check_mending() -> void:
	var field = campaign.current
	var combat = field.combat
	combat.player_hp = 130.0
	check(hit(40), "first real hit")
	ticks(180)
	hp(97.5, "partial recovery before next hit")
	check(hit(12) and not hit(60), "a real hit replaces recovery and invulnerable hits are ignored")
	ticks(120)
	hp(85.5, "second hit restarts the full delay")
	ticks(240)
	hp(94.5, "only the latest 12 damage can partially recover")
	combat.player_hp = 100.0
	check(hit(40), "hit before external healing")
	combat.player_hp = 98.0
	ticks(360)
	hp(100, "charm cannot over-heal the pre-hit HP")
	combat.player_hp = 110.0
	field.cauldron_regen_active = true
	field.step_guard(0.1)
	hp(110.15, "cauldron can still heal past the charm ceiling")
	field.cauldron_regen_active = false
	field.player = field.fire_point
	ticks(60)
	hp(113.15, "hearth still heals at night")

func check_saves(old_save: Dictionary) -> void:
	var field = campaign.current
	field.night = false
	check(campaign.travel_to_site(0), "return to the hearth")
	campaign.run.relics.append("寒铁护心")
	field.combat.apply_watch_relics()
	field.combat.apply_watch_relics()
	check(is_equal_approx(field.combat.player_hp_max, 180.0), "iron heart and charm stack only once")
	field.combat.player_hp = 73.0
	check(campaign.save_at_campfire(), "save injured watcher")
	var disk := Legacy.new()
	disk.setup()
	check(disk.strength("vitality") == 6 and not disk.manual_save.is_empty(), "rank and manual save persisted on disk")
	for attempt in 2:
		campaign.current.combat.player_hp = 13.0
		check(campaign.load_manual_save(), "reload manual save")
		hp(73, "reload preserves missing health")
		check(is_equal_approx(campaign.current.combat.player_hp_max, 180.0), "reload preserves combined cap")
	check(campaign.travel_to_site(1) and campaign.begin_night(), "start next camp with expedition equipment")
	field = campaign.current
	check(is_equal_approx(field.combat.player_hp_max, 180.0), "new camp combines iron and charm")
	leave_hearth()
	check(hit(1000) and field.rescued, "a charged hearth can still rescue the watcher")
	leave_hearth()
	ticks(480)
	hp(90, "lethal damage does not grant additional charm healing after a hearth rescue")
	field.fire_hp = 20
	check(hit(1000) and campaign.failed, "lethal hit fails watch when hearth cannot rescue")
	field.step_guard(8.0)
	hp(0, "charm cannot revive the dead")
	campaign.retry()
	check(not campaign.failed and campaign.legacy.strength("vitality") == 6, "retry restores dusk loadout")
	var old_camp: Dictionary = old_save.sites[old_save.active]
	old_camp.erase("hollow")
	old_camp.hp_max = 100.0
	old_camp.hp = 67.0
	old_camp.iron = true
	old_save.state.relics.assign(["寒铁护心", "空壳骨匣"])
	old_save.expedition.levels = {"blade": 1}
	campaign.legacy.checkpoint = old_save
	campaign.Checkpoint.restore(campaign, true)
	check(campaign.legacy.strength("vitality") == 0 and campaign.legacy.strength("blade") == 1, "old equipment save loads")
	hp(67, "old save restores missing HP")
	check(campaign.begin_night() and is_equal_approx(campaign.current.combat.player_hp_max, 100), "old relic combination keeps its cap")
	campaign.restart_run()
	check(campaign.legacy.levels.is_empty() and is_equal_approx(campaign.current.combat.player_hp_max, 100), "new expedition resets the charm")

func run() -> void:
	var profile := OS.get_cache_dir().path_join("vigil-vitality-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()])
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	campaign = world.campaign
	check_pool()
	check(campaign.travel_to_site(0), "reach starting camp")
	var combat = campaign.current.combat
	combat.towers[0].install("barricade", 1, 160.0)
	combat.towers[1].install("ballista", 1, 160.0)
	var old_save: Dictionary = campaign.Checkpoint.build_snapshot(campaign, "day")
	if check(campaign.begin_night(), "begin the first watch"):
		await check_growth()
		if campaign.legacy.strength("vitality") == 6:
			check_mending()
			check_saves(old_save)
	world.free()
	DirAccess.remove_absolute(profile)
	print("VITALITY: %d checks, %d failures" % [checks, failed])
	quit(1 if failed else 0)
