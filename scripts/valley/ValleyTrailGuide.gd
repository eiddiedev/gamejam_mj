extends Control

signal close_requested
signal filters_changed

## Field bearings and the atlas ink follow the same surveyed, walkable roads.
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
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
var approach_blocked := false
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
var map_filters: Dictionary = {"tracked": true, "camps": true, "npc": true, "giants": true, "creatures": true, "actions": true}
var atlas_sidebar: Panel
var _sidebar_buttons: Dictionary = {}
var atlas_backdrop := ColorRect.new()
var atlas_face := ColorRect.new()
var atlas_style := ShaderMaterial.new()

const SIDEBAR_W := 268.0
const BOSS_CAMP_INDICES := [1, 3, 5, 7]
const FILTER_ROWS := [
	{"key":"tracked","label":"追踪目标 / 缺料","color":Color("#ff8b38"),"glyph":"◆"},
	{"key":"camps","label":"T1/T2 营地烽火（大标）","color":Color("#e7c875"),"glyph":"◎"},
	{"key":"npc","label":"T3 友善 NPC（中标）","color":Color("#f08eb6"),"glyph":"●"},
	{"key":"giants","label":"T3 巨裔遗物（中标）","color":Color("#6ed4bc"),"glyph":"▲"},
	{"key":"creatures","label":"T4 友善生灵（小标）","color":Color("#6fe07c"),"glyph":"●"},
	{"key":"actions","label":"T4 可劈/跳台（小标）","color":Color("#68d8f0"),"glyph":"■"}
]

func setup(field_camera: Camera3D, starts: Array, font: Font, titles: Array = []) -> void:
	camera = field_camera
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
	atlas_backdrop.add_child(preload("res://scripts/campaign/FolioSurface.gd").new())
	atlas_backdrop.add_child(atlas_face)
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
		button.pressed.connect(set_destination.bind(i))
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

	var box := VBoxContainer.new()
	box.position = Vector2(12, 10)
	box.size = Vector2(SIDEBAR_W - 24.0, 580.0)
	box.add_theme_constant_override("separation", 6)
	atlas_sidebar.add_child(box)

	var head := Label.new()
	head.text = "图例与图标筛选"
	head.add_theme_font_override("font", atlas_font)
	head.add_theme_font_size_override("font_size", 16)
	head.add_theme_color_override("font_color", GOLD)
	box.add_child(head)

	var sub := Label.new()
	sub.text = "点击可开关显示 · 已完成自动隐去"
	sub.add_theme_font_override("font", atlas_font)
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color("#b8c2b5"))
	box.add_child(sub)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	box.add_child(preset_row)
	var btn_all := _make_sidebar_btn("全部显示", Color("#e7c875"), func(): set_all_filters(true))
	btn_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_row.add_child(btn_all)
	var btn_focus := _make_sidebar_btn("仅看目标/营地", Color("#ff9c54"), func(): set_focus_filters())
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

	var res_head := Label.new()
	res_head.text = "缺料追踪色码（一眼区分）"
	res_head.add_theme_font_override("font", atlas_font)
	res_head.add_theme_font_size_override("font_size", 14)
	res_head.add_theme_color_override("font_color", GOLD)
	box.add_child(res_head)

	for spec in [
		["◆ 橙「焰」  余烬（火盆/添火）", Color("#ff9c54")],
		["◆ 白「骨」  骨材（围栏/弩床）", Color("#f7f4e9")],
		["◆ 金「件」  专属零件 / 委托目标", Color("#ffe066")],
		["◆ 青菱形    新手引导目标", Color("#7bf2da")],
		["── 金实线   一级主路（5角色宽）", Color("#e7c875")],
		["── 青实线   二级支路回环（3角色宽）", Color("#8fd0e0")],
		["▲ 白箭头    你的位置与朝向", Color("#ffffff")]
	]:
		var lbl := Label.new()
		lbl.text = str(spec[0])
		lbl.add_theme_font_override("font", atlas_font)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", spec[1])
		box.add_child(lbl)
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

func _refresh_sidebar_buttons() -> void:
	for row: Dictionary in FILTER_ROWS:
		var k := str(row.key)
		var btn: Button = _sidebar_buttons.get(k)
		if btn == null:
			continue
		var on: bool = bool(map_filters.get(k, true))
		btn.text = "%s %s  %s" % ["[开]" if on else "[关]", str(row.glyph), str(row.label)]
		btn.add_theme_color_override("font_color", row.color if on else Color("#6e7a74"))
	for i in camp_buttons.size():
		camp_buttons[i].visible = map_open and bool(map_filters.get("camps", true))

func toggle_filter(key: String) -> void:
	map_filters[key] = not bool(map_filters.get(key, true))
	_refresh_sidebar_buttons()
	queue_redraw()
	filters_changed.emit()

func set_all_filters(on: bool) -> void:
	for k in map_filters.keys():
		map_filters[k] = on
	_refresh_sidebar_buttons()
	queue_redraw()
	filters_changed.emit()

func set_focus_filters() -> void:
	for k in map_filters.keys():
		map_filters[k] = k in ["tracked", "camps"]
	_refresh_sidebar_buttons()
	queue_redraw()
	filters_changed.emit()

func is_layer_visible(key: String) -> bool:
	return bool(map_filters.get(key, true))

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

func set_tracked_materials(points: Array[Dictionary]) -> void:
	tracked_materials = points
	queue_redraw()

func set_giant_pois(items: Array[Dictionary]) -> void:
	giant_pois = items
	queue_redraw()

func set_living_pois(items: Array[Dictionary]) -> void:
	living_pois = items
	queue_redraw()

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
	fit_deck(ids[3],28,68,Vector2(1117,423),Vector2(931,249),.72)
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
		[Vector2(468,906), Vector2(442,866), Vector2(413,819)],                   # 回环 B: 废渡口 -> 锈剑营火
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
		approach_blocked = crosses_deep_water(here,itinerary[0])
		if approach_blocked:
			next_turn = here
			bearing.text = "%s  ·  前方深水，沿岸找桥或浅滩" % destinations[destination]
		elif arrived:
			bearing.text = "已到达  " + destinations[destination]
		else:
			bearing.text = "%s  ·  %d 米" % [destinations[destination],ceili(distance)]
	if lesson_target.is_finite():
		bearing.text = lesson_title
	if map_open:
		var frame := atlas_rect()
		atlas_face.position = frame.position
		atlas_face.size = frame.size
		close_button.position = Vector2(size.x-92.,13.)
		if is_instance_valid(atlas_sidebar):
			atlas_sidebar.position = Vector2(frame.end.x + 18.0, frame.position.y)
			atlas_sidebar.size = Vector2(SIDEBAR_W, maxf(470.0, frame.size.y))
		atlas_line.clear()
		if lesson_target.is_finite(): atlas_line.append(project_atlas(here))
		for point in itinerary:
			atlas_line.append(project_atlas(point))
		for i in camp_ids.size():
			var button := camp_buttons[i]
			var offset := Vector2(11,-button.size.y*.50)
			if destinations.size()>=9 and i==1:
				offset.x = -button.size.x-11.
			button.position = map_pin(i) + offset
			var camp_tint := Color("#a8d0c4") if destinations.size()>=9 and i>=destinations.size()-3 else CAMP
			button.add_theme_color_override("font_color", GOLD if i == destination else camp_tint)
	elif not approach_blocked:
		pointer_angle = (camera.unproject_position(next_turn)-camera.unproject_position(here)).angle()
	queue_redraw()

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
	var distance := .65
	var remaining := 16.
	for end in itinerary:
		var length := start.distance_to(end)
		while distance < length and remaining > 0.:
			var ground := start.lerp(end,distance/length)
			ground.y = maxf(ground.y,Relief.height_at(Vector2(ground.x,ground.z))) + .05
			if not camera.is_position_behind(ground):
				var dot := camera.unproject_position(ground)
				draw_circle(dot,3.7,INK,true,-1,true)
				draw_circle(dot,2.25,GOLD,true,-1,true)
			distance += .85
			remaining -= .85
		if remaining <= 0.: break
		distance -= length
		start = end

func map_pin(i: int) -> Vector2:
	return project_atlas(network.get_point_position(camp_ids[i]))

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
	return frame.position + uv*frame.size

func _draw() -> void:
	if not camera:
		return
	if map_open:
		draw_string(atlas_font,Vector2(24,34),"陨王河谷",HORIZONTAL_ALIGNMENT_LEFT,-1,23,CAMP)
		draw_string(atlas_font,Vector2(142,33),"可在右侧面板自由勾选显示图标 · 点击营地名规划路线",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#cbb98b"))
		var frame := atlas_rect()
		draw_rect(frame.grow(1.5),Color("#a18a5c"),false,1.5)
		for loop_poly: PackedVector3Array in loop_trails:
			var pts := PackedVector2Array()
			for k in loop_poly.size():
				pts.append(project_atlas(loop_poly[k]))
			if pts.size() > 1:
				draw_polyline(pts, INK, 4.0, true)
				draw_polyline(pts, Color("#66a6b8e6"), 2.0, true)
		if atlas_line.size() > 1:
			draw_polyline(atlas_line, INK,4.5,true)
			draw_polyline(atlas_line, GOLD,2.,true)
		if is_layer_visible("giants"):
			for item: Dictionary in giant_pois:
				if bool(item.get("visited", false)):
					continue
				var wp: Vector2 = item.get("world", Vector2.ZERO)
				var gp := project_atlas(Vector3(wp.x, 0.0, wp.y))
				var is_war: bool = str(item.get("cat", "war")) == "war"
				var col := Color("#f2b65a") if is_war else Color("#6ed4bc")
				if is_war:
					var tri := PackedVector2Array([gp + Vector2(0, -5.2), gp + Vector2(4.9, 3.8), gp + Vector2(-4.9, 3.8)])
					draw_colored_polygon(tri, col)
					tri.append(tri[0])
					draw_polyline(tri, INK, 1.2, true)
				else:
					draw_circle(gp, 4.3, col, true, -1, true)
					draw_arc(gp, 4.5, 0.0, TAU, 16, INK, 1.2, true)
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
			var lp := project_atlas(Vector3(wp.x, 0.0, wp.y))
			if kind == "npc":
				draw_circle(lp, 5.4, Color("#f08eb6"), true, -1, true)
				draw_arc(lp, 5.6, 0.0, TAU, 16, INK, 1.3, true)
				draw_circle(lp, 2.1, Color("#fff2da"), true, -1, true)
			elif kind == "npc_target":
				var dia2 := PackedVector2Array([lp + Vector2(0, -6.2), lp + Vector2(6.2, 0), lp + Vector2(0, 6.2), lp + Vector2(-6.2, 0)])
				draw_colored_polygon(dia2, Color("#ffe066"))
				dia2.append(dia2[0])
				draw_polyline(dia2, INK, 1.3, true)
			elif kind == "creature":
				draw_circle(lp, 3.1, Color("#6fe07c"), true, -1, true)
				draw_arc(lp, 3.3, 0.0, TAU, 14, INK, 1.0, true)
			else:
				var sq := Rect2(lp - Vector2(2.8, 2.8), Vector2(5.6, 5.6))
				draw_rect(sq, Color("#68d8f0"), true)
				draw_rect(sq, INK, false, 1.0)
		if lesson_target.is_finite(): draw_circle(project_atlas(lesson_target),3.,GOLD,true,-1,true)
		var occupied_rects: Array[Rect2] = []
		if is_layer_visible("camps"):
			for i in camp_ids.size():
				var at := map_pin(i)
				var is_boss := destinations.size() >= 9 and i in BOSS_CAMP_INDICES
				var is_side := destinations.size() >= 9 and i >= destinations.size() - 3
				var ring_col := GOLD if i == destination else (Color("#ffcf70") if is_boss else (Color("#9ad6c8") if is_side else CAMP))
				if is_boss:
					draw_circle(at, 13.0, Color("#ffb94a36"), true, -1, true)
					draw_circle(at, 9.6, INK, true, -1, true)
					draw_arc(at, 9.2, 0., TAU, 28, ring_col, 2.2, true)
					draw_arc(at, 6.0, 0., TAU, 20, ring_col, 1.3, true)
					draw_circle(at, 3.2, ring_col, true, -1, true)
					for k in 4:
						var dir := Vector2.from_angle(float(k) * PI * 0.5)
						draw_line(at + dir * 9.5, at + dir * 13.2, ring_col, 1.5, true)
				else:
					draw_circle(at, 7.2, INK, true, -1, true)
					draw_arc(at, 6.8, 0., TAU, 24, ring_col, 1.8, true)
					draw_circle(at, 2.8 if i == destination else 2.2, ring_col, true, -1, true)
				if i < camp_buttons.size() and camp_buttons[i].visible:
					var b := camp_buttons[i]
					occupied_rects.append(Rect2(b.position - Vector2(4, 2), b.size + Vector2(8, 4)))
		if is_layer_visible("tracked"):
			for item: Dictionary in tracked_materials:
				var wp: Vector2 = item.get("world", Vector2.ZERO)
				var mp := project_atlas(Vector3(wp.x, 0.0, wp.y))
				var st := tracked_style(str(item.get("kind", "guide")))
				draw_circle(mp, 10.5, st.halo, true, -1, true)
				var dia := PackedVector2Array([mp + Vector2(0, -7.2), mp + Vector2(7.2, 0), mp + Vector2(0, 7.2), mp + Vector2(-7.2, 0)])
				draw_colored_polygon(dia, st.color)
				dia.append(dia[0])
				draw_polyline(dia, INK, 1.5, true)
				var short_g := str(st.short)
				if not short_g.is_empty():
					draw_string(atlas_font, mp + Vector2(-4.5, 3.2), short_g, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK)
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
						draw_rect(Rect2(chosen - Vector2(2, 1), Vector2(tw, th)), Color("#0f1917cc"), true)
						draw_string(atlas_font, chosen + Vector2(2, 13), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, st.text)
		# Bold unmistakable Player Arrow + Halo + "你" badge on Full Atlas
		var me := project_atlas(feet)
		draw_circle(me, 14.0, Color("#fff3c244"), true, -1, true)
		draw_arc(me, 12.5, 0.0, TAU, 28, Color("#ffe392"), 1.8, true)
		var p_arrow := PackedVector2Array()
		for pt: Vector2 in [Vector2(0, -10.5), Vector2(7.5, 7.0), Vector2(0, 3.2), Vector2(-7.5, 7.0)]:
			p_arrow.append(me + pt.rotated(PI - player_heading))
		draw_colored_polygon(p_arrow, Color("#ffffff"))
		p_arrow.append(p_arrow[0])
		draw_polyline(p_arrow, INK, 1.8, true)
		draw_string(atlas_font, me + Vector2(-7, -15), "你", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#ffffff"))
		return
	if lesson_target.is_finite():
		draw_lesson_marks()
	var center := Vector2(35,75)
	draw_circle(center,10.5,Color("#23312cd9"),true,-1,true)
	draw_arc(center,9.5,0.,TAU,32,Color("#acaa8b"),1.0,true)
	if approach_blocked:
		for y in [-2.0,1.5]:
			draw_polyline(PackedVector2Array([center+Vector2(-5.,y),center+Vector2(-2.,y-1.4),
				center+Vector2(1.5,y+.8),center+Vector2(5.,y-.8)]),CAMP,1.15,true)
	elif arrived:
		draw_circle(center,3.,GOLD,true,-1,true)
	else:
		var arrow := PackedVector2Array()
		for local: Vector2 in [Vector2(7.2,0),Vector2(-4.7,-4.1),Vector2(-2.4,0),Vector2(-4.7,4.1)]:
			arrow.append(center + local.rotated(pointer_angle))
		draw_colored_polygon(arrow,GOLD)
