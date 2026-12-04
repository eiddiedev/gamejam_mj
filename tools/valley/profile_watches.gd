extends SceneTree
## Fixed-seed combat telemetry. Drive the real fields at the project physics tick rate.
## An extinguished camp is recorded before the next camp is staged, so all eight get coverage.
## --strategy=opening_specialist --through-six measures the first terminal weapon.
## --strategy=ring_specialist --seed=31849 tests a player who always takes offered rings.
## --charge-input uses normal charge/release timing for no-relic and weapon-specialist runs.
## --fixed-loadout=bare (or a weapon ID) compares the bare sword or a single
## rank-one card on watches 1, 2 and 8, with the same supplies and no further picks.
const STAGE := "res://scenes/valley/ValleyVigil.tscn"
const Lessons := preload("res://scripts/valley/VigilLessons.gd")
const SEED := 31847
var profile := ""
var failed := false
var player_cut := false
var last_remote_contact := false
var last_scheduled_kill := -1.
var manual := 0
var machine := 0
var auto_kills := 0
var choices: Array[String] = []
var offers: Dictionary = {}
var time_step := 1.0 / float(Engine.physics_ticks_per_second)
var watch_seed := SEED
var fixed_loadout := ""

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var previous := OS.get_environment("NIGHTWATCH_PROFILE")
	var had_profile := OS.has_environment("NIGHTWATCH_PROFILE")
	profile = OS.get_cache_dir().path_join("vigil-watch-balance-%d-%d.save" % [OS.get_process_id(),Time.get_ticks_usec()])
	OS.set_environment("NIGHTWATCH_PROFILE",profile)
	var modes := ["no_relic","local_machine","ring_specialist","idle_control","legacy_v3","cycle_two"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--strategy="):
			modes.assign([arg.trim_prefix("--strategy=")])
		elif arg.begins_with("--seed="):
			watch_seed = arg.trim_prefix("--seed=").to_int()
		elif arg.begins_with("--fixed-loadout="):
			fixed_loadout = arg.trim_prefix("--fixed-loadout=")
			if fixed_loadout != "bare" and not Lessons.NAMES.has(fixed_loadout):
				push_error("Unknown fixed loadout: " + fixed_loadout)
				quit(2)
				return
	if not fixed_loadout.is_empty():
		modes.assign([fixed_loadout])
	for mode: String in modes:
		if await measure(mode) != true: failed = true
	if had_profile: OS.set_environment("NIGHTWATCH_PROFILE",previous)
	else: OS.unset_environment("NIGHTWATCH_PROFILE")
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	quit(1 if failed else 0)

func measure(mode: String) -> bool:
	seed(watch_seed)
	var locked := not fixed_loadout.is_empty()
	var charge_input := locked or ("--charge-input" in OS.get_cmdline_user_args() and mode in ["no_relic","opening_specialist","ring_specialist"])
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	if mode == "legacy_v3":
		var old := FileAccess.open(profile,FileAccess.WRITE)
		old.store_var({"version":3,"levels":{"lamp":3,"lamp_frost":3},"last_family":"lamp","expedition_picks":6,"learned":6,"xp":18,"seed_value":SEED})
		old.close()
	var world = load(STAGE).instantiate()
	root.add_child(world)
	await physics_frame
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	var c = world.campaign
	c.legacy.file_path = ""
	if mode == "cycle_two":
		c.cleared_sites["obsidian_wall"] = 1
		c.legacy.levels["blade"] = 2
		c.continue_cycle()
		if c.run.cycle != 2 or c.legacy.strength("blade") != 0: failed = true
	if mode == "legacy_v3" and (c.legacy.strength("lamp") != 6 or c.legacy.xp != 18): failed = true
	c.legacy.seed_value = watch_seed
	c.run.relics.clear()
	choices.clear()
	offers.clear()
	var first_form := 0
	var signature := 0
	var mastered := 0
	var first_terminal_at := -1.
	var terminal_weapon := ""
	var preferred := "ring" if mode == "ring_specialist" else ""
	for index in 8:
		if locked:
			if index not in [0,1,7]: continue
			c.run.oaths.clear()
			if index == 1: c.run.oaths.append("SWORE")
			c.run.embers = 60
			c.run.bone = 30
			c.legacy.levels.clear()
			if fixed_loadout != "bare": c.legacy.levels[fixed_loadout] = 1
		if index == 6 and "--through-six" in OS.get_cmdline_user_args(): break
		if index > 0 and "--first-watch" in OS.get_cmdline_user_args(): break
		if mode == "idle_control" and index not in [2,3]: continue
		var f = c.encounters[index]
		if locked: f.combat.set_vitality_rank(c.legacy.strength("vitality"))
		c.failed = false
		c.retreat_left = 0.
		c.dawn_left = 0.
		c.chapter = index
		c.legacy.finale_unlocked = index >= 4
		world.walker.place_at(f.manifest.fire)
		c.select_site(index)
		for i in f.combat.towers.size():
			if i < 2 or (mode == "local_machine" and i < 3):
				f.combat.towers[i].install(f.support_kind[i],1,160.)
		f.combat.player_sys.cut_resolving.connect(func(): player_cut = true)
		f.combat.player_sys.cut_resolved.connect(func(): player_cut = false)
		f.combat.enemy_felled.connect(track_kill)
		if not c.begin_night():
			push_error("Cannot light %s in %s" % [f.manifest.id,mode])
			world.free()
			return false
		var ledger: Array[Dictionary] = []
		var elapsed := 0.
		var quiet := 0.
		var longest := 0.
		var quiet_ended_at := 0.
		var last_approach := -1.
		var first_sword_range := -1.
		var pick_times: Array[float] = []
		last_scheduled_kill = -1.
		var targeted: Dictionary = {}
		var floor_fire := 100.
		var window_fire := 100.
		var window_idle := 0.
		var window_quiet := 0.
		var window_pick := choices.size()
		var heard := {}
		var peak := 0
		var groups := 0
		var before_group := false
		var action_ready := 0.
		var repairs := 0
		var pickups := choices.size()
		var total_manual := 0
		var total_auto := 0
		var total_machine := 0
		manual = 0
		machine = 0
		auto_kills = 0
		while f.night and elapsed < f.watch_length + 1.:
			var nearest = null
			var nearest_d := INF
			var engaged := 0
			for foe in f.combat.enemies:
				if foe.removed: continue
				var identity: int = foe.get_instance_id()
				var took_hit: bool = foe.health < float(targeted.get(identity,foe.health))
				targeted[identity] = foe.health
				var distance: float = foe.position.distance_squared_to(f.player)
				if first_sword_range < 0. and distance <= 102.**2:
					first_sword_range = snappedf(elapsed, .1)
				if distance < nearest_d:
					nearest = foe
					nearest_d = distance
				if took_hit or distance < 165.**2 or foe.attack_target != 0 or foe.position.distance_squared_to(Vector2.ZERO) < 120.**2:
					heard[foe.get_instance_id()] = true
					engaged += 1
					if last_approach < 0. and foe.receipt == str(f.spawner.schedule.size()-1):
						last_approach = snappedf(elapsed,.1)
			quiet = quiet + time_step if engaged == 0 and not last_remote_contact else 0.
			window_quiet = window_quiet + time_step if engaged == 0 and not last_remote_contact else 0.
			window_idle = maxf(window_idle,window_quiet)
			last_remote_contact = false
			if quiet > longest:
				longest = quiet
				quiet_ended_at = elapsed
			peak = maxi(peak,engaged)
			if engaged >= 3 and not before_group: groups += 1
			before_group = engaged >= 3
			if nearest != null: f.aim = f.player.direction_to(nearest.position)
			action_ready -= time_step
			var post := Vector2.ZERO
			if mode == "local_machine" and action_ready <= 0. and nearest != null:
				if f.manifest.has("industry") or f.manifest.has("echo_origin") or f.manifest.id == "high_bridge":
					post = f.slot_points[0]
					if f.near_machine() and f.machine_wait <= 0.:
						f.operate_industry()
						action_ready = 10.
					if f.can_ring_jaw() and f.ring_jaw():
						action_ready = 10.
				elif f.manifest.has("lever"):
					post = f.to_field(f.manifest.lever)
					if f.player.distance_to(post) < c.HEARTH_REACH and f.toggle_crossing():
						action_ready = 24.
				else:
					for tower in f.combat.towers:
						if tower.kind == "oil" and tower.burn <= 0. and nearest.position.distance_to(tower.position) < 75.:
							if f.combat.tower_sys.ignite(tower,f.combat.enemies):
								action_ready = 12.
			if charge_input:
				guard_with_sword(f,nearest,nearest_d,engaged)
			elif mode != "idle_control" and nearest != null and nearest_d < 118.**2:
				f.combat.slash(nearest.kind in [3,5,6] or engaged >= 3)
			elif f.player.distance_to(post) > 20.:
				f.move_watcher_in_world(f.player,f.player.direction_to(post)*minf(113.*time_step,f.player.distance_to(post)),12.)
			if mode != "idle_control" and f.player.length() < c.HEARTH_REACH and (f.fire_hp < 62. or f.oil < 22.) and c.run.embers >= 9:
				var refuel := InputEventKey.new()
				refuel.physical_keycode = KEY_I if f.fire_hp < 62. else KEY_O
				refuel.pressed = true
				c.handle(refuel)
				repairs += 1
			f.step_guard(time_step)
			elapsed += time_step
			if locked: c.legacy.pending = 0
			while c.legacy.pending > 0:
				var hand: Array = c.legacy.lesson_offers()
				if hand.is_empty():
					break
				for card in hand: offers[card] = int(offers.get(card,0)) + 1
				var pick: String = hand[(choices.size()+1)%hand.size()]
				if mode in ["opening_specialist","ring_specialist"]:
					if preferred.is_empty(): preferred = hand[0]
					pick = preferred if preferred in hand else hand[0]
				if not c.legacy.learn(pick):
					failed = true
					break
				choices.append(pick)
				pick_times.append(snappedf(elapsed, .1))
				if c.legacy.strength("ring") >= 2 and first_form == 0: first_form = index + 1
				if c.legacy.strength("ring") >= 4 and signature == 0: signature = index + 1
				if c.legacy.strength(pick) == 6 and mastered == 0:
					mastered = index + 1
					terminal_weapon = pick
					first_terminal_at = snappedf(elapsed,.1)
					if mastered < 5: failed = true
			floor_fire = minf(floor_fire,f.fire_hp)
			window_fire = minf(window_fire,f.fire_hp)
			if elapsed >= (ledger.size()+1)*30. or not f.night:
				ledger.append({"s":roundi(elapsed),"contact":heard.size(),"peak":peak,"group":groups,"manual":manual,"auto":auto_kills,"machine":machine,"fire":snappedf(window_fire,.1),"max_idle":snappedf(window_idle,.1),"rescue_used":f.rescued,"picks":choices.size(),"chosen":choices.slice(window_pick)})
				window_fire = f.fire_hp
				window_idle = 0.
				window_quiet = 0.
				window_pick = choices.size()
				total_manual += manual
				total_auto += auto_kills
				total_machine += machine
				heard.clear()
				peak = 0
				groups = 0
				manual = 0
				auto_kills = 0
				machine = 0
		if last_approach < 0.: last_approach = last_scheduled_kill
		var won: bool = f.fire_hp > 0. and elapsed >= f.watch_length
		print("WATCH ", JSON.stringify({"mode":mode,"camp":f.manifest.id,"planned":f.spawner.schedule.size(),"won":won,"rescue":f.rescued,
			"max_idle":snappedf(longest,.1),"idle_ended_at":snappedf(quiet_ended_at,.1),"last_contact":last_approach,"first_sword_range":first_sword_range,"pick_times":pick_times,"minimum_fire":snappedf(floor_fire,.1),"refuels":repairs,"kills":f.combat.kills,
			"manual":total_manual,"auto":total_auto,"machine":total_machine,"new_picks":choices.slice(pickups),"slices":ledger}))
		if won:
			var word: String = c.forced_oath()
			if not word.is_empty() and word not in c.run.oaths: c.run.oaths.append(word)
		await process_frame
	print("BUILD ",JSON.stringify({"mode":mode,"seed":watch_seed,"chosen":choices,"offered":offers,"second_ring_stage":first_form,"homing_stage":signature,"terminal_weapon":terminal_weapon,"terminal_stage":mastered,"terminal_stage_seconds":first_terminal_at}))
	if mode == "opening_specialist" and "--through-six" in OS.get_cmdline_user_args() and mastered not in [5,6]:
		push_error("The focused starter did not evolve on watch five or six")
		failed = true
	world.free()
	await process_frame
	return true

func guard_with_sword(field, nearest, distance_squared: float, engaged: int) -> void:
	var actor = field.combat.player_sys
	if nearest == null or distance_squared >= 175.**2:
		actor.cancel_charge()
	elif actor.charge_started:
		if actor.charge_seconds > .44 and actor.slash_left < .12 and distance_squared < 124.**2:
			field.combat.release_attack()
	elif (engaged >= 3 or nearest.kind in [3,5,6]) and actor.slash_left <= .43:
		field.combat.start_charge()
	elif distance_squared < 96.**2 and actor.slash_left <= .12:
		field.combat.slash()
	if field.player.length() > 18.:
		field.move_watcher_in_world(field.player,field.player.direction_to(Vector2.ZERO)*minf(113.*time_step,field.player.length()),12.)

func track_kill(foe) -> void:
	last_remote_contact = true
	var field = foe.get_parent().battle
	if foe.receipt == str(field.spawner.schedule.size()-1):
		last_scheduled_kill = snappedf(field.night_age,.1)
	if player_cut:
		manual += 1
		return
	for frame in get_stack():
		if frame.function in ["_step_machine","ignite","ring_jaw"]:
			machine += 1
			return
	auto_kills += 1
