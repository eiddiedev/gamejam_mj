extends Node

const Groundwork := preload("res://scenes/valley/ValleyGroundwork.tscn")
const MAX_ART_REQUESTS := 4
const VALLEY := "res://scenes/valley/ValleyVigil.tscn"
# Resolve the largest branches before their parent scripts, one per frame.
const SCRIPT_BRANCHES := [
	"res://scripts/valley/watcher/WatcherPose.gd",
	"res://scripts/valley/look/VigilCombatArtVFX.gd",
	"res://scripts/valley/SurveyWatcher.gd",
	"res://scripts/valley/ValleyClimbing.gd",
	"res://scripts/valley/ValleyWalker.gd",
	"res://scripts/valley/ValleyTrailGuide.gd",
	"res://scripts/valley/ValleyCamps.gd",
	"res://scripts/valley/ValleyOcclusion.gd",
	"res://scripts/valley/look/GiantRelics.gd",
	"res://scripts/valley/look/ValleyLivingWorld.gd",
	"res://scripts/valley/ValleyWalk.gd",
	"res://scripts/entities/Combat.gd",
	"res://scripts/valley/ValleyVigilField.gd",
	"res://scripts/valley/look/VigilWorks.gd",
	"res://scripts/valley/ValleyVigilLook.gd",
	"res://scripts/valley/VigilFieldGuide.gd",
	"res://scripts/valley/ValleyVigilHUD.gd",
	"res://scripts/valley/VigilTraining.gd",
	"res://scripts/valley/ValleyDiscoveries.gd",
	"res://scripts/valley/VigilCheckpoint.gd",
	"res://scripts/valley/look/VigilGhostCompanion.gd",
	"res://scripts/valley/VigilGhostPortrait.gd",
	"res://scripts/valley/ValleyVigil.gd",
]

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
	var graphical := DisplayServer.get_name() != "headless"
	if graphical:
		# Enable Forward+ attachments before the art workers register world surfaces.
		warmup = preload("res://scripts/valley/VigilPipelineWarmup.gd").new()
		warmup.world_3d = World3D.new()
		warmup.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(warmup)
		await warmup.begin_renderer_setup()
	if not await _cache_art():
		_load_failed()
		return
	# The campaign's nested preloads can wait on the main thread. Keep script
	# loading here so startup and shutdown never have to join a waiting loader.
	for path: String in SCRIPT_BRANCHES:
		var script := ResourceLoader.load(path) as Script
		if not script or not script.can_instantiate():
			_load_failed()
			return
		startup_resources.append(script)
		await get_tree().process_frame
	if warmup:
		await warmup.finish_renderer_setup()
	var scene := ResourceLoader.load(VALLEY, "PackedScene") as PackedScene
	if not scene or not scene.can_instantiate():
		_load_failed()
		return
	var valley := scene.instantiate()
	if not valley or not valley.has_signal(&"startup_prepared"):
		if valley:
			valley.free()
		_load_failed()
		return
	world = valley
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
		"res://assets/maps/valley/valley_vigil_atlas.webp",
		"res://assets/maps/valley/giants/RelicContacts.tres",
		"res://scripts/valley/look/field/riverbank_surveys.glb",
		"res://scripts/valley/ruins/vigil_effigy.glb",
		"res://assets/ui/river_bestiary.webp",
		"res://assets/ui/river_boss_bestiary.webp",
		"res://assets/ui/river_relic_plates.webp",
		"res://assets/ui/forge/floodgate_ironstone.webp",
		"res://assets/cinematics/vigil_opening.ogv",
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
	var chronicle_dir := "res://assets/cinematics/chronicle"
	for file in ResourceLoader.list_directory(chronicle_dir):
		if file.get_extension() == "webp":
			paths.append(chronicle_dir.path_join(file))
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
	if warmup:
		await warmup.prepare(world)
		warmup.queue_free()
		warmup = null
		# The atlas draws the entire valley. Let the smaller warmup draws
		# prepare the renderer before submitting that first full-world view.
		await world.capture_map()
		if world.foreground:
			get_viewport().disable_3d = false
			await RenderingServer.frame_post_draw
			await get_tree().process_frame
	staging.process_mode = Node.PROCESS_MODE_INHERIT
	world.begin_watch()
	startup_resources.clear()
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
