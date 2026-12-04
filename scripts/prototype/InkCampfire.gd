extends Node3D
## Ink-illustration look prototype: a ruined campfire arena built only from code,
## boxes and tubes. No hand-drawn textures. Run this scene directly (F6).
## WASD / arrows pan, mouse wheel zooms, F12 saves a screenshot to user://.

const SURFACE := preload("res://scripts/prototype/ink_surface.gdshader")
const HULL := preload("res://scripts/prototype/ink_hull.gdshader")
const GRASS := preload("res://scripts/prototype/ink_grass.gdshader")
const POST := preload("res://scripts/prototype/ink_post.gdshader")
const FLAME := preload("res://scripts/prototype/ink_flame.gdshader")
const GLOW := preload("res://scripts/prototype/ink_fire_glow.gdshader")
const STROKES := preload("res://scripts/prototype/ink_fire_strokes.gdshader")

const INK := Color("#0f1416")
const FIRE_POS := Vector3(0.6, 0.0, -0.2)
const ARENA_R := 5.6

var rng := RandomNumberGenerator.new()
var unit_box := BoxMesh.new()
var camera: Camera3D
var cam_target := Vector3(0.0, 0.3, -2.5)
var cam_distance := 18.8
var fire_light: OmniLight3D
var stone_mat: ShaderMaterial
var brick_mat: ShaderMaterial
var rock_mat: ShaderMaterial
var wood_mat: ShaderMaterial
var steel_mat: ShaderMaterial
var grass_mats: Array[ShaderMaterial] = []

func _ready() -> void:
	rng.seed = 1723
	_make_materials()
	_environment()
	_camera()
	_lights()
	_ground()
	_ring_wall()
	_stairs_and_plateau()
	_ruins()
	_cliffs()
	_arena_props()
	_tree()
	_vegetation()
	_fire()
	_post()

# ---------------------------------------------------------------- materials

func _surface(color: Color, pattern: int, jitter := 0.0, box := true, hull_w := 0.03, scale := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("ink_color", INK)
	m.set_shader_parameter("pattern", pattern)
	m.set_shader_parameter("pattern_scale", scale)
	m.set_shader_parameter("block_jitter", jitter)
	m.set_shader_parameter("box_edges", box)
	if hull_w > 0.0:
		var h := ShaderMaterial.new()
		h.shader = HULL
		h.set_shader_parameter("ink_color", INK)
		h.set_shader_parameter("width", hull_w)
		h.set_shader_parameter("mode", 1 if box else 0)
		h.set_shader_parameter("block_jitter", jitter)
		m.next_pass = h
	return m

func _make_materials() -> void:
	stone_mat = _surface(Color("#7f988b"), 1, 0.09, true, 0.03, 1.2)
	brick_mat = _surface(Color("#6f8a84"), 1, 0.05, true, 0.022, 1.8)
	rock_mat = _surface(Color("#5d7378"), 1, 0.6, true, 0.04, 0.5)
	wood_mat = _surface(Color("#3a3d44"), 2, 0.0, false, 0.03)
	steel_mat = _surface(Color("#2c3034"), 0, 0.0, true, 0.02)
	for pair in [[Color("#5f8f5c"), Color("#86ad73"), 0], [Color("#4f7d58"), Color("#6f9a66"), 1], [Color("#6b8f63"), Color("#97b07b"), 0]]:
		var g := ShaderMaterial.new()
		g.shader = GRASS
		g.set_shader_parameter("fill_a", pair[0])
		g.set_shader_parameter("fill_b", pair[1])
		g.set_shader_parameter("ink_color", INK)
		g.set_shader_parameter("kind", pair[2])
		grass_mats.append(g)

# ---------------------------------------------------------------- world setup

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#22302f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#7f9e98")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _camera() -> void:
	camera = Camera3D.new()
	camera.fov = 42.0
	camera.far = 120.0
	add_child(camera)
	_place_camera()

func _place_camera() -> void:
	var dir := Vector3(0.0, 0.78, 0.63).normalized()
	camera.position = cam_target + dir * cam_distance
	camera.look_at(cam_target, Vector3.UP)

func _lights() -> void:
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-62, 38, 0)
	moon.light_color = Color("#a9c6c4")
	moon.light_energy = 0.55
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 45.0
	add_child(moon)
	fire_light = OmniLight3D.new()
	fire_light.position = FIRE_POS + Vector3(0, 1.1, 0)
	fire_light.light_color = Color("#ff7c28")
	fire_light.light_energy = 2.9
	fire_light.omni_range = 9.2
	fire_light.omni_attenuation = 1.15
	fire_light.shadow_enabled = false
	add_child(fire_light)

func _process(delta: float) -> void:
	var step := floorf(Time.get_ticks_msec() / 100.0)
	fire_light.light_energy = 2.9 * (0.92 + 0.16 * fposmod(sin(step * 12.9898) * 43758.5453, 1.0))
	var move := Vector3(Input.get_axis("ui_left", "ui_right"), 0, Input.get_axis("ui_up", "ui_down"))
	if Input.is_key_pressed(KEY_A): move.x -= 1
	if Input.is_key_pressed(KEY_D): move.x += 1
	if Input.is_key_pressed(KEY_W): move.z -= 1
	if Input.is_key_pressed(KEY_S): move.z += 1
	if move != Vector3.ZERO:
		cam_target += move.normalized() * delta * 6.0
		_place_camera()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_distance = maxf(cam_distance - 0.8, 6.0)
			_place_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_distance = minf(cam_distance + 0.8, 30.0)
			_place_camera()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_F12:
		get_viewport().get_texture().get_image().save_png("user://ink_campfire_%d.png" % Time.get_ticks_msec())

# ---------------------------------------------------------------- helpers

func _block(pos: Vector3, size: Vector3, basis: Basis, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = unit_box
	mi.material_override = mat
	mi.transform = Transform3D(basis * Basis.from_scale(size), pos)
	add_child(mi)
	return mi

func _wobble(amount: float) -> Basis:
	return Basis.from_euler(Vector3(rng.randf_range(-amount, amount), rng.randf_range(-amount, amount), rng.randf_range(-amount, amount)))

# ---------------------------------------------------------------- terrain

func _ground() -> void:
	var g := _surface(Color("#4c7460"), 3, 0.0, false, 0.0, 1.0)
	g.set_shader_parameter("albedo_alt", Color("#7c7a62"))
	g.set_shader_parameter("alt_center", FIRE_POS)
	g.set_shader_parameter("alt_radius", 3.5)
	var platform := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = ARENA_R - 0.2
	cyl.bottom_radius = ARENA_R - 0.2
	cyl.height = 1.25
	cyl.radial_segments = 48
	platform.mesh = cyl
	platform.position = Vector3(0, -0.625, 0)
	platform.material_override = g
	add_child(platform)

	var low := _surface(Color("#40605a"), 3, 0.0, false, 0.0, 0.8)
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	plane.mesh = pm
	plane.position = Vector3(0, -1.25, 0)
	plane.material_override = low
	add_child(plane)

func _ring_wall() -> void:
	var start := -0.3 * PI
	var finish := 1.08 * PI
	var h := 0.42
	for course in 5:
		var y := -1.25 + course * h + h * 0.5
		var a := start + (0.0 if course % 2 == 0 else 0.07)
		var r := ARENA_R + 0.15 - course * 0.04
		while a < finish:
			var length := rng.randf_range(0.75, 1.25)
			var da := length / r
			var mid := a + da * 0.5
			var end_fade := minf(mid - start, finish - mid) / 0.5
			var missing := 0.02 + 0.12 * course + (0.5 if end_fade < 1.0 and course > 1 else 0.0)
			if rng.randf() > missing:
				var pos := Vector3(cos(mid) * r, y, sin(mid) * r)
				var yaw := -mid - PI * 0.5
				var size := Vector3(length * 0.96, h * 0.94, rng.randf_range(0.6, 0.75))
				if course == 4:
					size = Vector3(length * 0.98, 0.28, 0.85)
					pos.y = -1.25 + 4 * h + 0.14
				_block(pos, size, Basis(Vector3.UP, yaw) * _wobble(0.03), stone_mat)
			a += da
	# A few toppled capstones on the arena floor and outside the wall.
	for i in 5:
		var ang := rng.randf_range(start, finish)
		var rr := ARENA_R + rng.randf_range(0.9, 2.2)
		var pos := Vector3(cos(ang) * rr, -1.05, sin(ang) * rr)
		_block(pos, Vector3(0.9, 0.35, 0.6), Basis(Vector3.UP, rng.randf() * TAU) * _wobble(0.25), stone_mat)

func _stairs_and_plateau() -> void:
	var dir := Vector3(cos(1.32 * PI), 0, sin(1.32 * PI))
	var side := Vector3(-dir.z, 0, dir.x)
	var yaw := atan2(-dir.z, dir.x)
	for s in 7:
		var top := 0.18 * (s + 1)
		var center := dir * (ARENA_R - 0.3 + s * 0.55)
		var height := top + 1.25
		var parts := 3
		for k in parts:
			var off := side * ((k - (parts - 1) * 0.5) * 0.8 + rng.randf_range(-0.05, 0.05))
			var pos := center + off + Vector3(0, top - height * 0.5, 0)
			if rng.randf() < 0.1 and s > 2:
				continue
			_block(pos, Vector3(0.55, height, 0.78), Basis(Vector3.UP, yaw) * _wobble(0.02), stone_mat)
	var plateau := _surface(Color("#4f7466"), 3, 0.0, false, 0.0, 1.0)
	var top_y := 1.3
	var box := MeshInstance3D.new()
	box.mesh = unit_box
	box.material_override = plateau
	box.transform = Transform3D(Basis.from_scale(Vector3(60, top_y + 1.25, 30)), Vector3(0, (top_y - 1.25) * 0.5, -10.0 - 15.0))
	add_child(box)
	# Stepped ruined retaining wall along the plateau front edge (replaces raw giant cubes).
	_brick_wall(Vector3(-7.5, -1.25, -9.8), 0.06, 9.5, 2.9, [[-1.5, 0.85, 1.4]])
	_brick_wall(Vector3(3.2, -1.25, -9.6), -0.08, 10.5, 2.7, [[0.6, 0.9, 1.5]])
	_brick_wall(Vector3(12.2, -1.25, -10.2), -0.22, 6.5, 2.5, [])

func _brick_wall(origin: Vector3, yaw: float, length: float, height: float, arches: Array) -> void:
	var bw := 0.6
	var bh := 0.3
	var depth := 0.5
	var basis := Basis(Vector3.UP, yaw)
	var rows := int(height / bh)
	var phase := rng.randf() * 10.0
	for r in rows:
		var x := -length * 0.5 - (bw * 0.5 if r % 2 == 1 else 0.0)
		while x < length * 0.5:
			var cx := x + bw * 0.5
			var y := r * bh + bh * 0.5
			var top := height * (0.5 + 0.5 * (0.5 + 0.5 * sin(cx * 0.9 + phase) * cos(cx * 0.37 + phase * 2.0)))
			var skip := y > top or rng.randf() < 0.035
			for arch in arches:
				var dx: float = cx - arch[0]
				if absf(dx) < arch[1] + 0.05 and (y < arch[2] or Vector2(dx, y - arch[2]).length() < arch[1] + 0.12):
					skip = true
			if not skip:
				var p := origin + basis * Vector3(cx, y, rng.randf_range(-0.03, 0.03))
				_block(p, Vector3(bw * 0.95, bh * 0.9, depth), basis * _wobble(0.02), brick_mat)
			x += bw
	for arch in arches:
		var n := 11
		for i in n:
			var t := PI * (i + 0.5) / n
			var rr: float = arch[1] + 0.2
			var lp := Vector3(arch[0] + cos(t) * rr, arch[2] + sin(t) * rr, 0.0)
			var top := height * (0.5 + 0.5 * (0.5 + 0.5 * sin(lp.x * 0.9 + phase) * cos(lp.x * 0.37 + phase * 2.0)))
			if lp.y > top + 0.35:
				continue
			_block(origin + basis * lp, Vector3(0.24, 0.42, depth * 1.15), basis * Basis(Vector3(0, 0, 1), t - PI * 0.5), stone_mat)
		# Stone jambs under the arch.
		for side in [-1.0, 1.0]:
			var jx: float = arch[0] + side * (arch[1] + 0.18)
			_block(origin + basis * Vector3(jx, arch[2] * 0.5, 0), Vector3(0.34, arch[2], depth * 1.15), basis, stone_mat)

func _ruins() -> void:
	var y := 1.3
	_brick_wall(Vector3(-5.5, y, -13.5), 0.12, 7.5, 4.2, [[-1.2, 0.75, 1.5], [1.6, 0.6, 1.3]])
	_brick_wall(Vector3(4.5, y, -12.5), -0.25, 6.0, 3.4, [[0.3, 0.7, 1.4]])
	_brick_wall(Vector3(-1.0, y, -18.0), 0.0, 10.0, 5.5, [[-2.5, 0.8, 2.0], [0.8, 0.8, 2.0], [3.6, 0.6, 1.6]])
	# Low broken stub walls in front.
	_brick_wall(Vector3(0.6, y, -11.2), 0.05, 3.0, 1.2, [])
	_brick_wall(Vector3(8.5, y, -15.0), -0.6, 4.0, 2.4, [[0.0, 0.55, 1.2]])

func _cliffs() -> void:
	# Low broken ruin pillars and rubble framing the far left/right edges (avoid giant monolith boxes).
	_brick_wall(Vector3(-11.5, -1.25, -4.5), 1.35, 7.5, 2.8, [[0.0, 0.75, 1.3]])
	_brick_wall(Vector3(11.8, -1.25, -3.5), -1.4, 7.0, 2.6, [[0.0, 0.7, 1.2]])
	for i in 10:
		var left := i % 2 == 0
		var x := (-1.0 if left else 1.0) * rng.randf_range(11.5, 16.0)
		var z := rng.randf_range(-16.0, 5.0)
		var h := rng.randf_range(1.4, 3.4)
		var w := rng.randf_range(1.4, 2.8)
		_block(Vector3(x, -1.25 + h * 0.5, z), Vector3(w, h, rng.randf_range(1.4, 2.5)), Basis(Vector3.UP, rng.randf() * 0.8) * _wobble(0.1), rock_mat)

func _arena_props() -> void:
	# Fallen slabs and benches like the reference.
	_block(Vector3(-0.6, 0.18, 3.0), Vector3(2.0, 0.36, 0.7), Basis(Vector3.UP, 0.18) * _wobble(0.03), stone_mat)
	_block(Vector3(3.3, 0.15, 1.6), Vector3(1.6, 0.3, 0.6), Basis(Vector3.UP, -0.9) * _wobble(0.05), stone_mat)
	_block(Vector3(-1.6, 0.12, -2.8), Vector3(1.4, 0.24, 0.55), Basis(Vector3.UP, 0.6) * _wobble(0.04), stone_mat)
	_block(Vector3(2.8, 0.2, -2.9), Vector3(0.5, 0.4, 0.5), _wobble(0.2), stone_mat)
	# Inner curb of worn steps around the fire, echoing the reference's broken ring.
	var r := 3.0
	var a := -0.15 * PI
	while a < 0.65 * PI:
		var len := rng.randf_range(0.55, 0.8)
		var da := len / r
		if rng.randf() > 0.15:
			var mid := a + da * 0.5
			var pos := FIRE_POS + Vector3(cos(mid) * r, 0.1, sin(mid) * r)
			_block(pos, Vector3(len * 0.94, 0.2, 0.5), Basis(Vector3.UP, -mid - PI * 0.5) * _wobble(0.04), stone_mat)
		a += da
	for i in 22:
		var ang := rng.randf() * TAU
		var rr := rng.randf_range(1.2, ARENA_R - 0.8)
		var s := rng.randf_range(0.1, 0.22)
		_block(Vector3(cos(ang) * rr, s * 0.3, sin(ang) * rr), Vector3(s, s * 0.7, s * 0.9), Basis(Vector3.UP, rng.randf() * TAU) * _wobble(0.3), stone_mat)

# ---------------------------------------------------------------- tree

func _tree() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := Vector3(-3.3, 0.0, 0.6)
	_branch(st, base, Vector3(-0.12, 1.0, -0.08).normalized(), 4.4, 0.42, 0, 0.0, base)
	for i in 6:
		var a := TAU * i / 6.0 + rng.randf() * 0.6
		_branch(st, base + Vector3(0, 0.5, 0), Vector3(cos(a), -0.45, sin(a)).normalized(), 1.5, 0.2, 3, 0.0, base)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = wood_mat
	add_child(mi)

func _branch(st: SurfaceTool, start: Vector3, dir: Vector3, length: float, radius: float, depth: int, v_start: float, root: Vector3) -> void:
	var segs := 6
	var pos := start
	var d := dir
	var v := v_start
	var seg_len := length / segs
	for s in segs:
		var away := Vector3(pos.x - FIRE_POS.x, 0, pos.z - FIRE_POS.z).normalized() * 0.12 * depth
		var bend := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.5), rng.randf_range(-1, 1)) * 0.3
		var nd := (d + bend + away).normalized()
		var nxt := pos + nd * seg_len
		var r0 := maxf(radius * (1.0 - 0.6 * s / segs), 0.012)
		var r1 := maxf(radius * (1.0 - 0.6 * (s + 1) / segs), 0.012)
		_tube(st, pos, nxt, r0, r1, v, v + seg_len)
		v += seg_len
		if depth < 4 and s >= 2 and rng.randf() < 0.4:
			var side := nd.cross(Vector3.UP)
			if side.length() < 0.1:
				side = Vector3.RIGHT
			side = side.normalized().rotated(nd, rng.randf() * TAU)
			_branch(st, nxt, (nd * 0.6 + side * 0.85 + Vector3.UP * 0.2).normalized(), length * 0.55, r1 * 0.7, depth + 1, v, root)
		pos = nxt
		d = nd
	if depth < 4:
		for k in 2:
			var side := d.cross(Vector3.UP)
			if side.length() < 0.1:
				side = Vector3.RIGHT
			side = side.normalized().rotated(d, rng.randf() * TAU)
			_branch(st, pos, (d + side * 0.75).normalized(), length * 0.62, maxf(radius * 0.4, 0.012) * 0.85, depth + 1, v, root)

func _tube(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, v0: float, v1: float) -> void:
	var sides := 7
	var axis := (b - a).normalized()
	var ref := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var t := axis.cross(ref).normalized()
	var bt := axis.cross(t)
	var circ := TAU * (r0 + r1) * 0.5
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var n0 := t * cos(a0) + bt * sin(a0)
		var n1 := t * cos(a1) + bt * sin(a1)
		var u0 := circ * i / sides
		var u1 := circ * (i + 1) / sides
		var p00 := a + n0 * r0
		var p01 := a + n1 * r0
		var p10 := b + n0 * r1
		var p11 := b + n1 * r1
		_tri(st, [p00, p10, p11], [n0, n0, n1], [Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1)])
		_tri(st, [p00, p11, p01], [n0, n1, n1], [Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0)])

func _tri(st: SurfaceTool, p: Array, n: Array, uv: Array) -> void:
	var face: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
	var avg: Vector3 = n[0] + n[1] + n[2]
	var order := [0, 1, 2] if face.dot(avg) < 0.0 else [0, 2, 1]
	for i in order:
		st.set_normal(n[i])
		st.set_uv(uv[i])
		st.add_vertex(p[i])

# ---------------------------------------------------------------- vegetation

func _card(pos: Vector3, size: Vector2, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	q.center_offset = Vector3(0, size.y * 0.5, 0)
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var to_cam := camera.global_position - pos
	var yaw := atan2(to_cam.x, to_cam.z) + rng.randf_range(-0.22, 0.22)
	mi.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.42), pos)
	add_child(mi)

func _clump(pos: Vector3, n: int, leafy := false) -> void:
	for i in n:
		var p := pos + Vector3(rng.randf_range(-0.45, 0.45), 0, rng.randf_range(-0.35, 0.35))
		if leafy and rng.randf() < 0.55:
			_card(p, Vector2(1.25, 1.05) * rng.randf_range(0.8, 1.25), grass_mats[1])
		else:
			var m := grass_mats[0] if rng.randf() < 0.6 else grass_mats[2]
			_card(p, Vector2(1.2, 1.0) * rng.randf_range(0.75, 1.25), m)

func _vegetation() -> void:
	# Hugging the inside of the ring wall.
	for i in 44:
		var a := rng.randf_range(-0.35 * PI, 1.15 * PI)
		var r := rng.randf_range(3.9, 5.1)
		_clump(Vector3(cos(a) * r, 0.0, sin(a) * r), rng.randi_range(2, 4), rng.randf() < 0.4)
	# Thick patch in the foreground between the fire and the wall.
	for i in 18:
		var p := Vector3(rng.randf_range(-3.0, 2.8), 0.0, rng.randf_range(1.9, 4.4))
		_clump(p, rng.randi_range(2, 4), rng.randf() < 0.42)
	# Around the tree roots.
	for i in 10:
		var a := rng.randf() * TAU
		_clump(Vector3(-3.3, 0, 0.6) + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.6, 1.6), 3, true)
	# Outside the wall and on the plateau.
	for i in 48:
		var a := rng.randf() * TAU
		var r := rng.randf_range(6.2, 11.2)
		var p := Vector3(cos(a) * r, -1.25, sin(a) * r)
		if p.z < -9.5:
			p.y = 1.3
		_clump(p, rng.randi_range(1, 3), rng.randf() < 0.35)
	for i in 36:
		_clump(Vector3(rng.randf_range(-12, 12), 1.3, rng.randf_range(-19.0, -10.4)), rng.randi_range(1, 3), rng.randf() < 0.35)

# ---------------------------------------------------------------- fire

func _fire() -> void:
	for i in 9:
		var a := TAU * i / 9.0
		_block(FIRE_POS + Vector3(cos(a) * 0.55, 0.08, sin(a) * 0.45), Vector3(0.22, 0.16, 0.18), Basis(Vector3.UP, a) * _wobble(0.2), stone_mat)
	for i in 4:
		var a := TAU * i / 4.0 + 0.3
		var log_basis := Basis(Vector3.UP, a) * Basis(Vector3(0, 0, 1), 0.35)
		_block(FIRE_POS + Vector3(cos(a) * 0.12, 0.12, sin(a) * 0.12), Vector3(0.7, 0.1, 0.1), log_basis, wood_mat if false else steel_mat)
	# Sword planted beside the fire.
	var sword_basis := Basis(Vector3(0, 0, 1), 0.12) * Basis(Vector3(1, 0, 0), -0.08)
	var hilt := FIRE_POS + Vector3(0.05, 0.0, -0.15)
	_block(hilt + sword_basis * Vector3(0, 0.55, 0), Vector3(0.07, 1.1, 0.025), sword_basis, steel_mat)
	_block(hilt + sword_basis * Vector3(0, 1.12, 0), Vector3(0.3, 0.05, 0.06), sword_basis, steel_mat)
	_block(hilt + sword_basis * Vector3(0, 1.3, 0), Vector3(0.05, 0.32, 0.05), sword_basis, steel_mat)

	var glow_mat := ShaderMaterial.new()
	glow_mat.shader = GLOW
	glow_mat.render_priority = 1
	var glow := MeshInstance3D.new()
	var gp := PlaneMesh.new()
	gp.size = Vector2(6.5, 6.5)
	glow.mesh = gp
	glow.position = FIRE_POS + Vector3(0, 0.03, 0)
	glow.material_override = glow_mat
	add_child(glow)

	var stroke_mat := ShaderMaterial.new()
	stroke_mat.shader = STROKES
	stroke_mat.render_priority = 2
	var strokes := MeshInstance3D.new()
	var sp := PlaneMesh.new()
	sp.size = Vector2(4.4, 4.4)
	strokes.mesh = sp
	strokes.position = FIRE_POS + Vector3(0, 0.04, 0)
	strokes.material_override = stroke_mat
	add_child(strokes)

	for spec in [[Vector2(0.75, 1.0), Vector3(0, 0.0, 0), 0.0], [Vector2(0.5, 0.7), Vector3(0.18, 0.0, 0.08), 5.0], [Vector2(0.45, 0.6), Vector3(-0.17, 0.0, 0.05), 11.0]]:
		var fm := ShaderMaterial.new()
		fm.shader = FLAME
		fm.render_priority = 3
		fm.set_shader_parameter("seed", spec[2])
		var flame := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = spec[0]
		q.center_offset = Vector3(0, spec[0].y * 0.5, 0)
		flame.mesh = q
		flame.position = FIRE_POS + spec[1] + Vector3(0, 0.05, 0)
		flame.material_override = fm
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(flame)

	var embers := CPUParticles3D.new()
	embers.position = FIRE_POS + Vector3(0, 0.4, 0)
	embers.amount = 26
	embers.lifetime = 3.0
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = 0.3
	embers.direction = Vector3.UP
	embers.spread = 25.0
	embers.gravity = Vector3(0.15, 0.5, 0)
	embers.initial_velocity_min = 0.3
	embers.initial_velocity_max = 0.9
	var em := QuadMesh.new()
	em.size = Vector2(0.05, 0.05)
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	emat.albedo_color = Color("#ffb04a")
	emat.render_priority = 4
	em.material = emat
	embers.mesh = em
	embers.preprocess = 3.0
	add_child(embers)

func _post() -> void:
	var m := ShaderMaterial.new()
	m.shader = POST
	m.render_priority = -10
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	mi.mesh = q
	mi.material_override = m
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
