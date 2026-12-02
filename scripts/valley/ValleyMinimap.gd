extends Control

signal atlas_requested

const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const TrailGuide = preload("res://scripts/valley/ValleyTrailGuide.gd")
const INK := Color("#26342c")
const BRASS := Color("#9d8b60")
const PAPER := Color("#f9e7b5")
const FIRE := Color("#f5b96a")
const DIAMETER := 204.0
const VIEW_METERS := 106.0
const FRAME := 9.0
const MID := Vector2.ONE * (DIAMETER * .5)
const RADIUS := DIAMETER*.5 - FRAME
const SCALE := RADIUS * 2. / VIEW_METERS
const PLAYER_MARK := [Vector2(0,-10),Vector2(6,6),Vector2(0,3),Vector2(-6,6)]

var guide: TrailGuide
var steps := PackedVector2Array()
var campfires := PackedVector2Array()
var open_camps: Array[int] = []
var tracked_materials: Array[Dictionary] = []
var giant_pois: Array[Dictionary] = []
var living_pois: Array[Dictionary] = []
var show_progress := false
var coordinates := Vector2.ZERO
var heading := 0.
var illustration := ShaderMaterial.new()
var font: Font
var last_route_revision := -1
var _filter_btn: Button
var _filter_popup: Panel
var _filter_checks: Dictionary = {}
var _track_badge: Panel
var _track_badge_lbl: Label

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
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "打开陨王河谷总图"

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
	_build_minimap_controls()
	if not guide.filters_changed.is_connected(_on_filters_changed):
		guide.filters_changed.connect(_on_filters_changed)

func _build_minimap_controls() -> void:
	# Compact quick-filter toggle button directly under the circular minimap
	_filter_btn = Button.new()
	_filter_btn.text = "图标筛选"
	_filter_btn.position = Vector2(DIAMETER - 84.0, DIAMETER + 6.0)
	_filter_btn.size = Vector2(84.0, 24.0)
	_filter_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_filter_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_filter_btn.add_theme_font_override("font", font)
	_filter_btn.add_theme_font_size_override("font_size", 12)
	_filter_btn.add_theme_color_override("font_color", PAPER)
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color("#121e1ce6")
	b_style.border_color = BRASS
	b_style.set_border_width_all(1)
	b_style.set_corner_radius_all(3)
	_filter_btn.add_theme_stylebox_override("normal", b_style)
	var b_hov := b_style.duplicate() as StyleBoxFlat
	b_hov.bg_color = Color("#203430f2")
	b_hov.border_color = FIRE
	_filter_btn.add_theme_stylebox_override("hover", b_hov)
	_filter_btn.add_theme_stylebox_override("pressed", b_hov)
	_filter_btn.pressed.connect(func():
		_filter_popup.visible = not _filter_popup.visible
		_filter_btn.text = "收起筛选" if _filter_popup.visible else "图标筛选")
	add_child(_filter_btn)

	# Live tracking micro-legend pill on left side under minimap (only visible when tracking!)
	_track_badge = Panel.new()
	_track_badge.position = Vector2(0.0, DIAMETER + 6.0)
	_track_badge.size = Vector2(DIAMETER - 90.0, 24.0)
	_track_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t_style := StyleBoxFlat.new()
	t_style.bg_color = Color("#1c1914ea")
	t_style.border_color = Color("#ff9c54")
	t_style.set_border_width_all(1)
	t_style.set_corner_radius_all(3)
	_track_badge.add_theme_stylebox_override("panel", t_style)
	add_child(_track_badge)
	_track_badge_lbl = Label.new()
	_track_badge_lbl.position = Vector2(4, 2)
	_track_badge_lbl.size = Vector2(DIAMETER - 98.0, 20.0)
	_track_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_track_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_track_badge_lbl.add_theme_font_override("font", font)
	_track_badge_lbl.add_theme_font_size_override("font_size", 11)
	_track_badge.add_child(_track_badge_lbl)
	_track_badge.hide()

	# Collapsible dropdown panel with 6 layer toggles + 2 presets
	_filter_popup = Panel.new()
	_filter_popup.position = Vector2(-12.0, DIAMETER + 34.0)
	_filter_popup.size = Vector2(DIAMETER + 12.0, 224.0)
	_filter_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	var p_style := StyleBoxFlat.new()
	p_style.bg_color = Color("#0f1a18f2")
	p_style.border_color = BRASS
	p_style.set_border_width_all(1)
	p_style.set_corner_radius_all(4)
	_filter_popup.add_theme_stylebox_override("panel", p_style)
	add_child(_filter_popup)
	_filter_popup.hide()

	var box := VBoxContainer.new()
	box.position = Vector2(8, 8)
	box.size = Vector2(DIAMETER - 4.0, 208.0)
	box.add_theme_constant_override("separation", 4)
	_filter_popup.add_child(box)

	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 4)
	box.add_child(prow)
	var b_all := _make_mini_btn("全显", PAPER, func(): guide.set_all_filters(true))
	b_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(b_all)
	var b_foc := _make_mini_btn("仅看目标/营地", Color("#ff9c54"), func(): guide.set_focus_filters())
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
	queue_redraw()

func _update_track_badge() -> void:
	if not is_instance_valid(_track_badge):
		return
	if tracked_materials.is_empty():
		_track_badge.hide()
		return
	var kinds := {}
	for item: Dictionary in tracked_materials:
		kinds[str(item.get("kind", "guide"))] = true
	var text := "◆ 青:引导目标"
	var col := Color("#7bf2da")
	if kinds.has("embers") and kinds.has("bone"):
		text = "◆橙焰余烬/白骨"
		col = Color("#ff9c54")
	elif kinds.has("embers"):
		text = "◆ 橙「焰」余烬"
		col = Color("#ff9c54")
	elif kinds.has("bone"):
		text = "◆ 白「骨」骨材"
		col = Color("#f7f4e9")
	elif kinds.has("part"):
		text = "◆ 金「件」零件"
		col = Color("#ffe066")
	_track_badge_lbl.text = text
	_track_badge_lbl.add_theme_color_override("font_color", col)
	var st := _track_badge.get_theme_stylebox("panel") as StyleBoxFlat
	if st != null:
		st.border_color = col
	_track_badge.show()

func set_map_texture(terrain: Texture2D) -> void:
	illustration.set_shader_parameter("atlas",terrain)
	illustration.set_shader_parameter("map_ready",true)

func _has_point(at: Vector2) -> bool:
	if at.distance_squared_to(MID) <= (DIAMETER * .5) ** 2:
		return true
	if is_instance_valid(_filter_btn) and _filter_btn.get_rect().has_point(at):
		return true
	if is_instance_valid(_filter_popup) and _filter_popup.visible and _filter_popup.get_rect().has_point(at):
		return true
	return false

func add_camp(at: Vector2) -> void:
	campfires.append(at)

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

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.position.distance_squared_to(MID) <= (DIAMETER * .5) ** 2:
			if is_instance_valid(_filter_popup):
				_filter_popup.hide()
				_filter_btn.text = "图标筛选"
			accept_event()
			atlas_requested.emit()

func update_view(feet: Vector3, facing: float) -> void:
	var next := Vector2(feet.x,feet.z)
	var moved := coordinates.distance_squared_to(next) > (.25/SCALE)**2
	var route_changed := last_route_revision != guide.route_revision
	if not moved and not route_changed and absf(angle_difference(heading,facing)) < .008:
		return
	if moved or last_route_revision < 0:
		coordinates = next
		illustration.set_shader_parameter("map_center",Layout.world_to_pixels(coordinates)/Layout.MAP_SIZE)
	heading = facing
	last_route_revision = guide.route_revision
	queue_redraw()

func _draw() -> void:
	if not guide:
		return
	_draw_route()
	if guide.lesson_target.is_finite():
		var goal := (Vector2(guide.lesson_target.x,guide.lesson_target.z)-coordinates)*SCALE
		if goal.length() < RADIUS-5.:
			draw_circle(MID+goal,4.5,PAPER,true,-1,true)
			draw_circle(MID+goal,2.,INK,true,-1,true)
	if guide.is_layer_visible("camps"):
		for i in campfires.size():
			var radial := (campfires[i]-coordinates)*SCALE
			if radial.length_squared() < (RADIUS-10.)**2:
				var at := MID+radial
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

	var mark := PackedVector2Array()
	for point: Vector2 in PLAYER_MARK:
		mark.append(MID+point.rotated(PI-heading))
	draw_colored_polygon(mark,PAPER)
	mark.append(mark[0])
	draw_polyline(mark,INK,1.3,true)

	draw_arc(MID,RADIUS+4.,0.,TAU,128,Color("#101914cc"),8.0,true)
	draw_arc(MID,RADIUS+2.,0.,TAU,128,BRASS,1.5,true)
	draw_arc(MID,RADIUS+7.,0.,TAU,128,Color("#c2aa7666"),1.,true)
	for i in 16:
		if i == 12:
			continue
		var radial := Vector2.from_angle(TAU*float(i)/16.)
		var length_hint := 5. if i%4==0 else 2.
		draw_line(MID+radial*(RADIUS+2.),MID+radial*(RADIUS+2.-length_hint),BRASS,1.,true)
	var north := MID+Vector2(0.,-RADIUS-3.)
	var badge := PackedVector2Array([north+Vector2(0,-8),north+Vector2(8,1),north+Vector2(0,7),north+Vector2(-8,1)])
	draw_colored_polygon(badge,INK)
	badge.append(badge[0])
	draw_polyline(badge,BRASS,1.2,true)
	draw_string(font,north+Vector2(-3.8,3.6),"北",HORIZONTAL_ALIGNMENT_LEFT,-1,9,PAPER)

func _draw_route() -> void:
	if guide.arrived or guide.itinerary.is_empty():
		return
	steps.clear()
	var limit := RADIUS-3.
	var previous := Vector2.ZERO
	if guide.approach_blocked:
		var first := guide.itinerary[0]
		previous = (Vector2(first.x,first.z)-coordinates)*SCALE
	for point: Vector3 in guide.itinerary:
		var next := (Vector2(point.x,point.z)-coordinates)*SCALE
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
		var radial := (wp - coordinates) * SCALE
		if radial.length_squared() >= (RADIUS - 8.5) ** 2:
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
		var radial := (wp - coordinates) * SCALE
		if radial.length_squared() >= (RADIUS - 8.5) ** 2:
			continue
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
	if tracked_materials.is_empty() or not guide.is_layer_visible("tracked"):
		return
	var nearest_outside := Vector2.ZERO
	var nearest_outside_col := Color("#6ef2d6")
	var best_sq := INF
	for item: Dictionary in tracked_materials:
		var world_pt: Vector2 = item.get("world", Vector2.ZERO)
		var radial := (world_pt - coordinates) * SCALE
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
	if best_sq < INF:
		var rim := MID + nearest_outside * (RADIUS - 6.0)
		var ang := nearest_outside.angle()
		var arrow := PackedVector2Array()
		for p: Vector2 in [Vector2(7.2, 0), Vector2(-4.8, -4.8), Vector2(-2.2, 0), Vector2(-4.8, 4.8)]:
			arrow.append(rim + p.rotated(ang))
		draw_colored_polygon(arrow, nearest_outside_col)
		arrow.append(arrow[0])
		draw_polyline(arrow, INK, 1.3, true)
