extends RefCounted

## Pixel coordinates refer to the artwork inside the atlas frame.
const STELE_PIXEL := Vector2(1134, 101)
const MAP_SIZE := Vector2(1448, 1086)
const METERS_PER_PIXEL := 0.30
const HIGH_BRIDGE := [Vector2(1118,411), Vector2(1112,395), Vector2(1096,385), Vector2(1077,380),
	Vector2(1055,375), Vector2(1022,346), Vector2(983,322), Vector2(946,308), Vector2(934,286),
	Vector2(932,258), Vector2(931,249)]
const HIGH_BRIDGE_SOUTH_RAMP := [Vector2(1113.4,428.3), Vector2(1116.3,423.3), Vector2(1117.9,417.6), Vector2(1118,411)]
const HIGH_BRIDGE_CAMBER := .72
const HIGH_BRIDGE_WALK_HALF := 2.26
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

static func crossing_curve(map_points: PackedVector2Array) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = .22
	for i in map_points.size():
		var p := pixels_to_world(map_points[i])
		var prev := pixels_to_world(map_points[maxi(i - 1, 0)])
		var next := pixels_to_world(map_points[mini(i + 1, map_points.size() - 1)])
		var tangent := (next - prev).normalized()
		curve.add_point(p, -tangent * p.distance_to(prev) / 3., tangent * p.distance_to(next) / 3.)
	return curve

static func world_to_pixels(point: Vector2) -> Vector2:
	return point / METERS_PER_PIXEL + MAP_SIZE * 0.5

# 这些树干位于船坞外，但树冠穿过摄像机与西侧战斗区域之间的视线。
const WRECK_FOREGROUND_TREES := [
	Vector2i(392,925), Vector2i(401,928), Vector2i(424,945), Vector2i(406,929),
	Vector2i(395,965), Vector2i(408,953), Vector2i(378,998), Vector2i(401,913),
	Vector2i(384,944), Vector2i(391,925),
]

static func in_wreck_clearing(pixel: Vector2) -> bool:
	return Vector2i(pixel.round()) in WRECK_FOREGROUND_TREES or ((pixel - Vector2(445, 911)) / Vector2(40, 37)).length_squared() <= 1.0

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
