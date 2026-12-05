extends SceneTree

## Run with a native renderer and --script tests/valley_item_sightlines.gd -- --fresh-start.
## Headless Godot does not expose the shipped MultiMesh instance transforms.
const STAGE_PATH := "res://scenes/valley/ValleyVigil.tscn"
const Salvage := preload("res://scripts/valley/ValleyWildSalvage.gd")
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
var world
var targets: Array[Dictionary] = []
var trees: Dictionary = {}
var blocked_work_positions := 0

func _initialize() -> void:
	root.unfocusable = true
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Use a native renderer to audit planted tree instances.")
		quit(1)
		return
	var profile := OS.get_cache_dir().path_join("sightline-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	world = load(STAGE_PATH).instantiate()
	root.add_child(world)
	if not world.startup_ready: await world.startup_prepared
	collect_targets()
	collect_trees()
	var incomplete: bool = world.campaign.works.size() != world.campaign.Sites.CAMPS.size() or targets.is_empty() or trees.is_empty()
	if incomplete: push_error("Incomplete campaign tree and interaction survey")
	var conflicts := 0
	for key: String in trees:
		var blocked := blocked_targets(trees[key])
		if not blocked.is_empty():
			print("TREE ", key, " blocks ", blocked)
			conflicts += 1
	print("%d camps, %d target positions, %d trees, %d obstructing trees" % [world.campaign.works.size(), targets.size(), trees.size(), conflicts])
	trees.clear()
	world.campaign.audio.stop_all()
	world.free()
	await create_timer(.35).timeout
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	print("Terrain-obscured work positions: ", blocked_work_positions)
	quit(1 if conflicts or incomplete or blocked_work_positions else 0)

func target(label: String, point: Vector3, radius: float, height: float) -> void:
	var location := Vector2(point.x, point.z)
	var eye: Vector3 = world.field_view_direction(location)
	var side := Vector3(eye.z,0.,-eye.x).normalized()
	var rays := PackedVector3Array()
	var rows := ceili(height / .27)
	var columns := ceili(2. * radius / .24)
	for row in rows+1:
		for column in columns+1:
			var x := lerpf(-radius,radius,float(column)/columns)
			var y := lerpf(.06,height,float(row)/rows)
			rays.append(point + Vector3.UP*y + side*x)
	var center := rays[0].lerp(rays[-1], .5)
	targets.append({"label":label, "center":center, "extent":center.distance_to(rays[0]),
		"rays":rays, "ray":eye*world.FOLLOW_DISTANCE})

func collect_targets() -> void:
	# 废渡口西侧临水战场的玩家与敌人视线。
	for x in range(435, 462, 4):
		for y in range(896, 914, 4):
			var at := Layout.pixels_to_world(Vector2(x, y))
			target("废渡口西岸 %s" % Vector2i(x, y), Vector3(at.x, Relief.height_at(at), at.y), .5, 1.8)
	for works in world.campaign.works:
		var field = works.field
		target(field.manifest.id,field.floor_at(Vector2.ZERO),.8,1.8)
		for i in works.sites.size():
			var site: Dictionary = works.sites[i]
			var spec: Array = field.manifest.sites[i]
			var at: Node3D = site.anchor
			target(field.manifest.id + "/" + spec[0], at.global_position, .65, maxf(1.3,spec[7]+.8))
			check_work_approaches(field, i)
			if site.ring:
				for end: float in [-.46,.46]:
					target(field.manifest.id + "/" + spec[0], at.to_global(Vector3(site.rail_span*end,0,0)), .18, 1.35)
		for item in works.caches:
			target(item.name, item.node.global_position, .32, .46)
		for cluster in works.crystal_meshes: target("rift crystal",cluster.global_position,.4,.75)
		if works.lever: target("bridge winch",works.lever.global_position,.6,1.1)
	var discoveries = world.campaign.discoveries
	for i in discoveries.PLACES.size():
		target(discoveries.PLACES[i][0], discoveries.signs[i].global_position-Vector3.UP*1.8, .5, 1.5)
	target("deserter", discoveries.deserter.global_position, .4, 1.7)
	for index: int in world.campaign.Sites.SIDE_CLUES:
		target(world.campaign.Sites.SIDE_CLUES[index][2], world.campaign.side_clue_target(index), .4, .8)
	# The sites above include the current roll. Survey every possible roll,
	# including sites shared between loose road loot and camp finds.
	for group: Array in Salvage.LANDMARKS:
		for pixel: Vector2 in group.slice(1):
			var at := Layout.pixels_to_world(pixel)
			target("salvage %s"%pixel, Vector3(at.x,Relief.height_at(at)-.06,at.y),.32,.46)
	for item in world.giant_relics.pois:
		target(item.id,item.position,.65,1.)
	for jar in world.giant_relics.cracked_jars:
		target(jar.id,jar.position-Vector3.UP*.8,.8,1.7)
	for quest in world.living_world.npcs:
		target(quest.id,quest.node.global_position,.4,1.7)
		for sub in quest.subs: target(quest.id,sub.node.global_position,.35,.6)
	for animal in world.living_world.creatures:
		if animal.kind == "stag" and animal.roam_half != Vector2.ZERO:
			# Include room for the player to approach on either side.
			var extent: Vector2 = animal.roam_half + Vector2.ONE
			for x in range(-ceili(extent.x), ceili(extent.x) + 1):
				for z in range(-ceili(extent.y), ceili(extent.y) + 1):
					var at: Vector2 = animal.spawn_xz + Vector2(x, z).clamp(-extent, extent)
					target("%s %s" % [animal.title, at], Vector3(at.x, Relief.height_at(at), at.y), .7, 2.45)
		if animal.extra_node: target(animal.id,animal.extra_node.global_position,.4,1.)
	for action in world.living_world.actions:
		target(action.id, action.visual.global_position,.5,.9)

# Sightlines from chest height at the worksite and eight positions within hammer reach.
func check_work_approaches(field, index: int) -> void:
	for sample in 9:
		var offset := Vector2.ZERO if sample == 8 else Vector2.from_angle(sample * TAU / 8.) * 1.95
		var pos: Vector3 = field.floor_at(field.slot_points[index] + offset * field.UNITS, .9)
		var eye: Vector3 = world.field_view_direction(Vector2(pos.x, pos.z))
		for step in range(1, ceili(world.FOLLOW_DISTANCE * 2.)):
			var front := pos + eye * (.5 * step)
			if Relief.height_at(Vector2(front.x, front.z)) > front.y:
				blocked_work_positions += 1
				push_error("Terrain in front of %s/%s, work offset %s" % [field.manifest.id, field.manifest.sites[index][0], offset])
				break

func collect_trees() -> void:
	for batch: MultiMeshInstance3D in world.find_children("*","MultiMeshInstance3D",true,false):
		var prefix := str(batch.name).get_slice("_",0)
		if prefix not in ["Foliage","Trunk","Branch","GroveTrunk","GroveBranches","GroveLeaves"]:
			continue
		for i in batch.multimesh.instance_count:
			var xf := batch.global_transform * batch.multimesh.get_instance_transform(i)
			var key := "%s %s" % ["Grove" if prefix.begins_with("Grove") else "Woodland",Layout.world_to_pixels(Vector2(xf.origin.x,xf.origin.z)).round()]
			tree_piece(key,batch.multimesh.mesh,xf,batch.material_override)
	for works in world.campaign.works:
		for tree in works.find_children("Roadside tree*","Node3D",false,false):
			for geom: MeshInstance3D in tree.find_children("*","MeshInstance3D",true,false):
				tree_piece("%s %s"%[works.field.manifest.id,tree.name],geom.mesh,geom.global_transform,geom.get_active_material(0))
	var oak: Node = world.find_child("TripoAncientOak",true,false)
	if oak:
		for geom: MeshInstance3D in oak.find_children("*","MeshInstance3D",true,false):
			tree_piece("Keep ancient oak",geom.mesh,geom.global_transform,geom.material_override)

func tree_piece(key: String, mesh: Mesh, xf: Transform3D, material: Material) -> void:
	var mask: Texture2D
	var threshold := .38
	if material is ShaderMaterial and material.shader == world.occlusion_view.picker.SPRAYS:
		mask = material.get_shader_parameter("leaf_map")
		threshold = material.get_shader_parameter("cut")
	elif material is BaseMaterial3D and material.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		mask = material.albedo_texture
		threshold = material.alpha_scissor_threshold
	if not trees.has(key): trees[key] = []
	trees[key].append({"mesh":mesh,"box":xf*mesh.get_aabb(),"inv":xf.affine_inverse(),"mask":mask,"cut":threshold})

func blocked_targets(pieces: Array) -> Array[String]:
	var blocked: Array[String] = []
	for entry in targets:
		if intersects_tree(entry, pieces) and entry.label not in blocked:
			blocked.append(entry.label)
	return blocked

func intersects_tree(entry: Dictionary, pieces: Array) -> bool:
	var ray: Vector3 = entry.ray
	for part: Dictionary in pieces:
		var bounds: AABB = part.box
		if not bounds.grow(entry.extent).intersects_segment(entry.center, entry.center + ray):
			continue
		for end: Vector3 in entry.rays:
			var start := end + ray
			if bounds.intersects_segment(start,end) and world.occlusion_view.picker._hits_mesh(
					part.mesh, part.inv * start, part.inv * end, part.mask, part.cut):
				return true
	return false
