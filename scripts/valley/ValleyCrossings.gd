extends Node3D

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Batch := preload("res://scripts/valley/crossings/CrossingMesh.gd")
const StoneShader := preload("res://scripts/valley/crossings/cut_stone.gdshader")
const Water := preload("res://scripts/valley/ValleyWater.gd")

const BRIDGE_HALF := 2.58
var _stone := Batch.new()
var _timber := Batch.new()
var _moored_boat := Batch.new()
var _iron := Batch.new()
var _walk_faces := PackedVector3Array()
var _path := Curve2D.new()
var _frames := {}
var _length := 0.0
var _south_y := 0.0
var _north_y := 0.0
var _crown := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4317021
	add_child(Water.make_surface())
	_high_bridge()
	_military_bridge()
	_lower_gallery()
	_ford()
	_ferry_landing()
	var stone_material := ShaderMaterial.new()
	stone_material.shader = StoneShader
	stone_material.set_shader_parameter(
		"mineral_map", preload("res://scripts/valley/crossings/rock_face_03_diff.jpg")
	)
	stone_material.set_shader_parameter(
		"mineral_normal", preload("res://scripts/valley/crossings/rock_face_03_nor_gl.jpg")
	)
	var timber_material := ShaderMaterial.new()
	timber_material.shader = preload("res://scripts/valley/crossings/weathered_timber.gdshader")
	timber_material.set_shader_parameter(
		"grain_map", preload("res://scripts/valley/crossings/weathered_planks_diff.jpg")
	)
	timber_material.set_shader_parameter(
		"grain_normal", preload("res://scripts/valley/crossings/weathered_planks_nor_gl.jpg")
	)
	_stone.emit(self, "Masonry", stone_material)
	_timber.emit(self, "TimberAndRope", timber_material)
	_moored_boat.emit(self, "MooringRowboat", timber_material)
	_iron.emit(self, "StrapsAndPins", _vertex_material(.66))
	if not _walk_faces.is_empty():
		var body := StaticBody3D.new()
		body.name = "BridgeAndFordCollision"
		var collider := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(_walk_faces)
		collider.shape = shape
		body.add_child(collider)
		add_child(body)
	_walk_faces.clear()
	_frames.clear()


func _vertex_material(roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = roughness
	return mat


func _curve(map_points: PackedVector2Array, camber: float) -> void:
	_frames.clear()
	_path = Curve2D.new()
	_path.bake_interval = .22
	for i in map_points.size():
		var p := Layout.pixels_to_world(map_points[i])
		var prev := Layout.pixels_to_world(map_points[maxi(i - 1, 0)])
		var next := Layout.pixels_to_world(map_points[mini(i + 1, map_points.size() - 1)])
		var tangent := (next - prev).normalized()
		_path.add_point(p, -tangent * p.distance_to(prev) / 3., tangent * p.distance_to(next) / 3.)
	_length = _path.get_baked_length()
	_south_y = Relief.height_at(_path.get_point_position(0)) + .035
	_north_y = Relief.height_at(_path.get_point_position(_path.point_count - 1)) + .035
	_crown = camber


func _frame(s: float) -> Transform3D:
	if _frames.has(s):
		return _frames[s]
	var station := clampf(s, 0., _length)
	var p := _path.sample_baked(station)
	var a := _path.sample_baked(maxf(0., station - .16))
	var b := _path.sample_baked(minf(_length, station + .16))
	var t := (b - a).normalized()
	p += t * (s - station)
	var ratio := clampf(s / _length, 0., 1.)
	var y := lerpf(_south_y, _north_y, ratio) + sin(ratio * PI) * _crown
	var result := Transform3D(
		Basis(Vector3(t.x, 0, t.y), Vector3.UP, Vector3(-t.y, 0, t.x)), Vector3(p.x, y, p.y)
	)
	_frames[s] = result
	return result


func _point(s: float, u: float, h: float) -> Vector3:
	var frame := _frame(s)
	return frame.origin + frame.basis.z * u + Vector3.UP * h


func _rock_tint(moss := .4) -> Color:
	return Color(_rng.randf_range(.44, 1.), moss, 0, 1)


# Chamfered ashlar in station/lateral/deck coordinates. Corners are cut in
# plan as well as in section; the upper, bevel and vertical faces catch different light.
func _block(
	s0: float, s1: float, u0: float, u1: float, h0: float, h1: float, tint: Color, bevel := .06
) -> void:
	var edge := minf(bevel, minf((s1 - s0) * .22, (u1 - u0) * .22))
	var rim := minf(edge, (h1 - h0) * .30)
	var loop := PackedVector2Array(
		[
			Vector2(s0 + edge, u0),
			Vector2(s1 - edge, u0),
			Vector2(s1, u0 + edge),
			Vector2(s1, u1 - edge),
			Vector2(s1 - edge, u1),
			Vector2(s0 + edge, u1),
			Vector2(s0, u1 - edge),
			Vector2(s0, u0 + edge)
		]
	)
	var middle := Vector2((s0 + s1) * .5, (u0 + u1) * .5)
	var center := _point(middle.x, middle.y, h1)
	for i in 8:
		var a := loop[i]
		var b := loop[(i + 1) % 8]
		var inset_a := a + (middle - a).normalized() * rim
		var inset_b := b + (middle - b).normalized() * rim
		var p0 := _point(a.x, a.y, h0)
		var p1 := _point(b.x, b.y, h0)
		var p2 := _point(b.x, b.y, h1 - rim)
		var p3 := _point(a.x, a.y, h1 - rim)
		var top_a := _point(inset_a.x, inset_a.y, h1)
		var top_b := _point(inset_b.x, inset_b.y, h1)
		var outward := (
			Vector3((p0.x + p1.x) * .5 - center.x, 0., (p0.z + p1.z) * .5 - center.z).normalized()
		)
		_stone.quad(p0, p1, p2, p3, outward, tint)
		_stone.quad(p3, p2, top_b, top_a, (outward + Vector3.UP).normalized(), tint)
		_stone.triangle(center, top_a, top_b, Vector3.UP, tint)


func _collision_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, desired: Vector3) -> void:
	if (b - a).cross(c - a).dot(desired) > 0.0:
		_walk_faces.append_array(PackedVector3Array([a, c, b, a, d, c]))
	else:
		_walk_faces.append_array(PackedVector3Array([a, b, c, a, c, d]))


func _deck_collision(half: float, rail_h: float, open_end: float = 0.0) -> void:
	var count := ceili(_length / .72)
	for i in count:
		var s0 := _length * i / count
		var s1 := _length * (i + 1) / count
		_collision_quad(
			_point(s0, -half, .0),
			_point(s1, -half, .0),
			_point(s1, half, .0),
			_point(s0, half, .0),
			Vector3.UP
		)
		if rail_h < .1 or s0 < open_end or s1 > _length - open_end:
			continue
		for side in [-1., 1.]:
			var u: float = side * (half - .12)
			var outward := _frame((s0 + s1) * .5).basis.z * float(side)
			_collision_quad(
				_point(s0, u, 0), _point(s1, u, 0), _point(s1, u, rail_h), _point(s0, u, rail_h), outward
			)


func _high_bridge() -> void:
	_curve(
		PackedVector2Array(
			[
				Vector2(1117, 423),
				Vector2(1118, 411),
				Vector2(1112, 395),
				Vector2(1096, 385),
				Vector2(1077, 380),
				Vector2(1055, 375),
				Vector2(1022, 346),
				Vector2(983, 322),
				Vector2(946, 308),
				Vector2(934, 286),
				Vector2(932, 258),
				Vector2(931, 249)
			]
		),
		.72
	)
	var overpass := _path.get_closest_offset(Layout.pixels_to_world(Vector2(1082, 381)))
	var start_bay := clampf(overpass - 5.5, 4., _length - 20.)
	var end_bay := start_bay + 11.
	var piers := PackedFloat32Array([0., start_bay, end_bay])
	var bays := maxi(1, roundi((_length - end_bay) / 12.3))
	for i in range(1, bays + 1):
		piers.append(lerpf(end_bay, _length, float(i) / bays))
	for i in range(piers.size() - 1):
		_barrel(piers[i], piers[i + 1])
	for s in piers:
		_pier(s, s < 0.01 or s > _length - .01)
	_deck_collision(BRIDGE_HALF - .32, .9, 3.6)
	_shore_approach(
		PackedVector2Array([Vector2(1151, 402), Vector2(1139, 416), Vector2(1130, 420), Vector2(1117, 423)])
	)
	_shore_approach(PackedVector2Array([Vector2(889, 254), Vector2(912, 252), Vector2(931, 249)]))
	var s := 0.0
	while s < _length - .025:
		var end := minf(_length, s + 1.0 + _rng.randf() * .38)
		for row in 4:
			var u0 := lerpf(-BRIDGE_HALF, BRIDGE_HALF, row / 4.)
			var u1 := lerpf(-BRIDGE_HALF, BRIDGE_HALF, (row + 1) / 4.)
			var moss := .79 if row == 0 or row == 3 else .16
			_block(s + .013, end - .011, u0 + .012, u1 - .012, -.13, .022, _rock_tint(moss), .035)
		s = end
	for side in [-1., 1.]:
		_parapet(float(side))


# Both atlas shortcuts enter the high bridge sideways. Roll each two-sided
# landing into the surveyed bank so the deck's thin collision rim cannot snag a capsule.
func _shore_approach(pixels: PackedVector2Array) -> void:
	var line := Curve2D.new()
	line.bake_interval = .37
	for p in pixels:
		line.add_point(Layout.pixels_to_world(p))
	var dist := line.get_baked_length()
	var count := ceili(dist / .44)
	var prior := PackedVector3Array()
	for i in range(count + 1):
		var s := dist * float(i) / count
		var p := line.sample_baked(s)
		var direction := (
			(line.sample_baked(minf(dist, s + .17)) - line.sample_baked(maxf(0., s - .17))).normalized()
		)
		var crosswise := Vector2(-direction.y, direction.x)
		var row := PackedVector3Array()
		for side in [-1., 0., 1.]:
			var sample := p + crosswise * float(side) * 1.24
			var bank := Relief.height_at(sample)
			var anchor := _frame(_path.get_closest_offset(sample)).origin
			var lateral := sample.distance_to(Vector2(anchor.x, anchor.z))
			var blend := 1. - smoothstep(2.8, 7.8, lateral)
			var level := lerpf(bank, maxf(bank, anchor.y + .025), blend) + .02
			row.append(Vector3(sample.x, level, sample.y))
		if not prior.is_empty():
			for j in 2:
				_collision_quad(prior[j], prior[j + 1], row[j + 1], row[j], Vector3.UP)
				var exposed := smoothstep(.36, .63, s / dist)
				var bury := Vector3.DOWN * (1.0 - exposed) * .26
				_stone.quad(
					prior[j] + bury,
					prior[j + 1] + bury,
					row[j + 1] + bury,
					row[j] + bury,
					Vector3.UP,
					_rock_tint(.64)
				)
		prior = row


func _barrel(s0: float, s1: float) -> void:
	var center := (s0 + s1) * .5
	var radius := (s1 - s0) * .5 - .63
	var spring := -minf(6.5, 1.2 + radius * .75)
	var rise := -1.04 - spring
	var stones := maxi(13, ceili((s1 - s0) * 1.66))
	if stones % 2 == 0:
		stones += 1
	var inside := _rock_tint(.08)
	for i in stones:
		var a := PI * float(i) / stones
		var b := PI * float(i + 1) / stones
		var xa := center - cos(a) * radius
		var xb := center - cos(b) * radius
		var ya := spring + sin(a) * rise
		var yb := spring + sin(b) * rise
		var barrel_normal := (
			(_frame((xa + xb) * .5).basis.x * cos((a + b) * .5) - Vector3.UP * sin((a + b) * .5))
			. normalized()
		)
		var al := _point(xa, -BRIDGE_HALF, ya)
		var bl := _point(xb, -BRIDGE_HALF, yb)
		var ar := _point(xa, BRIDGE_HALF, ya)
		var br := _point(xb, BRIDGE_HALF, yb)
		_stone.quad(al, ar, br, bl, barrel_normal, inside)
		_collision_quad(al, ar, br, bl, barrel_normal)
		for side in [-1., 1.]:
			var u := float(side) * BRIDGE_HALF
			var out := _frame((xa + xb) * .5).basis.z * float(side)
			_stone.quad(
				_point(xa, u, ya), _point(xb, u, yb), _point(xb, u, -.10), _point(xa, u, -.10), out, inside
			)
			_voussoir(center, radius, rise, spring, a + .005, b - .005, float(side), i == stones / 2)
	for side in [-1., 1.]:
		for row in 9:
			var htop := -.18 - row * .49
			var wx := s0 + fmod(row * .61, 1.15)
			while wx < s1:
				var x0 := maxf(wx, s0)
				var x1 := minf(wx + 1.07, s1)
				wx += 1.11
				var t0 := (x0 - center) / (radius + .52)
				var t1 := (x1 - center) / (radius + .52)
				var nearest := 0.0 if t0 * t1 <= 0 else minf(absf(t0), absf(t1))
				var arch := spring + sqrt(maxf(0., 1. - nearest * nearest)) * (rise + .53)
				if x1 - x0 < .24 or htop - .45 < arch:
					continue
				var u := BRIDGE_HALF * float(side)
				var protrude := _rng.randf_range(.037, .092) * float(side)
				_block(
					x0,
					x1,
					minf(u, u + protrude),
					maxf(u, u + protrude),
					htop - .45,
					htop,
					_rock_tint(.32),
					.024
				)


func _voussoir(
	center: float, r: float, rise: float, spring: float, a: float, b: float, side: float, key: bool
) -> void:
	var outer := .62 if key else .46
	var depth := .22 if key else .15
	var u := side * BRIDGE_HALF
	var lip := u + side * depth
	var ia := Vector2(center - cos(a) * r, spring + sin(a) * rise)
	var ib := Vector2(center - cos(b) * r, spring + sin(b) * rise)
	var oa := Vector2(center - cos(a) * (r + outer), spring + sin(a) * (rise + outer))
	var ob := Vector2(center - cos(b) * (r + outer), spring + sin(b) * (rise + outer))
	var ps := [ia, ib, ob, oa]
	var center2 := (ia + ib + oa + ob) * .25
	var frame := _frame(center)
	var out := frame.basis.z * side
	var tint := _rock_tint(.38)
	var face := PackedVector3Array()
	for i in 4:
		var p: Vector2 = ps[i]
		var q: Vector2 = p + (center2 - p).normalized() * .026
		face.append(_point(q.x, lip, q.y))
	for i in 4:
		var j := (i + 1) % 4
		var p: Vector2 = ps[i]
		var q: Vector2 = ps[j]
		var e0 := _point(p.x, lip - side * .025, p.y)
		var e1 := _point(q.x, lip - side * .025, q.y)
		var outward := ((e0 + e1) * .5 - _point(center2.x, lip, center2.y)).normalized()
		_stone.quad(_point(p.x, u, p.y), _point(q.x, u, q.y), e1, e0, outward, tint)
		_stone.quad(e0, e1, face[j], face[i], (outward + out).normalized(), tint)
	_stone.quad(face[0], face[1], face[2], face[3], out, tint)


func _pier(s: float, abutment: bool) -> void:
	var y_floor := -11.
	var tint := _rock_tint(.58)
	# Single continuous pier body, topped by small individual string-course blocks.
	_block(s - .63, s + .63, -BRIDGE_HALF, BRIDGE_HALF, y_floor, -.11, tint, .11)
	for side in [-1., 1.]:
		var u := float(side) * BRIDGE_HALF
		var nose := float(side) * (BRIDGE_HALF + 1.03)
		var ref := _frame(s)
		var apex := _point(s, nose, -5.65)
		var base_a := _point(s - .68, u, y_floor)
		var base_b := _point(s + .68, u, y_floor)
		var base_c := _point(s, nose, y_floor)
		var top_a := _point(s - .68, u, -4.12)
		var top_b := _point(s + .68, u, -4.12)
		_stone.quad(base_a, base_c, apex, top_a, -ref.basis.x, tint)
		_stone.quad(base_c, base_b, top_b, apex, ref.basis.x, tint)
		_stone.triangle(apex, top_a, top_b, Vector3.UP, tint)
		_collision_quad(base_a, base_b, top_b, top_a, ref.basis.z * float(side))
	if abutment:
		return
	for end in [-1., 1.]:
		var x := s + float(end) * .63
		_collision_quad(
			_point(x, -BRIDGE_HALF, y_floor),
			_point(x, BRIDGE_HALF, y_floor),
			_point(x, BRIDGE_HALF, -.1),
			_point(x, -BRIDGE_HALF, -.1),
			_frame(s).basis.x * float(end)
		)


func _parapet(side: float) -> void:
	for row in 3:
		var s := 3.6
		var top := [.34, .67, .88]
		while s < _length - 3.63:
			var step := _rng.randf_range(.89, 1.47) if row < 2 else _rng.randf_range(1.13, 1.72)
			var end := minf(_length - 3.6, s + step)
			var w := .48 if row == 2 else .42
			var mid := side * (BRIDGE_HALF - .19)
			var bottom := .025 if row == 0 else float(top[row - 1])
			_block(
				s + .009,
				end - .009,
				mid - w * .5,
				mid + w * .5,
				bottom,
				float(top[row]) + _rng.randf_range(-.012, .014),
				_rock_tint(.88 if row == 2 else .54),
				.051
			)
			s = end


func _beam(a: Vector3, b: Vector3, width: float, height: float, tint: Color) -> void:
	var axis := (b - a).normalized()
	var cross_axis := axis.cross(Vector3.UP)
	if cross_axis.length_squared() < .001:
		cross_axis = axis.cross(Vector3.RIGHT)
	cross_axis = cross_axis.normalized()
	var up := cross_axis.cross(axis).normalized()
	var half_w := width * .5
	var half_h := height * .5
	var bevel := minf(half_h, half_w) * .27
	var profile := PackedVector2Array(
		[
			Vector2(-half_w + bevel, -half_h),
			Vector2(half_w - bevel, -half_h),
			Vector2(half_w, -half_h + bevel),
			Vector2(half_w, half_h - bevel),
			Vector2(half_w - bevel, half_h),
			Vector2(-half_w + bevel, half_h),
			Vector2(-half_w, half_h - bevel),
			Vector2(-half_w, -half_h + bevel)
		]
	)
	for i in 8:
		var p := profile[i]
		var q := profile[(i + 1) % 8]
		var r0 := cross_axis * p.x + up * p.y
		var r1 := cross_axis * q.x + up * q.y
		_timber.quad(
			a + r0,
			b + r0,
			b + r1,
			a + r1,
			(r0 + r1).normalized(),
			tint,
			Vector2(a.distance_to(b), p.distance_to(q))
		)
		_timber.triangle(a, a + r0, a + r1, -axis, tint)
		_timber.triangle(b, b + r0, b + r1, axis, tint)


func _wood(dark := false) -> Color:
	var variation := _rng.randf_range(.73, 1.04)
	var base := Color("6b5944") if dark else Color("887760")
	return Color(base.r * variation, base.g * variation, base.b * variation, 1.)


func _rope(a: Vector3, b: Vector3, sag: float) -> void:
	var prior := a
	for i in range(1, 8):
		var t := float(i) / 7.
		var next := a.lerp(b, t) - Vector3.UP * (4 * t * (1 - t) * sag)
		_timber.cylinder(prior, next, .035, .035, 7, Color("736b56"))
		prior = next


func _boardwalk(half: float, heavy: bool) -> void:
	var boards := maxi(2, ceili(_length / (.29 if heavy else .265)))
	for i in boards:
		var s := _length * (i + .5) / boards
		var jitter := _rng.randf_range(-.032, .032)
		_beam(
			_point(s, -half + jitter, -.078),
			_point(s + _rng.randf_range(-.009, .009), half + jitter, -.078),
			_length / boards - .012,
			.15,
			_wood()
		)
	var frames := maxi(2, ceili(_length / (3.55 if heavy else 2.55)))
	for i in range(frames + 1):
		var s := _length * i / frames
		_beam(_point(s, -half - .12, -.30), _point(s, half + .12, -.30), .24, .32, _wood(true))
		for side in [-1., 1.]:
			var u := float(side) * (half - .13)
			var peg := _point(s, u, 0.)
			var ground := Relief.height_at(Vector2(peg.x, peg.z))
			var bottom := Vector3(peg.x, minf(ground - .55, peg.y - .9), peg.z)
			var post := _point(s, u, _rng.randf_range(.87, 1.03))
			var radius := .135 if heavy else .105
			_timber.cylinder(bottom, post, radius * 1.15, radius, 11, _wood(true), .21 * i)
			_iron.cylinder(
				post - Vector3.UP * .24,
				post - Vector3.UP * .18,
				radius + .012,
				radius + .012,
				12,
				Color("4a4b44")
			)
			if i == frames:
				continue
			var n := _length * (i + 1) / frames
			_beam(_point(s, u, -.19), _point(n, u, -.19), .23, .34, _wood(true))
			if heavy:
				_beam(_point(s, u, .74), _point(n, u, .74), .105, .115, _wood())
			else:
				_rope(_point(s, u, .74), _point(n, u, .74), .115)
			_rope(_point(s, u, .41), _point(n, u, .41), .095)
			if heavy:
				_beam(_point(s, u, -1.47), _point(n, u, -.36), .14, .20, _wood(true))
				_beam(_point(n, u, -1.40), _point(s, u, -.36), .12, .18, _wood(true))
	_deck_collision(half, .81)


func _military_bridge() -> void:
	_curve(
		PackedVector2Array(
			[Vector2(658, 584), Vector2(686, 583.7), Vector2(723, 583.2), Vector2(750, 583)]
		),
		.17
	)
	_boardwalk(1.85, true)


func _lower_gallery() -> void:
	_curve(
		PackedVector2Array(
			[
				Vector2(1083, 421),
				Vector2(1083, 408),
				Vector2(1082, 394),
				Vector2(1080, 379),
				Vector2(1080, 371)
			]
		),
		.055
	)
	var south := _path.get_point_position(0)
	var north := _path.get_point_position(_path.point_count - 1)
	_south_y = maxf(Relief.water_height_at(south) + .65, Relief.height_at(south)) + .04
	_north_y = maxf(Relief.water_height_at(north) + .65, Relief.height_at(north)) + .04
	_boardwalk(1.15, false)
	# The east switchback climbs the bank to the top of the viaduct. Shape each
	# tread to the surveyed ground, with a continuous walking surface at its nose.
	_curve(
		PackedVector2Array(
			[Vector2(1117, 423), Vector2(1136, 417), Vector2(1149, 404), Vector2(1159, 394)]
		),
		0.
	)
	var count := ceili(_length / .53)
	for i in count:
		var a := _length * i / count
		var b := _length * (i + 1) / count
		var mid := _frame((a + b) * .5)
		var p := mid.origin
		var bed := Relief.height_at(Vector2(p.x, p.z))
		var local_y := bed - p.y + .052
		_block(a, b, -1.08, 1.08, local_y - .23, local_y, _rock_tint(.67), .042)
		# Treads follow the same continuous collision ramp baked into this bank.


func _ford() -> void:
	_curve(
		PackedVector2Array(
			[
				Vector2(567, 802),
				Vector2(598, 797),
				Vector2(624, 795),
				Vector2(647, 797),
				Vector2(665, 801),
				Vector2(684, 810),
				Vector2(699, 817),
				Vector2(712, 820)
			]
		),
		0.
	)
	# Gravel ribbons surface at diagonals to the old military track. The gaps
	# between bars expose actual ankle-deep channel bed for several strides.
	for shoal: Vector3 in [Vector3(.13,1.38,.18), Vector3(.29,1.85,-.88),
			Vector3(.43,1.32,.62), Vector3(.57,1.58,-.42),
			Vector3(.76,2.18,.48), Vector3(.89,1.17,-.65)]:
		for n in 13:
			var along := _rng.randf_range(-1., 1.)
			var u := _rng.randf_range(-2.08, 2.05)
			var centre := _point(_length*shoal.x + along*shoal.y + u*.46, u+shoal.z, 0.)
			var size := lerpf(.36, .93, (1.-absf(along)) * _rng.randf_range(.62, 1.))
			_place_ford_stone(Vector2(centre.x,centre.z), size,
					_rng.randf_range(-.10,.085), _rng.randf_range(-.5,.5))
	# A worn pair slightly taller than the adjacent gravel invites a crossing.
	_place_ford_stone(Layout.pixels_to_world(Vector2(650,801)), .71, .061, .25)
	_place_ford_stone(Layout.pixels_to_world(Vector2(639,795)), .57, .044, -.38)


func _place_ford_stone(xz: Vector2, size: float, emergence: float, heading: float) -> void:
	var bed := Relief.height_at(xz)
	var water := Relief.water_height_at(xz)
	if bed > water+.22 or bed < water-.28:
		return
	var top := clampf(water+emergence, bed+.025, bed+.19)
	var p := Vector3(xz.x,top,xz.y)
	var edge := PackedVector3Array()
	var count := _rng.randi_range(9,13)
	var stretch := _rng.randf_range(.52,.81)
	for i in count:
		var angle := (i+_rng.randf_range(-.15,.15))*TAU/count
		var rim := size*_rng.randf_range(.84,1.09)
		edge.append(Vector3(cos(angle)*rim, 0., sin(angle)*rim*stretch).rotated(Vector3.UP,heading))
	var displaced := p + Vector3(size*.12, .0, -size*.13)
	var tint := Color(_rng.randf_range(.19,.70), _rng.randf_range(.07,.28),0.,1.)
	var tilt := Vector2(_rng.randf_range(-.053,.053), _rng.randf_range(-.054,.054))
	for i in count:
		var a := edge[i]
		var b := edge[(i+1)%count]
		var outer_a := p + a - Vector3.UP*.087
		var outer_b := p + b - Vector3.UP*.087
		var lip_a := p+a*.82 + Vector3.UP*(tilt.dot(Vector2(a.x,a.z))-.025)
		var lip_b := p+b*.82 + Vector3.UP*(tilt.dot(Vector2(b.x,b.z))-.025)
		var side := (a+b).normalized()
		_stone.quad(outer_a-Vector3.UP*.17,outer_b-Vector3.UP*.17,outer_b,outer_a,side,tint)
		_stone.quad(outer_a,outer_b,lip_b,lip_a,(side+Vector3.UP*1.8).normalized(),tint)
		var n := (lip_b-displaced).cross(lip_a-displaced).normalized()
		_stone.triangle(displaced,lip_a,lip_b, n if n.y > 0. else -n,tint)
		_collision_quad(outer_a,outer_b,lip_b,lip_a,Vector3.UP)
		_walk_faces.append_array(PackedVector3Array([displaced,lip_b,lip_a]))


# Lower-bank dock. The route endpoint sits on the boardwalk, while its
# outboard piles descend into the surveyed channel.
func _ferry_landing() -> void:
	_curve(PackedVector2Array([Vector2(474, 912), Vector2(487, 917), Vector2(506, 924)]), 0.0)
	var end := _path.sample_baked(_length)
	_north_y = Relief.water_height_at(end) + .68
	_frames.clear()
	var half := 1.36
	var boards := ceili(_length / .25)
	for i in boards:
		var s := _length * (i + .5) / boards
		var worn := _rng.randf_range(-.065, .065)
		_beam(
			_point(s, -half + worn, -.073),
			_point(s + .008, half + worn, -.073),
			_length / boards - .012,
			.15,
			_wood()
		)
	_deck_collision(half, 0.)
	var posts := [1.0, _length * .49, _length - .27]
	for station: float in posts:
		_beam(_point(station, -half - .15, -.29), _point(station, half + .15, -.29), .25, .29, _wood(true))
		for side in [-1., 1.]:
			var u := float(side) * (half + .03)
			var foot := _point(station, u, -.32)
			foot.y = Relief.height_at(Vector2(foot.x, foot.z)) - .50
			var head := _point(station + .04, u + .025, .51 if station > 2.2 else .17)
			_timber.cylinder(foot, head, .134, .115, 12, _wood(true), station)
			_iron.cylinder(
				head - Vector3.UP * .15, head - Vector3.UP * .10, .122, .122, 14, Color("#48433b")
			)
	for side in [-1., 1.]:
		_beam(
			_point(.2, side * (half - .18), -.30),
			_point(_length, side * (half - .18), -.30),
			.21,
			.32,
			_wood(true)
		)
	_beam(_point(1., -half - .03, -.92), _point(_length * .49, -half - .03, -.25), .14, .18, _wood(true))
	_rope(_point(_length * .49, -half - .03, .34), _point(_length - .27, -half - .03, .35), .13)
	var boat := _frame(_length * .66)
	boat.basis = boat.basis.rotated(Vector3.UP, .072)
	boat.origin += boat.basis.z * 2.91
	boat.origin.y = Relief.water_height_at(Vector2(boat.origin.x, boat.origin.z)) + .015
	var footway := _timber
	_timber = _moored_boat
	_rowboat(boat)
	var bow := boat * Vector3(2.27, .53, 0)
	_rope(bow, _point(_length - .27, half + .03, .32), .13)
	_timber = footway
	# Short coil under the mooring bollard, with a loose tail to the dock edge.
	var last := _point(_length - .93, half - .33, .048)
	for i in range(1, 72):
		var a := i * .25
		var r := .10 + .009 * a
		var next := _point(_length - .93 + cos(a) * r, half - .33 + sin(a) * r, .047)
		_timber.cylinder(last, next, .020, .020, 6, Color("#806e52"))
		last = next


func _hull_shape(s: float, band: float, side: float) -> Vector3:
	var tip := absf(s) / 2.36
	var beam := .84 * pow(maxf(0., 1. - tip * tip), .67) + .012
	var half := beam * pow(sin(band * PI * .47), .76)
	var bottom := -.32 + tip * tip * .29
	var sheer := .40 + .22 * pow(tip, 2.2)
	return Vector3(s, lerpf(bottom, sheer, band) + side * half * .065, side * half)


func _rowboat(frame: Transform3D) -> void:
	const LENGTHS := 28
	const STRAKES := 7
	for side in [-1., 1.]:
		for k in STRAKES:
			var band := float(k) / STRAKES
			var next_band := float(k + 1) / STRAKES
			var tint := _wood(k < 2)
			for j in LENGTHS:
				var s := -2.36 + 4.72 * j / LENGTHS
				var end := -2.36 + 4.72 * (j + 1) / LENGTHS
				var a := _hull_shape(s, band, side)
				var b := _hull_shape(end, band, side)
				var c := _hull_shape(end, next_band, side)
				var d := _hull_shape(s, next_band, side)
				var offset := frame.basis.z * float(side) * .023
				var outside := frame.basis.z * float(side) - Vector3.UP * (1. - band)
				_timber.quad(
					frame * a,
					frame * b,
					frame * c + offset,
					frame * d + offset,
					outside,
					tint,
					Vector2(.18, .12)
				)
				_timber.quad(
					frame * d,
					frame * c,
					frame * b - offset,
					frame * a - offset,
					-outside,
					_wood(true),
					Vector2(.18, .12)
				)
				_timber.quad(frame * d + offset, frame * c + offset, frame * c, frame * d, Vector3.UP, tint)
				if k >= 3:
					_collision_quad(frame * a, frame * b, frame * c, frame * d, outside)
				if k == STRAKES - 1:
					_timber.cylinder(frame * d, frame * c, .041, .041, 9, _wood(true))
	# The closely spaced bent frames support three dished rowing thwarts.
	for station in [-1.69, -1.14, -.59, .0, .57, 1.13, 1.70]:
		for side in [-1., 1.]:
			for k in 5:
				var a := _hull_shape(station, k * .19, side)
				var b := _hull_shape(station, (k + 1) * .19, side)
				a.z *= .95
				b.z *= .95
				_timber.cylinder(frame * a, frame * b, .038, .038, 7, _wood(true))
	for s in [-1.28, .03, 1.17]:
		var a := _hull_shape(s, .75, -1.)
		var b := _hull_shape(s, .75, 1.)
		_beam(frame * a, frame * b, .27, .069, _wood())
	_beam(frame * Vector3(-1.62, -.16, 0), frame * Vector3(1.62, -.16, 0), .37, .06, _wood(true))
	var oar_start := frame * Vector3(-1.34, .30, -.39)
	var oar_shoulder := frame * Vector3(.81, .34, .30)
	var oar_end := frame * Vector3(1.56, .34, .56)
	_timber.cylinder(oar_start, oar_shoulder, .038, .054, 11, _wood())
	_beam(oar_shoulder, oar_end, .13, .045, _wood())
