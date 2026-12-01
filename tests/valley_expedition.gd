extends SceneTree
## Exercises a fresh install, actual file reloads, seeded builds and late encounters.
var world
var c
var failures := 0
var profile := ""
func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func load_world() -> void:
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	c = world.campaign
	await physics_frame
func reload_world() -> void:
	world.free()
	await load_world()
func camp(id: String,number:=1) -> void:
	c.chapter=c.Sites.index_of(id)
	c.night_number=number
	c.select_site(c.chapter)
	c.current.night=false
	c.current.combat.clear_enemies()
	stand(c.current.manifest.fire)
func stand(pixel: Vector2) -> void:
	world.walker.place_at(pixel)
	c.current.player=c.current.field_point(world.walker.global_position)
func kill_first():
	var f=c.current
	f.spawner.release(f.spawner.schedule[0][0],f.scheduled_spawn)
	var foe=f.combat.enemies[0]
	f.combat.damage_enemy(foe,10000.)
	return foe.receipt
func run() -> void:
	profile = OS.get_cache_dir()+"/vigil-test-%d.save"%Time.get_ticks_usec()
	OS.set_environment("NIGHTWATCH_PROFILE",profile)
	await load_world()
	seed_offering("blade")
	var seed1: int = c.legacy.seed_value
	stand(c.current.manifest.fire)
	c.run.bone=80
	c.run.embers=70
	c.legacy.xp=10
	c.begin_night()
	var receipt = kill_first()
	c.step(.01)
	check(c.training!=null,"Threshold opens permanent training")
	if c.training: c.training.choose("blade")
	check(c.current.skill("blade")==1,"A confirmed lesson applies immediately")
	var xp_after: int = c.legacy.xp
	await reload_world()
	check(not c.current.night and c.current.skill("blade")==1 and c.run.embers==70,"Restart restores pre-night supplies and purchased mastery")
	c.begin_night()
	check(kill_first()==receipt and c.legacy.xp==xp_after,"Replaying a scheduled kill may award permanent experience only once")
	c.current.fire_hp=71.
	c.current.combat.player_sys.hurt_player(1000.,Vector2.RIGHT*100.)
	check(c.current.fire_hp==46. and c.current.combat.player_hp==50. and c.current.rescued,"First fall spends 25 fire and rescues at half health")
	c.current.combat.player_sys.safety_grace=0.
	c.current.combat.player_sys.hurt_player(1000.,Vector2.RIGHT*100.)
	check(c.failed,"Second fall ends expedition")
	c.retry()
	check(c.current.manifest.id=="fallen_king" and c.legacy.seed_value!=seed1 and c.run.bone==7 and c.current.skill("blade")==1,"Fresh expedition with permanent blade")
	camp("ossuary_hunt",2)
	c.preparation=73.
	stand(c.Sites.CAMPS[c.Sites.index_of("wreck")].fire)
	c.interact()
	await reload_world()
	check(c.current.manifest.id=="wreck" and c.night_number==1,"Optional camp restores as active")
	c.begin_night(true)
	c.current.finish_guard(true)
	c.step(c.DAWN_SECONDS)
	await reload_world()
	check(c.next_camp and c.current.manifest.id=="ossuary_hunt" and c.night_number==2,"Optional reward resumes march to original main night")
	stand(c.current.manifest.fire)
	c.step(.01)
	check(absf(c.preparation-73.)<.1,"Side trip restores main-camp preparation budget")
	camp("sandstone",2)
	c.legacy.seed_value=101
	c.begin_night()
	var schedule: Array = c.current.spawner.schedule.duplicate(true)
	check(schedule.any(func(row):return row[1]==6),"Sandstone's second watch includes the bellbearer")
	await reload_world()
	c.begin_night(true)
	check(c.current.spawner.schedule==schedule,"Save restores the same enemy schedule")
	c.current.finish_guard(true)
	c.step(c.DAWN_SECONDS)
	await process_frame
	var supplies: int = c.run.embers
	var offers: Array=c.forge.offers.duplicate()
	await reload_world()
	check(c.forge!=null and c.forge.offers==offers and c.run.embers==supplies,"Unclaimed forge restores its offers without paying twice")
	c._receive_oath(offers[0])
	await reload_world()
	check(c.current.manifest.id=="watermill" and c.next_camp and offers[0] in c.run.oaths and c.run.embers==supplies,"Oath and onward march commit together")
	camp("sandstone",2)
	c.legacy.seed_value=202
	c.begin_night(true)
	check(schedule!=c.current.spawner.schedule,"New seed changes enemy composition or attack lanes")
	verify_builds()
	verify_machines()
	verify_north_wall_builds()
	verify_bell()
	verify_mastery()
	await verify_boss()
	for build in ["blade","ring","lamp"]:
		await verify_opening(build)
	await verify_supply_seed()
	print("Expedition checks finished with %d errors"%failures)
	world.free()
	DirAccess.remove_absolute(profile)
	OS.unset_environment("NIGHTWATCH_PROFILE")
	quit(1 if failures else 0)
func verify_builds() -> void:
	camp("fallen_king")
	c.begin_night(true)
	var f=c.current
	var origin: Vector2=f.player
	c.legacy.levels = {"blade":3}
	var foe=f.combat.spawn(3,0)
	foe.position=origin+Vector2.RIGHT*134.
	f.aim=Vector2.RIGHT
	f.combat.slash()
	var hp: float=foe.health
	for i in 16: f.combat.player_sys.advance_strike(1./60.,f.combat.enemies)
	check(hp>foe.health,"Long blade reaches beyond ordinary range")
	c.legacy.levels.ring=3
	check(f.skill("ring")==3 and f.skill("blade")==3,"All learned weapons work together")
	for i in 2:
		f.night_age=2.
		foe.position=f.ring_tip(i,2.)
		hp=foe.health
		f._advance_skills(.016)
		check(foe.health<hp,"Each offset ring hits a target at its rendered contact point")
		var after: float=foe.health
		f._advance_skills(.016)
		check(foe.health==after,"Ring contact is debounced per enemy and ring")
	c.legacy.levels.lamp=3
	c.legacy.levels.lamp_brand=3
	f.four_way=true
	f.aim=Vector2.RIGHT
	f.refresh_lights()
	for angle: float in f.lamp_fans():
		check(f.light_manager.is_position_lit(origin+Vector2.RIGHT.rotated(angle)*100.,true),"Four-way lamp illuminates each arm")
	foe.position=origin+Vector2.LEFT*100.
	hp=foe.health
	f._advance_skills(.5)
	check(foe.lamp_brand_left>0.,"A side or rear lamp can ignite a target")
	f.combat.enemy_sys.step_enemy(foe,.3)
	check(foe.health<hp,"Lamp burn deals damage over time")
	f.four_way=false
	check(f.lamp_fans().size()==1,"Focused lamp switches back to one beam")
func verify_machines() -> void:
	for id in ["charcoal_kilns","watermill"]:
		camp(id)
		var f=c.current
		var house: Node3D=c.works[c.active].get_node("双窑" if id=="charcoal_kilns" else "磨房")
		var middle:=house.global_position+Vector3.UP
		var query:=PhysicsRayQueryParameters3D.create(middle+Vector3.RIGHT*4.,middle,1)
		var hit:=house.get_world_3d().direct_space_state.intersect_ray(query)
		check(not hit.is_empty() and house.is_ancestor_of(hit.collider),"Solid walls block the walker at %s"%id)
		c.run.bone=50
		c.run.embers=50
		stand(f.manifest.cache[0][0])
		check(c.collect(0),"Recovered local machinery part")
		stand(f.manifest.sites[0][1])
		check(c.repair_installation(0),"Local part repairs the machine")
		c.begin_night(true)
		var channels := 2 if id=="charcoal_kilns" else 1
		for lane in channels:
			f.aim=f.player.direction_to(f.paths[lane][0])
			f.machine_wait=0.
			check(f.operate_industry() and f.channel==lane,"Aiming operates the correct physical lane")
			var mob=f.combat.spawn(0,lane)
			var moth=f.combat.spawn(2,lane)
			mob.position=f.paths[lane][0].lerp(f.paths[lane][-1],.65)
			moth.position=mob.position
			var old: Vector2=mob.position
			var hp: float=mob.health
			f._step_machine(.02)
			if id=="charcoal_kilns": check(mob.health<hp and mob.burned>0.,"Selected duct burns the pack")
			else: check(mob.position.distance_to(old)>1. and moth.position==old,"Grain chain drags ground enemies only")
func verify_boss() -> void:
	for slain in [false,true]:
		camp("obsidian_wall",2)
		c.rewarded.erase(c.night_key())
		c.begin_night(true)
		var boss=c.current.combat.spawn(5,0)
		if slain: c.current.combat.damage_enemy(boss,10000.)
		c.current.finish_guard(true)
		c.step(c.DAWN_SECONDS)
		await process_frame
		check(("北墙誓物" in c.run.relics)==slain,"Herald trophy requires a kill before dawn")
		if c.forge: c._receive_oath("")
		c.finished=false

func verify_north_wall_builds() -> void:
	camp("obsidian_wall",2)
	c.begin_night(true)
	var f=c.current
	for build in ["blade","ring","lamp"]:
		c.legacy.levels = {build:3}
		if build=="lamp": c.legacy.levels.lamp_brand=3
		c.run.oaths.assign(["DUST"] if build=="blade" else ["MARK"] if build=="ring" else ["MIGHT","MARK"])
		f.combat.clear_enemies()
		stand(f.manifest.fire)
		f.aim=Vector2.RIGHT
		f.four_way=true
		f.lantern_on=true
		f.refresh_lights()
		var squad := []
		for i in 12:
			var foe=f.combat.spawn(0,i%3)
			var angle: float=lerpf(-1.1,1.1,i/11.) if build=="blade" else i*TAU/12.
			foe.position=f.player+Vector2.from_angle(angle)*(100.+i%3*7.)
			squad.append(foe)
		if build=="blade":
			f.combat.slash(true)
			for frame in 36: f.combat.player_sys.advance_strike(1./60.,f.combat.enemies)
		else:
			for frame in 300:
				f.night_age=(frame+1)/60.
				f._advance_skills(1./60.)
				if build=="lamp":
					for foe in squad:
						if not foe.removed: f.combat.enemy_sys.step_enemy(foe,1./60.)
		var kills:=squad.filter(func(foe):return foe.removed).size()
		print("North wall ",build,": ",kills,"/12")
		check(kills>=8,"A completed %s should clear the dense formation"%build)
	c.run.oaths.clear()

func verify_bell() -> void:
	camp("sandstone",2)
	c.begin_night(true)
	var f=c.current
	var bell=f.combat.spawn(6,0)
	var crawler=f.combat.spawn(0,0)
	bell.position=f.player+Vector2.RIGHT*55.
	crawler.position=bell.position+Vector2.RIGHT*140.
	bell.special=0.
	f.combat.enemy_sys.toll(bell,.65)
	check(bell.charge>0. and crawler.rallied==0.,"Bell precedes the rally")
	f.aim=Vector2.RIGHT
	f.combat.slash()
	for i in 24: f.combat.player_sys.advance_strike(1./60.,f.combat.enemies)
	check(bell.charge==0. and bell.special>0.,"A sword contact interrupts the raised bell")
	bell.special=0.
	f.combat.enemy_sys.toll(bell,1.36)
	check(crawler.rallied>0.,"Completed toll rallies nearby crawlers")

func verify_mastery() -> void:
	var book=c.legacy
	book.levels.clear()
	for gear: String in book.Lessons.FORMS:
		book.levels[gear]=3
		for technique: String in book.Lessons.SIDES[gear]:
			book.levels[technique]=3
	book.learned=45
	book.pending=0
	book.xp=book.threshold()-1
	book.award("test/full",1)
	var hand_after: Array = book.lesson_offers()
	check(book.pending==1 and hand_after.size()==3 and hand_after[0].ends_with("_temper"),"Full mastery still offers combat upgrades")
	check(book.learn(hand_after[0]),"A veteran can take a permanent refinement")
	book.last_family="blade"
	var owned: Array=book.AFFINITY.blade.duplicate()
	owned.erase("DUST")
	var hand: Array=book.offers(owned,"","mastery")
	var reroll: Array=book.offers(owned,"","mastery",hand)
	check("DUST" in hand and "DUST" in reroll,"Even the last unowned affinity can reappear on reroll")

func verify_opening(build: String) -> void:
	DirAccess.remove_absolute(profile)
	await reload_world()
	stand(c.current.manifest.fire)
	check(c.training == null, "Fresh expedition starts directly at the camp")
	seed_offering(build)
	for watch in 3:
		var f=c.current
		check(c.begin_night(),"Fresh %s expedition can begin watch %d"%[build,watch+1])
		if watch==0:
			for i in 3:
				f.spawner.release(f.spawner.schedule[i][0],f.scheduled_spawn)
				var foe=f.combat.enemies.back()
				foe.position=f.player+Vector2.RIGHT*55.
				f.aim=Vector2.RIGHT
				f.combat.slash(true)
				for tick in 75: f.combat.player_sys.tick(1./60.,f.combat.enemies)
			c.step(.016)
			check(c.training!=null,"%s earns a first lesson fighting the fixed west wave"%build)
			if c.training: c.training.choose(build)
		f.night_age=f.watch_length-.01
		f.step_guard(.02)
		c.step(c.DAWN_SECONDS)
		await process_frame
		if c.forge:
			var pick="SWORE" if watch==0 else ""
			if pick=="":
				for id in c.forge.offers:
					if id in c.legacy.AFFINITY[build]: pick=id; break
				check(pick!="","Second camp offers an oath matching %s"%build)
			c.forge.chosen.emit(pick)
		for frame in 1600:
			if not c.next_camp: break
			await physics_frame
			c.step(1./60.)
			world.walker._physics_process(1./60.)
	check(c.current.manifest.id=="charcoal_kilns" and not c.next_camp and c.current.skill(build)>0,
		"First three camps preserve the selected %s mastery"%build)

func verify_supply_seed() -> void:
	c.continue_cycle()
	camp("ossuary_hunt",2)
	var extra: Dictionary=c.works[c.active].caches.back()
	var point: Vector2=extra.point
	check(extra.watch==2 and extra.node.visible,"Second watch enables its own dry-land salvage")
	await reload_world()
	var restored: Dictionary=c.works[c.active].caches.back()
	check(c.run.cycle==2 and restored.point==point and restored.watch==2,"Second-cycle salvage restores at the same surveyed point")
	var first_watch: Dictionary=c.works[c.active].caches[-2]
	check(first_watch.watch==1 and not first_watch.node.visible,"Previous watch's loose find is hidden")

func seed_offering(id: String) -> void:
	for test_seed in range(1, 100):
		c.legacy.seed_value = test_seed
		if id in c.legacy.lesson_offers(): return
	check(false, "No fresh expedition offers " + id)
