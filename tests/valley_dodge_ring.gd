extends SceneTree
const TestSupport := preload("res://tests/ValleyTestSupport.gd")
## Real valley collider, enemy hit test, skill orbit and independent clocks.
var failures := 0
var landings: Array[Vector2] = []
var contacts := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var profile := OS.get_cache_dir().path_join("dodge-ring-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE",profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	world.set_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	var c = world.campaign
	var f = c.current
	var fight = f.combat
	var actor = fight.player_sys
	world.walker.place_at(f.manifest.fire)
	c.step(.016)
	f.combat.towers[0].install("barricade",1,160.)
	f.combat.towers[1].install("ballista",1,160.)
	TestSupport.prepare_complete_ring(f)
	check(c.begin_night(),"Night opens in the actual valley")
	f.spawner.schedule = []
	var start: Vector2 = f.player
	var direction := Vector2.RIGHT
	for dir: Vector2 in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
		if f.preview_watcher_motion(start,dir*112.0,12.0).distance_to(start)>109.0:
			direction = dir
			break
	f.aim = direction
	var foe = fight.spawn(fight.Enemy.CRAWLER,0)
	foe.position = f.player-direction*27.0
	foe.facing = direction
	foe.tell = .04
	foe.tell_span = .35
	foe.attack_target = fight.Enemy.TARGET_PLAYER
	fight.dash_landed.connect(func(at: Vector2,_dir: Vector2): landings.append(at))
	var hp: float = actor.player_hp
	var dash_destination: Vector2 = f.preview_watcher_motion(f.player,direction*148.,12.)
	var shift := InputEventKey.new()
	shift.physical_keycode = KEY_SHIFT
	shift.pressed = true
	c.handle(shift)
	check(actor.dash_travel > 0.0,"Shift starts short dash")
	actor.slash_left = .35 # Recovery from a swing canceled by Shift.
	var normal_input := InputEventKey.new()
	normal_input.physical_keycode = KEY_J
	normal_input.pressed = true
	c.handle(normal_input)
	normal_input.pressed = false
	c.handle(normal_input)
	check(actor.strike_clock < 0.0,"Ordinary dash retains its attack lockout")
	var initial_clock: float = f.night_age
	for i in 4: f.step_guard(.012)
	check(is_equal_approx(foe.cooldown, 1.02), "A missed blow finishes with its normal recovery")
	f.step_guard(.032)
	check(is_equal_approx(foe.cooldown, 1.02 - .032) and is_equal_approx(initial_clock + .080, f.night_age), "Enemy and watch advance in real time during a sprint")
	check(not fight.hurt_player(9.0, foe.position) and actor.player_hp == hp, "Dash i-frames negate incoming damage during the sprint")
	for i in 14: f.step_guard(.016)
	check(landings.size() == 1 and landings.front().distance_to(dash_destination) < 2., "Sprint ends once at its actual collision destination")
	actor.dash_left = 0.0
	actor.safety_grace = 0.0
	actor.dash_invuln = 0.0
	f.aim = -direction
	check(fight.dash(), "Sprint can start after cooldown")
	check(not fight.hurt_player(9.0, foe.position), "Starting a sprint grants dodge i-frames")
	actor.dash_travel = 0.0
	actor.dash_invuln = 0.0
	fight.clear_enemies()
	c.legacy.levels = {"ring":2}
	c.skill_debuts["ring"] = "ring"
	var tip: Vector2 = f.ring_tip(0,f.night_age)
	var opposite: Vector2 = f.ring_tip(1,f.night_age)
	check(tip.distance_to(f.player)>79.9 and ((tip+opposite)*.5).distance_to(f.player)<.001,"Twin bands orbit opposite sides at the inner reach")
	foe = fight.spawn(fight.Enemy.CRAWLER,0)
	foe.max_health = 900.0
	foe.health = 900.0
	foe.position = tip
	f.ring_contact.connect(func(_at,_tangent,_target,_snared): contacts += 1)
	f.ring_origin = f.player
	f._advance_skills(.016)
	f._advance_skills(.016)
	c.lighting.step(.016)
	check(contacts==1 and foe.health<900., "Band emits one contact per cooldown and damages the touched foe")
	var orbit = c.lighting.orbit
	check(orbit.ink.visible_instance_count == 1 and orbit.imprints[0].at.distance_to(tip) < 4.0, "One purple rune opens at the physical ring contact")
	f.night_age += f.RING_LAP
	orbit.draw_imprints()
	foe.position = f.ring_tip(0,f.night_age)
	foe.ring_ready[0] = 0.
	foe.health = 1.
	f._advance_skills(.016)
	orbit.draw_imprints()
	check(foe.removed and orbit.ink.visible_instance_count == 1, "A lethal ring cut leaves its rune after the foe is removed")
	for i in 40: orbit.contact(foe.position,Vector2.RIGHT,foe.position,false)
	check(orbit.imprints.size() == 1,"Nearby simultaneous cuts share the existing rune")
	for i in 40: orbit.contact(tip + Vector2.RIGHT*40.*i,Vector2.RIGHT,tip,false)
	check(orbit.imprints.size() <= orbit.MAX_IMPRINTS,"Six rings cannot overflow the shared decal batch")
	check(c.lighting.orbit.rings[1].visible and c.lighting.orbit.debut_imprint.visible,"Earned double band appears with a first-use accent")
	var rendered_tip: Vector3 = c.lighting.orbit.rings[0].position
	check(rendered_tip.distance_to(f.floor_at(tip,.68))<.001,"Brass mesh is on the combat sample")
	check(c.lighting.orbit.rings[0].mesh.surface_get_array_len(0)>300,"Beveled brass hoop has a modeled face and cut edges")
	fight.clear_enemies()
	c.legacy.levels = {"ring":7,"spark":7}
	c.skill_debuts["ring"] = "ring"
	f._advance_skills(.016)
	c.lighting.step(.016)
	check(orbit.debut_ring == 7 and orbit.rings.filter(func(ring): return ring.visible).size() == 8,
		"Rank seven shows eight combat rings and animates the eighth on first use")
	var glyph := preload("res://scripts/valley/VigilLessonGlyph.gd").new()
	glyph.equipment = "spark"
	glyph.rank = 7
	world.add_child(glyph)
	await glyph.draw
	await process_frame
	glyph.queue_free()
	await check_wall_landing(world,f,direction)
	f.finish_guard(true)
	c.lighting.step(.016)
	check(not orbit.rings[0].visible and orbit.loose_strokes.is_empty() and orbit.ink.visible_instance_count == 0, "Daybreak clears orbit geometry, runes and trails")
	world.free()
	DirAccess.remove_absolute(profile)
	print("Sprint and bronze orbit checks finished with %d errors" % failures)
	quit(1 if failures else 0)

func check_wall_landing(world, field, direction: Vector2) -> void:
	var actor = field.combat.player_sys
	world.walker.place_at(field.manifest.fire)
	field.player = field.field_point(world.walker.global_position)
	var start: Vector2 = field.player
	var obstacle := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.18,2.3,2.3)
	shape.shape = box
	obstacle.add_child(shape)
	world.add_child(obstacle)
	obstacle.global_position = world.walker.global_position + Vector3(direction.x*1.35,1.0,direction.y*1.35)
	obstacle.rotation.y = -direction.angle()
	await physics_frame
	await physics_frame
	actor.dash_left = 0.0
	actor.dash_travel = 0.0
	field.aim = direction
	var before := landings.size()
	check(field.combat.dash(),"Partial distance to the wall permits starting a dash")
	var elapsed := 0.0
	while actor.dash_travel > 0 and elapsed < .2:
		actor.advance_dash(.010)
		elapsed += .010
	check(elapsed < .12 and start.distance_to(field.player) < 52.0, "Actual wall ends travel before nominal dash time")
	check(landings.size() == before+1 and landings.back().distance_to(field.player)<.001, "Wall ends the trail and emits a single landing at the capsule")
	obstacle.free()
