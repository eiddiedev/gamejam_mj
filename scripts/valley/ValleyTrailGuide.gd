extends Control

signal close_requested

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
var last_survey := Vector3.INF
var next_turn := Vector3.ZERO
var pointer_angle := 0.0
var bearing := Label.new()
var atlas_line := PackedVector2Array()
var last_size := Vector2.ZERO
var atlas_font: Font
var close_button := Button.new()
var destinations: Array = []
var atlas_backdrop := ColorRect.new()
var atlas_face := ColorRect.new()
var atlas_style := ShaderMaterial.new()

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
		button.text = destinations[i] if destinations.size()<9 else "%s  %s" % [
			str(i+1) if i<destinations.size()-3 else ["A","B","C"][i-(destinations.size()-3)],destinations[i]]
		button.flat = true
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font", font)
		button.add_theme_font_size_override("font_size",18)
		button.add_theme_constant_override("outline_size",5)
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

func set_map_texture(terrain: Texture2D) -> void:
	atlas_style.set_shader_parameter("atlas",terrain)
	atlas_style.set_shader_parameter("map_ready",true)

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
	for p: Vector2 in starts:
		var xz := Layout.pixels_to_world(p)
		camp_ids.append(network.get_closest_point(Vector3(xz.x,Relief.height_at(xz),xz.y)))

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

func update_position(here: Vector3, overview: bool) -> void:
	var moved := feet.distance_squared_to(here) > .00001
	feet = here
	var view_changed := map_open != overview
	map_open = overview
	if view_changed:
		atlas_backdrop.visible = map_open
		for button in camp_buttons:
			button.visible = map_open
		bearing.visible = not map_open
		close_button.visible = map_open
	var refresh := view_changed or last_survey.distance_squared_to(here) > .55
	if not refresh and last_size == size and (map_open or not moved):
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
	var available := size - Vector2(48.,105.)
	var fit := minf(available.x/Layout.MAP_SIZE.x,available.y/Layout.MAP_SIZE.y)
	var extent := Layout.MAP_SIZE * maxf(.01,fit)
	return Rect2(Vector2((size.x-extent.x)*.5,52.+(available.y-extent.y)*.5),extent)

func project_atlas(world: Vector3) -> Vector2:
	var uv := (Layout.world_to_pixels(Vector2(world.x,world.z))/Layout.MAP_SIZE).clamp(Vector2.ZERO,Vector2.ONE)
	var frame := atlas_rect()
	return frame.position + uv*frame.size

func _draw() -> void:
	if not camera:
		return
	if map_open:
		draw_string(atlas_font,Vector2(24,34),"陨王河谷",HORIZONTAL_ALIGNMENT_LEFT,-1,23,CAMP)
		var frame := atlas_rect()
		draw_rect(frame.grow(1.5),Color("#a18a5c"),false,1.5)
		if atlas_line.size() > 1:
			draw_polyline(atlas_line, INK,4.5,true)
			draw_polyline(atlas_line, GOLD,2.,true)
		if lesson_target.is_finite(): draw_circle(project_atlas(lesson_target),3.,GOLD,true,-1,true)
		for i in camp_ids.size():
			var at := map_pin(i)
			draw_circle(at,6.5,INK,true,-1,true)
			draw_arc(at,6.,0.,TAU,24,GOLD if i == destination else CAMP,1.6,true)
			if i == destination:
				draw_circle(at,2.6,GOLD,true,-1,true)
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
