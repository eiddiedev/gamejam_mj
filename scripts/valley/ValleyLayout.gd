extends RefCounted

## Pixel coordinates refer to the artwork inside the atlas frame.
const MAP_SIZE := Vector2(1448, 1086)
const METERS_PER_PIXEL := 0.30
const MILL_BRIDGE := [Vector2(658, 584), Vector2(686, 583.7), Vector2(723, 583.2), Vector2(750, 583)]
const MILL_BRIDGE_HALF_WIDTH := 1.85
const MILL_BRIDGE_CAMBER := 0.17
const LAYOUT: JSON = preload("res://scripts/valley/valley_layout.json")
const KEEP_APPROACH: JSON = preload("res://scripts/valley/keep_approach.json")
const CAMP_NAMES := ["陨王遗谷", "蚀沙古台", "枯木环堡", "黑曜长墙"]

static var _routes: Array[PackedVector2Array] = []
static var _river := PackedVector2Array()
static var _widths := PackedFloat32Array()

static func pixels_to_world(pixel: Vector2) -> Vector2:
	return (pixel - MAP_SIZE * 0.5) * METERS_PER_PIXEL

static func world_to_pixels(point: Vector2) -> Vector2:
	return point / METERS_PER_PIXEL + MAP_SIZE * 0.5

static func camps() -> PackedVector2Array:
	return _points(LAYOUT.data.camps)

static func routes() -> Array[PackedVector2Array]:
	if _routes.is_empty():
		for route: Array in LAYOUT.data.routes:
			_routes.append(_points(route))
	return _routes

static func keep_approach() -> PackedVector2Array:
	return _points(KEEP_APPROACH.data.routes[0])

static func river() -> PackedVector2Array:
	if _river.is_empty():
		_river = _points(LAYOUT.data.river)
	return _river

static func river_half_widths() -> PackedFloat32Array:
	if _widths.is_empty():
		for point: Array in LAYOUT.data.river:
			_widths.append(point[2])
	return _widths

static func _points(rows: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for pair: Array in rows:
		result.append(Vector2(pair[0], pair[1]))
	return result
