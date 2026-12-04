extends Node

const JOURNEY := preload("res://assets/cinematics/ending/homeward_walk.ogg")
const FINALE := preload("res://assets/cinematics/ending/homeward_ending.ogg")

var player: AudioStreamPlayer
var fade_in: Tween

func start_journey() -> void:
	if is_instance_valid(player) and player.stream == JOURNEY: return
	_play(JOURNEY, 0., .7)

func score_page(offset: float, skipped: bool) -> void:
	if offset == 0. or skipped:
		_play(FINALE, offset, .45)

func _play(stream: AudioStream, offset: float, fade_time: float) -> void:
	finish()
	player = AudioStreamPlayer.new()
	player.bus = &"Music"
	player.stream = stream
	player.volume_linear = 0.
	add_child(player)
	player.play(offset)
	fade_in = player.create_tween()
	fade_in.tween_property(player, "volume_linear", 1.0, fade_time)

func finish() -> void:
	if not is_instance_valid(player): return
	if fade_in: fade_in.kill()
	var fade_out := player.create_tween()
	fade_out.tween_property(player, "volume_linear", 0., .45)
	fade_out.tween_callback(player.queue_free)
	player = null
