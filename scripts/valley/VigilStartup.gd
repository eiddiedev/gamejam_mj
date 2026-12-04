extends Node

const Groundwork := preload("res://scenes/valley/ValleyGroundwork.tscn")
const MAX_ART_REQUESTS := 4
const VALLEY := "res://scenes/valley/ValleyVigil.tscn"

@onready var staging: Node = $Staging
@onready var loading: CanvasLayer = $Loading
@onready var coin: VideoStreamPlayer = $Loading/Black/Frame/Coin
@onready var retry: Button = $Loading/Black/Retry
var world
var warmup: SubViewport
# Keep leaf resources resident until their scene, scripts and runtime instances own them.
var startup_resources: Array[Resource] = []

func _ready() -> void:
	coin.loop = true
	retry.pressed.connect(_load_valley)
	coin.play()
	# Present the coin before asking the engine to resolve the campaign dependencies.
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	_load_valley.call_deferred()

func _load_valley() -> void:
	retry.hide()
	# Workers handle native art only. Never request the campaign or its scripts on
	# a worker: their nested GDScript preloads can deadlock across loader threads.
	if not await _cache_art():
		_load_failed()
		return
	if DisplayServer.get_name() != "headless":
		warmup = preload("res://scripts/valley/VigilPipelineWarmup.gd").new()
		warmup.world_3d = World3D.new()
		warmup.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(warmup)
		await warmup.begin_renderer_setup()
	var scripts_ready := true
	for branch in ["res://scripts/valley/ValleyWalker.gd", "res://scripts/valley/ValleyWalk.gd",
			"res://scripts/valley/ValleyVigilField.gd",
			"res://scripts/valley/look/VigilWorks.gd", "res://scripts/valley/ValleyVigil.gd"]:
		var script := ResourceLoader.load(branch) as Script
		if not script or not script.can_instantiate():
			scripts_ready = false
			break
		startup_resources.append(script)
		await get_tree().process_frame
	if warmup:
		await warmup.finish_renderer_setup()
	var scene := load(VALLEY) as PackedScene if scripts_ready else null
	if scene == null:
		_load_failed()
		return
	world = scene.instantiate()
	world.startup_loading = true
	world.startup_prepared.connect(_reveal_valley, CONNECT_ONE_SHOT)
	staging.add_child(world)

func _cache_art() -> bool:
	# These includes are shared by several baked shaders. Resolve them once on
	# the main thread before those shaders are opened by concurrent native loads.
	startup_resources.append(load("res://scripts/valley/look/trail_surface.gdshaderinc"))
	startup_resources.append(load("res://scripts/valley/look/field/crown_wash.gdshaderinc"))
	var paths: Array[String] = [
		"res://scripts/valley/watcher/lantern_guard.glb",
		"res://scripts/valley/watcher/field_watcher.glb",
		"res://scripts/valley/watcher/directional_strides.res",
		"res://scripts/valley/watcher/lantern_strides.res",
		"res://scripts/valley/watcher/watcher_actions.tres",
		"res://assets/maps/valley/RiverValleyField.tres",
		"res://assets/maps/valley/giants/RelicContacts.tres",
		"res://scripts/valley/look/field/riverbank_surveys.glb",
		"res://scripts/valley/ruins/vigil_effigy.glb",
	]
	if ResourceLoader.exists("res://assets/props/watch_lantern.glb"):
		paths.append("res://assets/props/watch_lantern.glb")
	# The seven placeholders reference the script-free output of bake_stage.gd.
	var layout := Groundwork.get_state()
	for i in layout.get_node_count():
		var baked := layout.get_node_instance_placeholder(i)
		if not baked.is_empty():
			paths.append(baked)
	for dir: String in ["res://assets/props/fallen_king",
			"res://assets/maps/valley/giants", "res://assets/maps/valley/living", "res://assets/maps/valley/vigil"]:
		for file in ResourceLoader.list_directory(dir):
			if file.get_extension() == "glb":
				paths.append(dir.path_join(file))
	# The headless dummy renderer cannot allocate materials concurrently. Keep
	# its resources on the main thread, yielding between reads just as during staging.
	if DisplayServer.get_name() == "headless":
		for path in paths:
			var asset := ResourceLoader.load(path)
			if not asset:
				return false
			startup_resources.append(asset)
			await get_tree().process_frame
		return true
	var active: Array[String] = []
	var cursor := 0
	var loaded := true
	while cursor < paths.size() or not active.is_empty():
		while active.size() < MAX_ART_REQUESTS and cursor < paths.size():
			var path := paths[cursor]
			cursor += 1
			if ResourceLoader.load_threaded_request(path) == OK:
				active.append(path)
			else:
				loaded = false
		for i in range(active.size()-1,-1,-1):
			var path := active[i]
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			var asset := ResourceLoader.load_threaded_get(path)
			if asset:
				startup_resources.append(asset)
			else:
				loaded = false
			active.remove_at(i)
		if not active.is_empty() or cursor < paths.size():
			await get_tree().process_frame
	return loaded

func _reveal_valley() -> void:
	startup_resources.clear()
	if warmup:
		await warmup.prepare(world)
		warmup.queue_free()
		warmup = null
		if world.foreground:
			get_viewport().disable_3d = false
			await RenderingServer.frame_post_draw
	staging.process_mode = Node.PROCESS_MODE_INHERIT
	world.begin_watch()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	loading.hide()
	coin.stop()
	loading.queue_free()

func _load_failed() -> void:
	startup_resources.clear()
	if warmup:
		warmup.queue_free()
		warmup = null
	retry.show()
	retry.grab_focus()
