extends SceneTree

const Stage := preload("res://scenes/valley/ValleyVigil.tscn")
var world
var campaign
var errors := 0
var roadblock: StaticBody3D

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, description: String) -> void:
	if not condition:
		errors += 1
		push_error(description)

func run() -> void:
	world = Stage.instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	campaign = world.campaign
	if campaign == null or campaign.works.is_empty():
		quit(1)
		return
	await physics_frame
	await physics_frame
	for i in range(1,campaign.encounters.size()):
		assert_dark(i)
	var supplies = campaign.works[0].caches[0]
	world.walker.place_at(campaign.current.manifest.cache[0][0])
	campaign.step(.1)
	check(supplies.node.is_visible_in_tree() and supplies.mark.glyph.is_visible_in_tree() and supplies.mark.highlighted,"Available salvage must have a white mark")
	world.walker.place_at(campaign.encounters[2].manifest.fire)
	campaign.step(.1)
	campaign.interact()
	assert_dark(2)
	check(campaign.DAY_BUDGET == 120.,"Preparation must last two minutes")
	campaign.preparation = campaign.DAY_BUDGET
	world.set_atlas_open(true)
	campaign.step(2.)
	check(campaign.preparation == 120.,"Consulting the atlas consumes preparation")
	world.set_atlas_open(false)
	for frame in 7199:
		campaign.step(1./60.)
	check(not campaign.current.night and campaign.preparation < .02,"Night started before two minutes")
	campaign.step(1./60.)
	check(campaign.current.night,"Two full minutes away from the hearth did not start the night")
	check(not supplies.node.is_visible_in_tree(),"Night salvage remained visible")
	world.walker.place_at(campaign.current.manifest.cache[0][0])
	for i in range(1,campaign.Sites.MAIN_COUNT):
		if not await travel(i):
			break
	if errors == 0:
		for i in range(campaign.Sites.MAIN_COUNT,campaign.encounters.size()):
			var side = campaign.encounters[i]
			world.walker.place_at(side.manifest.fire)
			campaign.step(.01)
			campaign.interact()
			check(campaign.active == i and campaign.works[i].camp_flame.visible, "Optional hearth must ignite on acceptance")
			if not await travel(campaign.Sites.MAIN_COUNT-1):
				break
	print("Camp progression finished with %d errors" % errors)
	world.queue_free()
	await process_frame
	quit(1 if errors else 0)

func assert_dark(i: int) -> void:
	var props = campaign.works[i]
	check(not props.opened and not props.caches[0].node.is_visible_in_tree(),"Unopened camp exposed salvage %d" % i)
	if props.camp_flame:
		check(not props.camp_flame.is_visible_in_tree(),"Unopened camp exposed flame %d" % i)
	else:
		var index: int = campaign.BUILT_IN_HEARTHS[campaign.encounters[i].manifest.id]
		var hearth = world.scenery.get_node("CampHearths").fires[index].get_parent()
		for ember in ["Flame","Firelight","GlowingCoals"]:
			check(not hearth.get_node(ember).is_visible_in_tree(),"%s at unopened camp %d" % [ember,i])

func travel(i: int) -> bool:
	var already_open: bool = i in campaign.visited_camps
	var field = campaign.current
	for watch in range(campaign.night_number,field.manifest.nights+1):
		if not field.night:
			check(campaign.begin_night(),"Could not begin the watch before transfer")
		field.finish_guard(true)
		campaign.step(campaign.DAWN_SECONDS)
	await process_frame
	if is_instance_valid(campaign.forge):
		campaign.forge.chosen.emit("SWORE" if campaign.chapter == 0 else "")
	check(campaign.next_camp and campaign.active == i,"Victory must start the correct march")
	if not already_open:
		assert_dark(i)
	check(not world.walker.input_enabled,"Automatic travel did not take control")
	if i == 1:
		var trail: PackedVector3Array = campaign.escort.path
		var at := trail[0]
		for point in trail:
			if point.distance_to(trail[0]) > 5.:
				at = point
				break
		roadblock = StaticBody3D.new()
		roadblock.position = at
		var wall := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.6,2.,1.6)
		wall.shape = box
		wall.position.y = .95
		roadblock.add_child(wall)
		world.add_child(roadblock)
	var last: Vector3 = world.walker.position
	for frame in 11000:
		await physics_frame
		if i == 1 and frame == 15:
			world.set_atlas_open(true)
			var left: float = campaign.preparation
			var here: Vector3 = world.walker.position
			campaign.step(.8)
			world.walker._physics_process(1./60.)
			check(campaign.preparation == left and here.distance_to(world.walker.position)<.13,"Atlas interrupted marching time or position")
			world.trail_guide.set_destination(8)
			world.set_atlas_open(false)
		campaign.step(1./60.)
		world.walker._physics_process(1./60.)
		if not campaign.next_camp:
			check(world.walker.input_enabled and not campaign.current.night,"Travel failed to hand control back")
			check(campaign.works[i].usable and campaign.works[i].caches[0].node.is_visible_in_tree(),"No salvage on arrival")
			check(campaign.current.field_point(world.walker.position).length() <= 73.,"Walker didn't stop at the hearth")
			if i == 1:
				roadblock.queue_free()
			print("Walked to ",campaign.current.manifest.title," in ",frame," ticks")
			return true
		if frame % 150 == 149:
			if last.distance_to(world.walker.position)<.2:
				break
			last = world.walker.position
	check(false,"March stalled to %d at %s, waypoint %d/%d target %s" % [i,world.walker.position,campaign.escort.cursor,campaign.escort.path.size(),campaign.escort.path[campaign.escort.cursor]])
	return false
