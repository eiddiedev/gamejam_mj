extends SceneTree

var failures := 0
var field
var gear
var book
var world
var accents := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func foe(at: Vector2, kind := 0):
	var enemy = field.combat.spawn(kind,0)
	enemy.position = field.player + at
	enemy.health = 1500.
	enemy.max_health = enemy.health
	return enemy

func run() -> void:
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	field = world.campaign.current
	book = world.campaign.legacy
	field.begin_guard(1)
	world.walker.place_at(field.manifest.fire)
	field.player = field.field_point(world.walker.global_position)
	field.aim = Vector2.RIGHT
	gear = field.arsenal
	field.weapon_impact.connect(func(_direction, _force): accents += 1)
	hooks()
	bolts()
	oil()
	for rank in [6, 7, 10]: boots(rank)
	frost()
	check(gear.active(),"Weapons produce marks for a real combat render")
	world.campaign.lighting.step(.016)
	check(world.campaign.lighting.effects.get_surface_count() > 0,"Arsenal geometry is visible to the renderer")
	field.begin_guard(1)
	check(not field.arsenal.active(),"Restart clears old fire, snares and projectiles")
	print("Valley arsenal: %d failures" % failures)
	quit(1 if failures else 0)

func hooks() -> void:
	var normal = foe(Vector2(128,0))
	var heavy = foe(Vector2(134,26),3)
	var boss = foe(Vector2(138,-24),6)
	boss.boss_title = "首领"
	var start: Vector2 = boss.position
	book.levels = {"hook":6}
	gear.hook_wait = 0.
	gear.advance(0.)
	check(gear.hooks.size() == 3 and is_equal_approx(gear.hook_wait,2.4),"Three terminal hooks fan out every 2.4 seconds")
	for tick in 65: gear.reel_hooks(1./60.)
	check(normal.position.distance_to(field.player) <= 60., "The normal foe is drawn into the sword arc")
	check(heavy.chill_fraction > 0. and heavy.position == field.player+Vector2(134,26),"A heavy is slowed in place")
	check(boss.position == start and boss.health < 1500. and boss.chill_left == 0.,"A boss only takes hook damage")
	field.combat.clear_enemies()

func bolts() -> void:
	var first = foe(Vector2(65,0))
	var second = foe(Vector2(104,0))
	gear.shoot_volley(1)
	for tick in 60: gear.advance_bolts(1./60.)
	check(first.health < 1500. and second.health == 1500.,"First rank bolt stops at the nearest foe")
	gear.shoot_volley(2)
	for tick in 60: gear.advance_bolts(1./60.)
	check(second.health < 1500.,"Second rank bolt pierces the front rank")
	# A siege shot needs a full clear lane; the normal eastward line hits camp masonry.
	for i in 24:
		var direction := Vector2.from_angle(i*TAU/24.)
		var clear_lane := true
		for j in 50:
			var point: Vector2 = field.player + direction*(j*10.+12.)
			if field.light_manager.is_blocked(point,point+direction*10.):
				clear_lane = false
				break
		if clear_lane:
			field.aim = direction
			break
	gear.shoot_volley(6)
	check(gear.bolts.size()==1 and gear.bolts[0].giant,"Every third terminal volley is a single siege bolt")
	var before := accents
	var flank = foe(field.aim*508.+field.aim.orthogonal()*10.)
	for tick in 65: gear.advance_bolts(1./60.)
	check(accents == before+1, "Siege bolt and its splinters share a single contact accent")
	check(flank.health < 1500.,"Siege bolt fragments travel beyond the arrow end")
	field.aim = Vector2.RIGHT
	field.combat.clear_enemies()

func oil() -> void:
	var victim = foe(Vector2(112,0))
	book.levels = {"oil":6}
	gear.oil_wait = 0.
	gear.advance(0.)
	check(gear.flasks.size() == 3 and is_equal_approx(gear.oil_wait,3.1),"Three terminal flasks start a fire lane every 3.1 seconds")
	for tick in 60:
		gear.advance_flasks(1./60.)
		gear.advance_fire(1./60.)
	check(gear.pools.size() == 3 and gear.pools[0].wait <= 0. and gear.pools[-1].wait <= 0.,"The whole oil road ignites")
	check(is_equal_approx(gear.pools[0].radius,60.),"High-rank oil covers 60 field units from its center")
	victim.position = gear.pools[0].at.lerp(gear.pools[1].at,.5)
	var hp: float = victim.health
	gear.ground_wait = 0.
	gear.advance_fire(.016)
	check(is_equal_approx(hp-victim.health,11.),"Overlapping oil fields have one damage tick")
	field.combat.clear_enemies()

func boots(rank: int) -> void:
	book.levels = {"step":rank}
	field.oil = 10.
	field.dash_hits.clear()
	gear.start_dash()
	for i in 3: foe(Vector2(19.+i*25.,0))
	field.dash_sweep(field.player,field.player + Vector2(90.,0))
	check(field.dash_hits.size()==3 and field.oil == 14.,"Oil returns once for crossing three distinct enemies")
	check(gear.dash_alight and gear.prints.size() >= 5,"Three contacts ignite the travelled path")
	var victim = foe(Vector2(45,0))
	for tick in 30: gear.advance_fire(1./60.)
	check(victim.has_meta("boot_flame_id") and victim.health<1450.,"Fire advances along the actual dash")
	field.combat.clear_enemies()

func frost() -> void:
	book.levels = {"lamp":6}
	var frozen = foe(Vector2(44,0))
	var nearby = foe(Vector2(64,0))
	field.lantern_on = true
	field.oil = 100.
	for tick in 74:
		field.night_age += 1./60.
		field._advance_skills(1./60.)
	check(frozen.frozen_left > 0. and frozen.lamp_brand_left > 0.,"Frostfire ignites and freezes")
	nearby.lamp_brand_left = 0.
	field.combat.damage_enemy(frozen,3000.)
	check(nearby.lamp_brand_left > 0.,"Shattering a burning frozen target spreads fire")
