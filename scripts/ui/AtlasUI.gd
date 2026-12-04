extends RefCounted

const HEADER = preload("res://heading.tres")
const DISPLAY = preload("res://display.tres")
const BODY = preload("res://typeface.tres")
const Folio := preload("res://scripts/ui/FolioSurface.gd")
const InkPlate = preload("res://scripts/ui/InkPlate.gd")
const GOLD := Color("#e4be82")
const CREAM := Color("#f0e6cd")
const MUTED := Color("#c2b499")
const EDGE := Color("#897352")
const PANEL := Color("#211a14")
const INK := Color("#1c150c")

static var grabber_cache: Dictionary = {}

static func fill(parent: Control, rect: Rect2, color: Color) -> ColorRect:
	var result := ColorRect.new()
	result.position = rect.position
	result.size = rect.size
	result.color = color
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(result)
	return result

static func panel(parent: Control, rect: Rect2, color: Color, border: Color = EDGE) -> Panel:
	var result := Panel.new()
	result.position = rect.position
	result.size = rect.size
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var folio := color == PANEL
	result.add_theme_stylebox_override("panel", box(Color(color,.70) if folio else color, border))
	parent.add_child(result)
	if folio: result.add_child(Folio.new())
	return result

static func label(parent: Control, text: String, rect: Rect2, points: int,
		color: Color = CREAM, heading := false, display := false) -> Label:
	var result := Label.new()
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_font_override("font", DISPLAY if display else (HEADER if heading else BODY))
	result.add_theme_font_size_override("font_size", points)
	result.add_theme_color_override("font_color", color)
	if heading or display:
		result.add_theme_color_override("font_shadow_color", Color("#060c0cd0"))
		result.add_theme_constant_override("shadow_offset_y", 2)
	result.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	result.position = rect.position
	if rect.size.x > 0.0:
		result.size = rect.size
	result.text = text
	parent.add_child(result)
	if rect.size.x > 0.0:
		result.size = rect.size
	return result

static func button(parent: Control, text: String, rect: Rect2, callback: Callable,
		primary := false, points := 17) -> Button:
	var result := Button.new()
	result.text = text
	result.position = rect.position
	result.size = rect.size
	result.clip_text = true
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dress(result, primary, points)
	result.pressed.connect(callback)
	parent.add_child(result)
	return result

## Applies the shared ink-plate look. Call after text and size are set.
static func dress(node: Button, primary: bool, points: int) -> void:
	node.add_theme_font_override("font", HEADER)
	node.add_theme_font_size_override("font_size", points)
	var ink := Color("#fff0ce") if primary else CREAM
	node.add_theme_color_override("font_color", ink)
	node.add_theme_color_override("font_hover_color", Color.WHITE)
	node.add_theme_color_override("font_pressed_color", ink)
	node.add_theme_color_override("font_hover_pressed_color", ink)
	node.add_theme_color_override("font_focus_color", ink)
	node.add_theme_color_override("font_disabled_color", Color("#68716a"))
	var marks := node.size.x >= 180.0 and node.text.length() * points <= node.size.x - 70.0
	var cut := 9.0 if node.size.y >= 34.0 else 5.0
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		node.add_theme_stylebox_override(state, plate(primary, state, cut, marks))

static func plate(primary: bool, state: String, cut := 9.0, marks := false) -> StyleBox:
	var style := InkPlate.new()
	style.chamfer = cut
	style.diamonds = marks
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	if primary:
		style.fill = Color("#795b31c9")
		style.accent = Color("#f7e2ae", 0.75)
	match state:
		"hover":
			style.fill = Color("#8c693cdd") if primary else Color("#423425")
			style.accent = Color("#fff1c9") if primary else Color("#d9b574")
		"pressed":
			style.fill = Color("#634927dd") if primary else Color("#30251b")
			style.accent = Color("#f2d79c", 0.8) if primary else Color("#d9b574")
			style.sink = 2.0
		"disabled":
			style.fill = Color("#1f2928")
			style.accent = Color("#3a4642")
			style.diamonds = false
		"focus":
			style.ring_only = true
			style.accent = Color("#f0d18d", 0.85)
	return style

static func style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#0b1312")
	track.border_color = Color("#4a5248")
	track.set_border_width_all(1)
	track.content_margin_top = 2.0
	track.content_margin_bottom = 2.0
	track.expand_margin_left = -6.0
	track.expand_margin_right = -6.0
	var filled := StyleBoxFlat.new()
	filled.bg_color = Color("#b98d50")
	filled.content_margin_top = 2.0
	filled.content_margin_bottom = 2.0
	filled.expand_margin_left = -6.0
	var lit := filled.duplicate() as StyleBoxFlat
	lit.bg_color = Color("#d9ad66")
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", filled)
	slider.add_theme_stylebox_override("grabber_area_highlight", lit)
	slider.add_theme_icon_override("grabber", grabber(Color("#e4be82")))
	slider.add_theme_icon_override("grabber_highlight", grabber(Color("#fff0ca")))

static func grabber(tint: Color) -> Texture2D:
	var key := tint.to_html()
	if grabber_cache.has(key):
		return grabber_cache[key]
	var image := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	for y in 18:
		for x in 18:
			var d := absf(x - 8.5) + absf(y - 8.5)
			var outer := clampf(7.6 - d, 0.0, 1.0)
			if outer <= 0.0:
				continue
			var core := clampf(5.6 - d, 0.0, 1.0)
			var color := Color("#070c0c").lerp(tint, core)
			color.a = outer
			image.set_pixel(x, y, color)
	var texture := ImageTexture.create_from_image(image)
	grabber_cache[key] = texture
	return texture

static func box(color: Color, edge: Color) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = color
	result.border_color = edge
	result.set_border_width_all(1)
	result.set_corner_radius_all(4)
	result.content_margin_left = 8
	result.content_margin_right = 8
	return result

static func volume_slider(panel: Control, caption: String, channel: String, initial: float, at: Vector2) -> HSlider:
	label(panel, caption, Rect2(at, Vector2(140,26)), 15, CREAM, true)
	var slider := HSlider.new()
	slider.position = at + Vector2(0,35)
	slider.size = Vector2(252,20)
	slider.accessibility_name = caption
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 5.0
	slider.value = roundf(initial * 100.0)
	style_slider(slider)
	panel.add_child(slider)
	var readout := label(panel, "%d%%" % roundi(slider.value), Rect2(at + Vector2(182,0),Vector2(70,26)), 15, GOLD)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(v: float):
		RunState.set_volume(channel, v / 100.0)
		readout.text = "%d%%" % roundi(v))
	return slider
