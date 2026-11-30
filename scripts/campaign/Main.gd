extends Node

const Atlas = preload("res://scripts/campaign/AtlasUI.gd")
const Route = preload("res://scripts/campaign/Route.gd")
const WorldMap = preload("res://scenes/main/WorldMap.tscn")
const MapScreen = preload("res://scripts/campaign/WorldMap.gd")
const VALLEY := "res://scenes/levels/Level01_FallenKing.tscn"
const BATTLE := "res://scenes/levels/BaseBattleLevel.tscn"
const FORGE := "res://scenes/ui/OathForgeUI.tscn"

var screen: Node
var modal: CanvasLayer
var modal_cancel: Callable
var modal_return_focus: Control
var map_focus_behavior := Control.FOCUS_BEHAVIOR_INHERITED

func _ready() -> void:
	if RunState.nodes.is_empty():
		RunState.start_new()
	show_map()

func show_map() -> void:
	var map = WorldMap.instantiate()
	set_screen(map)
	map.node_requested.connect(open_node)
	map.new_run_requested.connect(confirm_restart)
	map.records_requested.connect(show_records)
	map.settings_requested.connect(show_settings)
	map.configure(RunState)

func set_screen(scene: Node) -> void:
	close_modal(false)
	if is_instance_valid(screen):
		remove_child(screen)
		screen.queue_free()
	screen = scene
	add_child(scene)

func open_node(id: int) -> void:
	if not RunState.begin_node(id):
		return
	var site := RunState.get_node_data(id)
	match int(site.kind):
		Route.Kind.BATTLE, Route.Kind.ELITE, Route.Kind.BOSS:
			open_battle(site)
		Route.Kind.CAMP:
			show_camp()
		Route.Kind.ALTAR:
			open_forge("", true, finish_node)
		Route.Kind.EVENT:
			show_encounter(site.event)

func open_battle(site: Dictionary) -> void:
	var level := load(VALLEY if site.zone == 0 else BATTLE) as PackedScene
	var battle = level.instantiate()
	battle.biome = site.zone
	battle.elite = site.kind == Route.Kind.ELITE
	battle.boss = site.kind == Route.Kind.BOSS
	RunState.prepare_battle()
	battle.completed.connect(battle_finished.bind(battle), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	if battle.has_signal(&"return_requested"):
		battle.return_requested.connect(return_from_battle.bind(battle), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	set_screen(battle)

func return_from_battle(battle: Node) -> void:
	if screen == battle:
		RunState.abandon_node()
		show_map()

func battle_finished(won: bool, battle: Node) -> void:
	if screen != battle:
		return
	var site := RunState.get_node_data(RunState.active_node)
	if not won:
		RunState.abandon_node()
		show_map()
		show_defeat(site.id)
		return
	var health = battle.get("fire_hp")
	var reward := RunState.settle_battle(float(health) if health != null else RunState.fire_start, site.kind == Route.Kind.ELITE)
	var first := RunState.cycle == 1 and RunState.victories == 1
	var boss: bool = site.kind == Route.Kind.BOSS
	var after: Callable = finish_cycle if boss else finish_node
	if not reward.is_empty():
		show_map()
		var panel := make_modal("守夜遗物", reward, RunState.RELICS[reward])
		Atlas.button(panel, "继续铸誓", Rect2(72, 279, 405, 48), func(): open_forge("", false, after), true)
	else:
		open_forge("SWORE" if first else "", false, after)

func open_forge(force_id: String, reroll: bool, after: Callable) -> void:
	var forge_scene := load(FORGE) as PackedScene
	var forge = forge_scene.instantiate()
	forge.chosen.connect(oath_chosen.bind(after), CONNECT_ONE_SHOT)
	set_screen(forge)
	forge.configure(RunState, force_id, reroll)

func oath_chosen(id: String, after: Callable) -> void:
	RunState.add_oath(id)
	after.call_deferred()

func finish_node() -> void:
	RunState.complete_node()
	show_map()

func finish_cycle() -> void:
	finish_node()
	var panel := make_modal("黑曜长墙", "黎明照上极北", "永夜先驱已倒下。踏入下一轮时将保留誓言、蓝图与遗物，前方道路重新展开，永夜怪物也会变强。")
	Atlas.button(panel, "进入永夜轮回 %d" % (RunState.cycle + 1), Rect2(72, 257, 405, 48), next_cycle, true)
	Atlas.button(panel, "重新开始", Rect2(72, 321, 405, 44), restart)

func next_cycle() -> void:
	RunState.start_next_cycle()
	show_map()

func show_camp() -> void:
	var panel := make_modal("余烬营地", "在石檐下歇一夜", "下场守夜的基准火势为 %d/100。添柴可以补回四十点，或重铸一张蓝图。" % roundi(RunState.fire_start))
	Atlas.button(panel, "添柴休整 · 火势 +40", Rect2(72, 247, 405, 45), rest_at_camp, true)
	Atlas.button(panel, "挑选要重铸的蓝图", Rect2(72, 310, 405, 45), show_blueprints)

func rest_at_camp() -> void:
	RunState.rest_fire()
	finish_node()

func show_blueprints(back_action: Callable = show_camp, cost_embers := 0) -> void:
	var subtitle := "初次建造将直接从蓝图等级开始。蓝图最高可升到三级，并可带入下轮。"
	if cost_embers > 0:
		subtitle = "消耗 %d 余烬重燃锻炉，任选一张未满级蓝图升级（可带入下轮）。" % cost_embers
	var panel := make_modal("重铸蓝图", "挑选一项工事", subtitle, back_action)
	var index := 0
	for kind in RunState.TOWERS:
		var prior: int = RunState.blueprints.get(kind, 1)
		var caption := "%s  ·  Lv.%d → Lv.%d" % [RunState.TOWERS[kind], prior, prior + 1]
		if prior >= 3:
			caption = "%s  ·  已达三级" % RunState.TOWERS[kind]
		var button := Atlas.button(panel, caption, Rect2(26 + (index % 2) * 252, 225 + floori(index / 2.0) * 58, 244, 42), upgrade_at_camp.bind(kind, cost_embers), false, 15)
		button.disabled = prior >= 3 or RunState.embers < cost_embers
		index += 1
	Atlas.button(panel, "返回", Rect2(72, 347, 405, 39), back_action)

func upgrade_at_camp(kind: String, cost_embers := 0) -> void:
	if cost_embers > 0 and not RunState.spend_embers(cost_embers):
		return
	if RunState.upgrade_blueprint(kind):
		finish_node()

func show_encounter(kind: int) -> void:
	match kind % 6:
		0:
			var panel := make_modal("夜话奇遇", "冻僵的逃兵", "石槛背后坐着一个冻僵的逃兵。他想借提灯火油撑到黎明，也愿替你守一晚的烽火。")
			Atlas.button(panel, "分出 30% 提灯油 · 下战获得助战", Rect2(42, 243, 465, 49), shelter_deserter, true)
			Atlas.button(panel, "夺走他的干粮 · 余烬 +60", Rect2(42, 307, 465, 49), take_supplies)
		1:
			var panel := make_modal("夜话奇遇", "巨骨低语", "一道裂纹从巨剑锋刃钻进骸骨。触碰它将唤来一枚史诗铭文，也会令下战敌人移速增加 15%。")
			var accept := Atlas.button(panel, "触碰剑痕 · 领受史诗铭文", Rect2(42, 243, 465, 49), listen_to_bones, true)
			accept.disabled = OathDatabase.epic_unowned(RunState.oaths).is_empty()
			Atlas.button(panel, "离开骸骨", Rect2(42, 307, 465, 49), finish_node)
		2:
			var panel := make_modal("夜话奇遇", "断路铁匠铺", "坍塌的铁匠棚里炉火早冷，铁砧旁却还留着半箱淬火骨钉与一把未开刃的短斧。")
			var reforge := Atlas.button(panel, "耗 30 余烬重燃锻炉 · 升级一张蓝图", Rect2(42, 243, 465, 49),
				func(): show_blueprints(show_encounter.bind(2), 30), true)
			reforge.disabled = RunState.embers < 30 or not RunState.has_upgradeable_blueprint()
			Atlas.button(panel, "拆走铁架与残骨 · 骨材 +32", Rect2(42, 307, 465, 49), salvage_smithy)
		3:
			var panel := make_modal("夜话奇遇", "盲眼守灯人", "石阶尽头坐着一名失明的老守灯人，怀中护着一枚微温的旧遗物，只求借一簇火种暖手。")
			var trade := Atlas.button(panel, "分出 20 点基准火势 · 换取一枚守夜遗物", Rect2(42, 243, 465, 49), trade_with_keeper, true)
			trade.disabled = RunState.fire_start <= 40.0 or not RunState.has_unowned_relic()
			Atlas.button(panel, "与他共守片刻 · 火势 +20、余烬 +25", Rect2(42, 307, 465, 49), rest_with_keeper)
		4:
			var panel := make_modal("夜话奇遇", "无名篝火冢", "风雪掩埋了前代守夜人的骨灰堆，焦黑木牌下压着残缺的铭文与一壶封蜡灯油。")
			Atlas.button(panel, "倾出 40% 提灯油引燃旧冢 · 立刻铸誓", Rect2(42, 243, 465, 49), kindle_cairn, true)
			Atlas.button(panel, "收起封蜡灯油与余烬 · 油量回满、余烬 +35", Rect2(42, 307, 465, 49), collect_cairn_oil)
		_:
			var panel := make_modal("夜话奇遇", "极北商旅残车", "翻覆的雪橇卡在岩缝间，暗处传来低嚎。抢搬整箱军械可满载而归，但动静会引来更快的追兵。")
			Atlas.button(panel, "搬空军械箱 · 余烬 +55、骨材 +40（下战敌速 +15%）", Rect2(42, 243, 465, 49), raid_caravan, true)
			Atlas.button(panel, "只取轻便火油柴薪 · 火势 +25、骨材 +15", Rect2(42, 307, 465, 49), skim_caravan)

func shelter_deserter() -> void:
	RunState.ally = true
	RunState.oil_start = 70.0
	finish_node()

func take_supplies() -> void:
	RunState.embers += 60
	finish_node()

func listen_to_bones() -> void:
	var choices := OathDatabase.epic_unowned(RunState.oaths)
	if not choices.is_empty():
		var id: String = choices[0]
		RunState.speed_bonus = 0.15
		open_forge(id, false, finish_node)

func salvage_smithy() -> void:
	RunState.bone += 32
	finish_node()

func trade_with_keeper() -> void:
	var gained := RunState.grant_next_relic()
	if gained.is_empty():
		finish_node()
		return
	RunState.fire_start = maxf(30.0, RunState.fire_start - 20.0)
	var panel := make_modal("守夜遗物", gained, RunState.RELICS[gained])
	Atlas.button(panel, "收下遗物", Rect2(72, 279, 405, 48), finish_node, true)

func rest_with_keeper() -> void:
	RunState.fire_start = minf(100.0, RunState.fire_start + 20.0)
	RunState.embers += 25
	finish_node()

func kindle_cairn() -> void:
	RunState.oil_start = maxf(40.0, RunState.oil_start - 40.0)
	open_forge("", false, finish_node)

func collect_cairn_oil() -> void:
	RunState.oil_start = 100.0
	RunState.embers += 35
	finish_node()

func raid_caravan() -> void:
	RunState.embers += 55
	RunState.bone += 40
	RunState.speed_bonus = maxf(RunState.speed_bonus, 0.15)
	finish_node()

func skim_caravan() -> void:
	RunState.fire_start = minf(100.0, RunState.fire_start + 25.0)
	RunState.bone += 15
	finish_node()

func confirm_restart() -> void:
	if RunState.visited.is_empty():
		restart()
		return
	var panel := make_modal("烽火路线", "重开这一程？", "开始新的巡夜将清空本轮誓言、行囊与道路进度。", close_modal)
	Atlas.button(panel, "重开巡夜", Rect2(72, 249, 405, 47), restart, true)
	Atlas.button(panel, "继续当前巡夜", Rect2(72, 315, 405, 43), close_modal).grab_focus.call_deferred()

func restart() -> void:
	RunState.start_new()
	show_map()

func show_defeat(id: int) -> void:
	var panel := make_modal("守夜结束", "这处火种熄灭了", "这轮共守成 %d 场夜战。可以回到这场开始时的状态，或返回行图改选前路。" % RunState.victories, close_modal)
	Atlas.button(panel, "重试本场", Rect2(72, 222, 405, 44), open_node.bind(id), true)
	Atlas.button(panel, "返回行图", Rect2(72, 278, 405, 44), close_modal)
	Atlas.button(panel, "重新开始", Rect2(72, 334, 405, 44), restart)

func show_records() -> void:
	var panel := make_modal("守夜人的行囊", "誓言与行囊", "", close_modal)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(28, 103)
	scroll.size = Vector2(492, 235)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var entries := VBoxContainer.new()
	entries.add_theme_constant_override("separation", 9)
	scroll.add_child(entries)
	add_record(entries, "已铸誓言", Atlas.GOLD)
	if RunState.oaths.is_empty():
		add_record(entries, "首次守夜胜利后可改字铸誓。")
	for id in RunState.oaths:
		var oath := OathDatabase.get_oath(id)
		if not oath.is_empty():
			add_record(entries, "%s → %s  ·  %s\n%s" % [oath.base, id, oath.title, oath.effect])
	add_record(entries, "初建蓝图", Atlas.GOLD)
	var towers: Array[String] = []
	for kind in RunState.TOWERS:
		towers.append("%s Lv.%d" % [RunState.TOWERS[kind], RunState.blueprints.get(kind, 1)])
	add_record(entries, "   ·   ".join(towers))
	add_record(entries, "守夜遗物", Atlas.GOLD)
	if RunState.relics.is_empty():
		add_record(entries, "击败精英后可获得遗物。")
	for relic in RunState.relics:
		add_record(entries, "%s  ·  %s" % [relic, RunState.RELICS[relic]])
	Atlas.button(panel, "返回大陆", Rect2(72, 352, 405, 38), close_modal)

func add_record(parent: Control, text: String, color: Color = Atlas.CREAM) -> void:
	var entry := Atlas.label(parent, text, Rect2(0, 0, 467, 20), 16, color)
	entry.custom_minimum_size.x = 467

func show_settings() -> void:
	var panel := make_modal("守夜手册", "操控与设置", "", close_modal, Rect2(320, 126, 640, 548))
	Atlas.label(panel, "音量调节", Rect2(30, 110, 580, 24), 16, Atlas.GOLD, true)
	add_volume_slider(panel, "总音量", "master", RunState.master_volume, 140)
	add_volume_slider(panel, "环境氛围", "ambience", RunState.ambience_volume, 178)
	add_volume_slider(panel, "战斗音效", "sfx", RunState.sfx_volume, 216)
	Atlas.fill(panel, Rect2(30, 260, 580, 1), Atlas.EDGE)
	Atlas.label(panel, "按键与核心机制", Rect2(30, 272, 580, 24), 16, Atlas.GOLD, true)
	var left_keys := "WASD  移动守夜人\n左键  轻击 / 长按蓄力重击\nShift  冲刺闪避\nE  建造 / 修缮 / 添火 / 采集"
	var right_keys := "Q  营火整备\nF  开关提灯（显露影潜者）\nR  操控吊桥   ·   Tab  路线\nEnter  提前迎夜   ·   Esc  暂停"
	Atlas.label(panel, left_keys, Rect2(30, 304, 282, 112), 15, Atlas.CREAM)
	Atlas.label(panel, right_keys, Rect2(326, 304, 284, 112), 15, Atlas.CREAM)
	var loop_note := Atlas.label(panel, "核心循环：黄昏收集余烬与骨材、修缮工事并添柴；深夜守住篝火击退暗影；\n破晓后通过「改字铸誓」强化流派，向极北黑曜长墙进发。",
		Rect2(30, 416, 580, 56), 14, Atlas.MUTED)
	loop_note.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	Atlas.button(panel, "返回行图", Rect2(117, 482, 406, 46), close_modal, true, 18)

func add_volume_slider(panel: Control, caption: String, channel: String, initial: float, y: float) -> void:
	Atlas.label(panel, caption, Rect2(30, y + 2, 92, 26), 15, Atlas.CREAM, true)
	var slider := HSlider.new()
	slider.position = Vector2(128, y + 6)
	slider.size = Vector2(400, 20)
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 5.0
	slider.value = roundf(initial * 100.0)
	Atlas.style_slider(slider)
	panel.add_child(slider)
	var readout := Atlas.label(panel, "%d%%" % roundi(slider.value), Rect2(540, y + 2, 70, 26), 15, Atlas.GOLD)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(v: float):
		RunState.set_volume(channel, v / 100.0)
		readout.text = "%d%%" % roundi(v))

func make_modal(tag: String, title: String, description: String, cancel := Callable(),
		bounds := Rect2(365, 192, 550, 416)) -> Panel:
	var prior := modal_return_focus if is_instance_valid(modal) else get_viewport().gui_get_focus_owner()
	close_modal(false)
	if screen is MapScreen:
		map_focus_behavior = screen.focus_behavior_recursive
		if is_instance_valid(prior) and screen.is_ancestor_of(prior):
			modal_return_focus = prior
			prior.release_focus()
		screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		screen.set_chart_input_enabled(false)
	modal_cancel = cancel
	modal = CanvasLayer.new()
	modal.layer = 30
	add_child(modal)
	var curtain := ColorRect.new()
	curtain.size = Vector2(1280, 800)
	curtain.color = Color("#080f10ae")
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.add_child(curtain)
	var panel := Atlas.panel(curtain, bounds, Color("#15201e"), Color("#ad966e"))
	var inner_w := bounds.size.x - 54.0
	Atlas.fill(panel, Rect2(27, 96, inner_w, 1), Atlas.EDGE)
	Atlas.label(panel, tag, Rect2(27, 21, inner_w, 23), 15, Atlas.GOLD, true)
	Atlas.label(panel, title, Rect2(27, 44, inner_w, 48), 36, Atlas.CREAM, true, true)
	if not description.is_empty():
		var body := Atlas.label(panel, description, Rect2(27, 124, inner_w, 94), 18, Atlas.MUTED)
		body.size = Vector2(inner_w, 94)
	focus_modal.call_deferred(modal)
	return panel

func focus_modal(overlay: CanvasLayer) -> void:
	if not is_instance_valid(overlay) or overlay != modal:
		return
	var choices: Array[Button] = []
	for button: Button in overlay.find_children("*", "Button", true, false):
		if not button.disabled and button.is_visible_in_tree():
			choices.append(button)
	for index in choices.size():
		var button := choices[index]
		button.focus_next = button.get_path_to(choices[(index + 1) % choices.size()])
		button.focus_previous = button.get_path_to(choices[posmod(index - 1, choices.size())])
	if not choices.is_empty():
		choices[0].grab_focus()

func _input(event: InputEvent) -> void:
	if is_instance_valid(modal) and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if modal_cancel.is_valid():
			modal_cancel.call()

func close_modal(restore_focus := true) -> void:
	if is_instance_valid(modal):
		remove_child(modal)
		modal.queue_free()
		if screen is MapScreen:
			screen.focus_behavior_recursive = map_focus_behavior
			screen.set_chart_input_enabled(true)
			if restore_focus and is_instance_valid(modal_return_focus):
				modal_return_focus.grab_focus()
		modal = null
	modal_return_focus = null
	modal_cancel = Callable()
