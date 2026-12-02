extends Node

const VALLEY := "res://scenes/valley/ValleyVigil.tscn"

@onready var staging: Node = $Staging
@onready var loading: CanvasLayer = $Loading
@onready var coin: VideoStreamPlayer = $Loading/Black/Frame/Coin
@onready var retry: Button = $Loading/Black/Retry
var world
var reading := false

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
	# On macOS the threaded valley load can stall while the coin keeps looping.
	# The coin has already drawn. Read the scene here, then stage the campaign across frames.
	if OS.get_name() == "macOS":
		_stage_valley(load(VALLEY) as PackedScene)
		return
	if ResourceLoader.load_threaded_request(VALLEY, "PackedScene") != OK:
		_load_failed()
		return
	reading = true
	set_process(true)

func _process(_delta: float) -> void:
	if not reading:
		return
	match ResourceLoader.load_threaded_get_status(VALLEY):
		ResourceLoader.THREAD_LOAD_LOADED:
			reading = false
			_stage_valley(ResourceLoader.load_threaded_get(VALLEY) as PackedScene)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_load_failed()

func _stage_valley(scene: PackedScene) -> void:
	if scene == null:
		_load_failed()
		return
	world = scene.instantiate()
	world.startup_loading = true
	world.startup_prepared.connect(_reveal_valley, CONNECT_ONE_SHOT)
	staging.add_child(world)

func _reveal_valley() -> void:
	staging.process_mode = Node.PROCESS_MODE_INHERIT
	world.begin_watch()
	set_process(false)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	loading.hide()
	coin.stop()
	loading.queue_free()

func _load_failed() -> void:
	reading = false
	retry.show()
