extends Node

const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")

var voices: Array[AudioStreamPlayer] = []
var takes: Dictionary[StringName, Array] = {}
var last_take: Dictionary[StringName, int] = {}
@onready var run := get_node("/root/RunState")
var next_voice := 0
var random := RandomNumberGenerator.new()

func _ready() -> void:
	for i in 3:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)

func surface_at(body: CharacterBody3D, depth: float) -> StringName:
	if depth > .009:
		return &"water"
	var feet := body.global_position
	var query := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * .18, feet + Vector3.DOWN * .42,
			body.collision_mask, [body.get_rid()])
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var floor_body: CollisionObject3D = hit.collider
		var owner_node := floor_body.shape_owner_get_owner(floor_body.shape_find_owner(hit.shape))
		if owner_node.has_meta(&"footing"):
			return owner_node.get_meta(&"footing")
		if floor_body.is_in_group(&"war_drum_surface"):
			return &"wood"
		if floor_body.name in [&"MasonryFootings", &"BrokenSettleFootings", &"RuinsCollision"]:
			return &"stone"
	var xz := Vector2(feet.x, feet.z)
	var mask := Relief.surface_weights_at(xz)
	if mask.b > .45: return &"snow"
	if Relief.shore_rock_at(xz).y > .64: return &"stone"
	if mask.r > .45: return &"sand"
	if Roads.verge_distance(xz) < 0.: return &"earth"
	return &"grass"

func _play_surface(surface: StringName, volume_db: float, pitch_scale: float) -> void:
	if run.sfx_volume <= .001: return
	if not takes.has(surface):
		var clips: Array[AudioStream] = []
		for i in range(1, 4):
			clips.append(load("res://audio/valley/%s_%d.wav" % [surface, i]))
		takes[surface] = clips
	var index := (int(last_take.get(surface, -1)) + random.randi_range(1, 2)) % 3
	last_take[surface] = index
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	voice.stream = takes[surface][index]
	voice.volume_db = volume_db + run.sfx_gain_db()
	voice.pitch_scale = pitch_scale
	voice.play()

func play_contact(body: CharacterBody3D, depth: float, speed: float) -> void:
	if run.sfx_volume <= .001: return
	var surface := surface_at(body, depth)
	_play_surface(surface, lerpf(-22., -17., clampf(speed / 6.7, 0., 1.)), random.randf_range(.985, 1.015))

func play_swim(speed: float, entering := false) -> void:
	var vol := lerpf(-24.5, -18.0, clampf(speed / 3.5, 0.0, 1.0)) + (2.0 if entering else 0.0)
	var pitch := random.randf_range(0.88, 0.96) if entering else random.randf_range(0.95, 1.04)
	_play_surface(&"swim", vol, pitch)
