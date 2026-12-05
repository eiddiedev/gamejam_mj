extends Panel

const Atlas := preload("res://scripts/ui/AtlasUI.gd")
const CHARACTERS_PER_SECOND := 29.0
const MARGIN := 14.0
const TAIL_GAP := 12.0

var speaker: Node3D
var camera: Camera3D
var head_height: float
var caption: Label
var line: Label
var advance: Button
var reveal_progress := 0.0
var tail_x := 0.0
var below_speaker := false
var tick: Callable

func begin(view: Camera3D, anchor: Node3D, height: float, title: String, body: String,
		play_tick: Callable, accepted: Callable) -> void:
	camera = view
	speaker = anchor
	head_height = height
	tick = play_tick
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", Atlas.box(Color("#211c17f5"), Atlas.EDGE))
	caption = Atlas.label(self, title, Rect2(MARGIN, 9, 320, 23), 17, Atlas.GOLD, true)
	line = Atlas.label(self, body, Rect2(MARGIN, 36, 320, 24), 17)
	line.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	line.visible_characters = 0
	advance = Atlas.button(self, "E 快进", Rect2(0, 0, 92, 26), accepted, false, 13)
	advance.focus_mode = Control.FOCUS_NONE
	_layout()

func reveal_all() -> bool:
	if line.visible_characters >= line.get_total_character_count():
		return false
	line.visible_characters = line.get_total_character_count()
	advance.text = "E 继续"
	return true

func _process(delta: float) -> void:
	_layout()
	var total := line.get_total_character_count()
	if line.visible_characters >= total:
		return
	var previous := line.visible_characters
	reveal_progress += delta * CHARACTERS_PER_SECOND
	line.visible_characters = mini(floori(reveal_progress), total)
	# Space the clicks for natural cadence, and leave punctuation quiet.
	for i in range(previous, line.visible_characters):
		if i % 3 == 0 and not line.text[i] in " \n\t，。！？、；：…「」":
			tick.call()
			break
	if line.visible_characters == total:
		advance.text = "E 继续"

func _layout() -> void:
	if not is_instance_valid(speaker) or not is_instance_valid(camera):
		hide()
		return
	var anchor := speaker.global_position + Vector3.UP * head_height
	visible = not camera.is_position_behind(anchor)
	if not visible:
		return
	var viewport := get_viewport_rect().size
	var width := minf(386, viewport.x - MARGIN * 2.0)
	caption.size.x = width - MARGIN * 2.0
	line.size.x = caption.size.x
	var footer_y := line.position.y + line.get_minimum_size().y + 5.0
	size = Vector2(width, footer_y + 32.0)
	advance.position = Vector2(width - MARGIN - advance.size.x, footer_y)
	var head := camera.unproject_position(anchor)
	var x := clampf(head.x - width * 0.5, MARGIN, viewport.x - width - MARGIN)
	below_speaker = head.y - size.y - TAIL_GAP < MARGIN
	var y := head.y + TAIL_GAP if below_speaker else head.y - size.y - TAIL_GAP
	position = Vector2(x, clampf(y, MARGIN, maxf(MARGIN, viewport.y - size.y - MARGIN)))
	tail_x = clampf(head.x - x, MARGIN, width - MARGIN)
	queue_redraw()

func _draw() -> void:
	var edge_y := 1.0 if below_speaker else size.y - 1.0
	var tip_y := edge_y + (-TAIL_GAP if below_speaker else TAIL_GAP)
	var tail := PackedVector2Array([Vector2(tail_x - 7.0, edge_y), Vector2(tail_x, tip_y),
		Vector2(tail_x + 7.0, edge_y)])
	draw_colored_polygon(tail, Color("#211c17"))
	draw_polyline(tail, Atlas.EDGE, 1.0, true)
