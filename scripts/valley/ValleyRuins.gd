extends Node3D

const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const Batch = preload("res://scripts/valley/crossings/CrossingMesh.gd")
const Stone = preload("res://scripts/valley/crossings/cut_stone.gdshader")
const OathStele := preload("res://scripts/valley/ruins/oath_stele.glb")
const Effigy = preload("res://scripts/valley/ruins/vigil_effigy.glb")

var _ochre := Batch.new()
var _basalt := Batch.new()
var _mortar := Batch.new()
var _snowstone := Batch.new()
var _faces := PackedVector3Array()
var _rng := RandomNumberGenerator.new()
var _routes: Array[PackedVector2Array] = []


func _ready() -> void:
	_rng.seed = 78412
	_routes = Layout.routes()
	_sandstone_theatre()
	_watch_wall()
	_stele()
	_old_beacon()
	_ochre.emit(self, "WeatheredSandstone", _material(Color("#996c4a"), Color("#5b453c"), Color("#777448")))
	_basalt.emit(self, "HewnBasalt", _material(Color("#55595d"), Color("#2b343d"), Color("#455345")))
	_mortar.emit(self, "RubbleFill", _material(Color("#686b65"), Color("#303842"), Color("#3e4b3d")))
	_snowstone.emit(self, "FrozenStone", _material(Color("#b6bdc0"), Color("#687381"), Color("#718281")))
	var physics := StaticBody3D.new()
	physics.name = "RuinsCollision"
	var collider := CollisionShape3D.new()
	var shell := ConcavePolygonShape3D.new()
	shell.set_faces(_faces)
	shell.backface_collision = true
	collider.shape = shell
	physics.add_child(collider)
	add_child(physics)
	_faces.clear()


func _material(dry: Color, wet: Color, moss: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Stone
	material.set_shader_parameter("dry_stone", dry)
	material.set_shader_parameter("wet_stone", wet)
	material.set_shader_parameter("moss", moss)
	material.set_shader_parameter(
		"mineral_map", preload("res://scripts/valley/crossings/rock_face_03_diff.jpg")
	)
	material.set_shader_parameter(
		"mineral_normal", preload("res://scripts/valley/crossings/rock_face_03_nor_gl.jpg")
	)
	return material


func _ground(pixel: Vector2) -> Vector3:
	var p := Layout.pixels_to_world(pixel)
	return Vector3(p.x, Relief.height_at(p), p.y)


func _tint() -> Color:
	return Color(_rng.randf_range(.42, 1.), _rng.randf_range(.15, .83), 0., 1.)


func _shell(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	if (b - a).cross(c - a).dot(normal) > 0:
		_faces.append_array(PackedVector3Array([a, c, b, a, d, c]))
	else:
		_faces.append_array(PackedVector3Array([a, b, c, a, c, d]))


func _axe(direction: Vector3) -> Basis:
	var x := Vector3(direction.x, 0, direction.z).normalized()
	return Basis(x, Vector3.UP, Vector3(-x.z, 0, x.x))


func _cut_block(
	mesh: Batch, basis: Basis, center: Vector3, size: Vector3, bevel: float = .07, collidable: bool = false
) -> void:
	var hx := size.x * .5
	var hy := size.y * .5
	var hz := size.z * .5
	var rad := minf(bevel, minf(hx, minf(hy, hz)) * .47)
	var ring := PackedVector2Array(
		[
			Vector2(-hx + rad, -hz),
			Vector2(hx - rad, -hz),
			Vector2(hx, -hz + rad),
			Vector2(hx, hz - rad),
			Vector2(hx - rad, hz),
			Vector2(-hx + rad, hz),
			Vector2(-hx, hz - rad),
			Vector2(-hx, -hz + rad)
		]
	)
	var tint := _tint()
	var above := center + basis.y * hy
	var below := center - basis.y * hy
	for i in 8:
		var a := ring[i]
		var b := ring[(i + 1) % 8]
		var va := basis.x * a.x + basis.z * a.y
		var vb := basis.x * b.x + basis.z * b.y
		var inner_a := va - va.normalized() * rad * .84
		var inner_b := vb - vb.normalized() * rad * .84
		var topa := above + inner_a
		var topb := above + inner_b
		var top_side_a := above + va - basis.y * rad
		var top_side_b := above + vb - basis.y * rad
		var foot_a := below + va
		var foot_b := below + vb
		var outward := (va + vb).normalized()
		mesh.quad(foot_a, foot_b, top_side_b, top_side_a, outward, tint)
		mesh.quad(top_side_a, top_side_b, topb, topa, (outward + basis.y).normalized(), tint)
		mesh.triangle(above, topa, topb, basis.y, tint)
		mesh.triangle(below, foot_b, foot_a, -basis.y, tint)
		if collidable:
			_shell(foot_a, foot_b, topb, topa, outward)
			_faces.append_array(PackedVector3Array([above, topb, topa]))


func _clearance(position: Vector3) -> float:
	var px := Layout.world_to_pixels(Vector2(position.x, position.z))
	var closest := 1000000.
	for road in _routes:
		for i in range(road.size() - 1):
			var d := Geometry2D.get_closest_point_to_segment(px, road[i], road[i + 1]).distance_squared_to(
				px
			)
			closest = minf(closest, d)
	return sqrt(closest) * Layout.METERS_PER_PIXEL


func _sandstone_theatre() -> void:
	# Footprint read from the ink map. South gap opens onto the camp; broken
	# buttresses and missing rows retain the second route around the exterior.
	var center := _ground(Vector2(405, 422))
	var radii := Vector2(28.2, 19.4)
	const UNITS := 65
	for j in UNITS:
		var angle := (float(j) + .5) * TAU / UNITS
		var rim := center + Vector3(radii.x * cos(angle), 0., radii.y * sin(angle))
		if _clearance(rim) < 2.6:
			continue
		var lateral := Vector3(cos(angle) / radii.x, 0., sin(angle) / radii.y).normalized()
		var tangent := Vector3(-radii.x * sin(angle), 0., radii.y * cos(angle)).normalized()
		var basis := _axe(tangent)
		var span := Vector2(radii.x * sin(angle), radii.y * cos(angle)).length() * TAU / UNITS
		rim.y = Relief.height_at(Vector2(rim.x, rim.z))
		# Retaining wall and three gradated steps, interrupted around surviving doors.
		for level in 3:
			if level == 0 and j % 17 in [1, 2]:
				continue
			var step := rim - lateral * (3.24 - level * 1.02)
			if _clearance(step) < 2.0:
				continue
			var soil := Relief.height_at(Vector2(step.x, step.z))
			var h := .28 + level * .37
			step.y = soil + h * .5 - .12
			_cut_block(_ochre, basis, step, Vector3(span - .09, h + .24, 1.13), .085, true)
		var masonry_height := .75 + 2.0 * (.5 + .5 * sin(angle * 2.1 - .6)) + .38 * sin(angle * 7)
		if j % 14 in [4, 5, 6]:
			masonry_height *= .46
		var rows := maxi(1, roundi(masonry_height / .55))
		for k in rows:
			var n := 2 if (k + j) % 3 != 0 else 3
			for part in n:
				var at := rim + tangent * (span * ((part + .5) / n - .5))
				at.y += k * .55 + .14
				_cut_block(
					_ochre,
					basis,
					at,
					Vector3(span / n - .038, .58, 1.1 + _rng.randf_range(-.09, .09)),
					.065,
					k == 0 or (k == rows - 1)
				)
		if j % 6 == 2 and rows >= 2:
			_cut_block(
				_ochre,
				basis,
				rim + lateral * .55 + Vector3.UP * (rows * .30),
				Vector3(.80, rows * .65 + .46, 1.30),
				.12,
				true
			)
	# Four residual arcades rise above the ordinary boundary in the north curve.
	for angle in [3.7, 4.1, 4.48, 4.86, 5.23]:
		var p := center + Vector3(radii.x * cos(angle), 0., radii.y * sin(angle))
		p.y = Relief.height_at(Vector2(p.x, p.z)) + .8
		var tangent := Vector3(-radii.x * sin(angle), 0., radii.y * cos(angle)).normalized()
		_arch(_ochre, p, _axe(tangent), 1.83, 2.1, .50, .69)

	# Surviving wedges of the votive floor follow the earth and disappear back
	# under it toward the rim. Their joints and cuts are readable from overhead.
	var altar := center + Vector3(-.8, 0, 1.8)
	for band in [2.25, 2.68, 4.13, 4.58, 7.92]:
		var radial_tiles := ceili(TAU * float(band) / .89)
		for j in radial_tiles:
			var az := TAU * j / radial_tiles
			if (sin(az * 4.1 + band) * .53 + cos(az * 1.7 - band) * .42) > .67:
				continue
			var p := altar + Vector3(cos(az), 0., sin(az)) * float(band)
			p.y = Relief.height_at(Vector2(p.x, p.z)) - .032
			var heading := _axe(Vector3(-sin(az), 0., cos(az)))
			_cut_block(_ochre, heading, p, Vector3(TAU * band / radial_tiles - .035, .17, .32), .04)
	for a in [0.58, 2.25, 3.52, 4.93, 5.55]:
		for j in 7:
			var p := (
				center
				+ Vector3((radii.x - 4.2) * cos(a), 0., (radii.y - 3.5) * sin(a))
				+ Vector3(_rng.randf_range(-2.8, 2.8), 0., _rng.randf_range(-1.9, 1.9))
			)
			if _clearance(p) < 2.1:
				continue
			p.y = Relief.height_at(Vector2(p.x, p.z)) + .076
			var twist := Basis(Vector3.UP, _rng.randf() * TAU).rotated(
				Vector3.RIGHT, _rng.randf_range(-.28, .23)
			)
			_cut_block(
				_ochre,
				twist,
				p,
				Vector3(
					_rng.randf_range(.56, 1.28), _rng.randf_range(.30, .67), _rng.randf_range(.52, .80)
				),
				.13,
				true
			)


func _arch(
	mesh: Batch, origin: Vector3, basis: Basis, radius: float, spring: float, ring: float, half_depth: float
) -> void:
	var blocks := maxi(11, ceili(radius * 5))
	if blocks % 2 == 0:
		blocks += 1
	for i in blocks:
		var a := PI * float(i) / blocks + .004
		var b := PI * float(i + 1) / blocks - .004
		var extra := ring * .25 if i == blocks / 2 else 0.
		var outer := radius + ring + extra
		var vs := [
			Vector2(cos(a) * radius, spring + sin(a) * radius),
			Vector2(cos(b) * radius, spring + sin(b) * radius),
			Vector2(cos(b) * outer, spring + sin(b) * outer),
			Vector2(cos(a) * outer, spring + sin(a) * outer)
		]
		var ctr: Vector2 = (vs[0] + vs[1] + vs[2] + vs[3]) * .25
		var tint := _tint()
		for side in [-1., 1.]:
			var depth := float(side) * (half_depth + extra * .38)
			var pts := PackedVector3Array()
			for v: Vector2 in vs:
				var n := v + (ctr - v).normalized() * .046
				pts.append(origin + basis * Vector3(n.x, n.y, depth))
			mesh.quad(pts[0], pts[1], pts[2], pts[3], basis.z * float(side), tint)
			for k in 4:
				var m: Vector2 = vs[k]
				var n: Vector2 = vs[(k + 1) % 4]
				var out := basis * Vector3((m.x + n.x) * .5 - ctr.x, (m.y + n.y) * .5 - ctr.y, 0)
				var e0 := origin + basis * Vector3(m.x, m.y, depth - side * .049)
				var e1 := origin + basis * Vector3(n.x, n.y, depth - side * .049)
				mesh.quad(e0, e1, pts[(k + 1) % 4], pts[k], out + basis.z * float(side), tint)
				if side > 0:
					var f0 := origin + basis * Vector3(m.x, m.y, -depth + .049)
					var f1 := origin + basis * Vector3(n.x, n.y, -depth + .049)
					mesh.quad(f0, f1, e1, e0, out, tint)
					if k == 0:
						_shell(f0, f1, e1, e0, out)
	for side in [-1., 1.]:
		var shaft := origin + basis.x * float(side) * (radius + ring * .52)
		var courses := ceili(spring / .62)
		for i in courses:
			var h := spring / courses
			_cut_block(
				mesh,
				basis,
				shaft + Vector3.UP * ((i + .5) * h),
				Vector3(ring * 1.14, h - .016, half_depth * 2),
				.046,
				true
			)


func _watch_wall() -> void:
	var points := PackedVector2Array(
		[
			Vector2(630, 166),
			Vector2(671, 169),
			Vector2(718, 176),
			Vector2(772, 184),
			Vector2(832, 181),
			Vector2(875, 178),
			Vector2(912, 184),
			Vector2(939, 188),
			Vector2(975, 194),
			Vector2(1021, 182),
			Vector2(1071, 174),
			Vector2(1110, 158),
			Vector2(1154, 147)
		]
	)
	for i in range(points.size() - 1):
		var a := _ground(points[i])
		var b := _ground(points[i + 1])
		var horizontal := Vector3(b.x - a.x, 0, b.z - a.z)
		var basis := _axe(horizontal)
		var count := ceili(horizontal.length() / 2.4)
		var width := horizontal.length() / count
		for j in count:
			var p := a.lerp(b, (j + .5) / count)
			# Keep an actual open gate and the return branch in its lee.
			if _clearance(p) < 4.9:
				continue
			p.y = Relief.height_at(Vector2(p.x, p.z))
			var ruin := 1.0 if i not in [0, 1, 10, 11] else .57 + .23 * sin(j * 1.6 + i)
			var levels := maxi(3, roundi(7 * ruin))
			_cut_block(
				_mortar,
				basis,
				p + Vector3.UP * (levels * .34 - .34),
				Vector3(width + .02, levels * .68 + .77, 2.55),
				.085,
				true
			)
			for k in levels:
				for side in [-1., 1.]:
					var divs := 2 if (k + j) % 2 == 0 else 1
					for part in divs:
						var at := (
							p
							+ basis.x * (width * ((part + .5) / divs - .5))
							+ basis.z * (1.31 * float(side))
							+ Vector3.UP * (k * .68 + .23)
						)
						_cut_block(_basalt, basis, at, Vector3(width / divs - .040, .655, .22), .062)
			_cut_block(
				_basalt,
				basis,
				p + Vector3.UP * (levels * .68 - .04),
				Vector3(width - .013, .28, 2.91),
				.09,
				true
			)
			if j % 2 != 1:
				_cut_block(
					_basalt,
					basis,
					p + Vector3.UP * (levels * .68 + .32),
					Vector3(width * .57, .62, 2.70),
					.09,
					true
				)
			if j == 0:
				var h := levels * .68 + .37
				_cut_block(
					_basalt,
					basis,
					p + basis.z * 1.13 + Vector3.UP * (h * .5 - .12),
					Vector3(1.11, h, 1.35),
					.13,
					true
				)
	var gate := _ground(Vector2(927, 186))
	# The tall arch is bonded into thick battered shoulders and a continuous roof course.
	_arch(_basalt, gate, Basis.IDENTITY, 3.2, 3.76, .87, 1.42)
	for side in [-1., 1.]:
		for row in 11:
			var h: float = row * .71 + .23
			var extent := 4.04
			if h > 3.76:
				extent = sqrt(maxf(0., 4.10 * 4.10 - (h - 3.76) * (h - 3.76))) + .10
			var count := maxi(1, ceili((7.15 - extent) / 1.64))
			for j in count:
				var x := lerpf(extent, 7.15, (j + .5) / count) * float(side)
				var d := (7.15 - extent) / count
				_cut_block(
					_basalt,
					Basis.IDENTITY,
					gate + Vector3(x, h, 0),
					Vector3(d - .026, .71, 2.71),
					.072,
					row % 3 == 0
				)
		_cut_block(
			_mortar,
			Basis.IDENTITY,
			gate + Vector3(float(side) * 5.69, -1.24, 0),
			Vector3(4.67, 2.36, 2.67),
			.085,
			true
		)
		_cut_block(
			_basalt,
			Basis.IDENTITY,
			gate + Vector3(float(side) * 6.65, 3.60, 1.15),
			Vector3(.95, 7.75, 1.9),
			.18,
			true
		)
		for k in 2:
			_cut_block(
				_basalt,
				Basis.IDENTITY,
				gate + Vector3(float(side) * (2.05 + k * 3.67), 8.15, 0),
				Vector3(3.66, .47, 3.35),
				.082
			)
	_cut_block(_basalt, Basis.IDENTITY, gate + Vector3.UP * 8.49, Vector3(14.54, .24, 3.03), .080)
	for i in 6:
		_cut_block(
			_basalt,
			Basis.IDENTITY,
			gate + Vector3((i - 2.5) * 2.36, 8.87, 0),
			Vector3(1.03, .80, 2.76),
			.10
		)

	# Inner archivolt, impost bands and paired recessed panels give the gate a
	# dressed front and a visible depth at human scale.
	_arch(_mortar, gate + Vector3(0, 0, 1.25), Basis.IDENTITY, 3.21, 3.76, .31, .34)
	for sgn in [-1., 1.]:
		for z in [1.38, -1.35]:
			_cut_block(
				_mortar,
				Basis.IDENTITY,
				gate + Vector3(5.6 * float(sgn), 3.68, z),
				Vector3(3.25, .27, .42),
				.09
			)
		for j in 4:
			var p := gate + Vector3((4.38 + j * .65) * float(sgn), 6.20, 1.37)
			_cut_block(_mortar, Basis.IDENTITY, p, Vector3(.19, 1.57, .24), .079)
	for i in 22:
		var p := gate + Vector3(-6.82 + i * .65, 7.73, 1.44)
		_cut_block(_basalt, Basis.IDENTITY, p, Vector3(.39, .29, .38), .074)

	# Paired sculptures read at the edge of the gate and leave its clear span intact.
	for side in [-1., 1.]:
		var foot := gate + Vector3(6.05 * float(side), 0, 4.25)
		foot.y = Relief.height_at(Vector2(foot.x, foot.z))
		var watchman := Effigy.instantiate() as Node3D
		watchman.name = "WestSentinel" if side < 0 else "EastSentinel"
		watchman.position = foot
		watchman.rotation.y = -float(side) * .12
		watchman.scale = Vector3.ONE * 1.18
		add_child(watchman)
		var material := _material(Color("#697169"), Color("#3d4343"), Color("#506347"))
		for obj in watchman.find_children("*", "MeshInstance3D", true, false):
			var mesh := obj as MeshInstance3D
			for k in mesh.mesh.get_surface_count():
				if k == 0:
					mesh.set_surface_override_material(k, material)
				else:
					var slit := StandardMaterial3D.new()
					slit.albedo_color = Color("#182226")
					slit.roughness = .98
					mesh.set_surface_override_material(k, slit)
		_cut_block(
			_basalt, Basis.IDENTITY, foot + Vector3.DOWN * 1.22, Vector3(4.77, 2.70, 4.17), .16, true
		)
		# The sitting figure's footprint is also the plinth's solid core.
		var body := StaticBody3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(4., 4.0, 3.30)
		var col := CollisionShape3D.new()
		col.shape = box
		body.position = foot + Vector3.UP * 1.98
		body.add_child(col)
		add_child(body)


func _stele() -> void:
	# Leave the pilgrim's destination tile clear beside the marker.
	var spot := _ground(Layout.STELE_PIXEL)
	var basis := Basis(Vector3.UP, -.24)
	for i in 3:
		var r := 2.75 - i * .36
		for j in 18:
			var az := TAU * j / 18.
			var radial := Vector3(cos(az), 0, sin(az))
			var axis := _axe(Vector3(-sin(az), 0., cos(az)))
			_cut_block(
				_snowstone,
				axis,
				spot + radial * (r - .26) + Vector3.UP * (i * .17 + .04),
				Vector3(r * .333, .19, .59),
				.052,
				true
			)
	var monument := OathStele.instantiate() as Node3D
	monument.name = "OathStele"
	monument.transform = Transform3D(basis, spot)
	add_child(monument)
	# Use the carved silhouette as the static collision without changing the
	# ending's approach path or its stopping point on the top step.
	for mesh: MeshInstance3D in monument.find_children("*", "MeshInstance3D", true, false):
		var local_transform := global_transform.affine_inverse() * mesh.global_transform
		for vertex in mesh.mesh.get_faces():
			_faces.append(local_transform * vertex)


# A wayside fire signal. Its low platform and slotted iron basket follow the
# northern uphill path just past the traveller's stopping point.
func _old_beacon() -> void:
	var center := _ground(Vector2(379, 122))
	var soot := Batch.new()
	var metal := Batch.new()
	var fuel := Batch.new()
	for course in 3:
		var outer := 2.61 - course * .29
		var inner := outer - .69
		var n := 18 - course
		for j in n:
			var a := TAU * (j + float(course % 2) * .5) / n
			var r := (outer + inner) * .5
			var p := center + Vector3(cos(a), 0, sin(a)) * r
			var ground := Relief.height_at(Vector2(p.x, p.z))
			var top := center.y + .19 + course * .33
			var bottom := minf(ground - .20, top - .40)
			p.y = (bottom + top) * .5
			var b := _axe(Vector3(-sin(a), 0, cos(a)))
			_cut_block(_mortar, b, p, Vector3(r * TAU / n - .027, top - bottom, .72), .075, true)
	# Oven-black stone drum above the older windward steps.
	for j in 12:
		var a := TAU * j / 12.
		var radial := Vector3(cos(a), 0, sin(a))
		var p := center + radial * 1.40 + Vector3.UP * .62
		var b := _axe(Vector3(-sin(a), 0, cos(a)))
		_cut_block(soot, b, p, Vector3(.77, .61, .48), .065, true)
	# Solid ash bed capped by a single firestone. Four iron feet tie the basket to it.
	soot.cylinder(
		center + Vector3.DOWN * .36, center + Vector3.UP * .68, 1.35, 1.32, 38, Color(.40, .14, 0., 1.)
	)
	soot.cylinder(
		center + Vector3.UP * .64, center + Vector3.UP * .79, 1.38, 1.29, 38, Color(.58, .11, 0., 1.)
	)
	for j in 4:
		var a := TAU * j / 4. + .38
		var foot := Vector3(cos(a), 0., sin(a))
		var bottom := center + foot * .65 + Vector3.UP * .70
		var shoulder := center + foot * .79 + Vector3.UP * 1.19
		metal.cylinder(bottom, shoulder, .065, .055, 11, Color("#3b3831"))
	for i in range(24):
		var angle := TAU * i / 24.
		var next_angle := TAU * (i + 1) / 24.
		var dir := Vector3(cos(angle), 0, sin(angle))
		var next := Vector3(cos(next_angle), 0, sin(next_angle))
		var foot := center + Vector3.UP * .86 + dir * .58
		var upper := center + Vector3.UP * 1.36 + dir * 1.02
		var foot_next := center + Vector3.UP * .86 + next * .58
		var upper_next := center + Vector3.UP * 1.36 + next * 1.02
		var col := Color("#38312a")
		metal.quad(foot, foot_next, upper_next, upper, dir - Vector3.UP * .7, col)
		metal.quad(upper, upper_next, foot_next, foot, -dir + Vector3.UP * .7, col)
		metal.cylinder(upper, upper_next, .040, .040, 8, Color("#51483c"))
		var brim := center + Vector3.UP * 1.88 + dir * 1.15
		var brim_next := center + Vector3.UP * 1.88 + next * 1.15
		metal.cylinder(brim, brim_next, .045, .045, 9, Color("#50483f"))
		if i % 2 == 0:
			metal.cylinder(upper, brim, .039, .047, 8, Color("#493e33"))
	for j in 6:
		var a := j * 2.4
		var r := Vector3(cos(a), 0, sin(a))
		var p := center + Vector3.UP * (1.18 + j * .03)
		fuel.cylinder(p - r * .66, p + r * .60, .12, .10, 10, Color("#30261e"))
	var charcoal := StandardMaterial3D.new()
	charcoal.roughness = .98
	charcoal.vertex_color_use_as_albedo = true
	charcoal.vertex_color_is_srgb = true
	metal.emit(self, "BeaconFireBasket", charcoal)
	fuel.emit(self, "BeaconFuel", charcoal)
	soot.emit(
		self, "SmokeStainedFoundation", _material(Color("#544b40"), Color("#272420"), Color("#686346"))
	)
	var flame := ShaderMaterial.new()
	flame.shader = preload("res://scripts/valley/look/ember_fire.gdshader")
	for j in 7:
		var blade := QuadMesh.new()
		var h := 1.05 + .38 * sin(j * 2.47)
		blade.size = Vector2(.51, h)
		var tongue := MeshInstance3D.new()
		tongue.mesh = blade
		tongue.material_override = flame
		tongue.position = center + Vector3(cos(j * 2.52) * .21, 1.49 + h * .44, sin(j * 2.52) * .23)
		tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tongue)
	var emberlight := OmniLight3D.new()
	emberlight.name = "OldHillBeaconEmbers"
	emberlight.position = center + Vector3.UP * 1.84
	emberlight.light_color = Color("#ff924c")
	emberlight.light_energy = 1.45
	emberlight.omni_range = 8.
	add_child(emberlight)
