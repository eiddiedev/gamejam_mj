extends SceneTree
## Native render test. Each foreground comparison holds the camera and actor still.
## godot --rendering-method forward_plus --resolution 1152x720 --fixed-fps 60 --path . --script res://tests/valley_occlusion_smoke.gd

const Stage = preload("res://scenes/valley/ValleyWalk.tscn")
const BODY := Rect2i(87,75,18,42)
const CROP_PIXELS := 192
const PIXELS_PER_METRE := 32.0
var game
var failed := false
var reveal_enabled := true

func _initialize() -> void:
	root.unfocusable = true
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The occlusion smoke test needs a native 3D renderer.")
		quit(1)
		return
	game = Stage.instantiate()
	root.add_child(game)
	# Native captures must keep rendering and simulating while another window is active.
	root.focus_exited.disconnect(game.set_foreground.bind(false))
	game.set_foreground(true)
	game.set_process(false)
	game.walker.input_enabled = false
	game.walker.figure.get_node("FieldWatcher/AnimationPlayer").pause()
	game.hud.hide()
	await check_opaque_enemies()
	await check_site("leaf canopy",Vector2(345,587),"ValleyLandmarks/ValleyEcology")
	await check_site("stone arch",Vector2(1214,590.5),"ValleyLandmarks/RootKeep")
	await check_site("elevated bridge",Vector2(1088.5,356.8),"RiverAndCrossings")
	await check_site("open crossroads",Vector2(401,502))
	await check_terrain_at_supply()
	await check_site("side canopy beside clear tread",Vector2(318,634.4))
	await check_site("bridge deck under the walker",Vector2(1080,380),"",false,14.1)
	await check_solid_bone_contact()
	await check_oak_foot()
	await check_trunks_during_walk()
	await check_separate_props()
	await check_fade()
	await check_site("atlas",Vector2(345,587),"",true)
	await check_forest_shade()
	if not failed:
		print("PASS: fine foreground dots behind real blockers; separate props, bridge footing and open scenery stay visible.")
	quit(1 if failed else 0)

func check_opaque_enemies() -> void:
	const Puppets := preload("res://scripts/model/CombatPuppets.gd")
	const Enemy := preload("res://scripts/entities/EnemyController.gd")
	await check_site("enemy test crossroads",Vector2(401,502))
	var figures := Puppets.new()
	game.add_child(figures)
	var chest: Vector3 = game.walker.position + Vector3.UP*.96
	var eye: Vector3 = game.camera.global_basis.z
	var center := Rect2i(89,89,14,14)
	for kind in [Enemy.BELL, Enemy.HERALD]:
		var enemy := Enemy.new()
		enemy.kind = kind
		var rig := figures._copy_enemy_rig(kind)
		figures._crown_boss_rig(enemy,rig)
		var enemy_root: Node3D = rig.root
		enemy_root.global_position = game.walker.position + eye*3.
		# Model a solid piece of equipment added after the rig was created.
		var armor := make_panel("EnemyArmor",Vector2(.72,1.2),chest+eye*5.)
		armor.reparent(enemy_root)
		set_reveal(false)
		var opaque := await snapshot()
		set_reveal(true)
		var visible := await snapshot()
		var view = game.occlusion_view
		for mesh: GeometryInstance3D in enemy_root.find_children("*","GeometryInstance3D",true,false):
			check(not view.wanted.has(mesh.get_instance_id()),"Enemy body and attachments must not be picked")
		check(mean_color_change(opaque,visible,center) < .01,"Enemy armor must stay opaque over the walker")
		var scenery := make_panel("SceneryBehindEnemy",Vector2(2.5,2.5),chest+eye*2.)
		var with_scenery := await snapshot()
		check(view.wanted.has(scenery.get_instance_id()),"Scenery beside the enemy remains eligible for reveal")
		check(mean_color_change(opaque,with_scenery,center) < .01,"Revealing nearby scenery must not punch holes in enemy armor")
		scenery.free()
		enemy_root.free()
		enemy.free()
	figures.free()
	print("Enemy occlusion: Bell and Herald remain solid in front of the walker.")

func check_solid_bone_contact() -> void:
	# Approach the west upper arm from the far side, where the angled camera
	# would open a hole even though the capsule physically stops at the bone.
	var walker: CharacterBody3D = game.walker
	var shoulder := Vector2(194,791.5)
	var elbow := Vector2(139.8,747.2)
	var approach := (elbow-shoulder).normalized().orthogonal()
	walker.set_physics_process(false)
	walker.place_at(shoulder.lerp(elbow,.18)-approach*10.)
	var start := Vector2(walker.position.x, walker.position.z)
	var touched_arm := false
	for tick in 90:
		await physics_frame
		walker.travel = approach
		walker._physics_process(1./60.)
		for slide in walker.get_slide_collision_count():
			var body := walker.get_slide_collision(slide).get_collider()
			if String(body.get_path()).contains("CervicalShoulderAndHipJoints/Fossilised bone"):
				touched_arm = true
	walker.travel = Vector2.ZERO
	# A contact with the sloping ground can follow the bone during the same step.
	var advance := (Vector2(walker.position.x, walker.position.z) - start).dot(approach)
	check(touched_arm and advance < 10. * game.Layout.METERS_PER_PIXEL,
		"The standing capsule should stop against the solid upper arm")
	game.focus = walker.position
	game.update_camera(1.)
	var view = game.occlusion_view
	var blockers: Dictionary = view.picker.pick(game,game.camera,walker.position,walker.figure,view.CAPTURE_LAYERS|view.PAPER_LAYER)
	var bone_found := blockers.keys().any(func(mesh): return String(mesh.get_path()).contains("CervicalShoulderAndHipJoints"))
	check(not bone_found,"A colliding bone beside the player should stay opaque")
	walker.set_physics_process(true)

func check_oak_foot() -> void:
	var walker: CharacterBody3D = game.walker
	var starts := [Vector2(1184,608), Vector2(1177,608), Vector2(1171,603)]
	var stem := preload("res://scripts/valley/look/keep/ButtressRoots.gd").STEM
	walker.set_physics_process(false)
	for start: Vector2 in starts:
		walker.place_at(start)
		walker.travel = start.direction_to(stem)
		for tick in 84:
			await physics_frame
			walker._physics_process(1./60.)
		walker.travel = Vector2.ZERO
		game.focus = walker.position
		game.update_camera(1.)
		var view = game.occlusion_view
		var blockers: Dictionary = view.picker.pick(game,game.camera,walker.position,walker.figure,view.CAPTURE_LAYERS|view.PAPER_LAYER)
		for mesh: GeometryInstance3D in blockers:
			var id := String(mesh.name)
			check(not (id == "AncientOak" or id.begins_with("MossAtTreefoot") or id in ["BuriedRootFlare","RootsInMortar"]),
				"Camp oak foot should stay opaque at the end of the approach from %s (%s)" % [start,id])
	walker.set_physics_process(true)

func check_trunks_during_walk() -> void:
	var walker: CharacterBody3D = game.walker
	var keep: Node = game.get_node("ValleyLandmarks/RootKeep")
	var oak: MeshInstance3D = keep.find_child("AncientOak",true,false)
	var branch: MeshInstance3D = keep.find_child("AncientOakOverhang",true,false)
	var woodland: Node = game.get_node("ValleyLandmarks/ValleyEcology/WoodlandEdgesAndRockShelf")
	var trunks := woodland.find_children("Trunk_*","MultiMeshInstance3D",false,false)
	for surface: String in ["Trunk", "Branch", "Foliage"]:
		for near: MultiMeshInstance3D in woodland.find_children(surface + "_*", "MultiMeshInstance3D", false, false):
			if String(near.name).ends_with("_Distant"):
				continue
			var distant := woodland.get_node_or_null(String(near.name) + "_Distant") as MultiMeshInstance3D
			check(distant != null and near.visibility_range_end - near.visibility_range_end_margin >=
				distant.visibility_range_begin + distant.visibility_range_begin_margin,
				"A newly visible tree cell always has a mesh at the detail transition: " + String(near.name))
	trunks.append_array(keep.find_children("GroveTrunk_*","MultiMeshInstance3D",true,false))
	trunks.append(oak)
	check(branch != null and branch.mesh.get_surface_count() > 0 and trunks.size() > 10 and oak != null,
		"Solid trunks and the ancient oak overhang should exist as separate pieces")
	if not oak:
		return
	for trunk: GeometryInstance3D in trunks:
		check(trunk.has_meta("occlusion_opaque"),"A woodland trunk is eligible for fading: "+trunk.name)
	walker.set_physics_process(false)
	for walk: Array in [[Vector2(1173,606),Vector2(1,-.20)],[Vector2(345,596),Vector2(.12,-1)]]:
		walker.place_at(walk[0])
		walker.travel = walk[1].normalized()
		for tick in 80:
			await physics_frame
			walker._physics_process(1./60.)
			game.focus = walker.position
			game.update_camera(1./60.)
			var view = game.occlusion_view
			view._process(1./60.)
			for trunk: GeometryInstance3D in trunks:
				if view.saved_layers.has(trunk.get_instance_id()):
					check(false,"A trunk changed rendering layers during movement: "+trunk.name)
					break
		walker.travel = Vector2.ZERO
	walker.set_physics_process(true)

func check_site(label: String, pixel: Vector2, blocker_path := "", atlas := false, height := -INF) -> void:
	game.walker.place_at(pixel)
	if is_finite(height):
		game.walker.position.y = height
		game.walker.previous_feet = game.walker.position
	for tick in 16:
		await physics_frame
	reveal_enabled = not atlas
	game.in_overview = atlas
	game.focus = game.walker.position
	game.update_camera(1.)
	var normal := await snapshot()
	var without_walker: Image
	if not blocker_path.is_empty():
		var hidden := shadows_only(game.walker.figure)
		without_walker = await snapshot()
		restore_meshes(hidden)
	if atlas:
		check(game.occlusion_view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Atlas left the detail camera running")
	set_reveal(false)
	var front := await snapshot()
	if blocker_path.is_empty():
		var area := Rect2i(2,2,CROP_PIXELS-4,CROP_PIXELS-4)
		var change := mean_color_change(normal,front,area)
		print("%s: nearby scenery colour difference %.4f" % [label,change])
		check(change < .007, label + " changed scenery with a clear sightline")
		return

	# Capture the unfiltered actor at the same pixel, with the occluder's shadows
	# intact. A second reference isolates actual coat pixels from floor and lamp.
	var blocker := shadows_only(game.get_node(blocker_path),label == "leaf canopy")
	var actor := await snapshot()
	var walker := shadows_only(game.walker.figure)
	var empty := await snapshot()
	restore_meshes(walker)
	restore_meshes(blocker)
	var coat := actor_response(normal,front,actor,empty,without_walker)
	print("%s: tested coat pixels %d, response to actor %.3f" % [label,int(coat.x),coat.y])
	check(coat.x > 50 and coat.y > .108,
		label + " should reveal the actual actor behind the obstruction")
	set_reveal(true)
	check_real_foreground(label,normal,front,actor)

func check_terrain_at_supply() -> void:
	const Relief := preload("res://scripts/valley/ValleyRelief.gd")
	var at: Vector2 = game.Layout.pixels_to_world(Vector2(377,815))
	var target := Vector3(at.x, Relief.height_at(at) + .44, at.y)
	game.walker.place_at(game.Layout.world_to_pixels(at + Vector2(.61,.66)))
	for tick in 16:
		await physics_frame
	game.focus = game.walker.position
	game.update_camera(1.)
	var view = game.occlusion_view
	var axes: Basis = game.camera.global_basis
	var offset: Vector3 = target - (game.walker.position + Vector3.UP * .96)
	var center := Vector2i(Vector2.ONE * (CROP_PIXELS * .5)
		+ Vector2(offset.dot(axes.x), -offset.dot(axes.y)) * PIXELS_PER_METRE)
	var ground := Rect2i(center + Vector2i(-26,16), Vector2i(52,34))
	set_reveal(true)
	var plain := await snapshot()
	view.fixture_point = target
	var highlighted := await snapshot()
	var ground_change := mean_color_change(plain,highlighted,ground)
	check(ground_change < .007, "A ground-level supply should leave the path intact")

	var terrain := game.get_node("RiverValleyTerrain") as Node3D
	# Keep this target outside the walker's own reveal window.
	var blocked_target := target - axes.x
	var blocked_center := center - Vector2i(int(PIXELS_PER_METRE),0)
	var supply := make_panel("SupplySilhouette",Vector2(.6,.6),blocked_target)
	supply.reparent(terrain)
	var ridge := make_panel("ForegroundTerrain",Vector2(1.6,1.6),blocked_target + axes.z * 2.)
	ridge.reparent(terrain)
	ridge.material_override = view.terrain_paints[0]
	view.fixture_point = Vector3.INF
	var blocked := await snapshot()
	view.fixture_point = blocked_target
	var revealed := await snapshot()
	var area := Rect2i(blocked_center - Vector2i(9,9),Vector2i(18,18))
	var blocker_change := mean_color_change(blocked,revealed,area)
	check(blocker_change > .025, "Foreground terrain should open across the supply's silhouette")
	print("Supply terrain: floor change %.4f, foreground change %.4f" % [ground_change,blocker_change])
	ridge.free()
	supply.free()
	view.fixture_point = Vector3.INF

# Two saturated foreground colours illuminate no other surface and cast no
# shadows. Their difference isolates leftover foreground pigment pixel by pixel,
# without confusing the real colour of moss or differences between render passes.
func check_pigment() -> void:
	var chest: Vector3 = game.walker.position + Vector3.UP*.96
	var towards_camera: Vector3 = game.camera.global_basis.z
	var probe := make_panel("BlockingSurface",Vector2(6.6,6.6),chest+towards_camera*8.0)
	var material: StandardMaterial3D = probe.material_override
	var warm := await snapshot(false)
	material.albedo_color = Color(.12,.34,.8)
	var cool := await snapshot(false)
	set_reveal(false)
	var opaque_cool := await snapshot(false)
	material.albedo_color = Color(.8,.12,.22)
	var opaque_warm := await snapshot(false)
	set_reveal(true)
	material.albedo_color = Color(.12,.34,.8)
	# Moving the same flat obstruction along the orthographic viewing ray
	# changes its world-space grain while keeping its screen bounds fixed.
	probe.position -= towards_camera*4.0
	var shifted_cool := await snapshot(false)
	material.albedo_color = Color(.8,.12,.22)
	var shifted_warm := await snapshot(false)
	probe.free()

	# At this radius both colours are fully opaque and the plate still fills
	# the screen crop. Measure the real pigment difference after tone mapping.
	var swing := Vector3.ZERO
	var outside_error := 0.
	var perimeter_count := 0
	var width := warm.get_width()
	for y in width:
		for x in width:
			var radius := pixel_radius(x,y,width)
			if radius > 2.75 and radius < 2.9:
				var ink := rgb(opaque_warm,x,y) - rgb(opaque_cool,x,y)
				swing += ink
				outside_error += (rgb(warm,x,y)-rgb(cool,x,y)-ink).length()
				perimeter_count += 1
	swing /= perimeter_count
	check(swing.length() > .4,"Foreground colour controls were too similar")
	check(outside_error/perimeter_count < .025,"The blocking surface faded outside the local opening")

	var core_sum := 0.
	var core_count := 0
	var clear_pores := 0
	var pigmented_points := 0
	var short_transitions := 0
	var rim := Vector3.ZERO
	var counts := Vector3i.ZERO
	var holes := 0
	var solids := 0
	var moved_marks := 0
	# The historic leaf envelope is measured on the ground under the sightline,
	# whereas the protected inner disk follows the actor in the camera plane.
	var axes: Basis = game.camera.global_basis
	var ground_center: Vector3 = chest - towards_camera*((chest.y-game.walker.position.y)/towards_camera.y)
	var ground_x := axes.x - towards_camera*(axes.x.y/towards_camera.y)
	var ground_y := axes.y - towards_camera*(axes.y.y/towards_camera.y)
	var metres_per_pixel := CROP_PIXELS/(PIXELS_PER_METRE*width)
	for y in range(2,width-2):
		for x in range(2,width-2):
			var radius := pixel_radius(x,y,width)
			var offset := Vector2(x+.5-width*.5,width*.5-y-.5)*metres_per_pixel
			var ground_point: Vector3 = ground_center + ground_x*offset.x + ground_y*offset.y
			var ground_range := ground_point.distance_to(game.walker.position)
			var response := pigment_response(warm,cool,x,y,swing)
			if radius <= 1.0:
				core_sum += response
				core_count += 1
				if response < .12:
					clear_pores += 1
				if response > .23:
					pigmented_points += 1
					if pigment_response(warm,cool,x+2,y,swing) < response-.14 or pigment_response(warm,cool,x,y+2,swing) < response-.14:
						short_transitions += 1
			elif radius < 1.42:
				continue
			elif ground_range > 1.4 and ground_range < 1.6:
				rim.x += response
				counts.x += 1
			elif ground_range > 1.85 and ground_range < 2.15:
				rim.y += response
				counts.y += 1
				if response < .15:
					holes += 1
				elif response > .85:
					solids += 1
				var shifted := pigment_response(shifted_warm,shifted_cool,x,y,swing)
				if absf(response-shifted) > .25:
					moved_marks += 1
			elif ground_range > 2.35 and ground_range < 2.6:
				rim.z += response
				counts.z += 1
	rim /= Vector3(counts)
	var marks := Vector3(holes,solids,moved_marks)/counts.y
	var mean_ink := core_sum/core_count
	var point_fraction := float(pigmented_points)/core_count
	var clear_fraction := float(clear_pores)/core_count
	var fine_fraction := float(short_transitions)/core_count
	print("Occluding surface: core ink %.3f, pigmented samples %.3f, open samples %.3f, nearby crossings %.3f; rim %s, marks %s" %
		[mean_ink,point_fraction,clear_fraction,fine_fraction,rim,marks])
	check(mean_ink > .035 and mean_ink < .57,"Occluding material should be visible in the open core as fine pigment")
	check(point_fraction > .055 and clear_fraction > .24 and fine_fraction > .035,
		"Inner opening must contain distinct, fine marks of blocking pigment and clear sightlines")
	check(rim.x < rim.y-.045 and rim.y < rim.z-.10 and rim.z > .76,
		"The blocking surface should recover progressively around the perimeter")
	check(marks.x > .035 and marks.y > .08,"The transition should have openings and intact foreground patches")
	check(marks.z > .06,"The clustered edge should follow the blocking surface")

# Independently render a near blocker, a separate prop beside its sightline,
# and the same prop in the revealed space behind the blocker. Colour changes
# on the prop isolate its visibility even against a similarly coloured floor.
func check_separate_props() -> void:
	game.walker.place_at(Vector2(401,502))
	for tick in 16:
		await physics_frame
	game.in_overview = false
	game.focus = game.walker.position
	game.update_camera(1.)
	set_reveal(true)
	await check_pigment()
	var axes: Basis = game.camera.global_basis
	var chest: Vector3 = game.walker.position + Vector3.UP*.96
	var blocker := make_panel("BlockingWall",Vector2(3.4,3.4),chest+axes.z*4.0)
	var side_center: Vector3 = chest + axes.x*.82
	var prop := make_panel("SeparateProp",Vector2(.28,.46),side_center+axes.z*5.5)
	# Only the central wall overlaps the body. The offset prop is closer than
	# the wall, inside the same 1 m screen disk, with clear space to the coat.
	blocker.hide()
	set_reveal(false)
	var opaque := await swatches(prop)
	set_reveal(true)
	var side_alone := await swatches(prop)
	blocker.show()
	var near_wall := await swatches(prop)
	prop.position = side_center+axes.z*2.0
	var behind_wall := await swatches(prop)
	blocker.hide()
	# A surface just behind the actual walker can still stand above the floor.
	var rear := make_panel("BehindWalker",Vector2(2.4,.42),chest-axes.z*.50)
	prop.hide()
	set_reveal(false)
	var back_opaque := await swatches(rear)
	set_reveal(true)
	var back_visible := await swatches(rear)
	var region := Rect2i(120,91,4,9)
	var floor_test_region := Rect2i(116,93,11,6)
	var alone := swatch_visibility(side_alone,opaque,region)
	var beside := swatch_visibility(near_wall,opaque,region)
	var behind := swatch_visibility(behind_wall,opaque,region)
	var rear_visible := swatch_visibility(back_visible,back_opaque,floor_test_region)
	print("Separate scenery colour retained: alone %.3f, beside blocker %.3f, behind blocker %.3f, behind walker %.3f" %
		[alone,beside,behind,rear_visible])
	check(alone > .93,"A nearby prop opened even though the actor had a clear sightline")
	check(beside > .93,"A separate nearer prop disappeared when a neighbouring wall blocked the actor")
	check(behind > .52,"The opening removed intervening scenery behind the blocking wall")
	check(rear_visible > .93,"An object behind the walker opened along with the ground")
	rear.free()
	prop.free()
	blocker.free()
	await check_batch_instances(chest+axes.z*4.)

# Tree cells and repeated masonry carry many pieces in a shared MultiMesh.
# Only instance zero crosses the coat; instance one is in the same screen disk.
func check_batch_instances(center: Vector3) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(.50,.78)
	var copies := MultiMesh.new()
	copies.transform_format = MultiMesh.TRANSFORM_3D
	copies.mesh = quad
	copies.instance_count = 2
	copies.set_instance_transform(0,Transform3D.IDENTITY)
	copies.set_instance_transform(1,Transform3D(Basis.IDENTITY,Vector3(.82,0.,0.)))
	var batch := MultiMeshInstance3D.new()
	batch.name = "TwoPropInstances"
	batch.multimesh = copies
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.get_node("ValleyLandmarks").add_child(batch)
	batch.global_transform = Transform3D(game.camera.global_basis,center)
	set_reveal(false)
	var opaque := await swatches(batch)
	set_reveal(true)
	var visible := await swatches(batch)
	var blocked_ink := swatch_visibility(visible,opaque,Rect2i(91,89,10,13))
	var side_ink := swatch_visibility(visible,opaque,Rect2i(119,91,7,10))
	print("Batched meshes: blocking instance %.3f, adjacent instance %.3f" % [blocked_ink,side_ink])
	check(blocked_ink > .015 and blocked_ink < .62,"The blocking instance should show foreground dots")
	check(side_ink > .93,"A neighbouring instance sharing the blocker's MultiMesh was cut")
	batch.free()

func make_panel(label: String,extent: Vector2,center: Vector3) -> MeshInstance3D:
	var panel := MeshInstance3D.new()
	panel.name = label
	var quad := QuadMesh.new()
	quad.size = extent
	panel.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(.8,.12,.22)
	panel.material_override = material
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.get_node("ValleyLandmarks").add_child(panel)
	panel.global_transform = Transform3D(game.camera.global_basis,center)
	return panel

func check_fade() -> void:
	var chest: Vector3 = game.walker.position + Vector3.UP*.96
	var axes: Basis = game.camera.global_basis
	var panel := make_panel("FadeProbe",Vector2(2.8,2.8),chest+axes.z*4.)
	set_reveal(false)
	var opaque := await snapshot()
	set_reveal(true)
	var area := Rect2i(77,77,38,38)
	var distances := PackedFloat32Array()
	for i in 15:
		await process_frame
		distances.append(mean_color_change(opaque,await capture_crop(),area))
	var full := distances[-1]
	var peak_step := 0.
	var intermediate := 0
	for i in range(1,distances.size()):
		peak_step = maxf(peak_step,absf(distances[i]-distances[i-1]))
		if distances[i] > full*.12 and distances[i] < full*.88:
			intermediate += 1
	print("Entry fade: %.3f total change, %.3f peak frame step, %d intermediate frames" % [full,peak_step,intermediate])
	check(full > .09 and intermediate >= 4 and peak_step < full*.33,
		"An occluder should reveal progressively over multiple drawn frames")
	# Move the sampled sightline off the panel for a few frames, as happens
	# at a gap in leaf cards. A sustained exit should still release it.
	var feet: Vector3 = game.walker.position
	var off_edge := feet-axes.x*1.78
	var view = game.occlusion_view
	var stable := true
	for i in 4:
		view.follow(game.camera,off_edge,true,1./60.)
		await process_frame
		stable = stable and not view.transitioning and not view.selections[view.current].is_empty()
	check(stable,"Briefly missing a blocker should keep its reveal steady")
	for i in 4:
		view.follow(game.camera,feet,true,1./60.)
		await process_frame
	var exit_frames := 0
	for i in 28:
		view.follow(game.camera,off_edge,true,1./60.)
		await process_frame
		if view.transitioning:
			exit_frames += 1
	print("Exit fade: %d transition frames; brief dropout held: %s" % [exit_frames,stable])
	check(exit_frames >= 6 and view.selections[view.current].is_empty(),
		"A sustained exit should close gradually and release the blocked view")
	view.follow(game.camera,feet,true,1./60.)
	panel.free()

func swatches(panel: GeometryInstance3D) -> Array[Image]:
	var material: StandardMaterial3D = panel.material_override
	material.albedo_color = Color(.8,.12,.22)
	var warm := await snapshot()
	material.albedo_color = Color(.12,.34,.8)
	var cool := await snapshot()
	return [warm,cool]

func swatch_visibility(pair: Array[Image],opaque: Array[Image],rect: Rect2i) -> float:
	var measured := 0.
	var calibration := 0.
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var full := rgb(opaque[0],x,y)-rgb(opaque[1],x,y)
			measured += (rgb(pair[0],x,y)-rgb(pair[1],x,y)).dot(full)
			calibration += full.length_squared()
	check(calibration/rect.get_area() > .16,"The unobstructed reference prop was missing")
	return measured/maxf(.001,calibration)

# The coat must remain readable while some of the real stone, leaf or wood
# pigment remains in the opening. The calibrated probe above measures dot size.
func check_real_foreground(label: String,normal: Image,front: Image,actor: Image) -> void:
	var samples := 0
	var transmitting := 0
	var sum := 0.
	for y in range(CROP_PIXELS/3,2*CROP_PIXELS/3):
		for x in range(CROP_PIXELS/3,2*CROP_PIXELS/3):
			if pixel_radius(x,y,CROP_PIXELS) > .95:
				continue
			var rear := rgb(actor,x,y)
			var full := rgb(front,x,y)-rear
			if full.length() < .22:
				continue
			var pigment := (rgb(normal,x,y)-rear).dot(full)/full.length_squared()
			samples += 1
			sum += clampf(pigment,0.,1.)
			if pigment < .5:
				transmitting += 1
	var ink := sum/maxi(1,samples)
	print("%s: actual samples %d, mean blocking pigment %.3f, clear %.3f" %
		[label,samples,ink,float(transmitting)/maxi(1,samples)])
	check(samples > 50 and ink > .05 and ink < .66 and transmitting > samples*.46,
		label + " should retain foreground ink while revealing the actual walker")

# Lighting the ground differently without moving the walker exposes a bright
# cutout that would otherwise pass the foreground-colour comparison.
func check_forest_shade() -> void:
	reveal_enabled = true
	game.walker.place_at(Vector2(413,631))
	for tick in 16:
		await physics_frame
	game.in_overview = false
	game.focus = game.walker.position
	game.update_camera(1.)
	var shaded := await snapshot()
	# Turn off the actual grove's shadows without changing the camera's
	# visibility mask or assuming that the reveal uses a second shadow mesh.
	var sun: DirectionalLight3D = game.get_node("Daylight").find_children("*","DirectionalLight3D",true,false)[0]
	var cast_shadows := sun.shadow_enabled
	sun.shadow_enabled = false
	var sunny := await snapshot()
	sun.shadow_enabled = cast_shadows
	set_reveal(false)
	var crowns := shadows_only(game.get_node("ValleyLandmarks/ValleyEcology"),true)
	var bare_shaded := await snapshot()
	sun.shadow_enabled = false
	var bare_sunny := await snapshot()
	sun.shadow_enabled = cast_shadows
	restore_meshes(crowns)
	var reference_gain := 0.
	var light_gain := 0.
	var count := 0
	for y in range(CROP_PIXELS/3,2*CROP_PIXELS/3):
		for x in range(CROP_PIXELS/3,2*CROP_PIXELS/3):
			if pixel_radius(x,y,CROP_PIXELS) <= .97:
				light_gain += (rgb(sunny,x,y)-rgb(shaded,x,y)).dot(Vector3(.21,.72,.07))
				reference_gain += (rgb(bare_sunny,x,y)-rgb(bare_shaded,x,y)).dot(Vector3(.21,.72,.07))
				count += 1
	light_gain /= count
	reference_gain /= count
	print("Dense grove: lifting the shadow changes the dotted view by %.3f; actual shaded footing %.3f" %
		[light_gain,reference_gain])
	# Foreground dots keep their own lighting; the clear portions should follow
	# the genuine change of illumination on the path beneath those same leaves.
	check(reference_gain > .035 and light_gain > reference_gain*.5 and light_gain < reference_gain*1.7,
		"The revealed footing should respond to the shadow that actually falls there")

func pixel_radius(x: int,y: int,width: int) -> float:
	var offset := Vector2(x+.5,y+.5) - Vector2.ONE*(width*.5)
	return offset.length()*CROP_PIXELS/(PIXELS_PER_METRE*width)

func pigment_response(a: Image,b: Image,x: int,y: int,swing: Vector3) -> float:
	return (rgb(a,x,y)-rgb(b,x,y)).dot(swing)/maxf(.001,swing.length_squared())

# Shadows-only plates keep the genuine light and shadow at the walker's feet.
func shadows_only(node: Node,trees_only := false) -> Dictionary:
	var original := {}
	for mesh: GeometryInstance3D in node.find_children("*","GeometryInstance3D",true,false):
		# Preserve low understory as a valid visible footing in the bare reference.
		if trees_only and not String(mesh.name).get_slice("_",0) in ["Foliage","Branch","Trunk","DistantWoodlandCanopies"]:
			continue
		if mesh.is_visible_in_tree():
			original[mesh] = mesh.cast_shadow
			if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				mesh.hide()
			else:
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	return original

func restore_meshes(original: Dictionary) -> void:
	for mesh: GeometryInstance3D in original:
		mesh.cast_shadow = original[mesh]
		mesh.show()

# Removing the real walker must change the revealed coat pixels; a static
# image behind a cutout would pass the foreground colour test on its own.
func actor_response(normal: Image, front: Image, actor: Image, empty: Image, without_walker: Image) -> Vector2:
	var pixels := 0
	var response := 0.
	for y in range(BODY.position.y,BODY.end.y):
		for x in range(BODY.position.x,BODY.end.x):
			var raw := rgb(actor,x,y)
			if raw.distance_to(rgb(empty,x,y)) < .12:
				continue
			var span := rgb(front,x,y) - raw
			if span.length() < .15:
				continue
			response += rgb(normal,x,y).distance_to(rgb(without_walker,x,y))
			pixels += 1
	return Vector2(pixels,response/maxi(1,pixels))

func rgb(image: Image, x: int, y: int) -> Vector3:
	var c := image.get_pixel(x,y)
	return Vector3(c.r,c.g,c.b)

func mean_color_change(a: Image, b: Image, rect: Rect2i) -> float:
	var total := 0.
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			total += (rgb(a,x,y)-rgb(b,x,y)).abs().dot(Vector3.ONE)/3.
	return total/rect.get_area()

func set_reveal(enabled: bool) -> void:
	reveal_enabled = enabled
	game.occlusion_view.follow(game.camera,game.walker.position,enabled,1./60.)

func snapshot(normalize := true) -> Image:
	# Let a newly replaced blocker finish its crossfade before taking swatches.
	for frame in 27:
		game.occlusion_view.follow(game.camera,game.walker.position,reveal_enabled,1./60.)
		await process_frame
	return await capture_crop(normalize)

func capture_crop(normalize := true) -> Image:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var center: Vector3 = game.walker.position + Vector3.UP*.96
	var screen: Vector2 = game.camera.unproject_position(center)
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var along: Vector2 = game.camera.unproject_position(center+game.camera.global_basis.x)
	var half := maxi(8,roundi((along-screen).length()*scale.x*CROP_PIXELS/(2.*PIXELS_PER_METRE)))
	var crop := image.get_region(Rect2i(Vector2i(screen*scale)-Vector2i(half,half),Vector2i(half,half)*2))
	if normalize:
		crop.resize(CROP_PIXELS,CROP_PIXELS,Image.INTERPOLATE_NEAREST)
	return crop

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
