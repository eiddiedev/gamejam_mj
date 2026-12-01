extends Node3D
## T5 Spatial Guidance Layer:
## 1) Jiangnan water-town carved stone lantern posts strung every ~26m along 1st-tier main roads
##    (auto-swaps with res://assets/maps/valley/giants/watertown_lantern.glb when present).
## 2) 7 empty-meadow obstacle funneling clusters (mossy granite boulders, fallen pines, wrecked carts)
##    strictly off-road so open fields naturally guide sightlines toward 1st-tier roads & 2nd-tier POIs.

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const Sites := preload("res://scripts/valley/ValleyVigilSites.gd")

const LANTERN_GLB := "res://assets/maps/valley/giants/watertown_lantern.glb"
const LANTERN_SPACING_M := 26.0

# 7 empty meadow funneling clusters matching approved floorplan valley_compact_10s_plan.png
const FUNNEL_CLUSTERS := [
	{"id":"meadow_sw_1","pixel":Vector2(362,764),"yaw":0.4,"count":4},
	{"id":"meadow_w_2","pixel":Vector2(346,640),"yaw":-0.6,"count":4},
	{"id":"meadow_nw_3","pixel":Vector2(452,554),"yaw":0.9,"count":4},
	{"id":"meadow_mid_4","pixel":Vector2(548,556),"yaw":-0.3,"count":5},
	{"id":"meadow_mid_5","pixel":Vector2(662,534),"yaw":0.5,"count":5},
	{"id":"meadow_e_6","pixel":Vector2(884,560),"yaw":-0.7,"count":4},
	{"id":"meadow_ne_7","pixel":Vector2(1078,496),"yaw":0.2,"count":4}
]

var lantern_count := 0
var obstacle_count := 0
var _mat_stone: StandardMaterial3D
var _mat_roof: StandardMaterial3D
var _mat_glow: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_moss_rock: StandardMaterial3D
var _lantern_scene: PackedScene

func _ready() -> void:
	name = "ValleyGuidance"
	_init_materials()
	if ResourceLoader.exists(LANTERN_GLB):
		_lantern_scene = load(LANTERN_GLB) as PackedScene
	_place_roadside_lanterns()
	_place_meadow_obstacles()

func _init_materials() -> void:
	_mat_stone = StandardMaterial3D.new()
	_mat_stone.albedo_color = Color("#747a72")
	_mat_stone.roughness = 0.88
	_mat_stone.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

	_mat_roof = StandardMaterial3D.new()
	_mat_roof.albedo_color = Color("#3a4648")
	_mat_roof.roughness = 0.78
	_mat_roof.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

	_mat_glow = StandardMaterial3D.new()
	_mat_glow.albedo_color = Color("#ffe09d")
	_mat_glow.emission_enabled = true
	_mat_glow.emission = Color("#ffb954")
	_mat_glow.emission_energy_multiplier = 2.2

	_mat_wood = StandardMaterial3D.new()
	_mat_wood.albedo_color = Color("#5b4635")
	_mat_wood.roughness = 0.88
	_mat_wood.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

	_mat_moss_rock = StandardMaterial3D.new()
	_mat_moss_rock.albedo_color = Color("#5d6a5a")
	_mat_moss_rock.roughness = 0.90
	_mat_moss_rock.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

func _place_roadside_lanterns() -> void:
	var placed: Array[Vector2] = []
	var side_flip := 1.0
	for route in Layout.routes():
		if route.size() < 2:
			continue
		var accum := 12.0
		for i in range(1, route.size()):
			var a := Layout.pixels_to_world(route[i - 1])
			var b := Layout.pixels_to_world(route[i])
			var seg_len := a.distance_to(b)
			if seg_len < 0.1:
				continue
			var dir := (b - a) / seg_len
			var perp := Vector2(-dir.y, dir.x)
			var t := accum
			while t <= seg_len:
				var base := a + dir * t
				side_flip = -side_flip
				var cand := _find_lantern_shoulder(base, perp * side_flip)
				if is_finite(cand.x) and _far_from_list(cand, placed, 19.0) and _far_from_camps(cand, 9.5):
					_spawn_stone_lantern(cand, atan2(dir.x, dir.y))
					placed.append(cand)
					lantern_count += 1
				t += LANTERN_SPACING_M
			accum = t - seg_len

func _find_lantern_shoulder(road_pt: Vector2, perp: Vector2) -> Vector2:
	for dist: float in [2.6, 3.3, -2.6, -3.3]:
		var cand: Vector2 = road_pt + perp * dist
		if Roads.verge_distance(cand) >= 1.15 and Relief.height_at(cand) >= Relief.water_height_at(cand) + 0.45:
			return cand
	return Vector2(INF, INF)

func _far_from_list(pt: Vector2, pts: Array[Vector2], min_d: float) -> bool:
	var sq := min_d * min_d
	for p in pts:
		if pt.distance_squared_to(p) < sq:
			return false
	return true

func _far_from_camps(xz: Vector2, min_fire: float) -> bool:
	for camp in Sites.CAMPS:
		if xz.distance_to(Layout.pixels_to_world(camp.fire)) < min_fire:
			return false
		for site in camp.sites:
			if xz.distance_to(Layout.pixels_to_world(site[1])) < 4.0:
				return false
	return true

func _spawn_stone_lantern(xz: Vector2, yaw: float) -> void:
	var y := Relief.height_at(xz)
	var post := StaticBody3D.new()
	post.position = Vector3(xz.x, y - 0.08, xz.y)
	post.rotation.y = yaw
	add_child(post)

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.28
	cyl.height = 2.1
	col.shape = cyl
	col.position.y = 1.05
	post.add_child(col)

	if _lantern_scene != null:
		var inst := _lantern_scene.instantiate() as Node3D
		if inst != null:
			post.add_child(inst)
	else:
		# Traditional Jiangnan carved stone lantern (base -> pillar -> glowing fire-box -> eaves)
		var base := MeshInstance3D.new()
		var b_mesh := CylinderMesh.new()
		b_mesh.top_radius = 0.34
		b_mesh.bottom_radius = 0.44
		b_mesh.height = 0.28
		b_mesh.radial_segments = 6
		base.mesh = b_mesh
		base.material_override = _mat_stone
		base.position.y = 0.14
		post.add_child(base)

		var pillar := MeshInstance3D.new()
		var p_mesh := CylinderMesh.new()
		p_mesh.top_radius = 0.15
		p_mesh.bottom_radius = 0.19
		p_mesh.height = 1.32
		p_mesh.radial_segments = 6
		pillar.mesh = p_mesh
		pillar.material_override = _mat_stone
		pillar.position.y = 0.92
		post.add_child(pillar)

		var lantern_box := MeshInstance3D.new()
		var l_mesh := BoxMesh.new()
		l_mesh.size = Vector3(0.42, 0.42, 0.42)
		lantern_box.mesh = l_mesh
		lantern_box.material_override = _mat_glow
		lantern_box.position.y = 1.78
		post.add_child(lantern_box)

		var roof := MeshInstance3D.new()
		var r_mesh := CylinderMesh.new()
		r_mesh.top_radius = 0.08
		r_mesh.bottom_radius = 0.56
		r_mesh.height = 0.34
		r_mesh.radial_segments = 6
		roof.mesh = r_mesh
		roof.material_override = _mat_roof
		roof.position.y = 2.15
		post.add_child(roof)

	var light := OmniLight3D.new()
	light.light_color = Color("#ffbe63")
	light.light_energy = 1.05
	light.omni_range = 6.8
	light.shadow_enabled = false
	light.position.y = 1.85
	post.add_child(light)

func _place_meadow_obstacles() -> void:
	for spec in FUNNEL_CLUSTERS:
		var center := Layout.pixels_to_world(spec.pixel)
		var yaw: float = spec.yaw
		var count: int = spec.count
		for i in count:
			var ang := yaw + float(i) * 1.48
			var rad := 1.4 + float(i) * 1.55
			var xz := center + Vector2.from_angle(ang) * rad
			if Roads.verge_distance(xz) < 3.4:
				continue
			if Relief.height_at(xz) < Relief.water_height_at(xz) + 0.45:
				continue
			if not _far_from_camps(xz, 10.5):
				continue
			if i % 2 == 0:
				_spawn_boulder(xz, ang, 1.05 + 0.28 * float(i % 3))
			else:
				_spawn_fallen_log(xz, ang + 0.7)
			obstacle_count += 1

func _spawn_boulder(xz: Vector2, yaw: float, scale_r: float) -> void:
	var y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, y - 0.12, xz.y)
	body.rotation = Vector3(0.12, yaw, -0.09)
	add_child(body)

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = scale_r * 0.85
	col.shape = sph
	col.position.y = scale_r * 0.42
	body.add_child(col)

	var rock := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = scale_r
	m.height = scale_r * 1.45
	m.radial_segments = 8
	m.rings = 5
	rock.mesh = m
	rock.material_override = _mat_moss_rock
	rock.position.y = scale_r * 0.42
	rock.scale = Vector3(1.15, 0.82, 0.94)
	body.add_child(rock)

func _spawn_fallen_log(xz: Vector2, yaw: float) -> void:
	var y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, y + 0.24, xz.y)
	body.rotation = Vector3(0.0, yaw, 0.0)
	add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.68, 0.56, 3.6)
	col.shape = box
	body.add_child(col)

	var log := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.26
	m.bottom_radius = 0.34
	m.height = 3.6
	m.radial_segments = 8
	log.mesh = m
	log.material_override = _mat_wood
	log.rotation.x = PI * 0.5
	body.add_child(log)
