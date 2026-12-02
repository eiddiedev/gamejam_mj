extends Control

const Atlas := preload("res://scripts/campaign/AtlasUI.gd")
const GOLD := Color("#edc27d")
const PAPER := Color("#fff2da")
const MOON := Color("#bed7ef")
var phase_text: Label
var chapter: Label
var emblem: Control
var health: ProgressBar
var oil: ProgressBar
var hearth: ProgressBar
var inventory: Label
var rank: Label
var note: Panel
var bulletin: Panel
var headline: Label
var dispatch: Label
var guide_plate: Panel
var guide_label: Label
var boss_plate: Panel
var boss_label: Label
var boss_bar: ProgressBar
var local_callout: Panel
var local_callout_label: Label
var prologue_plate: Panel
var prologue_title: Label
var prologue_body: Label
var epilogue_plate: Panel
var epilogue_title: Label
var epilogue_body: Label
var epilogue_meta: Label
var epilogue_btn: Button
var epilogue_mode := ""
var feedback: Label
var work_bar: ProgressBar
var brief: Label
var prompt: Label
var moonlit := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var clock := plate(Control.PRESET_CENTER_TOP,Rect2(-146,12,292,80))
	emblem = Control.new()
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem.position = Vector2(42,36)
	clock.add_child(emblem)
	emblem.draw.connect(draw_emblem)
	phase_text = Atlas.label(clock,"",Rect2(78,8,208,35),25,PAPER,true,true)
	chapter = Atlas.label(clock,"",Rect2(79,44,205,24),14,Atlas.MUTED)
	hearth = gauge(clock,"营火",Rect2(22,69,248,4),Color("#ffae51"))
	var watcher := Control.new()
	watcher.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(watcher)
	watcher.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	watcher.offset_left = -220
	watcher.offset_right = -28
	watcher.offset_top = -106
	watcher.offset_bottom = -26
	health = gauge(watcher,"生命",Rect2(0,26,192,9),Color("#cf5851"))
	oil = gauge(watcher,"灯油",Rect2(0,68,192,7),Color("#87b8c6"))
	var pack := plate(Control.PRESET_BOTTOM_LEFT,Rect2(20,-54,164,34))
	inventory = Atlas.label(pack,"",Rect2(10,5,144,24),14,PAPER,true)
	inventory.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inventory.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rank = Atlas.label(self,"",Rect2(),13,PAPER,true)
	rank.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	rank.offset_left = 24
	rank.offset_right = 186
	rank.offset_top = -80
	rank.offset_bottom = -58
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	outline(rank)
	feedback = Atlas.label(self,"",Rect2(),15,PAPER,true)
	feedback.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	feedback.offset_left = -460
	feedback.offset_right = 460
	feedback.offset_top = 93
	feedback.offset_bottom = 142
	feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outline(feedback)
	bulletin = plate(Control.PRESET_CENTER_TOP,Rect2(-294,103,588,92))
	headline = Atlas.label(bulletin,"",Rect2(15,6,558,36),25,GOLD,true,true)
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dispatch = Atlas.label(bulletin,"",Rect2(25,46,538,43),16,PAPER)
	dispatch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bulletin.hide()
	guide_plate = plate(Control.PRESET_CENTER_TOP,Rect2(-340,148,680,36))
	guide_plate.hide()
	guide_label = Atlas.label(guide_plate,"",Rect2(16,4,648,28),14,GOLD,true)
	guide_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boss_plate = plate(Control.PRESET_CENTER_TOP,Rect2(-220,138,440,46))
	boss_plate.hide()
	boss_label = Atlas.label(boss_plate,"",Rect2(14,4,412,22),15,Color("#ffd296"),true)
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_bar = gauge(boss_plate,"",Rect2(18,32,404,7),Color("#d9574a"))
	local_callout = Panel.new()
	local_callout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	local_callout.size = Vector2(280, 34)
	var callout_style := Atlas.InkPlate.new()
	callout_style.fill = Color("#241514f0")
	callout_style.accent = Color("#f09a78")
	callout_style.chamfer = 6.0
	local_callout.add_theme_stylebox_override("panel", callout_style)
	add_child(local_callout)
	local_callout_label = Atlas.label(local_callout, "", Rect2(10, 4, 260, 26), 14, Color("#ffd8c4"), true)
	local_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	local_callout_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	local_callout.hide()
	prologue_plate = plate(Control.PRESET_CENTER_TOP, Rect2(-330, 184, 660, 122))
	prologue_plate.hide()
	prologue_title = Atlas.label(prologue_plate, "THE LONG WATCH · 西路接火", Rect2(22, 10, 616, 26), 17, GOLD, true)
	prologue_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prologue_body = Atlas.label(prologue_plate,
		"巨人战争结束三百年后，长夜逼近北方山口，河谷里的烽火一座接一座熄灭。\n父亲守了西路很多年——往常每晚他点起烽火，山脊上的北墙就会亮灯回应。\n今夜你接替父亲点起烽火，北墙却一片漆黑。提灯北上重燃八座烽台，直到北墙再度回应。",
		Rect2(22, 40, 616, 74), 14, PAPER)
	prologue_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	epilogue_plate = plate(Control.PRESET_CENTER, Rect2(-320, -150, 640, 286))
	epilogue_plate.mouse_filter = Control.MOUSE_FILTER_STOP
	epilogue_plate.hide()
	epilogue_title = Atlas.label(epilogue_plate, "", Rect2(28, 18, 584, 40), 26, GOLD, true, true)
	epilogue_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	epilogue_body = Atlas.label(epilogue_plate, "", Rect2(30, 66, 580, 118), 15, PAPER)
	epilogue_meta = Atlas.label(epilogue_plate, "", Rect2(30, 188, 580, 26), 13, Atlas.MUTED)
	epilogue_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	epilogue_btn = Atlas.button(epilogue_plate, "继续（Enter）", Rect2(140, 224, 360, 44), _on_epilogue_pressed, true, 16)
	note = plate(Control.PRESET_CENTER_BOTTOM,Rect2(-310,-94,620,62))
	note.hide()
	prompt = Atlas.label(note,"",Rect2(18,4,584,30),16,GOLD,true)
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brief = Atlas.label(note,"",Rect2(18,34,584,58),14,PAPER)
	brief.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brief.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	work_bar = gauge(note,"",Rect2(18,54,584,3),GOLD)

func set_notice(title: String, body: String) -> void:
	headline.text = title
	dispatch.text = body

func outline(label: Label) -> void:
	label.add_theme_color_override("font_outline_color",Color("#17201f"))
	label.add_theme_constant_override("outline_size",4)

func plate(preset: Control.LayoutPreset, bounds: Rect2) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	panel.set_anchors_and_offsets_preset(preset)
	panel.offset_left = bounds.position.x
	panel.offset_top = bounds.position.y
	panel.offset_right = bounds.end.x
	panel.offset_bottom = bounds.end.y
	var ink := Atlas.InkPlate.new()
	ink.fill = Color("#201810ab")
	ink.accent = Color("#a99064")
	ink.chamfer = 9
	panel.add_theme_stylebox_override("panel",ink)
	panel.add_child(Atlas.Folio.new())
	return panel

func gauge(panel: Control,title: String,bounds: Rect2,color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	panel.add_child(bar)
	bar.position = bounds.position
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for style in ["background","fill"]:
		var paint := StyleBoxFlat.new()
		paint.bg_color = color if style == "fill" else Color("#46504c")
		bar.add_theme_stylebox_override(style,paint)
	bar.size = bounds.size
	if title in ["生命","灯油"]:
		var label := Atlas.label(bar,title,Rect2(0,-25,bounds.size.x,23),15,PAPER,true)
		label.name = "Readout"
		outline(label)
		var frame := Panel.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(frame)
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var rim := StyleBoxFlat.new()
		rim.draw_center = false
		rim.set_border_width_all(1)
		rim.border_color = GOLD
		frame.add_theme_stylebox_override("panel",rim)
	return bar

func draw_emblem() -> void:
	var ink := MOON if moonlit else GOLD
	emblem.draw_arc(Vector2.ZERO,23,0,TAU,64,Color("#8f7954"),1,true)
	if moonlit:
		var crescent := PackedVector2Array()
		for i in 33:
			var t := float(i)*PI/32.
			crescent.append(Vector2(-sin(t)*14.,-cos(t)*14.))
		for i in range(32,-1,-1):
			var t := float(i)*PI/32.
			crescent.append(Vector2(-sin(t)*5.,-cos(t)*14.))
		crescent.remove_at(33)
		crescent.resize(crescent.size()-1)
		emblem.draw_colored_polygon(crescent,ink)
		emblem.draw_circle(Vector2(8,-5),1.8,ink,true,-1,true)
	else:
		emblem.draw_circle(Vector2.ZERO,7.5,ink,true,-1,true)
		for i in 12:
			var ray := Vector2.from_angle(TAU*i/12.)
			emblem.draw_line(ray*11.,ray*(17. if i%3==0 else 15.),ink,1.6,true)

func _on_epilogue_pressed() -> void:
	if not is_inside_tree():
		return
	var parent_hud := get_parent()
	if parent_hud and parent_hud.get_parent() and parent_hud.get_parent().get("campaign") != null:
		var camp = parent_hud.get_parent().campaign
		if camp.finished:
			camp.continue_cycle()
		elif camp.failed:
			camp.retry()

func refresh(field: Node2D,mode: String,status: String,action: String,night_number: int,marching: bool,opened: bool,notice: String,progress: float,guide_text := "",prologue_alpha := 0.0) -> void:
	if moonlit != field.night:
		moonlit = field.night
		emblem.queue_redraw()
	phase_text.text = mode
	chapter.text = "第%d夜  ·  营火 %d/100" % [night_number,ceili(field.fire_hp)]
	if marching:
		chapter.text = "返回营地" if opened else "前方营火未燃"
	hearth.visible = not marching
	hearth.value = field.fire_hp
	health.max_value = field.combat.player_hp_max
	health.value = field.combat.player_hp
	health.get_node("Readout").text = "生命     %d / %d" % [ceili(health.value),ceili(health.max_value)]
	oil.value = field.oil
	oil.get_node("Readout").text = "灯油     %d / 100" % ceili(oil.value)
	inventory.text = "余烬  %d     骨材  %d" % [field.run.embers,field.run.bone]
	var legacy = field.stage.campaign.legacy
	rank.text = "经验　%d / %d" % [legacy.xp, legacy.threshold()] if field.night else ""
	feedback.text = notice
	feedback.visible = not notice.is_empty() and not bulletin.visible
	guide_label.text = guide_text
	guide_plate.visible = not guide_text.is_empty() and not bulletin.visible
	if guide_plate.visible:
		var tall_guide := guide_text.length() > 42
		guide_plate.offset_bottom = 200 if tall_guide else 184
		guide_label.size = Vector2(648, 44 if tall_guide else 28)
	var active_boss = null
	if field.night and field.combat != null:
		for foe in field.combat.enemies:
			if not foe.removed and not foe.boss_title.is_empty():
				active_boss = foe
				break
	if active_boss != null:
		boss_plate.visible = not bulletin.visible
		boss_label.text = "%s  (%d / %d)" % [active_boss.boss_title, ceili(active_boss.health), ceili(active_boss.max_health)]
		boss_bar.max_value = active_boss.max_health
		boss_bar.value = active_boss.health
		guide_plate.hide()
	else:
		boss_plate.hide()
	var camp = field.stage.campaign
	prologue_plate.visible = prologue_alpha > 0.01 and not field.night and not camp.failed and not camp.finished and not marching
	if prologue_plate.visible:
		prologue_plate.modulate.a = clampf(prologue_alpha, 0.0, 1.0)
		prologue_plate.offset_top = (guide_plate.offset_bottom + 10.0) if guide_plate.visible else 142.0
		prologue_plate.offset_bottom = prologue_plate.offset_top + 122.0
		feedback.hide()
	if camp.finished or camp.failed:
		var target_mode: String = "victory" if camp.finished else "defeat"
		if epilogue_mode != target_mode:
			epilogue_mode = target_mode
			if camp.finished:
				epilogue_title.text = "破晓终局 · 北墙亮灯回应"
				epilogue_body.text = "极北山脊上的北墙主烽火终于再度冲破寒雾，向南谷西路遥遥亮起回应的火光，三百年的亡者执念随晨风消散。\n双像高桥、水门环堡与南岸运河城邦次第燃起炊烟——父亲守望多年的那束北墙回光，终于由你亲手点亮。"
				epilogue_btn.text = "开启下一轮永夜巡守（Enter）"
			else:
				epilogue_title.text = "烽火暂熄 · 后继者接灯"
				epilogue_body.text = "寒雾吞没了这座烽台最后的余温，但父辈与你刻在石堡与提灯上的剑路并未断绝。\n后继守夜人已在西路十字路口拾起那盏黄铜提灯与全部传承本领，再度向北墙启程。"
				epilogue_btn.text = "后继者接灯重发（Enter）"
		epilogue_meta.text = "第 %d 轮远征  ·  已铸誓言 %d  ·  随身遗物 %d  ·  已习得永久本领 %d 项" % [
			int(field.run.cycle), field.run.oaths.size(), field.run.relics.size(), int(legacy.learned)]
		epilogue_plate.show()
	else:
		epilogue_mode = ""
		epilogue_plate.hide()
	note.visible = not action.is_empty() and not camp.finished and not camp.failed
	work_bar.visible = progress >= 0.
	work_bar.value = progress * 100.
	var details := not status.is_empty() or work_bar.visible
	var tall_detail := status.length() > 36
	note.offset_top = (-120 if tall_detail else -96) if details else -70
	note.offset_bottom = -28
	prompt.offset_top = 4
	brief.visible = not status.is_empty()
	brief.text = status
	brief.size = Vector2(584, 58 if tall_detail else 30)
	prompt.text = action.replace("\n","    ")

func update_local_callout(screen_pos: Vector2, text: String, visible_now: bool) -> void:
	if not visible_now or text.is_empty():
		local_callout.hide()
		return
	local_callout_label.text = text
	var measured := Atlas.HEADER.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var w := clampf(measured + 36.0, 148.0, 380.0)
	local_callout.size = Vector2(w, 34.0)
	local_callout_label.size = Vector2(w - 20.0, 26.0)
	var vp := get_viewport_rect().size
	var clamped := Vector2(
		clampf(screen_pos.x + 26.0, 14.0, maxf(14.0, vp.x - w - 14.0)),
		clampf(screen_pos.y - 42.0, 96.0, maxf(96.0, vp.y - 156.0)))
	local_callout.position = clamped
	local_callout.show()
