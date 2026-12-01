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
	var pack := plate(Control.PRESET_TOP_RIGHT,Rect2(-226,20,204,44))
	inventory = Atlas.label(pack,"",Rect2(14,9,178,27),16,PAPER,true)
	inventory.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank = Atlas.label(self,"",Rect2(),15,PAPER,true)
	rank.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	rank.offset_left = -222
	rank.offset_right = -24
	rank.offset_top = 69
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	feedback = Atlas.label(self,"",Rect2(),15,PAPER,true)
	feedback.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	feedback.offset_left = -300
	feedback.offset_right = 300
	feedback.offset_top = 96
	feedback.offset_bottom = 124
	feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outline(feedback)
	bulletin = plate(Control.PRESET_CENTER_TOP,Rect2(-294,103,588,92))
	headline = Atlas.label(bulletin,"",Rect2(15,6,558,36),25,GOLD,true,true)
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dispatch = Atlas.label(bulletin,"",Rect2(25,46,538,43),16,PAPER)
	dispatch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bulletin.hide()
	note = plate(Control.PRESET_CENTER_BOTTOM,Rect2(-284,-94,568,62))
	note.hide()
	prompt = Atlas.label(note,"",Rect2(16,4,536,30),16,GOLD,true)
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brief = Atlas.label(note,"",Rect2(16,28,536,21),14,PAPER)
	brief.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brief.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	work_bar = gauge(note,"",Rect2(18,54,532,3),GOLD)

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

func refresh(field: Node2D,mode: String,status: String,action: String,night_number: int,marching: bool,opened: bool,notice: String,progress: float) -> void:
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
	note.visible = not action.is_empty()
	work_bar.visible = progress >= 0.
	work_bar.value = progress * 100.
	var details := not status.is_empty() or work_bar.visible
	note.offset_top = -94 if details else -72
	prompt.offset_top = 4
	brief.visible = not status.is_empty()
	brief.text = status
	prompt.text = action.replace("\n","    ")
