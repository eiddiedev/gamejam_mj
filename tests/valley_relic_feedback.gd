extends SceneTree

var errors := 0
var world

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	world.campaign.handle(event)

func move_to(point: Vector3) -> void:
	world.walker.place_at(world.campaign.Layout.world_to_pixels(Vector2(point.x,point.z)))
	world.campaign.current.player = world.campaign.current.field_point(world.walker.global_position)

func check_northern_daylight() -> void:
	var light = world.campaign.lighting
	var valley_camp: Vector2 = world.campaign.Sites.CAMPS[2].fire
	var snow := Vector2(1123,114)
	var nearest_before: int = world.nearest
	var original_position: Vector3 = world.walker.global_position
	world.walker.place_at(valley_camp)
	light.step(0.)
	check(light.last_terrain.y < .07, "The charcoal kilns stay warm during the day")
	var kiln_color: Color = light.primary.light_color
	world.nearest = 3
	light.step(0.)
	check(light.primary.light_color.is_equal_approx(kiln_color), "Changing a map region cannot change daylight at the same location")
	var previous := kiln_color
	var max_change := 0.
	for i in range(1, 601):
		world.walker.place_at(valley_camp.lerp(snow, i / 600.))
		light.step(0.)
		var color: Color = light.primary.light_color
		max_change = maxf(max_change, maxf(absf(color.r - previous.r), maxf(absf(color.g - previous.g), absf(color.b - previous.b))))
		previous = color
	check(light.last_terrain.y > .8 and max_change < .06, "Approaching the actual snowline changes daylight continuously (largest channel step %.4f)" % max_change)
	world.walker.place_at(valley_camp)
	light.step(0.)
	check(light.primary.light_color.is_equal_approx(kiln_color), "Returning south restores the original daylight")
	world.nearest = nearest_before
	move_to(original_position)

func run() -> void:
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	world.set_process(false)
	await physics_frame
	var c = world.campaign
	var f = c.current
	var relics = world.giant_relics
	check_northern_daylight()
	var pots := 0
	for pot: Dictionary in relics.pois:
		if pot.kind != "cauldron": continue
		pots += 1
		check(pot.marker.find_children("*","OmniLight3D",true,false).is_empty() and pot.marker.find_children("*","MeshInstance3D",true,false).is_empty(), "Unlit pot has no beacon")
		move_to(pot.position + Vector3.RIGHT*2.8)
		f.lantern_on = true
		f.oil = 55.
		c.step(2.)
		check(not pot.collected,"Passing an illuminated pot cannot consume it")
		key(KEY_E,true)
		c.step(.9)
		key(KEY_E,false)
		c.step(1.)
		check(not pot.collected and pot.heat == 0.,"Releasing E cancels cooking")
		key(KEY_E,true)
		move_to(pot.position + Vector3.RIGHT*15.)
		c.step(.1)
		move_to(pot.position + Vector3.RIGHT*2.8)
		c.step(2.)
		check(not pot.collected, "Walking out and back while holding E cannot cook")
		key(KEY_E,false)
		key(KEY_E,true)
		c.step(1.55)
		key(KEY_E,false)
		check(pot.collected and f.oil == 100. and c.pending_cauldron_regen and is_instance_valid(pot.get("stove")),"Lighting the stove grants the soup and installs flame and steam")
		f.oil = 68.
		key(KEY_E,true)
		c.step(2.)
		key(KEY_E,false)
		check(f.oil == 68., "A cooked pot cannot grant a second recovery")
	check(pots == 2, "Both campsite cooking pots verified")
	relics.reset_all_pois()
	c.pending_cauldron_regen = false
	for npc: Dictionary in world.living_world.npcs:
		if npc.quest != "hearth": continue
		move_to(npc.model.global_position)
		c.step(.1)
		var stove_xz: Vector2 = npc.subs[0].xz
		move_to(Vector3(stove_xz.x, 0., stove_xz.y))
		f.lantern_on = true
		var wood_before: int = c.wood_carried
		c.step(2.1)
		check(npc.state == "done" and c.wood_carried == wood_before + 1 and not c.pending_cauldron_regen, "The woman's cold hearth has its own lamp quest and firewood reward")
		for item: Dictionary in relics.pois:
			if item.kind == "cauldron": check(not item.collected, "The quest cannot use up a campsite pot")
	for kind in ["mouse_light","mouse_heavy","key","interact"]:
		var jar: Dictionary = relics.cracked_jars[0]
		f.night = true
		move_to(jar.position + Vector3.RIGHT*2.)
		var offset: Vector2 = f.player.direction_to(f.field_point(jar.position))
		f.aim = -offset
		f.combat.player_sys.reset_cooldowns()
		key(KEY_J,true)
		for i in 50: f.combat.player_sys.advance_strike(1./60.,f.combat.enemies)
		check(not jar.detonated,"Sword aimed away leaves the oil intact")
		move_to(jar.position + Vector3.RIGHT*2.)
		f.aim = offset
		f.combat.player_sys.reset_cooldowns()
		if kind == "interact":
			key(KEY_E,true)
			key(KEY_E,false)
		elif kind == "key":
			key(KEY_J,true)
		else:
			world.update_camera(0.)
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = world.guide_camera.unproject_position(jar.position)
			click.pressed = true
			c.handle(click)
			if kind == "mouse_heavy":
				for i in 60: f.combat.tick(1./60.)
			click.pressed = false
			c.handle(click)
		for i in 50: f.combat.tick(1./60.)
		check(jar.detonated,"Actual oil vessel ignites via "+kind)
		f.oil = 50.
		c._detonate_jar_index(0)
		check(f.oil == 50., "The same jar cannot grant oil twice")
		relics.reset_cracked_jars()
		await physics_frame
	for idx in relics.cracked_jars.size():
		move_to(relics.cracked_jars[idx].position + Vector3.RIGHT*2.)
		var center: Vector2 = f.field_point(relics.cracked_jars[idx].position)
		var close_foe = f.combat.spawn(0,0)
		var far_foe = f.combat.spawn(0,0)
		close_foe.health = 100.
		close_foe.position = center + Vector2.RIGHT * f.UNITS * 6.
		far_foe.position = center + Vector2.RIGHT * f.UNITS * 8.
		key(KEY_E,true)
		key(KEY_E,false)
		check(relics.cracked_jars[idx].detonated,"Each distinct cracked jar can explode in the same watch")
		check(close_foe.health < 100. and close_foe.burned > 0. and far_foe.burned == 0., "Jar flame only ignites enemies inside the blast radius")
	world.free()
	print("Relic interaction regression: %d errors" % errors)
	quit(1 if errors else 0)
