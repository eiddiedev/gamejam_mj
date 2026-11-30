extends SceneTree
## Check a new water bake against the real ground, bridge and stepping stones.
## godot --headless --fixed-fps 60 --path . --script res://tests/valley_water_smoke.gd
const Water = preload("res://scripts/valley/ValleyWater.gd")
const Crossings = preload("res://scripts/valley/ValleyCrossings.gd")
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const Ground = preload("res://scenes/valley/groundwork/RiverTerrain.scn")

var problems := PackedStringArray()


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		problems.append(message)


func run() -> void:
	var bridge := Crossings.new()
	root.add_child(bridge)
	root.add_child(Ground.instantiate())
	var water := Water.new()
	root.add_child(water)
	water.bind_to(bridge)
	await physics_frame
	await physics_frame
	var space := bridge.get_world_3d().direct_space_state
	for sample in [
		[Vector2(750,543), 0., 0.],           # Main river east bank.
		[Vector2(701,543), 2.2, 2.5],         # Main channel bed.
		[Vector2(1295,655), 0., 0.],          # Dry east shore of the oxbow.
		[Vector2(1245,655), .30, .39],        # Walkable shelving west shore.
		[Vector2(1262,656), 1.5, 1.9],        # Unwadeable centre of the oxbow.
		[Vector2(701,584), 0., 0.],           # Wooden bridge deck above deep water.
		[Vector2(650,801), 0., 0.],           # A stepping stone above the surface.
		[Vector2(1082,381), 0., 0.],          # High arch.
		[Vector2(487,917), 0., 0.]            # Dry ferry jetty.
	]:
		var xz := Layout.pixels_to_world(sample[0])
		var start := Vector3(xz.x, 40., xz.y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start-Vector3.UP*52., 1))
		check(not hit.is_empty(), "Missing support at %s" % sample[0])
		if not hit.is_empty():
			var depth := Water.depth_at(hit.position)
			check(depth >= sample[1] and depth <= sample[2], "Unexpected water depth %.3fm at %s" % [depth,sample[0]])

	# Check that entire triangles have the same surveyed surface on both CPU
	# and GPU, including clipped shore triangles and the channel confluence.
	var river := bridge.get_node("River") as MeshInstance3D
	var arrays := river.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var depths: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var checked := 0
	for i in range(0, indices.size()-2, 3*43):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var position := (verts[a]+verts[b]+verts[c])/3.
		var xz := Vector2(position.x,position.z)
		var signed_depth := (depths[a].x+depths[b].x+depths[c].x)/3.
		var level := Water.surface_at(xz)
		if signed_depth > .003:
			check(absf(level-position.y) < .002, "Rendered water at %s has a different datum or footprint." % xz)
			check(level > Relief.height_at(xz), "Water footprint extends under opaque ground at %s." % xz)
		elif signed_depth < -.003:
			check(level == -INF, "Dry shore triangle reported wet at %s." % xz)
		checked += 1

	var shallow := Layout.pixels_to_world(Vector2(1245,655))
	var feet := Vector3(shallow.x,Relief.height_at(shallow),shallow.y)
	var floor_depth := Water.depth_at(feet)
	check(Water.speed_scale(floor_depth) < .90, "Mid-calf water must slow the walker.")
	check(Water.speed_scale(0.) == 1., "A dry support must preserve the player's pace.")
	water.update_contact(feet,Vector2(.04,0.),1./60.)
	check(water._ripples[0].w > 0., "Entering shallow water produces a foot ring.")
	for step in 24:
		feet.x += .035
		water.update_contact(feet,Vector2(.035,0.),1./60.)
	check(water._ripples[1].w > 0., "A second planted foot displaces a separate patch of water.")
	water._process(1.8)
	check(not water.is_processing(), "A settled wake should stop updating material uniforms.")
	water.reset_contact()
	var deck := Layout.pixels_to_world(Vector2(701,584))
	water.update_contact(Vector3(deck.x,3.85,deck.y),Vector2(.05,0.),1./60.)
	check(not water.is_processing(), "Crossing a dry bridge cannot emit ripples below.")
	if not problems.is_empty():
		for problem in problems:
			push_error(problem)
		quit(1)
		return
	print("PASS: surveyed bank, ford, deck and jetty depths, %d mesh/physics comparisons, alternating foot rings and dry bridge." % checked)
	quit()
