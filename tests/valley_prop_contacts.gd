extends SceneTree
## Run with --headless --fixed-fps 60 --script res://tests/valley_prop_contacts.gd -- --fresh-start.
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Walker := preload("res://scripts/valley/ValleyWalker.gd")
const TICK := 1.0 / 60
var stage
var walker: Walker
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var profile := OS.get_cache_dir().path_join("vigil-contacts-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE",profile)
	stage = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(stage)
	stage.set_process(false)
	stage.set_physics_process(false)
	walker = stage.walker
	walker.input_enabled = false
	walker.set_physics_process(false)
	await physics_frame
	await physics_frame
	var passes := 0
	for arch in stage.guidance.get_children():
		if not arch.find_child("StonePassage", true, false):
			continue
		for side: float in [-1, 1]:
			var offset: Vector3 = arch.basis.z * side * 2.2
			await start_on_ground(arch.position + offset)
			check(await walk_to(arch.position - offset, false), "%s blocked from side %d" % [arch.name, side])
			passes += 1
	check(passes == 18, "Expected both directions through nine quarry arches")

	var landings := 0
	var living = stage.living_world
	for action in living.actions:
		if action.kind != "platform":
			continue
		var base: Vector3 = action.node.position
		await start_on_ground(base + Vector3(-3.9, 0, 0))
		for step: Vector3 in [Vector3(-1.65, 0.64, 0), Vector3(0, 1.25, -0.13), Vector3(1.72, 1.86, 0)]:
			var top := base + step * 1.15
			check(await walk_to(top, true), "%s step at %s is unreachable" % [action.id, top])
			await stand_still()
			check(walker.is_on_floor() and absf(walker.position.y - top.y) < 0.02,
				"%s capsule feet missed the visible tread" % action.id)
			living.step(TICK, walker.position, false, false, false, stage.campaign)
			var on_summit := step.x > 1.0
			check(action.done == on_summit and action.visual.visible != on_summit,
				"%s chest must be visible until the summit landing" % action.id)
			landings += 1
	check(landings == 12, "Expected twelve playable reef landings")
	living.reset_all()
	for action in living.actions:
		if action.kind == "platform":
			check(action.visual.visible and not action.done, "Reset must restore the summit cache")

	# The short and tall jars share geometry but have different rendered scales.
	var space := walker.get_world_3d().direct_space_state
	for stash in stage.giant_relics.stashes:
		var top: Vector3 = stash.position
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top + Vector3.UP, top - Vector3.UP))
		check(not hit.is_empty() and absf(hit.position.y - top.y) < 0.14, "%s lid has no foothold" % stash.id)
	await verify_ballista_pillar()
	await verify_camp_fences()
	verify_legacy_fences()
	await verify_west_fence()
	print("Prop contacts: ballista pillar, 49 flag-to-flag fences in 11 camps, west fence, %d arch traversals, %d landings, %d failures." % [passes, landings, failures])
	stage.free()
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	quit(1 if failures else 0)

func verify_camp_fences() -> void:
	var campaign = stage.campaign
	var space := walker.get_world_3d().direct_space_state
	var body := BoxShape3D.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 1
	query.exclude = [walker.get_rid()]
	var counts := [4,6,4,6,4,6,4,6,3,3,3]
	var total := 0
	for i in campaign.encounters.size():
		var f = campaign.encounters[i]
		var work = campaign.works[i]
		campaign.select_site(i)
		walker.place_at(f.manifest.fire)
		stage.focus = walker.position
		stage.update_camera(1.)
		await physics_frame
		check(f.ring_slot_indices.size() == counts[i], "%s changed saved ring sectors" % f.manifest.id)
		var shrine: Node3D = work.fire
		if f.manifest.id in campaign.BUILT_IN_HEARTHS:
			shrine = stage.scenery.get_node("CampHearths/Hearth%d" % (1 + int(campaign.BUILT_IN_HEARTHS[f.manifest.id])))
		var flags := shrine.find_children("CampFlag*", "Node3D", false, false)
		check(flags.size() == counts[i], "%s visible standard count" % f.manifest.id)
		var posts := PackedVector3Array()
		var ends := PackedVector3Array()
		for slot_id in f.ring_slot_indices:
			total += 1
			var site = work.sites[slot_id]
			var anchor: Node3D = site.anchor
			var pose := anchor.global_transform
			var where := "%s/%s" % [f.manifest.id, anchor.name]
			var span: float = site.collider.get_child(0).shape.size.x
			posts.append(pose * Vector3(-span * .5, 0., 0.))
			ends.append(pose * Vector3(span * .5, 0., 0.))
			body.size = Vector3(span,1.02,1.24)
			query.transform = pose * Transform3D(Basis.IDENTITY,Vector3.UP*.86)
			check(space.intersect_shape(query,1).is_empty(), where + " crosses terrain or scenery")
			var center := pose * Vector3(0,.65,0)
			var screen: Vector2 = stage.guide_camera.unproject_position(center)
			check(campaign._ring_slot_under_mouse(screen) == slot_id, where + " cannot be selected at the visible fence")
			for end: float in [-span*.5,span*.5]:
				var foot := pose * Vector3(end,0,0)
				var terrain: Vector3 = f.floor_at(f.field_point(foot))
				check(absf(terrain.y - foot.y) < .32 and f.River.depth_at(terrain) < .62, where + " has an unsupported foot")
			for across: float in [-span*.38,0,span*.38]:
				var tip := pose * Vector3(across,1.03,0)
				var ray := PhysicsRayQueryParameters3D.create(tip + stage.field_view_direction(f.xz_origin) * stage.FOLLOW_DISTANCE,tip,1,[walker.get_rid()])
				check(space.intersect_ray(ray).is_empty(), where + " is covered by nearby scenery")
		var polygon := PackedVector2Array()
		for n in posts.size():
			polygon.append(Vector2(posts[n].x, posts[n].z))
			var flag: Vector3 = flags[n].global_position
			check(Vector2(flag.x, flag.z).distance_to(polygon[-1]) < .015 and absf(flag.y - posts[n].y) < .18,
				"%s fence %d must touch the foot of its visible flag" % [f.manifest.id, n])
			check(ends[n].distance_to(posts[(n+1) % posts.size()]) < .015,
				"%s fence panels %d and %d have an open seam" % [f.manifest.id, n, (n+1) % posts.size()])
		check(Geometry2D.is_point_in_polygon(f.xz_origin, polygon), "%s fences must enclose the actual hearth" % f.manifest.id)
		for spec: Array in f.manifest.sites:
			check(spec[4] != "gate" or spec[0] == "bridge_chain", "Duplicate passive fence: " + str(spec[0]))
	check(total == 49, "Expected one fence between every pair of flags across eleven camps")
	campaign.select_site(0)
	walker.place_at(campaign.current.manifest.fire)
	stage.focus = walker.position
	stage.update_camera(1.)

func verify_legacy_fences() -> void:
	var campaign = stage.campaign
	var clean: Dictionary = campaign.Checkpoint.build_snapshot(campaign, "day")
	# Numeric saves contain the original fixed facilities and rails, predating the hunt ballista.
	var historical_counts := [10,10,8,14,9,13,12,15,11,11,11]
	for named in [false, true]:
		var old := clean.duplicate(true)
		for k in campaign.encounters.size():
			var f = campaign.encounters[k]
			var rows := []
			for i in f.legacy_tower_ids.size():
				var id: String = f.legacy_tower_ids[i]
				var row := ["",0,0.,0.,false,false]
				if id.begins_with("ring_rail_"):
					row = ["barricade",1,81.,110.,false,false]
				elif f.manifest.get("old_rails", {}).has(id):
					row = ["barricade",2,91.,180.,false,false]
				if named:
					row.append(id)
				rows.append(row)
			check(rows.size() == historical_counts[k],
				"%s lost an old numerical save position" % f.manifest.id)
			old.sites[f.manifest.id].towers = rows
		campaign.legacy.checkpoint = old
		campaign.Checkpoint.restore(campaign, true)
		for f in campaign.encounters:
			check(f.ring_progress().x == f.ring_slot_indices.size(), "%s lost a completed perimeter" % f.manifest.id)
			for i in f.base_site_count:
				var id: String = f.legacy_tower_ids[i]
				if f.manifest.get("old_rails", {}).has(id):
					var wall = f.combat.towers[i]
					check(wall.level == 2 and wall.health == 91., "%s lost its reinforced %s" % [f.manifest.id, id])

	# Two old west panels can map to one flag span. Keep the healthier panel
	# when both have the same rank, including after another save and reload.
	var first = campaign.encounters[0]
	var merged := clean.duplicate(true)
	merged.sites[first.manifest.id].towers = [
		["barricade",2,60.,180.,false,false,"ring_rail_6"],
		["barricade",2,125.,180.,false,false,"ring_rail_7"]]
	campaign.legacy.checkpoint = merged
	campaign.Checkpoint.restore(campaign, true)
	first = campaign.encounters[0]
	check(first.ring_progress().x == 1 and first.combat.towers[0].health == 125.,
		"Two west panels should merge into the tutorial flag span without filling another gap")
	campaign.legacy.checkpoint = campaign.Checkpoint.build_snapshot(campaign, "day")
	campaign.Checkpoint.restore(campaign, true)
	first = campaign.encounters[0]
	check(first.ring_progress().x == 1 and first.combat.towers[0].health == 125.,
		"Saving a migrated flag span must not apply the migration twice")
	campaign.legacy.checkpoint = clean
	campaign.Checkpoint.restore(campaign, true)

func verify_ballista_pillar() -> void:
	var reported_feet := Vector3(-106.67, 3.97, 88.77)
	var pillar := Vector3(-107.11, 3.57, 89.53)
	var outward := Vector3(reported_feet.x - pillar.x, 0.0, reported_feet.z - pillar.z).normalized()
	var approach := reported_feet + outward * 1.6
	await start_on_ground(approach)
	check(not await walk_to(pillar, false), "Walked through the broken pillar near the ballista")
	check(await walk_to(approach, false), "Could not back away after holding movement into the pillar")

	walker.place_at_world(reported_feet)
	await stand_still()
	check(await walk_to(approach, false), "Could not leave the reported stuck position after restoring it")
	var side := pillar + outward.rotated(Vector3.UP, PI / 2.0) * 1.6
	check(await walk_to(side, false) and await walk_to(pillar - outward * 1.6, false),
		"Could not walk around the broken pillar")

func verify_west_fence() -> void:
	var campaign = stage.campaign
	var field = campaign.current
	var slot = field.combat.towers[0]
	var center: Vector3 = field.floor_at(slot.position)
	var yaw: float = field.manifest.sites[0][5]
	var normal := Vector3.BACK.rotated(Vector3.UP, yaw)
	var along := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var half_span: float = field.navigation.rail_dimensions(0).x * .5
	# Run the campaign's actual physics clock, including proximity-based fixture updates.
	stage.set_physics_process(true)
	await start_on_ground(center - normal * 1.5)
	check(await walk_to(center + normal * 1.5, false), "Unbuilt west fence blocks its empty span")
	campaign.run.bone = 50
	campaign.run.embers = 50
	campaign._set_build_mode(true)
	check(campaign._try_place_ring_slot(0), "Failed to build the west fence from beside it")
	campaign._set_build_mode(false)
	for side: float in [-1, 1]:
		await start_on_ground(center + normal * side * 1.5)
		await walk_to(center - normal * side * 1.5, false)
		check((walker.position - center).dot(normal) * side > .25, "Walked through west fence from side %d" % side)
		var climb_key := InputEventKey.new()
		climb_key.pressed = true
		climb_key.physical_keycode = KEY_SPACE
		stage._unhandled_input(climb_key)
		walker.travel = Vector2.ZERO
		walker._physics_process(TICK)
		check(walker.climbing.state == walker.Climbing.State.MANTLING, "Space vaults the intact fence from side %d" % side)
		for tick in 90:
			await physics_frame
			walker._physics_process(TICK)
		check(walker.is_on_floor() and (walker.position - center).dot(normal) * side < -.45, "Vault lands on the ground beyond the fence from side %d" % side)
		var post := center + along * (half_span - .10) * side
		await start_on_ground(post + normal * 1.5)
		await walk_to(post - normal * 1.5, false)
		check((walker.position - post).dot(normal) > .25, "Walked through a west fence end post")
	var outside := center + along * (half_span + 1.)
	check(await walk_to(outside + normal * 1.5, false) and await walk_to(outside - normal * 1.5, false),
		"Cannot walk around the end of the west fence")

	await start_on_ground(center + normal * 1.5)
	campaign.Checkpoint.write_manual(campaign)
	break_west_fence(field)
	await stand_still()
	check(await walk_to(center - normal * 1.5, false), "Destroyed west fence still blocks walking")
	check(campaign.Checkpoint.restore_manual(campaign), "Could not restore the intact west fence checkpoint")
	field = campaign.current
	await stand_still()
	await walk_to(center - normal * 1.5, false)
	check((walker.position - center).dot(normal) > .25, "Loaded west fence allows the player through")

	break_west_fence(field)
	await stand_still()
	await start_on_ground(center)
	check(walker.position.distance_to(center) < .14, "Could not stand between the broken fence posts")
	campaign._set_build_mode(true)
	check(campaign._try_place_ring_slot(0), "Failed to rebuild the destroyed west fence")
	campaign._set_build_mode(false)
	await stand_still()
	var exit_side := normal if (walker.position - center).dot(normal) >= 0. else -normal
	check(await walk_to(center + exit_side * 1.5, false), "Rebuilding the west fence trapped its builder")
	await walk_to(center - exit_side * 1.5, false)
	check((walker.position - center).dot(exit_side) > .25, "Rebuilt west fence allows re-entry")
	await start_on_ground(center - normal * 1.5)
	field.begin_guard(1)
	field.aim = Vector2(normal.x, normal.z)
	check(field.combat.dash(), "Dash failed to start facing the west fence")
	await stand_still()
	var remaining: float = (center - walker.position).dot(normal)
	check(remaining > .25 and remaining < .75, "Dash missed the fence face (signed distance %.2f m)" % remaining)
	stage.set_physics_process(false)
	field.combat.clear_enemies()
	# Isolate the watcher's lantern from the hearth on the inside of the fence.
	var fire_hp: float = field.fire_hp
	field.fire_hp = 0.0
	for side: float in [-1.0, 1.0]:
		for heavy: bool in [false, true]:
			await swing_across_rail(field, center, normal * side, heavy, false)

	# Put a second, solid obstacle between the fence and the first target.
	var wall := StaticBody3D.new()
	stage.add_child(wall)
	wall.global_position = center + normal * .47 + Vector3.UP * .7
	wall.rotation.y = yaw
	var shape := CollisionShape3D.new()
	var stone := BoxShape3D.new()
	stone.size = Vector3(2.0, 1.4, .15)
	shape.shape = stone
	wall.add_child(shape)
	for heavy: bool in [false, true]:
		await swing_across_rail(field, center, normal, heavy, true)
	wall.free()
	field.fire_hp = fire_hp
	field.refresh_lights()

func swing_across_rail(field, center: Vector3, forward: Vector3, heavy: bool, solid_wall: bool) -> void:
	await start_on_ground(center - forward * .80)
	var combat = field.combat
	var direction := Vector2(forward.x, forward.z)
	var origin: Vector2 = field.field_point(walker.global_position)
	field.player = origin
	field.aim = direction
	var near_foe = training_foe(combat, field.field_point(center + forward * .80))
	var heavy_only = training_foe(combat, origin + direction * (3.07 * field.UNITS))
	var distant = training_foe(combat, origin + direction * (4.2 * field.UNITS))
	var behind = training_foe(combat, origin - direction * (1.0 * field.UNITS))
	behind.kind = combat.Enemy.SHADE
	behind.lit = false
	near_foe.kind = combat.Enemy.SHADE
	near_foe.lit = false
	field.refresh_lights()
	check(field.light_manager.is_position_lit(near_foe.position) == not solid_wall,
		"The lantern should reveal the shade across the west fence until stone blocks the beam")
	check(field.light_manager.light_blocked(origin,near_foe.position) == solid_wall,"Lantern crosses the fence but stops at solid stone")
	near_foe.facing = -direction
	check(not combat.enemy_sys.attack_reaches(near_foe, origin, 90.0), "A crawler could attack back through the rail")
	check(combat.move_in_world(near_foe.position, origin - near_foe.position, near_foe.radius).is_equal_approx(near_foe.position),
		"The rail let a ground enemy walk through")
	combat.start_charge()
	combat.player_sys.tick(.46 if heavy else TICK, combat.enemies)
	check(combat.release_attack() and combat.strike_heavy == heavy, "Sword input did not start the requested swing")
	for tick in 60:
		combat.player_sys.tick(TICK, combat.enemies)
	check((near_foe.health < 500.) == not solid_wall, "Wrong contact across rail (heavy=%s, stone=%s)" % [heavy, solid_wall])
	check((heavy_only.health < 500.) == (heavy and not solid_wall), "Light and heavy sword reach should differ across the fence")
	check(distant.health == 500. and behind.health == 500., "A target outside sword range or behind the watcher took damage")
	check((walker.global_position - center).dot(forward) < -.25, "Swing lunged through the rail")
	combat.clear_enemies()

func training_foe(combat, at: Vector2):
	var foe = combat.spawn(combat.Enemy.CRAWLER, 0)
	foe.position = at
	foe.max_health = 500.
	foe.health = 500.
	return foe

func break_west_fence(field) -> void:
	var slot = field.combat.towers[0]
	var foe = field.combat.spawn(field.combat.Enemy.CRAWLER, 0)
	foe.power = slot.health + 1.
	field.combat.tower_sys.hit_barricade(slot, foe)
	field.combat.clear_enemies()

func start_on_ground(at: Vector3) -> void:
	at.y = Relief.height_at(Vector2(at.x, at.z)) + 0.06
	walker.position = at
	walker.safe_position = at
	walker.velocity = Vector3.ZERO
	await stand_still()

func stand_still() -> void:
	walker.travel = Vector2.ZERO
	for tick in 48:
		await physics_frame
		walker._physics_process(TICK)

func walk_to(target: Vector3, jump: bool) -> bool:
	for tick in 145:
		var dir := Vector2(target.x - walker.position.x, target.z - walker.position.z)
		if dir.length() < 0.11:
			return true
		walker.travel = dir.normalized()
		if jump and tick % 32 == 0:
			walker.request_jump()
		await physics_frame
		walker._physics_process(TICK)
	return false

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
