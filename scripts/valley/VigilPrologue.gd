extends ColorRect

signal finished
const Atlas := preload("res://scripts/campaign/AtlasUI.gd")
const VERSES := [
	"守夜人换岗，要等北墙回一盏灯。",
	"父亲守西路的那些年，我夜夜都看得见那点火。",
	"今夜，我等到灯油见底。北边还是黑的。",
	"西路这盏灯，由我来守。\n天亮以后，我带火往北走。"
]
const CUES := ["iron", "weather", "fuel", "burn"]
var page := 0
var age := 0.
var ending := false
var verse: Label
var plate := TextureRect.new()
var battle

func open(field) -> void:
	battle = field
	color = Color.BLACK
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plate.texture = preload("res://assets/ui/west_watch.webp")
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plate.modulate.a = 0.
	verse = Atlas.label(self, "", Rect2(), 34, Color("#f3e7cf"), true)
	verse.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	verse.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	verse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	verse.offset_left = 40
	verse.offset_right = -40
	verse.add_theme_constant_override("line_spacing", 12)
	var hint := Atlas.label(self, "点击继续     ·     Esc 跳过", Rect2(0,0,320,38), 15, Color("#b2a087"))
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_KEEP_SIZE)
	hint.offset_top -= 22
	hint.offset_bottom -= 22
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_outline_color",Color("#15100d"))
	hint.add_theme_constant_override("outline_size",4)
	show_page()

func show_page() -> void:
	age = 0.
	verse.text = VERSES[page]
	verse.modulate.a = 0.
	if page == VERSES.size()-1:
		verse.offset_bottom = -size.y*.42
	battle.play_cue(CUES[page])

func next() -> void:
	if ending: return
	if page+1 < VERSES.size():
		page += 1
		show_page()
	else:
		ending = true
		var dissolve := create_tween()
		dissolve.tween_property(self,"modulate:a",0.,.85)
		dissolve.tween_callback(finish)

func finish() -> void:
	if not is_queued_for_deletion():
		finished.emit()

func _process(delta: float) -> void:
	if ending or not verse: return
	age += delta
	var hold := 7.2 if page == VERSES.size()-1 else 5.2
	verse.modulate.a = smoothstep(0.,.8,age) * (1.-smoothstep(hold-.7,hold,age))
	if page == VERSES.size()-1:
		plate.modulate.a = smoothstep(0.,2.,age)
	if age >= hold: next()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		next()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode in [KEY_ESCAPE,KEY_SPACE,KEY_ENTER]:
		get_viewport().set_input_as_handled()
		if event.keycode == KEY_ESCAPE: finish()
		else: next()
