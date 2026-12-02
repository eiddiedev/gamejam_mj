extends RefCounted

static func ids(c, indices: Array) -> Array:
	return indices.map(func(index): return c.Sites.CAMPS[index].id)

static func build_snapshot(c, phase: String) -> Dictionary:
	var sites := {}
	for i in c.visited_camps:
		var f = c.encounters[i]
		var slots := []
		for t in f.combat.towers:
			slots.append([t.kind,t.level,t.health,t.max_health,t.lit,t.spent])
		sites[f.manifest.id] = {"towers":slots,"fire":f.fire_hp,"oil":f.oil,"hp":f.combat.player_hp,
			"iron":f.combat.iron_heart_equipped,"four_way":f.four_way,"hp_max":f.combat.player_hp_max,"crystals":f.crystals.duplicate(true),"detour":f.detour_open,
			"cache":c.works[i].caches.map(func(item):return item.available)}
	var state := {}
	for key in ["cycle","embers","bone","blueprints","relics","oaths","ally","speed_bonus"]:
		state[key] = c.run.get(key)
	return {"pacing_ver":2,"phase":phase,"active":c.current.manifest.id,"chapter":c.Sites.CAMPS[c.chapter].id,
		"night":c.night_number,"resume":c.resumed_night,"prep":c.preparation,"resume_prep":c.resume_preparation,
		"feet":c.world.walker.global_position,"spent":ids(c,c.side_spent),"sites":sites,"state":state,
		"wood":Vector2i(c.wood_left,c.wood_carried),"gear":c.gear,"discoveries":c.discoveries.spent,
		"pending_wood":c.discoveries.pending_wood,"wild":c.wild_supplies.map(func(item):return item.available),
		"rewarded":c.rewarded,"forge_refresh":c.forge_refresh}.duplicate(true)

static func write(c, phase: String) -> void:
	if c.survey or c.restoring or c.legacy.fresh_start:
		return
	c.legacy.checkpoint = build_snapshot(c, phase)
	c.legacy.save()

static func write_manual(c) -> Dictionary:
	if c.survey or c.restoring or c.current == null:
		return {}
	var snap := build_snapshot(c, "day")
	snap["saved_at"] = Time.get_datetime_string_from_system(false, true)
	snap["camp_title"] = str(c.current.manifest.title)
	c.legacy.manual_save = snap
	c.legacy.checkpoint = snap.duplicate(true)
	c.legacy.save()
	return snap

static func restore_manual(c) -> bool:
	if c.legacy.manual_save.is_empty():
		return false
	c.legacy.checkpoint = c.legacy.manual_save.duplicate(true)
	restore(c)
	return true

static func restore(c) -> void:
	var s: Dictionary = c.legacy.checkpoint
	if s.is_empty():
		return
	c.restoring = true
	for key in s.state:
		if key in ["oaths","relics"]:
			c.run.get(key).assign(s.state[key])
		else: c.run.set(key,s.state[key])
	c.visited_camps.clear()
	for id in s.sites:
		var index: int = c.Sites.index_of(id)
		if index < 0: continue
		c.visited_camps.append(index)
		var f = c.encounters[index]
		var data: Dictionary = s.sites[id]
		f.fire_hp = data.fire
		f.oil = data.oil
		f.combat.player_hp_max = data.hp_max
		f.combat.player_hp = data.hp
		f.combat.iron_heart_equipped = data.iron
		f.four_way = data.four_way
		f.detour_open = data.detour
		f.crystals.assign(data.crystals.duplicate(true))
		for i in mini(f.combat.towers.size(),data.towers.size()):
			var row: Array = data.towers[i]
			var t = f.combat.towers[i]
			if row[1]>0:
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
	c.chapter = c.Sites.index_of(s.chapter)
	c.night_number = s.night
	c.resumed_night = s.resume
	c.resume_preparation = s.resume_prep
	c.side_spent.clear()
	for id in s.spent: c.side_spent.append(c.Sites.index_of(id))
	c.world.walker.global_position = s.feet
	c.world.focus = c.world.walker.global_position
	c.world.update_camera(1.)
	c.select_site(c.Sites.index_of(s.active),s.phase=="march")
	c.preparation = float(s.prep)
	if int(s.get("pacing_ver", 1)) < 2 and s.phase == "day":
		c.preparation = maxf(c.preparation, c.day_budget_for(c.active))
	for i in c.works.size(): c._apply_camp_state(i)
	c.world.minimap.set_open_camps(c.visited_camps)
	match s.phase:
		"dusk":
			c.preparation = maxf(c.preparation,1.)
			c.announce("回到入夜前的营火 · 来敌与整备已恢复")
		"forge": c._open_forge(c.forced_oath())
		"finished": c.finished = true
	if s.phase.begins_with("discovery/"):
		c.discoveries.forge_here(int(s.phase.get_slice("/",1)),true)
	c.restoring = false
