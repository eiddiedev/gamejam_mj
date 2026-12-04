extends Node3D
## Spatial Guidance & Western Dark-Fantasy Valley Dressing:
## 1) Wrought-iron canal lantern posts every ~18m along 1st-tier main roads (using watertown_lantern.glb)
##    + warm glowing roadside kerb beacons so roads remain unmistakably clear even under dense tree canopies.
## 2) 28 medieval roadside & meadow prop clusters (ruined dwarf-walls, overturned supply carts, oak barrels,
##    boundary fences, stone milestones, granite outcrops & fallen pines) strictly off-road so meadows feel
##    authored, framed and rich without ever blocking traversal or combat lanes.

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const Sites := preload("res://scripts/valley/ValleyVigilSites.gd")

const LANTERN_GLB := "res://assets/maps/valley/giants/watertown_lantern.glb"
const GIANTS_DIR := "res://assets/maps/valley/giants/"
const LIVING_DIR := "res://assets/maps/valley/living/"
const CONTACTS: MeshLibrary = preload("res://assets/maps/valley/giants/RelicContacts.tres")
const LANTERN_SPACING_M := 18.0

# 48 surveyed open-meadow / valley pockets filled with 4-biome narrative Blender .glb architecture
# 30/48 (62.5%) are 15m Giant-clan War & Migration relics; all 9 sandstone quarry arches stay intact.
const BIOME_FILLERS := [
	# Biome 0: 陨王遗谷（断链锚桩 + 巨裔战鼓/断矛/铁靴/车轮/营帐 + 苔石荆丛）
	{"px":Vector2(356,888),"glb":"giant_chain_anchor.glb","sc":1.25},
	{"px":Vector2(518,783),"glb":"giant_broken_spear.glb","sc":0.88,"sink":0.16},
	{"px":Vector2(539,756),"glb":"giant_chain_anchor.glb","sc":1.18},
	{"px":Vector2(633,731),"glb":"giant_cart_wheel.glb","sc":0.88,"sink":0.14},
	{"px":Vector2(674,876),"glb":"giant_tent_frame.glb","sc":0.86,"sink":0.12},
	{"px":Vector2(683,712),"glb":"giant_chain_anchor.glb","sc":1.22},
	{"px":Vector2(471,764),"glb":"giant_war_drum.glb","sc":0.86,"sink":0.12},
	{"px":Vector2(291,806),"glb":"giant_chain_anchor.glb","sc":1.28},
	{"px":Vector2(228,704),"glb":"moss_thorn_outcrop.glb","sc":1.38},
	{"px":Vector2(377,723),"glb":"giant_chain_anchor.glb","sc":1.15},
	{"px":Vector2(434,755),"glb":"giant_stone_boot.glb","sc":0.86,"sink":0.12},
	{"px":Vector2(491,792),"glb":"moss_thorn_outcrop.glb","sc":1.28},
	# Biome 1: 蚀沙古台（保留全部 9 座砂岩采石拱门 + 3 处巨裔残铸/车轮/营帐）
	{"px":Vector2(280,609),"glb":"sandstone_quarry_arch.glb","sc":1.28},
	{"px":Vector2(416,617),"glb":"sandstone_quarry_arch.glb","sc":1.18},
	{"px":Vector2(525,625),"glb":"giant_anvil.glb","sc":0.88,"sink":0.10},
	{"px":Vector2(474,425),"glb":"sandstone_quarry_arch.glb","sc":1.25},
	{"px":Vector2(364,392),"glb":"sandstone_quarry_arch.glb","sc":1.22},
	{"px":Vector2(396,383),"glb":"giant_cart_wheel.glb","sc":0.86,"sink":0.14},
	{"px":Vector2(540,356),"glb":"sandstone_quarry_arch.glb","sc":1.30},
	{"px":Vector2(543,403),"glb":"sandstone_quarry_arch.glb","sc":1.20},
	{"px":Vector2(595,429),"glb":"sandstone_quarry_arch.glb","sc":1.26},
	{"px":Vector2(283,512),"glb":"sandstone_quarry_arch.glb","sc":1.22},
	{"px":Vector2(392,206),"glb":"sandstone_quarry_arch.glb","sc":1.24},
	{"px":Vector2(560,210),"glb":"giant_tent_frame.glb","sc":0.88,"sink":0.12},
	# Biome 2: 枯木环堡（运河民居断壁 + 8 处巨裔行军渡河遗物）
	{"px":Vector2(624,638),"glb":"giant_cart_wheel.glb","sc":0.88,"sink":0.14},
	{"px":Vector2(689,677),"glb":"canal_village_ruin.glb","sc":1.22},
	{"px":Vector2(786,532),"glb":"giant_oar.glb","sc":1.12,"sink":0.10},
	{"px":Vector2(806,518),"glb":"giant_stone_boot.glb","sc":0.86,"sink":0.12},
	{"px":Vector2(867,684),"glb":"canal_village_ruin.glb","sc":1.32},
	{"px":Vector2(916,742),"glb":"giant_war_drum.glb","sc":0.86,"sink":0.12},
	{"px":Vector2(907,523),"glb":"giant_anvil.glb","sc":0.88,"sink":0.10},
	{"px":Vector2(1007,465),"glb":"canal_village_ruin.glb","sc":1.22},
	{"px":Vector2(953,787),"glb":"giant_tent_frame.glb","sc":0.86,"sink":0.12},
	{"px":Vector2(1056,672),"glb":"giant_broken_spear.glb","sc":0.88,"sink":0.14},
	{"px":Vector2(1049,436),"glb":"giant_shield.glb","sc":1.20,"sink":0.14},
	{"px":Vector2(1189,478),"glb":"canal_village_ruin.glb","sc":1.26},
	# Biome 3: 黑曜长墙（雪原石冢拒马 + 9 处巨裔极北残器与锚桩）
	{"px":Vector2(597,355),"glb":"giant_broken_spear.glb","sc":0.90,"sink":0.16},
	{"px":Vector2(669,338),"glb":"frost_cairn_chevaux.glb","sc":1.30},
	{"px":Vector2(814,356),"glb":"giant_war_helm.glb","sc":1.08,"sink":0.24},
	{"px":Vector2(834,322),"glb":"giant_war_drum.glb","sc":0.86,"sink":0.12},
	{"px":Vector2(873,318),"glb":"frost_cairn_chevaux.glb","sc":1.26},
	{"px":Vector2(1013,389),"glb":"giant_tent_frame.glb","sc":0.86,"sink":0.12},
	{"px":Vector2(981,214),"glb":"giant_stone_boot.glb","sc":0.86,"sink":0.12},
	{"px":Vector2(1148,312),"glb":"giant_anvil.glb","sc":0.88,"sink":0.10},
	{"px":Vector2(833,210),"glb":"giant_cart_wheel.glb","sc":0.88,"sink":0.14},
	{"px":Vector2(945,150),"glb":"frost_cairn_chevaux.glb","sc":1.24},
	{"px":Vector2(728,265),"glb":"giant_chain_anchor.glb","sc":1.22},
	{"px":Vector2(1087,193),"glb":"giant_war_horn.glb","sc":1.06,"sink":0.14}
]

# 28 meadow & road-shoulder Western dark-fantasy prop clusters (14/28 = 50% Giant-clan battlefield relics!)
const FUNNEL_CLUSTERS := [
	# South valley & Camp 0 -> 1 -> 2 (player's first 10 minutes!)
	{"id":"south_camp_w","pixel":Vector2(368,832),"yaw":0.3,"count":4,"kind":"ruin"},
	{"id":"south_camp_n","pixel":Vector2(422,786),"yaw":-0.4,"count":4,"kind":"cart"},
	{"id":"south_fork_1","pixel":Vector2(399,722),"yaw":0.4,"count":3,"kind":"giant","glb":"giant_broken_spear.glb"},
	{"id":"south_road_e","pixel":Vector2(468,821),"yaw":0.8,"count":3,"kind":"giant","glb":"giant_stone_boot.glb"},
	{"id":"ossuary_s","pixel":Vector2(318,798),"yaw":-0.5,"count":5,"kind":"cart"},
	{"id":"ossuary_n","pixel":Vector2(340,690),"yaw":0.2,"count":3,"kind":"giant","glb":"giant_war_drum.glb"},
	{"id":"kiln_w","pixel":Vector2(262,654),"yaw":0.7,"count":5,"kind":"cart"},
	{"id":"kiln_e","pixel":Vector2(387,623),"yaw":-0.6,"count":3,"kind":"giant","glb":"giant_anvil.glb"},
	{"id":"kiln_n","pixel":Vector2(250,624),"yaw":0.1,"count":3,"kind":"giant","glb":"giant_cart_wheel.glb"},
	# Sandstone transition & Camp 3
	{"id":"sand_approach_w","pixel":Vector2(360,528),"yaw":0.5,"count":3,"kind":"giant","glb":"giant_shield.glb"},
	{"id":"sand_approach_e","pixel":Vector2(452,554),"yaw":0.9,"count":5,"kind":"cart"},
	{"id":"sand_w_flank","pixel":Vector2(372,420),"yaw":-0.4,"count":3,"kind":"giant","glb":"giant_broken_spear.glb"},
	{"id":"sand_n_ridge","pixel":Vector2(448,390),"yaw":0.3,"count":4,"kind":"fence"},
	# Central river valley & meadows (Camp 3 -> 4 -> 5)
	{"id":"meadow_mid_1","pixel":Vector2(512,578),"yaw":-0.2,"count":3,"kind":"giant","glb":"giant_tent_frame.glb"},
	{"id":"meadow_mid_2","pixel":Vector2(548,556),"yaw":-0.3,"count":5,"kind":"ruin"},
	{"id":"meadow_mid_3","pixel":Vector2(621,545),"yaw":0.6,"count":3,"kind":"giant","glb":"giant_cart_wheel.glb"},
	{"id":"meadow_mid_4","pixel":Vector2(662,534),"yaw":0.5,"count":5,"kind":"cart"},
	{"id":"mill_n_bank","pixel":Vector2(768,536),"yaw":-0.8,"count":4,"kind":"fence"},
	{"id":"mill_s_bank","pixel":Vector2(746,628),"yaw":0.4,"count":3,"kind":"giant","glb":"giant_oar.glb"},
	{"id":"east_meadow_1","pixel":Vector2(842,566),"yaw":0.2,"count":5,"kind":"ruin"},
	{"id":"east_meadow_2","pixel":Vector2(877,547),"yaw":-0.7,"count":3,"kind":"giant","glb":"giant_stone_boot.glb"},
	{"id":"east_meadow_3","pixel":Vector2(1018,574),"yaw":0.5,"count":5,"kind":"ruin"},
	# Keep & High Bridge & North Wall (Camp 5 -> 6 -> 7)
	{"id":"keep_s_field","pixel":Vector2(1102,628),"yaw":-0.3,"count":4,"kind":"fence"},
	{"id":"bridge_w_field","pixel":Vector2(1078,496),"yaw":0.2,"count":3,"kind":"giant","glb":"giant_war_drum.glb"},
	{"id":"bridge_n_slope","pixel":Vector2(1088,368),"yaw":-0.5,"count":4,"kind":"cart"},
	{"id":"north_field_1","pixel":Vector2(1021,203),"yaw":0.4,"count":3,"kind":"giant","glb":"giant_anvil.glb"},
	{"id":"north_field_2","pixel":Vector2(836,244),"yaw":-0.6,"count":4,"kind":"fence"},
	{"id":"north_outpost_road","pixel":Vector2(420,280),"yaw":0.3,"count":3,"kind":"giant","glb":"giant_war_helm.glb"}
]

var lantern_count := 0
var obstacle_count := 0
var filler_count := 0
var _mat_stone: StandardMaterial3D
var _mat_wall: StandardMaterial3D
var _mat_glow: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_iron: StandardMaterial3D
var _mat_bark: ShaderMaterial
var _stones: Dictionary
var _lantern_scene: PackedScene
var _filler_cache: Dictionary = {}

func _ready() -> void:
	name = "ValleyGuidance"
	_init_materials()
	if ResourceLoader.exists(LANTERN_GLB):
		_lantern_scene = load(LANTERN_GLB) as PackedScene
	_place_roadside_lanterns()
	_place_meadow_obstacles()
	_place_narrative_biome_fillers()

func _init_materials() -> void:
	_stones = preload("res://scripts/valley/look/GroundCover.gd").stone_catalog()
	_mat_stone = _weathered_surface(preload("res://scripts/valley/crossings/rock_face_03_diff.jpg"),
		preload("res://scripts/valley/crossings/rock_face_03_nor_gl.jpg"), Color("#b7c3bb"), .7)
	_mat_wall = _weathered_surface(preload("res://scripts/valley/look/keep/mossy_stone_wall_color.jpg"),
		preload("res://scripts/valley/look/keep/mossy_stone_wall_normal.jpg"), Color("#d1c9b7"), .32)
	_mat_wood = _weathered_surface(preload("res://scripts/valley/crossings/weathered_planks_diff.jpg"),
		preload("res://scripts/valley/crossings/weathered_planks_nor_gl.jpg"), Color("#e0c6a0"), .52)
	_mat_bark = ShaderMaterial.new()
	_mat_bark.shader = preload("res://scripts/valley/look/fallen_bark.gdshader")
	_mat_bark.set_shader_parameter("bark", preload("res://scripts/valley/look/keep/jolcham_oak_bark_01_color.jpg"))
	_mat_iron = StandardMaterial3D.new()
	_mat_iron.albedo_color = Color("#43403a")
	_mat_iron.metallic = .58
	_mat_iron.roughness = .76

	_mat_glow = StandardMaterial3D.new()
	_mat_glow.albedo_color = Color("#ffe09d")
	_mat_glow.emission_enabled = true
	_mat_glow.emission = Color("#ffb954")
	_mat_glow.emission_energy_multiplier = 2.4

func _weathered_surface(color_map: Texture2D, relief_map: Texture2D, tint: Color, scale_uv: float) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = tint
	surface.albedo_texture = color_map
	surface.normal_enabled = true
	surface.normal_texture = relief_map
	surface.normal_scale = .58
	surface.roughness = .91
	surface.metallic_specular = .22
	surface.uv1_triplanar = true
	surface.uv1_scale = Vector3.ONE * scale_uv
	surface.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return surface

func _place_roadside_lanterns() -> void:
	var placed: Array[Vector2] = []
	var side_flip := 1.0
	for route in Layout.routes():
		if route.size() < 2:
			continue
		var accum := 8.0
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
				if is_finite(cand.x) and _far_from_list(cand, placed, 13.5) and _far_from_camps(cand, 8.5):
					_spawn_lantern_post(cand, atan2(dir.x, dir.y))
					placed.append(cand)
					lantern_count += 1
				t += LANTERN_SPACING_M
			accum = t - seg_len

func _find_lantern_shoulder(road_pt: Vector2, perp: Vector2) -> Vector2:
	for dist: float in [2.35, 3.05, -2.35, -3.05]:
		var cand: Vector2 = road_pt + perp * dist
		if Roads.verge_distance(cand) >= 1.05 and Relief.height_at(cand) >= Relief.water_height_at(cand) + 0.45:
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
			if xz.distance_to(Layout.pixels_to_world(site[1])) < 3.8:
				return false
	return true

func _spawn_lantern_post(xz: Vector2, yaw: float) -> void:
	var y := Relief.height_at(xz)
	var post := StaticBody3D.new()
	post.position = Vector3(xz.x, y - 0.08, xz.y)
	post.rotation.y = yaw
	add_child(post)

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.26
	cyl.height = 2.1
	col.shape = cyl
	col.position.y = 1.05
	post.add_child(col)

	if _lantern_scene != null:
		var inst := _lantern_scene.instantiate() as Node3D
		if inst != null:
			post.add_child(inst)
	else:
		_add_cyl(post, 0.26, 0.34, 0.36, 8, Vector3(0.0, 0.18, 0.0), _mat_stone)
		_add_cyl(post, 0.08, 0.10, 1.75, 8, Vector3(0.0, 1.15, 0.0), _mat_iron)
		_add_box(post, Vector3(0.32, 0.38, 0.32), Vector3(0.0, 1.85, 0.35), Vector3.ZERO, _mat_glow)

	# Warm amber pool illuminating road tread even under dense tree canopies!
	var light := OmniLight3D.new()
	light.light_color = Color("#ffc46b")
	light.light_energy = 1.25
	light.omni_range = 8.2
	light.shadow_enabled = false
	light.position = Vector3(0.0, 1.85, 0.25)
	post.add_child(light)

func _place_meadow_obstacles() -> void:
	for spec in FUNNEL_CLUSTERS:
		var center := Layout.pixels_to_world(spec.pixel)
		var yaw: float = spec.yaw
		var count: int = spec.count
		var kind := str(spec.get("kind", "ruin"))
		for i in count:
			var ang := yaw + float(i) * 1.38
			var rad := 1.2 + float(i) * 1.65
			if kind == "giant":
				rad = 0.0 if i == 0 else (6.4 + float(i - 1) * 1.8)
			var xz := center + Vector2.from_angle(ang) * rad
			if Roads.verge_distance(xz) < 2.6:
				continue
			if Relief.height_at(xz) < Relief.water_height_at(xz) + 0.45:
				continue
			if not _far_from_camps(xz, 9.5):
				continue
			if kind == "giant":
				if i == 0:
					var g_name := str(spec.get("glb", "giant_cart_wheel.glb"))
					var g_sc := 0.80 if g_name in ["giant_war_drum.glb", "giant_broken_spear.glb", "giant_stone_boot.glb", "giant_tent_frame.glb", "giant_anvil.glb", "giant_cart_wheel.glb"] else 0.95
					_spawn_giant_wreckage(xz, yaw, g_name, g_sc, 0.12, str(spec.id))
				elif i % 2 == 1:
					_spawn_boulder(xz, ang, 0.82 + 0.14 * float(i % 3))
				else:
					_spawn_fallen_log(xz, ang + 0.4)
			elif kind == "ruin":
				if i == 0:
					_spawn_ruin_wall(xz, yaw)
				elif i % 2 == 1:
					_spawn_broken_pillar(xz, ang)
				else:
					_spawn_boulder(xz, ang, 0.95 + 0.25 * float(i % 3))
			elif kind == "cart":
				if i == 0:
					_spawn_broken_cart(xz, yaw)
				elif i % 2 == 1:
					_spawn_barrel_stack(xz, ang)
				else:
					_spawn_fallen_log(xz, ang + 0.5)
			else:
				if i < 2:
					_spawn_timber_fence(xz, yaw + float(i) * 0.25)
				elif i == 2:
					_spawn_barrel_stack(xz, ang)
				else:
					_spawn_boulder(xz, ang, 1.05)
			obstacle_count += 1

func _spawn_ruin_wall(xz: Vector2, yaw: float) -> void:
	var y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, y - 0.1, xz.y)
	body.rotation.y = yaw
	add_child(body)
	_add_box_col(body, Vector3(3.1, 1.25, 0.68), Vector3(0.0, 0.62, 0.0))
	_add_box(body, Vector3(3.1, 0.92, 0.65), Vector3(0.0, 0.46, 0.0), Vector3.ZERO, _mat_wall)
	_add_box(body, Vector3(1.15, 0.55, 0.62), Vector3(-0.85, 1.12, 0.0), Vector3(0.0, 0.0, 0.06), _mat_stone)
	_add_box(body, Vector3(0.92, 0.38, 0.60), Vector3(0.95, 1.04, 0.0), Vector3(0.0, 0.0, -0.05), _mat_stone)

func _spawn_broken_pillar(xz: Vector2, yaw: float) -> void:
	var y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, y - 0.08, xz.y)
	body.rotation = Vector3(0.08, yaw, -0.06)
	add_child(body)
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.42
	cyl.height = 1.85
	col.shape = cyl
	col.position.y = 0.92
	body.add_child(col)
	# Keep the blocking face vertical where the leaning stone meets sloping ground.
	col.global_rotation = Vector3(0.0, yaw, 0.0)
	_add_box(body, Vector3(0.96, 0.28, 0.96), Vector3(0.0, 0.14, 0.0), Vector3.ZERO, _mat_stone)
	_add_cyl(body, 0.36, 0.40, 1.65, 8, Vector3(0.0, 1.02, 0.0), _mat_stone)

func _spawn_broken_cart(xz: Vector2, yaw: float) -> void:
	var y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, y + 0.18, xz.y)
	body.rotation = Vector3(0.14, yaw, -0.18)
	add_child(body)
	_add_box_col(body, Vector3(1.65, 0.85, 2.45), Vector3(0.0, 0.35, 0.0))
	_add_box(body, Vector3(1.55, 0.18, 2.35), Vector3(0.0, 0.28, 0.0), Vector3.ZERO, _mat_wood)
	for s in [-1.0, 1.0]:
		_add_box(body, Vector3(0.12, 0.56, 2.35), Vector3(s * 0.74, 0.56, 0.0), Vector3.ZERO, _mat_wood)
		var wheel := _add_cyl(body, 0.48, 0.48, 0.12, 10, Vector3(s * 0.86, 0.22, 0.15), _mat_iron)
		wheel.rotation.z = PI * 0.5

func _spawn_barrel_stack(xz: Vector2, yaw: float) -> void:
	var y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, y - 0.05, xz.y)
	body.rotation.y = yaw
	add_child(body)
	_add_box_col(body, Vector3(1.45, 0.95, 1.35), Vector3(0.0, 0.48, 0.0))
	for off in [Vector2(-0.38, -0.22), Vector2(0.38, -0.18), Vector2(0.0, 0.38)]:
		_add_cyl(body, 0.32, 0.34, 0.86, 10, Vector3(off.x, 0.43, off.y), _mat_wood)
		_add_cyl(body, 0.345, 0.345, 0.08, 10, Vector3(off.x, 0.62, off.y), _mat_iron)
		_add_cyl(body, 0.345, 0.345, 0.08, 10, Vector3(off.x, 0.24, off.y), _mat_iron)

func _spawn_timber_fence(xz: Vector2, yaw: float) -> void:
	var y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, y - 0.06, xz.y)
	body.rotation.y = yaw
	add_child(body)
	_add_box_col(body, Vector3(2.8, 0.95, 0.32), Vector3(0.0, 0.48, 0.0))
	for x in [-1.25, 0.0, 1.25]:
		_add_box(body, Vector3(0.18, 1.05, 0.18), Vector3(x, 0.52, 0.0), Vector3.ZERO, _mat_wood)
	_add_box(body, Vector3(2.75, 0.14, 0.10), Vector3(0.0, 0.78, 0.0), Vector3.ZERO, _mat_wood)
	_add_box(body, Vector3(2.75, 0.14, 0.10), Vector3(0.0, 0.42, 0.0), Vector3.ZERO, _mat_wood)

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
	var variant := posmod(roundi(xz.x * 7. + xz.y * 13.), 3)
	var sample: Dictionary = _stones[variant]
	rock.mesh = sample.mesh
	rock.material_override = sample.material
	var bounds := rock.mesh.get_aabb()
	rock.scale = Vector3(2.30, 1.19, 1.88) * scale_r / bounds.size
	rock.position = Vector3.UP * scale_r * .42 - bounds.get_center() * rock.scale
	body.add_child(rock)

func _spawn_fallen_log(xz: Vector2, yaw: float) -> void:
	var y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, y + 0.24, xz.y)
	body.rotation = Vector3(0.0, yaw, 0.0)
	add_child(body)
	_add_box_col(body, Vector3(0.68, 0.56, 3.6), Vector3.ZERO)
	var log := _add_cyl(body, 0.26, 0.34, 3.6, 8, Vector3.ZERO, _mat_bark)
	log.rotation.x = PI * 0.5

func _add_box_col(body: StaticBody3D, sz: Vector3, pos: Vector3) -> void:
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz
	col.shape = b
	col.position = pos
	body.add_child(col)

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = sz
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, segs: int, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = h
	m.radial_segments = segs
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _load_filler_scene(glb_name: String) -> PackedScene:
	if _filler_cache.has(glb_name):
		return _filler_cache[glb_name]
	var dir := GIANTS_DIR if (glb_name.begins_with("giant_") and glb_name != "giant_chain_anchor.glb") else LIVING_DIR
	var path := dir + glb_name
	_filler_cache[glb_name] = load(path) as PackedScene if ResourceLoader.exists(path) else null
	return _filler_cache[glb_name]

func _spawn_giant_wreckage(xz: Vector2, yaw: float, glb_name: String, sc := 1.0, sink := 0.14, tag := "") -> void:
	var packed := _load_filler_scene(glb_name)
	if packed == null:
		return
	var y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.name = "GiantWreck_" + (tag if not tag.is_empty() else glb_name.get_basename())
	body.position = Vector3(xz.x, y - sink, xz.y)
	body.rotation.y = yaw
	add_child(body)
	var inst := packed.instantiate() as Node3D
	inst.scale = Vector3.ONE * sc
	body.add_child(inst)
	var item := CONTACTS.find_item_by_name(glb_name)
	if item >= 0:
		var col := CollisionShape3D.new()
		col.shape = CONTACTS.get_item_shapes(item)[0]
		col.scale = Vector3.ONE * sc
		body.add_child(col)

func _place_narrative_biome_fillers() -> void:
	var placed: Array[Vector2] = []
	for idx in BIOME_FILLERS.size():
		var spec: Dictionary = BIOME_FILLERS[idx]
		var origin := Layout.pixels_to_world(spec.px)
		var xz := _find_filler_pocket(origin, placed)
		if not is_finite(xz.x):
			continue
		var glb_name := str(spec.glb)
		var packed := _load_filler_scene(glb_name)
		if packed == null:
			continue
		var y := Relief.height_at(xz)
		var sink := float(spec.get("sink", 0.08))
		var body := StaticBody3D.new()
		body.name = "BiomeFiller_%02d" % idx
		body.position = Vector3(xz.x, y - sink, xz.y)
		body.rotation.y = fmod(float(idx) * 1.17 + 0.35, TAU)
		add_child(body)
		var inst := packed.instantiate() as Node3D
		var sc := float(spec.sc)
		inst.scale = Vector3.ONE * sc
		body.add_child(inst)
		# Mount baked contact mesh for all giant_* props (living ruins/arches/cairns carry embedded -colonly).
		var item := CONTACTS.find_item_by_name(glb_name)
		if item >= 0:
			var col := CollisionShape3D.new()
			col.shape = CONTACTS.get_item_shapes(item)[0]
			col.scale = Vector3.ONE * sc
			body.add_child(col)
		placed.append(xz)
		filler_count += 1

func _find_filler_pocket(origin: Vector2, placed: Array[Vector2]) -> Vector2:
	if _filler_spot_ok(origin, placed):
		return origin
	for ring in range(1, 9):
		var rad := float(ring) * 2.4
		for k in 10:
			var cand := origin + Vector2.from_angle(TAU * float(k) / 10.0) * rad
			if _filler_spot_ok(cand, placed):
				return cand
	return Vector2(INF, INF)

func _filler_spot_ok(xz: Vector2, placed: Array[Vector2]) -> bool:
	var half := Layout.MAP_SIZE * Layout.METERS_PER_PIXEL * 0.5 - Vector2(8.0, 8.0)
	if absf(xz.x) > half.x or absf(xz.y) > half.y:
		return false
	if Roads.verge_distance(xz) < 4.2:
		return false
	if Relief.height_at(xz) < Relief.water_height_at(xz) + 0.50:
		return false
	if not _far_from_camps(xz, 11.5):
		return false
	return _far_from_list(xz, placed, 9.0)
