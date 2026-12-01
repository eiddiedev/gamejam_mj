extends ColorRect

signal finished

enum Phase { OPENING, TITLE, CLOSED }

const OPENING_MOVIE := "res://assets/cinematics/vigil_opening.ogv"
const TITLE_PLATE := "res://assets/cinematics/vigil_title.webp"
const COIN_PLATE := "res://assets/cinematics/vigil_coin_handoff.webp"
# The exported opening stream starts immediately after the loading coin on the master.
const MASTER_FPS := 24.0
const LOADING_FRAMES := 80
const TITLE_MASTER_FRAME := 1674
const PROMPT_ON_TITLE_FRAME := 92
const START_PROMPT_SECONDS := (TITLE_MASTER_FRAME + PROMPT_ON_TITLE_FRAME - LOADING_FRAMES) / MASTER_FPS

var phase := Phase.OPENING
var player := VideoStreamPlayer.new()
var title_plate := TextureRect.new()
var handoff := TextureRect.new()

func open(_field) -> void:
	color = Color.BLACK
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var frame := AspectRatioContainer.new()
	frame.ratio = 1.6
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	title_plate.texture = load(TITLE_PLATE)
	title_plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_plate.hide()
	frame.add_child(title_plate)

	player.expand = true
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(player)
	# Keep the last face of the coin on screen until the movie has decoded its first frames.
	handoff.texture = load(COIN_PLATE)
	handoff.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	handoff.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	handoff.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(handoff)
	player.finished.connect(_movie_finished)
	player.stream = load(OPENING_MOVIE)
	if player.stream:
		player.play()
	else:
		_show_title()

func _process(_delta: float) -> void:
	if phase == Phase.OPENING and player.stream_position >= 1.0 / 24.0:
		handoff.hide()
		set_process(false)

func _movie_finished() -> void:
	if phase == Phase.OPENING:
		_show_title()

func _show_title() -> void:
	phase = Phase.TITLE
	set_process(false)
	handoff.hide()
	player.stop()
	player.hide()
	title_plate.show()

func _start_at_title() -> void:
	if phase == Phase.TITLE or (phase == Phase.OPENING and player.stream_position >= START_PROMPT_SECONDS):
		finish()

func finish() -> void:
	if phase == Phase.CLOSED:
		return
	phase = Phase.CLOSED
	player.stop()
	finished.emit()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or phase == Phase.CLOSED:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			finish()
			return
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			get_viewport().set_input_as_handled()
			_start_at_title()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_start_at_title()
	elif event is InputEventScreenTouch and event.pressed:
		get_viewport().set_input_as_handled()
		_start_at_title()
