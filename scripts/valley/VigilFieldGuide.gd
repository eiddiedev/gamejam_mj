extends RefCounted

const Enemy := preload("res://scripts/entities/EnemyController.gd")
const Prologue := preload("res://scripts/valley/VigilPrologue.gd")
const MACHINE_CFG := "user://vigil_machine.cfg"
enum RegionalPage { BROKEN_SWORD = 7, DUNE_BELL, DROWNED_TIDE }
const REGIONAL_PAGES := {
	RegionalPage.BROKEN_SWORD: {"site":"ossuary_hunt","kind":Enemy.COLOSSUS,"title":"断剑骸将",
		"text":["巨骨猎场的断链还挂在这位先锋身上。他举起断剑时，正面轻砍会撞上残盾，接着他会朝面前砸下。","举剑时绕到背后，能躲开下砸，也能砍中护甲的缺口。拉响颌骨鸣索能震开残盾，趁他站不稳时追砍。"]},
	RegionalPage.DUNE_BELL: {"site":"sandstone","kind":Enemy.BELL,"title":"鸣钟沙主",
		"text":["风口驿营里，沙主双手托起铜钟。第一声响时，身旁的残兵便会加速冲锋。","他一举钟，就留意身旁的残兵。趁它们聚拢时挥剑清出退路。"]},
	RegionalPage.DROWNED_TIDE: {"site":"root_keep","kind":Enemy.SHADE,"title":"渡潮影魁",
		"text":["昔日的潜袭统领从水门归来。湿透的披风在暗处近乎隐形，弩手找不到目标。","把提灯转向水边，将它引进灯盆的光里出剑。修好泄水口还可借水流把它冲退。"]}
}
# EnemyController kind order. Each entry describes a real attack and a useful response.
const ENTRIES := [
	["沿地爬行，遇到挡路的围栏会停下啃咬。打破围栏后，它会扑向营火。","守在西路围栏侧面。等它们聚到一起，轻按 J 或左键挥剑；长按再松开就能蓄力横扫。"],
	["暗处的身形很难辨认。借着灯光，它才会显形，旧弩床也才能瞄准。","举灯靠近它，或退到点亮的灯盆旁。按 F 开关提灯。开灯耗油，回到营火旁按 O 可补充灯油。"],
	["它飞过围栏，直扑附近的光。撞上提灯损失 20 灯油，撞上营火损失 15 火势。","举灯把蛾引向侧翼，在它扑到火源前挥剑。熄灭的灯盆可以重新点亮。"],
	["厚甲护住正面。它走得慢，一记重击就能让路障损失大量耐久。","等它抬臂时冲向侧后方，从背后出剑。巨骨猎场的颌骨鸣索可以让它失衡。"],
	["它会停在阵线外施咒，暂时封住附近的弩床。","观察停步举杖的身影，冲出去打断施法，再回到火盆的亮区迎敌。"],
	["它能熄灭周围的火盆，并召来两只爬尸。黑下来的阵地会失去弩床掩护。","留住提灯，先清随从。晨光能烧尽随从。斩杀先驱，才能迎来黎明并取得北墙誓物。"],
	["举钟约一秒半后，钟声会让附近的爬尸和普通锤兵加速五秒。","看见举钟就切入挥剑。钟声响起前打断它，围栏前的敌群便得不到加速。"]
]
var campaign
var overlay: Control
var kind := -1
var replay := false
var enabled := false
var route_kind := ""
var prior_health := 0.
var night_seen := {}
var backlog: Array[int] = []

func _init(owner_campaign: Node3D) -> void:
	campaign = owner_campaign

func setup() -> void:
	var args := OS.get_cmdline_user_args()
	var is_gui := DisplayServer.get_name() != "headless"
	enabled = (is_gui or "--test-guide" in args) and "--skip-opening" not in args
	if enabled and not campaign.walking_to_stele and not campaign.finished and (is_gui or not seen("oath")):
		open_story(false)
	update_route()

func machine_prologue_seen() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--test-prologue-first-run" in args:
		return false
	if "--test-prologue-second-run" in args:
		return true
	if DisplayServer.get_name() == "headless":
		return true
	var cfg := ConfigFile.new()
	if cfg.load(MACHINE_CFG) == OK and bool(cfg.get_value("prologue", "seen_once", false)):
		return true
	return seen("oath")

func mark_machine_prologue_seen() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or "--test-prologue-first-run" in args or "--test-prologue-second-run" in args:
		return
	var cfg := ConfigFile.new()
	cfg.load(MACHINE_CFG)
	if not bool(cfg.get_value("prologue", "seen_once", false)):
		cfg.set_value("prologue", "seen_once", true)
		cfg.save(MACHINE_CFG)

func open_story(from_manual: bool) -> void:
	replay = from_manual
	var story := Prologue.new()
	var canvas := CanvasLayer.new()
	canvas.layer = campaign.world.hud.layer + 1
	campaign.world.add_child(canvas)
	mount(story, canvas)
	campaign.world.hud.hide()
	campaign.world.set_prologue_open(true)
	story.finished.connect(close_story)
	story.open(campaign.current, from_manual or machine_prologue_seen())

func escape() -> void:
	if not overlay is Prologue: close_entry()

func seen(key: String) -> bool:
	return campaign.legacy.journal.has(key)

func remember(key: String) -> void:
	if not seen(key):
		campaign.legacy.journal[key] = true
		campaign.legacy.save()

func page_for(foe: Enemy, site: String) -> int:
	if not foe.boss_title.is_empty():
		for page: int in REGIONAL_PAGES:
			var boss: Dictionary = REGIONAL_PAGES[page]
			if boss.site == site and boss.kind == foe.kind:
				return page
	return foe.kind

func encounter_key(page: int) -> String:
	return "boss/" + str(REGIONAL_PAGES[page].site) if REGIONAL_PAGES.has(page) else "foe/%d" % page

func known_pages() -> Array[int]:
	var pages: Array[int] = []
	for i in ENTRIES.size():
		if seen("foe/%d" % i): pages.append(i)
	for page: int in REGIONAL_PAGES:
		if seen("boss/" + str(REGIONAL_PAGES[page].site)): pages.append(page)
	return pages

func mount(page: Control, host: Node = null) -> void:
	campaign.cancel_pointer_charge()
	campaign.world.walker.reading_atlas = true
	overlay = page
	var parent: Node = host if host else campaign.world.hud
	parent.add_child(page)

func dismiss() -> void:
	overlay.hide()
	overlay.queue_free()
	overlay = null

func close_story() -> void:
	if not overlay is Prologue: return
	var story: Prologue = overlay
	overlay = null
	campaign.world.hud.show()
	story.release_view(not replay)
	mark_machine_prologue_seen()
	remember("oath")
	campaign.world.set_prologue_open(false)
	update_route()
	if replay:
		replay = false
		campaign.current.play_cue("ui_back")
		campaign._returning_manual = true
		campaign._open_journal()
	elif not campaign.current.night and campaign.active == 0 and campaign.cleared_sites.is_empty():
		if not seen("tip/day_prep"):
			if not campaign.show_catalog_tip("day_prep"):
				campaign.notice("白昼整备", "移动时按住 Shift 奔跑，夜间按 Shift 冲刺闪避。白天搜集物资，建齐围栏、修好旧弩床后回营火守夜", "", 3, "day_prep_tip")
			else:
				campaign.notice_key = "day_prep_tip"

func update_route() -> void:
	if campaign == null: return
	var c = campaign
	var stops := PackedVector3Array()
	var goal := ""
	var action := ""
	if c.needs_first_watch_lesson() and not c.current.night and not c.current.ended and not c.failed:
		var f = c.current
		var bow := Vector3(f.floor_at(f.slot_points[1]))
		var fence := Vector3(f.floor_at(f.slot_points[0]))
		var has_bow: bool = f.combat.towers[1].level > 0
		var has_fence: bool = f.combat.towers[0].level > 0
		if not has_fence:
			if c.works[0].caches[1].available:
				stops.append(c.works[0].caches[1].node.global_position)
				goal = "bone"
				action = "E 拾起断剑旁的散骨"
			stops.append(fence)
			if goal.is_empty():
				goal = "fence"
				action = "← → 选西侧围栏虚影，Enter 或左键建造" if c.build_mode else "按 T 进入建造，← → 选西侧围栏，Enter 放置"
		if not has_bow:
			if not c.has_part("弩机零件"):
				stops.append(c.works[0].caches[0].node.global_position)
				if goal.is_empty():
					goal = "part"
					action = "E 拾取弩机零件"
			elif goal.is_empty() and c.run.bone < f.combat.tower_sys.cost("ballista",1,1).y:
				var bone: Vector3 = c.nearest_open_bones()
				goal = "bow_bone"
				var due: int = f.combat.tower_sys.cost("ballista",1,1).y - c.run.bone
				if bone.is_finite():
					stops.append(bone)
					action = "E 拾散骨 · 还差 %d 骨材" % due
				else:
					action = "旧弩床还缺 %d 骨材 · 沿河谷寻找物资" % due
			else:
				stops.append(bow)
				if goal.is_empty():
					goal = "bow"
					action = "长按 E 或右键 修旧弩床"
		if stops.is_empty() and goal.is_empty():
			goal = "hearth"
			if c.first_night_ready():
				action = "回营火旁按 Enter 入夜"
			else:
				goal = "ring"
				action = "按 T 补齐营火四周的一级围栏"
			stops.append(f.floor_at(Vector2.ZERO))
	var trail = c.world.trail_guide
	if goal == route_kind and stops == trail.lesson_stops and action == trail.lesson_title: return
	route_kind = goal
	trail.lesson_stops = stops
	trail.set_lesson(Vector3.INF if stops.is_empty() else stops[0],action)
	if stops.is_empty():
		c._sync_onboarding_beacon(Vector2.INF,"")
	else:
		c._sync_onboarding_beacon(c.Layout.world_to_pixels(Vector2(stops[0].x,stops[0].z)),action)

func repaired(index: int) -> void:
	if campaign == null or campaign.active != 0: return
	if index == 0:
		remember("fence")
	update_route()

func night_started() -> void:
	night_seen.clear()
	backlog.clear()
	prior_health = campaign.current.combat.player_hp
	update_route()
	var west_road: bool = campaign.current.teaching_watch()
	if enabled and not seen("fire"):
		remember("fire")
		var title := "守住营火"
		var instruction := "在营火旁按 I 恢复火势，按 O 补充提灯的灯油。"
		if west_road:
			title = "西路来敌"
			var fence = campaign.current.combat.towers[0]
			instruction = "守在骨围栏旁，等爬尸被拦住再挥剑。" if fence.level > 0 and fence.health > 0. else "西侧围栏尚未建好，去西路用剑迎敌。"
		campaign.notice(title,instruction+("火灭即失守，击败首领才能破晓。" if campaign.current.boss_still_expected() else "火灭即失守，撑到天亮就过关。"),"burn")
	else:
		campaign.announce("西路有动静 · 去断剑围栏迎敌" if west_road else "入夜 · 守住营火直到天亮")
	campaign.show_catalog_tip("night_combat")

func check_field() -> void:
	if not enabled or campaign.modal_open() or campaign.world.in_overview: return
	var f = campaign.current
	if not f.night or f.ended or campaign.failed or campaign.finished: return
	var hp: float = f.combat.player_hp
	if hp < prior_health and not seen("health"):
		remember("health")
		campaign.notice("守夜人的生命","受击会扣减生命。每夜首次倒下，火势高于 25 可消耗 25 火势救回半血。","")
	prior_health = hp
	for foe in f.combat.enemies:
		if foe.removed or foe.age < .25: continue
		var page := page_for(foe, f.manifest.id)
		if night_seen.has(page): continue
		var point: Vector3 = f.floor_at(foe.position,.7)
		if not campaign.world.camera.is_position_in_frustum(point): continue
		if foe.kind == Enemy.SHADE and not foe.lit:
			if not seen("oil"):
				remember("oil")
				campaign.notice("暗处有脚步","按 F 举灯，附近的影潜者会在灯光下显形。缺油时回营火旁按 O 补油。","shadow")
			continue
		var journal_key := encounter_key(page)
		night_seen[page] = true
		if not seen(journal_key):
			remember(journal_key)
			if page != foe.kind: remember("foe/%d" % foe.kind)
			backlog.append(page)
	if not backlog.is_empty(): show_entry(backlog.pop_front())

func show_entry(index: int) -> void:
	kind = index
	var dossier := preload("res://scripts/valley/VigilDossier.gd").new()
	mount(dossier)
	dossier.open(self,index)
	campaign.current.play_cue("rite")

func close_entry() -> void:
	campaign.current.play_cue("ui_confirm")
	if kind >= 0:
		var base: int = REGIONAL_PAGES[kind].kind if REGIONAL_PAGES.has(kind) else kind
		remember("foe/%d"%base)
	dismiss()
	kind = -1
