extends Node3D
## Living-World Ecosystem (25 new POIs achieving <=10s pacing across all 17 valley roads):
## - 5 Friendly Quest-Giving NPCs (spatial mini-quests with distinct actions, lore & rewards)
## - 10 Non-Hostile Living Creatures (4 Watch Ravens, 3 Pale Valley Stags, 3 Lantern Wisp Swarms)
## - 10 Action Breakables & Parkour Platforms (4 Frost Crystal Clusters, 2 Vine Crates, 4 Reef Climb Platforms)
## Uses stylized Western dark-fantasy Blender .glb models from res://assets/maps/valley/living/.

const MasonPiling := preload("res://scripts/valley/look/MasonPiling.gd")
const CharacterArt := preload("res://scripts/model/ValleyCharacterArt.gd")

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Water := preload("res://scripts/valley/ValleyWater.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const Fire := preload("res://scripts/valley/look/RelicFire.gd")
const Mark := preload("res://scripts/valley/look/VigilMark.gd")
const Sites := preload("res://scripts/valley/ValleyVigilSites.gd")
const LABEL_FONT: Font = preload("res://heading.tres")
const LIVING_DIR := "res://assets/maps/valley/living/"

const NPC_THANKS_REACH := 2.1
const NPC_TURNIN_TRIGGER := 2.45
const NPC_TURNIN_STAND_DISTANCE := 1.45
const NPC_TURNIN_APPROACH_TIMEOUT := 3.0
var _cinematic_walker: Node3D
const NPC_SPECS := [
	{"id":"npc_ferryman","title":"老渡船匠","pixel":Vector2(554,810),"biome":0,"quest":"bell",
	 "cloak":Color("#4b7385"),"target_off":Vector2(12.0, 0.0),
	 "intro":"老渡船匠朝你挥手：「帮我把东侧浅水河滩里的沉水铜钟捞回来，我把旧骨材和关于你父亲渡河的事告诉你！对了，听说守完第 3 站灰炭窑场后，去西北角旧烽火台能遇到认得你父亲提灯的小鬼魂。」",
	 "hint":"去东侧金色菱形标记的浅水河滩捞取沉水铜钟（靠近按 E）",
	 "done_text":"老渡船匠接过铜钟：「十年前你父亲渡河时也披着这身雨衣——他临走说，北墙灯若黑了，定要顺西路一路点过去。西北角旧烽火台那只小灯灵还等着你呢。」（骨材 +10 / 余烬 +6 / 经验 +8）",
	 "locked_line":"老渡船匠朝西边扬了扬下巴：「河面风浪还没稳，等你守住前面的营火再来帮我捞钟吧。对了，守完第 1 站就能去南岸「废渡口」拿围栏图纸，守完第 3 站「灰炭窑场」还能去西北角找小鬼魂『烛影小灵』！」",
	 "bone":10,"embers":6,"xp":8},
	{"id":"npc_soupwoman","title":"熬汤妇人","pixel":Vector2(759,818),"biome":1,"quest":"hearth",
	 "cloak":Color("#8b5446"),"target_off":Vector2(3.0, -1.5),
	 "intro":"熬汤妇人护着冷灶叹息：「炭潮了点不着……守夜人，请你开着提灯（F）靠在石灶边替我引燃炭火吧。」",
	 "hint":"保持提灯开启（F），站在妇人旁的冷石灶边 2 秒引燃炉火",
	 "done_text":"滚烫麦汤盛入陶碗，你瞬间恢复满血满油！「三百年前寒冬全靠那口巨裔铁釜活命。这捆柏木柴你带上！」（满血满油 / 干柴 +1 / 骨材 +4 / 余烬 +8 / 经验 +8）",
	 "locked_line":"熬汤妇人缩了缩袖子：「这片荒台还没通烽火，我先守着冷灶等你。守住前面的主营火再过来替我引火吧。」",
	 "bone":4,"embers":8,"xp":8},
	{"id":"npc_apprentice","title":"受困守夜学徒","pixel":Vector2(438,298),"biome":1,"quest":"crystals",
	 "cloak":Color("#536f57"),"target_off":Vector2(4.6, 2.0),
	 "intro":"年轻守夜学徒被寒晶堵在岩棚下：「前辈！快帮我敲碎挡住棚口的两簇寒晶！顺路再往西北走就是旧烽火台，那只小鬼魂『烛影小灵』一直在塔边飘着呢。」",
	 "hint":"按 E 敲碎挡在学徒身旁的 2 簇发光寒晶",
	 "done_text":"学徒松了口气递上旧笔记：「谢前辈解围！北墙主烽台已经黑了三天，寒潮正顺北坡往下压。西北角旧烽火台的小鬼魂若肯随行，夜里能替你挡不少怪。」（骨材 +10 / 余烬 +4 / 经验 +18）",
	 "locked_line":"受困学徒隔着寒晶喊道：「前辈！再往左上角走就是旧烽火台，父亲留下的小鬼魂『烛影小灵』就在营火旁飘着！先守过第 3 站「灰炭窑场」就能点亮旧烽火台带走它；这边等前面营火打通了再来帮我破冰！」",
	 "bone":10,"embers":4,"xp":18},
	{"id":"npc_mason","title":"落单老石匠","pixel":Vector2(630,316),"biome":2,"quest":"pilings",
	 "cloak":Color("#786b52"),"target_off":Vector2(6.5, -2.5),
	 "intro":"老石匠扶着裂开的石桥墩喊道：「守夜的小伙子，帮我把旁边三根松动的桥桩砸紧，送你祖传围栏图谱！」",
	 "hint":"靠近后按 E 敲紧老石匠附近的 3 根松动石桩",
	 "done_text":"老石匠收锤大笑：「这手劲真像你爹！围栏蓝图已升至二阶，北墙石基绝不会垮。」（围栏蓝图升阶 / 骨材 +12 / 余烬 +8 / 经验 +12）",
	 "locked_line":"老石匠敲了敲石锤：「桥东这片还没点起烽火，先回当前营火守夜推进路线。听说过了第 4 站「风口驿营」，还能顺着驿营高台的石刻去东北角寻那座「雪盆孤碑」！」",
	 "bone":12,"embers":8,"xp":12},
	{"id":"npc_veteran","title":"河岸拾荒老兵","pixel":Vector2(898,680),"biome":2,"quest":"mud_tags",
	 "cloak":Color("#675574"),"target_off":Vector2(7.0, 4.0),
	 "intro":"独臂老兵指着昏暗河滩：「西路老兄弟的守夜铜牌埋在泥滩里，提灯照一照河滩，认准旧红绳和牌上的灯纹，把三枚铜牌带回来吧。」",
	 "hint":"按 F 开启提灯，靠近泥滩上系着旧红绳的三枚铜牌",
	 "done_text":"老兵摩挲着三枚铜牌低声道：「你父亲把西路老兄弟的牌子都托付在这儿。带着他们的灯油往北去吧。」（骨材 +10 / 余烬 +14 / 经验 +15）",
	 "locked_line":"独臂老兵朝河雾望了一眼：「东岸这边夜里还没压住阵脚，等你沿着西路点亮前面的营火再来帮我寻铜牌吧。」",
	 "bone":10,"embers":14,"xp":15}
]

# The neck pivot turns the forehead toward the approaching hand.
const MOTH_FAREWELL_SECONDS := 3.6
const RAVEN_FAREWELL_SECONDS := 1.7
const STAG_BOW := Vector3(deg_to_rad(34.), 0., deg_to_rad(-8.))
const DAY_STRIKE_CONTACT := 0.24
const WISP_R4_PREVIOUS_HOME := Vector2(-47.1, -74.1)

const CREATURE_SPECS := [
	# 4 Watch Ravens (Approach / Lit Lantern -> flies 24m to reveal hidden bone+ember cache!)
	{"id":"raven_south","kind":"raven","title":"南岸守夜渡鸦","pixel":Vector2(262,900),"biome":0,"flight_off":Vector2(16.0, -11.0)},
	{"id":"raven_nw","kind":"raven","title":"北林渡鸦","pixel":Vector2(493,251),"biome":1,"flight_off":Vector2(20.0, 12.0)},
	{"id":"raven_canal","kind":"raven","title":"东岸寻宝渡鸦","pixel":Vector2(961,691),"biome":2,"flight_off":Vector2(-20.0, -12.0)},
	{"id":"raven_bridge","kind":"raven","title":"桥南守夜渡鸦","pixel":Vector2(1092,479),"biome":2,"flight_off":Vector2(-18.0, -16.0)},
	# 3 Pale Valley Stags (Turn Lantern OFF + Walk slowly -> bows & sheds antler bone!)
	{"id":"stag_r6","kind":"stag","title":"河谷白鹿","pixel":Vector2(660,717),"biome":0,"roam_half":Vector2(2.1,5.4)},
	{"id":"stag_west","kind":"stag","title":"砂谷白鹿","pixel":Vector2(331,419),"biome":1},
	{"id":"stag_loop","kind":"stag","title":"高桥白鹿","pixel":Vector2(1171,409),"biome":2,"roam_half":Vector2(6,6)},
	# 3 Lantern Wisp Swarms (Turn Lantern ON -> follow player 15m to light unlit roadside shrine!)
	{"id":"wisp_r4","kind":"wisp","title":"桥北灯蛾群","pixel":Vector2(1000,440),"biome":2,"shrine_off":Vector2(15.0, 3.0)},
	{"id":"wisp_loopc","kind":"wisp","title":"林间灯蛾群","pixel":Vector2(415,231),"biome":1,"shrine_off":Vector2(3.0, -15.0)},
	{"id":"wisp_east","kind":"wisp","title":"河岸灯蛾群","pixel":Vector2(1019,658),"biome":2,"shrine_off":Vector2(15.0, -5.0)}
]

const ACTION_SPECS := [
	# 6 Breakable Obstacles (Daytime salvage)
	{"id":"brk_frost_1","kind":"frost","title":"西坡寒晶簇","pixel":Vector2(342,308),"biome":1,"lore":"晶壁封着旧斥候留下的干燥火绒与兽骨。"},
	{"id":"brk_frost_2","kind":"frost","title":"东坡寒晶簇","pixel":Vector2(779,298),"biome":2,"lore":"寒潮前锋凝成的冰簇，劈碎后露出守夜余烬。"},
	{"id":"brk_frost_3","kind":"frost","title":"雪道寒晶墙","pixel":Vector2(1044,143),"biome":3,"lore":"极北雪道上封路的蓝晶，内藏前人遗落的军骨。"},
	{"id":"brk_frost_4","kind":"frost","title":"驿道寒晶簇","pixel":Vector2(600,560),"biome":1,"lore":"寒晶从风口驿道的地缝蔓出，劈碎后能取回冻住的耐烧余烬。"},
	{"id":"brk_crate_1","kind":"crate","title":"藤缠旧补给箱","pixel":Vector2(874,744),"biome":1,"lore":"当年运河商队弃置的橡木箱，劈开枯藤仍能取出军备。"},
	{"id":"brk_crate_2","kind":"crate","title":"林径藤缠货箱","pixel":Vector2(462,173),"biome":1,"lore":"老圆塔斥候藏在树根下的应急箱，剑锋一斩即开。"},
	# 4 Jump/Climb Reef & Ruin Platforms (Space/C jump to top -> claim chest!)
	{"id":"plt_reef_1","kind":"platform","title":"南岸礁石跳台","pixel":Vector2(315,870),"biome":0,"lore":"潮落露出的层叠河礁，登顶可望见废渡口搁浅的补给船。"},
	{"id":"plt_reef_2","kind":"platform","title":"中滩古礁高台","pixel":Vector2(631,585),"biome":1,"lore":"河湾石柱构成的天然跳台，顶上搁着前人留下的补给匣。"},
	{"id":"plt_reef_3","kind":"platform","title":"北坡断壁高台","pixel":Vector2(1174,351),"biome":2,"lore":"高桥北侧崩塌的守望石台，跃上顶层可俯瞰整条运河。"},
	{"id":"plt_reef_4","kind":"platform","title":"东湾沉船跳台","pixel":Vector2(1123,656),"biome":2,"lore":"护城河外湾的礁岩高台，顶匣里封存着成捆骨材与余烬。"},
	# 3 High-Detail Ghost Companion Shrines (granting Ghost combat upgrades!)
	{"id":"shrine_chime_pavilion","kind":"ghost_shrine","upgrade":"twin_bolts","title":"灵火风铃亭","pixel":Vector2(397,372),"biome":1,"lore":"六角木亭下垂着三枚旧守夜青铜风铃；鸣响风铃可令烛影小灵习得【双星灵火】（双发灵火、攻速 +20%）。"},
	{"id":"shrine_frost_altar","kind":"ghost_shrine","upgrade":"frost_splash","title":"霜焰灵火坛","pixel":Vector2(920,614),"biome":2,"lore":"四柱刻符的古石灵坛；唤醒坛心霜环可令烛影小灵习得【霜焰爆裂】（命中范围溅射 + 30% 减速）。"},
	{"id":"shrine_north_star","kind":"ghost_shrine","upgrade":"soul_siphon","title":"极北星灵龛","pixel":Vector2(890,264),"biome":3,"lore":"黑曜双月柱托起的极北星棱；点亮星龛可令烛影小灵习得【魂火护主】（灵火 +45%，每杀 4 敌回血回油）。"}
]

var npcs: Array[Dictionary] = []
var creatures: Array[Dictionary] = []
var actions: Array[Dictionary] = []
var _glb_cache: Dictionary = {}
var _clock := 0.0
var _markers_dirty := true
var outpost_clue_available := false:
	set(value):
		if value != outpost_clue_available:
			outpost_clue_available = value
			_markers_dirty = true

var _mat_gold: StandardMaterial3D
var _mat_jade: StandardMaterial3D
var _mat_pink: StandardMaterial3D
var _mat_cyan: StandardMaterial3D
var _mat_stone: StandardMaterial3D

func _ready() -> void:
	name = "ValleyLivingWorld"
	_init_materials()
	for spec in NPC_SPECS:
		_build_npc(spec)
	for spec in CREATURE_SPECS:
		_build_creature(spec)
	for spec in ACTION_SPECS:
		_build_action(spec)
	_markers_dirty = true

func _init_materials() -> void:
	_mat_gold = _emit_mat(Color("#f7d06b"), Color("#ffb83d"), 1.8)
	_mat_jade = _emit_mat(Color("#a2be97"), Color("#7caf8a"), 0.56)
	_mat_pink = _emit_mat(Color("#cf9b93"), Color("#d39c91"), 0.58)
	_mat_cyan = _emit_mat(Color("#87b9bd"), Color("#66a5ad"), 0.70)
	_mat_stone = StandardMaterial3D.new()
	_mat_stone.albedo_color = Color("#6e7672")
	_mat_stone.roughness = 0.88
	_mat_stone.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

func _emit_mat(col: Color, em: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = em
	m.emission_energy_multiplier = energy
	return m

func _load_glb(filename: String) -> PackedScene:
	if _glb_cache.has(filename):
		return _glb_cache[filename]
	var path := LIVING_DIR + filename
	var packed: PackedScene = null
	if ResourceLoader.exists(path):
		packed = load(path) as PackedScene
	_glb_cache[filename] = packed
	return packed

func _spawn_glb(filename: String, scale_v := Vector3.ONE) -> Node3D:
	var packed := _load_glb(filename)
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst != null:
		inst.scale = scale_v
	return inst

func _safe_point(pixel: Vector2, min_road: float, min_camp := 7.5) -> Vector2:
	var origin := Layout.pixels_to_world(pixel)
	if _is_valid_spot(origin, min_road, min_camp):
		return origin
	for ring in range(1, 14):
		var rad := float(ring) * 1.9
		for k in 12:
			var cand := origin + Vector2.from_angle(TAU * float(k) / 12.0) * rad
			if _is_valid_spot(cand, min_road, min_camp):
				return cand
	return origin

func _safe_world_point(origin: Vector2, min_road: float, min_camp := 6.5) -> Vector2:
	if _is_valid_spot(origin, min_road, min_camp):
		return origin
	for ring in range(1, 14):
		var rad := float(ring) * 1.8
		for k in 12:
			var cand := origin + Vector2.from_angle(TAU * float(k) / 12.0) * rad
			if _is_valid_spot(cand, min_road, min_camp):
				return cand
	return origin

func _is_valid_spot(xz: Vector2, min_road: float, min_camp: float) -> bool:
	var half := Layout.MAP_SIZE * Layout.METERS_PER_PIXEL * 0.5 - Vector2(6.0, 6.0)
	if absf(xz.x) > half.x or absf(xz.y) > half.y:
		return false
	if Roads.verge_distance(xz) < min_road:
		return false
	var h := Relief.height_at(xz)
	if h < Relief.water_height_at(xz) + 0.35:
		return false
	for camp in Sites.CAMPS:
		if xz.distance_to(Layout.pixels_to_world(camp.fire)) < min_camp:
			return false
		for site in camp.sites:
			if xz.distance_to(Layout.pixels_to_world(site[1])) < 3.4:
				return false
	return true

func _make_badge(text: String, col: Color, y_off: float) -> Label3D:
	var lbl := Label3D.new()
	lbl.font = LABEL_FONT
	lbl.text = text.split("\n")[0]
	lbl.font_size = 24
	lbl.pixel_size = 0.0075
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.visibility_range_end = 9.0
	lbl.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	lbl.modulate = col
	lbl.outline_modulate = Color("#131c1a")
	lbl.outline_size = 8
	lbl.position.y = y_off + 0.35
	return lbl

func _make_ring(radius: float, mat: Material, y_off := 0.10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = maxf(0.15, radius - 0.042)
	tm.outer_radius = radius
	tm.rings = 20
	tm.ring_segments = 8
	mi.mesh = tm
	mi.set_meta("field_radius", radius)
	mi.material_override = mat
	mi.position.y = y_off
	return mi

# Project both edges of the narrow marker onto the same height field as the terrain.
func _seat_ring(ring: MeshInstance3D, xz: Vector2) -> void:
	var radius := float(ring.get_meta("field_radius"))
	var base_y := Relief.height_at(xz)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(49):
		var radial := Vector2.from_angle(-TAU * i / 48.0)
		for r in [radius, radius - 0.045]:
			var offset: Vector2 = radial * r
			mesh.set_normal(Vector3.UP)
			mesh.add_vertex(Vector3(offset.x, Relief.height_at(xz + offset) - base_y, offset.y))
	ring.mesh = mesh.commit()
	ring.position.y = 0.06
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------------------------------------------------------------------------
# 1) 5 Friendly Quest-Giving NPCs
# ---------------------------------------------------------------------------
func _build_npc(spec: Dictionary) -> void:
	var xz := _safe_point(spec.pixel, 2.0, 8.0)
	var y := Relief.height_at(xz)
	var root := Node3D.new()
	root.name = "NPC_" + str(spec.id)
	root.position = Vector3(xz.x, y, xz.y)
	add_child(root)

	var model := CharacterArt.villager(spec.id)
	root.add_child(model)
	# The traveller itself receives the rim when talking is available.
	var npc_outline := Mark.mark_prop(model, model)

	# The traveller can turn to greet the player while the wayside camp stays put.
	var ring := _make_ring(1.22, _mat_pink)
	root.add_child(ring)
	_seat_ring(ring, xz)

	var lantern := preload("res://assets/maps/valley/giants/watertown_lantern.glb").instantiate() as Node3D
	var lamp_offset := Vector2(1.08, -0.45)
	lantern.position = Vector3(lamp_offset.x, Relief.height_at(xz + lamp_offset) - y - 0.04, lamp_offset.y)
	root.add_child(lantern)
	Fire.fixture_light(lantern.get_node("LanternGlow"), Vector3.ZERO, Color("#ffca87"), 5.6, 2.05)
	var luggage := _spawn_glb("vine_supply_crate.glb", Vector3.ONE * 0.44)
	if luggage:
		var offset := Vector2(-0.95, -0.52)
		luggage.position = Vector3(offset.x, Relief.height_at(xz + offset) - y, offset.y)
		luggage.rotation.y = 0.42
		root.add_child(luggage)
	var body := StaticBody3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.26
	capsule.height = 1.90
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = 0.95
	body.add_child(collision)
	root.add_child(body)

	var badge := _make_badge("★ " + str(spec.title) + "\n【E 交谈接委托】", Color("#ffc8df"), 2.95)
	root.add_child(badge)

	# Build spatial quest sub-nodes
	var sub_nodes: Array[Dictionary] = []
	var qkind := str(spec.quest)
	var base_off: Vector2 = spec.target_off
	if qkind == "bell":
		# Place directly in ankle-deep shallow river water (do NOT push onto dry bank via _safe_world_point).
		var bx := xz + base_off
		var by := Relief.height_at(bx)
		var water_y := Water.surface_at(bx)
		var bn := Node3D.new()
		bn.position = Vector3(bx.x, by, bx.y)
		add_child(bn)
		# High-detail ancient sunken bronze bell tilted half-submerged in river water
		var mat_bronze := StandardMaterial3D.new()
		mat_bronze.albedo_color = Color("#8f6f3b")
		mat_bronze.metallic = 0.72
		mat_bronze.roughness = 0.42
		var mat_verdigris := StandardMaterial3D.new()
		mat_verdigris.albedo_color = Color("#467568")
		mat_verdigris.metallic = 0.35
		mat_verdigris.roughness = 0.68
		var mat_dark_bronze := StandardMaterial3D.new()
		mat_dark_bronze.albedo_color = Color("#4b3a22")
		mat_dark_bronze.metallic = 0.65
		mat_dark_bronze.roughness = 0.55
		var bell_pivot := Node3D.new()
		bell_pivot.position = Vector3(0.0, 0.24, 0.0)
		bell_pivot.rotation = Vector3(0.32, 0.55, -0.22)
		bn.add_child(bell_pivot)
		# Upper waist
		var waist := MeshInstance3D.new()
		var waist_m := CylinderMesh.new()
		waist_m.top_radius = 0.16; waist_m.bottom_radius = 0.27; waist_m.height = 0.36; waist_m.radial_segments = 16
		waist.mesh = waist_m; waist.material_override = mat_bronze; waist.position.y = 0.24
		bell_pivot.add_child(waist)
		# Flared lower skirt
		var skirt := MeshInstance3D.new()
		var skirt_m := CylinderMesh.new()
		skirt_m.top_radius = 0.27; skirt_m.bottom_radius = 0.40; skirt_m.height = 0.24; skirt_m.radial_segments = 16
		skirt.mesh = skirt_m; skirt.material_override = mat_bronze; skirt.position.y = -0.04
		bell_pivot.add_child(skirt)
		# Thickened sound bow lip + decorative relief rings
		for ring_cfg in [[0.40, 0.036, -0.15, mat_verdigris], [0.29, 0.022, 0.07, mat_dark_bronze], [0.22, 0.020, 0.28, mat_verdigris]]:
			var r_mesh := MeshInstance3D.new()
			var tor := TorusMesh.new()
			tor.outer_radius = float(ring_cfg[0]) + float(ring_cfg[1])
			tor.inner_radius = float(ring_cfg[0]) - float(ring_cfg[1])
			tor.rings = 16; tor.ring_segments = 8
			r_mesh.mesh = tor; r_mesh.material_override = ring_cfg[3]
			r_mesh.position.y = float(ring_cfg[2])
			bell_pivot.add_child(r_mesh)
		# Bell crown & twin hanging loops
		var cap := MeshInstance3D.new()
		var cap_m := SphereMesh.new()
		cap_m.radius = 0.17; cap_m.height = 0.14; cap_m.radial_segments = 12; cap_m.rings = 6
		cap.mesh = cap_m; cap.material_override = mat_dark_bronze; cap.position.y = 0.43
		bell_pivot.add_child(cap)
		for l_ang in [0.0, PI * 0.5]:
			var loop := MeshInstance3D.new()
			var loop_m := TorusMesh.new()
			loop_m.outer_radius = 0.11; loop_m.inner_radius = 0.065; loop_m.rings = 12; loop_m.ring_segments = 6
			loop.mesh = loop_m; loop.material_override = mat_bronze
			loop.rotation = Vector3(PI * 0.5, l_ang, 0.0); loop.position.y = 0.52
			bell_pivot.add_child(loop)
		# Inner bronze clapper peeking out
		var clapper := MeshInstance3D.new()
		var clap_m := SphereMesh.new()
		clap_m.radius = 0.085; clap_m.height = 0.17
		clapper.mesh = clap_m; clapper.material_override = mat_dark_bronze
		clapper.position = Vector3(0.06, -0.18, 0.04)
		bell_pivot.add_child(clapper)
		# Concentric shallow-water ripple rings on river surface
		var ripple_y := (water_y - by + 0.025) if is_finite(water_y) else 0.14
		var mat_ripple := StandardMaterial3D.new()
		mat_ripple.albedo_color = Color("#b8e6f088")
		mat_ripple.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat_ripple.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for rr in [0.56, 0.88]:
			var rip := MeshInstance3D.new()
			var rip_m := TorusMesh.new()
			rip_m.outer_radius = rr + 0.025; rip_m.inner_radius = rr - 0.025; rip_m.rings = 24; rip_m.ring_segments = 6
			rip.mesh = rip_m; rip.material_override = mat_ripple
			rip.position.y = ripple_y
			bn.add_child(rip)
		# Soft warm bronze shimmer light so player spots it clearly in the river
		var bell_glow := OmniLight3D.new()
		bell_glow.light_color = Color("#ffd98a")
		bell_glow.light_energy = 1.15
		bell_glow.omni_range = 4.2
		bell_glow.position = Vector3(0.0, 0.65, 0.0)
		bn.add_child(bell_glow)
		var outline := Mark.mark_prop(bn, bell_pivot)
		bn.add_child(_make_badge("沉水铜钟\n【靠近按 E 捞取】", Color("#ffe48c"), 1.35))
		bn.hide()
		sub_nodes.append({"node": bn, "outline": outline, "xz": bx, "done": false})
	elif qkind == "hearth":
		var hx := _safe_world_point(xz + base_off, 1.4, 5.0)
		var hy := Relief.height_at(hx)
		var hn := Node3D.new()
		hn.position = Vector3(hx.x, hy, hx.y)
		add_child(hn)
		# Hand-crafted rustic stone hearth & soup stove (冷石灶)
		var mat_slate := StandardMaterial3D.new()
		mat_slate.albedo_color = Color("#5b5e5a")
		mat_slate.roughness = 0.94
		var mat_stone_warm := StandardMaterial3D.new()
		mat_stone_warm.albedo_color = Color("#7c7465")
		mat_stone_warm.roughness = 0.92
		var mat_ash := StandardMaterial3D.new()
		mat_ash.albedo_color = Color("#24211f")
		mat_ash.roughness = 0.98
		var mat_iron := StandardMaterial3D.new()
		mat_iron.albedo_color = Color("#2b2e33")
		mat_iron.roughness = 0.58
		mat_iron.metallic = 0.52
		var mat_wood := StandardMaterial3D.new()
		mat_wood.albedo_color = Color("#5c3d28")
		mat_wood.roughness = 0.90
		# 1. Octagonal flagstone plinth
		var plinth := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.80
		pm.bottom_radius = 0.88
		pm.height = 0.12
		pm.radial_segments = 8
		plinth.mesh = pm
		plinth.material_override = mat_slate
		plinth.position.y = 0.06
		hn.add_child(plinth)
		# 2. Recessed charred ash bed
		var ash := MeshInstance3D.new()
		var am := CylinderMesh.new()
		am.top_radius = 0.52
		am.bottom_radius = 0.56
		am.height = 0.10
		am.radial_segments = 10
		ash.mesh = am
		ash.material_override = mat_ash
		ash.position.y = 0.14
		hn.add_child(ash)
		# 3. Two staggered tiers of fieldstone blocks (with front firebox opening at +Z)
		for tier in 2:
			var count := 9
			var y_c := 0.24 + float(tier) * 0.21
			var ring_r := 0.58 - float(tier) * 0.03
			for si in count:
				var ang := TAU * float(si) / float(count) + float(tier) * 0.34
				if tier == 0 and absf(sin(ang) - 1.0) < 0.16 and cos(ang) > -0.45 and cos(ang) < 0.45:
					continue # Leave front draft/firebox opening
				var blk := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.36 + float((si + tier) % 3) * 0.03, 0.20 + float(si % 2) * 0.03, 0.22)
				blk.mesh = bm
				blk.material_override = mat_stone_warm if (si + tier) % 2 == 0 else mat_slate
				blk.position = Vector3(cos(ang) * ring_r, y_c, sin(ang) * ring_r)
				blk.rotation = Vector3(0.04 * float((si % 3) - 1), -ang + PI * 0.5, 0.03 * float((tier % 2) * 2 - 1))
				hn.add_child(blk)
		# 4. Short stone back chimney flue (-Z)
		var flue := MeshInstance3D.new()
		var flm := BoxMesh.new()
		flm.size = Vector3(0.36, 0.72, 0.28)
		flue.mesh = flm
		flue.material_override = mat_slate
		flue.position = Vector3(0.0, 0.48, -0.58)
		hn.add_child(flue)
		var cap := MeshInstance3D.new()
		var capm := BoxMesh.new()
		capm.size = Vector3(0.46, 0.08, 0.36)
		cap.mesh = capm
		cap.material_override = mat_stone_warm
		cap.position = Vector3(0.0, 0.86, -0.58)
		hn.add_child(cap)
		# 5. Crossed firewood logs inside firebox
		for li in 3:
			var log_m := MeshInstance3D.new()
			var lm := CylinderMesh.new()
			lm.top_radius = 0.048
			lm.bottom_radius = 0.056
			lm.height = 0.56
			lm.radial_segments = 7
			log_m.mesh = lm
			log_m.material_override = mat_wood
			var la := float(li) * 1.05 + 0.3
			log_m.position = Vector3(cos(la) * 0.06, 0.23 + float(li) * 0.03, sin(la) * 0.06)
			log_m.rotation = Vector3(PI * 0.5 - 0.16, la, 0.0)
			hn.add_child(log_m)
		# 6. Wrought-iron tripod & hanging cast-iron soup kettle
		for leg_i in 3:
			var la2 := TAU * float(leg_i) / 3.0 + 0.5
			var leg := MeshInstance3D.new()
			var legm := CylinderMesh.new()
			legm.top_radius = 0.022
			legm.bottom_radius = 0.028
			legm.height = 0.56
			legm.radial_segments = 6
			leg.mesh = legm
			leg.material_override = mat_iron
			leg.position = Vector3(cos(la2) * 0.36, 0.52, sin(la2) * 0.36)
			leg.rotation = Vector3(sin(la2) * 0.22, 0.0, -cos(la2) * 0.22)
			hn.add_child(leg)
		var pot := MeshInstance3D.new()
		var potm := SphereMesh.new()
		potm.radius = 0.27
		potm.height = 0.38
		potm.radial_segments = 12
		potm.rings = 6
		pot.mesh = potm
		pot.material_override = mat_iron
		pot.position = Vector3(0.0, 0.66, 0.0)
		hn.add_child(pot)
		var pot_rim := MeshInstance3D.new()
		var rimm := CylinderMesh.new()
		rimm.top_radius = 0.24
		rimm.bottom_radius = 0.21
		rimm.height = 0.07
		rimm.radial_segments = 12
		pot_rim.mesh = rimm
		pot_rim.material_override = mat_iron
		pot_rim.position = Vector3(0.0, 0.82, 0.0)
		hn.add_child(pot_rim)
		var ladle := MeshInstance3D.new()
		var ladm := CylinderMesh.new()
		ladm.top_radius = 0.016
		ladm.bottom_radius = 0.018
		ladm.height = 0.44
		ladm.radial_segments = 6
		ladle.mesh = ladm
		ladle.material_override = mat_wood
		ladle.position = Vector3(0.14, 0.94, 0.08)
		ladle.rotation = Vector3(0.32, 0.0, -0.45)
		hn.add_child(ladle)
		# 7. Layered flame cluster + glowing coals + warm firelight (shown when lit)
		var flame := Node3D.new()
		flame.name = "HearthFlame"
		var mat_flame_outer := StandardMaterial3D.new()
		mat_flame_outer.albedo_color = Color("#ff6a26")
		mat_flame_outer.emission_enabled = true
		mat_flame_outer.emission = Color("#ff5b1a")
		mat_flame_outer.emission_energy_multiplier = 2.4
		mat_flame_outer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var mat_flame_core := StandardMaterial3D.new()
		mat_flame_core.albedo_color = Color("#ffe58a")
		mat_flame_core.emission_enabled = true
		mat_flame_core.emission = Color("#ffcf66")
		mat_flame_core.emission_energy_multiplier = 2.8
		mat_flame_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for fi in 4:
			var fa := TAU * float(fi) / 4.0 + 0.35
			var tongue := MeshInstance3D.new()
			var tm := CylinderMesh.new()
			tm.top_radius = 0.01
			tm.bottom_radius = 0.11 if fi == 0 else 0.085
			tm.height = 0.34 if fi == 0 else 0.25
			tm.radial_segments = 7
			tongue.mesh = tm
			tongue.material_override = mat_flame_core if fi == 0 else mat_flame_outer
			var fr := 0.0 if fi == 0 else 0.11
			tongue.position = Vector3(cos(fa) * fr, 0.36 + (0.04 if fi == 0 else 0.0), sin(fa) * fr)
			tongue.rotation = Vector3(sin(fa) * 0.18, 0.0, -cos(fa) * 0.18)
			flame.add_child(tongue)
		for ci in 5:
			var ca := TAU * float(ci) / 5.0
			var coal := MeshInstance3D.new()
			var cm2 := BoxMesh.new()
			cm2.size = Vector3(0.08, 0.05, 0.07)
			coal.mesh = cm2
			coal.material_override = mat_flame_outer
			coal.position = Vector3(cos(ca) * 0.18, 0.20, sin(ca) * 0.18)
			coal.rotation = Vector3(0.2, ca, 0.15)
			flame.add_child(coal)
		var f_light := OmniLight3D.new()
		f_light.light_color = Color("#ff9c42")
		f_light.light_energy = 1.65
		f_light.omni_range = 5.4
		f_light.shadow_enabled = false
		f_light.position = Vector3(0.0, 0.55, 0.0)
		flame.add_child(f_light)
		flame.hide()
		hn.add_child(flame)
		var outline := Mark.mark_prop(hn,hn)
		var h_badge := _make_badge("冷石灶\n【开提灯(F)贴近引火】", Color("#ffe48c"), 1.55)
		hn.add_child(h_badge)
		sub_nodes.append({"node": hn, "flame": flame, "outline": outline, "badge": h_badge, "xz": hx, "heat": 0.0, "done": false})
	elif qkind == "crystals":
		for k in 2:
			var ang := float(k) * 1.65 + 0.4
			var cx := _safe_world_point(xz + Vector2.from_angle(ang) * 4.2, 1.4, 5.0)
			var cy := Relief.height_at(cx)
			var cn := Node3D.new()
			cn.position = Vector3(cx.x, cy, cx.y)
			add_child(cn)
			var cm := _spawn_glb("frost_crystal_cluster.glb", Vector3(0.75, 0.75, 0.75))
			if cm != null:
				cn.add_child(cm)
			var outline := Mark.mark_prop(cn,cn)
			cn.add_child(_make_badge("封路寒晶\n【按 E 敲碎】", Color("#9beeff"), 1.65))
			sub_nodes.append({"node": cn, "outline": outline, "xz": cx, "hits": 0, "done": false})
	elif qkind == "pilings":
		var piling_offsets: Array[Vector2] = [Vector2(2.8, 0.4), Vector2(4.4, 1.4), Vector2(4.2, -0.8)]
		for k in 3:
			var px := xz + piling_offsets[k]
			var py := Relief.height_at(px)
			var pn := Node3D.new()
			pn.position = Vector3(px.x, py, px.y)
			add_child(pn)
			var post := MasonPiling.new()
			pn.add_child(post)
			post.build(k)
			var outline := Mark.mark_prop(pn,pn)
			var p_badge := _make_badge("松动石桩\n【按 E 敲紧】", Color("#ffe48c"), 1.65)
			pn.add_child(p_badge)
			sub_nodes.append({"node": pn, "post": post, "outline": outline, "badge": p_badge, "xz": px, "done": false})
	elif qkind == "mud_tags":
		for k in 3:
			var mx := _safe_world_point(xz + Vector2(4.0 + float(k) * 5.2, 2.5 - float(k % 2) * 4.0), 1.1, 5.0)
			var my := Relief.height_at(mx)
			var mn := Node3D.new()
			mn.position = Vector3(mx.x, my, mx.y)
			add_child(mn)
			var token := preload("res://scenes/valley/WatchToken.tscn").instantiate() as Node3D
			token.rotation.y = [-0.55, 0.38, -0.12][k]
			mn.add_child(token)
			var outline := Mark.mark_prop(token.get_node("StampedToken"), mn)
			mn.add_child(_make_badge("守夜铜牌\n【开灯靠近寻回】", Color("#e5ca94"), 1.15))
			mn.hide()
			sub_nodes.append({"node": mn, "outline": outline, "xz": mx, "done": false})

	npcs.append({
		"id": spec.id,
		"title": spec.title,
		"biome": spec.biome,
		"quest": qkind,
		"intro": spec.intro,
		"hint": spec.hint,
		"done_text": spec.done_text,
		"locked_line": spec.get("locked_line", spec.intro),
		"bone": spec.bone,
		"embers": spec.embers,
		"xp": spec.xp,
		"xz": xz,
		"node": root,
		"model": model,
		"outline": npc_outline,
		"ring": ring,
		"badge": badge,
		"state": "idle", # idle -> active -> done
		"subs": sub_nodes
	})

# ---------------------------------------------------------------------------
# 2) 10 Living Non-Hostile Creatures
# ---------------------------------------------------------------------------
func _build_creature(spec: Dictionary) -> void:
	var xz := _safe_point(spec.pixel, 1.9, 7.5)
	var y := Relief.height_at(xz)
	var kind := str(spec.kind)
	var root := Node3D.new()
	root.name = "Creature_" + str(spec.id)
	root.position = Vector3(xz.x, y, xz.y)
	add_child(root)

	var glb_name := "watch_raven.glb" if kind == "raven" else ("valley_stag.glb" if kind == "stag" else "lantern_wisp.glb")
	var sc := Vector3(1.15, 1.15, 1.15) if kind == "raven" else (Vector3(1.08, 1.08, 1.08) if kind == "stag" else Vector3(1.25, 1.25, 1.25))
	var model := _spawn_glb(glb_name, sc)
	if model != null:
		root.add_child(model)
	else:
		var fallback := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.45
		fallback.mesh = sm
		fallback.position.y = 0.7
		root.add_child(fallback)
		model = fallback
	var outline := Mark.mark_prop(model, model)

	# Tier-C compact subtle ring (does not visually compete with Tier-S/A Camps or Tier-B NPCs/Giants)
	var ring := _make_ring(0.86, _mat_jade, 0.09)
	root.add_child(ring)
	_seat_ring(ring, xz)

	var tip := "【举灯(F)或靠近 · 随鸦寻宝】" if kind == "raven" else ("【熄灭提灯 · 松开 Shift 慢步靠近】" if kind == "stag" else "【开提灯(F)引导灯蛾点亮暗灯龛】")
	var badge := _make_badge(str(spec.title) + "\n" + tip, Color("#b6f5be"), 3.30 if kind == "stag" else 2.20)
	root.add_child(badge)

	var rec := {
		"id": spec.id,
		"kind": kind,
		"title": spec.title,
		"biome": spec.biome,
		"spawn_xz": xz,
		"home_xz": xz,
		"xz": xz,
		"node": root,
		"model": model,
		"outline": outline,
		"ring": ring,
		"badge": badge,
		"fade_materials": [],
		"state": "idle", # raven: idle->flying->landed->done | stag: idle->spooked or calming->fading->done | wisp: idle->following->done
		"timer": 0.0,
		"target_xz": xz,
		"extra_node": null,
		"shrine_light": null,
		"shrine_badge": null,
		"done": false
	}

	if kind == "raven":
		rec.wing_left = model.get_node_or_null("WingLeft")
		rec.wing_right = model.get_node_or_null("WingRight")
		_pose_raven(rec, 0.0)
		var dest := _safe_world_point(xz + (spec.flight_off as Vector2), 1.4, 5.0)
		rec.target_xz = dest
		var stash := Node3D.new()
		stash.position = Vector3(dest.x, Relief.height_at(dest), dest.y)
		add_child(stash)
		var chest := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 0.36, 0.42)
		chest.mesh = bm
		chest.material_override = _mat_gold
		chest.position.y = 0.24
		stash.add_child(chest)
		rec.extra_outline = Mark.mark_prop(stash,stash)
		stash.add_child(_make_badge("渡鸦指路暗匣\n【靠近按 E 拾取】", Color("#ffe48c"), 1.30))
		stash.hide()
		rec.extra_node = stash
	elif kind == "stag":
		rec.roam_half = spec.get("roam_half", Vector2.ZERO)
		rec.head = model.get_node_or_null("Head")
		rec.forehead = model.find_child("Forehead", true, false)
		rec.legs = [
			model.get_node_or_null("LegFrontLeft"),
			model.get_node_or_null("LegFrontRight"),
			model.get_node_or_null("LegHindLeft"),
			model.get_node_or_null("LegHindRight"),
		]
		_pose_stag(rec, 0.0)
	elif kind == "wisp":
		var sx := _safe_world_point(xz + (spec.shrine_off as Vector2), 1.6, 5.5)
		rec.target_xz = sx
		var shrine := Node3D.new()
		shrine.position = Vector3(sx.x, Relief.height_at(sx), sx.y)
		add_child(shrine)
		var ink_mat := StandardMaterial3D.new()
		ink_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink_mat.cull_mode = BaseMaterial3D.CULL_FRONT
		ink_mat.albedo_color = Color("#1e1813")
		var roof_mat := StandardMaterial3D.new()
		roof_mat.albedo_color = Color("#4c5754")
		roof_mat.roughness = 0.85
		roof_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		var bronze_mat := StandardMaterial3D.new()
		bronze_mat.albedo_color = Color("#6a5136")
		bronze_mat.metallic = 0.45
		bronze_mat.roughness = 0.48
		# 1. Two-tier octagonal stone plinth base
		var base1 := MeshInstance3D.new()
		var b1_m := CylinderMesh.new()
		b1_m.top_radius = 0.64
		b1_m.bottom_radius = 0.72
		b1_m.height = 0.22
		b1_m.radial_segments = 8
		base1.mesh = b1_m
		base1.material_override = _mat_stone
		base1.position.y = 0.11
		shrine.add_child(base1)
		var base2 := MeshInstance3D.new()
		var b2_m := CylinderMesh.new()
		b2_m.top_radius = 0.48
		b2_m.bottom_radius = 0.54
		b2_m.height = 0.18
		b2_m.radial_segments = 8
		base2.mesh = b2_m
		base2.material_override = roof_mat
		base2.position.y = 0.31
		shrine.add_child(base2)
		# 2. Tapered stone pedestal shaft + broad mid tray
		var shaft := MeshInstance3D.new()
		var sh_m := CylinderMesh.new()
		sh_m.top_radius = 0.22
		sh_m.bottom_radius = 0.30
		sh_m.height = 0.86
		sh_m.radial_segments = 8
		shaft.mesh = sh_m
		shaft.material_override = _mat_stone
		shaft.position.y = 0.82
		shrine.add_child(shaft)
		var tray := MeshInstance3D.new()
		var tr_m := CylinderMesh.new()
		tr_m.top_radius = 0.56
		tr_m.bottom_radius = 0.36
		tr_m.height = 0.18
		tr_m.radial_segments = 8
		tray.mesh = tr_m
		tray.material_override = roof_mat
		tray.position.y = 1.32
		shrine.add_child(tray)
		# 3. Hollow 4-pillar lantern chamber (火袋) + bronze bowl + unlit hint core
		var col_m := CylinderMesh.new()
		col_m.top_radius = 0.055
		col_m.bottom_radius = 0.062
		col_m.height = 0.56
		col_m.radial_segments = 6
		for c_i in 4:
			var ang := float(c_i) * (PI * 0.5) + PI * 0.25
			var col := MeshInstance3D.new()
			col.mesh = col_m
			col.material_override = _mat_stone
			col.position = Vector3(cos(ang) * 0.34, 1.69, sin(ang) * 0.34)
			shrine.add_child(col)
		var bowl := MeshInstance3D.new()
		var bw_m := CylinderMesh.new()
		bw_m.top_radius = 0.22
		bw_m.bottom_radius = 0.14
		bw_m.height = 0.12
		bw_m.radial_segments = 10
		bowl.mesh = bw_m
		bowl.material_override = bronze_mat
		bowl.position.y = 1.47
		shrine.add_child(bowl)
		var unlit_core := MeshInstance3D.new()
		var uc_m := SphereMesh.new()
		uc_m.radius = 0.11
		uc_m.height = 0.22
		unlit_core.mesh = uc_m
		unlit_core.material_override = _emit_mat(Color("#c4e8ff"), Color("#7ad8ff"), 1.35)
		unlit_core.position.y = 1.62
		shrine.add_child(unlit_core)
		# 4. Flared overhanging stone eave roof (笠盖) + finial orb (宝珠) + ink shell
		var roof := MeshInstance3D.new()
		var rf_m := CylinderMesh.new()
		rf_m.top_radius = 0.22
		rf_m.bottom_radius = 0.78
		rf_m.height = 0.38
		rf_m.radial_segments = 8
		roof.mesh = rf_m
		roof.material_override = roof_mat
		roof.position.y = 2.15
		shrine.add_child(roof)
		var roof_ink := MeshInstance3D.new()
		roof_ink.mesh = rf_m
		roof_ink.material_override = ink_mat
		roof_ink.scale = Vector3(1.06, 1.08, 1.06)
		roof.add_child(roof_ink)
		var finial := MeshInstance3D.new()
		var fn_m := SphereMesh.new()
		fn_m.radius = 0.13
		fn_m.height = 0.28
		finial.mesh = fn_m
		finial.material_override = bronze_mat
		finial.position.y = 2.44
		shrine.add_child(finial)
		var sl := Fire.fixture_light(shrine, Vector3.UP * 1.66, Color("#ffcf6e"), 6.2, 2.4)
		Fire.attach_flame(sl, Vector3.DOWN * .10, Vector2(.56,.68), Fire.flame_material())
		sl.hide()
		var sb := _make_badge("◆ 暗灯龛\n【带灯蛾靠近点亮】", Color("#ffe48c"), 2.95)
		sb.visibility_range_end = 26.0
		shrine.add_child(sb)
		rec.extra_outline = Mark.mark_prop(shrine,shrine)
		rec.extra_node = shrine
		rec.shrine_light = sl
		rec.shrine_badge = sb

	creatures.append(rec)

# ---------------------------------------------------------------------------
# 3) 10 Action Breakables & Parkour Reef Platforms
# ---------------------------------------------------------------------------
func _build_action(spec: Dictionary) -> void:
	var kind := str(spec.kind)
	var xz := _safe_point(spec.pixel, 2.3 if kind == "platform" else 1.85, 7.5)
	var y := Relief.height_at(xz)
	var root := Node3D.new()
	root.name = "Action_" + str(spec.id)
	root.position = Vector3(xz.x, y, xz.y)
	add_child(root)

	if kind == "ghost_shrine":
		_build_ghost_shrine(spec, root, xz)
		return
	if kind == "platform":
		var mdl := _spawn_glb("river_reef_platform.glb", Vector3.ONE * 1.15)
		var chest_node: Node3D
		if mdl:
			root.add_child(mdl)
			chest_node = mdl.get_node("ReefCache")
		else:
			var body := StaticBody3D.new()
			root.add_child(body)
			for step in [Vector3(-1.90, 0.74, 0.0), Vector3(0, 1.44, -0.15), Vector3(1.98, 2.14, 0)]:
				var size := Vector3(2.12, step.y, 1.92)
				var collision := CollisionShape3D.new()
				var shape := BoxShape3D.new()
				shape.size = size
				collision.shape = shape
				collision.position = Vector3(step.x, step.y * 0.5, step.z)
				body.add_child(collision)
				var slab := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = size
				slab.mesh = box
				slab.material_override = _mat_stone
				slab.position = collision.position
				body.add_child(slab)
			chest_node = Node3D.new()
			chest_node.position = Vector3(1.98, 2.14, 0)
			root.add_child(chest_node)
			var cache := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.76, 0.44, 0.50)
			cache.mesh = box
			cache.position.y = 0.22
			chest_node.add_child(cache)
		var outline := Mark.mark_prop(root, root)
		var badge := _make_badge(str(spec.title) + "\n【Space 跳上顶台取匣】", Color("#a2ecff"), 1.45)
		chest_node.add_child(badge)
		var top_world := chest_node.global_position
		actions.append({
			"id": spec.id,
			"kind": "platform",
			"title": spec.title,
			"biome": spec.biome,
			"lore": spec.lore,
			"xz": Vector2(top_world.x, top_world.z),
			"top_pos": top_world,
			"node": root,
			"visual": chest_node,
			"outline": outline,
			"badge": badge,
			"hits": 0,
			"hits_need": 0,
			"done": false
		})
	else:
		var body := StaticBody3D.new()
		root.add_child(body)
		var col := CollisionShape3D.new()
		if kind == "crate":
			var box := BoxShape3D.new()
			box.size = Vector3(1.64, 1.12, 1.20)
			col.shape = box
			col.position.y = box.size.y * 0.5
		else:
			# Enclose the crystal bases and follow the taper to the highest tip.
			var hull := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for i in 10:
				var a := TAU * i / 10.0
				points.append(Vector3(cos(a) * 0.91, 0.02, sin(a) * 0.79))
				points.append(Vector3(cos(a) * 0.68, 0.85, sin(a) * 0.47))
			points.append(Vector3(0.21, 2.20, -0.14))
			hull.points = points
			col.shape = hull
		body.add_child(col)
		var glb_file := "frost_crystal_cluster.glb" if kind == "frost" else "vine_supply_crate.glb"
		var mdl := _spawn_glb(glb_file, Vector3(1.1, 1.1, 1.1))
		if mdl != null:
			body.add_child(mdl)
		else:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.1, 1.3, 1.1)
			mi.mesh = bm
			mi.material_override = _mat_cyan
			mi.position.y = 0.65
			body.add_child(mi)
		var outline := Mark.mark_prop(body,body)
		var badge := _make_badge(str(spec.title) + "\n【按 E 敲碎】", Color("#a2ecff"), 2.05)
		body.add_child(badge)
		actions.append({
			"id": spec.id,
			"kind": kind,
			"title": spec.title,
			"biome": spec.biome,
			"lore": spec.lore,
			"xz": xz,
			"top_pos": Vector3(xz.x, y + 0.8, xz.y),
			"node": root,
			"visual": body,
			"outline": outline,
			"col": col,
			"badge": badge,
			"hits": 0,
			"hits_need": 2,
			"done": false
		})

func _build_ghost_shrine(spec: Dictionary, root: Node3D, xz: Vector2) -> void:
	var uid := str(spec.upgrade)
	var body := StaticBody3D.new()
	body.visible = shrine_companion_ready
	body.collision_layer = 1 if shrine_companion_ready else 0
	root.add_child(body)
	var col := CollisionShape3D.new()
	var cshape := CylinderShape3D.new()
	cshape.radius = 1.15
	cshape.height = 1.6
	col.shape = cshape
	col.position.y = 0.8
	body.add_child(col)

	var mat_wood := StandardMaterial3D.new()
	mat_wood.albedo_color = Color("#5d3e2a")
	mat_wood.roughness = 0.88
	var mat_roof := StandardMaterial3D.new()
	mat_roof.albedo_color = Color("#2e3b42")
	mat_roof.roughness = 0.82
	var mat_obs := StandardMaterial3D.new()
	mat_obs.albedo_color = Color("#232730")
	mat_obs.roughness = 0.68
	mat_obs.metallic = 0.25
	var mat_bronze := StandardMaterial3D.new()
	mat_bronze.albedo_color = Color("#b88d4f")
	mat_bronze.roughness = 0.44
	mat_bronze.metallic = 0.65
	var mat_glow := StandardMaterial3D.new()
	var g_col := Color("#ffd97d") if uid == "twin_bolts" else (Color("#7ce8ff") if uid == "frost_splash" else Color("#ffbe66"))
	mat_glow.albedo_color = g_col
	mat_glow.emission_enabled = true
	mat_glow.emission = g_col
	mat_glow.emission_energy_multiplier = 2.4
	mat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var spin_node := Node3D.new()
	var spin_y := 1.85
	if uid == "twin_bolts":
		# 1. Hexagonal Wind-Chime Pavilion (灵火风铃亭)
		for ti in 2:
			var step_m := CylinderMesh.new()
			step_m.top_radius = 1.38 - float(ti) * 0.20
			step_m.bottom_radius = 1.48 - float(ti) * 0.20
			step_m.height = 0.16
			step_m.radial_segments = 6
			var sm := MeshInstance3D.new()
			sm.mesh = step_m; sm.material_override = _mat_stone
			sm.position.y = 0.08 + float(ti) * 0.16
			body.add_child(sm)
		for pi in 6:
			var pa := TAU * float(pi) / 6.0
			var post_m := CylinderMesh.new()
			post_m.top_radius = 0.068; post_m.bottom_radius = 0.082; post_m.height = 2.15; post_m.radial_segments = 8
			var post := MeshInstance3D.new()
			post.mesh = post_m; post.material_override = mat_wood
			post.position = Vector3(cos(pa) * 1.02, 1.38, sin(pa) * 1.02)
			body.add_child(post)
		var roof_m := CylinderMesh.new()
		roof_m.top_radius = 0.14; roof_m.bottom_radius = 1.65; roof_m.height = 0.85; roof_m.radial_segments = 6
		var roof := MeshInstance3D.new()
		roof.mesh = roof_m; roof.material_override = mat_roof
		roof.position.y = 2.82
		body.add_child(roof)
		var finial_m := SphereMesh.new()
		finial_m.radius = 0.14; finial_m.height = 0.34
		var finial := MeshInstance3D.new()
		finial.mesh = finial_m; finial.material_override = mat_bronze
		finial.position.y = 3.34
		body.add_child(finial)
		spin_y = 1.92
		spin_node.position = Vector3(0.0, spin_y, 0.0)
		body.add_child(spin_node)
		for ci in 3:
			var ca := TAU * float(ci) / 3.0
			var bell_m := CylinderMesh.new()
			bell_m.top_radius = 0.06; bell_m.bottom_radius = 0.13; bell_m.height = 0.28; bell_m.radial_segments = 10
			var bell := MeshInstance3D.new()
			bell.mesh = bell_m; bell.material_override = mat_bronze
			bell.position = Vector3(cos(ca) * 0.42, 0.0, sin(ca) * 0.42)
			spin_node.add_child(bell)
		var core_m := SphereMesh.new()
		core_m.radius = 0.18; core_m.height = 0.32
		var core := MeshInstance3D.new()
		core.mesh = core_m; core.material_override = mat_glow
		spin_node.add_child(core)
	elif uid == "frost_splash":
		# 2. Four-Pillar Carved Frost-Flame Altar (霜焰灵火坛)
		for ti in 2:
			var base_m := CylinderMesh.new()
			base_m.top_radius = 1.42 - float(ti) * 0.26
			base_m.bottom_radius = 1.54 - float(ti) * 0.26
			base_m.height = 0.20
			base_m.radial_segments = 8
			var bm := MeshInstance3D.new()
			bm.mesh = base_m; bm.material_override = _mat_stone
			bm.position.y = 0.10 + float(ti) * 0.20
			body.add_child(bm)
		for pi in 4:
			var pa := TAU * float(pi) / 4.0 + PI * 0.25
			var ob_m := BoxMesh.new()
			ob_m.size = Vector3(0.24, 1.55, 0.24)
			var ob := MeshInstance3D.new()
			ob.mesh = ob_m; ob.material_override = _mat_stone
			ob.position = Vector3(cos(pa) * 0.96, 1.05, sin(pa) * 0.96)
			body.add_child(ob)
			var cap_m := SphereMesh.new()
			cap_m.radius = 0.12; cap_m.height = 0.22
			var cap := MeshInstance3D.new()
			cap.mesh = cap_m; cap.material_override = mat_glow
			cap.position = Vector3(cos(pa) * 0.96, 1.92, sin(pa) * 0.96)
			body.add_child(cap)
		var bowl_m := CylinderMesh.new()
		bowl_m.top_radius = 0.54; bowl_m.bottom_radius = 0.32; bowl_m.height = 0.45; bowl_m.radial_segments = 12
		var bowl := MeshInstance3D.new()
		bowl.mesh = bowl_m; bowl.material_override = mat_bronze
		bowl.position.y = 0.62
		body.add_child(bowl)
		spin_y = 1.48
		spin_node.position = Vector3(0.0, spin_y, 0.0)
		body.add_child(spin_node)
		var ring_m := TorusMesh.new()
		ring_m.inner_radius = 0.36; ring_m.outer_radius = 0.46; ring_m.rings = 20
		var ring := MeshInstance3D.new()
		ring.mesh = ring_m; ring.material_override = mat_glow
		ring.rotation.x = 0.38
		spin_node.add_child(ring)
		var gem_m := BoxMesh.new()
		gem_m.size = Vector3(0.28, 0.28, 0.28)
		var gem := MeshInstance3D.new()
		gem.mesh = gem_m; gem.material_override = mat_glow
		gem.rotation = Vector3(0.7, 0.7, 0.7)
		spin_node.add_child(gem)
	else:
		# 3. Northern Obsidian Starlight Shrine (极北星灵龛)
		var base_m := CylinderMesh.new()
		base_m.top_radius = 1.32; base_m.bottom_radius = 1.46; base_m.height = 0.26; base_m.radial_segments = 8
		var bm := MeshInstance3D.new()
		bm.mesh = base_m; bm.material_override = mat_obs
		bm.position.y = 0.13
		body.add_child(bm)
		for side: float in [-1.0, 1.0]:
			var pil_m := BoxMesh.new()
			pil_m.size = Vector3(0.26, 2.35, 0.34)
			var pil := MeshInstance3D.new()
			pil.mesh = pil_m; pil.material_override = mat_obs
			pil.position = Vector3(side * 0.88, 1.35, 0.0)
			pil.rotation.z = side * 0.14
			body.add_child(pil)
			var censer_m := CylinderMesh.new()
			censer_m.top_radius = 0.18; censer_m.bottom_radius = 0.12; censer_m.height = 0.32
			var censer := MeshInstance3D.new()
			censer.mesh = censer_m; censer.material_override = mat_bronze
			censer.position = Vector3(side * 0.56, 0.42, 0.56)
			body.add_child(censer)
		var lintel_m := BoxMesh.new()
		lintel_m.size = Vector3(1.85, 0.22, 0.42)
		var lintel := MeshInstance3D.new()
		lintel.mesh = lintel_m; lintel.material_override = mat_bronze
		lintel.position = Vector3(0.0, 2.55, 0.0)
		body.add_child(lintel)
		spin_y = 1.52
		spin_node.position = Vector3(0.0, spin_y, 0.0)
		body.add_child(spin_node)
		var prism_m := CylinderMesh.new()
		prism_m.top_radius = 0.02; prism_m.bottom_radius = 0.26; prism_m.height = 0.52; prism_m.radial_segments = 6
		var p_top := MeshInstance3D.new()
		p_top.mesh = prism_m; p_top.material_override = mat_glow
		p_top.position.y = 0.26
		spin_node.add_child(p_top)
		var p_bot := MeshInstance3D.new()
		p_bot.mesh = prism_m; p_bot.material_override = mat_glow
		p_bot.rotation.x = PI
		p_bot.position.y = -0.26
		spin_node.add_child(p_bot)

	var s_light := OmniLight3D.new()
	s_light.light_color = g_col
	s_light.light_energy = 1.15
	s_light.omni_range = 6.0
	s_light.shadow_enabled = false
	s_light.position = Vector3(0.0, spin_y, 0.0)
	body.add_child(s_light)
	var outline := Mark.mark_prop(body, body)
	var badge := _make_badge("★ " + str(spec.title) + "\n【按 E 灵火共鸣 · 强化小灵】", Color("#ffe48c"), 2.95)
	body.add_child(badge)
	actions.append({
		"id": spec.id,
		"kind": "ghost_shrine",
		"upgrade": uid,
		"title": spec.title,
		"biome": spec.biome,
		"lore": spec.lore,
		"xz": xz,
		"node": root,
		"visual": body,
		"outline": outline,
		"badge": badge,
		"spin_node": spin_node,
		"spin_y": spin_y,
		"light": s_light,
		"hits": 0,
		"hits_need": 0,
		"done": false
	})

# ---------------------------------------------------------------------------
# Frame Simulation (NPC Quest Logic + Living Creature AI + Reef Top Touch)
# ---------------------------------------------------------------------------
func _spot_clear_3d(xz: Vector2, radius := 0.85, check_slope := true) -> bool:
	var half := Layout.MAP_SIZE * Layout.METERS_PER_PIXEL * 0.5 - Vector2(4.0, 4.0)
	if absf(xz.x) > half.x or absf(xz.y) > half.y:
		return false
	var y: float = Relief.height_at(xz)
	var water_h: float = Water.surface_at(xz)
	if water_h > -9000.0 and y < water_h + 0.16:
		return false
	if check_slope:
		for off: Vector2 in [Vector2(0.7, 0.0), Vector2(-0.7, 0.0), Vector2(0.0, 0.7), Vector2(0.0, -0.7)]:
			if absf(Relief.height_at(xz + off) - y) > 0.65:
				return false
	if get_world_3d() == null:
		return true
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q_up := PhysicsRayQueryParameters3D.create(Vector3(xz.x, y + 16.0, xz.y), Vector3(xz.x, y + 0.30, xz.y), 1)
	if not space.intersect_ray(q_up).is_empty():
		return false
	var shape := SphereShape3D.new()
	shape.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	for h: float in [0.85, 1.40]:
		q.transform = Transform3D(Basis.IDENTITY, Vector3(xz.x, y + h, xz.y))
		for hit in space.intersect_shape(q, 8):
			if hit.collider.name != &"RiverValleyGround":
				return false
	return true

func _point_unlocked_with_margin(xz: Vector2, trail, margin := 4.5) -> bool:
	if trail == null:
		return true
	if not trail.point_unlocked(xz):
		return false
	if margin <= 0.0:
		return true
	for off: Vector2 in [Vector2(margin, 0.0), Vector2(-margin, 0.0), Vector2(0.0, margin), Vector2(0.0, -margin)]:
		if not trail.point_unlocked(xz + off):
			return false
	return true

func _path_clear_3d(from_xz: Vector2, to_xz: Vector2, trail) -> bool:
	var dist := from_xz.distance_to(to_xz)
	var steps := clampi(ceili(dist / 1.05), 2, 16)
	for i in range(1, steps + 1):
		var pt := from_xz.lerp(to_xz, float(i) / float(steps))
		if trail != null and not trail.point_unlocked(pt):
			return false
		if not _spot_clear_3d(pt, 0.72, false):
			return false
	return true

func _stag_in_range(cr: Dictionary, point: Vector2) -> bool:
	var offset: Vector2 = point - cr.spawn_xz
	var extent: Vector2 = cr.roam_half
	if extent != Vector2.ZERO:
		return absf(offset.x) <= extent.x and absf(offset.y) <= extent.y
	return offset.length_squared() <= 26.0 * 26.0

func _pick_stag_flee_target(cr: Dictionary, cur_xz: Vector2, away: Vector2, trail) -> Vector2:
	var spawn_xz: Vector2 = cr.get("spawn_xz", cr.home_xz)
	var base_dir := away.normalized() if not away.is_zero_approx() else Vector2.RIGHT
	var base_ang := base_dir.angle()
	for dist: float in [10.0, 8.2, 6.5, 5.0]:
		for deg: float in [0.0, 25.0, -25.0, 50.0, -50.0, 75.0, -75.0, 105.0, -105.0, 135.0, -135.0, 165.0, -165.0, 180.0]:
			var ang := base_ang + deg_to_rad(deg)
			var cand := cur_xz + Vector2(cos(ang), sin(ang)) * dist
			if not _stag_in_range(cr, cand):
				continue
			if not _point_unlocked_with_margin(cand, trail, 4.5):
				continue
			if not _spot_clear_3d(cand, 0.95, true):
				continue
			if _path_clear_3d(cur_xz, cand, trail):
				return cand
	# Fallback: steer cleanly back toward spawn point if clear & unlocked.
	if cur_xz.distance_to(spawn_xz) > 2.5 and _point_unlocked_with_margin(spawn_xz, trail, 2.0) and _spot_clear_3d(spawn_xz, 0.85, true) and _path_clear_3d(cur_xz, spawn_xz, trail):
		return spawn_xz
	for dist: float in [4.0, 2.8]:
		for step in 12:
			var ang := base_ang + float(step) * (TAU / 12.0)
			var cand := cur_xz + Vector2(cos(ang), sin(ang)) * dist
			if not _stag_in_range(cr, cand):
				continue
			if (trail == null or trail.point_unlocked(cand)) and _spot_clear_3d(cand, 0.85, true) and _path_clear_3d(cur_xz, cand, trail):
				return cand
	return cur_xz

func _rescue_stag_if_needed(cr: Dictionary, trail) -> void:
	var cur_xz: Vector2 = cr.xz
	var spawn_xz: Vector2 = cr.get("spawn_xz", cr.home_xz)
	var spawn_open: bool = trail == null or trail.point_unlocked(spawn_xz)
	if not spawn_open:
		return
	var in_locked: bool = trail != null and not trail.point_unlocked(cur_xz)
	var clipped: bool = not _spot_clear_3d(cur_xz, 0.65, false)
	if not in_locked and not clipped:
		return
	var anchor := spawn_xz if in_locked else cur_xz
	var safe := spawn_xz
	if not _spot_clear_3d(safe, 0.85, true) or not _point_unlocked_with_margin(safe, trail, 3.0):
		for radius: float in [1.5, 3.0, 4.8, 6.8, 9.0]:
			var found := false
			for i in 12:
				var a := float(i) * (TAU / 12.0)
				var cand := anchor + Vector2(cos(a), sin(a)) * radius
				if _stag_in_range(cr, cand) and _point_unlocked_with_margin(cand, trail, 3.0) and _spot_clear_3d(cand, 0.90, true):
					safe = cand
					found = true
					break
			if found:
				break
	cr.xz = safe
	cr.home_xz = safe
	cr.target_xz = safe
	cr.state = "idle"
	(cr.node as Node3D).position = Vector3(safe.x, Relief.height_at(safe), safe.y)
	_seat_ring(cr.ring, safe)
	(cr.ring as Node3D).show()
	(cr.model as Node3D).position.y = 0.0
	_markers_dirty = true

func step(delta: float, player_pos: Vector3, lantern_on: bool, sprinting: bool, is_night: bool, campaign: Node, raw_player_pos := Vector3.INF) -> void:
	_clock += delta
	var p2 := Vector2(player_pos.x, player_pos.z)
	var real_p2 := p2 if raw_player_pos == Vector3.INF else Vector2(raw_player_pos.x, raw_player_pos.z)
	var trail = campaign.world.trail_guide if (campaign != null and is_instance_valid(campaign.world)) else null
	_advance_daytime_strikes(delta, campaign)

	# 1) Animate & advance NPC quests + Ghost Shrines
	for act in actions:
		if act.kind == "ghost_shrine":
			var orb: Node3D = act.get("spin_node")
			if is_instance_valid(orb):
				orb.rotation.y = _clock * (1.8 if act.done else 0.75)
				orb.position.y = float(act.get("spin_y", 1.85)) + sin(_clock * 2.6) * 0.08
	for npc in npcs:
		var m: Node3D = npc.model
		if npc.state == "returning":
			_step_npc_return(npc, campaign, delta, is_night)
			continue
		if npc.state == "rewarding":
			_step_npc_thanks(npc, campaign, delta, is_night)
			continue
		if is_instance_valid(m):
			var to_p := real_p2 - (npc.xz as Vector2)
			if to_p.length_squared() < 16.0 * 16.0 and to_p.length_squared() > 0.01:
				CharacterArt.pose_villager(m,_clock)
				var desired_yaw := atan2(to_p.x, to_p.y)
				m.rotation.y = lerp_angle(m.rotation.y, desired_yaw, clampf(delta * 4.5, 0.0, 1.0))
		if is_night or npc.state == "done":
			continue
		var d_npc := p2.distance_to(npc.xz as Vector2)
		if npc.state == "turn_in" and d_npc <= NPC_TURNIN_TRIGGER:
			_begin_npc_return(npc, campaign)
			continue
		var npc_open: bool = trail == null or trail.point_unlocked(npc.xz)
		if not npc_open:
			continue
		if npc.state == "idle" and d_npc <= 4.4 and campaign.show_npc_dialog(str(npc.title), str(npc.intro), npc.badge):
			_begin_npc_quest(npc, campaign)
		elif npc.state == "active":
			var qkind := str(npc.quest)
			if qkind == "hearth":
				var sub: Dictionary = npc.subs[0]
				if not sub.done and lantern_on and p2.distance_to(sub.xz as Vector2) <= 4.0:
					if float(sub.heat) == 0.0:
						campaign.world.walker.reach_for(sub.node.global_position)
					sub.heat = float(sub.heat) + delta
					var pct := mini(100, roundi(float(sub.heat) / 2.0 * 100.0))
					(sub.badge as Label3D).text = "引燃石灶 %d%%" % pct
					if float(sub.heat) >= 2.0:
						sub.done = true
						(sub.flame as Node3D).show()
						(sub.outline as Node3D).hide()
						(sub.badge as Label3D).text = "石灶已燃"
						_ready_npc_turnin(npc, campaign)
			elif qkind == "mud_tags":
				var all_found := true
				for sub: Dictionary in npc.subs:
					if sub.done:
						continue
					if lantern_on and p2.distance_to(sub.xz as Vector2) <= 3.1:
						campaign.world.walker.reach_for(sub.node.global_position)
						sub.done = true
						(sub.node as Node3D).hide()
						campaign.current.play_cue("fuel")
						var count_done := 0
						for s2: Dictionary in npc.subs:
							if s2.done:
								count_done += 1
						(npc.badge as Label3D).text = "%s\n守夜铜牌 %d/%d" % [npc.title, count_done, npc.subs.size()]
						campaign.quest_notice(str(npc.id), str(npc.title), "守夜铜牌 %d/%d" % [count_done, npc.subs.size()])
						_markers_dirty = true
					else:
						all_found = false
				if all_found:
					_ready_npc_turnin(npc, campaign)

	# 2) Animate & advance 10 Non-Hostile Creatures
	for cr in creatures:
		if cr.done:
			continue
		var kind := str(cr.kind)
		var root: Node3D = cr.node
		var cur_xz: Vector2 = cr.xz
		var d_p := p2.distance_to(cur_xz)
		if cr.state == "farewell":
			_step_departure(cr, campaign.world.walker, delta)
			continue
		if kind == "raven":
			if cr.state == "idle":
				if not is_night and d_p <= (7.2 if lantern_on else 5.0):
					cr.state = "flying"
					cr.timer = 0.0
					(cr.ring as Node3D).hide()
					(cr.badge as Label3D).text = "渡鸦带路中！"
					campaign.current.play_cue("wave")
					campaign.quest_notice(cr.id, "%s振翅起飞" % cr.title, "跟上渡鸦，寻找暗匣。")
					_markers_dirty = true
			elif cr.state == "flying":
				cr.timer = float(cr.timer) + delta
				var t := clampf(float(cr.timer) / 3.4, 0.0, 1.0)
				var dest: Vector2 = cr.target_xz
				var pos2 := (cr.home_xz as Vector2).lerp(dest, t)
				var arc_y := sin(t * PI) * 4.5 + 0.42 * t
				root.position = Vector3(pos2.x, Relief.height_at(pos2) + arc_y, pos2.y)
				var dir2 := (dest - (cr.home_xz as Vector2)).normalized()
				root.rotation.y = atan2(dir2.x, dir2.y)
				_pose_raven(cr, sin(_clock * 14.0), true)
				cr.xz = pos2
				if t >= 1.0:
					cr.state = "landed"
					campaign.quest_notice(cr.id, "渡鸦已落地", "暗匣就在它身旁，按 E 开启。")
					_pose_raven(cr, 0.0)
					root.position = Vector3(dest.x, Relief.height_at(dest) + 0.42, dest.y)
					(cr.badge as Label3D).text = "暗匣已现\n【按 E 拾取】"
					if is_instance_valid(cr.extra_node):
						(cr.extra_node as Node3D).show()
					_markers_dirty = true
		elif kind == "stag":
			if cr.state == "idle":
				_rescue_stag_if_needed(cr, trail)
				cur_xz = cr.xz
				d_p = p2.distance_to(cur_xz)
				(cr.model as Node3D).position.y = 0.0
				_pose_stag(cr, 0.0)
				if not is_night:
					if d_p <= 7.2 and (lantern_on or sprinting):
						# Spooked! Flees along a 3D-clear path strictly inside unlocked territory.
						var away := (cur_xz - p2).normalized()
						if away.is_zero_approx():
							away = Vector2.RIGHT
						var flee_xz := _pick_stag_flee_target(cr, cur_xz, away, trail)
						cr.target_xz = flee_xz
						if flee_xz.distance_to(cur_xz) > 0.8:
							(cr.ring as Node3D).hide()
							cr.state = "spooked"
							cr.timer = 0.0
						campaign.current.play_cue("refused")
						var advice := "灯光惊动了它。按 F 熄灯，松开 Shift，慢步靠近。" if lantern_on else "脚步声惊动了它。保持熄灯，松开 Shift，慢步靠近。"
						campaign.quest_notice(cr.id, "%s受惊跑开了" % cr.title, advice)
					elif d_p <= 2.15 and not lantern_on and not sprinting:
						var walker = campaign.world.walker
						if not walker.stag_stand.is_finite() and walker.is_on_floor() and not walker.swimming:
							_begin_stag_touch(cr, walker)
			elif cr.state == "calming":
				_step_stag_touch(cr, campaign, delta)
			elif cr.state == "fading":
				cr.timer += delta
				_set_creature_opacity(cr, 1.0 - smoothstep(0.0, 1.6, cr.timer))
				if cr.timer >= 1.6:
					cr.state = "done"
					cr.done = true
					root.hide()
			elif cr.state == "spooked":
				cr.timer = float(cr.timer) + delta
				var dest: Vector2 = cr.target_xz
				var next_xz := cur_xz.move_toward(dest, delta * 7.8)
				var blocked: bool = (trail != null and not trail.point_unlocked(next_xz)) or not _spot_clear_3d(next_xz, 0.72, false)
				if blocked:
					next_xz = cur_xz
				else:
					var move_dir := (dest - cur_xz)
					if move_dir.length_squared() > 0.01:
						(cr.model as Node3D).rotation.y = atan2(move_dir.x, move_dir.y)
					root.position = Vector3(next_xz.x, Relief.height_at(next_xz), next_xz.y)
					_pose_stag(cr, sin(_clock * 18.0))
					cr.xz = next_xz
				if blocked or next_xz.distance_to(dest) < 0.4 or float(cr.timer) > 2.2:
					cr.state = "idle"
					cr.home_xz = next_xz
					_seat_ring(cr.ring, next_xz)
					(cr.ring as Node3D).show()
					(cr.model as Node3D).position.y = 0.0
					_pose_stag(cr, 0.0)
					_markers_dirty = true
		elif kind == "wisp":
			if cr.state == "idle":
				(cr.model as Node3D).position.y = 0.10 + sin(_clock * 3.5) * 0.18
				(cr.model as Node3D).rotation.y = _clock * 1.4
				if not is_night and lantern_on and d_p <= 5.8:
					cr.state = "following"
					(cr.ring as Node3D).hide()
					(cr.badge as Label3D).text = "随灯同行 · 领向暗灯龛"
					campaign.current.play_cue("fuel")
					campaign.quest_notice(cr.id, "%s随灯而来" % cr.title, "领着它们走向旁边的暗灯龛。")
					_markers_dirty = true
			elif cr.state == "following":
				var orbit := Vector2.from_angle(_clock * 2.6) * 1.35
				var goal_xz := (p2 + orbit) if lantern_on else (cr.home_xz as Vector2)
				var next_xz := cur_xz.move_toward(goal_xz, delta * 6.5)
				root.position = Vector3(next_xz.x, Relief.height_at(next_xz), next_xz.y)
				(cr.model as Node3D).position.y = 0.10 + sin(_clock * 5.0) * 0.18
				(cr.model as Node3D).rotation.y = _clock * 2.4
				cr.xz = next_xz
				if not lantern_on and next_xz.distance_to(cr.home_xz as Vector2) < 1.2:
					cr.state = "idle"
					root.position = Vector3(cr.home_xz.x, Relief.height_at(cr.home_xz), cr.home_xz.y)
					cr.xz = cr.home_xz
					(cr.ring as Node3D).show()
					(cr.badge as Label3D).text = str(cr.title) + "\n【开提灯(F)引导灯蛾点亮暗灯龛】"
					campaign.quest_notice(cr.id, "灯蛾已返回", "再次点亮提灯可引它们同行。")
				elif lantern_on and p2.distance_to(cr.target_xz as Vector2) <= 4.2 and next_xz.distance_to(cr.target_xz) <= 6.0:
					_begin_departure(cr, campaign.world.walker)
					cr.extra_outline.hide()
					if is_instance_valid(cr.shrine_light):
						(cr.shrine_light as Node3D).show()
					if is_instance_valid(cr.shrine_badge):
						(cr.shrine_badge as Label3D).text = "灯龛已亮"
					var e_gain: int = 10 + int(cr.biome) * 3
					campaign.run.gain_materials(e_gain, 0)
					var xp_gain := 24 + 4 * int(cr.biome)
					campaign.legacy.award("wisp_shrine/" + str(cr.id), xp_gain)
					campaign.current.play_cue("burn")
					campaign.quest_notice(cr.id, "暗灯龛已点亮", "%s绕着你告别 · 余烬 +%d、经验 +%d" % [cr.title, e_gain, xp_gain], true)
					_markers_dirty = true

	# 3) Auto-claim climbed reef platform chests when standing on top deck!
	if not is_night:
		for act in actions:
			if act.done or act.kind != "platform":
				continue
			var top: Vector3 = act.top_pos
			if _at_reef_cache(player_pos, top) and campaign.world.walker.is_on_floor():
				_claim_action_reward(act, campaign)

func _at_reef_cache(feet: Vector3, deck: Vector3) -> bool:
	return absf(feet.y - deck.y) < 0.14 and Vector2(feet.x - deck.x, feet.z - deck.z).length_squared() < 1.1

func _begin_departure(cr: Dictionary, walker) -> void:
	cr.state = "farewell"
	cr.timer = 0.
	cr.depart_from = cr.node.global_position
	cr.ring.hide()
	cr.badge.hide()
	# The farewell starts immediately; keep no interaction rim during the cinematic.
	if cr.has("outline") and is_instance_valid(cr.outline):
		cr.outline.hide()
	if cr.has("extra_outline") and is_instance_valid(cr.extra_outline):
		cr.extra_outline.hide()
	var offset: Vector3 = cr.depart_from - walker.global_position
	cr.depart_angle = atan2(offset.z, offset.x)
	var moths: bool = cr.kind == "wisp"
	walker.figure.watch_departure(cr.model, Vector3.UP * (1.1 if moths else .35),
			MOTH_FAREWELL_SECONDS if moths else RAVEN_FAREWELL_SECONDS)
	_markers_dirty = true

func _step_departure(cr: Dictionary, walker, delta: float) -> void:
	cr.timer += delta
	var moths: bool = cr.kind == "wisp"
	var t := clampf(float(cr.timer) / (MOTH_FAREWELL_SECONDS if moths else RAVEN_FAREWELL_SECONDS), 0., 1.)
	var model: Node3D = cr.model
	var origin: Vector3 = cr.depart_from
	if moths:
		# Two ascending circuits, then drift into the warm light of the shrine.
		var phase: float = cr.depart_angle + TAU * 2.0 * t
		var radial := Vector3(cos(phase), 0., sin(phase))
		var shrine: Vector3 = cr.extra_node.global_position
		var center: Vector3 = shrine + (walker.global_position - shrine).limit_length(4.5)
		var orbit := center + radial * lerpf(1.30, .95, t) + Vector3.UP * lerpf(.25, 1.30, t)
		var at := origin.lerp(orbit, smoothstep(0., .13, t))
		cr.node.global_position = at.lerp(shrine + Vector3.UP * .8, smoothstep(.82, 1., t))
		model.rotation.y = phase
	else:
		var heading: float = cr.node.rotation.y
		var forward := Vector3(sin(heading), 0., cos(heading))
		cr.node.global_position = origin + forward * (3.3 * t) + Vector3.UP * (2.8 * t * t)
		_pose_raven(cr, sin(t * TAU * 5.), true)
	if t > .66: _set_creature_opacity(cr, 1. - smoothstep(.66, 1., t))
	if t >= 1.:
		cr.done = true
		cr.state = "done"
		cr.node.hide()

func _pose_raven(cr: Dictionary, stroke: float, flying := false) -> void:
	var left := cr.wing_left as Node3D
	var right := cr.wing_right as Node3D
	if left and right:
		var sweep := 0.0 if flying else 0.72
		var lift := 0.88 * stroke if flying else -0.38
		left.rotation = Vector3(0.0, -sweep, -lift)
		right.rotation = Vector3(0.0, sweep, lift)

# The contact marker follows the authored neck pivot, including the antlers.
func _begin_stag_touch(cr: Dictionary, walker) -> void:
	var model: Node3D = cr.model
	var head: Node3D = cr.head
	var forehead: Node3D = cr.forehead
	if not head or not forehead: return
	var toward: Vector2 = Vector2(walker.position.x, walker.position.z) - Vector2(cr.xz)
	if toward.length_squared() < .01: toward = Vector2.from_angle(-walker.heading - PI / 2.0)
	toward = toward.normalized()
	cr.pet_yaw = atan2(toward.x, toward.y)
	# Work out the final position of the lowered brow before the turn begins.
	var yaw := model.rotation.y
	model.rotation.y = cr.pet_yaw
	head.rotation = STAG_BOW
	var brow := forehead.global_position
	head.rotation = Vector3.ZERO
	model.rotation.y = yaw
	var stand := Vector2(brow.x, brow.z) + toward * .34 + Vector2(toward.y, -toward.x) * .18
	cr.pet_walker = walker
	cr.state = "calming"
	cr.timer = 0.0
	cr.approach_time = 0.0
	cr.ring.hide()
	cr.badge.hide()
	walker.stag_stand = stand
	_markers_dirty = true

func _step_stag_touch(cr: Dictionary, campaign, delta: float) -> void:
	var walker = cr.pet_walker
	var model: Node3D = cr.model
	var head: Node3D = cr.head
	var forehead: Node3D = cr.forehead
	cr.approach_time += delta
	var feet := Vector2(walker.position.x, walker.position.z)
	var gap := feet.distance_to(walker.stag_stand)
	if not walker.stag_stand.is_finite() or campaign.current.night or (gap > .12 and cr.approach_time > 2.0):
		_reset_stag_touch(cr)
		cr.state = "idle"
		cr.badge.show()
		cr.ring.show()
		_markers_dirty = true
		return
	model.rotation.y = lerp_angle(model.rotation.y, cr.pet_yaw, 1.0 - exp(-delta * 7.0))
	head.rotation = STAG_BOW * smoothstep(0.0, .72, cr.approach_time)
	if gap > .12 or cr.approach_time < .38: return
	walker.face_point(walker.position - Vector3(sin(cr.pet_yaw), 0., cos(cr.pet_yaw)))
	cr.timer += delta
	var weight := smoothstep(0., .52, cr.timer) * (1. - smoothstep(1.05, 1.52, cr.timer))
	var stroke := smoothstep(.56, .94, cr.timer)
	var touch := forehead.global_position + model.global_basis.z.normalized() * (.06 * stroke)
	walker.figure.set_stag_touch(touch, weight)
	if cr.timer < 1.52: return
	walker.end_stag_touch()
	cr.pet_walker = null
	cr.state = "fading"
	cr.timer = 0.0
	var bones := 8 + int(cr.biome) * 3
	var embers := 4 + int(cr.biome) * 2
	campaign.run.gain_materials(embers, bones)
	campaign.current.play_cue("fuel")
	campaign.quest_notice(cr.id, "%s已获安抚" % cr.title, "白鹿低首赠角 · 骨材 +%d、余烬 +%d" % [bones, embers], true)
	_markers_dirty = true

func _set_creature_opacity(cr: Dictionary, opacity: float) -> void:
	if cr.fade_materials.is_empty():
		var copies := {}
		for mesh: MeshInstance3D in cr.model.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.get_surface_override_material_count():
				var original := mesh.get_active_material(i) as BaseMaterial3D
				if not original: continue
				if not copies.has(original):
					var copy := original.duplicate() as BaseMaterial3D
					copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					copies[original] = copy
					cr.fade_materials.append(copy)
				mesh.set_surface_override_material(i, copies[original])
	for material: BaseMaterial3D in cr.fade_materials:
		material.albedo_color.a = opacity

func _reset_stag_touch(cr: Dictionary) -> void:
	if is_instance_valid(cr.get("pet_walker")): cr.pet_walker.end_stag_touch()
	cr.pet_walker = null
	if cr.head: cr.head.rotation = Vector3.ZERO

func _reset_creature_opacity(cr: Dictionary) -> void:
	if not cr.fade_materials.is_empty():
		for mesh: MeshInstance3D in cr.model.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.get_surface_override_material_count():
				mesh.set_surface_override_material(i, null)
		cr.fade_materials.clear()

func _pose_stag(cr: Dictionary, stride: float) -> void:
	var legs: Array = cr.get("legs", [])
	if legs.size() != 4:
		return
	# Diagonal pairs alternate so the hooves read as a four-legged run at field zoom.
	for index in legs.size():
		var leg := legs[index] as Node3D
		if leg:
			var phase := 1.0 if index in [0, 3] else -1.0
			leg.rotation.x = phase * stride * 0.46

func _ready_npc_turnin(npc: Dictionary, campaign: Node) -> void:
	if npc.state in ["done", "returning", "rewarding", "turn_in"]:
		return
	npc.state = "turn_in"
	npc.reward_elapsed = 0.0
	npc.turnin_elapsed = 0.0
	(npc.ring as Node3D).show()
	(npc.badge as Label3D).text = "★ " + str(npc.title) + "\n【回去交付委托】"
	campaign.quest_notice(str(npc.id), "回去复命", "回到%s身边。" % npc.title)
	_markers_dirty = true

func _complete_npc_quest(npc: Dictionary, campaign: Node) -> void:
	if npc.state != "turn_in":
		return
	var watcher = campaign.world.walker
	if Vector2(watcher.global_position.x, watcher.global_position.z).distance_to(npc.xz) > NPC_THANKS_REACH:
		return
	_begin_npc_return(npc, campaign)


func _begin_npc_return(npc: Dictionary, campaign: Node) -> void:
	if npc.state != "turn_in" or not is_instance_valid(campaign.world.walker):
		return
	var walker = campaign.world.walker
	var host: Node3D = npc.node
	var side := Vector2(1.0, 0.6).normalized()
	var stand_xz := (npc.xz as Vector2) + side * NPC_TURNIN_STAND_DISTANCE
	var stand := Vector3(stand_xz.x, Relief.height_at(stand_xz) + 0.11, stand_xz.y)
	npc.turnin_stand = stand
	npc.turnin_elapsed = 0.0
	npc.state = "returning"
	if campaign.notice_key == "quest/" + str(npc.id):
		campaign._clear_announcements()
	_cinematic_walker = walker
	(npc.ring as Node3D).hide()
	(npc.badge as Label3D).hide()
	if npc.has("outline") and is_instance_valid(npc.outline):
		(npc.outline as Node3D).hide()
	walker.begin_scripted_approach(stand)
	campaign.cancel_pointer_charge()
	_set_npc_cinematic_focus(campaign, walker, host)
	_markers_dirty = true


func _step_npc_return(npc: Dictionary, campaign: Node, delta: float, is_night: bool) -> void:
	if is_night or not is_instance_valid(campaign.world.walker):
		_cancel_npc_cinematic(npc, campaign)
		return
	var walker = campaign.world.walker
	var host: Node3D = npc.node
	var stand: Vector3 = npc.get("turnin_stand", walker.global_position)
	npc.turnin_elapsed = float(npc.get("turnin_elapsed", 0.0)) + delta
	_set_npc_cinematic_focus(campaign, walker, host)
	if Vector2(walker.global_position.x, walker.global_position.z).distance_to(Vector2(stand.x, stand.z)) > 0.16 and float(npc.turnin_elapsed) < NPC_TURNIN_APPROACH_TIMEOUT:
		return
	if Vector2(walker.global_position.x, walker.global_position.z).distance_to(Vector2(stand.x, stand.z)) > 0.16:
		walker.global_position = stand
		walker.velocity = Vector3.ZERO
	walker.face_point(host.global_position)
	if is_instance_valid(npc.model):
		(npc.model as Node3D).rotation.y = atan2(walker.global_position.x - host.global_position.x, walker.global_position.z - host.global_position.z)
	npc.state = "rewarding"
	npc.reward_elapsed = 0.0
	(npc.badge as Label3D).text = str(npc.title) + "\n【正在致谢】"
	walker.figure.watch_departure(npc.model, Vector3.UP * 1.18, CharacterArt.THANKS_SECONDS, str(npc.quest))


func _step_npc_thanks(npc: Dictionary, campaign: Node, delta: float, is_night: bool) -> void:
	if is_night or not is_instance_valid(campaign.world.walker):
		_cancel_npc_cinematic(npc, campaign)
		return
	var walker = campaign.world.walker
	var host: Node3D = npc.node
	_set_npc_cinematic_focus(campaign, walker, host)
	walker.face_point(host.global_position)
	var model: Node3D = npc.model
	if is_instance_valid(model):
		model.rotation.y = atan2(walker.global_position.x - host.global_position.x, walker.global_position.z - host.global_position.z)
		CharacterArt.pose_villager_reward(model, float(npc.reward_elapsed), str(npc.quest))
	npc.reward_elapsed = float(npc.reward_elapsed) + delta
	if float(npc.reward_elapsed) < CharacterArt.THANKS_SECONDS:
		return
	_finish_npc_quest(npc, campaign)


func _finish_npc_quest(npc: Dictionary, campaign: Node) -> void:
	if npc.state != "rewarding":
		return
	# Commit the state before the side effects: a save after this point cannot replay a payout.
	npc.state = "done"
	npc.reward_elapsed = CharacterArt.THANKS_SECONDS
	(npc.badge as Label3D).hide()
	if npc.has("outline") and is_instance_valid(npc.outline):
		(npc.outline as Node3D).hide()
	campaign.run.gain_materials(int(npc.embers), int(npc.bone))
	campaign.legacy.award("living_npc/" + str(npc.id) + "/" + str(campaign.run.cycle), int(npc.xp))
	var qkind := str(npc.quest)
	if qkind == "hearth":
		campaign.current.combat.player_hp = campaign.current.combat.player_hp_max
		campaign.current.oil = 100.0
		campaign.wood_carried += 1
	elif qkind == "pilings":
		campaign.run.blueprints["barricade"] = maxi(2, int(campaign.run.blueprints.get("barricade", 1)))
	campaign.mark_hint_used("living_" + qkind)
	campaign.current.play_cue("dawn")
	campaign.show_commission_complete()
	campaign.show_npc_dialog(str(npc.title), str(npc.done_text), npc.badge)
	campaign.Checkpoint.write(campaign, "day")
	_release_npc_cinematic(campaign)
	_markers_dirty = true


func _cancel_npc_cinematic(npc: Dictionary, campaign: Node) -> void:
	npc.state = "turn_in"
	npc.reward_elapsed = 0.0
	npc.turnin_elapsed = 0.0
	(npc.ring as Node3D).show()
	(npc.badge as Label3D).show()
	(npc.badge as Label3D).text = "★ " + str(npc.title) + "\n【回去交付委托】"
	if npc.has("outline") and is_instance_valid(npc.outline):
		(npc.outline as Node3D).show()
	_release_npc_cinematic(campaign)
	_markers_dirty = true


func _set_npc_cinematic_focus(campaign: Node, walker: Node3D, host: Node3D) -> void:
	if is_instance_valid(campaign.world):
		campaign.world.cinematic_focus = (walker.global_position + host.global_position) * 0.5


func _release_npc_cinematic(campaign: Node) -> void:
	if is_instance_valid(_cinematic_walker):
		_cinematic_walker.end_scripted_approach()
	_cinematic_walker = null
	if is_instance_valid(campaign.world):
		campaign.world.cinematic_focus = Vector3.INF


func npc_cinematic_active() -> bool:
	for npc: Dictionary in npcs:
		if npc.state in ["returning", "rewarding"]:
			return true
	return false

func _begin_npc_quest(npc: Dictionary, campaign: Node) -> void:
	if npc.state != "idle":
		return
	npc.state = "active"
	(npc.badge as Label3D).text = "★ " + str(npc.title) + "\n【委托进行中】"
	for sub: Dictionary in npc.subs:
		(sub.node as Node3D).show()
	campaign.world.walker.reach_for((npc.node as Node3D).global_position + Vector3.UP * 1.0)
	campaign.current.play_cue("fuel")
	campaign.quest_notice(str(npc.id), "%s · 委托开始" % str(npc.title), str(npc.hint))
	_markers_dirty = true

func _claim_action_reward(act: Dictionary, campaign: Node) -> void:
	if act.done:
		return
	act.done = true
	act.outline.hide()
	var vis: Node3D = act.visual
	if is_instance_valid(vis):
		vis.hide()
	if act.has("col") and is_instance_valid(act.col):
		(act.col as CollisionShape3D).set_deferred("disabled", true)
	var b_gain: int = 6 + int(act.biome) * 3
	var e_gain: int = 6 + int(act.biome) * 3
	campaign.run.gain_materials(e_gain, b_gain)
	campaign.current.play_cue("wood" if act.kind == "crate" else ("bone" if act.kind == "frost" else "fuel"))
	if act.kind == "platform": campaign.world.walker.reach_for(act.top_pos)
	var verb := "登顶开启" if act.kind == "platform" else "敲开"
	campaign.mark_hint_used("living_platform_top" if act.kind == "platform" else "living_break")
	campaign.interaction_feedback("已%s%s" % [verb, str(act.title)], "骨材 +%d、余烬 +%d · %s" % [b_gain, e_gain, str(act.lore)])
	_markers_dirty = true

func _queue_day_strike(target: Node3D, record: Dictionary, campaign: Node) -> bool:
	if float(record.get("strike_left", 0.0)) > 0.0:
		return true
	var walker = campaign.world.walker
	walker.face_point(target.global_position)
	walker.figure.trigger_relic_swing(&"hammer", 0.46)
	record.strike_left = DAY_STRIKE_CONTACT
	return true

func _resolve_npc_strike(npc: Dictionary, sub: Dictionary, campaign: Node) -> void:
	var qkind := str(npc.quest)
	sub.done = true
	if qkind == "crystals":
		(sub.node as Node3D).hide()
	else:
		sub.post.set_seated(true, true)
		(sub.outline as Node3D).hide()
		(sub.badge as Label3D).text = "石桩已稳"
	campaign.current.play_cue("hammer")
	var remain := 0
	for other: Dictionary in npc.subs:
		if not other.done:
			remain += 1
	if remain == 0:
		_ready_npc_turnin(npc, campaign)
	else:
		(npc.badge as Label3D).text = "%s\n剩余 %d 处目标" % [npc.title, remain]
		campaign.quest_notice(str(npc.id), str(npc.title), "剩余 %d 处目标" % remain)
	_markers_dirty = true

func _resolve_action_strike(act: Dictionary, campaign: Node) -> void:
	act.hits = int(act.hits) + 1
	campaign.current.play_cue("hammer" if act.kind == "frost" else "wood")
	if int(act.hits) >= int(act.hits_need):
		_claim_action_reward(act, campaign)
	else:
		(act.badge as Label3D).text = "%s\n【按 E 再敲 %d 下】" % [str(act.title), int(act.hits_need) - int(act.hits)]
		campaign.interaction_feedback("%s已松动" % act.title, "再敲 %d 下" % [int(act.hits_need) - int(act.hits)])

func _advance_daytime_strikes(delta: float, campaign: Node) -> void:
	for npc: Dictionary in npcs:
		for sub: Dictionary in npc.subs:
			var left := float(sub.get("strike_left", 0.0))
			if left <= 0.0:
				continue
			left -= delta
			sub.strike_left = left
			if left <= 0.0:
				_resolve_npc_strike(npc, sub, campaign)
	for act: Dictionary in actions:
		var left := float(act.get("strike_left", 0.0))
		if left <= 0.0:
			continue
		left -= delta
		act.strike_left = left
		if left <= 0.0 and not act.done:
			_resolve_action_strike(act, campaign)

# ---------------------------------------------------------------------------
# Daytime salvage, including crystals and bridge pilings
# ---------------------------------------------------------------------------
func _nearest_quest_part(npc: Dictionary, p2: Vector2, reach: float) -> Dictionary:
	var nearest := {}
	var best_distance := reach * reach
	for sub: Dictionary in npc.subs:
		var distance := p2.distance_squared_to(sub.xz)
		if not sub.done and distance <= best_distance:
			nearest = sub
			best_distance = distance
	return nearest

func _try_daytime_salvage(player_pos: Vector3, campaign: Node) -> bool:
	var p2 := Vector2(player_pos.x, player_pos.z)
	# 1) Local work for NPCs (crystals & pilings)
	for npc in npcs:
		if npc.state == "done":
			continue
		var qkind := str(npc.quest)
		if qkind != "crystals" and qkind != "pilings":
			continue
		var nearest := _nearest_quest_part(npc, p2, 3.6)
		if not nearest.is_empty():
			if npc.state == "idle":
				_begin_npc_quest(npc, campaign)
			return _queue_day_strike(nearest.node, nearest, campaign)

	# 2) 6 Breakable Obstacles (Frost Crystals & Vine Crates)
	for act in actions:
		if act.done or act.kind not in ["frost", "crate"]:
			continue
		if p2.distance_to(act.xz as Vector2) <= 3.8:
			return _queue_day_strike(act.visual as Node3D, act, campaign)
	return false

func try_talk_npc(player_pos: Vector3, campaign: Node) -> bool:
	if campaign.current.night:
		return false
	var p2 := Vector2(player_pos.x, player_pos.z)
	var trail = campaign.world.trail_guide if is_instance_valid(campaign.world) else null
	for npc in npcs:
		if npc.state in ["done", "returning", "rewarding"]:
			continue
		if p2.distance_to(npc.xz as Vector2) > 4.6:
			continue
		if npc.state == "turn_in":
			return true
		var npc_open: bool = trail == null or trail.point_unlocked(npc.xz)
		if not npc_open:
			return campaign.show_npc_dialog(str(npc.title), str(npc.get("locked_line", npc.intro)), npc.badge)
		if npc.state == "idle":
			if campaign.show_npc_dialog(str(npc.title), str(npc.intro), npc.badge):
				_begin_npc_quest(npc, campaign)
				return true
			return false
		if npc.state == "active":
			return campaign.show_npc_dialog(str(npc.title), str(npc.hint), npc.badge)
		return campaign.show_npc_dialog(str(npc.title), str(npc.done_text), npc.badge)
	return false

# ---------------------------------------------------------------------------
# E-key Fallback / Pickup (Ferryman Bell, Raven Landed Cache, Platform Top Chest)
# ---------------------------------------------------------------------------
func try_interact_e(player_pos: Vector3, campaign: Node, area_unlocked: bool) -> bool:
	if campaign.ask_outpost_guide():
		return true
	if not area_unlocked:
		return try_talk_npc(player_pos, campaign)
	if not campaign.current.night and _try_daytime_salvage(player_pos, campaign):
		return true
	var p2 := Vector2(player_pos.x, player_pos.z)
	# 1) Ferryman sunken bell
	for npc in npcs:
		if npc.state == "active" and str(npc.quest) == "bell":
			var sub: Dictionary = npc.subs[0]
			if not sub.done and p2.distance_to(sub.xz as Vector2) <= 3.6:
				campaign.world.walker.reach_for(sub.node.global_position)
				sub.done = true
				(sub.node as Node3D).hide()
				_ready_npc_turnin(npc, campaign)
				return true
	if try_talk_npc(player_pos, campaign):
		return true
	# 2) Landed Raven hidden cache
	for cr in creatures:
		if not cr.done and str(cr.kind) == "raven" and cr.state == "landed":
			if p2.distance_to(cr.target_xz as Vector2) <= 3.6:
				campaign.world.walker.reach_for(cr.extra_node.global_position)
				_begin_departure(cr, campaign.world.walker)
				if is_instance_valid(cr.extra_node):
					(cr.extra_node as Node3D).hide()
				var b_gain: int = 7 + int(cr.biome) * 3
				var e_gain: int = 7 + int(cr.biome) * 3
				campaign.run.gain_materials(e_gain, b_gain)
				campaign.current.play_cue("fuel")
				campaign.mark_hint_used("living_raven_cache")
				campaign.quest_notice(cr.id, "渡鸦暗匣已开启", "%s展翅离去 · 骨材 +%d、余烬 +%d" % [cr.title, b_gain, e_gain], true)
				_markers_dirty = true
				return true
	# 3) Climb platform chest (if standing near top) & Ghost Companion Shrines
	for act in actions:
		if act.done:
			continue
		if act.kind == "platform":
			var top: Vector3 = act.top_pos
			if _at_reef_cache(player_pos, top) and campaign.world.walker.is_on_floor():
				_claim_action_reward(act, campaign)
				return true
		elif act.kind == "ghost_shrine":
			if campaign.legacy.ghost_companion and p2.distance_to(act.xz as Vector2) <= 4.4:
				campaign.world.walker.reach_for(act.visual.global_position)
				act.done = true
				if is_instance_valid(act.outline): (act.outline as Node3D).hide()
				if is_instance_valid(act.badge): (act.badge as Label3D).text = str(act.title) + "\n【灵火已共鸣】"
				var lit_light: OmniLight3D = act.get("light")
				if is_instance_valid(lit_light): lit_light.light_energy = 2.4
				var b_gain: int = 8 + int(act.biome) * 2
				var e_gain: int = 10 + int(act.biome) * 2
				campaign.run.gain_materials(e_gain, b_gain)
				campaign.current.play_cue("dawn")
				campaign.unlock_ghost_upgrade(str(act.upgrade), str(act.title))
				_markers_dirty = true
				return true
	return false

# ---------------------------------------------------------------------------
# Contextual HUD Prompt Helper
# ---------------------------------------------------------------------------
func near_outpost_guide(pos: Vector2) -> bool:
	return is_instance_valid(outpost_guide_anchor(pos))


func outpost_guide_anchor(pos: Vector2) -> Node3D:
	if outpost_clue_available:
		for npc in npcs:
			if npc.id == "npc_apprentice" and pos.distance_to(npc.xz) <= 4.4:
				return npc.badge
	return null

func get_prompt(player_pos: Vector3, lantern_on: bool, is_night: bool, area_unlocked := true) -> Dictionary:
	if is_night:
		return {}
	var p2 := Vector2(player_pos.x, player_pos.z)
	var speaker := outpost_guide_anchor(p2)
	if speaker:
		return {"point":speaker.global_position - Vector3.UP, "action":"E  向守夜学徒打听北面的旧路", "detail":"", "cat":"living_npc", "short":"E  问路"}
	for npc in npcs:
		if npc.state in ["done", "rewarding"]:
			continue
		if area_unlocked and npc.state == "active":
			var qkind := str(npc.quest)
			var sub := _nearest_quest_part(npc, p2, 3.6 if qkind in ["crystals", "pilings"] else 4.2)
			if not sub.is_empty():
				if qkind == "bell":
					return {"action": "E  捞取沉水铜钟（老渡船匠委托）", "detail": str(npc.hint), "point": sub.node.global_position, "cat": "living_bell", "short": "E  打捞"}
				elif qkind == "hearth":
					var h_act := "举灯引火中（保持靠近石灶）" if lantern_on else "按 F 开启提灯 · 靠近冷石灶引火"
					return {"action": h_act, "detail": str(npc.hint), "point": sub.node.global_position, "cat": "living_hearth", "short": h_act}
				elif qkind == "crystals":
					return {"action": "E  敲开封路寒晶（学徒委托）", "detail": str(npc.hint), "point": sub.node.global_position, "cat": "living_crystals", "short": "E  破冰"}
				elif qkind == "pilings":
					return {"action": "E  敲紧松动石桩（老石匠委托）", "detail": str(npc.hint), "point": sub.node.global_position, "cat": "living_pilings", "short": "E  加固"}
				elif qkind == "mud_tags":
					var m_act := "提灯扫过泥滩寻找铜牌" if lantern_on else "按 F 开启提灯 · 照出泥中铜牌"
					return {"action": m_act, "detail": str(npc.hint), "point": sub.node.global_position, "cat": "living_mud_tags", "short": m_act}
		if p2.distance_to(npc.xz as Vector2) <= 4.6:
			if npc.state == "turn_in":
				return {"action": "靠近%s自动交付委托" % str(npc.title), "detail": "双方会走到固定位置，完成致谢后领取谢礼。", "point": npc.node.global_position, "cat": "living_npc", "short": "靠近交付"}
			return {"action": "E  与%s交谈" % str(npc.title), "detail": str(npc.hint) if npc.state == "active" else str(npc.title), "point": npc.node.global_position, "cat": "living_npc", "short": "E  交谈"}

	if not area_unlocked:
		return {}
	for cr in creatures:
		if cr.done or cr.state == "farewell":
			continue
		var kind := str(cr.kind)
		if kind == "raven" and cr.state == "landed" and p2.distance_to(cr.target_xz as Vector2) <= 4.0:
			return {"action": "E  开启渡鸦指路的隐秘暗匣", "detail": "守夜渡鸦只在信任的提灯人面前展露前人暗藏的物资", "point": cr.extra_node.global_position, "cat": "living_raven_cache", "short": "E  开匣"}
		if p2.distance_to(cr.xz as Vector2) <= 5.6:
			if kind == "stag" and cr.state == "idle":
				var s_act := "保持熄灯 · 松开 Shift 慢步靠近" if not lantern_on else "按 F 熄灯 · 松开 Shift 慢步靠近"
				return {
					"action": s_act,
					"detail": "强光或 Shift 奔跑会惊走河谷白鹿，熄灯轻步即可获赠鹿角骨材",
					"point": cr.node.global_position, "cat": "living_stag",
					"short": s_act,
				}
			elif kind == "wisp":
				var w_act := "领着灯蛾走向旁边暗灯龛" if cr.state == "following" else ("按 F 开启提灯吸引灯蛾群" if not lantern_on else "靠近灯蛾群带它们点亮暗灯龛")
				return {
					"action": w_act,
					"detail": "提灯暖光会吸引灯蛾同行，点亮路边暗灯龛可获得经验与余烬",
					"point": cr.node.global_position, "cat": "living_wisp",
					"short": w_act,
				}
			elif kind == "raven" and cr.state == "idle":
				var r_act := "靠近或举灯惊起守夜渡鸦 · 随它寻宝"
				return {"action": r_act, "detail": "渡鸦将飞向二十余米外的隐秘补给点", "point": cr.node.global_position, "cat": "living_raven", "short": r_act}

	for act in actions:
		if act.done:
			continue
		if act.kind == "platform":
			var top: Vector3 = act.top_pos
			if _at_reef_cache(player_pos, top):
				return {"action": "E  开启%s高处暗匣" % str(act.title), "detail": str(act.lore), "point": top, "cat": "living_platform_top", "short": "E  开匣"}
			if p2.distance_to(Vector2(top.x, top.z)) <= 5.4:
				return {"action": "长按 Space  攀爬%s（登顶按 E 取匣）" % str(act.title), "detail": str(act.lore), "point": top, "cat": "living_platform_climb", "short": "长按 Space  攀爬"}
		elif act.kind == "ghost_shrine":
			if shrine_companion_ready and p2.distance_to(act.xz as Vector2) <= 4.4:
				return {"action": "E  共鸣%s（强化烛影小灵）" % str(act.title), "detail": str(act.lore), "point": act.visual.global_position, "cat": "living_ghost_shrine", "short": "E  灵火共鸣"}
		elif p2.distance_to(act.xz as Vector2) <= 4.4:
			return {"action": "E  敲开%s（%d/%d）" % [str(act.title), int(act.hits), int(act.hits_need)], "detail": str(act.lore), "point": act.visual.global_position, "cat": "living_break", "short": "E  击破（%d/%d）" % [int(act.hits), int(act.hits_need)]}
	return {}

func consume_dirty() -> bool:
	var was := _markers_dirty
	_markers_dirty = false
	return was

func map_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for npc in npcs:
		if npc.state in ["idle", "turn_in"] or (npc.state == "rewarding" and float(npc.reward_elapsed) == 0.) or (npc.state == "done" and npc.id == "npc_apprentice" and outpost_clue_available):
			out.append({"world": npc.xz, "kind": "npc", "title": npc.title, "done": false})
		if npc.state == "active":
			for sub: Dictionary in npc.subs:
				if not sub.done:
					out.append({"world": sub.xz, "kind": "npc_target", "title": npc.title, "done": false})
	for cr in creatures:
		if cr.done or cr.state in ["calming", "fading", "farewell"]:
			continue
		if cr.kind == "wisp" and cr.state == "following":
			out.append({"world": cr.target_xz, "kind": "npc_target", "title": "暗灯龛", "done": false})
		else:
			var wp: Vector2 = cr.target_xz if (cr.kind == "raven" and cr.state == "landed") else cr.xz
			out.append({"world": wp, "kind": "creature", "title": cr.title, "done": false})
	for act in actions:
		if act.done or (act.kind == "ghost_shrine" and not shrine_companion_ready):
			continue
		out.append({"world": act.xz, "kind": "action", "title": act.title, "done": false})
	return out

func reset_all() -> void:
	if is_instance_valid(_cinematic_walker):
		_cinematic_walker.end_scripted_approach()
	_cinematic_walker = null
	for npc in npcs:
		npc.state = "idle"
		npc.reward_elapsed = 0.0
		npc.turnin_elapsed = 0.0
		(npc.ring as Node3D).show()
		(npc.badge as Label3D).text = "★ " + str(npc.title) + "\n【靠近交谈接委托】"
		var qkind := str(npc.quest)
		for sub: Dictionary in npc.subs:
			sub.done = false
			sub.erase("strike_left")
			sub.outline.show()
			if qkind == "bell" or qkind == "mud_tags":
				(sub.node as Node3D).hide()
			else:
				(sub.node as Node3D).show()
			if qkind == "hearth":
				sub.heat = 0.0
				(sub.flame as Node3D).hide()
				(sub.badge as Label3D).text = "冷石灶\n【开提灯(F)贴近引火】"
			elif qkind == "pilings":
				sub.post.set_seated(false)
				(sub.badge as Label3D).text = "松动石桩\n【按 E 敲紧】"
	for cr in creatures:
		_reset_creature_opacity(cr)
		if cr.kind == "stag": _reset_stag_touch(cr)
		cr.done = false
		if cr.has("extra_outline"):
			cr.extra_outline.show()
		cr.state = "idle"
		cr.timer = 0.0
		cr.xz = cr.home_xz
		var root: Node3D = cr.node
		root.show()
		root.rotation = Vector3.ZERO
		root.position = Vector3((cr.home_xz as Vector2).x, Relief.height_at(cr.home_xz as Vector2), (cr.home_xz as Vector2).y)
		(cr.ring as Node3D).show()
		var kind := str(cr.kind)
		var tip := "【举灯(F)或靠近 · 随鸦寻宝】" if kind == "raven" else ("【熄灭提灯 · 松开 Shift 慢步靠近】" if kind == "stag" else "【开提灯(F)引导灯蛾点亮暗灯龛】")
		(cr.badge as Label3D).show()
		(cr.badge as Label3D).text = str(cr.title) + "\n" + tip
		if kind == "raven" and is_instance_valid(cr.extra_node):
			_pose_raven(cr, 0.0)
			(cr.extra_node as Node3D).hide()
		elif kind == "wisp":
			if is_instance_valid(cr.shrine_light):
				(cr.shrine_light as Node3D).hide()
			if is_instance_valid(cr.shrine_badge):
				(cr.shrine_badge as Label3D).text = "暗灯龛\n【带灯蛾靠近点亮】"
	for act in actions:
		act.done = false
		act.hits = 0
		act.erase("strike_left")
		act.outline.visible = act.kind != "ghost_shrine" or shrine_companion_ready
		if is_instance_valid(act.visual):
			act.visual.visible = act.kind != "ghost_shrine" or shrine_companion_ready
		if act.has("col") and is_instance_valid(act.col):
			(act.col as CollisionShape3D).set_deferred("disabled", false)
		if act.kind == "ghost_shrine":
			act.badge.visible = shrine_companion_ready
			act.badge.text = str(act.title)
			act.light.light_energy = 1.15
		elif act.kind == "platform":
			(act.badge as Label3D).text = str(act.title) + "\n【Space 跳上顶台取匣】"
		else:
			(act.badge as Label3D).text = str(act.title) + "\n【按 E 敲碎】"
	_markers_dirty = true

func snapshot() -> Dictionary:
	var result := {"npcs":{}, "creatures":{}, "actions":{}}
	for npc in npcs:
		var parts: Array = npc.subs.map(func(part): return part.done)
		# A scripted return or gesture has not paid out yet, so a reload safely retries the return.
		var state: String = "turn_in" if npc.state in ["returning", "rewarding"] else npc.state
		result.npcs[npc.id] = {"state":state, "parts":parts}
	for animal in creatures:
		# An interrupted touch can be retried. The fade begins after the reward.
		var state: String = animal.state
		if state == "calming": state = "idle"
		if state in ["fading", "farewell"]: state = "done"
		result.creatures[animal.id] = {"state":state, "timer":animal.timer, "xz":animal.xz,
			"home":animal.home_xz, "target":animal.target_xz}
	for act in actions:
		result.actions[act.id] = [act.done, act.hits]
	return result

func restore_snapshot(data: Dictionary) -> void:
	if data.is_empty(): return
	reset_all()
	for npc in npcs:
		var saved: Dictionary = data.npcs.get(npc.id, {})
		if saved.is_empty() or saved.state == "idle": continue
		npc.state = saved.state
		npc.ring.visible = npc.state != "done"
		npc.badge.visible = npc.state != "done"
		if npc.has("outline"):
			npc.outline.visible = npc.state != "done" and (npc.state != "rewarding" or float(npc.reward_elapsed) == 0.)
		if npc.state == "turn_in":
			npc.badge.text = "★ " + str(npc.title) + "\n【回去交付委托】"
		elif npc.state != "done":
			npc.badge.text = str(npc.title) + " · 委托进行中"
		for i in mini(npc.subs.size(), saved.parts.size()):
			var sub: Dictionary = npc.subs[i]
			sub.done = saved.parts[i]
			sub.node.visible = true
			if not sub.done: continue
			match npc.quest:
				"hearth":
					sub.flame.show()
					sub.outline.hide()
					sub.badge.text = "石灶已燃"
				"pilings":
					sub.post.set_seated(true)
					sub.outline.hide()
					sub.badge.text = "石桩已稳"
				_: sub.node.hide()
	for animal in creatures:
		var saved: Dictionary = data.creatures.get(animal.id, {})
		if saved.is_empty(): continue
		var migrated_wisp: bool = animal.id == "wisp_r4" and (saved.home as Vector2).distance_to(WISP_R4_PREVIOUS_HOME) < 2.5
		var new_home: Vector2 = animal.spawn_xz
		var new_target: Vector2 = animal.target_xz
		animal.state = saved.state
		animal.done = saved.state in ["done", "farewell"]
		animal.timer = saved.timer
		animal.home_xz = saved.home
		animal.xz = saved.xz
		animal.target_xz = new_target if animal.kind == "raven" else saved.target
		if animal.kind == "raven" and animal.state == "landed": animal.xz = new_target
		if migrated_wisp:
			animal.home_xz = new_home
			animal.xz = new_home
			animal.target_xz = new_target
			animal.timer = 0.0
		if animal.kind == "stag" and (not _stag_in_range(animal, animal.xz) or not _stag_in_range(animal, animal.target_xz) or not _stag_in_range(animal, animal.home_xz)):
			animal.home_xz = animal.spawn_xz
			animal.xz = animal.spawn_xz
			animal.target_xz = animal.spawn_xz
			if not animal.done: animal.state = "idle"
		animal.node.position = Vector3(animal.xz.x, Relief.height_at(animal.xz), animal.xz.y)
		animal.node.visible = not animal.done
		animal.ring.visible = animal.state == "idle"
		if animal.has("outline"):
			animal.outline.visible = not animal.done and animal.state not in ["calming", "fading", "farewell", "flying", "landed"]
		if animal.kind == "raven" and is_instance_valid(animal.extra_node):
			animal.extra_node.visible = animal.state == "landed"
			if animal.state == "landed": animal.badge.text = "暗匣已现 · E 拾取"
		if animal.kind == "wisp" and animal.done:
			animal.extra_outline.hide()
			animal.shrine_light.show()
			animal.shrine_badge.text = "灯龛已亮"
	for act in actions:
		var saved: Array = data.actions.get(act.id, [])
		if saved.is_empty(): continue
		act.done = saved[0]
		act.hits = saved[1]
		act.outline.visible = not act.done
		act.visual.visible = shrine_companion_ready if act.kind == "ghost_shrine" else not act.done
		if act.has("col") and is_instance_valid(act.col):
			act.col.set_deferred("disabled", act.done)
	_markers_dirty = true

var shrine_companion_ready := false:
	set(ready):
		shrine_companion_ready = ready
		for act in actions:
			if act.kind == "ghost_shrine":
				act.visual.visible = ready
				act.visual.collision_layer = 1 if ready else 0
		_markers_dirty = true
var _focus_hidden := false
var _daytime_interactions := true

func set_focus_hidden(hidden: bool, trail = null, daytime := true) -> void:
	if _focus_hidden == hidden and _daytime_interactions == daytime:
		return
	_focus_hidden = hidden
	_daytime_interactions = daytime
	sync_region_locks(trail, daytime)

func sync_region_locks(trail, daytime := true) -> void:
	_daytime_interactions = daytime
	var allow := not _focus_hidden and daytime
	for npc: Dictionary in npcs:
		var ok: bool = allow and (true if trail == null else trail.point_unlocked(npc.xz))
		# The apprentice remains a valid conversation target after the reward while
		# the outpost-route clue is waiting, so its world affordances stay in sync.
		var guide_available: bool = npc.id == "npc_apprentice" and npc.state == "done" and outpost_clue_available
		# A locked traveller can still be asked what is ahead, while the task
		# targets themselves stay hidden until their region opens.
		var interactable: bool = allow and (guide_available or (npc.state != "done" and npc.state not in ["returning", "rewarding"]))
		if is_instance_valid(npc.badge):
			npc.badge.visible = interactable
			if npc.state == "idle":
				(npc.badge as Label3D).text = "★ " + str(npc.title) + ("\n【E 交谈接委托】" if ok else "\n【E 交谈】")
			elif npc.state == "turn_in":
				(npc.badge as Label3D).text = "★ " + str(npc.title) + "\n【靠近自动交付】"
			elif guide_available:
				(npc.badge as Label3D).text = "★ " + str(npc.title) + "\n【E 打听北面的旧路】"
		if is_instance_valid(npc.ring):
			npc.ring.visible = interactable
		if npc.has("outline"):
			npc.outline.visible = interactable
		for sub: Dictionary in npc.subs:
			var sub_ok: bool = allow and not sub.done and (true if trail == null else trail.point_unlocked(sub.xz))
			sub.outline.visible = sub_ok
			if sub.has("badge") and is_instance_valid(sub.badge):
				sub.badge.visible = sub_ok
			if sub.has("ring") and is_instance_valid(sub.ring):
				sub.ring.visible = sub_ok
	for animal: Dictionary in creatures:
		var ok: bool = allow and (true if trail == null else trail.point_unlocked(animal.xz))
		if is_instance_valid(animal.badge):
			animal.badge.visible = ok and not animal.done and animal.state not in ["calming", "fading", "farewell"]
		if is_instance_valid(animal.ring):
			animal.ring.visible = ok and animal.state == "idle"
		if animal.has("outline"):
			animal.outline.visible = ok and not animal.done and animal.state not in ["calming", "fading", "farewell", "flying", "landed"]
		if animal.has("shrine_badge") and is_instance_valid(animal.shrine_badge):
			animal.shrine_badge.visible = ok
		if animal.has("extra_outline"):
			animal.extra_outline.visible = allow and not animal.done and (true if trail == null else trail.point_unlocked(animal.target_xz))
	for act: Dictionary in actions:
		var ok: bool = allow and (act.kind != "ghost_shrine" or shrine_companion_ready) and (true if trail == null else trail.point_unlocked(act.xz))
		if is_instance_valid(act.badge):
			act.badge.visible = ok and not act.done
		act.outline.visible = ok and not act.done
