extends Control

const CAMPS := ["锈剑营火", "风口驿营", "水门营火", "北墙烽台"]
const REGIONS := ["陨王遗谷", "蚀沙古台", "枯木环堡", "黑曜长墙"]
const CREAM := Color("#f0e2bc")
const MIST := Color("#becac0")
const GOLD := Color("#efc280")
const OCHRE := Color("#725338")
const PARCHMENT := Color("#c6b187")
const GRAPHITE := Color("#394238")
const MAP_AREA := Rect2(44, 106, 585, 365)

var hud: CanvasLayer
var caption: Label
var objective: Label
var waypoint_label: Label
var compass: Control
var overview: Control
var survey: Control
var rows: Array[Label] = []
var step := 0
var defending := false
var at_target := false
var player := Vector2.ZERO
var waypoint := Vector2.ZERO
var camps := PackedVector2Array()
var chart_bounds := Rect2()


func setup(parent_hud: CanvasLayer) -> void:
	hud = parent_hud
	name = "MarchGuide"
	position = Vector2(950, 65)
	size = Vector2(310, 102)
	mouse_filter = MOUSE_FILTER_IGNORE
	draw.connect(draw_guide)
	caption = hud.label(self, "", 12, Rect2(73, 7, 224, 23), MIST)
	objective = hud.label(self, "", 20, Rect2(73, 29, 224, 31), CREAM, hud.HEADING)
	waypoint_label = hud.label(self, "", 13, Rect2(73, 64, 174, 25), GOLD)
	compass = hud.mount(self, Rect2(10, 21, 50, 52))
	compass.draw.connect(draw_compass)
	var map_button: Button = hud.button(self, "M  行图", Rect2(240, 63, 61, 27), toggle_overview, 12)
	map_button.tooltip_text = "查看烽火行图 · M"

	overview = hud.mount(hud.root, Rect2(154, 112, 972, 552), true)
	overview.name = "MarchOverview"
	overview.draw.connect(hud.draw_plate.bind(overview, true))
	hud.label(overview, "烽火行图", 35, Rect2(45, 25, 370, 62), CREAM, hud.HEADING)
	hud.button(overview, "M  收起", Rect2(809, 36, 102, 36), toggle_overview, 15)
	survey = hud.mount(overview, MAP_AREA)
	survey.draw.connect(draw_survey)
	hud.label(overview, "沿途烽火", 20, Rect2(668, 110, 240, 35), CREAM, hud.HEADING)
	for index in CAMPS.size():
		var y := 161.0 + 76.0 * index
		rows.append(hud.label(overview, "", 13, Rect2(670, y, 250, 24), MIST))
		hud.label(overview, CAMPS[index], 21, Rect2(668, y + 23.0, 242, 35), CREAM, hud.HEADING)
	hud.label(overview, "菱形为你的位置，金色圆印为今夜营地。", 14,
		Rect2(43, 482, 653, 37), MIST)
	overview.hide()


func set_status(camp_index: int, place: String, camp_name: String, is_defense: bool, nearby: bool,
		player_world: Vector2, waypoint_world: Vector2, camp_positions: PackedVector2Array) -> void:
	step = clampi(camp_index, 0, CAMPS.size() - 1)
	defending = is_defense
	at_target = nearby
	player = player_world
	waypoint = waypoint_world
	caption.text = "%d / %d · %s" % [step + 1, CAMPS.size(), place]
	objective.text = camp_name if not camp_name.is_empty() else CAMPS[step]
	if nearby:
		waypoint_label.text = "守住篝火，击退怪潮" if defending else "已到营地 · 可以迎夜"
	else:
		var remaining := waypoint - player
		remaining.y /= sin(0.86)
		var meters := maxi(1, roundi(remaining.length() / 55.0))
		waypoint_label.text = ("赶回营地 · %d 米" if defending else "沿路标前进 · %d 米") % meters
	if camps != camp_positions:
		camps = camp_positions.duplicate()
		if not camps.is_empty():
			chart_bounds = Rect2(camps[0], Vector2.ZERO)
			for point in camps:
				chart_bounds = chart_bounds.expand(point)
			chart_bounds = chart_bounds.grow(maxf(330.0, chart_bounds.size.length() * 0.13))
	for index in rows.size():
		var status := "已守望" if index < step else "今夜守望" if index == step else "未抵达"
		rows[index].text = "%s · %s" % [REGIONS[index], status]
		rows[index].modulate = GOLD if index == step else Color.WHITE
	queue_redraw()
	compass.queue_redraw()
	if overview.visible:
		survey.queue_redraw()


func toggle_overview() -> void:
	overview.visible = not overview.visible
	if overview.visible:
		survey.queue_redraw()


func draw_guide() -> void:
	var edge := Color("#ad7c4f") if defending else Color("#758378")
	hud.draw_bezel(self, Rect2(Vector2.ZERO, size), Color("#142023f4"), edge)
	draw_line(Vector2(69, 61), Vector2(294, 61), Color(edge, 0.52), 1.0, true)


func draw_compass() -> void:
	var center := compass.size * 0.5
	var edge := GOLD if defending or at_target else MIST
	compass.draw_circle(center, 20, Color("#0a1519"), true, -1.0, true)
	compass.draw_arc(center, 20.0, 0, TAU, 32, Color(edge, 0.8), 1.2, true)
	compass.draw_arc(center, 16.0, 0, TAU, 28, Color("#6d70635c"), 1.0, true)
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		compass.draw_line(center + direction * 15.4, center + direction * 18.5, Color(edge, 0.54), 1.2, true)
	if at_target:
		hud.draw_flame(compass, center, 0.61, GOLD, 0.0)
		return
	var heading := player.direction_to(waypoint)
	var side := heading.orthogonal()
	hud.silhouette(compass, PackedVector2Array([center + heading * 14.0,
		center - heading * 7.0 + side * 6.0, center - heading * 3.0,
		center - heading * 7.0 - side * 6.0]), GOLD, Color("#392d20"), 1.0)


func draw_survey() -> void:
	var bounds := Rect2(Vector2.ZERO, survey.size)
	hud.draw_bezel(survey, bounds, PARCHMENT, OCHRE)
	var paper_edge := Color("#775e455e")
	for index in range(1, 8):
		var x := 30.0 + index * (bounds.size.x - 60.0) / 8.0
		var y := 23.0 + index * (bounds.size.y - 46.0) / 8.0
		survey.draw_line(Vector2(x, 13), Vector2(x, bounds.end.y - 13), paper_edge, 1.0)
		survey.draw_line(Vector2(14, y), Vector2(bounds.end.x - 14, y), paper_edge, 1.0)
	for index in range(90):
		var point := Vector2(15.0 + fposmod(index * 57.91, bounds.size.x - 30.0),
			15.0 + fposmod(index * 49.73, bounds.size.y - 30.0))
		survey.draw_line(point, point + Vector2(2 + index % 4, sin(index) * 1.8), Color("#765d424b"), 1.0, true)
	var north := Vector2(bounds.end.x - 38.0, 35.0)
	hud.silhouette(survey, PackedVector2Array([north + Vector2(0, -16), north + Vector2(6, 8),
		north, north + Vector2(-6, 8)]), GRAPHITE, OCHRE, 1.0)
	survey.draw_string(hud.FONT, north + Vector2(-6, 23), "北", HORIZONTAL_ALIGNMENT_CENTER, -1, 12, GRAPHITE)
	if camps.is_empty():
		return
	var route := PackedVector2Array()
	for camp in camps:
		route.append(chart_point(camp))
	for index in range(1, route.size()):
		var tint := Color("#65573f") if index <= step else Color("#8a6d4f")
		survey.draw_dashed_line(route[index - 1], route[index], tint, 2.2, 5.0, true, true)
	for index in route.size():
		draw_camp(index, route[index])
	if not at_target:
		var next := chart_point(waypoint)
		survey.draw_arc(next, 5.0, 0.0, TAU, 14, Color("#815334"), 1.4, true)
	var here := chart_point(player)
	hud.silhouette(survey, PackedVector2Array([here + Vector2(0, -8), here + Vector2(8, 0),
		here + Vector2(0, 8), here + Vector2(-8, 0)]), Color("#e7dabc"), GRAPHITE, 2.0)


func draw_camp(index: int, at: Vector2) -> void:
	var active := index == step
	var edge := Color("#824d2e") if active else GRAPHITE
	var height := 11.5 if active else 8.5
	survey.draw_circle(at, height, PARCHMENT.lightened(0.16), true, -1, true)
	survey.draw_arc(at, height, 0.0, TAU, 24, edge, 2.0 if active else 1.2, true)
	if active:
		hud.draw_flame(survey, at, 0.38, Color("#a5582f"), 0.0)
	else:
		survey.draw_circle(at, 3.1, edge, true, -1.0, true)
	var label_at := at + Vector2(-32, -17.0 if index % 2 == 0 else 27.0)
	label_at.x = clampf(label_at.x, 16.0, survey.size.x - 78.0)
	survey.draw_string(hud.HEADING, label_at, CAMPS[index], HORIZONTAL_ALIGNMENT_CENTER, 70, 15, edge)


func chart_point(point: Vector2) -> Vector2:
	var safe := Rect2(48, 33, survey.size.x - 96.0, survey.size.y - 66.0)
	var portion := ((point - chart_bounds.position) / chart_bounds.size).clamp(Vector2.ZERO, Vector2.ONE)
	return safe.position + safe.size * portion
