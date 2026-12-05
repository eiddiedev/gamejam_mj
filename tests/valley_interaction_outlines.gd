extends SceneTree

const Mark := preload("res://scripts/valley/look/VigilMark.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)

func run() -> void:
	var profile := OS.get_cache_dir().path_join("interaction-outlines-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	check_mesh_root()
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready: await world.startup_prepared
	var living = world.living_world
	var campaign = world.campaign
	campaign.chapter = 7
	campaign._refresh_map_access()
	var decks := 0
	for act in living.actions:
		if act.kind != "platform": continue
		decks += 1
		check_platform(act, true)
		living._claim_action_reward(act, campaign)
		check_platform(act, false)
	var saved: Dictionary = living.snapshot()
	living.reset_all()
	for act in living.actions:
		if act.kind == "platform": check_platform(act, true)
	living.restore_snapshot(saved)
	for act in living.actions:
		if act.kind == "platform": check_platform(act, false)
	check(decks == 4, "All four climbable caches were checked")
	world.free()
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	print("Interaction outlines: %d platforms, %d failures" % [decks, failures])
	quit(int(failures > 0))

func check_platform(act: Dictionary, available: bool) -> void:
	var surfaces := Mark.prop_surfaces(act.node)
	check(not surfaces.is_empty() and act.visual.visible == available, "%s cache availability" % act.id)
	var stone_count := 0
	for mesh in surfaces:
		if mesh != act.visual and not act.visual.is_ancestor_of(mesh):
			stone_count += 1
			check(mesh.is_visible_in_tree(), "%s steps stay visible after opening" % act.id)
		check((mesh.material_overlay == Mark.white_rim) == available, "%s: %s rim" % [act.id, mesh.name])
	check(stone_count > 0, "%s includes the climbable stone mesh" % act.id)

func check_mesh_root() -> void:
	var prop := MeshInstance3D.new()
	prop.mesh = BoxMesh.new()
	var previous := StandardMaterial3D.new()
	prop.material_overlay = previous
	root.add_child(prop)
	var mark := Mark.mark_prop(prop, prop)
	check(prop.material_overlay == Mark.white_rim, "A standalone mesh gets the shared white outline")
	mark.hide()
	check(prop.material_overlay == previous, "Removing a mark restores the mesh overlay")
	prop.free()
