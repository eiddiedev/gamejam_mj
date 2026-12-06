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

func right_click(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = down
	world.campaign.handle(event)

func move_to(point: Vector3) -> void:
	world.walker.place_at(world.campaign.Layout.world_to_pixels(Vector2(point.x,point.z)))
	world.campaign.current.player = world.campaign.current.field_point(world.walker.global_position)

func max_rgb_change(a: Color, b: Color) -> float:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))

func check_northern_daylight() -> void:
	var light = world.campaign.lighting
	var sun: DirectionalLight3D = world.get_node("Daylight/ValleyMoonlight")
	var sky: Environment = world.get_node("Daylight/ValleyAtmosphere").environment
	var start_camp: Vector2 = world.campaign.Sites.CAMPS[0].fire
	var valley_camp: Vector2 = world.campaign.Sites.CAMPS[2].fire
	var snow := Vector2(1123,114)
	var nearest_before: int = world.nearest
	var original_position: Vector3 = world.walker.global_position
	world.nearest = 0
	world.walker.place_at(start_camp)
	light.step(1.)
	check(sun.light_color.r - sun.light_color.g < .075, "First-camp daylight has no amber cast (%s)" % sun.light_color.to_html(false))
	world.walker.place_at(valley_camp)
	light.step(1.)
	var kiln_color := sun.light_color
	var kiln_fog := sky.fog_light_color
	var kiln_density := sky.fog_density
	world.nearest = 3
	light.step(1.)
	check(sun.light_color.is_equal_approx(kiln_color), "Changing a map region cannot change daylight at the same location")
	check(sky.fog_light_color.is_equal_approx(kiln_fog) and is_equal_approx(sky.fog_density, kiln_density), "Changing a map region cannot tint or thicken the fog at the same location")
	var previous := kiln_color
	var previous_fog := kiln_fog
	var max_change := 0.
	for i in range(1, 601):
		world.walker.place_at(valley_camp.lerp(snow, i / 600.))
		light.step(1./60.)
		max_change = maxf(max_change, max_rgb_change(sun.light_color, previous))
		max_change = maxf(max_change, max_rgb_change(sky.fog_light_color, previous_fog))
		previous = sun.light_color
		previous_fog = sky.fog_light_color
	check(sun.light_color.b > sun.light_color.r and sun.light_color.b > kiln_color.b + .10, "Snow receives visibly cooler light than the charcoal kilns")
	check(sky.fog_light_color.b > kiln_fog.b + .05, "Snowline haze becomes bluer above the kilns")
	check(max_change < .06, "Approaching the actual snowline changes light and fog continuously (largest channel step %.4f)" % max_change)
	world.walker.place_at(valley_camp)
	light.step(1.)
	check(sun.light_color.is_equal_approx(kiln_color) and sky.fog_light_color.is_equal_approx(kiln_fog), "Returning south restores the kilns' daylight and fog")
	world.nearest = nearest_before
	move_to(original_position)

func check_night_plunge() -> void:
	var campaign = world.campaign
	var field = campaign.current
	var combat = field.combat
	combat.clear_enemies()
	field.night = true
	world.walker.place_at(field.manifest.fire)
	var landing: Vector3 = world.walker.global_position
	var center: Vector2 = field.field_point(landing)
	var nearby = combat.spawn(combat.Enemy.CRAWLER, 0)
	var distant = combat.spawn(combat.Enemy.CRAWLER, 0)
	nearby.position = center + Vector2.RIGHT * (2.0 * field.UNITS)
	distant.position = center + Vector2.RIGHT * (18.0 * field.UNITS)
	var health_before: float = nearby.health
	world.walker.plunge_landed.emit(landing)
	check(nearby.health < health_before and is_equal_approx(nearby.stagger, 1.2),
		"A nighttime plunge damages and staggers enemies near its landing")
	check(distant.health == distant.max_health and distant.stagger == 0.0,
		"A nighttime plunge leaves enemies outside the impact radius alone")

	for drum: Dictionary in world.giant_relics.pois:
		if drum.kind != "war_drum":
			continue
		var ray := PhysicsRayQueryParameters3D.create(drum.position + Vector3.UP * 7.0, drum.position - Vector3.UP * 7.0, 1, [world.walker.get_rid()])
		var hit: Dictionary = world.walker.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			continue
		drum.cooldown = 0.0
		world.walker.place_at_world(hit.position)
		landing = world.walker.global_position
		center = field.field_point(landing)
		var before_push: Vector2 = center + Vector2.RIGHT * (12.0 * field.UNITS)
		nearby.position = before_push
		nearby.knock = Vector2.ZERO
		nearby.stagger = 0.0
		distant.position = center + Vector2.RIGHT * (18.0 * field.UNITS)
		health_before = nearby.health
		world.walker.plunge_landed.emit(landing)
		check(nearby.health < health_before and is_equal_approx(nearby.stagger, 2.8),
			"Plunging onto a war drum damages and staggers an enemy twelve meters away")
		check(nearby.knock.x > 0.0 and distant.health == distant.max_health and distant.stagger == 0.0,
			"The war drum pushes nearby enemies and leaves distant enemies alone")
		health_before = nearby.health
		world.walker.plunge_landed.emit(landing)
		check(nearby.health == health_before, "The war drum cannot hit again during its cooldown")
		return
	check(false, "The valley has a war drum for the nighttime plunge")

func check_ordinary_drum_jump() -> void:
	var campaign = world.campaign
	var field = campaign.current
	var walker = world.walker
	for index in world.giant_relics.pois.size():
		var drum: Dictionary = world.giant_relics.pois[index]
		if drum.verb != "drum":
			continue
		var ray := PhysicsRayQueryParameters3D.create(drum.position + Vector3.UP * 7.0, drum.position - Vector3.UP * 7.0, 1, [walker.get_rid()])
		var hit: Dictionary = walker.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			continue
		field.night = false
		drum.collected = false
		drum.hits = 0
		drum.cooldown = 0.0
		walker.set_physics_process(true)
		walker.place_at_world(hit.position + Vector3.RIGHT * 4.0)
		await physics_frame
		check(walker.request_jump(), "A regular jump can start beside a war drum")
		for frame in 75:
			await physics_frame
		check(drum.hits == 0 and drum.cooldown == 0.0, "An ordinary jump away from the drum never rings it")
		walker.place_at_world(hit.position)
		await physics_frame
		check(campaign._standing_drum(walker.global_position) == index, "The ordinary jump test starts on the drum head")
		check(walker.request_jump(), "A regular jump can start on the drum head")
		for frame in 75:
			await physics_frame
		check(drum.hits == 1 and is_equal_approx(drum.cooldown, 2.0), "A regular jump landing on the drum rings it once and starts a two-second cooldown")
		world.giant_relics.step_drums(false, 2.0)
		walker.place_at_world(hit.position)
		await physics_frame
		check(walker.request_jump(), "A second regular jump starts after the drum cooldown")
		for frame in 75:
			await physics_frame
		check(drum.collected, "A regular jump can ring the drum again after its cooldown")
		walker.set_physics_process(false)
		world.set_physics_process(false)
		world.giant_relics.reset_all_pois()
		return
	check(false, "The valley has a war drum for ordinary jump landing")

func run() -> void:
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready:
		await world.startup_prepared
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	world.set_process(false)
	await physics_frame
	var c = world.campaign
	var f = c.current
	var relics = world.giant_relics
	check_northern_daylight()
	for spear: Dictionary in relics.pois:
		if spear.id == "south_spear":
			var bones_before: int = c.run.bone
			move_to(spear.position)
			right_click(true)
			c.step(c.PRY_SECONDS + .01)
			right_click(false)
			check(spear.collected and c.run.bone == bones_before + int(spear.bone), "Prying at the broken spear reaches the relic beside the first camp's crossbow")
	for item: Dictionary in relics.pois:
		if item.kind == "cauldron":
			continue
		var marker: Node3D = item.marker
		var outline = marker.get_node_or_null("InteractableOutline")
		check(outline != null and not outline.originals.is_empty(),"%s has an outline on its physical mesh" % item.id)
		for mesh: MeshInstance3D in marker.find_children("*", "MeshInstance3D", true, false):
			check(not mesh.mesh is TorusMesh, "%s should have no ground halo" % item.id)
	for jar: Dictionary in relics.cracked_jars:
		check(not jar.outline.originals.is_empty() and jar.outline.material.get_shader_parameter("ink") == Color.WHITE, "Each explosive jar has a white rim on its physical mesh")
	var pots := 0
	for pot: Dictionary in relics.pois:
		if pot.kind != "cauldron": continue
		if pot.id == "mill_east_cauldron":
			# Verify locked grayscale region blocks relic interaction & displays top notice,
			# then unlock regions before verifying full cooking loop.
			move_to(pot.position + Vector3.RIGHT*2.8)
			f.lantern_on = true
			key(KEY_E,true)
			c.step(1.6)
			key(KEY_E,false)
			check(not pot.collected and c._in_locked_zone, "A cauldron inside a locked grayscale region cannot be cooked until unlocked")
			c.chapter = 7
			c._refresh_map_access()
			c.step(.1)
		pots += 1
		check(pot.marker.find_children("*","OmniLight3D",true,false).is_empty() and pot.marker.find_children("*","MeshInstance3D",true,false).is_empty(), "Unlit pot has no beacon")
		move_to(pot.position + Vector3.RIGHT*2.8)
		f.lantern_on = true
		f.oil = 55.
		c.step(2.)
		check(not pot.collected,"Passing an illuminated pot cannot consume it")
		right_click(true)
		c.step(.9)
		right_click(false)
		c.step(1.)
		check(not pot.collected and pot.heat == 0.,"Releasing E cancels cooking")
		right_click(true)
		move_to(pot.position + Vector3.RIGHT*15.)
		c.step(.1)
		move_to(pot.position + Vector3.RIGHT*2.8)
		c.step(2.)
		check(not pot.collected, "Walking out and back while holding E cannot cook")
		right_click(false)
		var supplies_before := Vector2i(c.wood_carried, c.run.embers)
		right_click(true)
		c.step(1.55)
		right_click(false)
		check(pot.collected and f.oil == 55. and c.legacy.claims.has("giant_practice/" + str(pot.id)) and not c.pending_cauldron_regen and is_instance_valid(pot.get("stove")),"Cooking grants experience and installs flame and steam")
		var expected := supplies_before + Vector2i(1, int(pot.embers))
		check(Vector2i(c.wood_carried, c.run.embers) == expected, "The pot pays immediate firewood and embers")
		check(c.legacy.checkpoint.giants[pot.id][0] and c.legacy.checkpoint.wood.y == c.wood_carried, "The checkpoint stores the claimed pot and its firewood")
		while c.legacy.can_train(): c.legacy.learn(c.legacy.lesson_offers()[0])
		f.oil = 68.
		right_click(true)
		c.step(2.)
		right_click(false)
		check(f.oil == 68. and Vector2i(c.wood_carried, c.run.embers) == expected, "A cooked pot cannot pay twice")
	check(pots == 2, "Both campsite cooking pots verified")
	for oar: Dictionary in relics.pois:
		if oar.id != "mill_oar": continue
		move_to(oar.position)
		c._clear_announcements()
		c.notice("白天探索", "沿岸寻找物资", "", 1, "exploration")
		var wood_before: int = c.wood_carried
		key(KEY_E, true)
		key(KEY_E, false)
		check(c.chronicle.dispatch.text == "再敲 1 下", "The oar hit displays current progress over the ongoing briefing")
		key(KEY_E, true)
		key(KEY_E, false)
		check(oar.collected and c.wood_carried == wood_before + 1 and "干柴已收好" in c.chronicle.dispatch.text and "1 捆干柴" not in c.chronicle.dispatch.text, "The second E press shows the reward in the same frame as granting the wood")
		check(c.chronicle.headline.text.begins_with("已拆取"), "The oar reward immediately replaces its progress prompt")
		c.step(2.1)
		check(not "再敲" in c.chronicle.dispatch.text, "Expired progress never reappears after the reward")
	relics.reset_all_pois()
	c.pending_cauldron_regen = false
	for npc: Dictionary in world.living_world.npcs:
		if npc.quest != "hearth": continue
		move_to(npc.model.global_position)
		c.step(.1)
		check(c.modal_open() and npc.state == "active" and npc.intro not in c.chronicle.dispatch.text, "An NPC introduces the quest in a dialogue")
		c.dismiss_tip_card()
		var stove_xz: Vector2 = npc.subs[0].xz
		move_to(Vector3(stove_xz.x, 0., stove_xz.y))
		f.lantern_on = true
		var wood_before: int = c.wood_carried
		world.living_world.step(2.1, world.walker.global_position, true, false, false, c)
		check(npc.state == "turn_in" and c.wood_carried == wood_before and not c.pending_cauldron_regen, "Lighting the cold hearth requires a return to the woman before its reward")
		move_to(npc.model.global_position + Vector3.RIGHT * 2.0)
		c.step(.1)
		check(npc.state == "returning" and not world.walker.input_enabled and c.wood_carried == wood_before, "Returning to the woman automatically starts the locked hand-in scene without paying early")
		c.step(3.2)
		check(npc.state == "rewarding" and c.wood_carried == wood_before and not c.pending_cauldron_regen, "The woman waits for the full paired thanks before granting firewood")
		c.step(2.3)
		check(npc.state == "done" and c.wood_carried == wood_before + 1 and c.modal_open(), "The finished hand-in grants firewood once and opens its completion dialogue")
		key(KEY_ENTER, true)
		key(KEY_ENTER, false)
		if c.modal_open():
			key(KEY_ENTER, true)
			key(KEY_ENTER, false)
		check(not c.modal_open(), "The acknowledged hand-in dialogue releases gameplay input")
		for item: Dictionary in relics.pois:
			if item.kind == "cauldron": check(not item.collected, "The quest cannot use up a campsite pot")
	for kind in ["mouse_light","mouse_heavy","key"]:
		var jar: Dictionary = relics.cracked_jars[0]
		f.night = true
		move_to(jar.position + Vector3.RIGHT*2.)
		var offset: Vector2 = f.player.direction_to(f.field_point(jar.position))
		f.aim = -offset
		f.combat.player_sys.reset_cooldowns()
		key(KEY_J,true)
		key(KEY_J,false)
		for i in 50: f.combat.player_sys.advance_strike(1./60.,f.combat.enemies)
		check(not jar.detonated,"Sword aimed away leaves the oil intact")
		move_to(jar.position + Vector3.RIGHT*2.)
		f.aim = offset
		f.combat.player_sys.reset_cooldowns()
		right_click(true)
		right_click(false)
		check(jar.hits == 0, "Interact cannot prime a jar")
		for hit in range(1,5):
			if kind == "key":
				key(KEY_J,true)
				key(KEY_J,false)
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
			check(jar.detonated == (hit == 4), "Only the fourth sword strike ignites the jar")
		check(jar.detonated,"Actual oil vessel ignites via "+kind)
		f.oil = 50.
		c._detonate_jar_index(0)
		check(f.oil == 50. and c.legacy.claims.has("cracked_jar/" + str(jar.id)), "Detonation awards exploration XP without refilling oil")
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
		f.aim = f.player.direction_to(center)
		for hit in 4:
			f.combat.player_sys.reset_cooldowns()
			key(KEY_J,true)
			key(KEY_J,false)
			for tick in 50: f.combat.player_sys.advance_strike(1./60.,f.combat.enemies)
		check(relics.cracked_jars[idx].detonated,"Each distinct cracked jar can explode in the same watch")
		check(close_foe.health < 100. and close_foe.burned > 0. and far_foe.burned == 0., "Jar flame only ignites enemies inside the blast radius")
	while c.legacy.can_train(): c.legacy.learn(c.legacy.lesson_offers()[0])
	await check_assisted_drum_climb()
	await check_ordinary_drum_jump()
	check_drums()
	check_night_plunge()
	world.free()
	print("Relic interaction regression: %d errors" % errors)
	quit(1 if errors else 0)

func drum_cut(mouse: bool) -> void:
	var c = world.campaign
	var combat = c.current.combat
	combat.player_sys.reset_cooldowns()
	if mouse:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		c.handle(event)
		event.pressed = false
		c.handle(event)
	else:
		key(KEY_J,true)
		key(KEY_J,false)
	for tick in 35: combat.player_sys.advance_strike(1./60.,combat.enemies)

func check_assisted_drum_climb() -> void:
	var c = world.campaign
	var walker = world.walker
	for drum: Dictionary in world.giant_relics.pois:
		if drum.kind != "war_drum": continue
		var offset := Vector2.UP * 3.5
		if drum.id == "north_drum":
			c.chapter = 7
			c.select_site(7)
			offset = Vector2(1, 1).normalized() * 6.3
		var start: Vector2 = drum.world_xz + offset
		walker.place_at_world(Vector3(start.x, walker.Relief.height_at(start) + .08, start.y))
		for frame in 12: walker._physics_process(1./60.)
		key(KEY_SPACE, true)
		var walked := false
		for frame in 540:
			walker._physics_process(1./60.)
			if frame % 4 == 0: await physics_frame
			var feet: Vector3 = walker.global_position
			if walker.is_on_floor() and Vector2(feet.x, feet.z).distance_to(start) > 1.:
				walked = true
			if not is_instance_valid(walker.facility_approach.facility) and c._standing_drum(feet) >= 0: break
		key(KEY_SPACE, false)
		check(walked and c._standing_drum(walker.global_position) >= 0, "Holding Space at %s walks around and climbs onto the playable drum head" % drum.id)

func check_drums() -> void:
	var c = world.campaign
	var relics = world.giant_relics
	c.chapter = 7
	c._refresh_map_access()
	for idx in relics.pois.size():
		var drum: Dictionary = relics.pois[idx]
		if drum.verb != "drum": continue
		c.current.night = true
		var ray := PhysicsRayQueryParameters3D.create(drum.position+Vector3.UP*7., drum.position-Vector3.UP*7.,1,[world.walker.get_rid()])
		var hit: Dictionary = world.walker.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			check(false,"No climbable drum surface at "+str(drum.id))
			continue
		drum.cooldown = 0.0
		var f = c.current
		f.combat.clear_enemies()
		var side: Vector3 = hit.position + Vector3.RIGHT * 3.5
		move_to(side)
		f.night = false
		world.walker.travel = Vector2.LEFT
		drum_cut(false)
		check(drum.hits == 0 and drum.cooldown == 0., "Striking from the ground in daylight leaves the cache untouched")
		world.walker.place_at_world(hit.position)
		f.player = f.field_point(hit.position)
		check(c._standing_drum(hit.position) == idx, "Feet on the drum head enable daytime strikes")
		world.walker.jump_landed.emit(hit.position)
		check(drum.hits == 1 and not drum.collected and not drum.outline.visible, "An ordinary jump landing on the drum counts once and extinguishes the rim")
		relics.step_drums(false, 2.)
		check(drum.outline.is_visible_in_tree(), "The unlooted drum regains its outline when ready")
		drum_cut(false)
		check(drum.collected, "The second daytime hit awards the supplies")
		var bone: int = c.run.bone
		relics.step_drums(false, 2.)
		drum_cut(false)
		check(not drum.outline.visible and drum.cooldown == 0. and c.run.bone == bone, "An emptied drum stays dark through the day")

		f.night = true
		relics.step_drums(true)
		check(drum.outline.is_visible_in_tree(), "At night even a looted drum is outlined again")
		move_to(side + Vector3.RIGHT * 6.)
		world.walker.travel = Vector2.LEFT
		drum_cut(false)
		check(drum.cooldown == 0., "A distant swing misses the drum")
		move_to(side)
		world.walker.travel = Vector2.RIGHT
		drum_cut(false)
		check(drum.cooldown == 0., "Facing away from the drum does not ring it")
		var victim = f.combat.spawn(0,0)
		victim.health = 200.
		victim.position = f.field_point(hit.position) + Vector2.DOWN * 7. * f.UNITS
		world.walker.travel = Vector2.LEFT
		drum_cut(false)
		check(drum.cooldown == 2. and victim.health < 200. and victim.knock.length() > 0., "A ground-level J strike rings the drum and repels foes")
		check(not drum.outline.is_visible_in_tree(), "The cooling drum loses its outline immediately")
		c.step(.5)
		var left: float = drum.cooldown
		drum_cut(true)
		check(left > 0. and left < 2. and drum.cooldown == left, "Cooldown blocks another hit")
		for tick in 20: c.step(.1)
		check(drum.outline.is_visible_in_tree(), "The rim returns when the drum is ready to strike")
		move_to(side)
		world.walker.travel = Vector2.LEFT
		drum_cut(true)
		check(drum.cooldown == 2. and c.run.bone == bone, "A ground-level mouse strike rings the drum again without duplicating supplies")
