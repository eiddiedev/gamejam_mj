extends Node

const VALLEY := "res://scenes/valley/ValleyVigil.tscn"

@onready var staging: Node = $Staging
@onready var loading: CanvasLayer = $Loading
@onready var coin: VideoStreamPlayer = $Loading/Black/Frame/Coin
@onready var retry: Button = $Loading/Black/Retry
var world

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
	# ResourceLoader.load_threaded_request can deadlock on Godot 4.x across macOS and Windows
	# when ValleyVigil.gd resolves nested preloads (.glb/.tscn), leaving the coin looping forever.
	# The coin has already drawn; load the scene directly, then stage the campaign across frames.
	_stage_valley(load(VALLEY) as PackedScene)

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
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	loading.hide()
	coin.stop()
	loading.queue_free()

func _load_failed() -> void:
	retry.show()
