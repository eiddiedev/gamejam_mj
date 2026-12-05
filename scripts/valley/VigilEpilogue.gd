extends CanvasLayer

signal page_started(music_offset: float, skipped: bool)
signal readings_finished
signal dismissed
signal saves_requested

const Atlas := preload("res://scripts/ui/AtlasUI.gd")
const ART := "res://assets/cinematics/ending/"
const BOXES := preload("res://assets/cinematics/ending/placements.json")
const OPENING_PAPER := preload("res://assets/cinematics/chronicle/paper.webp")
const INK := preload("res://scripts/valley/look/vigil_oath_ink.gdshader")
const SPEECH_ONSET := .55
const READ_AFTER := 1.05
const FADE := .38
const BLACK_HOLD := 2.0
const AFTERMATH_FADE := 0.9

var backdrop := ColorRect.new()
var paper := TextureRect.new()
var lettering := TextureRect.new()
var ink := ShaderMaterial.new()
var voice := AudioStreamPlayer.new()
var page_sound := AudioStreamPlayer.new()
var aftermath: Panel
var _resume_button: Button
var page := -1
var age := 0.
var music_offset := 0.
var page_end := INF
var spoke := false
var replay := false
var _ending_phase := 0
var _ending_timer := 0.0

func open(from_journal: bool) -> void:
	replay = from_journal
	backdrop.color = Color.BLACK
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := AspectRatioContainer.new()
	frame.ratio = 1.6
	backdrop.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	paper.texture = OPENING_PAPER
	frame.add_child(paper)
	paper.add_child(lettering)
	lettering.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ink.shader = INK
	lettering.material = ink
	add_child(voice)
	add_child(page_sound)
	voice.finished.connect(func(): page_end = age + READ_AFTER)
	backdrop.modulate.a = 0.
	# On arrival the light travels from the lantern to the stele before the paper appears.
	if replay:
		_turn_page()
	else:
		age = -2.7

func _turn_page(skipped := false) -> void:
	if voice.stream:
		music_offset += SPEECH_ONSET + voice.stream.get_length() + READ_AFTER
	page += 1
	age = 0.
	spoke = false
	var nameplate := ART + str(page + 1)
	lettering.texture = load(nameplate + ".webp")
	var box: Array = BOXES.data[page]
	lettering.anchor_left = box[0] / 1920.
	lettering.anchor_top = box[1] / 1200.
	lettering.anchor_right = box[2] / 1920.
	lettering.anchor_bottom = box[3] / 1200.
	ink.set_shader_parameter("timing", load(nameplate + "-timing.webp"))
	ink.set_shader_parameter("card_frame", 0.)
	lettering.modulate.a = 1.
	voice.stop()
	voice.stream = load(nameplate + ".ogg")
	page_sound.stream = load(ART + "page_%d.ogg" % (page + 1))
	page_sound.play()
	page_started.emit(music_offset, skipped)
	page_end = INF

func _process(delta: float) -> void:
	if _ending_phase == 1:
		_ending_timer += delta
		if _ending_timer >= BLACK_HOLD:
			_ending_phase = 2
			_ending_timer = 0.0
			if is_instance_valid(aftermath):
				aftermath.visible = true
				aftermath.modulate.a = 0.0
		return
	if _ending_phase == 2:
		_ending_timer += delta
		var alpha := smoothstep(0.0, 1.0, clampf(_ending_timer / AFTERMATH_FADE, 0.0, 1.0))
		if is_instance_valid(aftermath):
			aftermath.modulate.a = alpha
		if _ending_timer >= AFTERMATH_FADE:
			if is_instance_valid(aftermath):
				aftermath.modulate.a = 1.0
			_ending_phase = 3
			set_process(false)
			if is_instance_valid(_resume_button):
				_resume_button.grab_focus()
		return
	age += delta
	if page < 0:
		if age >= 0.: _turn_page()
		return
	backdrop.modulate.a = smoothstep(0., .7, age) if page == 0 else 1.
	if not spoke and age >= SPEECH_ONSET:
		spoke = true
		voice.play()
	ink.set_shader_parameter("card_frame", age * 24.)
	if page_end == INF: return
	var fade_alpha := 1. - smoothstep(page_end - FADE, page_end, age)
	lettering.modulate.a = fade_alpha
	if page + 1 >= BOXES.data.size():
		paper.modulate.a = fade_alpha
	if age >= page_end:
		_advance()

func _advance(skipped := false) -> void:
	if page + 1 < BOXES.data.size():
		_turn_page(skipped)
		return
	if is_instance_valid(aftermath):
		return
	readings_finished.emit()
	voice.stop()
	page_sound.stop()
	lettering.hide()
	paper.modulate.a = 0.0
	aftermath = Atlas.panel(backdrop, Rect2(0, 0, 630, 366), Atlas.PANEL)
	aftermath.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	Atlas.label(aftermath, "主线通关 · 巨人归乡", Rect2(44, 31, 542, 48), 32, Atlas.GOLD, true)
	Atlas.label(aftermath, "留在河谷（自由传送与困难挑战）", Rect2(44, 96, 542, 29), 20, Atlas.GOLD, true)
	Atlas.label(aftermath, "点开大地图双击已解锁区即可传送，自由寻访废渡口、旧烽火台、雪盆孤碑支线，或回各营火挑战困难夜。", Rect2(44, 133, 542, 54), 17)
	Atlas.label(aftermath, "归魂碑 · 重选流派", Rect2(44, 199, 542, 29), 20, Atlas.GOLD, true)
	Atlas.label(aftermath, "你的装备与通关进度已保留。白天回到这座碑前按 E，可取回八成能力点，重新选择装备。", Rect2(44, 236, 542, 57), 17)
	_resume_button = Atlas.button(aftermath, "返回巡夜记录" if replay else "继续探索", Rect2(44, 303, 230, 42), dismissed.emit, true)
	Atlas.button(aftermath, "前往营火存档", Rect2(299, 303, 230, 42), saves_requested.emit)
	aftermath.modulate.a = 0.0
	aftermath.visible = false
	_ending_phase = 1
	_ending_timer = 0.0

func _input(event: InputEvent) -> void:
	if not visible or _ending_phase == 3: return
	if _ending_phase == 1 or (_ending_phase == 2 and is_instance_valid(aftermath) and aftermath.modulate.a < 0.75):
		if replay and event is InputEventKey and event.pressed and (event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE):
			get_viewport().set_input_as_handled()
			dismissed.emit()
			return
		if event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	if _ending_phase == 2 or is_instance_valid(aftermath): return
	var advance := false
	if event is InputEventKey:
		var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		advance = event.pressed and not event.echo and key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
		if replay and event.pressed and key == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			dismissed.emit()
			return
	elif event is InputEventMouseButton:
		advance = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		advance = event.pressed
	elif event is InputEventJoypadButton:
		advance = event.pressed and event.button_index == JOY_BUTTON_A
	else:
		return
	get_viewport().set_input_as_handled()
	if not advance or page < 0 or age < .7: return
	_advance(true)
