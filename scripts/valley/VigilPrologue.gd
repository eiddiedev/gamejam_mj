extends ColorRect

signal finished

enum Phase { OPENING, TITLE, CLOSED }

const ART := "res://assets/cinematics/chronicle/"
const EDIT := preload("res://assets/cinematics/chronicle/sequence.json")
const COPY := preload("res://assets/cinematics/chronicle/copy.json")
const PLACEMENTS := preload("res://assets/cinematics/chronicle/placements.json")
const ORDER := ["coinout","south","flood","king","gate","road","c1","c2","fallen","c3","c4","title"]
const PICTURE := preload("res://assets/cinematics/vigil_opening.ogv")
# On the last line of the oath, the ink lifts first. The paper lingers into the title shot.
const DISSOLVE_LEAD := 18.0
const DISSOLVE_TAIL := 26.0
const SKIP_HOLD_SECONDS := 1.2
const SKIP_HINT_SECONDS := 3.0
const HINT_FADE_IN := 0.22
const HINT_FADE_OUT := 0.45

var phase := Phase.OPENING
var skippable := true
var persistent_skip_hint := false
var player := VideoStreamPlayer.new()
var content := Control.new()
var title_plate := Control.new()
var layers := {}
var paper := TextureRect.new()
var prompt: TextureRect
var skip_hint := Label.new()
var skip_progress := ColorRect.new()
var hint_time_left := 0.0
var hint_visibility := 0.0
var held_enter: Key = KEY_NONE
var hold_time := 0.0
var last_enter_tap_ms := -10000
var world
var wash := ColorRect.new()
var warming := false
var has_live_frame := false
var master_frame := 0.0
var cut := ""
var cuts: Dictionary = EDIT.data.cuts
var fps: float = EDIT.data.fps
var prompt_frame: float = EDIT.data.prompt_frame

func open(field, allow_skip := true) -> void:
	skippable = allow_skip
	persistent_skip_hint = skippable and DisplayServer.get_name() != "headless"
	world = field.stage
	color = Color.BLACK
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grade := ShaderMaterial.new()
	grade.shader = preload("res://scripts/valley/look/vigil_title_wash.gdshader")
	wash.material = grade
	_fill(self, wash)
	wash.hide()

	var frame := AspectRatioContainer.new()
	frame.ratio = 1.6
	_fill(self, frame)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(content)
	player.expand = true
	_fill(content, player)
	_full_image(paper, preload("res://assets/cinematics/chronicle/paper.webp"))
	_fill(content, title_plate)
	for key: String in PLACEMENTS.data:
		var image := TextureRect.new()
		image.texture = load(ART + key + ".webp")
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var parent := title_plate if key in ["gold-face","gold-scatter","title-zh","start"] else content
		parent.add_child(image)
		var box: Array = PLACEMENTS.data[key]
		image.anchor_left = box[0] / 1920.
		image.anchor_top = box[1] / 1200.
		image.anchor_right = box[2] / 1920.
		image.anchor_bottom = box[3] / 1200.
		image.hide()
		layers[key] = image
		if key.ends_with("-en") or (key.begins_with("c") and key.ends_with("-zh")):
			var ink := ShaderMaterial.new()
			ink.shader = preload("res://scripts/valley/look/vigil_oath_ink.gdshader")
			ink.set_shader_parameter("timing", load(ART + key + "-timing.webp"))
			image.material = ink
	# The bloom lies behind the gilded face and has a black matte.
	var bloom: TextureRect = layers["gold-scatter"]
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	bloom.material = add
	title_plate.move_child(bloom, 0)
	prompt = layers["start"]
	_setup_skip_hint()
	get_window().focus_exited.connect(_cancel_hold)

	player.stream = PICTURE
	player.finished.connect(_picture_finished)
	master_frame = cuts.coinout
	_draw_frame(master_frame)
	player.play()

func _fill(parent: Control, item: Control) -> void:
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
	item.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _full_image(item: TextureRect, texture: Texture2D) -> void:
	item.texture = texture
	item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fill(content, item)

func _setup_skip_hint() -> void:
	add_child(skip_hint)
	skip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skip_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	skip_hint.offset_left = -210.
	skip_hint.offset_right = 210.
	skip_hint.offset_top = -38.
	skip_hint.offset_bottom = -8.
	skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skip_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	skip_hint.text = "长按 Enter 跳过" if skippable else "首次观看开场动画 · 下次启动可随时跳过"
	skip_hint.add_theme_font_override("font", preload("res://heading.tres"))
	skip_hint.add_theme_font_size_override("font_size", 17)
	skip_hint.add_theme_color_override("font_color", Color("#e8cfa0"))
	skip_hint.add_theme_color_override("font_outline_color", Color("#171310dd"))
	skip_hint.add_theme_constant_override("outline_size", 3)
	if persistent_skip_hint:
		skip_hint.show()
		skip_hint.modulate.a = 0.82
		hint_visibility = 0.82
	else:
		skip_hint.hide()
		skip_hint.modulate.a = 0.0
	skip_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skip_progress.color = Color("#dcb575")
	skip_hint.add_child(skip_progress)
	skip_progress.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	skip_progress.offset_top = -2.

func _cancel_hold() -> void:
	held_enter = KEY_NONE
	hold_time = 0.
	skip_progress.hide()

func _process(delta: float) -> void:
	if phase != Phase.OPENING:
		return
	if held_enter != KEY_NONE:
		hold_time += delta
		if hold_time >= SKIP_HOLD_SECONDS:
			_cancel_hold()
			player.stop()
			_picture_finished()
			return
		var half_width := 70. * hold_time / SKIP_HOLD_SECONDS
		skip_progress.offset_left = -half_width
		skip_progress.offset_right = half_width
		skip_progress.show()
	if persistent_skip_hint:
		var target_alpha := 1.0 if held_enter != KEY_NONE or hint_time_left > 0.0 else 0.78
		if held_enter == KEY_NONE and hint_time_left > 0.0:
			hint_time_left = maxf(0.0, hint_time_left - delta)
		hint_visibility = move_toward(hint_visibility, target_alpha, delta / HINT_FADE_IN)
		skip_hint.modulate.a = hint_visibility
		skip_hint.show()
	elif hint_time_left > 0.:
		if held_enter == KEY_NONE:
			hint_time_left = maxf(0., hint_time_left - delta)
		hint_visibility = minf(move_toward(hint_visibility, 1., delta / HINT_FADE_IN), hint_time_left / HINT_FADE_OUT)
		skip_hint.modulate.a = smoothstep(0., 1., hint_visibility)
		skip_hint.visible = hint_time_left > 0.
	if player.is_playing():
		master_frame = maxf(master_frame, cuts.coinout + player.stream_position * fps)
	_draw_frame(master_frame)

func _draw_frame(at: float) -> void:
	var index := ORDER.size() - 1
	while index > 0 and at < float(cuts[ORDER[index]]):
		index -= 1
	var current: String = ORDER[index]
	var age := at - float(cuts[current])
	if cut != current:
		cut = current
		player.visible = not COPY.data.cards.has(cut) and cut != "title"
		paper.visible = COPY.data.cards.has(cut) or cut == "title"
		title_plate.visible = cut == "title"
		for item: TextureRect in layers.values():
			item.hide()
	if COPY.data.cards.has(cut):
		var end: float = cuts[ORDER[index + 1]]
		var exit_opacity := 1.0 - smoothstep(end - 9., end - 1., at)
		if cut == "c4":
			exit_opacity = 1.0 - smoothstep(end - DISSOLVE_LEAD, end - 2., at)
		paper.modulate.a = smoothstep(0., 12., age) if cut == "c1" else 1.
		for suffix in ["-en","-zh"]:
			var key: String = cut + suffix
			layers[key].material.set_shader_parameter("card_frame",age)
			_opacity(key, exit_opacity)
	for cue: Dictionary in COPY.data.captions:
		var start: float = cue.in_frame
		var end: float = cue.out_frame
		_opacity(String(cue.file).get_basename(), smoothstep(start,start+2.5,at) * (1.-smoothstep(end-2.5,end,at)))
	if at >= cuts.title - 2. * fps and not warming:
		_prepare_live_view()
	if at >= cuts.title - DISSOLVE_LEAD and has_live_frame:
		color.a = 0.
		wash.show()
		var reveal := smoothstep(cuts.title - DISSOLVE_LEAD, cuts.title + DISSOLVE_TAIL, at)
		paper.modulate.a = 1.0 - reveal
		paper.visible = reveal < 1.0
	if cut == "title" and has_live_frame:
		var ink := 0.0
		if at >= EDIT.data.title_ink_onset_frame:
			ink = .032 + .968 * smoothstep(EDIT.data.title_ink_onset_frame, EDIT.data.title_readable_frame, at)
		_opacity("gold-face", ink)
		_opacity("gold-scatter", ink * ink)
		_opacity("title-zh", ink)
		if at >= prompt_frame:
			_opacity("start", .6 + .4 * smoothstep(prompt_frame, prompt_frame + 7., at))
			phase = Phase.TITLE
			_cancel_hold()
			skip_hint.hide()
			if world and world.campaign and world.campaign.guide:
				world.campaign.guide.mark_machine_prologue_seen()
			prompt.create_tween().tween_property(prompt, "modulate:a", 1., 7./fps)
			set_process(false)

func _opacity(key: String, opacity: float) -> void:
	var item: TextureRect = layers[key]
	item.visible = opacity > 0.
	if item.visible:
		item.modulate.a = opacity

func _picture_finished() -> void:
	if phase == Phase.OPENING:
		master_frame = EDIT.data.end
		_draw_frame(master_frame)

func _prepare_live_view() -> void:
	warming = true
	world.render_prologue_preview()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	has_live_frame = true
	if phase == Phase.OPENING and master_frame >= cuts.title:
		_draw_frame(master_frame)

func release_view(blend: bool) -> void:
	var canvas := get_parent() as CanvasLayer
	set_process(false)
	set_process_input(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not blend or not wash.visible:
		canvas.hide()
		canvas.queue_free()
		return
	# Gameplay and its HUD resume on the click. Only the visual wash lingers beneath the HUD.
	canvas.layer = world.hud.layer - 1
	var fade := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	fade.tween_property(content, "modulate:a", 0.0, 0.24)
	fade.tween_property(wash, "modulate:a", 0.0, 0.85)
	fade.chain().tween_callback(canvas.queue_free)

func finish() -> void:
	if phase == Phase.CLOSED:
		return
	phase = Phase.CLOSED
	_cancel_hold()
	skip_hint.hide()
	player.stop()
	finished.emit()

func _key_code(event: InputEventKey) -> Key:
	return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or phase == Phase.CLOSED:
		return
	var code := KEY_NONE
	if event is InputEventKey:
		code = _key_code(event)
		if event.echo:
			return
		if not event.pressed:
			if held_enter != KEY_NONE and code == held_enter:
				var was_quick := hold_time < 0.35
				_cancel_hold()
				if was_quick and phase == Phase.OPENING:
					var now := Time.get_ticks_msec()
					if now - last_enter_tap_ms <= 1600:
						last_enter_tap_ms = -10000
						player.stop()
						_picture_finished()
					else:
						last_enter_tap_ms = now
			return
	elif event is InputEventMouseButton:
		if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
			return
	elif event is InputEventScreenTouch or event is InputEventJoypadButton:
		if not event.pressed:
			return
	else:
		return
	get_viewport().set_input_as_handled()
	if phase == Phase.TITLE:
		if event is InputEventKey and code == KEY_ESCAPE:
			finish()
			return
		if event is InputEventKey and code not in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			return
		finish()
		return
	if not skippable:
		hint_time_left = SKIP_HINT_SECONDS
		skip_hint.show()
		return
	if event is InputEventKey and code == KEY_ESCAPE:
		if world.campaign.guide.replay:
			finish()
		else:
			_cancel_hold()
			player.stop()
			_picture_finished()
		return
	hint_time_left = SKIP_HINT_SECONDS
	skip_hint.show()
	world.campaign.current.play_cue("skip_hint")
	if event is InputEventKey and code in [KEY_ENTER, KEY_KP_ENTER] and held_enter == KEY_NONE:
		held_enter = code
