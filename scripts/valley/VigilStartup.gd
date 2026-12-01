extends Node

const VALLEY := "res://scenes/valley/ValleyVigil.tscn"

@onready var staging: Node = $Staging
@onready var loading: CanvasLayer = $Loading
@onready var coin: VideoStreamPlayer = $Loading/Black/Frame/Coin
@onready var retry: Button = $Loading/Black/Retry
var world
var reading := false
var revolutions := 0

func _ready() -> void:
	coin.finished.connect(_revolution_finished)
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
			var scene := ResourceLoader.load_threaded_get(VALLEY) as PackedScene
			if scene == null:
				_load_failed()
				return
			world = scene.instantiate()
			world.startup_loading = true
			staging.add_child(world)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_load_failed()

func _revolution_finished() -> void:
	revolutions += 1
	if world != null and world.startup_ready:
		staging.process_mode = Node.PROCESS_MODE_INHERIT
		world.begin_watch()
		set_process(false)
		if world.prologue_open and DisplayServer.get_name() != "headless":
			# Keep the top loading canvas opaque until the new journal canvas has drawn.
			coin.hide()
			await RenderingServer.frame_post_draw
			await get_tree().process_frame
		loading.hide()
		loading.queue_free()
	else:
		coin.play()

func _load_failed() -> void:
	reading = false
	retry.show()
