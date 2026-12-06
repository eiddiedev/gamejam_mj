extends Node

const DAY := preload("res://audio/valley/field_day.ogg")
const NIGHT := preload("res://audio/valley/field_night.ogg")
const TRANSITION_BEATS := 2.0
const DAY_GAIN := .30
const NIGHT_GAIN := .36

var player := AudioStreamPlayer.new()
var arrangements := AudioStreamSynchronized.new()
var blend := 0.
var presence := 0.

func _ready() -> void:
	arrangements.stream_count = 2
	arrangements.set_sync_stream(0, DAY)
	arrangements.set_sync_stream(1, NIGHT)
	player.bus = &"Music"
	player.stream = arrangements
	player.volume_linear = 0.
	add_child(player)

func mix_field(delta: float, in_battle: bool, audible: bool, ducked: bool) -> void:
	var starting := not player.playing
	if starting and not audible:
		return
	var previous_blend := blend
	if starting:
		blend = float(in_battle)
	var seconds := TRANSITION_BEATS * 60. / DAY.bpm
	blend = move_toward(blend, float(in_battle), delta / seconds)
	if starting or blend != previous_blend:
		var angle := blend * PI * .5
		arrangements.set_sync_stream_volume(0, linear_to_db(DAY_GAIN * cos(angle)) if blend < 1. else -100.)
		arrangements.set_sync_stream_volume(1, linear_to_db(NIGHT_GAIN * sin(angle)) if blend > 0. else -100.)
	var target := (.52 if ducked else 1.) if audible else 0.
	if presence != target:
		presence = move_toward(presence, target, delta / (1.5 if audible else .65))
		player.volume_linear = presence
	if starting: player.play()
	elif not audible and presence == 0.: player.stop()
