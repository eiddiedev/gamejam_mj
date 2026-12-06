extends SceneTree
## Exercises a fresh install, actual file reloads, seeded builds and late encounters.
const TestSupport := preload("res://tests/ValleyTestSupport.gd")
var world
var c
var failures := 0
var profile := ""
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func load_world() -> void:
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	c = world.campaign
	await physics_frame
func reload_world() -> void:
	world.free()
	await load_world()
func camp(id: String) -> void:
	c.chapter=c.Sites.index_of(id)
	c.select_site(c.chapter)
	c.current.night=false
	c.current.ended=false
	c.retreat_left=0.
	c.dawn_left=0.
	c.current.combat.clear_enemies()
	stand(c.current.manifest.fire)
func prepare_watch_ring() -> void:
	TestSupport.prepare_complete_ring(c.current)
func stand(pixel: Vector2) -> void:
	world.walker.place_at(pixel)
	c.current.player=c.current.field_point(world.walker.global_position)
func kill_first():
	var f=c.current
	f.spawner.release(f.spawner.schedule[0][0],f.scheduled_spawn)
	var foe=f.combat.enemies[0]
	f.combat.damage_enemy(foe,10000.)
	return foe.receipt
func run() -> void:
	profile = OS.get_cache_dir()+"/vigil-test-%d.save"%Time.get_ticks_usec()
	OS.set_environment("NIGHTWATCH_PROFILE",profile)
	var old_book := preload("res://scripts/valley/VigilLegacy.gd").new()
	var old_profile := {"version":old_book.SAVE_VERSION - 1}
	for key: String in old_book.SAVE_KEYS: old_profile[key] = old_book.get(key)
	old_profile.checkpoint = {"phase":"day"}
	old_profile.manual_save = old_profile.checkpoint
	var file := FileAccess.open(profile, FileAccess.WRITE)
	file.store_var(old_profile)
	file.close()
	await load_world()
	check(not c.restoring and c.legacy.manual_save.is_empty() and c.active == 0,
		"An obsolete save starts a playable new expedition")
	c.current.combat.towers[0].install("barricade",1,160.)
	c.current.combat.towers[1].install("ballista",1,140.)
	prepare_watch_ring()
	stand(c.current.manifest.fire)
	c.run.bone = 80
	c.run.embers = 70
	c.legacy.xp = c.legacy.threshold()-1
	c.pending_cauldron_regen = true
	c.world.giant_relics.consume_poi(0,false)
	c.world.living_world.actions[0].done = true
	var seed_before: int = c.legacy.seed_value
	check(c.save_at_campfire(), "Daytime manual save at the fire")
	check(c.begin_night(), "Start a prepared first watch")
	var receipt = kill_first()
	c.step(.13)
	check(c.training != null, "Crossing the XP threshold opens an expedition lesson")
	if c.training:
		while c.training.presenting: await process_frame
		var pick: String = c.legacy.lesson_offers()[0]
		c.training.choose(pick)
		await create_timer(.28).timeout
	check(c.legacy.learned == 1, "Confirmed lesson applies before dawn")
	await reload_world()
	check(not c.current.night and c.legacy.learned == 0 and c.run.embers == 70 and c.pending_cauldron_regen, "Quit during a watch restores the fire, supplies, growth and unspent buff")
	check(c.world.giant_relics.pois[0].collected and c.world.living_world.actions[0].done, "Exploration rewards survive a reload")
	check(c.begin_night() and kill_first()==receipt and c.legacy.pending==1, "Retry can earn the rolled-back enemy experience")
	c.current.fire_hp = 71.
	c.current.combat.player_sys.hurt_player(1000.,Vector2.RIGHT*100.)
	check(c.current.fire_hp==46. and c.current.combat.player_hp==50. and c.current.rescued, "First fall spends 25 fire and rescues at half health")
	c.current.combat.player_sys.safety_grace=0.
	c.current.combat.player_sys.hurt_player(1000.,Vector2.RIGHT*100.)
	check(c.failed,"Second fall loses this watch")
	c.retry()
	check(not c.failed and c.legacy.pending==0 and c.legacy.seed_value == seed_before and c.run.bone == 80 and c.current.combat.towers[1].level == 1, "Failed watch rolls back to the same prepared camp")
	c.legacy.levels = {"blade":2}
	c.legacy.xp = 13
	c.legacy.pending = 1
	c.legacy.last_family = "blade"
	c.works[0].caches[0].available = false
	c.run.bone = 31
	var damaged_segment: int = c.current.ring_slot_indices.back()
	c.current.combat.towers[damaged_segment].install("barricade", 1, 158.)
	c.current.combat.towers[damaged_segment].clear()
	check(c.save_at_campfire(), "Manual save captures changed expedition")
	c.legacy.levels.blade = 3
	c.run.bone = 0
	c.works[0].caches[0].available = true
	check(c.load_manual_save() and c.current.skill("blade")==2 and not c.works[0].caches[0].available and c.run.bone == 31 and c.legacy.pending == 1 and c.legacy.last_family=="blade", "Manual load exactly restores training and harvested supplies")
	check(c.current.combat.towers[damaged_segment].is_destroyed(), "A saved breach remains eligible for night repairs")
	c.legacy.pending = 0
	check(not c.begin_night(), "A saved breach blocks the next watch until the perimeter is restored")
	prepare_watch_ring()
	check(c.begin_night(), "Restart watch after a manual load")
	c.current.finish_guard(true)
	await reload_world()
	check(c.retreat_left > 0. and not c.forge, "Enemy retreat is a distinct recoverable phase")
	c.step(c.RETREAT_SECONDS)
	check(c.forge != null and c.forge.forging and c.forge.forced == "SWORE", "First victory automatically engraves SWORE")
	var supplies: int = c.run.embers
	await reload_world()
	check(c.forge != null and c.forge.forging and "SWORE" not in c.run.oaths, "Interrupted automatic engraving resumes without duplication")
	var skip := InputEventKey.new()
	skip.keycode = KEY_ENTER
	skip.physical_keycode = KEY_ENTER
	skip.pressed = true
	root.push_input(skip, true)
	check(is_instance_valid(c.forge) and c.forge.reading_id == "SWORE", "Skipping the ceremony still shows its explanation")
	read_inscription(c.forge)
	check(c.forge == null and c.dawn_left > 0., "Clicking the explanation starts sunrise")
	await reload_world()
	check(c.dawn_left > 0. and c.run.embers == supplies and c.run.oaths.count("SWORE") == 1, "An earned oath resumes at dawn before supplies")
	c.step(c.DAWN_SECONDS)
	var granted: int = c.run.embers
	check(granted > supplies and c.next_camp and c.active == 1 and not c.works[1].opened, "Supplies arrive at dawn and the next fire is dark until arrival")
	for tick in 252:
		c.step(1./60.)
		world.walker._physics_process(1./60.)
		if tick % 20 == 0: await physics_frame
	var feet: Vector3 = c.legacy.checkpoint.feet
	await reload_world()
	check(c.next_camp and world.walker.position.distance_to(feet)<.05 and not c.works[1].opened and c.run.embers == granted and c.run.oaths.count("SWORE") == 1, "A mid-road reload resumes at the saved feet with the fire still dark and no double rewards")
	stand(c.current.manifest.fire)
	c.step(1./60.)
	check(c.is_site_unlocked(1) and c.unlock_side_clue(8) and not c.next_camp, "Open the branch from the newly lit main camp")
	var hunt = c.current
	stand(hunt.manifest.cache[0][0])
	check(c.collect(0), "Obtain the jaw cord before leaving")
	stand(hunt.manifest.sites[0][1])
	check(c.repair_installation(0), "Install jaw cord")
	await verify_wreck_save_slots()
	check(c.travel_to_site(1) and c.current.combat.towers[0].level == 1 and not c.works[1].caches[0].available, "Returning to the hunt preserves its preparation")
	prepare_watch_ring()
	check(c.begin_night(), "The hunt can start from its own hearth")
	var schedule: Array = c.current.spawner.schedule.duplicate(true)
	await reload_world()
	check(c.begin_night() and c.current.spawner.schedule == schedule, "Replaying the same saved watch restores the schedule")
	c.current.finish_guard(true)
	c.step(c.RETREAT_SECONDS)
	c.forge.chosen.emit(c.forced_oath())
	c.step(c.DAWN_SECONDS)
	verify_builds()
	verify_machines()
	verify_north_wall_builds()
	verify_bell()
	verify_mastery()
	await verify_boss()
	await verify_exploration_slots()
	await verify_sixth_clear_growth()
	verify_duel_pacing("root_keep", {"spark":2,"ring":6,"blade":4,"bolt":3,"oil":1}, 0, 20., 48.)
	verify_duel_pacing("obsidian_wall", {"spark":4,"ring":6,"blade":6,"bolt":6,"oil":6}, 2, 48., 85.)
	verify_final_growth()
	print("Expedition checks finished with %d errors"%failures)
	world.free()
	DirAccess.remove_absolute(profile)
	OS.unset_environment("NIGHTWATCH_PROFILE")
	quit(1 if failures else 0)

# Measure contact-to-kill with charged swings and the whole loadout ticking.
# Pin both actors at melee range to make this independent of movement and towers.
func verify_duel_pacing(site: String, loadout: Dictionary, stones: int, earliest: float, latest: float) -> void:
	camp(site)
	c.place_at_camp_spawn(c.active)
	c.hard_mode = false
	c.run.relics.clear()
	c.run.oaths.assign(c.Sites.FIRST_OATHS.slice(0,c.active))
	c.run.oaths.append("NEAR")
	c.legacy.levels = loadout
	var field = c.current
	field.begin_guard(1)
	field.millstone_stacks = stones
	for tower in field.combat.towers:
		tower.level = 0
	var wave = field.spawner
	wave.cursor = wave.schedule.find_custom(func(row): return row[3])
	var entry: Array = wave.schedule[wave.cursor]
	if not field.scheduled_spawn(entry[1], entry[2]):
		check(false, site + " could not spawn its scheduled boss")
		return
	wave.cursor = wave.schedule.size()
	field.night_age = entry[0]
	field.aim = Vector2.RIGHT
	var boss = field.active_boss()
	var actor = field.combat.player_sys
	actor.safety_grace = latest + 1.
	var origin: Vector3 = world.walker.global_position
	var attacks := 0
	var casting := false
	var ticks := 0
	while not boss.removed and ticks < ceili(latest * 60.):
		field.fire_hp = 100.
		world.walker.global_position = origin
		field.player = field.field_point(origin)
		boss.position = field.player + Vector2.RIGHT * 32.
		if actor.charge_started and actor.charge_seconds >= .43 and actor.slash_left <= 0.:
			field.combat.release_attack()
		else:
			field.combat.start_charge()
		field.step_guard(1./60.)
		if boss.attack_pose > 0. and not casting:
			attacks += 1
		casting = boss.attack_pose > 0.
		ticks += 1
	var seconds := ticks / 60.
	print(site, " sustained melee duel: ", seconds, " seconds, ", attacks, " completed strikes")
	check(boss.removed and seconds >= earliest and seconds <= latest, site + " sustained melee duration")
	check(attacks >= 1, site + " can finish an attack under sustained melee pressure")

func verify_sixth_clear_growth() -> void:
	camp("root_keep")
	var old: Dictionary = c.Checkpoint.build_snapshot(c, "day")
	old.cleared.clear()
	old.completed.clear()
	for id in old.giants: old.giants[id] = [false, 0]
	for i in 6: old.cleared[c.Sites.CAMPS[i].id] = 1
	old.expedition.levels = {"blade":5,"ring":1,"bolt":1,"hook":1,"lamp":1}
	old.expedition.expedition_picks = 9
	old.expedition.learned = 9
	old.expedition.last_family = "blade"
	old.expedition.xp = 17
	old.expedition.pending = 0
	c.legacy.checkpoint = old
	c.Checkpoint.restore(c, true)
	check(c.grant_main_clear_training() == 0, "Loading an old checkpoint already reconciles its earned ranks")
	c.Checkpoint.write(c, "day")
	await reload_world()
	check(c.legacy.pending == 21 and c.legacy.xp == 17 and c.legacy.strength("blade") == 5, "Six cleared camps top a nine-rank expedition up to thirty total ranks")
	c.step(.3)
	check(is_instance_valid(c.training), "The player can spend the catch-up choices in daylight")
	if is_instance_valid(c.training):
		while c.training.presenting: await process_frame
		c.training.choose("blade")
		await reload_world()
		check(c.legacy.strength("blade") == 6 and c.legacy.pending == 20 and c.legacy.xp == 17, "A chosen sixth rank and remaining choices persist without duplicate compensation")

func verify_final_growth() -> void:
	c.legacy.start_expedition()
	c.cleared_sites.clear()
	c.completed_watches.clear()
	for i in 7:
		var id: String = c.Sites.CAMPS[i].id
		c.cleared_sites[id] = 1
		c.completed_watches[id] = 1
	for poi in world.giant_relics.pois: poi.collected = false
	c.grant_main_clear_training()
	check(c.legacy.total_ranks() == 40, "Seven main clears fund forty ranks before the last night")
	for poi in world.giant_relics.pois: poi.collected = true
	c.completed_watches[c.Sites.CAMPS[3].id] += 1
	c.completed_watches[c.Sites.CAMPS[4].id] += 1
	c.grant_main_clear_training()
	check(c.legacy.total_ranks() == 50, "Full exploration and two extra watches fund fifty ranks")
	c.legacy.pending = 0
	c.legacy.levels = {"blade":10,"ring":10,"lamp":10,"spark":10,"step":10}
	camp("obsidian_wall")
	c.ending_seen = true
	c.next_camp = false
	world.walker.place_at_world(c._stele_stand())
	check(c.pick_up() and c.manual_page == "stele_respec", "The postgame monument offers a build reset")
	c._close_settings(false)
	check(c.legacy.total_ranks() == 50, "Cancelling keeps every equipped rank")
	c.pick_up()
	c._apply_stele_respec()
	check(is_instance_valid(c.training) and c.ending_seen, "Confirming at the monument opens the new build without restarting")
	var snap: Dictionary = c.legacy.expedition_snapshot()
	c.legacy.restore_expedition(snap)
	check(c.legacy.levels.is_empty() and c.legacy.refund_left == 40 and c.legacy.pending == 40 and c.grant_main_clear_training() == 0, "The stele refunds forty choices and loading cannot refund the cost twice")

func verify_ending() -> void:
	check(c.ending_score.player.playing and c.ending_score.player.stream.loop, "The restored walk carries the dawn music until arrival")
	await reload_world()
	check(c.walking_to_stele and not c.world.walker.input_enabled, "The journey resumes after a reload")
	c._show_stele_ending()
	await reload_world()
	check(c.finished and is_instance_valid(c.ending) and c.ending.visible, "The unread ending remains at the monument after a reload")
	var film = c.ending
	check(not world.hud.visible and film.page == -1, "The stele light plays without any HUD before the first page")
	film._process(2.8)
	var score_player = c.ending_score.player
	check(score_player.playing and score_player.stream == c.ending_score.FINALE, "The ensemble enters with the first printed page")
	for page in 4:
		film._process(.8)
		check(score_player == c.ending_score.player, "Automatic page turns preserve the musical phrase")
		check(film.page == page and film.voice.playing and film.voice.stream.get_length() > 3., "Each ending page has voiced narration")
		check(film.lettering.texture != null and film.ink.get_shader_parameter("timing") != null, "Each page has its own printed ink")
		film._process(12.)
		check(film.page == page and not is_instance_valid(film.aftermath), "An active reading keeps its page on screen")
		film.voice.stop()
		film.voice.finished.emit()
		film._process(film.READ_AFTER + .01)
	check(c.ending_score.player == null, "The final cadence closes before choosing how to continue")
	check(film.page == 3 and film.paper.modulate.a <= 0.01 and not film.aftermath.visible, "The final card fades to a 2-second black hold before showing the aftermath panel")
	film._process(film.BLACK_HOLD + .01)
	check(film.aftermath.visible and film.aftermath.modulate.a < 0.2, "The aftermath panel fades in smoothly after the 2-second black hold")
	film._process(film.AFTERMATH_FADE + .01)
	check(is_equal_approx(film.aftermath.modulate.a, 1.0) and root.gui_get_focus_owner().text == "继续探索", "The four readings lead to the postgame choice with exploration focused")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter, true)
	enter.pressed = false
	root.push_input(enter, true)
	check(c.ending == null and world.hud.visible and c.ending_seen, "Enter returns the watcher to daylight")
	check(c._pos_unlocked(c._stele_stand()) and not c.is_site_unlocked(c.Sites.index_of("snow_stele")), "The ending opens the stele ground independently of its optional camp")
	await reload_world()
	check(c.ending_seen and c._pos_unlocked(c._stele_stand()) and not c.walking_to_stele and c.travel_to_site(0), "Completed saves keep the monument accessible in daylight")
	c._open_journal()
	var replay_button = c.settings.find_children("*", "Button", true, false).filter(func(btn): return btn.text == "重温巨人归乡").front()
	var feet: Vector3 = world.walker.global_position
	replay_button.pressed.emit()
	check(c.ending.replay and c.ending.page == 0 and not c.finished, "Completed saves can replay the cards from the journal")
	c.close_stele_ending()
	check(world.hud.visible and c.manual_page == "journal" and feet == world.walker.global_position, "Replay returns to the same journal and location")
	c._open_ending_cards(true)
	var replay = c.ending
	for page in 4:
		replay._advance()
	var saves_button = replay.aftermath.find_children("*", "Button", true, false).filter(func(btn): return btn.text == "前往营火存档").front()
	saves_button.pressed.emit()
	check(c.ending == null and c.manual_page == "saves" and c.cycle_complete(), "The ending links to saves without starting the next cycle")
	c._close_settings(false)


func verify_wreck_save_slots() -> void:
	check(c.travel_to_site(8), "Travel to the discovered wreck")
	c.run.bone = 36
	c.run.embers = 81
	check(c.save_at_campfire(), "Save immediately before the optional watch")
	var start_embers: int = c.run.embers
	for replay in 2:
		prepare_watch_ring()
		check(c.begin_night(), "Play the branch from the manual slot")
		c.current.finish_guard(true)
		c.step(c.RETREAT_SECONDS)
		if replay == 0:
			await create_timer(12.).timeout
			check(is_instance_valid(c.forge) and c.forge.reading_id == "POWER", "The branch explanation waits until read")
		if c.forge: read_inscription(c.forge)
		check(c.forge == null and c.dawn_left > 0. and "POWER" in c.run.oaths, "Acknowledging the side inscription starts sunrise")
		c.step(c.DAWN_SECONDS)
		var earned: int = c.run.embers - start_embers
		check(earned > 0 and c.run.blueprints.barricade == 2, "Wreck settlement grants its materials and exactly the second blueprint tier")
		await reload_world()
		check(c.active == 8 and c.run.blueprints.barricade == 2 and c.current.skill("blade") == 2, "Branch settlement and expedition choices survive reload")
		if replay == 0:
			check(c.run.embers == start_embers + earned and c.load_manual_save() and c.run.embers == start_embers, "Switching between the newer auto save and manual save does not duplicate supplies")
		else:
			check(c.legacy.manual_save.state.embers == start_embers and c.legacy.checkpoint.state.embers == start_embers + earned, "Auto settlement leaves the original manual save alone")

func verify_exploration_slots() -> void:
	camp("sandstone")
	prepare_watch_ring()
	check(c.begin_night(), "Start a normal sandstone watch to unlock its challenge")
	c.current.finish_guard(true)
	c.step(c.RETREAT_SECONDS)
	if c.forge: read_inscription(c.forge)
	c.step(c.DAWN_SECONDS)
	camp("obsidian_wall")
	# A buried grave charges oil at discovery, then engraves. Quitting or reading
	# a different slot must neither double-charge the oil nor duplicate its oath.
	c.cleared_sites[c.Sites.CAMPS[6].id] = 1
	check(c.unlock_side_clue(10) and c.travel_to_site(10), "Find the snow stele from a campfire")
	c.current.oil = 85.
	var initial_embers: int = c.run.embers
	check(c.save_at_campfire(), "Save before paying for the old grave")
	for replay in 2:
		stand(c.discoveries.PLACES[6][1])
		check(c.discoveries.nearest() == 6, "The lit stele exposes the grave")
		c.discoveries.forge_here(6)
		check(c.current.oil == 45., "The grave charges exactly 40 lamp oil")
		await reload_world()
		check(c.current.oil == 45. and is_instance_valid(c.discoveries.overlay) and c.discoveries.overlay.forced == "STOP", "The restored discovery resumes its paid engraving")
		read_inscription(c.discoveries.overlay)
		await reload_world()
		check(c.run.oaths.count("STOP") == 1 and c.discoveries.spent.has(6) and c.current.oil == 45. and c.run.embers == initial_embers, "The settled discovery retains exactly one oath without a second oil charge")
		if replay == 0:
			check(c.load_manual_save() and c.current.oil == 85. and "STOP" not in c.run.oaths and not c.discoveries.spent.has(6) and c.legacy.oath_archive.has("STOP"), "Earlier manual slot rewinds the event's choices and keeps the historical inscription")

	check(c.travel_to_site(3), "The main route is reachable after a snow branch")
	c.run.embers = 100
	var prior_tier: int = c.run.blueprints.get("ballista",1)
	check(c.save_at_campfire(), "Save before buying a blueprint")
	for replay in 2:
		stand(c.discoveries.PLACES[4][1])
		c.discoveries.upgrade(4,"ballista")
		check(c.run.blueprints.ballista == prior_tier + 1 and c.run.embers == 70 and c.discoveries.spent.has(4), "The smith sells a single upgrade at the agreed cost")
		if replay == 0:
			check(c.load_manual_save() and c.run.embers == 100 and c.run.blueprints.get("ballista",1) == prior_tier and c.legacy.blueprint_archive.ballista == prior_tier + 1, "The earlier manual slot restores the previous purchase state and keeps the archived plan")
	world.trail_guide.set_difficulty_tier(2)
	check(c.travel_to_site(3,true) and c.extreme_mode, "Select the extreme watch for the same camp")
	check(c.save_at_campfire(), "Manual slot captures the selected challenge")
	await reload_world()
	check(c.extreme_mode and world.trail_guide.difficulty_tier == 2, "Relaunch restores the extreme watch and map selection")
	prepare_watch_ring()
	check(c.begin_night(), "Begin the extreme watch before a failed defense")
	c.current.finish_guard(false)
	c.retry()
	check(not c.failed and not c.current.night and c.extreme_mode and world.trail_guide.difficulty_tier == 2,
		"Retry restores the extreme watch at the same difficulty")
	var hard_clears: int = c.legacy.challenges.sandstone.get("clears",0)
	for replay in 2:
		prepare_watch_ring()
		check(c.begin_night(), "Start the stored challenge")
		c.current.finish_guard(true)
		c.step(c.RETREAT_SECONDS)
		if c.forge: read_inscription(c.forge)
		c.step(c.DAWN_SECONDS)
		check(c.legacy.challenges.sandstone.clears == hard_clears + 1, "Rewinding one high watch does not increment the historical count twice")
		if replay == 0:
			check(c.load_manual_save() and c.hard_mode and c.extreme_mode and c.run.embers == 70, "High difficulty, its resources and the purchased blueprint restore together")
	c.restart_run()
	check(not c.hard_mode and not c.extreme_mode and world.trail_guide.difficulty_tier == 0, "New expeditions start on normal difficulty")
	check(c.run.blueprints.is_empty() and c.run.embers == 9 and c.run.oaths.is_empty(), "New expedition clears all in-run blueprints, rewards and active effects")

func verify_builds() -> void:
	camp("fallen_king")
	prepare_watch_ring()
	c.begin_night()
	var f=c.current
	var origin: Vector2=f.player
	c.legacy.levels = {"blade":3}
	var foe=f.combat.spawn(3,0)
	foe.position=origin+Vector2.RIGHT*134.
	f.aim=Vector2.RIGHT
	f.combat.slash()
	var hp: float=foe.health
	for i in 16: f.combat.player_sys.advance_strike(1./60.,f.combat.enemies)
	check(hp>foe.health,"Long blade reaches beyond ordinary range")
	c.legacy.levels.ring=3
	check(f.skill("ring")==3 and f.skill("blade")==3,"All learned weapons work together")
	# The hearth's inner barricades intentionally block attacks through the wall.
	# Sample a clear patch so this remains a geometry/contact test for every rendered ring.
	var ring_origin := Vector2.INF
	for candidate in [origin + Vector2(360., 0.), origin + Vector2(-360., 0.), origin + Vector2(0., 360.), origin + Vector2(0., -360.), origin + Vector2(520., 520.)]:
		f.player = candidate
		var clear := true
		for i in f.ring_count():
			if f.light_manager.is_blocked(f.player, f.ring_tip(i, 2.)):
				clear = false
				break
		if clear:
			ring_origin = candidate
			break
	check(ring_origin != Vector2.INF, "Ring contact fixture finds an unobstructed clearing")
	f.player = ring_origin
	f.ring_origin = ring_origin
	for i in f.ring_count():
		f.night_age=2.
		foe.removed = false
		foe.health = foe.max_health
		foe.ring_ready[i] = 0.
		foe.position=f.ring_tip(i,2.)
		hp=foe.health
		f._advance_skills(.016)
		check(foe.health<hp,"Each offset ring hits a target at its rendered contact point")
		var after: float=foe.health
		f._advance_skills(.016)
		check(foe.health==after,"Ring contact is debounced per enemy and ring")
	# Sample away from the hearth and installations so only the carried lamp can reveal these points.
	f.player = origin + Vector2(1200, 1200)
	var prior_radius := 0.0
	for rank in 4:
		c.legacy.levels.lamp = rank
		var radius: float = f.lamp_reach()
		check(radius > prior_radius, "Each early lamp upgrade extends the lit radius")
		prior_radius = radius
		f.refresh_lights()
		for side in 8:
			var direction := Vector2.from_angle(TAU * side / 8.)
			check(f.light_manager.is_position_lit(f.player + direction * radius * .95, true), "Rank %d illuminates bearing %d" % [rank, side])
			check(not f.light_manager.is_position_lit(f.player + direction * radius * 1.05, true), "Light ends beyond its radius")
	f.player = origin
	c.legacy.levels.lamp = 5
	f.aim = Vector2.RIGHT
	f.refresh_lights()
	foe=f.combat.spawn(3,0)
	foe.position=origin+Vector2.LEFT*100.
	hp=foe.health
	f._advance_skills(.5)
	check(foe.lamp_brand_left>0.,"A side or rear lamp can ignite a target")
	f.combat.enemy_sys.step_enemy(foe,.3)
	check(foe.health<hp,"Lamp burn deals damage over time")
	c.legacy.levels.lamp=1
func verify_keep_supplies() -> void:
	var works = c.works[c.Sites.index_of("root_keep")]
	var points: Array[Vector2] = []
	for cache: Array in works.field.manifest.cache:
		points.append(cache[0])
	# Check every nearby random roll, including spots a camp find can reuse.
	for group: Array in c.Salvage.LANDMARKS:
		for pixel: Vector2 in group.slice(1):
			if pixel.distance_to(works.field.manifest.fire) < 65.:
				points.append(pixel)
	for pixel in points:
		var ground: Vector3 = works.field.floor_at(works.field.to_field(pixel))
		var xz := Vector2(ground.x, ground.z)
		var target := ground + Vector3.UP * .18
		var eye: Vector3 = target + world.field_view_direction(xz) * world.FOLLOW_DISTANCE
		var ray := PhysicsRayQueryParameters3D.create(eye, target, 1, [world.walker.get_rid()])
		var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(ray)
		check(hit.is_empty(), "Keep supply at %s must be visible from the field camera (%s)" % [pixel, hit.get("collider", "")])
		check(world.walker.Water.depth_at(ground) < .02, "Keep supply sits on dry ground: %s" % pixel)

func verify_machines() -> void:
	verify_keep_supplies()
	for id in ["charcoal_kilns","watermill"]:
		camp(id)
		var f=c.current
		var house: Node3D=c.works[c.active].get_node("双窑" if id=="charcoal_kilns" else "磨房")
		var middle:=house.global_position+Vector3.UP
		var query:=PhysicsRayQueryParameters3D.create(middle+Vector3.RIGHT*4.,middle,1)
		var hit:=house.get_world_3d().direct_space_state.intersect_ray(query)
		check(not hit.is_empty() and house.is_ancestor_of(hit.collider),"Solid walls block the walker at %s"%id)
		c.run.bone=50
		c.run.embers=50
		stand(f.manifest.cache[0][0])
		check(c.collect(0),"Recovered local machinery part")
		stand(f.manifest.sites[0][1])
		check(c.repair_installation(0),"Local part repairs the machine")
		stand(f.manifest.fire)
		prepare_watch_ring()
		c.begin_night()
		stand(f.manifest.sites[0][1])
		var channels := 2 if id=="charcoal_kilns" else 1
		for lane in channels:
			f.aim=f.player.direction_to(f.paths[lane][0])
			f.machine_active=0.
			f.machine_wait=0.
			check(f.operate_industry() and f.channel==lane,"Aiming operates the correct physical lane")
			var mob=f.combat.spawn(0,lane)
			var moth=f.combat.spawn(2,lane)
			var track: PackedVector2Array = f.machine_channel(lane)
			mob.position=track[roundi((track.size()-1)*.65)]
			moth.position=mob.position
			var old: Vector2=mob.position
			var hp: float=mob.health
			f._step_machine(.02)
			if id=="charcoal_kilns": check(mob.health<hp and mob.burned>0.,"Selected duct burns the pack")
			else:
				check(mob.position.distance_to(old)>1. and moth.position==old,"Grain chain drags ground enemies only")
				mob.position=f.paths[lane][0]
				f.work_pulse=0.
				f._step_machine(.02)
				check(mob.position==f.paths[lane][0],"The wheel does not pull monsters on the distant riverbank")
		# At full health and max rank the machine is the only remaining interaction.
		var slot = f.combat.towers[0]
		slot.level = 3
		slot.health = slot.max_health
		var works = c.works[c.active]
		works.set_activity(true, true)
		check(not works.sites[0].mark.highlighted, "An active bellows or cooling mill drops its interaction outline")
		f.machine_wait = 0.
		f.machine_active = 0.
		works.set_activity(true, true)
		check(works.sites[0].mark.highlighted, "The machine outline returns when it can be operated again")
		if id == "charcoal_kilns":
			stand(f.manifest.fire)
			var fuel: int = c.run.embers
			for lane in 2:
				f.machine_wait = .01
				f._step_machine(.02)
				check(f.channel == lane and f.machine_active > 0. and c.run.embers == fuel, "Repaired bellows alternate lanes automatically without spending carried embers")
func verify_boss() -> void:
	for slain in [false,true]:
		camp("obsidian_wall")
		c.rewarded.erase(c.night_key())
		prepare_watch_ring()
		c.begin_night()
		var field = c.current
		var schedule: Array = field.spawner.schedule
		field.spawner.cursor = schedule.find_custom(func(row): return row[3])
		var entry: Array = schedule[field.spawner.cursor]
		check(field.scheduled_spawn(entry[1], entry[2]), "The herald appears on its scheduled route")
		var boss = field.combat.enemies[-1]
		c.legacy.levels["blade"] = 6
		field.aim = Vector2.RIGHT
		boss.position = field.player + Vector2.RIGHT * 48.
		for cut in 2:
			field.combat.player_sys.reset_cooldowns()
			field.combat.slash(true)
			for tick in 66:
				field.combat.player_sys.advance_strike(1./60., field.combat.enemies)
				field.primary.step_waves(1./60.)
		check(boss.health > boss.max_health * .5 and boss.health < boss.max_health, "The final boss takes real damage and survives two sixth-rank charged cuts with its sword waves")
		var first_clear: bool = not c.cleared_sites.has("obsidian_wall") and not c.hard_mode
		if slain: c.current.combat.damage_enemy(boss, boss.max_health, true, true)
		c.current.finish_guard(true)
		c.step(c.RETREAT_SECONDS)
		if c.forge: c._receive_oath(c.forced_oath())
		check(is_instance_valid(c.ending_score.player) == first_clear, "Only a campaign-ending northern dawn starts the score")
		c.step(c.DAWN_SECONDS)
		await process_frame
		check(("北墙誓物" in c.run.relics)==slain,"Herald trophy requires a kill before dawn")
		if not slain:
			check(c.walking_to_stele, "The first North Wall victory starts the journey to the stele")
			await verify_ending()

func verify_north_wall_builds() -> void:
	camp("obsidian_wall")
	prepare_watch_ring()
	c.begin_night()
	var f=c.current
	for fixture: Array in [["blade",false,7], ["blade",true,8], ["ring",false,8], ["lamp",false,8]]:
		var build: String = fixture[0]
		var centered: bool = fixture[1]
		c.legacy.levels = {build:6}
		c.run.oaths.assign(["DUST"] if build=="blade" else ["MARK"] if build=="ring" else ["MIGHT","MARK"])
		f.combat.clear_enemies()
		stand(f.manifest.fire)
		f.aim=Vector2.RIGHT
		f.lantern_on=true
		f.refresh_lights()
		var squad := []
		for i in 12:
			var foe=f.combat.spawn(0,i%3)
			var angle: float=lerpf(-1.1,1.1,i/11.) if build=="blade" else i*TAU/12.
			foe.position=f.player+Vector2.from_angle(angle)*(100.+i%3*7.)
			if centered and i==6:
				foe.position = f.player + Vector2.RIGHT * 99.
			squad.append(foe)
		if build=="blade":
			check(f.combat.slash(true), "Begin a charged cut through the North Wall formation")
			# Four targets share the 100-unit arc; subpixel rounding must not
			# pull the strike off the enemy closest to the player's aim (index 6).
			var expected: Vector2 = f.player.direction_to(squad[6].position)
			check(f.combat.player_sys.strike_facing.is_equal_approx(expected),
				"Equal-range targets should lock to the one closest to the facing direction")
			for frame in 60:
				f.combat.player_sys.tick(1./60.,f.combat.enemies)
				f.primary.step_waves(1./60.)
		else:
			for frame in 300:
				f.night_age=(frame+1)/60.
				f._advance_skills(1./60.)
				if build=="lamp":
					for foe in squad:
						if not foe.removed: f.combat.enemy_sys.step_enemy(foe,1./60.)
		var kills:=squad.filter(func(foe):return foe.removed).size()
		var label := build + (" (center target)" if centered else " (split center)" if build=="blade" else "")
		print("North wall ",label,": ",kills,"/12")
		check(kills>=fixture[2],"A completed %s should clear the dense formation"%label)
	c.run.oaths.clear()

func verify_bell() -> void:
	camp("sandstone")
	prepare_watch_ring()
	c.begin_night()
	var f=c.current
	var bell=f.combat.spawn(6,0)
	var crawler=f.combat.spawn(0,0)
	bell.position=f.player+Vector2.RIGHT*55.
	crawler.position=bell.position+Vector2.RIGHT*140.
	bell.special=0.
	f.combat.enemy_sys.toll(bell,.65)
	check(bell.charge>0. and crawler.rallied==0.,"Bell precedes the rally")
	f.aim=Vector2.RIGHT
	f.combat.slash()
	for i in 24: f.combat.player_sys.advance_strike(1./60.,f.combat.enemies)
	check(bell.charge==0. and bell.special>0.,"A sword contact interrupts the raised bell")
	bell.special=0.
	f.combat.enemy_sys.toll(bell,1.36)
	check(crawler.rallied>0.,"Completed toll rallies nearby crawlers")

	var wave = f.spawner
	wave.cursor = wave.schedule.find_custom(func(row): return row[3])
	var entry: Array = wave.schedule[wave.cursor]
	check(f.scheduled_spawn(entry[1], entry[2]), "The scheduled bell champion enters")
	var boss = f.active_boss()
	if boss == null: return
	bell.position += Vector2.UP * 160.
	boss.position = f.player + Vector2.RIGHT * 40.
	boss.special = 0.
	crawler.rallied = 0.
	f.combat.enemy_sys.toll(boss, .65)
	var actor = f.combat.player_sys
	actor.strike_heavy = true
	actor.strike_facing = Vector2.RIGHT
	actor.resolve_cut(f.combat.enemies)
	check(boss.health < boss.max_health and boss.charge >= .65 and boss.hit_hold == 0., "A heavy cut lands during the champion's toll without delaying it")
	f.combat.enemy_sys.toll(boss, .71)
	check(crawler.rallied > 0., "The struck bell champion finishes its rally")

func verify_mastery() -> void:
	var book=c.legacy
	book.levels.clear()
	for gear: String in ["blade","ring","lamp","step","bolt"]:
		book.levels[gear]=book.Lessons.MAX_RANK
	book.pending=0
	book.xp=book.threshold()-1
	book.award("test/full",1)
	check(book.pending==0 and book.lesson_offers().is_empty(),"Fully trained loadout stops offering upgrades")
	book.last_family="blade"
	var owned: Array=book.AFFINITY.blade.duplicate()
	owned.erase("DUST")
	var hand: Array=book.offers(owned,"","mastery")
	var reroll: Array=book.offers(owned,"","mastery",hand)
	check("DUST" in hand and "DUST" in reroll,"Even the last unowned affinity can reappear on reroll")

func read_inscription(page) -> void:
	page.finish_inscription()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	page._input(click)
