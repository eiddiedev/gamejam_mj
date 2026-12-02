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

func set_map_texture(terrain: Texture2D) -> void:
	illustration.set_shader_parameter("atlas",terrain)
	illustration.set_shader_parameter("map_ready",true)

func _has_point(at: Vector2) -> bool:
	return at.distance_squared_to(MID) <= (DIAMETER*.5)**2

func add_camp(at: Vector2) -> void:
	campfires.append(at)

func set_open_camps(indices: Array[int]) -> void:
	open_camps.assign(indices)
	show_progress = true
	queue_redraw()

func set_tracked_materials(points: Array[Dictionary]) -> void:
	tracked_materials = points
	queue_redraw()

func set_giant_pois(items: Array[Dictionary]) -> void:
	giant_pois = items
	queue_redraw()

func set_living_pois(items: Array[Dictionary]) -> void:
	living_pois = items
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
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
	for i in campfires.size():
		var radial := (campfires[i]-coordinates)*SCALE
		if radial.length_squared() < (RADIUS-8.)**2:
			var at := MID+radial
			var lit := not show_progress or i in open_camps
			var colour := (FIRE if i == guide.destination else PAPER.darkened(.16)) if lit else Color("#a49f87")
			draw_circle(at,5.4,INK,true,-1,true)
			draw_arc(at,4.5,0.,TAU,20,colour,1.15,true)
			if lit:
				draw_circle(at,1.8,colour,true,-1,true)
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

func _draw_giant_pois() -> void:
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
		if is_war:
			var tri := PackedVector2Array([at + Vector2(0, -4.4), at + Vector2(4.2, 3.2), at + Vector2(-4.2, 3.2)])
			draw_colored_polygon(tri, col)
			tri.append(tri[0])
			draw_polyline(tri, INK, 1.1, true)
		else:
			draw_circle(at, 3.6, col, true, -1, true)
			draw_arc(at, 3.8, 0.0, TAU, 16, INK, 1.1, true)

func _draw_living_pois() -> void:
	for item: Dictionary in living_pois:
		if bool(item.get("done", false)):
			continue
		var wp: Vector2 = item.get("world", Vector2.ZERO)
		var radial := (wp - coordinates) * SCALE
		if radial.length_squared() >= (RADIUS - 8.5) ** 2:
			continue
		var at := MID + radial
		var kind := str(item.get("kind", "creature"))
		if kind == "npc":
			draw_circle(at, 4.3, Color("#f08eb6"), true, -1, true)
			draw_arc(at, 4.5, 0.0, TAU, 16, INK, 1.15, true)
			draw_circle(at, 1.6, Color("#fff2da"), true, -1, true)
		elif kind == "npc_target":
			var dia := PackedVector2Array([at + Vector2(0, -5.2), at + Vector2(5.2, 0), at + Vector2(0, 5.2), at + Vector2(-5.2, 0)])
			draw_colored_polygon(dia, Color("#ffe066"))
			dia.append(dia[0])
			draw_polyline(dia, INK, 1.2, true)
		elif kind == "creature":
			draw_circle(at, 3.5, Color("#6fe07c"), true, -1, true)
			draw_arc(at, 3.7, 0.0, TAU, 14, INK, 1.1, true)
		else:
			var sq := Rect2(at - Vector2(3.1, 3.1), Vector2(6.2, 6.2))
			draw_rect(sq, Color("#68d8f0"), true)
			draw_rect(sq, INK, false, 1.1)

func _draw_tracked_materials() -> void:
	if tracked_materials.is_empty():
		return
	var beacon := Color("#6ef2d6")
	var halo := Color("#6ef2d666")
	var nearest_outside := Vector2.ZERO
	var best_sq := INF
	for item: Dictionary in tracked_materials:
		var world_pt: Vector2 = item.get("world", Vector2.ZERO)
		var radial := (world_pt - coordinates) * SCALE
		var lim := RADIUS - 9.0
		if radial.length_squared() <= lim * lim:
			var at := MID + radial
			draw_circle(at, 8.2, halo, true, -1, true)
			var diamond := PackedVector2Array([at + Vector2(0, -5.5), at + Vector2(5.5, 0), at + Vector2(0, 5.5), at + Vector2(-5.5, 0)])
			draw_colored_polygon(diamond, beacon)
			diamond.append(diamond[0])
			draw_polyline(diamond, INK, 1.3, true)
		else:
			var d_sq := radial.length_squared()
			if d_sq < best_sq:
				best_sq = d_sq
				nearest_outside = radial.normalized()
	if best_sq < INF:
		var rim := MID + nearest_outside * (RADIUS - 6.0)
		var ang := nearest_outside.angle()
		var arrow := PackedVector2Array()
		for p: Vector2 in [Vector2(6.5, 0), Vector2(-4.5, -4.5), Vector2(-2.2, 0), Vector2(-4.5, 4.5)]:
			arrow.append(rim + p.rotated(ang))
		draw_colored_polygon(arrow, beacon)
		arrow.append(arrow[0])
		draw_polyline(arrow, INK, 1.2, true)
