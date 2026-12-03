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
	for tick in 26:
		field.step_guard(1./60.)
	check(combat.count_enemies() == 3, "Three crawlers enter the western approach in the opening half second")
	var row := []
	for foe in combat.enemies:
		row.append(foe.position)
		check(foe.kind == combat.Enemy.CRAWLER and field.outside_spawn_view(foe.path[0]) and field.light_manager.strength_at(foe.path[0]) <= 0.0,
			"The vanguard starts offscreen and in darkness")
	if row.size() == 3:
		check(row[0].distance_to(row[2]) > 42., "The opening row must fill the road side by side: %s" % [row])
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
		check(cuts == 3, "Full-health crawler needs three light hits so skills and heavy swings matter")
		print("First-watch sword: ", cuts, " light hits, combo reset between swings: ", spaced)
		for tick in 84: combat.player_sys.tick(1./60.,combat.enemies)
		combat.clear_enemies()
	field.night = false

func run() -> void:
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	var campaign = world.campaign
	campaign.legacy.seed_value = 31847
	verify_opening(campaign)
	for field in campaign.encounters:
		for challenge in [false,true]:
			campaign.hard_mode = challenge
			field.begin_guard(1)
			var name_id: String = field.manifest.id
			check(field.spawner.schedule.size() > 38, name_id+" has real groups")
			var last := -1.
			var bosses := 0
			var pure := 0
			var late_giants := 0
			var xp := 0
			for i in field.spawner.schedule.size():
				var event: Array = field.spawner.schedule[i]
				xp += field.watch_xp[i]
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
	campaign.legacy.levels = {"ring":3,"ring_spin":3}
	f.ring_contact.connect(func(_a,_b,_c,_d): contacts += 1)
	var foe = f.combat.spawn(0,0)
	foe.position = f.player + Vector2.RIGHT*32.
	foe.health = 1000.
	var departed := false
	for i in 66:
		f.night_age += 1./60.
		f._advance_skills(1./60.)
		departed = departed or f.chase_phase == 1
		check(absf(f.ring_tip(1,f.night_age).distance_to(f.player)-115.) < .1,"Second ring stays on guard")
	check(departed and contacts == 1 and f.chase_phase == 0,"Late ring strikes once and returns")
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
	campaign.legacy.levels = {"lamp":3,"lamp_frost":3,"lamp_brand":1}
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
	check(foe.frozen_left >= 1.5,"Sustained rank-three frost freezes a normal enemy")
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
	check(f.spark_charge > 0. and campaign.lighting.marks.emitter.visible,"Visible shoulder flint charges against its target")
	f.advance_spark(.23)
	check(f.spark_flying and f.spark_position.distance_to(f.spark_muzzle()) < .1 and f.spark_position != f.player,"First projectile leaves the nozzle")
	campaign.lighting.step(.016)
	for i in 22: f.advance_spark(1./60.)
	check(foe.health < 600. and not f.spark_flying,"Travel ends in an actual target impact")
	var bone: int = f.run.bone
	f.drop_bones(f.player,3)
	f.step_bone_drops(.4)
	check(f.run.bone == bone and f.bone_drops.size()==1,"Loose bones land before collection")
	f.step_bone_drops(.6)
	f.step_bone_drops(.6)
	check(f.run.bone == bone+3 and f.bone_drops.is_empty(),"Auto collection awards the drop once")
	world.free()
	print("Themed watches and late skills: %d errors" % failures)
	quit(1 if failures else 0)
