extends SceneTree
## Run with --headless --fixed-fps 60. Checks authored approaches, local
## salvage and repair, real combat hits, checkpoint rollback and progression.

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
var world
var campaign
var problems := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	campaign = world.campaign
	await physics_frame
	check(campaign.encounters.size() == 9 and world.trail_guide.camp_buttons.size() == 9,
		"Nine playable sites are present in the same world and atlas")
	verify_approaches()
	await verify_preparation()
	await verify_journey()
	await verify_exploration_and_gifts()
	verify_relics()
	verify_jaw_echo()
	print("Valley vigil checks completed with %d errors" % problems)
	world.queue_free()
	await process_frame
	quit(1 if problems else 0)


func verify_approaches() -> void:
	for field in campaign.encounters:
		field.player = Vector2(10000,10000)
		field.night = true
		for lane in 3:
			var foe = field.combat.spawn(0,lane)
			if foe == null:
				check(false,field.manifest.id+" failed to spawn a lane")
				continue
			for frame in 4500:
				field.combat.enemy_sys.step_enemy(foe,1./60.)
				if foe.position.length() <= 25.:
					break
			check(foe.position.length() <= 25.,"%s lane %d stalled %0.1fm from the fire" %
				[field.manifest.id,lane,foe.position.length()/field.UNITS])
			field.combat.clear_enemies()
		field.night = false


func verify_preparation() -> void:
	var field = campaign.current
	var layout: Array = field.manifest.cache.duplicate(true)
	check(field.support_kind == ["barricade","ballista","brazier"] and campaign.works[0].sites.size() == 3,"The first camp must present exactly three physical works")
	check(layout.size()==2,"Camp keeps its bow part and teaching bone")
	var seen := {}
	var closest := INF
	var farthest := 0.
	for pickup in campaign.wild_supplies:
		var units: int = pickup.bone+pickup.embers
		var point: Vector3 = pickup.node.global_position
		var distance: float = point.distance_to(field.floor_at(Vector2.ZERO))
		check(not seen.has(point) and units in [1,2,3] and pickup.bone*pickup.embers==0,"Distinct single-resource wild finds")
		seen[point] = true
		closest = minf(closest,distance)
		farthest = maxf(farthest,distance)
	check(seen.size()>=20 and closest>8. and farthest>150.,"Landscape supplies extend well beyond the first camp")
	var case_before: int = campaign.run.bone
	var bone_pick: Vector2 = field.manifest.cache[1][0]
	place(world.START_PIXELS[0])
	check(campaign._near_supply() == 1,"The starter bone must be within reach at spawn")
	place(bone_pick)
	campaign._refresh_hud()
	check(campaign.chronicle.brief.text.contains("围栏"),"The bone should explain its use before pickup")
	campaign.run.relics.append("残薪灰钵")
	var prior_embers: int = campaign.run.embers
	check(campaign.collect(1),"Loose bones can be collected by their real scene prop")
	check(campaign.notification.contains("骨围栏") and campaign._near_fixture() == 0,"Picking up the starter bone must point to a reachable fence")
	check(not campaign.collect(1) and campaign.run.bone == case_before+1,"Salvage was duplicated")
	check(campaign.run.embers == prior_embers,"A single bone may not also award fuel under the ash relic")
	campaign.run.relics.erase("残薪灰钵")
	place(field.manifest.sites[0][1])
	check(campaign.repair_installation(0),"Collected bone can be fitted to the old fence posts")
	check(field.combat.towers[0].kind == "barricade" and field.combat.towers[0].level == 1,"Bone fence did not install")
	place(field.manifest.sites[1][1])
	check(not campaign.repair_installation(1),"The old bow accepted construction without its local machinery")
	place(field.manifest.cache[0][0])
	check(campaign.collect(0),"The old bow part must be recoverable")
	for i in campaign.wild_supplies.size():
		var pickup = campaign.wild_supplies[i]
		if pickup.bone == 0: continue
		var point: Vector3 = pickup.node.global_position
		place(Layout.world_to_pixels(Vector2(point.x,point.z)))
		check(campaign._near_supply()==i+layout.size() and campaign.collect(i+layout.size()),"Wild bones can be found and gathered at the scenery")
		if campaign.run.bone >= 6: break
	place(field.manifest.sites[1][1])
	check(campaign.repair_installation(1),"Bone bow could not be repaired using its local part")
	place(field.manifest.fire+Vector2(3,0))
	check(campaign.begin_night(),"The first camp cannot start its night")
	var watcher = world.walker.figure.get_node("FieldWatcher")
	campaign.lighting.step(.12)
	check(watcher.is_visible_in_tree() and world.walker.figure.sword.is_visible_in_tree() and not campaign.lighting.figures.actors.has(field.combat.watcher),"Original walking rig wields its sword after dark")
	field.hazards.weather_left = 8.
	check(is_zero_approx(field.mist_strength()),"Fog starts clear")
	field.hazards.weather_left = 6.75
	check(is_equal_approx(field.mist_strength(),.5),"Fog grows gradually")
	field.hazards.weather_left = 4.
	check(is_equal_approx(field.light_radius_scale(),.7),"Fog reduces visibility at its peak")
	field.hazards.weather_left = 1.25
	check(is_equal_approx(field.mist_strength(),.5),"Fog lifts gradually")
	var night_embers: int = campaign.run.embers
	var night_health: float = field.fire_hp
	field.hurt_fire(1000.0)
	check(campaign.failed,"Extinguishing the hearth did not fail the night")
	campaign.run.embers += 57
	campaign.retry()
	check(field.manifest.cache == layout and not campaign.works[0].caches[1].available,"Retry must keep the same gathered and uncollected items")
	check(field.night and is_equal_approx(field.fire_hp,night_health) and campaign.run.embers == night_embers,
		"Retry failed to restore the pre-night inventory and fire")
	check(field.combat.towers[0].level == 1 and field.combat.towers[1].level == 1,"Retry lost an installed prop")
	var foe = field.combat.spawn(0,0)
	foe.position = field.player+Vector2(27,0)
	field.aim = Vector2.RIGHT
	field.combat.slash()
	var starting_hp: float = foe.health
	for i in 22:
		field.step_guard(1./60.)
	check(foe.health < starting_hp,"A melee contact at the actual campsite did not damage an enemy")
	field.restore_guard()
	await physics_frame


func verify_journey() -> void:
	var nights := 0
	for chapter in 6:
		var field = campaign.current
		check(campaign.chapter == chapter and not field.optional,"Main stage order diverges from the atlas")
		place(field.manifest.fire+Vector2(2,0))
		if chapter == 0 and not field.night:
			campaign.next_camp = false
		if field.manifest.id == "root_keep":
			place(field.manifest.cache[2][0])
			campaign.collect(2)
			check(field.toggle_crossing(),"The repaired water gate could not close")
			campaign.works[chapter].sync()
			check(campaign.works[chapter].crossing_door.collision_layer == 1 and field.enemy_path(1) == field.detours[1],
				"The same gate must block the physical passage and change the enemy lane")
			field.hazards.bridge_cooldown = 0.
			field.toggle_crossing()
			campaign.works[chapter].sync()
			place(field.manifest.fire+Vector2(2,0))
		for watch in field.manifest.nights:
			check(campaign.begin_night(),"Could not start %s watch %d" % [field.manifest.id,watch+1])
			check(field.spawner.remaining() > 0,"The night has no scheduled enemies")
			nights += 1
			# Consume the wave cursor after the live melee and path checks. This
			# isolates all inter-night and post-victory transitions from AI timing.
			field.combat.clear_enemies()
			field.spawner.cursor = field.spawner.schedule.size()
			field.step_guard(1./60.)
			check(field.night,"Clearing every enemy early cannot skip the watch")
			field.combat.spawn(0,0)
			var bone_before: int = campaign.run.bone
			field.night_age = field.watch_length-.005
			field.step_guard(.02)
			check(not field.night and field.combat.count_enemies()==0 and campaign.dawn_left>0.,"Living enemies disappear at sunrise")
			campaign.step(1.6)
			check(campaign.run.bone==bone_before and not is_instance_valid(campaign.forge),"No reward midway through dawn")
			campaign.step(1.61)
		await process_frame
		check(is_instance_valid(campaign.forge), "Completing the camp should open the oath forge")
		if not is_instance_valid(campaign.forge):
			break
		campaign._receive_oath("SWORE" if chapter==0 else "")
		await process_frame
	check(nights == 10 and campaign.finished and "SWORE" in campaign.run.oaths,
		"Ten main nights must reach the continuous run's finale")
	campaign.continue_cycle()
	await physics_frame
	check(campaign.chapter == 0 and campaign.run.cycle == 2 and "SWORE" in campaign.run.oaths,
		"The second cycle failed to keep the oath")
	for id in [6,7,8]:
		if campaign.next_camp:
			place(campaign.current.manifest.fire)
		var side = campaign.encounters[id]
		place(side.manifest.fire)
		campaign.interact()
		check(campaign.active==id and campaign.current.optional,"The optional site did not activate")
		if campaign.active!=id:
			continue
		place(side.manifest.fire+Vector2(2,0))
		check(campaign.begin_night(),"The optional encounter could not start")
		side.spawner.cursor = side.spawner.schedule.size()
		side.night_age = side.watch_length-.005
		side.step_guard(1./60.)
		campaign.step(campaign.DAWN_SECONDS)
		await process_frame
		if is_instance_valid(campaign.forge):
			campaign._receive_oath("BOND")
		check(campaign.active==0 and id in campaign.side_spent,"Optional reward did not return to the current main stage")


func verify_exploration_and_gifts() -> void:
	campaign.continue_cycle()
	var events = campaign.discoveries
	var g := InputEventKey.new()
	g.physical_keycode = KEY_G
	g.pressed = true
	for i in 4:
		if not events.HOME[i] in campaign.visited_camps:
			place(events.PLACES[i][1])
			check(events.nearest() != i,"Future discovery must stay dormant")
			campaign.select_site(events.HOME[i])
		place(events.PLACES[i][1])
		world._unhandled_input(g)
		check(is_instance_valid(events.overlay),"G opens the discovery at site %d" % i)
		if not is_instance_valid(events.overlay):
			continue
		var buttons = events.overlay.find_children("*","Button",true,false)
		buttons[0].pressed.emit()
		if i == 0 or i == 2:
			var forge = events.overlay
			check(forge.reroll_available == (i==2),"Only the altar offers a reroll")
			var id = forge.forced if i==0 else forge.offers[0]
			forge.chosen.emit(id)
			check(id in campaign.run.oaths,"The discovery oath is active")
		check(events.spent.has(i) and not campaign.modal_open(),"Discovery resolves once and returns to travel")
	for i in range(4,events.PLACES.size()):
		campaign.select_site(events.HOME[i])
		place(events.PLACES[i][1])
		world._unhandled_input(g)
		check(is_instance_valid(events.overlay),"New discovery %d can be investigated" % i)
		if is_instance_valid(events.overlay):
			var buttons = events.overlay.find_children("*","Button",true,false)
			buttons[1].pressed.emit()
			check(events.spent.has(i) and not campaign.modal_open(),"Discovery resolves %d" % i)
	campaign.select_site(0)
	var field = campaign.current
	place(field.manifest.fire)
	field.fire_hp = 42.
	field.oil = 50.
	campaign.run.relics.assign(["巡夜油芯"])
	check(campaign.begin_night(),"Can start night after road events")
	check(field.combat.ally != null and field.fire_hp == 82. and field.oil == 66. and is_equal_approx(campaign.run.speed_bonus,.15),
		"Rations, patrol, curse and wick apply to the next night")
	var before: float = field.combat.player_hp_max
	field.combat.enemy_sys.xp = field.rank_target - 1
	var foe = field.combat.spawn(0,0)
	field.combat.damage_enemy(foe,10000.)
	await process_frame
	await process_frame
	check(field.perk_open and campaign.modal_open(),"Killing an enemy opens the threshold reward")
	if field.perk_open:
		field.gift_panel.choose(0)
	check(not campaign.modal_open() and field.night_rank == 2 and field.perks.edge == 1,"Choosing a gift modifies this battle")
	field.hurt_fire(1000.)
	campaign.retry()
	check(field.night_rank == 1 and field.perks.edge == 0 and field.combat.player_hp_max == before and field.combat.ally != null and field.fire_hp == 82. and field.oil == 66.,
		"Retry restores the build and applies the one-night rewards exactly once")
	field.finish_guard(true)
	campaign.step(campaign.DAWN_SECONDS)
	check(not campaign.run.ally and campaign.run.speed_bonus == 0. and field.combat.ally == null,"One-night effects expire on victory")


func verify_relics() -> void:
	campaign.continue_cycle()
	campaign.select_site(1)
	var field = campaign.current
	campaign.run.relics.assign(["寒铁护心","灯油石瓶","残薪灰钵","长夜断笛"])
	var hp: float = field.combat.player_hp_max
	var bone: int = campaign.run.bone
	var embers: int = campaign.run.embers
	var stash = campaign.works[1].caches[0]
	place(field.manifest.cache[0][0])
	check(campaign.collect(0) and campaign.run.bone == bone + stash.bone + 3 and campaign.run.embers == embers + stash.embers + 4,"Ash bowl salvage bonus")
	place(field.manifest.fire)
	check(campaign.begin_night() and field.combat.player_hp_max == hp + 20. and field.combat.xp == 6,"Equipped relics applied when entering the watch")
	var oil: float = field.oil
	field.step_guard(.5)
	check(is_equal_approx(field.oil,oil-.58*.5*.7),"Flask reduces lamp use by thirty percent")
	field.hurt_fire(1000.)
	campaign.retry()
	check(field.combat.player_hp_max == hp + 20. and field.combat.xp == 6,"Retry cannot stack iron heart or flute")
	field.finish_guard(true)
	campaign.step(campaign.DAWN_SECONDS)
	check(campaign.begin_night() and field.combat.player_hp_max == hp + 20. and field.combat.xp == 12,"Second night reapplies flute without stacking max health")

func verify_jaw_echo() -> void:
	campaign.continue_cycle()
	campaign.select_site(1)
	var f = campaign.current
	var works = campaign.works[1]
	var hearth: Vector3 = works.fire.global_position
	var ray := PhysicsRayQueryParameters3D.create(hearth+Vector3.UP*12.,hearth+Vector3.UP*.4,1,[world.walker.get_rid()])
	check(world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),"The skull camp needs open sky above its fire")
	place(f.manifest.cache[0][0])
	campaign.collect(0)
	place(f.manifest.sites[0][1])
	check(campaign.repair_installation(0) and works.jaw_line.visible,"Fitting the old rope should connect the skull and winding post")
	check(not f.ring_jaw(),"The bone cannot be rung in daylight")
	place(f.manifest.fire)
	campaign.begin_night()
	check(not f.ring_jaw(),"Ringing the skull requires reaching the winch")
	place(f.manifest.sites[0][1])
	var key := InputEventKey.new()
	key.physical_keycode = KEY_R
	key.pressed = true
	campaign.handle(key)
	check(f.echo_age==0. and not f.ring_jaw(),"The R interaction rings once per recovery period")
	var walker = f.combat.spawn(0,0)
	var moth = f.combat.spawn(f.combat.Enemy.MOTH,0)
	walker.position = f.echo_center + Vector2.RIGHT*8.*f.UNITS
	moth.position = walker.position
	walker.tell = .3
	f._step_echo(.25)
	check(walker.stagger==0.,"The impulse must travel before it hits")
	f._step_echo(.6)
	check(walker.stagger>1. and walker.tell==0. and moth.stagger==0.,"A ground target is interrupted when the wave arrives")
	f.hurt_fire(1000.)
	campaign.retry()
	check(f.echo_age<0. and f.echo_cooldown==0.,"Retry resets the bone impulse")

func place(at: Vector2) -> void:
	world.walker.place_at(at)
	campaign.step(1./60.)


func check(value: bool,label: String) -> void:
	if not value:
		problems += 1
		printerr(label)
