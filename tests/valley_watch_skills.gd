extends SceneTree
## Check authored encounters and late skill transitions against the actual campaign fields.
var failures := 0
var contacts := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, detail: String) -> void:
	if not value:
		failures += 1
		push_error(detail)

func verify_opening(campaign) -> void:
	var field = campaign.current
	var combat = field.combat
	campaign.travel_to_site(0)
	combat.towers[0].install("barricade",1,160.)
	combat.towers[1].install("ballista",1,140.)
	check(campaign.begin_night(), "Start first watch at the defended hearth")
	check(combat.towers[1].cooldown == 2., "The old bow is ready to fire two seconds into the watch")
	for tick in 26:
		field.step_guard(1./60.)
	check(combat.count_enemies() == 3, "Three crawlers enter the western approach in the opening half second")
	var row := []
	for foe in combat.enemies:
		row.append(foe.position)
		check(foe.kind == combat.Enemy.CRAWLER and field.outside_spawn_view(foe.path[0]) and field.light_manager.strength_at(foe.path[0]) <= 0.0,
			"The vanguard starts offscreen and in darkness")
		check(foe.max_health == 76., "Opening crawlers have 76 HP")
	if row.size() == 3:
		check(row[0].distance_to(row[2]) > 42., "The opening row must fill the road side by side: %s" % [row])
		var left: PackedVector2Array = combat.enemies[0].path
		var right: PackedVector2Array = combat.enemies[2].path
		check(left[0].distance_to(right[0]) > 42., "The front rank stays abreast down the approach")
	combat.clear_enemies()
	for spaced in [false, true]:
		var foe = combat.spawn(combat.Enemy.CRAWLER,0)
		foe.position = field.player + Vector2.LEFT * 46.
		field.aim = Vector2.LEFT
		var cuts := 0
		while not foe.removed and cuts < 4:
			check(combat.slash(), "Accept a normal unupgraded sword attack")
			cuts += 1
			for tick in (84 if spaced else 32):
				combat.player_sys.tick(1./60., combat.enemies)
		check(foe.removed and cuts == 2, "Two light hits defeat a full-health opening crawler with or without a combo")
		print("First-watch sword: ", cuts, " light hits, combo reset between swings: ", spaced)
		for tick in 84: combat.player_sys.tick(1./60.,combat.enemies)
		combat.clear_enemies()
	var heavy_target = combat.spawn(combat.Enemy.CRAWLER,0)
	heavy_target.position = field.player + Vector2.LEFT * 46.
	combat.start_charge()
	for tick in 30: combat.player_sys.tick(1./60.,combat.enemies)
	check(combat.release_attack(), "A charged sword strike can be released")
	for tick in 78: combat.player_sys.tick(1./60.,combat.enemies)
	check(heavy_target.removed, "A single charged strike defeats a full-health opening crawler")
	combat.clear_enemies()
	verify_ballista(field)
	verify_opening_experience(campaign)
	field.night = false

func verify_opening_experience(campaign) -> void:
	var field = campaign.current
	var legacy = campaign.legacy
	var original: Dictionary = legacy.expedition_snapshot()
	for n in range(1, field.spawner.schedule.size() + 1):
		# Defeat the roster in reverse order to separate kill order from spawn order.
		field.spawner.cursor = field.spawner.schedule.size() - n
		var row: Array = field.spawner.schedule[field.spawner.cursor]
		if not field.scheduled_spawn(row[1], row[2]):
			check(false, "Every opening reward can be collected")
			break
		field.combat.damage_enemy(field.combat.enemies.back(), 1000., true)
		check(legacy.pending == int(n == 14 or n >= 34), "Opening choices open at precisely kills 14 and 34")
		if n == 14:
			check("bolt" in legacy.lesson_offers() and legacy.learn("bolt"), "First choice guarantees a learnable portable crossbow")
		field.combat.clear_enemies()
	check(legacy.xp == 38 and legacy.pending == 1, "Clearing the opening roster pays exactly 160 XP")
	legacy.restore_expedition(original)

func verify_ballista(field) -> void:
	var combat = field.combat
	var bow = combat.towers[1]
	var direction: Vector2 = field.fire_point.direction_to(bow.position)
	var light: Array[Dictionary] = [{"position": bow.position, "radius": 350., "energy": 1., "ignore_occlusion": true}]
	field.light_manager.sources = light
	var front = combat.spawn(combat.Enemy.CRAWLER, 0)
	var rear = combat.spawn(combat.Enemy.CRAWLER, 0)
	front.position = bow.position + direction * 24.
	rear.position = bow.position + direction * 72.
	var full_hp: float = front.max_health
	var tower = combat.tower_sys
	check(tower.fire_ballista(bow, combat.enemies) and front.health == full_hp - 18. and rear.health == full_hp,
		"A Lv.1 ballista hits one target for 18")
	front.health = full_hp
	bow.level = 2
	check(tower.fire_ballista(bow, combat.enemies) and front.health == full_hp - 24. and is_equal_approx(rear.health, full_hp - 24. * .72),
		"A Lv.2 ballista deals 24 and pierces one target behind the first")
	front.health = full_hp
	rear.health = full_hp
	rear.position = bow.position + direction * 240.
	rear.elite = true
	rear.armor = .30
	bow.level = 3
	check(tower.fire_ballista(bow, combat.enemies) and front.health == full_hp and is_equal_approx(rear.health, full_hp - 30. * 1.8),
		"A Lv.3 ballista prioritizes an elite at range and lands an armor-piercing critical")
	bow.level = 1
	combat.clear_enemies()

func verify_oil_trough(field) -> void:
	var combat = field.combat
	var trough = combat.towers[field.support_kind.find("oil")]
	trough.install("oil", 1, combat.tower_sys.get_def("oil").health_at(1))
	var foe = combat.spawn(combat.Enemy.CRAWLER, 0)
	foe.position = trough.position
	field.player = trough.position - Vector2.RIGHT * 130.
	field.aim = Vector2.LEFT
	field.lantern_on = true
	field.oil = 100.
	field.hazards.weather_left = 4.
	combat.tick(1./60.)
	check(not trough.spent, "Fog keeps a trough 130 units away beyond the lantern's ignition range")
	field.hazards.reset_weather()
	combat.tick(1./60.)
	check(trough.spent and trough.burn > 0., "The lantern ignites the occupied trough behind the watcher once the fog clears")
	combat.clear_enemies()

func verify_blade_contacts(campaign) -> void:
	var field = campaign.current
	var actor = field.combat.player_sys
	var original: Dictionary = campaign.legacy.levels.duplicate()
	for spec: Array in [[0,1,false,1],[0,3,false,2],[0,1,true,3],[1,1,false,1],
			[2,1,false,3],[3,1,false,4],[4,1,true,6]]:
		var rank: int = spec[0]
		campaign.legacy.levels = {"blade":rank} if rank > 0 else {}
		field.combat.clear_enemies()
		for i in 7:
			# Spawn the farthest candidate first to expose any reliance on spawn order.
			var foe = field.combat.spawn(field.CampWaves.C,0)
			foe.position = field.player + Vector2.LEFT*(71.-5.*i)
			foe.health = 500.
		field.aim = Vector2.LEFT
		actor.combo = spec[1]-1
		actor.combo_left = 1.
		check(actor.slash(spec[2]),"The staged sword strike can begin")
		for tick in 78: actor.tick(1./60.,field.combat.enemies)
		var touched: int = field.combat.enemies.filter(func(foe): return foe.health < 500.).size()
		check(touched == spec[3] and field.combat.enemies.back().health < 500.,
			"Sword rank %d reaches the nearest foe and %d total targets, got %d" % [rank,spec[3],touched])
	# Another weapon can defeat the nearest foe during the wind-up. The light cut
	# still connects with the living enemy behind it when the blade arrives.
	campaign.legacy.levels = {}
	field.combat.clear_enemies()
	var first = field.combat.spawn(field.CampWaves.C,0)
	var next = field.combat.spawn(field.CampWaves.C,0)
	first.position = field.player+Vector2.LEFT*38.
	next.position = field.player+Vector2.LEFT*51.
	var hp: float = next.health
	check(actor.slash(),"Start a light finisher alongside an automatic weapon")
	field.combat.damage_enemy(first,500.,true,true)
	for tick in 78: actor.tick(1./60.,field.combat.enemies)
	check(next.health < hp,"A passive kill during the wind-up never consumes the next light cut")
	field.combat.clear_enemies()
	var row := []
	for i in 3:
		var foe = field.combat.spawn(field.CampWaves.C,0)
		foe.position = field.player+Vector2.LEFT*(40.+i*12.)
		foe.health = 500.
		foe.tell = .3
		foe.attack_target = foe.TARGET_PLAYER
		row.append(foe)
	check(actor.slash(true),"Start a heavy cut into a braced row")
	for tick in 18:
		actor.tick(1./60.,field.combat.enemies)
		if actor.hit_pause > 0.: break
	check(row[0].tell == 0. and row[1].tell > 0. and row[2].tell > 0.,
		"An untrained heavy interrupts the foremost swing while the rear attackers finish")
	var primary_loss: float = 500.-row[0].health
	check(is_equal_approx(500.-row[1].health,primary_loss*.72) and is_equal_approx(500.-row[2].health,primary_loss*.42),
		"A basic heavy loses force across the row")
	actor.start_charge()
	while actor.slash_left > .28: actor.tick(1./60.,field.combat.enemies)
	check(actor.charge_started and actor.charge_seconds < .03,"A buffered heavy waits for the previous blade to recover")
	actor.cancel_charge()
	field.combat.clear_enemies()
	campaign.legacy.levels = original

func verify_early_packs(field, challenge: bool) -> void:
	var opening: bool = field.manifest.id == "fallen_king"
	var arrivals: Array = field.spawner.schedule
	var budget := Vector2i.ZERO
	var previous := 0.
	var longest_gap := 0.
	var lanes := {}
	var moths := 0
	for event: Array in arrivals:
		var at: float = event[0]
		longest_gap = maxf(longest_gap,at-previous)
		previous = at
		lanes[event[2]] = true
		if opening:
			if at < field.CampWaves.FIRST_SHADE:
				check(event[1] == field.CampWaves.C and event[2] == 0, "Only crawlers approach on the west road in the opening act")
			elif at < field.CampWaves.FIRST_MOTHS:
				check(event[1] == field.CampWaves.S and event[2] == 1, "Bridge mouth shades own the middle act")
			moths += int(event[1] == field.CampWaves.M)
		if event[1] in [field.CampWaves.C,field.CampWaves.S,field.CampWaves.M]:
			check(event.size() == 6, "Ordinary early pack members have an assigned salvage share")
			if event.size() == 6: budget += event[5]
	var expected := Vector2i(34,45) if challenge else Vector2i(24,31)
	if not opening: expected = Vector2i(21,28) if challenge else Vector2i(16,21)
	check(budget == expected, "Early pack salvage budget stays fixed for this difficulty")
	var fronts: int = field.corridor_paths.size() if field.has_tangent_corridor else field.paths.size()
	check(lanes.size() == fronts and longest_gap < 17., "Early packs use every active approach without a long pause")
	if not challenge:
		check(arrivals.size() >= (58 if opening else 180) and arrivals.size() <= (62 if opening else 220),
			"The first two watches have their intended troop density")
	if opening:
		check(field.CampWaves.FIRST_BEATS.size() == 13 and moths == (6 if challenge else 4),
			"The opening watch has thirteen waves and a small moth contingent")
	for road: PackedVector2Array in field.paths:
		check(road[0].length() > 220., "Enemies enter along a camp road outside the defenses")
		check(road[-1].is_equal_approx(field.fire_point), "Each road leads to the hearth")
	check(field.paths.size() >= 3, "The camp has multiple approach roads")

const LATE_PATROL_BUDGET := {
	"charcoal_kilns":[Vector2i(20,26),Vector2i(25,33)], "sandstone":[Vector2i(18,23),Vector2i(24,28)],
	"watermill":[Vector2i(20,29),Vector2i(26,34)], "root_keep":[Vector2i(20,28),Vector2i(26,31)],
	"high_bridge":[Vector2i(21,31),Vector2i(26,36)], "obsidian_wall":[Vector2i(22,29),Vector2i(25,34)]
}

func verify_late_packs(field, challenge: bool) -> void:
	var schedule: Array = field.spawner.schedule
	var per_minute: float = schedule.size()*60./field.watch_length
	check(per_minute >= 40., "Later main watches sustain the density of the ossuary")
	var budget := Vector2i.ZERO
	var wings := 0
	var hammers := 0
	var bells := 0
	var light_foot := 0
	for row: Array in schedule:
		var heavy: bool = row[1] in [field.CampWaves.G,field.CampWaves.B] and row.size() >= 5 and not row[3]
		hammers += int(heavy and row[1] == field.CampWaves.G)
		bells += int(heavy and row[1] == field.CampWaves.B)
		light_foot += int(row[1] == field.CampWaves.C)
		if heavy or row[1] in [field.CampWaves.C,field.CampWaves.S,field.CampWaves.M] and not row[3]:
			check(row.size() == 6, "Each later ordinary troop carries its assigned salvage share")
			if row.size() == 6: budget += row[5]
		if field.manifest.id == "watermill" and row[0] >= field.watch_length*.435 and row[0] < field.watch_length*.62:
			wings += 1
	if field.CampWaves.LATE_INFANTRY.has(field.manifest.id):
		var previous_totals: Array = {"root_keep":[228,250], "high_bridge":[221,241], "obsidian_wall":[251,271]}[field.manifest.id]
		var chiefs := 1
		var previous_troops := int(previous_totals[int(challenge)]) - chiefs
		check(absf(float(schedule.size() - chiefs) / previous_troops - .70) < .015, "Late watches retain about seventy percent of their previous regular troops")
		var slots := hammers + bells + light_foot
		var expected_heavy: float = {"root_keep": 2./3., "high_bridge": 7./8., "obsidian_wall": 1.}[field.manifest.id]
		check(absf(float(hammers + bells) / slots - expected_heavy) < .025 and hammers > bells and bells >= 12, "Heavy ranks and bell escorts fill the late camp's regular infantry slots")
		if field.manifest.id == "obsidian_wall":
			check(light_foot == 0, "All scheduled final-watch infantry are heavy")
		print("%s hard=%s infantry: %d hammers, %d bells, %d crawlers; %d total" % [field.manifest.id,challenge,hammers,bells,light_foot,schedule.size()])
	check(budget == LATE_PATROL_BUDGET[field.manifest.id][int(challenge)],field.manifest.id+" retains its ordinary watch salvage")
	if field.manifest.id == "watermill":
		check(wings >= 35, "Several flocks cross the waterwheel through the warned moth wave")

func run() -> void:
	var profile := OS.get_cache_dir().path_join("watch-skills-%d.save"%OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE",profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	var background: Callable = world.set_foreground.bind(false)
	if root.focus_exited.is_connected(background): root.focus_exited.disconnect(background)
	world.set_foreground(true)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	var campaign = world.campaign
	campaign.guide.close_story()
	campaign.guide.enabled = false
	await physics_frame
	campaign.legacy.seed_value = 31847
	verify_opening(campaign)
	verify_blade_contacts(campaign)
	for field in campaign.encounters:
		for challenge in [false,true]:
			campaign.hard_mode = challenge
			field.begin_guard(1)
			var name_id: String = field.manifest.id
			check(field.spawner.schedule.size() > 38, name_id+" has real groups")
			if name_id in ["fallen_king","ossuary_hunt"]:
				verify_early_packs(field,challenge)
			if name_id in LATE_PATROL_BUDGET:
				verify_late_packs(field,challenge)
			var last := -1.
			var bosses := 0
			var pure := 0
			var late_giants := 0
			var xp := 0
			for i in field.spawner.schedule.size():
				var event: Array = field.spawner.schedule[i]
				xp += field.watch_xp[i]
				check(event[2] >= 0 and event[2] < field.paths.size(), name_id+" wave uses an actual entrance")
				var t: float = event[0]/field.watch_length
				check(t >= last and t < 1.,name_id+" ordered within the night")
				last = t
				if event.size()>3 and event[3]:
					check(t > .50 and t < .82,name_id+" boss enters the second half")
					bosses += 1
				if name_id == "ossuary_hunt":
					if t >= .276 and t < .51:
						check(event[1] == 1, "Only shades in the warned ossuary wave")
						pure += 1
					if t >= .65 and event[1] == 3: late_giants += 1
				if name_id == "watermill" and t >= .435 and t < .62:
					check(event[1] == 2, "Only moths after the mill warning")
					pure += 1
			check(bosses == int(name_id in ["ossuary_hunt","sandstone","root_keep","obsidian_wall"]), name_id+" owns its scheduled boss")
			if name_id in ["ossuary_hunt","watermill"]: check(pure >= 9,name_id+" has a full exclusive wave")
			if name_id == "ossuary_hunt": check(late_giants == (2 if challenge else 1),"Hard hunt adds a second colossus")
			check(xp == field.CampWaves.WATCH_XP[name_id],name_id+" encounter budget")
		if field.manifest.id == "wreck":
			verify_oil_trough(field)
		field.night = false
	var bridge = campaign.encounters[6]
	bridge.night = true
	bridge.player = bridge.slot_points[0]
	bridge.combat.towers[0].install("barricade",1,140.)
	var crossing = bridge.combat.spawn(0,0)
	crossing.position = bridge.slot_points[0]
	var other = bridge.combat.spawn(0,1)
	other.position = crossing.position
	check(bridge.operate_industry(),"Operating the high bridge chain lowers its gate")
	bridge._step_machine(.1)
	check(crossing.rooted > 0. and other.rooted == 0.,"Lowered gate holds one approach while the other stays open")
	bridge.sound_bridge_alarm(1)
	check(bridge.bridge_alert_lane == 1,"Bell identifies the threatened approach")
	bridge.night = false
	var canal = campaign.encounters[5]
	var sluice = canal.combat.towers[6]
	var wet = canal.combat.spawn(1,0)
	wet.position = sluice.position
	canal.combat.tower_sys.release_sluice(sluice,canal.combat.enemies)
	check(wet.lit and wet.revealed_left > 2.9,"Sluice water reveals a shade independently of light")
	var f = campaign.current
	campaign.hard_mode = false
	f.begin_guard(1)
	world.walker.place_at(f.manifest.fire)
	f.player = f.field_point(world.walker.global_position)
	f.aim = Vector2.RIGHT
	campaign.legacy.levels = {"ring":4}
	f.ring_contact.connect(func(_a,_b,_c,_d): contacts += 1)
	var foe = f.combat.spawn(0,0)
	foe.position = f.player + Vector2.RIGHT*21.
	foe.health = 1000.
	var departed := false
	for i in 66:
		f.night_age += 1./60.
		f._advance_skills(1./60.)
		departed = departed or f.chase_phase == 1
		check(absf(f.ring_tip(1,f.night_age).distance_to(f.player)-113.) < .1,"Second ring stays on guard")
	check(departed and contacts == 1 and f.chase_phase == 0,"Late ring strikes once and returns")
	check(campaign.lighting.orbit.imprints.any(func(mark): return mark.style == .5),"The inward chase strikes its own rune on contact")
	foe.kind = 1
	foe.lit = false
	for i in 120:
		f.night_age += 1./60.
		f._advance_skills(1./60.)
	check(contacts == 1 and f.chase_phase == 0,"Unrevealed shade cannot attract a ring")
	foe.kind = 0
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.12,2.2,2.)
	collision.shape = box
	wall.add_child(collision)
	world.add_child(wall)
	wall.position = f.floor_at(f.player+Vector2.RIGHT*16.,.9)
	await physics_frame
	await physics_frame
	f.chase_next = 0.
	for i in 24:
		f.night_age += 1./60.
		f._advance_skills(1./60.)
	check(f.chase_phase == 0 and contacts == 1,"An inner target behind a real collider cannot attract a ring")
	wall.free()
	await physics_frame
	check(f.chase_target == null,"Ring releases a vanished target")
	f.chase_next = 0.
	for i in 2:
		f.night_age += 1./60.
		f._advance_skills(1./60.)
	f.combat.clear_enemies()
	for i in 80:
		f.night_age += 1./60.
		f._advance_skills(1./60.)
	check(f.chase_phase == 0,"Killing a pursued foe cannot strand the ring")
	campaign.legacy.levels = {"lamp":6}
	f.lantern_on = true
	f.oil = 100.
	foe = f.combat.spawn(0,0)
	foe.position = f.player+Vector2.RIGHT*37.
	foe.health = 1000.
	for i in 30:
		f.night_age += 1./60.
		f._advance_skills(1./60.)
	check(foe.frozen_left == 0. and foe.frost_exposure > .48,"Frost builds before stopping attacks")
	f.lantern_on = false
	f.night_age += .12
	f.combat.enemy_sys.step_enemy(foe,.12)
	check(foe.frost_exposure == 0. and foe.lamp_brand_left > 0.,"Interrupted beam resets freeze buildup while fire persists")
	f.lantern_on = true
	for i in 78:
		f.night_age += 1./60.
		f._advance_skills(1./60.)
	check(foe.frozen_left >= 1.5,"Sustained terminal frost freezes a normal enemy")
	campaign.lighting.step(.016)
	check(campaign.lighting.effects.get_surface_count() > 0,"Live burn and frost produce combat geometry")
	f.lantern_on = false
	foe.tell = .20
	var anchor: Vector2 = foe.position
	f.combat.enemy_sys.step_enemy(foe,.15)
	check(foe.position == anchor and foe.tell == .20,"Frozen enemy cannot advance its attack")
	f.combat.enemy_sys.step_enemy(foe,1.401)
	check(foe.thaw_left > 0. and foe.frozen_left == 0.,"Ice chips appear when action resumes")
	foe.boss_title = "首领"
	foe.frost_immunity = 0.
	f.lantern_on = true
	for i in 76:
		f.night_age += 1./60.
		f._advance_skills(1./60.)
	check(foe.frozen_left > 0. and foe.frozen_left < .5,"Boss suffers a short stagger")
	f.combat.clear_enemies()
	campaign.legacy.levels = {"spark":2}
	foe = f.combat.spawn(0,0)
	foe.health = 600.
	foe.position = f.player+Vector2.RIGHT*104.
	f.spark_wait = 0.
	f.advance_spark(.01)
	campaign.lighting.step(.016)
	check(not f.primary.charges.is_empty() and campaign.lighting.marks.emitter.visible,"Visible shoulder flint charges against its target")
	f.advance_spark(.23)
	check(f.primary.bolts.size()==1 and f.primary.bolts[0].at.distance_to(f.primary.mount(0)) <= 10.1 and f.primary.bolts[0].at != f.player,"First projectile leaves the nozzle")
	campaign.lighting.step(.016)
	for i in 22: f.advance_spark(1./60.)
	check(foe.health < 600. and f.primary.bolts.is_empty(),"Travel ends in an actual target impact")
	verify_terminal_arms(f,campaign,foe)
	var bone: int = f.run.bone
	f.drop_bones(f.player,3)
	f.step_bone_drops(.4)
	check(f.run.bone == bone and f.bone_drops.size()==1,"Loose bones land before collection")
	f.step_bone_drops(.6)
	f.step_bone_drops(.6)
	check(f.run.bone == bone+3 and f.bone_drops.is_empty(),"Auto collection awards the drop once")
	world.free()
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	print("Themed watches and late skills: %d errors" % failures)
	quit(1 if failures else 0)

func verify_terminal_arms(f,c,foe) -> void:
	for rank in range(1,7):
		c.legacy.levels = {"ring":rank,"spark":rank,"blade":rank}
		check(f.ring_count()==[1,2,4,4,6,6][rank-1],"Earned orbit count at rank %d"%rank)
		check(f.primary.spark_count()==[1,2,3,3,4,4][rank-1],"Earned flint count at rank %d"%rank)
		f.release_blade_wave(f.player,Vector2.RIGHT,3,false,false,50.)
		check(f.primary.waves.size()==(3 if rank>=5 else 1 if rank>=3 else 0),"Third slash front count at rank %d"%rank)
		f.primary.waves.clear()
		f.release_blade_wave(f.player,Vector2.RIGHT,1,true,false,90.)
		check(f.primary.waves.size()==int(rank>=4),"Heavy sweep front at rank %d"%rank)
		f.primary.waves.clear()
	foe.position = f.player + Vector2.RIGHT*195.
	foe.health = 1000.
	f.release_blade_wave(f.player,Vector2.RIGHT,1,true,false,100.)
	f.primary.step_waves(.10)
	c.lighting.step(.016)
	check(c.lighting.marks.blade_surface.get_surface_count()==1,"One local shader crescent follows the physical heavy front")
	for tick in 60: f.primary.step_waves(1./60.)
	check(foe.health<1000. and foe.health>=906. and f.primary.waves.is_empty(),"Terminal wave pierces once and expires")
	# The positive-x spoke extends 156 units, then returns over this enemy.
	var age: float = f.RING_LAP
	f.ring_origin = f.player
	foe.position = f.player+Vector2.RIGHT*165.
	foe.health = 1000.
	for tick in 44:
		f.night_age = age + (tick+1)/60.
		f._advance_skills(1./60.)
	var loss: float = 1000.-foe.health
	check(is_equal_approx(loss,2.*48.*1.45),"Release and recall deal exactly one spoke hit per leg")
	check(c.lighting.orbit.imprints.any(func(mark): return mark.style == 1.),"The terminal spoke stamps its split seal on a real hit")
	f.primary.charges.clear()
	f.primary.bolts.clear()
	f.primary.next_flint = 0
	f.primary.salvo_due = false
	for n in 4:
		check(f.shoot_spark() and f.primary.charges.size()==1 and f.primary.charges[0].stone==n,"Each of four flints takes its firing turn")
		f.primary.charges.clear()
	var volley_hits: Array[float] = []
	f.weapon_impact.connect(func(_dir, force): volley_hits.append(force))
	check(f.shoot_spark() and f.primary.charges.size()==4,"A complete four-stone rotation primes a simultaneous volley")
	f.advance_spark(.23)
	check(f.primary.bolts.size()==4 and f.primary.charges.is_empty(),"Four charged flints release physical projectiles together")
	c.lighting.step(.016)
	check(c.lighting.marks.flints[3].visible and c.lighting.orbit.rings[5].visible,"All four flints and six cast rings are rendered")
	check(volley_hits.is_empty(), "Releasing the volley leaves the camera steady until contact")
	for frame in 31: f.primary.step_bolts(1./60.)
	check(volley_hits.size() == 1, "Four projectiles piercing the target share one camera accent")
