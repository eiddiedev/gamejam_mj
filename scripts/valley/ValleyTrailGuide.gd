extends Control

signal zoom_changed
signal close_requested
signal difficulty_requested(tier: int)
signal filters_changed
signal travel_requested(index: int, hard: bool)
signal teleport_requested(world_pos: Vector2)
signal region_revealed

## Field bearings and the atlas ink follow the same surveyed, walkable roads.
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const Oaths := preload("res://scripts/autoload/OathDatabase.gd")
const Water = preload("res://scripts/valley/ValleyWater.gd")
const INK := Color("#242a24")
const GOLD := Color("#e7c875")
const CAMP := Color("#ece3c7")
const VIGIL_APPROACH := preload("res://scripts/valley/vigil_approaches.json")
var network := AStar3D.new()
var camp_ids := PackedInt64Array()
var camp_buttons: Array[Button] = []
var itinerary := PackedVector3Array()
var lesson_target := Vector3.INF
var lesson_title := ""
var route_revision := 0
var destination := 0
var map_open := false
var arrived := false
var camera: Camera3D
var feet := Vector3.ZERO
var player_heading := PI
var last_survey := Vector3.INF
var next_turn := Vector3.ZERO
var pointer_angle := 0.0
var bearing := Label.new()
var atlas_line := PackedVector2Array()
var last_size := Vector2.ZERO
var atlas_font: Font
var close_button := Button.new()
var destinations: Array = []
var tracked_materials: Array[Dictionary] = []
var giant_pois: Array[Dictionary] = []
var living_pois: Array[Dictionary] = []
var loop_trails: Array[PackedVector3Array] = []
var map_filters: Dictionary = {}
var camp_pixels := PackedVector2Array()
var unlocked: Array[int] = []
var explored: Array[int] = []
var challenges: Array[int] = []
var difficulty_tier := 0 # 0=普通, 1=困难, 2=极困难
var teleport_unlocked := false
var _tp_hint: Label
var cleared: Array[int] = []
var campaign_map := false
var open_ground: Array[int] = []
var region_samples := AStar2D.new()
var region_owners := PackedInt32Array()
var region_grid := PackedByteArray()
var access_mask: ImageTexture
const REGION_GRID := Vector2i(96,72)
const PAN_ZOOM_SCALE := 0.25
const REVEAL_DURATION := 2.6
var _committed_open := PackedByteArray()
var _target_open := PackedByteArray()
var _bound_map_materials: Array[ShaderMaterial] = []
var _revealing := false
var _reveal_elapsed := 0.0
var reveal_progress := 1.0
var _last_reveal_emit_ms := -999
var local_markers: Array[Dictionary] = []
var lesson_stops := PackedVector3Array()
var atlas_zoom := 1.0
var atlas_center := Vector2(.5,.5)
var atlas_ink := Control.new()
var challenge_button: Button
var difficulty_hint := Label.new()
var camp_preview := Label.new()
var preview_index := 0
var travel_available := true
var zoom_label := Label.new()
var dragging := false
var drag_distance := 0.0
var atlas_sidebar: Panel
var _sidebar_buttons: Dictionary = {}
var atlas_backdrop := ColorRect.new()
var atlas_face := ColorRect.new()
var atlas_style := ShaderMaterial.new()

const SIDEBAR_W := 268.0
const BOSS_CAMP_INDICES := [1, 3, 5, 7]
const FILTER_ROWS := [
	{"key":"tracked","label":"目标与物资","color":Color("#ff8b38"),"glyph":"◆"},
	{"key":"camps","label":"营地与设施","color":Color("#e7c875"),"glyph":"◎"},
	{"key":"npc","label":"可交谈的人","color":Color("#f08eb6"),"glyph":"●"},
	{"key":"giants","label":"巨人遗物","color":Color("#6ed4bc"),"glyph":"▲"},
	{"key":"creatures","label":"野生动物","color":Color("#6fe07c"),"glyph":"●"},
	{"key":"actions","label":"路障与跳台","color":Color("#68d8f0"),"glyph":"■"}
]

func setup(field_camera: Camera3D, starts: Array, font: Font, titles: Array = []) -> void:
	camera = field_camera
	camp_pixels = PackedVector2Array(starts)
	for row: Dictionary in FILTER_ROWS:
		map_filters[row.key] = true
	atlas_font = font
	destinations = Layout.CAMP_NAMES if titles.is_empty() else titles
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	atlas_backdrop.color = Color("#201a15")
	atlas_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	atlas_backdrop.show_behind_parent = true
	atlas_backdrop.hide()
	add_child(atlas_backdrop)
	atlas_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	atlas_style.shader = preload("res://scripts/valley/look/valley_minimap.gdshader")
	atlas_face.material = atlas_style
	atlas_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	atlas_backdrop.add_child(preload("res://scripts/ui/FolioSurface.gd").new())
	atlas_backdrop.add_child(atlas_face)
	add_child(atlas_ink)
	atlas_ink.clip_contents = true
	atlas_ink.mouse_filter = Control.MOUSE_FILTER_STOP
	atlas_ink.draw.connect(_draw_atlas)
	atlas_ink.gui_input.connect(_atlas_input)
	atlas_ink.hide()
	build_network(starts)
	bearing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bearing.position = Vector2(52,62)
	bearing.add_theme_font_override("font",font)
	bearing.add_theme_font_size_override("font_size",16)
	bearing.add_theme_color_override("font_color",CAMP)
	bearing.add_theme_color_override("font_outline_color",INK)
	bearing.add_theme_constant_override("outline_size",4)
	add_child(bearing)
	for i in camp_ids.size():
		var button := Button.new()
		var is_boss := destinations.size() >= 9 and i in BOSS_CAMP_INDICES
		if destinations.size() < 9:
			button.text = destinations[i]
		else:
			var prefix: String = ("★" + str(i+1)) if is_boss else (str(i+1) if i < destinations.size()-3 else str(["A","B","C"][i-(destinations.size()-3)]))
			button.text = "%s %s" % [prefix, destinations[i]]
		button.flat = true
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font", font)
		button.add_theme_font_size_override("font_size", 19 if is_boss else 16)
		button.add_theme_constant_override("outline_size", 5)
		button.add_theme_color_override("font_outline_color", INK)
		button.pressed.connect(_choose_camp.bind(i))
		button.mouse_entered.connect(update_camp_preview.bind(i))
		button.focus_entered.connect(update_camp_preview.bind(i))
		add_child(button)
		button.hide()
		camp_buttons.append(button)
	close_button.text = "返回"
	close_button.flat = true
	close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_button.add_theme_font_override("font",font)
	close_button.add_theme_font_size_override("font_size",18)
	close_button.pressed.connect(func(): close_requested.emit())
	add_child(close_button)
	close_button.hide()
	_build_atlas_sidebar()
	set_process(false)

func _build_atlas_sidebar() -> void:
	atlas_sidebar = Panel.new()
	atlas_sidebar.mouse_filter = Control.MOUSE_FILTER_STOP
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#101b19f0")
	st.border_color = Color("#a99262")
	st.set_border_width_all(1)
	st.set_corner_radius_all(4)
	atlas_sidebar.add_theme_stylebox_override("panel", st)
	add_child(atlas_sidebar)
	atlas_sidebar.hide()

	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	atlas_sidebar.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 12.
	scroll.offset_top = 10.
	scroll.offset_right = -12.
	scroll.offset_bottom = -10.
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	var head := Label.new()
	head.text = "地图图例"
	head.add_theme_font_override("font", atlas_font)
	head.add_theme_font_size_override("font_size", 16)
	head.add_theme_color_override("font_color", GOLD)
	box.add_child(head)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	box.add_child(preset_row)
	var btn_all := _make_sidebar_btn("全部显示", Color("#e7c875"), func(): set_all_filters(true))
	btn_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_row.add_child(btn_all)
	var btn_focus := _make_sidebar_btn("只看目标和营地", Color("#ff9c54"), func(): set_focus_filters())
	btn_focus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_row.add_child(btn_focus)

	_sidebar_buttons.clear()
	for row: Dictionary in FILTER_ROWS:
		var k := str(row.key)
		var btn := _make_sidebar_btn("", row.color, func(): toggle_filter(k))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(btn)
		_sidebar_buttons[k] = btn

	var sep := HSeparator.new()
	box.add_child(sep)

	var zoom_row := HBoxContainer.new()
	box.add_child(zoom_row)
	for factor: float in [1.5, 1.0 / 1.5]:
		var zoom_btn := _make_sidebar_btn("放大" if factor > 1. else "缩小", CAMP, func(): zoom_at(atlas_rect().get_center(),factor))
		zoom_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		zoom_row.add_child(zoom_btn)
	zoom_label.add_theme_font_override("font", atlas_font)
	zoom_label.text = "100%"
	zoom_row.add_child(zoom_label)
	challenge_button = _make_sidebar_btn("", GOLD, func():
		difficulty_requested.emit((difficulty_tier + 1) % 3))
	challenge_button.toggle_mode = true
	box.add_child(challenge_button)
	challenge_button.hide()
	difficulty_hint.text = "白天可为守过的营地切换 3 档难度：普通 / 困难 / 极困难（极难掉落专属小灵皮肤、强化核与秘录）。"
	difficulty_hint.add_theme_font_override("font", atlas_font)
	difficulty_hint.add_theme_font_size_override("font_size", 13)
	difficulty_hint.add_theme_color_override("font_color", CAMP)
	difficulty_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(difficulty_hint)
	difficulty_hint.hide()
	camp_preview.add_theme_font_override("font",atlas_font)
	camp_preview.add_theme_font_size_override("font_size",14)
	camp_preview.add_theme_color_override("font_color",CAMP)
	camp_preview.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	camp_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(camp_preview)
	_tp_hint = Label.new()
	_tp_hint.text = "✦ 已解锁区域双击某处可传送"
	_tp_hint.add_theme_font_override("font", atlas_font)
	_tp_hint.add_theme_font_size_override("font_size", 13)
	_tp_hint.add_theme_color_override("font_color", GOLD)
	_tp_hint.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_tp_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tp_hint.visible = teleport_unlocked
	box.add_child(_tp_hint)
	for spec in [
		["◆ 焰　余烬", tracked_style("embers").text],
		["◆ 骨　骨材", tracked_style("bone").text],
		["◆ 件　修缮零件", tracked_style("part").text],
		["◆　　当前引导目标", tracked_style("guide").text],
		["──　 主路", GOLD], ["──　 支路", Color("#8fd0e0")],
		["▲　　你的位置和朝向", Color.WHITE]
	]:
		var entry := Label.new()
		entry.text = spec[0]
		entry.add_theme_font_override("font", atlas_font)
		entry.add_theme_font_size_override("font_size", 12)
		entry.add_theme_color_override("font_color", spec[1])
		box.add_child(entry)
	_refresh_sidebar_buttons()

func _make_sidebar_btn(txt: String, col: Color, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.custom_minimum_size = Vector2(0, 28)
	btn.add_theme_font_override("font", atlas_font)
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", col)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#182825")
	bg.border_color = Color("#5a6c63")
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(3)
	bg.content_margin_left = 8
	bg.content_margin_right = 8
	btn.add_theme_stylebox_override("normal", bg)
	var hov := bg.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#243b36")
	hov.border_color = GOLD
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.pressed.connect(cb)
	return btn

func set_teleport_unlocked(unlocked: bool) -> void:
	teleport_unlocked = unlocked
	if is_instance_valid(_tp_hint):
		_tp_hint.visible = unlocked

func set_difficulty_tier(tier: int) -> void:
	difficulty_tier = tier
	challenge_button.set_pressed_no_signal(tier >= 1)
	_refresh_sidebar_buttons()

func _refresh_sidebar_buttons() -> void:
	if challenge_button:
		var mode_txt := "极困难" if difficulty_tier == 2 else ("困难" if difficulty_tier == 1 else "普通")
		challenge_button.text = "守夜难度　" + mode_txt
		challenge_button.add_theme_color_override("font_color", Color("#ff8870") if difficulty_tier == 2 else GOLD)
		challenge_button.tooltip_text = "白天点击循环切换：普通 → 困难 → 极困难（当前：%s）" % mode_txt
	for row: Dictionary in FILTER_ROWS:
		var k := str(row.key)
		var btn: Button = _sidebar_buttons.get(k)
		if btn == null:
			continue
		var on: bool = bool(map_filters.get(k, true))
		btn.text = "%s %s  %s" % ["[开]" if on else "[关]", str(row.glyph), str(row.label)]
		btn.add_theme_color_override("font_color", row.color if on else Color("#6e7a74"))
	for i in camp_buttons.size():
		_position_button(i)
	update_camp_preview(preview_index)

func set_camp_access(open: Array[int], history: Array[int], hard: Array[int], terrain: Array[int], animate := true) -> void:
	if campaign_map and open == unlocked and history == explored and hard == challenges and open_ground == terrain: return
	var was_campaign := campaign_map
	open_ground.assign(terrain)
	campaign_map = true
	unlocked.assign(open)
	explored.assign(history)
	challenges.assign(hard)
	# Difficulty selector now lives prominently inside Esc Settings (hidden in map sidebar).
	challenge_button.visible = false
	difficulty_hint.visible = false
	_update_access_mask(animate and was_campaign)
	apply_map_access(atlas_style)
	_refresh_sidebar_buttons()
	route_revision += 1
	_redraw_maps()

func _bake_regions() -> void:
	var sites: Array = preload("res://scripts/valley/ValleyVigilSites.gd").CAMPS
	for i in sites.size():
		_add_region_sample(sites[i].fire, i)
		for row: Array in sites[i].sites:
			_add_region_sample(row[1], i)
		for row: Array in sites[i].cache:
			_add_region_sample(row[0], i)
	# Ensure optional side-camp exploration corridors (and their nearby living-world POIs)
	# cleanly light up with their own side camp without swallowing neighbouring main-camp NPCs.
	const REGION_ANCHORS := {
		4: [Vector2(759, 818)],
		8: [Vector2(554, 810), Vector2(601, 772), Vector2(545, 758), Vector2(520, 880)],
		9: [Vector2(438, 298), Vector2(493, 251), Vector2(559, 296)],
		10: [Vector2(1070, 145), Vector2(1140, 145)],
	}
	for owner_idx: int in REGION_ANCHORS:
		if owner_idx < sites.size():
			for px: Vector2 in REGION_ANCHORS[owner_idx]:
				_add_region_sample(px, owner_idx)
	for y in REGION_GRID.y:
		for x in REGION_GRID.x:
			var at := (Vector2(x,y)+Vector2(.5,.5))/Vector2(REGION_GRID)*Layout.MAP_SIZE
			region_grid.append(_owner_at_pixel(at))

func _add_region_sample(px: Vector2, region: int) -> void:
	# get_closest_point breaks distance ties by lowest ID, matching authored order.
	region_samples.add_point(region_owners.size(), px)
	region_owners.append(region)

func _owner_at_pixel(px: Vector2) -> int:
	var nearest := region_samples.get_closest_point(px)
	return region_owners[nearest] if nearest >= 0 else 0

func apply_map_access(material: ShaderMaterial) -> void:
	if material != null and material not in _bound_map_materials:
		_bound_map_materials.append(material)
	material.set_shader_parameter("has_regions", campaign_map)
	if campaign_map:
		material.set_shader_parameter("access_mask", access_mask)
	material.set_shader_parameter("reveal_progress", reveal_progress)

func _sync_reveal_uniform() -> void:
	var kept: Array[ShaderMaterial] = []
	for mat: ShaderMaterial in _bound_map_materials:
		if is_instance_valid(mat):
			mat.set_shader_parameter("reveal_progress", reveal_progress)
			kept.append(mat)
	_bound_map_materials = kept

func _write_steady_access_mask(mask_open: PackedByteArray) -> void:
	var data := PackedByteArray()
	data.resize(mask_open.size() * 3)
	for i in mask_open.size():
		var v := 255 if mask_open[i] == 1 else 0
		var o := i * 3
		data[o] = v
		data[o + 1] = v
		data[o + 2] = 0
	var image := Image.create_from_data(REGION_GRID.x, REGION_GRID.y, false, Image.FORMAT_RGB8, data)
	if access_mask == null:
		access_mask = ImageTexture.create_from_image(image)
	else:
		access_mask.update(image)

func _update_access_mask(animate := false) -> void:
	if region_grid.is_empty():
		_bake_regions()
	var w := REGION_GRID.x
	var h := REGION_GRID.y
	var total := region_grid.size()
	var target := PackedByteArray()
	target.resize(total)
	for i in total:
		target[i] = 1 if _region_open(region_grid[i]) else 0
	var is_newly := PackedByteArray()
	is_newly.resize(total)
	var newly_count := 0
	if animate and _committed_open.size() == total:
		for i in total:
			if target[i] == 1 and _committed_open[i] == 0:
				is_newly[i] = 1
				newly_count += 1
	if not animate or _committed_open.size() != total or newly_count == 0:
		_committed_open = target.duplicate()
		_target_open = target.duplicate()
		_revealing = false
		_reveal_elapsed = 0.0
		reveal_progress = 1.0
		set_process(false)
		_write_steady_access_mask(_committed_open)
		_sync_reveal_uniform()
		return
	_target_open = target.duplicate()
	var dist := PackedInt32Array()
	dist.resize(total)
	dist.fill(-1)
	var queue := PackedInt32Array()
	var seeded_owners := {}
	var newly_owners := {}
	for y in h:
		for x in w:
			var idx := y * w + x
			if is_newly[idx] == 0:
				continue
			newly_owners[int(region_grid[idx])] = true
			var adj_open := (x > 0 and _committed_open[idx - 1] == 1) \
				or (x + 1 < w and _committed_open[idx + 1] == 1) \
				or (y > 0 and _committed_open[idx - w] == 1) \
				or (y + 1 < h and _committed_open[idx + w] == 1)
			if adj_open:
				dist[idx] = 0
				queue.append(idx)
				seeded_owners[int(region_grid[idx])] = true
	for owner_id: int in newly_owners.keys():
		if seeded_owners.has(owner_id):
			continue
		var best_idx := -1
		if owner_id >= 0 and owner_id < camp_pixels.size():
			var g := (camp_pixels[owner_id] / Layout.MAP_SIZE) * Vector2(w, h)
			var gx := clampi(int(floor(g.x)), 0, w - 1)
			var gy := clampi(int(floor(g.y)), 0, h - 1)
			var c_idx := gy * w + gx
			if is_newly[c_idx] == 1:
				best_idx = c_idx
			else:
				var best_d := INF
				var target_cell := Vector2(float(gx), float(gy))
				for i in total:
					if is_newly[i] == 1 and int(region_grid[i]) == owner_id:
						var d := Vector2(float(i % w), float(i / w)).distance_squared_to(target_cell)
						if d < best_d:
							best_d = d
							best_idx = i
		if best_idx < 0:
			for i in total:
				if is_newly[i] == 1 and int(region_grid[i]) == owner_id:
					best_idx = i
					break
		if best_idx >= 0 and dist[best_idx] < 0:
			dist[best_idx] = 0
			queue.append(best_idx)
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var cx := cur % w
		var cy := cur / w
		var next_d := dist[cur] + 1
		for ni: int in [cur - 1 if cx > 0 else -1, cur + 1 if cx + 1 < w else -1, cur - w if cy > 0 else -1, cur + w if cy + 1 < h else -1]:
			if ni >= 0 and is_newly[ni] == 1 and dist[ni] < 0:
				dist[ni] = next_d
				queue.append(ni)
	var player_cell := (Layout.world_to_pixels(Vector2(feet.x, feet.z)) / Layout.MAP_SIZE) * Vector2(w, h)
	var scores := PackedFloat32Array()
	scores.resize(total)
	var min_score := INF
	var max_score := -INF
	for i in total:
		if is_newly[i] == 0:
			continue
		var hop := float(maxi(0, dist[i]))
		var cell := Vector2(float(i % w) + 0.5, float(i / w) + 0.5)
		var sc := hop + 0.35 * cell.distance_to(player_cell)
		scores[i] = sc
		min_score = minf(min_score, sc)
		max_score = maxf(max_score, sc)
	var span := maxf(0.001, max_score - min_score)
	var arrivals := PackedByteArray()
	arrivals.resize(total)
	arrivals.fill(255)
	for i in total:
		if is_newly[i] == 1:
			var norm := clampf((scores[i] - min_score) / span, 0.0, 1.0)
			arrivals[i] = clampi(roundi(norm * 245.0), 0, 245)
	var data := PackedByteArray()
	data.resize(total * 3)
	for y in h:
		for x in w:
			var i := y * w + x
			var o := i * 3
			if _committed_open[i] == 1:
				data[o] = 255
				data[o + 1] = 255
				data[o + 2] = 0
			elif is_newly[i] == 1:
				data[o] = 0
				data[o + 1] = 255
				data[o + 2] = arrivals[i]
			else:
				var locked_b := 255
				if x > 0 and is_newly[i - 1] == 1: locked_b = mini(locked_b, int(arrivals[i - 1]))
				if x + 1 < w and is_newly[i + 1] == 1: locked_b = mini(locked_b, int(arrivals[i + 1]))
				if y > 0 and is_newly[i - w] == 1: locked_b = mini(locked_b, int(arrivals[i - w]))
				if y + 1 < h and is_newly[i + w] == 1: locked_b = mini(locked_b, int(arrivals[i + w]))
				data[o] = 0
				data[o + 1] = 0
				data[o + 2] = locked_b
	var image := Image.create_from_data(w, h, false, Image.FORMAT_RGB8, data)
	if access_mask == null:
		access_mask = ImageTexture.create_from_image(image)
	else:
		access_mask.update(image)
	if not _revealing:
		_reveal_elapsed = 0.0
		reveal_progress = 0.0
		_revealing = true
		set_process(true)
	else:
		_reveal_elapsed = minf(_reveal_elapsed, 0.08)
	_sync_reveal_uniform()
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_reveal_emit_ms >= 250:
		_last_reveal_emit_ms = now_ms
		region_revealed.emit()

func _process(delta: float) -> void:
	if not _revealing:
		set_process(false)
		return
	_reveal_elapsed += delta
	var t := clampf(_reveal_elapsed / REVEAL_DURATION, 0.0, 1.0)
	reveal_progress = 1.0 - pow(1.0 - t, 1.85)
	_sync_reveal_uniform()
	if t >= 1.0:
		_committed_open = _target_open.duplicate()
		_revealing = false
		reveal_progress = 1.0
		set_process(false)
		_write_steady_access_mask(_committed_open)
		_sync_reveal_uniform()

func region_at(at: Vector2) -> int:
	return _owner_at_pixel(Layout.world_to_pixels(at))

# Some main-story clears open the surrounding terrain before the optional camp is discovered.
func _region_open(owner: int) -> bool:
	return owner in open_ground or owner in unlocked

func point_unlocked(at: Vector2) -> bool:
	return not campaign_map or _region_open(region_at(at))

func update_camp_preview(i: int) -> void:
	if not campaign_map or i < 0 or i >= camp_pixels.size(): return
	preview_index = i
	var sites = preload("res://scripts/valley/ValleyVigilSites.gd")
	var hard := challenge_button.button_pressed
	var id: String = sites.oath_for(i,hard)
	var line := str(destinations[i])
	var is_side_camp := destinations.size() >= 9 and i >= destinations.size() - 3
	if i not in unlocked:
		if i in explored:
			line += "　·　曾经到访"
		elif is_side_camp and sites.SIDE_CLUES.has(i):
			var src_i: int = int(sites.SIDE_CLUES[i][0])
			var src_name: String = str(sites.CAMPS[src_i].title)
			line += "　·　隐藏支线（守成「%s」后可探访）" % src_name
		elif i > 0 and i < sites.MAIN_COUNT:
			line += "　·　未解锁（先守成第 %d 站「%s」）" % [i, str(sites.CAMPS[i - 1].title)]
		else:
			line += "　·　尚未点亮"
	elif not travel_available:
		line += "　·　白天自由行动时可前往"
	elif hard and i not in challenges:
		line += "　·　先在普通难度守住这座营火"
	elif hard:
		line += "　·　" + sites.challenge_title(i)
	var reward := ""
	if hard and i in challenges and not id.is_empty():
		reward = "达成目标可铸誓言「" + str(Oaths.OATHS[id].title) + "」"
	elif not hard and i not in cleared:
		reward = "初次守住西路烽火，可在旧碑上立下第一道誓言。" if i == 0 else ("首通誓言　" + str(Oaths.OATHS[id].title) if not id.is_empty() else "")
	elif not hard and i in cleared:
		reward = "再守一夜可得余烬和骨材"
	camp_preview.text = line + ("\n" + reward if not reward.is_empty() else "")

func _position_button(i: int) -> void:
	var button := camp_buttons[i]
	var pin := map_pin(i)
	var frame := atlas_rect()
	button.visible = map_open and is_layer_visible("camps") and frame.grow(-8.).has_point(pin)
	if not button.visible: return
	if campaign_map and i >= destinations.size()-3 and i not in unlocked and i not in explored:
		button.hide()
		return
	var x := pin.x + 11.
	if x + button.size.x > frame.end.x or (destinations.size() >= 9 and i == 1):
		x = pin.x - button.size.x - 11.
	button.position = Vector2(clampf(x,frame.position.x,frame.end.x-button.size.x),clampf(pin.y-button.size.y*.5,frame.position.y,frame.end.y-button.size.y))
	button.disabled = campaign_map and (not travel_available or i not in unlocked or (challenge_button.button_pressed and i not in challenges))
	var locked_tip := "曾到访 · 本次远征尚未点亮" if i in explored else ("先守成「%s」后点亮" % str(destinations[i - 1]) if (i > 0 and i < destinations.size() - 3) else "沿主路守成后点亮")
	button.tooltip_text = "白天自由行动时可前往" if not travel_available else (locked_tip if button.disabled else ("前往营火" if campaign_map else "标记路线"))
	if campaign_map and travel_available and i in unlocked and challenge_button.button_pressed:
		button.tooltip_text = "前往营火，按 Enter 挑战困难守夜" if i in challenges else "先在普通难度守住这座营火"
	button.add_theme_color_override("font_disabled_color", Color("#c5c0b4") if i in explored else Color("#928e84"))

func _choose_camp(i: int) -> void:
	if not campaign_map:
		set_destination(i)
	elif i in unlocked and (not challenge_button.button_pressed or i in challenges):
		travel_requested.emit(i,challenge_button.button_pressed)

func _redraw_maps() -> void:
	queue_redraw()
	atlas_ink.queue_redraw()

func _atlas_screen_to_world(at: Vector2) -> Vector2:
	var frame := atlas_rect()
	var uv := atlas_center + (at - frame.get_center()) / (frame.size * atlas_zoom)
	return Layout.pixels_to_world(uv * Layout.MAP_SIZE)

func _apply_atlas_zoom_gesture(event: InputEvent, at: Vector2) -> bool:
	if event is InputEventMagnifyGesture:
		var factor := clampf(event.factor, 0.25, 4.0)
		if not is_equal_approx(factor, 1.0):
			zoom_at(at, factor)
			return true
	elif event is InputEventPanGesture:
		var dy := clampf(event.delta.y, -6.0, 6.0)
		if absf(dy) > 0.001:
			zoom_at(at, pow(1.35, -dy * PAN_ZOOM_SCALE))
			return true
	return false

func handle_map_gesture(event: InputEvent) -> bool:
	if not map_open:
		return false
	if not (event is InputEventMagnifyGesture or event is InputEventPanGesture):
		return false
	if is_instance_valid(atlas_sidebar) and atlas_sidebar.visible and atlas_sidebar.get_global_rect().has_point(event.position):
		return false
	var frame := atlas_rect()
	var local_pos: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	local_pos = local_pos.clamp(frame.position, frame.end)
	return _apply_atlas_zoom_gesture(event, local_pos)

func _atlas_input(event: InputEvent) -> void:
	var frame := atlas_rect()
	if event is InputEventMagnifyGesture or event is InputEventPanGesture:
		if _apply_atlas_zoom_gesture(event, frame.position + event.position):
			atlas_ink.accept_event()
		return
	if event is InputEventMouseButton:
		var at: Vector2 = frame.position + event.position
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_at(at, pow(1.35 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1./1.35,maxf(0.15,event.factor)))
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and event.double_click and campaign_map:
				dragging = false
				if not travel_available:
					camp_preview.text = "仅白天自由行动时可传送"
				else:
					if teleport_unlocked:
						var wxz := _atlas_screen_to_world(at)
						if point_unlocked(wxz):
							teleport_requested.emit(wxz)
						else:
							camp_preview.text = "该处尚未解锁，仅已点亮区域可双击传送"
					else:
						camp_preview.text = "守住第三座营火「灰炭窑场」后解锁大地图双击自由传送"
			elif event.pressed:
				dragging = true
				drag_distance = 0.
			else:
				if dragging and drag_distance < 4. and is_layer_visible("camps"):
					for i in camp_ids.size():
						if camp_buttons[i].visible and not camp_buttons[i].disabled and (at.distance_to(map_pin(i)) < 14. or camp_buttons[i].get_rect().has_point(at)):
							_choose_camp(i)
							break
				dragging = false
		atlas_ink.accept_event()
	elif event is InputEventMouseMotion and dragging:
		drag_distance += event.relative.length()
		atlas_center -= event.relative / frame.size / atlas_zoom
		_update_atlas_window()
		atlas_ink.accept_event()

func handle_map_key(key: Key) -> bool:
	match key:
		KEY_W: atlas_center.y -= .06 / atlas_zoom
		KEY_S: atlas_center.y += .06 / atlas_zoom
		KEY_A: atlas_center.x -= .06 / atlas_zoom
		KEY_D: atlas_center.x += .06 / atlas_zoom
		KEY_EQUAL, KEY_KP_ADD:
			zoom_at(atlas_rect().get_center(), 1.35)
			return true
		KEY_MINUS, KEY_KP_SUBTRACT:
			zoom_at(atlas_rect().get_center(), 1. / 1.35)
			return true
		_: return false
	_update_atlas_window()
	return true

func zoom_at(at: Vector2, factor: float) -> void:
	var frame := atlas_rect()
	var offset := (at-frame.get_center()) / frame.size
	var fixed_uv := atlas_center + offset / atlas_zoom
	var previous := atlas_zoom
	atlas_zoom = clampf(atlas_zoom*factor,1.,8.)
	if not is_equal_approx(previous, atlas_zoom):
		zoom_changed.emit()
	atlas_center = fixed_uv - offset / atlas_zoom
	_update_atlas_window()

func _update_atlas_window() -> void:
	var half := Vector2.ONE * .5 / atlas_zoom
	atlas_center = atlas_center.clamp(half,Vector2.ONE-half)
	atlas_style.set_shader_parameter("map_center",atlas_center)
	atlas_style.set_shader_parameter("map_span",Vector2.ONE/atlas_zoom)
	zoom_label.text = "%d%%" % roundi(atlas_zoom*100.)
	last_size = Vector2.ZERO
	update_position(feet,map_open,player_heading)
	_redraw_maps()

func toggle_filter(key: String) -> void:
	key = _filter_group(key)
	if not map_filters.has(key): return
	map_filters[key] = not bool(map_filters.get(key, true))
	_refresh_sidebar_buttons()
	_redraw_maps()
	filters_changed.emit()

func set_all_filters(on: bool) -> void:
	for k in map_filters.keys():
		map_filters[k] = on
	_refresh_sidebar_buttons()
	_redraw_maps()
	filters_changed.emit()

func set_focus_filters() -> void:
	for k in map_filters.keys():
		map_filters[k] = k in ["tracked", "camps"]
	_refresh_sidebar_buttons()
	_redraw_maps()
	filters_changed.emit()

static func _filter_group(key: String) -> String:
	match key:
		"guide", "parts", "supplies": return "tracked"
		"fixtures": return "camps"
	return key

func is_layer_visible(key: String) -> bool:
	return bool(map_filters.get(_filter_group(key), true))

static func tracked_style(kind: String) -> Dictionary:
	match kind:
		"embers":
			return {"color": Color("#ff8b38"), "halo": Color("#ff8b3868"), "text": Color("#ffd0a0"), "short": "焰"}
		"bone":
			return {"color": Color("#f7f4e9"), "halo": Color("#ffffff60"), "text": Color("#ffffff"), "short": "骨"}
		"part":
			return {"color": Color("#ffe05c"), "halo": Color("#ffe05c68"), "text": Color("#fff2a8"), "short": "件"}
		_:
			return {"color": Color("#6ef2d6"), "halo": Color("#6ef2d655"), "text": Color("#b8fff0"), "short": ""}

func set_map_texture(terrain: Texture2D) -> void:
	atlas_style.set_shader_parameter("atlas",terrain)
	atlas_style.set_shader_parameter("map_ready",true)

func has_loot_focus() -> bool:
	for item: Dictionary in tracked_materials:
		if str(item.get("kind", "guide")) in ["bone", "embers", "part"]:
			return true
	return false

func set_tracked_materials(points: Array[Dictionary]) -> void:
	tracked_materials = points
	_redraw_maps()

func set_giant_pois(items: Array[Dictionary]) -> void:
	giant_pois = items
	_redraw_maps()

func set_living_pois(items: Array[Dictionary]) -> void:
	living_pois = items
	_redraw_maps()

func build_network(starts: Array) -> void:
	var routes := Layout.routes().duplicate()
	routes.append(Layout.keep_approach())
	if destinations.size()>=9:
		var bones := PackedVector2Array()
		for point: Array in VIGIL_APPROACH.data.routes[0]:
			bones.append(Vector2(point[0],point[1]))
		routes.append(bones)
	var ids: Array[PackedInt64Array] = []
	for i in routes.size():
		var trail: PackedVector2Array = routes[i]
		var nodes := PackedInt64Array()
		for j in trail.size():
			var at := Layout.pixels_to_world(trail[j])
			var point := Vector3(at.x, Relief.height_at(at), at.y)
			var id := network.get_available_point_id()
			network.add_point(id, point)
			if j > 0:
				network.connect_points(nodes[-1],id)
			nodes.append(id)
		ids.append(nodes)
	# A camera bearing must stay on the occupied deck at the stacked crossing.
	fit_deck(ids[3],30,68,Vector2(1118,411),Vector2(931,249),.72)
	fit_deck(ids[1],40,51,Vector2(658,584),Vector2(750,583),.17)
	fit_deck(ids[8],13,19,Vector2(1083,421),Vector2(1080,371),.055,true)
	for road in ids:
		for j in range(1,road.size()):
			var a := network.get_point_position(road[j-1])
			var b := network.get_point_position(road[j])
			var count := ceili(a.distance_to(b) / 1.3)
			if count < 2:
				continue
			network.disconnect_points(road[j-1],road[j])
			var previous := road[j-1]
			for k in range(1,count):
				var id := network.get_available_point_id()
				network.add_point(id,a.lerp(b,float(k)/count))
				network.connect_points(previous,id)
				previous = id
			network.connect_points(previous,road[j])
	# Only surveyed junctions join tracks. Coincident XY positions on different
	# decks must remain independent even when the atlas is viewed directly above.
	for link in [[0,67,1,0],[0,67,4,0],[0,14,6,0],[1,-1,2,0],[2,-1,3,0],
		[3,-1,10,0],[4,-1,3,68],[5,0,4,66],[6,-1,1,90],[7,0,6,33],
		[8,0,3,15],[8,-1,9,0],[9,-1,3,28],[11,0,2,0],[11,-1,3,8]]:
		network.connect_points(ids[link[0]][link[1]], ids[link[2]][link[3]])
	if ids.size()>12:
		network.connect_points(ids[6][0],ids[12][0])
	if destinations.size() >= 9:
		_add_loop_connectors()
	for p: Vector2 in starts:
		var xz := Layout.pixels_to_world(p)
		camp_ids.append(network.get_closest_point(Vector3(xz.x,Relief.height_at(xz),xz.y)))

func _add_loop_connectors() -> void:
	# 4 overland 2nd-tier loop trails (回环 A/B/C/D) eliminating dead-end spurs in campaign mode.
	var loops := [
		[Vector2(260,753), Vector2(276,705), Vector2(292,668), Vector2(304,653)], # 回环 A: 巨骨猎场 -> 灰炭窑场
		[Vector2(474,904), Vector2(442,866), Vector2(413,819)],                   # 回环 B: 废渡口 -> 锈剑营火
		[Vector2(391,136), Vector2(412,248), Vector2(418,362), Vector2(412,456)], # 回环 C: 旧烽火台 -> 风口驿营
		[Vector2(1123,114), Vector2(1042,158), Vector2(968,196), Vector2(909,219)] # 回环 D: 雪盆孤碑 -> 北墙烽台
	]
	loop_trails.clear()
	for pts: Array in loops:
		var poly := PackedVector3Array()
		var prev_id := -1
		var ok := true
		for i in pts.size():
			var xz := Layout.pixels_to_world(pts[i])
			var pt := Vector3(xz.x, Relief.height_at(xz), xz.y)
			if i > 0 and crosses_deep_water(poly[-1], pt):
				ok = false
				break
			poly.append(pt)
		if not ok or poly.size() < 2:
			continue
		loop_trails.append(poly)
		var start_anchor := network.get_closest_point(poly[0])
		var end_anchor := network.get_closest_point(poly[-1])
		prev_id = start_anchor
		for i in range(1, poly.size() - 1):
			var nid := network.get_available_point_id()
			network.add_point(nid, poly[i], 4.5)
			network.connect_points(prev_id, nid)
			prev_id = nid
		if prev_id != end_anchor:
			network.connect_points(prev_id, end_anchor)

func fit_deck(ids: PackedInt64Array, first: int, last: int, south_px: Vector2, north_px: Vector2, crown: float, gallery := false) -> void:
	var south := Layout.pixels_to_world(south_px)
	var north := Layout.pixels_to_world(north_px)
	var h0 := Relief.height_at(south) + .035
	var h1 := Relief.height_at(north) + .035
	if gallery:
		h0 = maxf(h0, Relief.water_height_at(south) + .69)
		h1 = maxf(h1, Relief.water_height_at(north) + .69)
	var stations := PackedFloat32Array([0.])
	for j in range(first,last):
		var a := network.get_point_position(ids[j])
		var b := network.get_point_position(ids[j+1])
		stations.append(stations[-1] + Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z)))
	for j in range(first,last+1):
		var t := stations[j-first] / stations[-1]
		var point := network.get_point_position(ids[j])
		point.y = lerpf(h0,h1,t) + crown * sin(t*PI)
		network.set_point_position(ids[j],point)

func set_lesson(point: Vector3, title: String) -> void:
	lesson_target = point
	lesson_title = title
	itinerary.clear()
	last_survey = Vector3.INF
	update_position(feet,map_open)

func set_destination(index: int) -> void:
	destination = index
	arrived = false
	itinerary.clear()
	last_survey = Vector3.INF
	if camera:
		update_position(feet,map_open)

func update_position(here: Vector3, overview: bool, facing := PI) -> void:
	var moved := feet.distance_squared_to(here) > .00001
	var turned := absf(angle_difference(player_heading, facing)) > 0.02
	feet = here
	player_heading = facing
	var view_changed := map_open != overview
	map_open = overview
	if view_changed:
		atlas_backdrop.visible = map_open
		atlas_ink.visible = map_open
		dragging = false
		for button in camp_buttons:
			button.visible = map_open and is_layer_visible("camps")
		bearing.visible = not map_open
		close_button.visible = map_open
		if is_instance_valid(atlas_sidebar):
			atlas_sidebar.visible = map_open
	var refresh := view_changed or last_survey.distance_squared_to(here) > .55
	if not refresh and last_size == size and (map_open and not turned or not map_open and not moved):
		return
	last_size = size
	if refresh:
		last_survey = here
		update_itinerary(here)
		route_revision += 1
		var distance := 0.0
		var previous := here
		next_turn = here
		for point in itinerary:
			var segment := previous.distance_to(point)
			if distance < 5.0:
				next_turn = previous.lerp(point,clampf((5.0-distance)/maxf(.001,segment),0.,1.))
			distance += segment
			previous = point
		arrived = distance < (1.2 if lesson_target.is_finite() else 3.5)
		if arrived:
			bearing.text = "已到达  " + destinations[destination]
		else:
			bearing.text = "%s  ·  %d 米" % [destinations[destination],ceili(distance)]
	if lesson_target.is_finite():
		bearing.text = "脚边" if feet.distance_to(lesson_target) < 2.5 else "前方 %d 米" % roundi(feet.distance_to(lesson_target))
	if map_open:
		var frame := atlas_rect()
		atlas_face.position = frame.position
		atlas_face.size = frame.size
		atlas_ink.position = frame.position
		atlas_ink.size = frame.size
		close_button.position = Vector2(size.x-92.,13.)
		if is_instance_valid(atlas_sidebar):
			atlas_sidebar.position = Vector2(frame.end.x + 18.0, frame.position.y)
			atlas_sidebar.size = Vector2(SIDEBAR_W, frame.size.y)
		atlas_line.clear()
		if lesson_target.is_finite(): atlas_line.append(project_atlas(here))
		for point in itinerary:
			atlas_line.append(project_atlas(point))
		for i in camp_ids.size():
			var button := camp_buttons[i]
			_position_button(i)
			var camp_tint := Color("#a8d0c4") if destinations.size()>=9 and i>=destinations.size()-3 else CAMP
			button.add_theme_color_override("font_color", GOLD if i == destination else camp_tint)
	else:
		pointer_angle = (camera.unproject_position(next_turn)-camera.unproject_position(here)).angle()
	_redraw_maps()

func crosses_deep_water(here: Vector3, entry: Vector3) -> bool:
	var foot := Vector2(here.x,here.z)
	var road := Vector2(entry.x,entry.z)
	var gap := foot.distance_to(road)
	# The surveyed tread includes bridges and constructed fords. Test only
	# the unsurveyed overland connection when the player has left the road.
	if gap <= 3.5:
		return false
	var samples := ceili(gap/.55)
	for i in range(1,samples+1):
		var at := foot.lerp(road,float(i)/samples)
		var surface := Water.surface_at(at)
		if surface != -INF and surface-Relief.height_at(at) > Water.WADE_LIMIT:
			return true
	return false

func update_itinerary(here: Vector3) -> void:
	if lesson_target.is_finite():
		itinerary.clear()
		if here.distance_to(lesson_target) > 7.:
			itinerary = network.get_point_path(network.get_closest_point(here),network.get_closest_point(lesson_target))
		itinerary.append(lesson_target)
		return
	# Stay on the chosen fork while the walker is still on its tread. Both
	# branches can be nearer than a stride beside the gallery approach.
	var best := -1
	var nearest := 2.3 * 2.3
	for i in itinerary.size():
		var d := itinerary[i].distance_squared_to(here)
		if d < nearest:
			best = i
			nearest = d
	if best < 0:
		itinerary = network.get_point_path(network.get_closest_point(here),camp_ids[destination])
	elif best > 0:
		itinerary = itinerary.slice(best)

# Project a short series of boot marks onto the terrain, following the same route as the atlas.
func draw_lesson_marks() -> void:
	var start := feet
	for stage in lesson_stops.size():
		var finish := lesson_stops[stage]
		var steps := clampi(ceili(start.distance_to(finish)/.85),1,200)
		for j in steps:
			var ground := start.lerp(finish,(j+.5)/steps)
			if ground.distance_squared_to(feet) > 40.*40.: continue
			ground.y = Relief.height_at(Vector2(ground.x,ground.z)) + .10
			if camera.is_position_behind(ground): continue
			var dot := camera.unproject_position(ground)
			draw_circle(dot,3.2 if stage == 0 else 2.3,INK,true,-1,true)
			draw_circle(dot,2.1 if stage == 0 else 1.35,GOLD if stage == 0 else Color("#cbbd9caa"),true,-1,true)
		start = finish

func map_pin(i: int) -> Vector2:
	var xz := Layout.pixels_to_world(camp_pixels[i])
	return project_atlas(Vector3(xz.x,0.,xz.y))

func atlas_rect() -> Rect2:
	# Reserve clean space on the right for the outside legend/filter sidebar so it NEVER covers any map content!
	var right_reserve := SIDEBAR_W + 38.0
	var available := Vector2(maxf(240.0, size.x - 32.0 - right_reserve), maxf(180.0, size.y - 105.0))
	var fit := minf(available.x / Layout.MAP_SIZE.x, available.y / Layout.MAP_SIZE.y)
	var extent := Layout.MAP_SIZE * maxf(.01, fit)
	var total_w := extent.x + 18.0 + SIDEBAR_W
	var left_x := maxf(24.0, (size.x - total_w) * 0.5)
	return Rect2(Vector2(left_x, 52.0 + (available.y - extent.y) * 0.5), extent)

func project_atlas(world: Vector3) -> Vector2:
	var uv := (Layout.world_to_pixels(Vector2(world.x,world.z))/Layout.MAP_SIZE).clamp(Vector2.ZERO,Vector2.ONE)
	var frame := atlas_rect()
	return frame.get_center() + (uv-atlas_center)*atlas_zoom*frame.size

func _draw() -> void:
	if not camera:
		return
	if map_open:
		draw_string(atlas_font,Vector2(24,34),"陨王河谷",HORIZONTAL_ALIGNMENT_LEFT,-1,23,CAMP)
		draw_string(atlas_font,Vector2(142,33),"WASD 平移 · + / − 缩放 · Tab 选营火 · Enter 前往 · Esc 返回" if campaign_map else "WASD 平移 · + / − 缩放 · Tab 选营地 · Enter 规划路线 · Esc 返回",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#cbb98b"))
		var frame := atlas_rect()
		draw_rect(frame.grow(1.5),Color("#a18a5c"),false,1.5)
		return
	if lesson_target.is_finite() and is_layer_visible("guide"):
		draw_lesson_marks()
	var center := Vector2(35,75)
	draw_circle(center,10.5,Color("#23312cd9"),true,-1,true)
	draw_arc(center,9.5,0.,TAU,32,Color("#acaa8b"),1.0,true)
	if arrived:
		draw_circle(center,3.,GOLD,true,-1,true)
	else:
		var arrow := PackedVector2Array()
		for local: Vector2 in [Vector2(7.2,0),Vector2(-4.7,-4.1),Vector2(-2.4,0),Vector2(-4.7,4.1)]:
			arrow.append(center + local.rotated(pointer_angle))
		draw_colored_polygon(arrow,GOLD)

func _draw_atlas() -> void:
	if not map_open: return
	var frame := atlas_rect()
	atlas_ink.draw_set_transform(-frame.position)
	for loop_poly: PackedVector3Array in loop_trails:
		var pts := PackedVector2Array()
		for k in loop_poly.size():
			pts.append(project_atlas(loop_poly[k]))
		if pts.size() > 1:
			atlas_ink.draw_polyline(pts, INK, 4.0, true)
			atlas_ink.draw_polyline(pts, Color("#66a6b8e6") if point_unlocked(Vector2(loop_poly[0].x,loop_poly[0].z)) else Color("#a6a69c88"), 2.0, true)
	if atlas_line.size() > 1 and not lesson_target.is_finite():
		atlas_ink.draw_polyline(atlas_line, INK,4.5,true)
		atlas_ink.draw_polyline(atlas_line, GOLD,2.,true)
	if is_layer_visible("giants"):
		for item: Dictionary in giant_pois:
			if bool(item.get("visited", false)):
				continue
			var wp: Vector2 = item.get("world", Vector2.ZERO)
			if not point_unlocked(wp): continue
			var gp := project_atlas(Vector3(wp.x, 0.0, wp.y))
			var is_war: bool = str(item.get("cat", "war")) == "war"
			var col := Color("#f2b65a") if is_war else Color("#6ed4bc")
			if is_war:
				var tri := PackedVector2Array([gp + Vector2(0, -5.2), gp + Vector2(4.9, 3.8), gp + Vector2(-4.9, 3.8)])
				atlas_ink.draw_colored_polygon(tri, col)
				tri.append(tri[0])
				atlas_ink.draw_polyline(tri, INK, 1.2, true)
			else:
				atlas_ink.draw_circle(gp, 4.3, col, true, -1, true)
				atlas_ink.draw_arc(gp, 4.5, 0.0, TAU, 16, INK, 1.2, true)
	for item: Dictionary in living_pois:
		if bool(item.get("done", false)):
			continue
		var kind := str(item.get("kind", "creature"))
		if kind == "npc" and not is_layer_visible("npc"):
			continue
		if kind == "npc_target" and not (is_layer_visible("npc") or is_layer_visible("tracked")):
			continue
		if kind == "creature" and not is_layer_visible("creatures"):
			continue
		if kind == "action" and not is_layer_visible("actions"):
			continue
		var wp: Vector2 = item.get("world", Vector2.ZERO)
		if not point_unlocked(wp): continue
		var lp := project_atlas(Vector3(wp.x, 0.0, wp.y))
		if kind == "npc":
			atlas_ink.draw_circle(lp, 5.4, Color("#f08eb6"), true, -1, true)
			atlas_ink.draw_arc(lp, 5.6, 0.0, TAU, 16, INK, 1.3, true)
			atlas_ink.draw_circle(lp, 2.1, Color("#fff2da"), true, -1, true)
		elif kind == "npc_target":
			var dia2 := PackedVector2Array([lp + Vector2(0, -6.2), lp + Vector2(6.2, 0), lp + Vector2(0, 6.2), lp + Vector2(-6.2, 0)])
			atlas_ink.draw_colored_polygon(dia2, Color("#ffe066"))
			dia2.append(dia2[0])
			atlas_ink.draw_polyline(dia2, INK, 1.3, true)
		elif kind == "creature":
			atlas_ink.draw_circle(lp, 3.1, Color("#6fe07c"), true, -1, true)
			atlas_ink.draw_arc(lp, 3.3, 0.0, TAU, 14, INK, 1.0, true)
		else:
			var sq := Rect2(lp - Vector2(2.8, 2.8), Vector2(5.6, 5.6))
			atlas_ink.draw_rect(sq, Color("#68d8f0"), true)
			atlas_ink.draw_rect(sq, INK, false, 1.0)
	if lesson_target.is_finite() and is_layer_visible("guide"): atlas_ink.draw_circle(project_atlas(lesson_target),3.,GOLD,true,-1,true)
	if is_layer_visible("guide"):
		draw_lesson_map(atlas_ink,project_atlas)
	if is_layer_visible("guide"):
		for item: Dictionary in local_markers:
			if item.layer != "side_clue": continue
			var p: Vector2 = item.world
			var at := project_atlas(Vector3(p.x, 0., p.y))
			atlas_ink.draw_circle(at, 10.5, Color("#ffd97a44"), true, -1, true)
			var dia := PackedVector2Array([at + Vector2(0, -6.5), at + Vector2(6.5, 0), at + Vector2(0, 6.5), at + Vector2(-6.5, 0)])
			atlas_ink.draw_colored_polygon(dia, Color("#ffd873"))
			dia.append(dia[0])
			atlas_ink.draw_polyline(dia, INK, 1.4, true)
			atlas_ink.draw_string(atlas_font, at + Vector2(-3.2, 3.2), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)
			var c_label := str(item.get("label", ""))
			if not c_label.is_empty():
				atlas_ink.draw_string(atlas_font, at + Vector2(10.0, 4.0), c_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#ffe9a6"))
	if atlas_zoom >= 1.6:
		var loot_focus := has_loot_focus()
		for item: Dictionary in local_markers:
			if item.layer == "side_clue": continue
			if not loot_marker_alive(item): continue
			if loot_focus and item.layer in ["supplies", "parts"]: continue
			if not is_layer_visible(item.layer): continue
			var p: Vector2 = item.world
			var at := project_atlas(Vector3(p.x,0.,p.y))
			draw_local_marker(atlas_ink,at,item.layer)
	var me := project_atlas(feet)
	var occupied_rects: Array[Rect2] = [Rect2(me - Vector2(18, 30), Vector2(36, 46))]
	if is_layer_visible("camps"):
		for i in camp_ids.size():
			var is_side := destinations.size() >= 9 and i >= destinations.size() - 3
			if not camp_buttons[i].visible:
				if campaign_map and is_side and i not in unlocked and i not in explored:
					var m_at := map_pin(i)
					if atlas_rect().grow(-8.).has_point(m_at):
						atlas_ink.draw_circle(m_at, 8.0, Color("#1c191499"), true, -1, true)
						atlas_ink.draw_arc(m_at, 7.6, 0., TAU, 18, Color("#d4b46ab0"), 1.5, true)
						atlas_ink.draw_string(atlas_font, m_at + Vector2(-3.5, 4.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#ffe39a"))
				continue
			var at := map_pin(i)
			var is_boss := destinations.size() >= 9 and i in BOSS_CAMP_INDICES
			var ring_col := GOLD if i == destination else (Color("#ffcf70") if is_boss else (Color("#9ad6c8") if is_side else CAMP))
			if campaign_map and i not in unlocked: ring_col = Color("#9e9a90")
			if is_boss:
				atlas_ink.draw_circle(at, 13.0, Color("#ffb94a36"), true, -1, true)
				atlas_ink.draw_circle(at, 9.6, INK, true, -1, true)
				atlas_ink.draw_arc(at, 9.2, 0., TAU, 28, ring_col, 2.2, true)
				atlas_ink.draw_arc(at, 6.0, 0., TAU, 20, ring_col, 1.3, true)
				atlas_ink.draw_circle(at, 3.2, ring_col, true, -1, true)
				for k in 4:
					var dir := Vector2.from_angle(float(k) * PI * 0.5)
					atlas_ink.draw_line(at + dir * 9.5, at + dir * 13.2, ring_col, 1.5, true)
			else:
				atlas_ink.draw_circle(at, 7.2, INK, true, -1, true)
				atlas_ink.draw_arc(at, 6.8, 0., TAU, 24, ring_col, 1.8, true)
				atlas_ink.draw_circle(at, 2.8 if i == destination else 2.2, ring_col, true, -1, true)
			if i < camp_buttons.size() and camp_buttons[i].visible:
				var b := camp_buttons[i]
				occupied_rects.append(Rect2(b.position - Vector2(4, 2), b.size + Vector2(8, 4)))
	if is_layer_visible("tracked") or is_layer_visible("guide"):
		for item: Dictionary in tracked_materials:
			var wp: Vector2 = item.get("world", Vector2.ZERO)
			if not marker_visible(item): continue
			var mp := project_atlas(Vector3(wp.x, 0.0, wp.y))
			var st := tracked_style(str(item.get("kind", "guide")))
			atlas_ink.draw_circle(mp, 10.5, st.halo, true, -1, true)
			var dia := PackedVector2Array([mp + Vector2(0, -7.2), mp + Vector2(7.2, 0), mp + Vector2(0, 7.2), mp + Vector2(-7.2, 0)])
			atlas_ink.draw_colored_polygon(dia, st.color)
			dia.append(dia[0])
			atlas_ink.draw_polyline(dia, INK, 1.5, true)
			var short_g := str(st.short)
			if not short_g.is_empty():
				atlas_ink.draw_string(atlas_font, mp + Vector2(-4.5, 3.2), short_g, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK)
			var tag := str(item.get("label", ""))
			if not tag.is_empty():
				var tw := atlas_font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 6.0
				var th := 18.0
				var cands := [
					Vector2(mp.x + 10.0, mp.y - th * 0.5),
					Vector2(mp.x - tw - 10.0, mp.y - th * 0.5),
					Vector2(mp.x - tw * 0.5, mp.y + 10.0),
					Vector2(mp.x - tw * 0.5, mp.y - th - 10.0)
				]
				var chosen := Vector2(INF, INF)
				for pos: Vector2 in cands:
					var r := Rect2(pos, Vector2(tw, th))
					if not frame.encloses(r):
						continue
					var collides := false
					for occ: Rect2 in occupied_rects:
						if occ.intersects(r):
							collides = true
							break
					if not collides:
						chosen = pos
						occupied_rects.append(r)
						break
				if is_finite(chosen.x):
					atlas_ink.draw_rect(Rect2(chosen - Vector2(2, 1), Vector2(tw, th)), Color("#0f1917cc"), true)
					atlas_ink.draw_string(atlas_font, chosen + Vector2(2, 13), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, st.text)
	# Bold unmistakable Player Arrow + Halo + "你" badge on Full Atlas
	atlas_ink.draw_circle(me, 14.0, Color("#fff3c244"), true, -1, true)
	atlas_ink.draw_arc(me, 12.5, 0.0, TAU, 28, Color("#ffe392"), 1.8, true)
	var p_arrow := PackedVector2Array()
	for pt: Vector2 in [Vector2(0, -10.5), Vector2(7.5, 7.0), Vector2(0, 3.2), Vector2(-7.5, 7.0)]:
		p_arrow.append(me + pt.rotated(PI - player_heading))
	atlas_ink.draw_colored_polygon(p_arrow, Color("#ffffff"))
	p_arrow.append(p_arrow[0])
	atlas_ink.draw_polyline(p_arrow, INK, 1.8, true)
	atlas_ink.draw_string(atlas_font, me + Vector2(-7, -15), "你", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#ffffff"))


static func loot_marker_alive(item: Dictionary) -> bool:
	if item.has("_slot"):
		var slot = item._slot
		if slot != null and int(slot.level) >= 3 and float(slot.health) >= float(slot.max_health) - 0.05:
			return false
	if item.has("_pickup"):
		var p: Dictionary = item._pickup
		if p.is_empty() or not bool(p.get("available", false)) or not is_instance_valid(p.get("node")):
			return false
		var k := str(item.get("kind", ""))
		if k == "bone" and int(p.get("bone", 0)) <= 0:
			return false
		if k == "embers" and int(p.get("embers", 0)) <= 0:
			return false
		if str(item.get("layer", "")) == "supplies" and int(p.get("bone", 0)) <= 0 and int(p.get("embers", 0)) <= 0:
			return false
	if item.has("_relic"):
		var r: Dictionary = item._relic
		if r.is_empty() or bool(r.get("collected", false)):
			return false
		var k2 := str(item.get("kind", ""))
		if k2 == "bone" and int(r.get("bone", 0)) <= 0:
			return false
		if k2 == "embers" and int(r.get("embers", 0)) <= 0:
			return false
	return true

func marker_visible(item: Dictionary) -> bool:
	return loot_marker_alive(item) and is_layer_visible("guide" if item.kind == "guide" else "tracked") and point_unlocked(item.world)

static func draw_local_marker(canvas: Control, at: Vector2, layer: String) -> void:
	var col := GOLD if layer == "fixtures" else Color("#fff6e2")
	canvas.draw_circle(at,4.5,INK,true,-1,true)
	if layer == "supplies":
		canvas.draw_circle(at,2.6,col,true,-1,true)
	else:
		var diamond := PackedVector2Array([at+Vector2.UP*4.,at+Vector2.RIGHT*4.,at+Vector2.DOWN*4.,at+Vector2.LEFT*4.,at+Vector2.UP*4.])
		if layer == "fixtures": canvas.draw_colored_polygon(diamond.slice(0,4),col)
		else: canvas.draw_polyline(diamond,col,1.5,true)

func draw_lesson_map(canvas: Control, project: Callable, circle_center := Vector2.INF, radius := 0.) -> void:
	if lesson_stops.is_empty(): return
	var start := feet
	for stage in lesson_stops.size():
		var finish := lesson_stops[stage]
		var a: Vector2 = project.call(start)
		var b: Vector2 = project.call(finish)
		var count := maxi(1,ceili(a.distance_to(b)/7.))
		var ink := Color("#ffdc94") if stage == 0 else Color("#e0d4ae95")
		for j in count:
			var x := a.lerp(b,float(j)/count)
			var y := a.lerp(b,(j+.50)/count)
			if circle_center.is_finite() and (x.distance_to(circle_center)>radius or y.distance_to(circle_center)>radius): continue
			canvas.draw_line(x,y,INK,3.3 if stage == 0 else 2.2,true)
			canvas.draw_line(x,y,ink,2.0 if stage == 0 else 1.2,true)
		start = finish
