extends Control

signal zoom_changed
signal atlas_requested
signal help_requested

const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const TrailGuide = preload("res://scripts/valley/ValleyTrailGuide.gd")
const INK := Color("#26342c")
const BRASS := Color("#9d8b60")
const PAPER := Color("#f9e7b5")
const FIRE := Color("#f5b96a")
const DIAMETER := 288.0
const VIEW_METERS := 106.0
const NEAREST_METERS := 24.0
const FARTHEST_METERS := 240.0
const ZOOM_STEP := 1.22
const PAN_ZOOM_SCALE := 0.25
const FRAME := 9.0
const MID := Vector2.ONE * (DIAMETER * .5)
const RADIUS := DIAMETER*.5 - FRAME
var view_meters := VIEW_METERS
var pixels_per_meter := RADIUS * 2. / VIEW_METERS
const PLAYER_MARK := [Vector2(0,-10),Vector2(6,6),Vector2(0,3),Vector2(-6,6)]

var guide: TrailGuide
var steps := PackedVector2Array()
var campfires := PackedVector2Array()
var open_camps: Array[int] = []
var tracked_materials: Array[Dictionary] = []
var giant_pois: Array[Dictionary] = []
var living_pois: Array[Dictionary] = []
var boss_world := Vector2.INF
var boss_worlds: Array[Vector2] = []
var enemy_worlds: Array[Vector2] = []
var night_combat := false
var show_progress := false
var coordinates := Vector2.ZERO
var view_center := Vector2.ZERO
var heading := 0.
var player_arrow := Node2D.new()
var illustration := ShaderMaterial.new()
var font: Font
var last_route_revision := -1
var _filter_btn: Button
var _help_btn: Button
var _filter_popup: Panel
var _filter_box: VBoxContainer
var _filter_checks: Dictionary = {}
var _track_badge: Panel
var _track_badge_lbl: Label
var _tp_note: Label
var teleport_unlocked := false
var _rim: Node2D
var _reveal_glow := 0.0

func setup(navigation: TrailGuide, hearths: Node3D, hud_font: Font) -> void:
	name = "ValleyMinimap"
	guide = navigation
	font = hud_font
	for hearth: Node3D in hearths.get_children():
		campfires.append(Vector2(hearth.global_position.x,hearth.global_position.z))
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_right = -20.
	offset_left = offset_right - DIAMETER
	offset_top = 18.
	offset_bottom = offset_top + DIAMETER
	pivot_offset = Vector2(DIAMETER, 0.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "点击打开总图 · 滚轮/触控板调整范围"

	var map_face := ColorRect.new()
	map_face.position = Vector2.ONE*FRAME
	map_face.size = Vector2.ONE*(RADIUS*2.)
	map_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_face.show_behind_parent = true
	illustration.shader = preload("res://scripts/valley/look/valley_minimap.gdshader")
	illustration.set_shader_parameter("circular",true)
	illustration.set_shader_parameter("map_span",Vector2.ONE*(VIEW_METERS/Layout.METERS_PER_PIXEL)/Layout.MAP_SIZE)
	map_face.material = illustration
	add_child(map_face)
	player_arrow.position = MID
	player_arrow.rotation = PI - heading
	player_arrow.draw.connect(_draw_player)
	add_child(player_arrow)
	var rim := Node2D.new()
	_rim = rim
	rim.draw.connect(_draw_rim.bind(rim))
	add_child(rim)
	set_process(false)
	_build_minimap_controls()
	_tp_note = Label.new()
	_tp_note.text = "点开总图 · 查看河谷路线"
	_tp_note.add_theme_font_override("font", font)
	_tp_note.add_theme_font_size_override("font_size", 11)
	_tp_note.add_theme_color_override("font_color", Color("#e5d7b4cc"))
	_tp_note.add_theme_color_override("font_outline_color", Color("#121715e6"))
	_tp_note.add_theme_constant_override("outline_size", 3)
	_tp_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tp_note.position = Vector2(-12.0, DIAMETER + 1.0)
	_tp_note.size = Vector2(DIAMETER + 24.0, 18.0)
	_tp_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tp_note)
	get_viewport().size_changed.connect(_fit_to_hud)
	_fit_to_hud()
	if not guide.filters_changed.is_connected(_on_filters_changed):
		guide.filters_changed.connect(_on_filters_changed)

func _build_minimap_controls() -> void:
	# Compact icon-only filter button directly under the circular minimap (hover reveals Chinese tooltip)
	_filter_btn = Button.new()
	_filter_btn.text = ""
	_filter_btn.position = Vector2(DIAMETER - 30.0, DIAMETER + 21.0)
	_filter_btn.size = Vector2(28.0, 28.0)
	_filter_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_filter_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color("#121e1ce6")
	b_style.border_color = BRASS
	b_style.set_border_width_all(1)
	b_style.set_corner_radius_all(5)
	_filter_btn.add_theme_stylebox_override("normal", b_style)
	var b_hov := b_style.duplicate() as StyleBoxFlat
	b_hov.bg_color = Color("#203430f2")
	b_hov.border_color = FIRE
	_filter_btn.add_theme_stylebox_override("hover", b_hov)
	_filter_btn.add_theme_stylebox_override("pressed", b_hov)
	var f_icon := Control.new()
	f_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	f_icon.draw.connect(func():
		var col := FIRE if _filter_popup.visible else PAPER
		var pts := PackedVector2Array([Vector2(6, 7), Vector2(22, 7), Vector2(16, 14), Vector2(16, 21), Vector2(12, 19), Vector2(12, 14)])
		f_icon.draw_colored_polygon(pts, col)
		f_icon.draw_polyline(pts + PackedVector2Array([pts[0]]), Color("#121816"), 1.0, true))
	_filter_btn.add_child(f_icon)
	_filter_btn.pressed.connect(func():
		_filter_popup.visible = not _filter_popup.visible
		f_icon.queue_redraw()
		_show_mini_tip("收起图标筛选" if _filter_popup.visible else "图标筛选", _filter_btn))
	_filter_btn.mouse_entered.connect(func():
		_show_mini_tip("收起图标筛选" if _filter_popup.visible else "图标筛选", _filter_btn))
	_filter_btn.mouse_exited.connect(_hide_mini_tip)
	add_child(_filter_btn)

	# Compact icon-only anti-forget help button ('?') beside the filter icon
	_help_btn = Button.new()
	_help_btn.accessibility_name = "按键与教学速查"
	_help_btn.position = _filter_btn.position - Vector2(34.0, 0.0)
	_help_btn.size = Vector2(28.0, 28.0)
	_help_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_help_btn.add_theme_font_override("font", font)
	_help_btn.add_theme_font_size_override("font_size", 15)
	_help_btn.add_theme_color_override("font_color", FIRE)
	_help_btn.add_theme_stylebox_override("normal", b_style)
	_help_btn.add_theme_stylebox_override("hover", b_hov)
	_help_btn.add_theme_stylebox_override("pressed", b_hov)
	var question := Label.new()
	question.text = "?"
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	question.mouse_filter = Control.MOUSE_FILTER_IGNORE
	question.add_theme_font_override("font", font)
	question.add_theme_font_size_override("font_size", 15)
	question.add_theme_color_override("font_color", FIRE)
	_help_btn.add_child(question)
	question.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_help_btn.pressed.connect(func():
		_hide_mini_tip()
		help_requested.emit())
	_help_btn.mouse_entered.connect(func():
		_show_mini_tip("按键与教学速查（Esc）", _help_btn))
	_help_btn.mouse_exited.connect(_hide_mini_tip)
	add_child(_help_btn)

	# Compact icon-only live tracking beacon badge (hover reveals exact target label)
	_track_badge = Panel.new()
	_track_badge.size = Vector2(28.0, 28.0)
	_track_badge.position = _help_btn.position - Vector2(34.0, 0.0)
	_track_badge.mouse_filter = Control.MOUSE_FILTER_STOP
	_track_badge.mouse_default_cursor_shape = Control.CURSOR_HELP
	var t_style := StyleBoxFlat.new()
	t_style.bg_color = Color("#1c1914ea")
	t_style.border_color = Color("#7bf2da")
	t_style.set_border_width_all(1)
	t_style.set_corner_radius_all(5)
	_track_badge.add_theme_stylebox_override("panel", t_style)
	add_child(_track_badge)
	var t_icon := Control.new()
	t_icon.name = "TrackIcon"
	t_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t_icon.draw.connect(func():
		var col: Color = _track_badge.get_meta("icon_color", Color("#7bf2da"))
		var c := Vector2(14, 14)
		t_icon.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(6.5, 0), c + Vector2(0, 7), c + Vector2(-6.5, 0)]), col)
		t_icon.draw_circle(c, 2.2, Color("#121816"), true, -1, true))
	_track_badge.add_child(t_icon)
	_track_badge_lbl = Label.new()
	_track_badge_lbl.hide()
	_track_badge.add_child(_track_badge_lbl)
	_track_badge.mouse_entered.connect(func():
		_show_mini_tip(_track_badge_lbl.text, _track_badge))
	_track_badge.mouse_exited.connect(_hide_mini_tip)
	_track_badge.hide()

	# Hover tooltip plate for minimap icon buttons
	var tip := Panel.new()
	tip.name = "MiniTip"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.z_index = 12
	var tip_style := StyleBoxFlat.new()
	tip_style.bg_color = Color("#121816f0")
	tip_style.border_color = BRASS
	tip_style.set_border_width_all(1)
	tip_style.set_corner_radius_all(4)
	tip.add_theme_stylebox_override("panel", tip_style)
	var tip_lbl := Label.new()
	tip_lbl.name = "Label"
	tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tip_lbl.add_theme_font_override("font", font)
	tip_lbl.add_theme_font_size_override("font_size", 12)
	tip_lbl.add_theme_color_override("font_color", PAPER)
	tip.add_child(tip_lbl)
	tip.hide()
	add_child(tip)

	# Collapsible dropdown panel with 6 layer toggles + 2 presets
	_filter_popup = Panel.new()
	_filter_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_filter_popup.mouse_force_pass_scroll_events = false
	var p_style := StyleBoxFlat.new()
	p_style.bg_color = Color("#0f1a18f2")
	p_style.border_color = BRASS
	p_style.set_border_width_all(1)
	p_style.set_corner_radius_all(4)
	_filter_popup.add_theme_stylebox_override("panel", p_style)
	add_child(_filter_popup)
	_filter_popup.hide()

	var scroll := ScrollContainer.new()
	_filter_popup.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 8.0
	scroll.offset_right = -8.0
	scroll.offset_top = 8.0
	scroll.offset_bottom = -8.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	_filter_box = box
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)

	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 4)
	box.add_child(prow)
	var b_all := _make_mini_btn("全部显示", PAPER, func(): guide.set_all_filters(true))
	b_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(b_all)
	var b_foc := _make_mini_btn("只看目标和营地", Color("#ff9c54"), func(): guide.set_focus_filters())
	b_foc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(b_foc)

	_filter_checks.clear()
	for row: Dictionary in TrailGuide.FILTER_ROWS:
		var k := str(row.key)
		var cb := _make_mini_btn("", row.color, func(): guide.toggle_filter(k))
		cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(cb)
		_filter_checks[k] = cb
	_refresh_filter_popup()

func _fit_to_hud() -> void:
	var space := get_parent_area_size()
	# Keep the rim clear of the clock, and reserve the bottom-right for health and lamp oil.
	var factor := clampf(minf(space.x / 1120.0, space.y / 740.0), 0.55, 1.0)
	scale = Vector2.ONE * factor
	var panel_width := 226.0
	var panel_height := _filter_box.get_combined_minimum_size().y + 16.0
	var below := _filter_btn.get_rect().end.y + 6.0
	var bottom_limit := (space.y - offset_top - 112.0) / factor
	_filter_popup.position = Vector2(DIAMETER - panel_width, below)
	_filter_popup.size = Vector2(panel_width, minf(panel_height, maxf(52.0, bottom_limit - below)))

func _make_mini_btn(txt: String, col: Color, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = Vector2(0, 24)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", font)
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", col)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#182825")
	bg.border_color = Color("#4d5d55")
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(3)
	bg.content_margin_left = 6
	bg.content_margin_right = 6
	btn.add_theme_stylebox_override("normal", bg)
	var hov := bg.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#243b36")
	hov.border_color = FIRE
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.pressed.connect(cb)
	return btn

func _refresh_filter_popup() -> void:
	if not guide:
		return
	for row: Dictionary in TrailGuide.FILTER_ROWS:
		var k := str(row.key)
		var btn: Button = _filter_checks.get(k)
		if btn == null:
			continue
		var on: bool = guide.is_layer_visible(k)
		btn.text = "%s %s %s" % ["[开]" if on else "[关]", str(row.glyph), str(row.label)]
		btn.add_theme_color_override("font_color", row.color if on else Color("#6e7a74"))

func _on_filters_changed() -> void:
	_refresh_filter_popup()
	_update_track_badge()
	queue_redraw()

func _show_mini_tip(text: String, anchor: Control) -> void:
	var tip := get_node_or_null("MiniTip") as Panel
	if tip == null or text.is_empty():
		return
	var lbl := tip.get_node("Label") as Label
	lbl.text = text
	var w := clampf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 20.0, 68.0, 170.0)
	tip.size = Vector2(w, 24.0)
	lbl.size = tip.size
	tip.position = Vector2(anchor.position.x + anchor.size.x - w, anchor.position.y + anchor.size.y + 5.0)
	tip.show()

func _hide_mini_tip() -> void:
	var tip := get_node_or_null("MiniTip") as Panel
	if tip != null:
		tip.hide()

func _update_track_badge() -> void:
	if not is_instance_valid(_track_badge):
		return
	if tracked_materials.is_empty() or not guide.is_layer_visible("tracked") and not guide.is_layer_visible("guide"):
		_track_badge.hide()
		return
	var kinds := {}
	for item: Dictionary in tracked_materials:
		if guide.marker_visible(item): kinds[str(item.get("kind", "guide"))] = true
	if kinds.is_empty():
		_track_badge.hide()
		return
	var text := "当前行动路线"
	var col := Color("#7bf2da")
	if kinds.has("embers") and kinds.has("bone"):
		text = "缺料追踪：余烬与骨材"
		col = Color("#ff9c54")
	elif kinds.has("embers"):
		text = "缺料追踪：余烬"
		col = Color("#ff9c54")
	elif kinds.has("bone"):
		text = "缺料追踪：骨材"
		col = Color("#f7f4e9")
	elif kinds.has("part"):
		text = "目标追踪：工事零件"
		col = Color("#ffe066")
	_track_badge_lbl.text = text
	_track_badge.set_meta("icon_color", col)
	var st := _track_badge.get_theme_stylebox("panel") as StyleBoxFlat
	if st != null:
		st.border_color = col
	var icon := _track_badge.get_node_or_null("TrackIcon") as Control
	if icon != null:
		icon.queue_redraw()
	_track_badge.show()

func set_map_texture(terrain: Texture2D) -> void:
	illustration.set_shader_parameter("atlas",terrain)
	illustration.set_shader_parameter("map_ready",true)

func _has_point(at: Vector2) -> bool:
	if at.distance_squared_to(MID) <= (DIAMETER * .5) ** 2:
		return true
	if is_instance_valid(_track_badge) and _track_badge.visible and _track_badge.get_rect().has_point(at):
		return true
	if is_instance_valid(_help_btn) and _help_btn.get_rect().has_point(at):
		return true
	if is_instance_valid(_filter_btn) and _filter_btn.get_rect().has_point(at):
		return true
	if is_instance_valid(_filter_popup) and _filter_popup.visible and _filter_popup.get_rect().has_point(at):
		return true
	return false

func add_camp(at: Vector2) -> void:
	campfires.append(at)

func set_teleport_unlocked(unlocked: bool) -> void:
	teleport_unlocked = unlocked
	if is_instance_valid(_tp_note):
		_tp_note.text = "点开总图 · 已解锁区双击传送" if unlocked else "点开总图 · 查看河谷路线"
	tooltip_text = "点击打开总图（已解锁区域双击某处可传送）· 滚轮/触控板调整范围" if unlocked else "点击打开总图 · 滚轮/触控板调整范围"

func set_open_camps(indices: Array[int]) -> void:
	open_camps.assign(indices)
	show_progress = true
	queue_redraw()

func set_tracked_materials(points: Array[Dictionary]) -> void:
	tracked_materials = points
	_update_track_badge()
	queue_redraw()

func set_giant_pois(items: Array[Dictionary]) -> void:
	giant_pois = items
	queue_redraw()

func set_living_pois(items: Array[Dictionary]) -> void:
	living_pois = items
	queue_redraw()

func set_boss_world(pos: Vector2) -> void:
	set_boss_worlds([] if not pos.is_finite() else [pos])

func set_boss_worlds(points: Array[Vector2]) -> void:
	var changed := boss_worlds.size() != points.size()
	if not changed:
		for i in points.size():
			if boss_worlds[i] != points[i]:
				changed = true
				break
	if not changed:
		return
	boss_worlds.assign(points)
	boss_world = boss_worlds[0] if not boss_worlds.is_empty() else Vector2.INF
	queue_redraw()

func set_night_enemies(items: Array[Vector2], active := false) -> void:
	var changed := night_combat != active or enemy_worlds.size() != items.size()
	if not changed:
		for i in items.size():
			if enemy_worlds[i] != items[i]:
				changed = true
				break
	if not changed:
		return
	night_combat = active
	enemy_worlds.assign(items)
	queue_redraw()

func focus_filter() -> void:
	_filter_btn.grab_focus()

func _clamp_view_center(world_pos: Vector2) -> Vector2:
	var map_half := Layout.MAP_SIZE * Layout.METERS_PER_PIXEL * 0.5
	var edge_inset := Layout.MAP_SIZE * Layout.METERS_PER_PIXEL * 0.005
	var limit := (map_half - edge_inset - Vector2.ONE * (view_meters * 0.5)).max(Vector2.ZERO)
	return world_pos.clamp(-limit, limit)

func _sync_view_center() -> void:
	view_center = _clamp_view_center(coordinates)
	illustration.set_shader_parameter("map_center", Layout.world_to_pixels(view_center) / Layout.MAP_SIZE)
	var player_offset := (coordinates - view_center) * pixels_per_meter
	if player_offset.length() > RADIUS - 8.0:
		player_offset = player_offset.limit_length(RADIUS - 8.0)
	player_arrow.position = MID + player_offset

func zoom_by(wheel_step: float) -> void:
	var previous := view_meters
	view_meters = clampf(view_meters * pow(ZOOM_STEP, wheel_step), NEAREST_METERS, FARTHEST_METERS)
	if not is_equal_approx(previous, view_meters):
		zoom_changed.emit()
	pixels_per_meter = RADIUS*2./view_meters
	illustration.set_shader_parameter("map_span",Vector2.ONE*(view_meters/Layout.METERS_PER_PIXEL)/Layout.MAP_SIZE)
	_sync_view_center()
	queue_redraw()

func zoom_by_factor(scale_factor: float) -> void:
	var factor := clampf(scale_factor, 0.25, 4.0)
	if is_equal_approx(factor, 1.0):
		return
	zoom_by(-log(factor) / log(ZOOM_STEP))

func trigger_reveal_glow() -> void:
	_reveal_glow = 1.0
	set_process(true)
	if is_instance_valid(_rim):
		_rim.queue_redraw()

func _process(delta: float) -> void:
	if _reveal_glow <= 0.0:
		set_process(false)
		return
	_reveal_glow = maxf(0.0, _reveal_glow - delta / 1.8)
	if is_instance_valid(_rim):
		_rim.queue_redraw()
	if _reveal_glow <= 0.0:
		set_process(false)

func handle_gesture(event: InputEvent, at: Vector2) -> bool:
	if at.distance_to(MID) >= RADIUS:
		return false
	if event is InputEventMagnifyGesture:
		zoom_by_factor(event.factor)
		return true
	if event is InputEventPanGesture:
		var dy := clampf(event.delta.y, -6.0, 6.0)
		if absf(dy) > 0.001:
			zoom_by(dy * PAN_ZOOM_SCALE)
		return true
	return false

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture or event is InputEventPanGesture:
		if handle_gesture(event, event.position):
			accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.position.distance_to(MID) < RADIUS:
		var wheel_step: float = event.factor if event.factor > 0.0 else 1.0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			wheel_step = -wheel_step
		zoom_by(wheel_step)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.position.distance_squared_to(MID) <= (DIAMETER * .5) ** 2:
			if is_instance_valid(_filter_popup):
				_filter_popup.hide()
				_filter_btn.queue_redraw()
			accept_event()
			atlas_requested.emit()

func update_view(feet: Vector3, facing: float) -> void:
	var next := Vector2(feet.x,feet.z)
	var moved := coordinates.distance_squared_to(next) > (.25/pixels_per_meter)**2
	var route_changed := last_route_revision != guide.route_revision
	if not moved and not route_changed and absf(angle_difference(heading,facing)) < .008:
		return
	if moved or last_route_revision < 0:
		coordinates = next
		_sync_view_center()
	heading = facing
	player_arrow.rotation = PI - heading
	last_route_revision = guide.route_revision
	if moved or route_changed:
		queue_redraw()

func _draw() -> void:
	if not guide:
		return
	if night_combat:
		_draw_night_enemies()
		_draw_boss_marker()
		return
	if guide.lesson_stops.is_empty():
		_draw_route()
	elif guide.is_layer_visible("guide"):
		guide.draw_lesson_map(self,_project_world,MID,RADIUS-6.)
	var loot_focus := guide.has_loot_focus()
	for item: Dictionary in guide.local_markers:
		if not TrailGuide.loot_marker_alive(item): continue
		if loot_focus and item.layer in ["supplies", "parts"]: continue
		if not guide.is_layer_visible(item.layer): continue
		var pos := MID+(Vector2(item.world)-view_center)*pixels_per_meter
		if pos.distance_to(MID) < RADIUS-6.: guide.draw_local_marker(self,pos,item.layer)
	if guide.lesson_target.is_finite() and guide.is_layer_visible("guide"):
		var goal := (Vector2(guide.lesson_target.x,guide.lesson_target.z)-view_center)*pixels_per_meter
		if goal.length() < RADIUS-5.:
			draw_circle(MID+goal,4.5,PAPER,true,-1,true)
			draw_circle(MID+goal,2.,INK,true,-1,true)
	if guide.is_layer_visible("camps"):
		for i in campfires.size():
			var radial := (campfires[i]-view_center)*pixels_per_meter
			if radial.length_squared() < (RADIUS-10.)**2:
				var at := MID+radial
				if guide.campaign_map and i >= campfires.size()-3 and i not in guide.unlocked and i not in guide.explored: continue
				var lit := not show_progress or i in open_camps
				var is_boss := campfires.size() >= 9 and i in TrailGuide.BOSS_CAMP_INDICES
				var is_side := campfires.size() >= 9 and i >= campfires.size() - 3
				var colour := (FIRE if i == guide.destination else (Color("#ffcf70") if is_boss else (Color("#9ad6c8") if is_side else PAPER.darkened(.12)))) if lit else Color("#a49f87")
				if is_boss:
					if lit:
						draw_circle(at, 10.5, Color("#ffb94a40"), true, -1, true)
					draw_circle(at, 7.6, INK, true, -1, true)
					draw_arc(at, 7.2, 0., TAU, 24, colour, 1.8, true)
					draw_arc(at, 4.6, 0., TAU, 16, colour, 1.1, true)
					if lit:
						draw_circle(at, 2.5, colour, true, -1, true)
				else:
					if lit:
						draw_circle(at, 8.0, Color("#f5b96a2e"), true, -1, true)
					draw_circle(at, 6.0, INK, true, -1, true)
					draw_arc(at, 5.4, 0., TAU, 20, colour, 1.45, true)
					if lit:
						draw_circle(at, 2.2, colour, true, -1, true)
	_draw_giant_pois()
	_draw_living_pois()
	_draw_tracked_materials()
	_draw_boss_marker()

func _draw_player() -> void:
	var mark := PackedVector2Array(PLAYER_MARK)
	player_arrow.draw_colored_polygon(mark, PAPER)
	mark.append(mark[0])
	player_arrow.draw_polyline(mark, INK, 1.3, true)

func _draw_rim(rim: Node2D) -> void:
	if _reveal_glow > 0.0:
		rim.draw_arc(MID, RADIUS + 3.0, 0.0, TAU, 128, Color(FIRE.r, FIRE.g, FIRE.b, 0.55 * sin(_reveal_glow * PI)), 5.5, true)
	rim.draw_arc(MID,RADIUS+4.,0.,TAU,128,Color("#101914cc"),8.0,true)
	rim.draw_arc(MID,RADIUS+2.,0.,TAU,128,BRASS,1.5,true)
	rim.draw_arc(MID,RADIUS+7.,0.,TAU,128,Color("#c2aa7666"),1.,true)
	for i in 16:
		if i == 12:
			continue
		var radial := Vector2.from_angle(TAU*float(i)/16.)
		var length_hint := 5. if i%4==0 else 2.
		rim.draw_line(MID+radial*(RADIUS+2.),MID+radial*(RADIUS+2.-length_hint),BRASS,1.,true)
	var north := MID+Vector2(0.,-RADIUS-3.)
	var badge := PackedVector2Array([north+Vector2(0,-8),north+Vector2(8,1),north+Vector2(0,7),north+Vector2(-8,1)])
	rim.draw_colored_polygon(badge,INK)
	badge.append(badge[0])
	rim.draw_polyline(badge,BRASS,1.2,true)
	rim.draw_string(font,north+Vector2(-3.8,3.6),"北",HORIZONTAL_ALIGNMENT_LEFT,-1,9,PAPER)

func _draw_route() -> void:
	if guide.arrived or guide.itinerary.is_empty():
		return
	steps.clear()
	var limit := RADIUS-3.
	var previous := (coordinates - view_center) * pixels_per_meter
	for point: Vector3 in guide.itinerary:
		var next := (Vector2(point.x,point.z)-view_center)*pixels_per_meter
		var delta := next-previous
		var a := delta.length_squared()
		if a < .001:
			continue
		var b := previous.dot(delta)
		var intersection := b*b-a*(previous.length_squared()-limit*limit)
		if intersection > 0.:
			var span := sqrt(intersection)
			var enter := maxf(0.,(-b-span)/a)
			var exit := minf(1.,(-b+span)/a)
			if enter < exit:
				if steps.is_empty():
					steps.append(MID+previous+delta*enter)
				steps.append(MID+previous+delta*exit)
		if next.length_squared() > limit*limit:
			_stroke_route()
			steps.clear()
		previous = next
	_stroke_route()

func _stroke_route() -> void:
	if steps.size() >= 2:
		draw_polyline(steps,Color("#273025bd"),3.6,true)
		draw_polyline(steps,Color("#f4ca84df"),1.45,true)

func _ambient_alpha() -> float:
	# When actively tracking missing materials/parts, gently dim ambient POI dots so tracked resources pop immediately!
	for item: Dictionary in tracked_materials:
		if str(item.get("kind", "guide")) in ["embers", "bone", "part"]:
			return 0.36
	return 1.0

func _draw_giant_pois() -> void:
	if not guide.is_layer_visible("giants"):
		return
	var a := _ambient_alpha()
	var ink_a := Color(INK.r, INK.g, INK.b, INK.a * a)
	for item: Dictionary in giant_pois:
		if bool(item.get("visited", false)):
			continue
		var wp: Vector2 = item.get("world", Vector2.ZERO)
		var radial := (wp - view_center) * pixels_per_meter
		if radial.length_squared() >= (RADIUS - 8.5) ** 2 or not guide.point_unlocked(wp):
			continue
		var at := MID + radial
		var is_war: bool = str(item.get("cat", "war")) == "war"
		var col := Color("#f2b65a") if is_war else Color("#6ed4bc")
		col.a *= a
		if is_war:
			var tri := PackedVector2Array([at + Vector2(0, -4.4), at + Vector2(4.2, 3.2), at + Vector2(-4.2, 3.2)])
			draw_colored_polygon(tri, col)
			tri.append(tri[0])
			draw_polyline(tri, ink_a, 1.1, true)
		else:
			draw_circle(at, 3.6, col, true, -1, true)
			draw_arc(at, 3.8, 0.0, TAU, 16, ink_a, 1.1, true)

func _draw_living_pois() -> void:
	var a := _ambient_alpha()
	var ink_a := Color(INK.r, INK.g, INK.b, INK.a * a)
	for item: Dictionary in living_pois:
		if bool(item.get("done", false)):
			continue
		var kind := str(item.get("kind", "creature"))
		if kind == "npc" and not guide.is_layer_visible("npc"):
			continue
		if kind == "npc_target" and not (guide.is_layer_visible("npc") or guide.is_layer_visible("tracked")):
			continue
		if kind == "creature" and not guide.is_layer_visible("creatures"):
			continue
		if kind == "action" and not guide.is_layer_visible("actions"):
			continue
		var wp: Vector2 = item.get("world", Vector2.ZERO)
		var radial := (wp - view_center) * pixels_per_meter
		if radial.length_squared() >= (RADIUS - 8.5) ** 2:
			if kind == "npc_target":
				var dir := radial.normalized()
				var tip := MID + dir * (RADIUS - 6.0)
				var side := Vector2(-dir.y, dir.x)
				var arrow := PackedVector2Array([tip, tip - dir * 8.5 + side * 4.5, tip - dir * 8.5 - side * 4.5])
				draw_colored_polygon(arrow, Color("#ffe066"))
				arrow.append(arrow[0])
				draw_polyline(arrow, INK, 1.2, true)
			continue
		if kind != "npc_target" and not guide.point_unlocked(wp): continue
		var at := MID + radial
		if kind == "npc":
			draw_circle(at, 4.3, Color("#f08eb6", a), true, -1, true)
			draw_arc(at, 4.5, 0.0, TAU, 16, ink_a, 1.15, true)
			draw_circle(at, 1.6, Color("#fff2da", a), true, -1, true)
		elif kind == "npc_target":
			var dia := PackedVector2Array([at + Vector2(0, -5.2), at + Vector2(5.2, 0), at + Vector2(0, 5.2), at + Vector2(-5.2, 0)])
			draw_colored_polygon(dia, Color("#ffe066"))
			dia.append(dia[0])
			draw_polyline(dia, INK, 1.2, true)
		elif kind == "creature":
			draw_circle(at, 2.7, Color("#6fe07c", a), true, -1, true)
			draw_arc(at, 2.9, 0.0, TAU, 14, ink_a, 0.95, true)
		else:
			var sq := Rect2(at - Vector2(2.4, 2.4), Vector2(4.8, 4.8))
			draw_rect(sq, Color("#68d8f0", a), true)
			draw_rect(sq, ink_a, false, 0.95)

func _draw_tracked_materials() -> void:
	if tracked_materials.is_empty():
		return
	var nearest_outside := Vector2.ZERO
	var outside_glyph := ""
	var nearest_outside_col := Color("#6ef2d6")
	var best_sq := INF
	for item: Dictionary in tracked_materials:
		if not guide.marker_visible(item): continue
		var world_pt: Vector2 = item.get("world", Vector2.ZERO)
		var radial := (world_pt - view_center) * pixels_per_meter
		var st := TrailGuide.tracked_style(str(item.get("kind", "guide")))
		var beacon: Color = st.color
		var halo: Color = st.halo
		var short_glyph := str(st.short)
		var lim := RADIUS - 10.0
		if radial.length_squared() <= lim * lim:
			var at := MID + radial
			draw_circle(at, 9.6, halo, true, -1, true)
			var diamond := PackedVector2Array([at + Vector2(0, -7.2), at + Vector2(7.2, 0), at + Vector2(0, 7.2), at + Vector2(-7.2, 0)])
			draw_colored_polygon(diamond, beacon)
			diamond.append(diamond[0])
			draw_polyline(diamond, INK, 1.5, true)
			if not short_glyph.is_empty():
				draw_string(font, at + Vector2(-4.5, 3.2), short_glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK)
		else:
			var d_sq := radial.length_squared()
			if d_sq < best_sq:
				best_sq = d_sq
				nearest_outside = radial.normalized()
				nearest_outside_col = beacon
				outside_glyph = short_glyph
	if best_sq < INF:
		var rim := MID + nearest_outside * (RADIUS - 6.0)
		var ang := nearest_outside.angle()
		var arrow := PackedVector2Array()
		for p: Vector2 in [Vector2(7.2, 0), Vector2(-4.8, -4.8), Vector2(-2.2, 0), Vector2(-4.8, 4.8)]:
			arrow.append(rim + p.rotated(ang))
		if not outside_glyph.is_empty():
			var glyph_at := rim - nearest_outside * 14.
			draw_circle(glyph_at,7.,INK)
			draw_string(font,glyph_at+Vector2(-5.,4.),outside_glyph,HORIZONTAL_ALIGNMENT_LEFT,-1,10,nearest_outside_col)
		draw_colored_polygon(arrow, nearest_outside_col)
		arrow.append(arrow[0])
		draw_polyline(arrow, INK, 1.3, true)

func _draw_boss_marker() -> void:
	for world_pos: Vector2 in boss_worlds:
		_draw_boss_at(world_pos)

func _draw_boss_at(world_pos: Vector2) -> void:
	var radial := (world_pos - view_center) * pixels_per_meter
	var lim := RADIUS - 9.0
	if radial.length_squared() <= lim * lim:
		var at := MID + radial
		draw_circle(at, 11.5, Color("#ff3b3b44"), true, -1, true)
		draw_circle(at, 7.6, Color("#240d0de8"), true, -1, true)
		draw_arc(at, 7.6, 0.0, TAU, 20, Color("#ff5a4a"), 2.0, true)
		draw_arc(at, 4.6, 0.0, TAU, 16, Color("#ffe082"), 1.3, true)
		draw_string(font, at + Vector2(-4.5, 3.5), "首", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#fff2cc"))
	else:
		var dir := radial.normalized()
		var tip := MID + dir * (RADIUS - 4.0)
		var side := Vector2(-dir.y, dir.x)
		var arrow := PackedVector2Array([tip, tip - dir * 10.5 + side * 5.8, tip - dir * 10.5 - side * 5.8])
		draw_colored_polygon(arrow, Color("#ff5247"))
		arrow.append(arrow[0])
		draw_polyline(arrow, Color("#ffe082"), 1.6, true)
		var badge := MID + dir * (RADIUS - 19.0)
		draw_circle(badge, 7.2, Color("#240d0de8"), true, -1, true)
		draw_arc(badge, 7.2, 0.0, TAU, 18, Color("#ff5a4a"), 1.8, true)
		draw_string(font, badge + Vector2(-4.5, 3.5), "首", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#fff2cc"))

func _draw_night_enemies() -> void:
	for world_pos: Vector2 in enemy_worlds:
		var radial := (world_pos - view_center) * pixels_per_meter
		var limit := RADIUS - 7.0
		if radial.length_squared() > limit * limit:
			continue
		var at := MID + radial
		var triangle := PackedVector2Array([at + Vector2(0, -4.8), at + Vector2(4.2, 3.4), at + Vector2(-4.2, 3.4)])
		draw_colored_polygon(triangle, Color("#e84a3d"))
		triangle.append(triangle[0])
		draw_polyline(triangle, Color("#260d0d"), 1.1, true)

func _project_world(point: Vector3) -> Vector2:
	return MID + (Vector2(point.x,point.z)-view_center)*pixels_per_meter
