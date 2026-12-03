extends RefCounted
## Meshes for the surveyed landmarks. The sculpted dimensions are in sketch units.
const Builder := preload("res://scripts/model/MeshBuilder.gd")
const SKETCH_SIZE := Vector2(768, 480)
const SKETCH_FRAME := Rect2(0, 43, 1280, 714.42)
const FRAME_CENTER := Vector2(640, 400)
const PITCH := 0.86
const PIXELS := 55.0

const OCHRE := Color("#be8c62")
const MASONRY := Color("#b0987a")
const BONE := Color("#c8b48d")
const ROOTKEEP_STONE := Color("#727e70")
const CAP := Color("#919784")
const MORTAR := Color("#4b594f")
const BARK := Color("#624738")
const LEAF := Color("#555b45")
const OBSIDIAN_STONE := Color("#535866")
const DARK := Color("#454655")
const SNOW := Color("#aab8c4")

var mesh := Builder.new()

func at(x: float, y: float, height := 0.0) -> Vector3:
	var offset := SKETCH_FRAME.position + Vector2(x, y) / SKETCH_SIZE * SKETCH_FRAME.size - FRAME_CENTER
	return Vector3(offset.x / PIXELS, height, offset.y / (PIXELS * sin(PITCH)))

func stone(x: float, y: float, width: float, depth: float, height: float, tint: Color,
		angle := 0.0, base := 0.0) -> void:
	var width_world := width * SKETCH_FRAME.size.x / SKETCH_SIZE.x / PIXELS
	var depth_world := depth * SKETCH_FRAME.size.y / SKETCH_SIZE.y / (PIXELS * sin(PITCH))
	var bevel := minf(minf(width_world, depth_world) * 0.24, 0.31)
	mesh.block(at(x,y,base), width_world, height, depth_world, angle, tint, bevel,
		sin(x * 0.48 + y * 0.07) * minf(height * 0.09,0.09), height > 0.58 and width >= 23)

func ellipsoid(center: Vector3, radii: Vector3, tint: Color, sides := 12, bands := 7) -> void:
	var previous := PackedVector3Array()
	for j in range(bands + 1):
		var elevation := lerpf(-PI * 0.5, PI * 0.5, float(j) / bands)
		var current := PackedVector3Array()
		for i in range(sides):
			var theta := TAU * float(i) / sides
			var variation := 1.0 + sin(i * 12.27 + j * 7.45) * 0.038
			var direction := Vector3(cos(theta) * cos(elevation), sin(elevation), sin(theta) * cos(elevation))
			current.append(center + direction * radii * variation)
		if j > 0:
			for i in range(sides):
				var next := (i + 1) % sides
				if j == 1:
					mesh.triangle(previous[i],current[i],current[next],tint)
				elif j == bands:
					mesh.triangle(previous[i],current[i],previous[next],tint)
				else:
					mesh.quad(previous[i],current[i],current[next],previous[next],tint)
		previous = current

func sun_obelisk(center: Vector2, base_y: float, height: float, yaw: float, tilt: Vector2) -> void:
	var bronze := Color("#c69754")
	var dark_stone := MASONRY.darkened(0.18)
	var tiers := 6
	for i in range(tiers):
		var t0 := float(i) / tiers
		var t1 := float(i + 1) / tiers
		var w := lerpf(16.5, 8.2, t0)
		var d := lerpf(13.5, 6.8, t0)
		var drift := tilt * (t0 * height * 10.0)
		var tone := bronze if i in [2, 4] else (MASONRY.lightened(0.06) if i == tiers - 1 else dark_stone.lerp(OCHRE, t0 * 0.45))
		stone(center.x + drift.x, center.y + drift.y, w, d, (t1 - t0) * height + 0.04, tone, yaw, base_y + t0 * height)
	# Fractured pyramidion cap
	var top_drift := tilt * (height * 10.0)
	var peak: Vector3 = at(center.x + top_drift.x, center.y + top_drift.y, base_y + height + 0.48)
	var r := 0.28
	var base_center: Vector3 = at(center.x + top_drift.x, center.y + top_drift.y, base_y + height)
	var corners: Array[Vector3] = [
		base_center + Vector3(-r, 0, -r),
		base_center + Vector3(r, 0, -r),
		base_center + Vector3(r, 0, r),
		base_center + Vector3(-r, 0, r),
	]
	for k in range(4):
		var a: Vector3 = corners[k]
		var b: Vector3 = corners[(k + 1) % 4]
		var n := (b - a).cross(peak - a).normalized()
		mesh.triangle(a, b, peak, bronze.lightened(0.08 if k % 2 == 0 else -0.06), n)

func desert_banner(center: Vector2, base_y: float, height: float, yaw: float) -> void:
	var pole := PackedVector3Array([
		at(center.x, center.y, base_y),
		at(center.x + 2.0, center.y - 1.0, base_y + height * 0.55),
		at(center.x + 4.5, center.y - 2.0, base_y + height),
	])
	mesh.tube(pole, PackedFloat32Array([0.045, 0.036, 0.025]), Color("#5a4434"), 6, 0.04)
	var top := pole[2]
	var dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var cloth_a := Color("#9b4834")
	var cloth_b := Color("#c48e4e")
	var p0 := top + Vector3(0, -0.08, 0)
	var p1 := top + dir * 0.52 + Vector3(0, -0.18, 0)
	var p2 := top + dir * 0.88 + Vector3(0, -0.58, 0)
	var p3 := top + dir * 0.34 + Vector3(0, -0.74, 0)
	var p4 := top + Vector3(0, -0.56, 0)
	mesh.quad(p0, p1, p3, p4, cloth_a)
	mesh.triangle(p1, p2, p3, cloth_b, Vector3.UP)

func colossus_crest(center: Vector2) -> void:
	ellipsoid(at(center.x, center.y, 0.42), Vector3(0.74, 0.46, 0.62), BONE.darkened(0.08), 8, 6)
	for side: float in [-1.0, 1.0]:
		var horn := PackedVector3Array([
			at(center.x + side * 6.0, center.y - 2.0, 0.56),
			at(center.x + side * 19.0, center.y - 11.0, 0.98),
			at(center.x + side * 28.0, center.y - 24.0, 1.48),
			at(center.x + side * 24.0, center.y - 34.0, 1.88),
		])
		mesh.smooth_tube(horn, PackedFloat32Array([0.16, 0.13, 0.085, 0.025]), BONE.lightened(0.06), 7, 0.08)

func marsh_cairn(center: Vector2, yaw: float) -> void:
	stone(center.x, center.y, 24.0, 22.0, 0.36, MORTAR, yaw, 0.0)
	stone(center.x - 1.5, center.y + 1.0, 17.5, 16.0, 0.82, ROOTKEEP_STONE, yaw + 0.12, 0.32)
	stone(center.x - 2.0, center.y + 1.2, 12.0, 11.5, 0.62, CAP.darkened(0.08), yaw - 0.08, 1.08)
	# Leaning tattered keep banner
	var pole := PackedVector3Array([
		at(center.x + 6.0, center.y - 4.0, 0.30),
		at(center.x + 9.0, center.y - 5.0, 1.95),
	])
	mesh.tube(pole, PackedFloat32Array([0.04, 0.026]), BARK, 5, 0.03)
	var top := pole[1]
	var dir := Vector3(cos(yaw), 0.0, sin(yaw))
	mesh.quad(top + Vector3(0, -0.06, 0), top + dir * 0.48 + Vector3(0, -0.16, 0),
		top + dir * 0.38 + Vector3(0, -0.68, 0), top + Vector3(0, -0.58, 0), Color("#46645a"))
	reeds(center + Vector2(-14, 11), yaw * 2.1)
	reeds(center + Vector2(13, 12), yaw * 2.1 + 1.4)

func reeds(center: Vector2, phase: float) -> void:
	var root: Vector3 = at(center.x, center.y, 0.025)
	for i in range(5):
		var angle := phase + i * 2.399
		var lean := Vector2.from_angle(angle) * (4.0 + 1.7 * i)
		var height := 0.08 + 0.046 * (i + 2)
		var a: Vector3 = at(center.x + lean.x * 0.48, center.y + lean.y * 0.48, height * 0.8)
		var b: Vector3 = at(center.x + lean.x, center.y + lean.y, height)
		mesh.tube(PackedVector3Array([root, a, b]), PackedFloat32Array([0.015, 0.010, 0.002]),
			LEAF.lightened((i % 3) * 0.072), 5, 0.05)

func hanging_lantern(center: Vector2, top_y: float, drop: float) -> void:
	var iron := Color("#3b4442")
	var glow := Color("#e7b35d")
	var chain := PackedVector3Array([
		at(center.x, center.y, top_y),
		at(center.x, center.y, top_y - drop),
	])
	mesh.tube(chain, PackedFloat32Array([0.018, 0.018]), iron, 5, 0.02)
	var body_y := top_y - drop - 0.22
	stone(center.x, center.y, 7.2, 7.2, 0.07, iron, 0.4, body_y + 0.18)
	ellipsoid(at(center.x, center.y, body_y + 0.04), Vector3(0.14, 0.16, 0.14), glow, 6, 5)
	stone(center.x, center.y, 6.4, 6.4, 0.06, iron, 0.4, body_y - 0.14)

func frost_monolith(center: Vector2, height: float, yaw: float) -> void:
	var vein := Color("#55b2a3")
	stone(center.x, center.y, 18.0, 15.0, height * 0.55, DARK, yaw, 0.0)
	stone(center.x - 1.5, center.y + 1.0, 13.0, 11.0, height * 0.45, OBSIDIAN_STONE, yaw + 0.14, height * 0.50)
	stone(center.x - 2.0, center.y + 1.5, 9.0, 8.5, 0.16, SNOW, yaw + 0.14, height * 0.94)
	# Glowing frost-teal crystal shard leaning against monolith
	var shard := PackedVector3Array([
		at(center.x + 7.0, center.y + 4.0, 0.05),
		at(center.x + 10.5, center.y + 6.5, height * 0.58),
	])
	mesh.tube(shard, PackedFloat32Array([0.14, 0.02]), vein, 5, 0.05)

func siege_banner(center: Vector2, base_y: float, height: float, yaw: float) -> void:
	var pole := PackedVector3Array([
		at(center.x, center.y, base_y),
		at(center.x + 1.5, center.y + 0.5, base_y + height),
	])
	mesh.tube(pole, PackedFloat32Array([0.042, 0.026]), DARK.darkened(0.25), 5, 0.03)
	var top := pole[1]
	var dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var cloth := Color("#2c3f4d")
	var trim := Color("#6cb5a8")
	var p0 := top + Vector3(0, -0.06, 0)
	var p1 := top + dir * 0.56 + Vector3(0, -0.16, 0)
	var p2 := top + dir * 0.94 + Vector3(0, -0.52, 0)
	var p3 := top + dir * 0.42 + Vector3(0, -0.74, 0)
	var p4 := top + Vector3(0, -0.60, 0)
	mesh.quad(p0, p1, p3, p4, cloth)
	mesh.triangle(p1, p2, p3, trim, Vector3.UP)
