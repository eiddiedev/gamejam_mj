extends Node3D
## 8-Archetype Giant Relic POIs (4 War + 4 Life, 10x-15x Titan scale) + 8 night-explosive cracked oil jars.
## Every POI has a unique silhouette, interactive mechanic, gameplay reward, narrative lore, beacon light,
## and automatic Tripo 3D .glb hot-swap from res://assets/maps/valley/giants/.

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const Sites := preload("res://scripts/valley/ValleyVigilSites.gd")

const Fire := preload("res://scripts/valley/look/RelicFire.gd")
const TRIPO_DIR := "res://assets/maps/valley/giants/"
const CONTACTS: MeshLibrary = preload("res://assets/maps/valley/giants/RelicContacts.tres")
const LABEL_FONT: Font = preload("res://heading.tres")

# 16 Western dark-fantasy Giant Relic POIs distributed along main road shoulders & 2nd-tier trails.
const GIANT_POIS := [
	# --- BIOME 0: 陨王遗谷（南河谷林地） ---
	{"id":"south_jars","kind":"oil_jar","cat":"war","title":"焦油罐","pixel":Vector2(390,775),"yaw":0.35,"embers":8,"bone":6,
	 "action":"登上罐顶，按 E 打开补给匣",
	 "lore":"追随百米陨王南迁的十五米巨裔工兵曾背负这些铁箍油瓮攻城，守军斩断吊索将其截留，如今反成南谷巡夜跳台。"},
	{"id":"south_cauldron","kind":"cauldron","cat":"life","title":"营地汤锅","pixel":Vector2(346,792),"yaw":0.55,"embers":4,"bone":0,
	 "action":"举灯，长按右键 生火熬汤",
	 "lore":"十五米巨裔部族的随军铁釜，釜底粘着焦黑麦壳与细鱼骨——他们带着老幼翻越冰岭抵达南谷时，早已断粮数日。"},
	{"id":"ossuary_shield","kind":"shield","cat":"war","title":"旧鸢盾","pixel":Vector2(309,738),"yaw":-0.48,"embers":0,"bone":6,
	 "action":"右键撬取铆钉，加固下一座围栏",
	 "lore":"巨裔重步兵护卫百米陨王时遗落的铁铆鸢盾，正面满是石堡重弩凿痕，撬下青铜铆钉仍可加固我们的围栏。"},
	{"id":"kiln_wine","kind":"wine_jar","cat":"life","title":"封蜡酒桶","pixel":Vector2(296,632),"yaw":0.82,"embers":10,"bone":0,
	 "action":"右键启封酒桶，备下淬剑烈酒",
	 "lore":"巨裔随军木匠箍制的橡木烈酒桶，封蜡烙着古巨文军印；烈酒浇上剑锋，入夜仍能燃起炽烈战火。"},
	# --- BIOME 1: 蚀沙古台（风口石堡） ---
	{"id":"sand_millstone","kind":"millstone","cat":"life","title":"磨剑石","pixel":Vector2(376,568),"yaw":0.22,"embers":0,"bone":0,
	 "action":"右键磨剑，增强本次远征的剑击",
	 "lore":"巨裔迁徙车队遗落的粗砂石磨，磨盘边缘留着河城孩童战后画下的粉笔跳格——昔日战具曾伴随两代凡人安居。"},
	{"id":"sand_horn","kind":"war_horn","cat":"war","title":"旧战号","pixel":Vector2(358,452),"yaw":0.75,"embers":0,"bone":0,
	 "action":"举灯暖热号口，探明附近的补给",
	 "lore":"十五米号角手在沙暴中遗落的青铜曲号；举灯炙热号腔吹响低鸣，仍能震慑踏夜而来的流亡残兵。"},
	{"id":"sand_helm","kind":"war_helm","cat":"war","title":"斥候铁盔","pixel":Vector2(472,468),"yaw":-0.92,"embers":0,"bone":0,
	 "action":"右键搜寻斥候留下的笔记",
	 "lore":"半埋沙丘的巨裔先锋铁盔，眉庇被守城巨石砸裂；探入盔内仍能拾得旧日战阵留下的守夜历练。"},
	{"id":"mid_jars","kind":"oil_jar","cat":"war","title":"焦油罐","pixel":Vector2(586,522),"yaw":0.44,"embers":12,"bone":6,
	 "action":"登上罐顶，按 E 打开补给匣",
	 "lore":"巨裔撤往中滩时遗弃的备用油瓮，瓮壁暗格封着干燥火绒；登顶可纵览两岸铸铁灯柱与河湾暗路。"},
	# --- BIOME 2: 枯木环堡（运河内城） ---
	{"id":"mill_oar","kind":"oar","cat":"life","title":"搁浅船桨","pixel":Vector2(708,582),"yaw":-0.18,"embers":0,"bone":0,
	 "action":"右键拆下桨木，留作营火柴薪",
	 "lore":"巨裔渡河长船折断的浸油柏木巨桨；运河木匠曾锯下桨叶修补水门闸板，劈下的干木至今仍是最耐烧的营火柴薪。"},
	{"id":"mill_east_cauldron","kind":"cauldron","cat":"life","title":"营地汤锅","pixel":Vector2(956,580),"yaw":-0.25,"embers":4,"bone":0,
	 "action":"举灯，长按右键 生火熬汤",
	 "lore":"铁釜耳环留着城防重链勒痕；当年河城守军击退巨裔后并未熔毁它，而是借这口巨釜替战后灾民熬过三个寒冬。"},
	{"id":"keep_shield","kind":"shield","cat":"war","title":"旧鸢盾","pixel":Vector2(1132,578),"yaw":0.65,"embers":0,"bone":10,
	 "action":"右键撬取铆钉，加固下一座围栏",
	 "lore":"盾背内侧刻着北境连年冻灾的记事刻痕——原来驱使巨裔举盾南下的并非贪婪，而是整片冰原熄灭后的求生本能。"},
	{"id":"keep_oar","kind":"oar","cat":"life","title":"搁浅船桨","pixel":Vector2(1158,492),"yaw":0.52,"embers":0,"bone":0,
	 "action":"右键拆下桨木，留作营火柴薪",
	 "lore":"这支巨桨被历代守夜人斜搭在护城河泥湾充当便桥——昔日渡河攻城的船桨，终成今日守护万家灯火的津梁。"},
	# --- BIOME 3: 黑曜长墙（极北终局） ---
	{"id":"north_horn","kind":"war_horn","cat":"war","title":"旧战号","pixel":Vector2(1058,342),"yaw":-0.45,"embers":0,"bone":0,
	 "action":"举灯暖热号口，探明附近的补给",
	 "lore":"号身上的铭文记载着三百年前迷雾之夜的真相——原初陨王倒下前吹响此号，只为呼唤走散的巨裔子民撤回北山。"},
	{"id":"north_millstone","kind":"millstone","cat":"life","title":"磨剑石","pixel":Vector2(1002,298),"yaw":-0.55,"embers":0,"bone":0,
	 "action":"右键磨剑，增强本次远征的剑击",
	 "lore":"父亲北上查探长墙途中曾借这面巨裔石磨砥砺长剑，石沿刻着他常念的守夜箴言：「HOLD UNTIL DAWN」。"},
	{"id":"wall_wine","kind":"wine_jar","cat":"life","title":"封蜡酒桶","pixel":Vector2(878,256),"yaw":0.18,"embers":16,"bone":0,
	 "action":"右键启封酒桶，备下淬剑烈酒",
	 "lore":"长墙脚下最后一口未开封的橡木桶，桶腹刻着古语「HOME」——浇在剑上是退敌烈焰，洒入雪中是送亡魂归乡的薄酒。"},
	{"id":"wall_helm","kind":"war_helm","cat":"war","title":"斥候铁盔","pixel":Vector2(968,196),"yaw":0.30,"embers":0,"bone":0,
	 "action":"右键搜寻斥候留下的笔记",
	 "lore":"铁盔内衬竟缝着一枚南岸运河城的渡船银币——三百年前开战前夕，曾有巨裔斥候与河城船夫在渡口以岩盐换麦粮。"}
]

# Tactical cracked oil jars on open ground near each main camp.
const CRACKED_JARS := [
	{"id":"jar_fallen","camp":"fallen_king","pixel":Vector2(398,835)},
	{"id":"jar_ossuary","camp":"ossuary_hunt","pixel":Vector2(276,761)},
	{"id":"jar_kiln","camp":"charcoal_kilns","pixel":Vector2(278,644)},
	{"id":"jar_sand","camp":"sandstone","pixel":Vector2(438,461)},
	{"id":"jar_mill","camp":"watermill","pixel":Vector2(782,598)},
	{"id":"jar_keep","camp":"root_keep","pixel":Vector2(1169,605)},
	{"id":"jar_bridge","camp":"high_bridge","pixel":Vector2(1118,455)},
	{"id":"jar_wall","camp":"obsidian_wall","pixel":Vector2(941,216)}
]

var pois: Array[Dictionary] = []
var stashes: Array[Dictionary] = [] # Alias for backward compatibility
var cracked_jars: Array[Dictionary] = []
var _tripo_cache := {}
var _mat_bronze: StandardMaterial3D
var _mat_bronze_dark: StandardMaterial3D
var _mat_clay: StandardMaterial3D
var _mat_seal_red: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_stone: StandardMaterial3D
var _mat_iron: StandardMaterial3D
var _mat_oil_glow: StandardMaterial3D
var _mat_war_glow: StandardMaterial3D
var _mat_life_glow: StandardMaterial3D
var _mat_outline: StandardMaterial3D

func _ready() -> void:
	name = "GiantRelics"
	_init_materials()
	for spec in GIANT_POIS:
		_build_poi(spec)
	for jar_spec in CRACKED_JARS:
		_build_cracked_jar(jar_spec)

func _init_materials() -> void:
	_mat_bronze = _toon_mat(Color("#5b7466"), 0.28, 0.68)
	_mat_bronze_dark = _toon_mat(Color("#3a4a43"), 0.34, 0.72)
	_mat_clay = _toon_mat(Color("#7c5742"), 0.06, 0.85)
	_mat_seal_red = _toon_mat(Color("#9e3f32"), 0.08, 0.76)
	_mat_wood = _toon_mat(Color("#654f3c"), 0.04, 0.88)
	_mat_stone = _toon_mat(Color("#7c8078"), 0.04, 0.90)
	_mat_iron = _toon_mat(Color("#4a4946"), 0.42, 0.62)

	_mat_oil_glow = _emit_mat(Color("#f09438"), Color("#ff8a24"), 2.1)
	_mat_war_glow = _emit_mat(Color("#e8c374"), Color("#f3b856"), 1.45)
	_mat_life_glow = _emit_mat(Color("#7fd6be"), Color("#62d4b8"), 1.40)

	_mat_outline = StandardMaterial3D.new()
	_mat_outline.albedo_color = Color("#181d1d")
	_mat_outline.cull_mode = BaseMaterial3D.CULL_FRONT
	_mat_outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _toon_mat(col: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	return m

func _emit_mat(col: Color, em: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = em
	m.emission_energy_multiplier = energy
	return m

func _safe_ground_point(pixel: Vector2, min_road_clear: float, camp_clear: float) -> Vector2:
	var origin := Layout.pixels_to_world(pixel)
	if _point_is_safe(origin, min_road_clear, camp_clear):
		return origin
	for ring in range(1, 11):
		var rad := float(ring) * 2.2
		for k in 12:
			var cand := origin + Vector2.from_angle(TAU * float(k) / 12.0) * rad
			if _point_is_safe(cand, min_road_clear, camp_clear):
				return cand
	return Vector2(INF, INF)

func _point_is_safe(xz: Vector2, min_road_clear: float, camp_clear: float) -> bool:
	var half := Layout.MAP_SIZE * Layout.METERS_PER_PIXEL * 0.5 - Vector2(6.0, 6.0)
	if absf(xz.x) > half.x or absf(xz.y) > half.y:
		return false
	if Roads.verge_distance(xz) < min_road_clear:
		return false
	var h := Relief.height_at(xz)
	if h < Relief.water_height_at(xz) + 0.42:
		return false
	for camp in Sites.CAMPS:
		var fire_xz := Layout.pixels_to_world(camp.fire)
		if xz.distance_to(fire_xz) < camp_clear:
			return false
		for site in camp.sites:
			var site_xz := Layout.pixels_to_world(site[1])
			if xz.distance_to(site_xz) < 3.8:
				return false
	return true

func _load_tripo_scene(asset_name: String) -> PackedScene:
	if _tripo_cache.has(asset_name):
		return _tripo_cache[asset_name]
	var path := TRIPO_DIR + asset_name
	var packed: PackedScene = null
	if ResourceLoader.exists(path):
		packed = load(path) as PackedScene
	_tripo_cache[asset_name] = packed
	return packed

func _instantiate_tripo_or_null(asset_name: String, target_height: float, fit_height := false) -> Node3D:
	var packed := _load_tripo_scene(asset_name)
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return null
	if fit_height:
		var bounds := _measure_aabb(inst)
		var h := maxf(0.1, bounds.size.y)
		var scale_factor := target_height / h
		inst.scale = Vector3(scale_factor * 1.22, scale_factor, scale_factor * 1.22)
		inst.position.y = -bounds.position.y * scale_factor
	return inst

func _measure_aabb(node: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	for child in node.find_children("*", "VisualInstance3D", true, false):
		var vi := child as VisualInstance3D
		if vi == null:
			continue
		var box := vi.get_aabb()
		acc = box if first else acc.merge(box)
		first = false
	return acc if not first else AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0))

# The contact mesh uses the same model-space origin as the rendered GLB.
func _mount_relic(body: StaticBody3D, collision: CollisionShape3D, model: Node3D) -> void:
	body.add_child(model)
	var item := CONTACTS.find_item_by_name(model.scene_file_path.get_file())
	if item >= 0:
		collision.shape = CONTACTS.get_item_shapes(item)[0]
		collision.position = model.position
		collision.scale = Vector3.ONE * model.scale.y

func _build_poi(spec: Dictionary) -> void:
	var clear := 3.5 if spec.kind == "oil_jar" else 2.6
	var center := _safe_ground_point(spec.pixel, clear, 8.2)
	if not is_finite(center.x):
		return
	var yaw: float = spec.yaw
	var group := Node3D.new()
	group.name = "GiantPOI_" + spec.id
	add_child(group)

	var interact_pos := Vector3(center.x, Relief.height_at(center) + 0.5, center.y)
	var reach := 4.8
	var verb := "search"
	var hits_need := 0
	match spec.kind:
		"oil_jar":
			interact_pos = _build_oil_jar_parkour(group, center, yaw)
			reach = 2.95
			verb = "climb"
		"shield":
			interact_pos = _spawn_giant_shield(group, center, yaw)
			reach = 4.8
			verb = "salvage"
			hits_need = 2
		"war_horn":
			interact_pos = _spawn_giant_war_horn(group, center, yaw)
			reach = 5.0
			verb = "lantern"
		"war_helm":
			interact_pos = _spawn_giant_helm(group, center, yaw)
			reach = 5.0
			verb = "search"
		"cauldron":
			interact_pos = _spawn_giant_cauldron(group, center, yaw)
			reach = 5.1
			verb = "lantern"
		"wine_jar":
			interact_pos = _spawn_giant_wine_jar(group, center, yaw)
			reach = 4.8
			verb = "salvage"
			hits_need = 1
		"oar":
			interact_pos = _spawn_giant_oar(group, center, yaw)
			reach = 5.4
			verb = "salvage"
			hits_need = 2
		"millstone":
			interact_pos = _spawn_giant_millstone(group, center, yaw)
			reach = 4.8
			verb = "salvage"
			hits_need = 3

	# Glowing interactive shrine/marker crystal + ground beacon ring + floating nameplate
	var marker := Node3D.new()
	marker.name = "Beacon_" + spec.id
	marker.position = interact_pos
	group.add_child(marker)

	var is_war: bool = spec.cat == "war"
	if spec.kind != "cauldron":
		var gem := MeshInstance3D.new()
		var g_mesh := BoxMesh.new()
		g_mesh.size = Vector3(0.54, 0.36, 0.42) if spec.kind == "oil_jar" else Vector3(0.34, 0.54, 0.34)
		gem.mesh = g_mesh
		gem.material_override = _mat_war_glow if is_war else _mat_life_glow
		gem.position.y = 0.34
		if spec.kind != "oil_jar":
			gem.rotation = Vector3(0.35, yaw, 0.35)
		marker.add_child(gem)

		var ring := MeshInstance3D.new()
		var t_mesh := TorusMesh.new()
		t_mesh.inner_radius = 2.00 if spec.kind != "oil_jar" else 0.72
		t_mesh.outer_radius = 2.22 if spec.kind != "oil_jar" else 0.86
		t_mesh.rings = 24
		t_mesh.ring_segments = 8
		ring.mesh = t_mesh
		ring.material_override = _mat_war_glow if is_war else _mat_life_glow
		var ground_y := Relief.height_at(Vector2(interact_pos.x, interact_pos.z))
		ring.position.y = (0.04 if spec.kind == "oil_jar" else (ground_y + 0.14 - interact_pos.y))
		marker.add_child(ring)

		# Tier-B Giant Relic secondary outer aura ring + subtle skyward shimmer pillar
		if spec.kind != "oil_jar":
			var outer_r := MeshInstance3D.new()
			var tm2 := TorusMesh.new()
			tm2.inner_radius = 2.52
			tm2.outer_radius = 2.62
			tm2.rings = 28
			tm2.ring_segments = 8
			outer_r.mesh = tm2
			outer_r.material_override = _mat_war_glow if is_war else _mat_life_glow
			outer_r.position.y = ground_y + 0.09 - interact_pos.y
			marker.add_child(outer_r)
		var beam := MeshInstance3D.new()
		var b_cyl := CylinderMesh.new()
		b_cyl.top_radius = 0.08
		b_cyl.bottom_radius = 0.42
		b_cyl.height = 5.6
		b_cyl.radial_segments = 10
		beam.mesh = b_cyl
		var beam_mat := StandardMaterial3D.new()
		beam_mat.albedo_color = Color("#ffca7424") if is_war else Color("#80e6cf22")
		beam_mat.emission_enabled = true
		beam_mat.emission = Color("#ffca74") if is_war else Color("#80e6cf")
		beam_mat.emission_energy_multiplier = 1.15
		beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		beam.material_override = beam_mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.position.y = 2.85
		marker.add_child(beam)

	var verb_tag := "【右键  采集】" if verb == "salvage" else ("【开灯靠近】" if verb == "lantern" else ("【跳爬登顶】" if verb == "climb" else "【右键探查】"))
	if spec.kind == "cauldron":
		verb_tag = "举灯，长按右键 生火"
	var badge := Label3D.new()
	badge.font = LABEL_FONT
	badge.text = str(spec.title).split("·")[0] + "\n" + verb_tag
	badge.font_size = 34
	badge.pixel_size = 0.0085
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.no_depth_test = true
	badge.visibility_range_end = 9.0 if spec.kind == "cauldron" else 21.0
	badge.modulate = Color("#ffe5a6") if is_war else Color("#aaf2df")
	if spec.kind == "cauldron":
		badge.modulate = Color("#e3d4ba")
	badge.outline_modulate = Color("#131c1a")
	badge.outline_size = 10
	badge.position.y = 2.35
	marker.add_child(badge)

	if spec.kind != "cauldron":
		var light := OmniLight3D.new()
		light.light_color = Color("#ffca74") if is_war else Color("#80e6cf")
		light.light_energy = 1.65
		light.omni_range = 6.8
		light.position.y = 1.15
		marker.add_child(light)

	var exact_xz := Vector2(interact_pos.x, interact_pos.z)
	var record := {
		"id": spec.id,
		"kind": spec.kind,
		"cat": spec.cat,
		"verb": verb,
		"hits": 0,
		"hits_need": hits_need,
		"heat": 0.0,
		"heat_need": 1.5,
		"title": spec.title,
		"action": spec.action,
		"lore": spec.lore,
		"embers": spec.embers,
		"bone": spec.bone,
		"position": interact_pos,
		"world_xz": exact_xz,
		"reach": reach,
		"marker": marker,
		"badge": badge,
		"node": marker,
		"collected": false
	}
	pois.append(record)
	if spec.kind == "oil_jar":
		stashes.append(record)

func _build_oil_jar_parkour(group: Node3D, center: Vector2, yaw: float) -> Vector3:
	# Stepped staircase layout with clean spacing & gentle walk-up shield ramp so the player can NEVER wedge between props.
	var shield_xz := center + Vector2(-3.2, 0.35).rotated(yaw)
	if Roads.verge_distance(shield_xz) >= 1.6 and Relief.height_at(shield_xz) >= Relief.water_height_at(shield_xz) + 0.35:
		_spawn_giant_shield(group, shield_xz, yaw + PI * 0.5)
	var jar_specs := [
		{"off": Vector2(-1.35, 0.30), "r": 1.05, "h": 0.95, "tilt": Vector3.ZERO},
		{"off": Vector2(0.55, 0.05), "r": 1.18, "h": 1.62, "tilt": Vector3.ZERO},
		{"off": Vector2(2.45, -0.10), "r": 1.32, "h": 2.28, "tilt": Vector3.ZERO}
	]
	var highest_top := Vector3(center.x, Relief.height_at(center) + 1.2, center.y)
	for idx in jar_specs.size():
		var js: Dictionary = jar_specs[idx]
		var j_xz := center + (js.off as Vector2).rotated(yaw)
		if Roads.verge_distance(j_xz) < 1.45 or Relief.height_at(j_xz) < Relief.water_height_at(j_xz) + 0.35:
			continue
		highest_top = _spawn_giant_oil_jar(group, j_xz, js.r, js.h, yaw + idx * 0.9, js.tilt, false)
	return highest_top + Vector3(0.0, 0.05, 0.0)

func _build_cracked_jar(spec: Dictionary) -> void:
	var xz := _safe_ground_point(spec.pixel, 2.0, 6.2)
	if not is_finite(xz.x):
		return
	var group := Node3D.new()
	group.name = "CrackedJar_" + spec.id
	add_child(group)
	var top_pos := _spawn_giant_oil_jar(group, xz, 1.24, 1.72, 0.4, Vector3(0.05, 0.0, 0.03), true)
	var ground_y := Relief.height_at(xz)
	cracked_jars.append({
		"id": spec.id,
		"camp": spec.camp,
		"position": Vector3(xz.x, ground_y + 0.85, xz.y),
		"top": top_pos,
		"node": group,
		"hits": 0, "detonated": false
	})

func _spawn_giant_oil_jar(parent: Node3D, xz: Vector2, radius: float, height: float, yaw: float, tilt: Vector3, cracked: bool) -> Vector3:
	var ground_y := Relief.height_at(xz)
	var root := StaticBody3D.new()
	root.position = Vector3(xz.x, ground_y - 0.12, xz.y)
	root.rotation = Vector3(tilt.x, yaw, tilt.z)
	parent.add_child(root)

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius * 0.84
	cyl.height = height
	col.shape = cyl
	col.position.y = height * 0.5
	root.add_child(col)

	var asset_name := "giant_cracked_oil_jar.glb" if cracked else "giant_oil_jar.glb"
	var tripo := _instantiate_tripo_or_null(asset_name, height, true)
	if tripo != null:
		_mount_relic(root, col, tripo)
	else:
		_add_outlined_cyl(root, radius * 0.84, radius * 0.72, height * 0.72, Vector3(0.0, height * 0.36, 0.0), _mat_bronze)
		_add_cyl(root, radius * 0.94, radius * 0.84, height * 0.22, Vector3(0.0, height * 0.80, 0.0), _mat_bronze_dark)
		_add_cyl(root, radius * 1.02, radius * 0.98, height * 0.12, Vector3(0.0, height * 0.94, 0.0), _mat_bronze)
		for side in [-1.0, 1.0]:
			_add_box(root, Vector3(radius * 0.26, height * 0.28, radius * 0.24), Vector3(side * radius * 0.92, height * 0.64, 0.0), Vector3.ZERO, _mat_bronze_dark)

	if cracked and tripo == null:
		var crack_r := minf(radius * 0.78, height * 0.52)
		for k in 3:
			var ang := float(k) * 2.1 + 0.4
			_add_box(root, Vector3(radius * 0.08, height * 0.46, radius * 0.08),
				Vector3(cos(ang) * crack_r, height * 0.46, sin(ang) * crack_r),
				Vector3(0.0, -ang, 0.16), _mat_oil_glow)
	if cracked:
		var glow := OmniLight3D.new()
		glow.light_color = Color("#ff9332")
		glow.light_energy = 1.45
		glow.omni_range = 5.2
		glow.position.y = height * 0.72
		root.add_child(glow)
	return Vector3(xz.x, ground_y - 0.12 + height, xz.y)

func _spawn_giant_shield(parent: Node3D, xz: Vector2, yaw: float) -> Vector3:
	var ground_y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, ground_y + 0.20, xz.y)
	body.rotation = Vector3(0.22, yaw, 0.0)
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(2.45, 0.36, 3.20)
	col.shape = box_shape
	body.add_child(col)

	var tripo := _instantiate_tripo_or_null("giant_shield.glb", 2.2)
	if tripo != null:
		_mount_relic(body, col, tripo)
	else:
		_add_box(body, Vector3(2.45, 0.32, 3.20), Vector3.ZERO, Vector3.ZERO, _mat_bronze_dark)
		_add_cyl(body, 0.48, 0.65, 0.22, Vector3(0.0, 0.22, 0.0), _mat_bronze)
		for s in [-1.0, 1.0]:
			_add_box(body, Vector3(0.18, 0.38, 3.24), Vector3(s * 1.15, 0.02, 0.0), Vector3.ZERO, _mat_iron)
	return Vector3(xz.x, ground_y + 1.05, xz.y)

func _spawn_giant_war_horn(parent: Node3D, xz: Vector2, yaw: float) -> Vector3:
	var ground_y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, ground_y + 0.45, xz.y)
	body.rotation = Vector3(0.0, yaw, 0.0)
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.65, 1.45, 3.6)
	col.shape = box
	col.position.y = 0.45
	body.add_child(col)

	var tripo := _instantiate_tripo_or_null("giant_war_horn.glb", 2.0)
	if tripo != null:
		# Seat the low curve of the horn in the ground under the interaction body.
		tripo.position.y = -0.57
		_mount_relic(body, col, tripo)
	else:
		# Curved segmented colossal bronze war horn
		var segs := [
			{"p": Vector3(0.0, 0.25, -1.2), "r1": 0.22, "r2": 0.38, "l": 1.1, "rx": 1.35},
			{"p": Vector3(0.0, 0.52, -0.1), "r1": 0.38, "r2": 0.62, "l": 1.3, "rx": 1.18},
			{"p": Vector3(0.0, 0.96, 1.05), "r1": 0.62, "r2": 0.98, "l": 1.35, "rx": 0.92}
		]
		for s in segs:
			var m := _add_cyl(body, s.r2, s.r1, s.l, s.p, _mat_bronze)
			m.rotation.x = s.rx
		var mouth := _add_cyl(body, 1.04, 0.96, 0.20, Vector3(0.0, 1.38, 1.56), _mat_bronze_dark)
		mouth.rotation.x = 0.85
	return Vector3(xz.x, ground_y + 1.65, xz.y)

func _spawn_giant_helm(parent: Node3D, xz: Vector2, yaw: float) -> Vector3:
	var ground_y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, ground_y - 0.32, xz.y)
	body.rotation = Vector3(0.16, yaw, -0.18)
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.62
	col.shape = sph
	col.position.y = 1.15
	body.add_child(col)

	var tripo := _instantiate_tripo_or_null("giant_war_helm.glb", 2.8)
	if tripo != null:
		_mount_relic(body, col, tripo)
	else:
		var dome := MeshInstance3D.new()
		var d_mesh := SphereMesh.new()
		d_mesh.radius = 1.62
		d_mesh.height = 2.6
		d_mesh.radial_segments = 14
		d_mesh.rings = 8
		dome.mesh = d_mesh
		dome.material_override = _mat_bronze_dark
		dome.position.y = 1.15
		body.add_child(dome)
		_add_box(body, Vector3(0.32, 0.96, 2.35), Vector3(0.0, 2.32, 0.0), Vector3.ZERO, _mat_bronze)
		_add_box(body, Vector3(1.9, 0.24, 0.55), Vector3(0.0, 1.05, 1.35), Vector3(0.25, 0.0, 0.0), _mat_iron)
	return Vector3(xz.x, ground_y + 2.35, xz.y)

func _spawn_giant_cauldron(parent: Node3D, xz: Vector2, yaw: float) -> Vector3:
	var ground_y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, ground_y - 0.1, xz.y)
	body.rotation.y = yaw
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.68
	cyl.height = 1.85
	col.shape = cyl
	col.position.y = 0.92
	body.add_child(col)

	var tripo := _instantiate_tripo_or_null("giant_cauldron.glb", 2.1)
	if tripo != null:
		_mount_relic(body, col, tripo)
	else:
		# Tripod giant bronze marching cauldron (鼎/铜釜)
		for k in 3:
			var ang := TAU * float(k) / 3.0
			_add_cyl(body, 0.26, 0.20, 0.85, Vector3(cos(ang) * 1.15, 0.35, sin(ang) * 1.15), _mat_iron)
		_add_outlined_cyl(body, 1.66, 1.32, 1.32, Vector3(0.0, 1.12, 0.0), _mat_bronze_dark)
		_add_cyl(body, 1.78, 1.72, 0.18, Vector3(0.0, 1.82, 0.0), _mat_bronze)
		for side in [-1.0, 1.0]:
			_add_box(body, Vector3(0.32, 0.55, 0.38), Vector3(side * 1.68, 1.78, 0.0), Vector3.ZERO, _mat_bronze)
		# Warm ember bed underneath cauldron
		_add_cyl(body, 0.72, 0.85, 0.18, Vector3(0.0, 0.14, 0.0), _mat_wood)
	return Vector3(xz.x, ground_y + 1.85, xz.y)

func _spawn_giant_wine_jar(parent: Node3D, xz: Vector2, yaw: float) -> Vector3:
	var ground_y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, ground_y - 0.10, xz.y)
	body.rotation = Vector3(0.08, yaw, -0.05)
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.38
	cyl.height = 2.25
	col.shape = cyl
	col.position.y = 1.12
	body.add_child(col)

	var tripo := _instantiate_tripo_or_null("giant_wine_jar.glb", 2.5)
	if tripo != null:
		_mount_relic(body, col, tripo)
	else:
		# Wide clay wine amphora with crimson mud seal
		_add_outlined_cyl(body, 1.42, 0.96, 1.35, Vector3(0.0, 0.68, 0.0), _mat_clay)
		_add_cyl(body, 0.96, 1.42, 0.65, Vector3(0.0, 1.62, 0.0), _mat_clay)
		_add_cyl(body, 0.88, 0.92, 0.34, Vector3(0.0, 2.08, 0.0), _mat_seal_red)
		_add_box(body, Vector3(1.15, 0.32, 0.18), Vector3(0.0, 1.22, 1.32), Vector3.ZERO, _mat_seal_red)
	return Vector3(xz.x, ground_y + 2.25, xz.y)

func _spawn_giant_oar(parent: Node3D, xz: Vector2, yaw: float) -> Vector3:
	var ground_y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, ground_y + 0.24, xz.y)
	body.rotation = Vector3(0.10, yaw, 0.0)
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.42, 0.28, 5.2)
	col.shape = box
	body.add_child(col)

	var tripo := _instantiate_tripo_or_null("giant_oar.glb", 1.6)
	if tripo != null:
		_mount_relic(body, col, tripo)
	else:
		# Sloped giant broken boat oar footbridge
		_add_box(body, Vector3(0.46, 0.34, 3.2), Vector3(0.0, 0.0, -1.1), Vector3.ZERO, _mat_wood)
		_add_box(body, Vector3(1.42, 0.20, 2.35), Vector3(0.0, -0.02, 1.35), Vector3.ZERO, _mat_wood)
		_add_box(body, Vector3(0.56, 0.40, 0.38), Vector3(0.0, 0.0, 0.15), Vector3.ZERO, _mat_bronze)
	return Vector3(xz.x, ground_y + 0.62, xz.y)

func _spawn_giant_millstone(parent: Node3D, xz: Vector2, yaw: float) -> Vector3:
	var ground_y := Relief.height_at(xz)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, ground_y - 0.08, xz.y)
	body.rotation.y = yaw
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.62
	cyl.height = 1.08
	col.shape = cyl
	col.position.y = 0.54
	body.add_child(col)

	var tripo := _instantiate_tripo_or_null("giant_millstone.glb", 1.4)
	if tripo != null:
		_mount_relic(body, col, tripo)
	else:
		_add_outlined_cyl(body, 1.64, 1.68, 0.52, Vector3(0.0, 0.26, 0.0), _mat_stone)
		_add_outlined_cyl(body, 1.56, 1.60, 0.52, Vector3(0.08, 0.78, -0.05), _mat_stone)
		_add_cyl(body, 0.36, 0.36, 0.24, Vector3(0.08, 1.08, -0.05), _mat_iron)
	return Vector3(xz.x, ground_y + 1.08, xz.y)

func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = h
	m.radial_segments = 14
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _add_outlined_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := _add_cyl(parent, top_r, bot_r, h, pos, mat)
	var out := MeshInstance3D.new()
	out.mesh = mi.mesh
	out.material_override = _mat_outline
	out.position = pos
	out.scale = Vector3(1.04, 1.02, 1.04)
	parent.add_child(out)
	return mi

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

func nearest_poi(world_pos: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in pois.size():
		var item: Dictionary = pois[i]
		if item.collected:
			continue
		var d: float = world_pos.distance_to(item.position)
		var horiz := Vector2(world_pos.x, world_pos.z).distance_to(item.world_xz)
		# Oil jar high stashes require climbing onto the top deck (true 3D distance check!)
		var dist := d if item.kind == "oil_jar" else minf(d, horiz)
		if dist < float(item.reach) and dist < best_d:
			best_d = dist
			best = i
	return best

func near_climb_hint(world_pos: Vector3, max_dist := 6.8) -> Dictionary:
	for item in pois:
		if item.collected or item.kind != "oil_jar":
			continue
		var horiz := Vector2(world_pos.x, world_pos.z).distance_to(item.world_xz)
		if horiz <= max_dist and world_pos.y < float(item.position.y) - 0.55:
			return item
	return {}

func consume_poi(index: int, _animate := true) -> Dictionary:
	if index < 0 or index >= pois.size() or pois[index].collected:
		return {}
	pois[index].collected = true
	var node: Node3D = pois[index].marker
	if is_instance_valid(node):
		node.hide()
	if pois[index].kind == "cauldron":
		var ground: Vector2 = pois[index].world_xz
		pois[index]["stove"] = Fire.soup(self,Vector3(ground.x,Relief.height_at(ground),ground.y))
	return pois[index]

func nearest_stash(world_pos: Vector3, max_dist := 2.65) -> int:
	var idx := nearest_poi(world_pos)
	if idx >= 0 and world_pos.distance_to(pois[idx].position) <= max_dist:
		return idx
	return -1

func collect_stash(index: int) -> Dictionary:
	return consume_poi(index)

func nearest_cracked_jar(world_pos: Vector3, max_dist := 4.4) -> int:
	var best := -1
	var best_d := max_dist
	for i in cracked_jars.size():
		var jar: Dictionary = cracked_jars[i]
		if jar.detonated:
			continue
		var d := Vector2(world_pos.x, world_pos.z).distance_to(Vector2(jar.position.x, jar.position.z))
		if d < best_d:
			best_d = d
			best = i
	return best

func strike_jar(index: int) -> int:
	var jar := cracked_jars[index]
	if jar.detonated: return 0
	jar.hits += 1
	if jar.hits < 4:
		var body: Node3D = jar.node.get_child(0)
		var tween: Tween = jar.get("rock")
		if tween: tween.kill()
		tween = body.create_tween()
		jar.rock = tween
		var angle := .055 * float(jar.hits)
		tween.tween_property(body,"rotation:z",.03 + angle,.05)
		tween.tween_property(body,"rotation:z",.03 - angle*.65,.09)
		tween.tween_property(body,"rotation:z",.03,.12)
	return jar.hits

func detonate_jar(index: int, animate := true) -> Dictionary:
	if index < 0 or index >= cracked_jars.size() or cracked_jars[index].detonated:
		return {}
	cracked_jars[index].detonated = true
	var node: Node3D = cracked_jars[index].node
	if is_instance_valid(node):
		node.hide()
		for body in node.find_children("*", "CollisionShape3D", true, false):
			(body as CollisionShape3D).set_deferred("disabled", true)
	if animate:
		Fire.blast(self,cracked_jars[index].position)
	return cracked_jars[index]

func reset_cracked_jars() -> void:
	for jar in cracked_jars:
		jar.detonated = false
		jar.hits = 0
		var tween: Tween = jar.get("rock")
		if tween: tween.kill()
		(jar.node.get_child(0) as Node3D).rotation.z = .03
		var node: Node3D = jar.node
		if is_instance_valid(node):
			node.show()
			for body in node.find_children("*", "CollisionShape3D", true, false):
				(body as CollisionShape3D).set_deferred("disabled", false)

func reset_all_pois() -> void:
	for item in pois:
		if is_instance_valid(item.get("stove")):
			item.stove.hide()
			item.stove.queue_free()
			item.erase("stove")
		item.collected = false
		item.hits = 0
		item.heat = 0.0
		var marker: Node3D = item.marker
		if is_instance_valid(marker):
			marker.show()
	reset_cracked_jars()

func poi_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in pois:
		if item.collected:
			continue
		out.append({
			"world": item.world_xz,
			"cat": item.cat,
			"title": item.title,
			"visited": false
		})
	return out

func sync_region_locks(trail) -> void:
	if trail == null:
		return
	for item: Dictionary in pois:
		var ok: bool = trail.point_unlocked(item.world_xz)
		if is_instance_valid(item.marker):
			item.marker.visible = ok and not item.collected
		if is_instance_valid(item.get("badge")):
			item.badge.visible = ok and not item.collected
