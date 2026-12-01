extends RefCounted

const Enemy := preload("res://scripts/entities/EnemyController.gd")
const Prologue := preload("res://scripts/valley/VigilPrologue.gd")
# EnemyController kind order. Each entry describes a real attack and a useful response.
const ENTRIES := [
	["沿地爬行，遇到围栏便停下啃咬。越过围栏后，它会扑向营火。","守在西路围栏侧面。等它们聚在一起，按空格挥剑，或按住鼠标左键蓄力横扫。"],
	["暗处的身形很难辨认。借着灯光，它才会显形，旧弩床也才能瞄准。","用鼠标将提灯转向它，或退到点亮的灯盆旁。F 开关提灯；开灯耗油，油尽灯灭。在营火旁按 Q 添火补油。"],
	["它飞过围栏，直扑附近的光。撞上提灯损失 20 灯油，撞上营火损失 15 火势。","举灯把蛾引向侧翼，在它扑到火源前挥剑。熄灭的灯盆可以重新点亮。"],
	["厚甲护住正面。它走得慢，一记重击就能让路障损失大量耐久。","等它抬臂时冲向侧后方，从背后出剑。巨骨猎场的颌骨鸣索可以让它失衡。"],
	["它会停在阵线外施咒，暂时封住附近的弩床。","观察停步举杖的身影，冲出去打断施法，再回到火盆的亮区迎敌。"],
	["它能熄灭周围的火盆，并召来两只爬尸。黑下来的阵地会失去弩床掩护。","留住提灯，先清随从。熬到天亮即可过关；若在黎明前斩杀先驱，还能得到北墙誓物。"],
	["举钟约一秒半后，它会让附近的爬尸加速，持续五秒。","看见举钟就切入挥剑。钟声响起前打断它，围栏前的敌群便得不到加速。"]
]
var campaign
var overlay: Control
var kind := -1
var browsing := false
var replay := false
var enabled := false
var route_kind := ""
var prior_health := 0.
var night_seen := {}
var backlog: Array[int] = []

func setup(c) -> void:
	campaign = c
	enabled = DisplayServer.get_name() != "headless" or "--test-guide" in OS.get_cmdline_user_args()
	if not enabled: return
	if not seen("oath"):
		open_story(false)
	update_route()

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
	story.open(campaign.current)

func escape() -> void:
	if not overlay is Prologue: close_entry()

func seen(key: String) -> bool:
	return campaign.legacy.journal.has(key)

func remember(key: String) -> void:
	if not seen(key):
		campaign.legacy.journal[key] = true
		campaign.legacy.save()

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
	remember("oath")
	campaign.world.set_prologue_open(false)
	update_route()
	if replay:
		replay = false
		campaign._open_settings()

func update_route() -> void:
	if not enabled: return
	var c = campaign
	var goal := ""
	if seen("oath") and not seen("fence") and c.active == 0 and c.run.cycle == 1 and not c.current.night and not c.current.ended and not c.next_camp and not c.failed and c.current.combat.towers[0].level == 0:
		goal = "bone" if c.works[0].caches[1].available and c.run.bone < 8 else "fence"
	if goal == route_kind: return
	route_kind = goal
	var point := Vector3.INF
	var title := ""
	if goal == "bone":
		point = c.works[0].caches[1].node.global_position
		title = "拾起断剑旁的散骨  ·  E"
	elif goal == "fence":
		point = c.current.floor_at(c.current.slot_points[0])
		title = "修好西路骨围栏  ·  长按 E"
	c.world.trail_guide.set_lesson(point,title)

func repaired(index: int) -> void:
	if not enabled or campaign.active != 0: return
	var row: Array = campaign.current.manifest.sites[index]
	if index == 0:
		remember("fence")
	update_route()
	campaign.announce(str(row[3])+"已修好  ·  "+str(campaign.current.manifest.uses[row[0]]))

func night_started() -> void:
	night_seen.clear()
	backlog.clear()
	prior_health = campaign.current.combat.player_hp
	update_route()
	var west_road: bool = campaign.current.teaching_watch()
	if enabled and not seen("fire"):
		remember("fire")
		var title := "守住营火"
		var instruction := "回到营火旁按 Q，用余烬添火补油。"
		if west_road:
			title = "西路来敌"
			var fence = campaign.current.combat.towers[0]
			instruction = "守在骨围栏旁，等爬尸被拦住再挥剑。" if fence.level > 0 and fence.health > 0. else "骨围栏还有缺口，到西路用剑迎敌。"
		campaign.notice(title,instruction+"火灭即失守，撑到天亮就过关。","burn")
	else:
		campaign.announce("西路有动静 · 去断剑围栏迎敌" if west_road else "入夜 · 守住营火直到天亮")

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
		if foe.removed or night_seen.has(foe.kind) or foe.age < .25: continue
		var point: Vector3 = f.floor_at(foe.position,.7)
		if not campaign.world.camera.is_position_in_frustum(point): continue
		if foe.kind == Enemy.SHADE and not foe.lit:
			if not seen("oil"):
				remember("oil")
				campaign.notice("暗处有脚步","用鼠标转动提灯，F 开关灯光。留意右下角的灯油，回营按 Q 可以补充。","shadow")
			continue
		night_seen[foe.kind] = true
		if not seen("foe/%d"%foe.kind): backlog.append(foe.kind)
		else: campaign.announce("来敌  ·  "+str(Enemy.NAMES[foe.kind]))
	if not backlog.is_empty(): show_entry(backlog.pop_front(),false)

func open_book() -> void:
	var first := -1
	for i in ENTRIES.size():
		if seen("foe/%d"%i):
			first = i
			break
	show_entry(first,true)

func show_entry(index: int, review: bool) -> void:
	kind = index
	browsing = review
	var dossier := preload("res://scripts/valley/VigilDossier.gd").new()
	mount(dossier)
	dossier.open(self,index,review)
	if not review: campaign.current.play_cue("rite")

func turn(index: int) -> void:
	dismiss()
	show_entry(index,true)

func close_entry() -> void:
	if not browsing and kind >= 0: remember("foe/%d"%kind)
	dismiss()
	kind = -1
	if browsing: campaign._open_settings()
	browsing = false
