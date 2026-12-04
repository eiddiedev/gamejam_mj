extends RefCounted

const BUFF_KEYS := ["pending_shield_rivet", "pending_horn_dread", "pending_wine_flame", "pending_cauldron_regen", "run_millstone_stacks"]

static func ids(c, indices: Array) -> Array:
	return indices.map(func(index): return c.Sites.CAMPS[index].id)

static func build_snapshot(c, phase: String) -> Dictionary:
	var sites := {}
	for i in c.visited_camps:
		var f = c.encounters[i]
		var slots := []
		for slot_index in f.combat.towers.size():
			var t = f.combat.towers[slot_index]
			slots.append([t.kind,t.level,t.health,t.max_health,t.lit,t.spent,f.manifest.sites[slot_index][0]])
		sites[f.manifest.id] = {"towers":slots,"fire":f.fire_hp,"oil":f.oil,"hp":f.combat.player_hp,"herald_slain":f.herald_slain,"hard_giants":f.hard_giants_slain,
			"iron":f.combat.iron_heart_equipped,"hollow":f.combat.hollow_bone_equipped,"hp_max":f.combat.player_hp_max,"crystals":f.crystals,"detour":f.detour_open,
			"lantern":f.lantern_on,"kills":f.combat.kills,"cache":c.works[i].caches.map(func(item): return item.available)}
	var state := {}
	for key in ["cycle","embers","bone","blueprints","relics","oaths","ally","speed_bonus"]:
		state[key] = c.run.get(key)
	var buffs := {}
	for key: String in BUFF_KEYS: buffs[key] = c.get(key)
	var giants = c.world.giant_relics
	var relics := {}
	for item in giants.pois:
		relics[item.id] = [item.collected, item.hits]
	var jars: Array = giants.cracked_jars.map(func(jar): return 4 if jar.detonated else int(jar.hits))
	return {"ending_seen":c.ending_seen,"growth_ver":1,"pacing_ver":4,"phase":phase,"active":c.current.manifest.id,"chapter":c.Sites.CAMPS[c.chapter].id,
		"hard":c.hard_mode,"watch_serial":c.watch_serial,"cleared":c.cleared_sites,"completed":c.completed_watches,"gained_oath":c.gained_oath,
		"expedition":c.legacy.expedition_snapshot(),"elapsed":c.run_elapsed,"buffs":buffs,"giants":relics,"jars":jars,
		"living":c.world.living_world.snapshot(),"feet":c.world.walker.global_position,"spent":ids(c,c.side_spent),"sites":sites,"state":state,
		"wood":Vector2i(c.wood_left,c.wood_carried),"gear":c.gear,"discoveries":c.discoveries.spent,
		"manual_march":phase == "march" and c.escort.path.is_empty(),
		"march_cache":c.works[c.active].caches.map(func(item):return item.available) if phase == "march" else [],
		"pending_wood":c.discoveries.pending_wood,"wild":c.wild_supplies.map(func(item):return item.available),
		"rewarded":c.rewarded,"forge_refresh":c.forge_refresh}.duplicate(true)

static func write(c, phase: String) -> void:
	if c.survey or c.restoring:
		return
	c.legacy.remember_blueprints(c.run.blueprints)
	c.legacy.checkpoint = build_snapshot(c, phase)
	c.legacy.save()

static func write_manual(c) -> Dictionary:
	if c.survey or c.restoring or c.current == null:
		return {}
	c.legacy.remember_blueprints(c.run.blueprints)
	var snap := build_snapshot(c, "day")
	snap["saved_at"] = Time.get_datetime_string_from_system(false, true)
	snap["camp_title"] = str(c.current.manifest.title)
	c.legacy.manual_save = snap
	c.legacy.checkpoint = snap.duplicate(true)
	c.legacy.save()
	return snap

static func restore_manual(c) -> bool:
	if c.legacy.manual_save.is_empty(): return false
	c.legacy.checkpoint = c.legacy.manual_save.duplicate(true)
	restore(c, true)
	c.legacy.save()
	return true

static func restore(c, rebuild := false) -> void:
	var s: Dictionary = c.legacy.checkpoint.duplicate(true)
	if s.is_empty(): return
	c.restoring = true
	c.legacy.restore_expedition(s.get("expedition", {}))
	for key in s.state:
		if key in ["oaths","relics"]:
			c.run.get(key).assign(s.state[key])
		else:
			var value = s.state[key]
			c.run.set(key, value.duplicate(true) if value is Dictionary else value)
	if rebuild: c.reset_land()
	if c.walking_to_stele: c.escort.stop(c.world.walker)
	c.walking_to_stele = false
	c.ending_seen = s.get("ending_seen", false)
	c.failed = false
	c.finished = false
	c.dawn_left = 0.
	c.retreat_left = 0.
	c.visited_camps.clear()
	for id in s.sites:
		var index: int = c.Sites.index_of(id)
		if index < 0: continue
		c.visited_camps.append(index)
		c.legacy.explored[id] = true
		var f = c.encounters[index]
		var data: Dictionary = s.sites[id]
		f.fire_hp = data.fire
		f.herald_slain = data.get("herald_slain", false)
		f.hard_giants_slain = data.get("hard_giants", 0)
		f.oil = data.oil
		f.lantern_on = data.get("lantern", true)
		f.combat.enemy_sys.kills = data.get("kills", 0)
		f.combat.player_sys.clear_vitality_recovery()
		f.combat.player_hp_max = data.hp_max
		f.combat.player_hp = data.hp
		f.combat.iron_heart_equipped = data.iron
		# Before the charm existed, a reduced cap recorded whether the casket
		# had already taken effect at this particular camp.
		var old_full_hp := 120.0 if f.combat.iron_heart_equipped else 100.0
		f.combat.hollow_bone_equipped = data.get("hollow", "空壳骨匣" in c.run.relics and data.hp_max < old_full_hp)
		f.detour_open = data.detour
		f.crystals.assign(data.crystals.duplicate(true))
		# Numeric saves can contain both the old fixed fence and its ring replacement.
		# Keep the better rank, then the healthier of two equal-rank installations.
		var by_id := {}
		for i in data.towers.size():
			var row: Array = data.towers[i]
			var tower_id: String
			if row.size() >= 7:
				tower_id = str(row[6])
			elif i < f.legacy_tower_ids.size():
				tower_id = f.legacy_tower_ids[i]
			else:
				continue
			for id_now: String in f.legacy_rail_destinations.get(tower_id, [tower_id]):
				var prior: Array = by_id.get(id_now, [])
				if prior.is_empty() or row[1] > prior[1] or (row[1] == prior[1] and row[2] > prior[2]):
					by_id[id_now] = row
		for i in f.combat.towers.size():
			var row: Array = by_id.get(f.manifest.sites[i][0], [])
			var t = f.combat.towers[i]
			if row.is_empty() or row[1] == 0:
				t.clear()
				continue
			t.install(row[0],row[1],row[3])
			t.health = row[2]
			t.lit = row[4]
			t.spent = row[5]
		for i in mini(c.works[index].caches.size(),data.cache.size()):
			c.works[index].caches[i].available = data.cache[i]
		c.works[index].sync()
	for i in mini(s.wild.size(),c.wild_supplies.size()):
		c.wild_supplies[i].available = s.wild[i]
	c.gear = s.gear.duplicate()
	c.discoveries.spent = s.discoveries.duplicate()
	c.discoveries.pending_wood = s.pending_wood
	c.rewarded = s.rewarded.duplicate()
	c.forge_refresh = s.get("forge_refresh",{}).duplicate()
	c.wood_left = s.wood.x
	c.wood_carried = s.wood.y
	c.chapter = clampi(c.Sites.index_of(s.chapter), 0, c.Sites.MAIN_COUNT - 1)
	# Since v4 a main camp opens on arrival. Its local state is saved on that same frame.
	if int(s.get("pacing_ver", 1)) >= 4:
		var last_arrival := 0
		for index: int in c.visited_camps:
			if index < c.Sites.MAIN_COUNT:
				last_arrival = maxi(last_arrival, index)
		c.chapter = mini(c.chapter, last_arrival)
	c.hard_mode = s.get("hard", false)
	c.watch_serial = s.get("watch_serial", 1)
	c.gained_oath = s.get("gained_oath", "")
	c.cleared_sites = s.get("cleared", {}).duplicate()
	c.side_spent.clear()
	for id in s.spent:
		var index: int = c.Sites.index_of(id)
		if index >= c.Sites.MAIN_COUNT: c.side_spent.append(index)
	var phase: String = s.phase
	if int(s.get("pacing_ver",1)) < 3:
		phase = migrate_watches(c, s)
	if not s.has("growth_ver"): c.grant_main_clear_training()
	c.completed_watches = s.get("completed", c.cleared_sites).duplicate()
	for id: String in c.run.oaths:
		if not c.legacy.oath_archive.has(id): c.legacy.oath_archive[id] = "旧碑文"
	for id in c.cleared_sites:
		if not c.legacy.challenges.has(id): c.legacy.challenges[id] = {}
	c.run_elapsed = s.get("elapsed", 0.)
	for key: String in BUFF_KEYS:
		if s.get("buffs", {}).has(key): c.set(key, s.buffs[key])
	var giants = c.world.giant_relics
	for i in giants.pois.size():
		var item: Dictionary = giants.pois[i]
		if not s.get("giants", {}).has(item.id): continue
		var data: Array = s.giants[item.id]
		item.hits = data[1]
		if data[0]: giants.consume_poi(i, false)
	for i in mini(giants.cracked_jars.size(), s.get("jars", []).size()):
		var value: Variant = s.jars[i]
		var hits := (4 if value else 0) if typeof(value) == TYPE_BOOL else clampi(int(value),0,4)
		giants.cracked_jars[i].hits = hits
		if hits == 4: giants.detonate_jar(i, false)
	c.world.living_world.restore_snapshot(s.get("living", {}))
	c.world.minimap.set_giant_pois(giants.poi_markers())
	c.world.trail_guide.set_giant_pois(giants.poi_markers())
	c.world.minimap.set_living_pois(c.world.living_world.map_markers())
	c.world.trail_guide.set_living_pois(c.world.living_world.map_markers())
	var active: int = maxi(0, c.Sites.index_of(s.active))
	# V3 paid the first victory at the old fire and opened the next map pin.
	# Only continue an automatic save with an as-yet unvisited next main camp.
	if int(s.get("pacing_ver",1)) == 3 and phase == "day" and not s.has("saved_at") and not c.hard_mode \
			and c.chapter == active + 1 and c.chapter < c.Sites.MAIN_COUNT and c.chapter not in c.visited_camps \
			and int(c.cleared_sites.get(s.active,0)) == 1 and c.completed_watches.has(s.active):
		active = c.chapter
		phase = "march"
	if phase == "march" and active > 0 and active < c.Sites.MAIN_COUNT and active not in c.visited_camps:
		c.chapter = mini(c.chapter,active - 1)
	if phase == "march":
		var cache: Array = s.get("march_cache", [])
		for i in mini(cache.size(), c.works[active].caches.size()):
			c.works[active].caches[i].available = cache[i]
	if s.phase == "finished":
		c.world.walker.place_at_world(c.safe_camp_stand(c.encounters[active]))
		c.world.walker.face_point(c.encounters[active].floor_at(Vector2.ZERO))
	elif not rebuild and phase == "day" and DisplayServer.get_name() != "headless":
		# Every fresh desktop launch places the watcher cleanly at the current stage's spawn point facing the campfire.
		c.place_at_camp_spawn(active)
	else:
		var restore_pos: Vector3 = s.feet
		var fire_center: Vector3 = c.encounters[active].floor_at(Vector2.ZERO, .11)
		if Vector2(restore_pos.x, restore_pos.z).distance_to(Vector2(fire_center.x, fire_center.z)) < c.FIRE_EXCLUDE_RADIUS_M:
			c.world.walker.place_at_world(c.safe_camp_stand(c.encounters[active]))
			c.world.walker.face_point(fire_center)
		else:
			c.world.walker.place_at_world(restore_pos)
	c.world.focus = c.world.walker.global_position
	c.world.update_camera(1.)
	c.legacy.finale_unlocked = c.chapter >= 4
	c.select_site(active, phase == "march")
	if phase == "march" and s.get("manual_march", false): c.escort.stop(c.world.walker)
	for i in c.works.size(): c._apply_camp_state(i)
	match phase:
		"old_half_dawn":
			# The first of the former two watches had ended, but daylight may not have paid it yet.
			c._grant_night_supplies(c.current, "%d/%s/1" % [c.run.cycle, s.active], false)
			c.current.heal_fire(58.)
			c.current.oil = minf(100., c.current.oil + 50.)
			phase = "day"
		"dusk":
			c.announce("回到本关点火前 · 整备已恢复")
		"retreat", "forge", "dawn":
			c.current.ended = true
			c.current.night = false
			if phase == "retreat":
				c._begin_retreat()
			elif phase == "forge" and c.forced_oath() != "" and c.forced_oath() not in c.run.oaths:
				c._open_forge(c.forced_oath())
			else:
				phase = "dawn"
				c._begin_dawn()
			c.lighting.step(0.)
	if phase == "stele_ending":
		c._show_stele_ending()
	elif phase == "stele_walk" or (phase in ["day","finished"] and c.cycle_complete() and not c.ending_seen):
		phase = "stele_walk"
		c._begin_stele_walk()
	if phase.begins_with("discovery/"):
		c.discoveries.forge_here(int(phase.get_slice("/",1)),true)
		if not is_instance_valid(c.discoveries.overlay): phase = "day"
	c._apply_camp_state(c.active)
	c._refresh_map_access()
	c.restoring = false
	write(c, phase)

static func migrate_watches(c, s: Dictionary) -> String:
	for i in c.chapter: c.cleared_sites[c.Sites.CAMPS[i].id] = 1
	for id in s.spent:
		if c.rewarded.has("%d/%s/1" % [c.run.cycle, id]): c.cleared_sites[id] = 1
	var phase: String = s.phase
	if phase == "finished":
		c.cleared_sites[c.Sites.CAMPS[c.Sites.MAIN_COUNT - 1].id] = 1
		return "day"
	# A saved first half of an old two-night camp still has a boss watch outstanding.
	var old_night: int = s.get("night", 1)
	var prefix := "%d/%s/%d" % [c.run.cycle, s.active, old_night]
	var receipt := "%d/%s/watch-1" % [c.run.cycle, s.active]
	if phase == "dawn" and s.active in ["ossuary_hunt","sandstone","root_keep","obsidian_wall"] and old_night == 1:
		return "old_half_dawn"
	if c.rewarded.has(prefix) and phase in ["forge","dawn"]:
		c.rewarded[receipt] = true
	for key: String in c.legacy.claims.keys():
		if key.begins_with(prefix + "/"):
			c.legacy.claims[receipt + key.trim_prefix(prefix)] = true
	return phase
