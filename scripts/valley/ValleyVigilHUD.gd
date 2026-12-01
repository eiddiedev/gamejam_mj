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
var guide_plate: Panel
var guide_label: Label
var boss_plate: Panel
var boss_label: Label
var boss_bar: ProgressBar
var local_callout: Panel
var local_callout_label: Label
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
	feedback.offset_left = -380
	feedback.offset_right = 380
	feedback.offset_top = 96
	feedback.offset_bottom = 124
	feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outline(feedback)
	guide_plate = plate(Control.PRESET_CENTER_TOP,Rect2(-340,126,680,36))
	guide_plate.hide()
	guide_label = Atlas.label(guide_plate,"",Rect2(16,4,648,28),14,GOLD,true)
	guide_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boss_plate = plate(Control.PRESET_CENTER_TOP,Rect2(-220,126,440,46))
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
	note = plate(Control.PRESET_CENTER_BOTTOM,Rect2(-310,-94,620,62))
	note.hide()
	prompt = Atlas.label(note,"",Rect2(18,4,584,30),16,GOLD,true)
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brief = Atlas.label(note,"",Rect2(18,34,584,58),14,PAPER)
	brief.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brief.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	work_bar = gauge(note,"",Rect2(18,54,584,3),GOLD)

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
	ink.fill = Color("#16201fed")
	ink.accent = Color("#a99064")
	ink.chamfer = 9
	panel.add_theme_stylebox_override("panel",ink)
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

func refresh(field: Node2D,mode: String,status: String,action: String,night_number: int,marching: bool,opened: bool,notice: String,progress: float,guide_text := "") -> void:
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
	feedback.visible = not notice.is_empty()
	guide_label.text = guide_text
	guide_plate.visible = not guide_text.is_empty()
	if guide_plate.visible:
		var tall_guide := guide_text.length() > 42
		guide_plate.offset_bottom = 178 if tall_guide else 162
		guide_label.size = Vector2(648, 44 if tall_guide else 28)
	var active_boss = null
	if field.night and field.combat != null:
		for foe in field.combat.enemies:
			if not foe.removed and not foe.boss_title.is_empty():
				active_boss = foe
				break
	if active_boss != null:
		boss_plate.show()
		boss_label.text = "%s  (%d / %d)" % [active_boss.boss_title, ceili(active_boss.health), ceili(active_boss.max_health)]
		boss_bar.max_value = active_boss.max_health
		boss_bar.value = active_boss.health
		guide_plate.hide()
	else:
		boss_plate.hide()
	note.visible = not action.is_empty()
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
