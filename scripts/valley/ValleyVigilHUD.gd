extends Control

const Atlas := preload("res://scripts/ui/AtlasUI.gd")
const Lessons := preload("res://scripts/valley/VigilLessons.gd")
const Glyph := preload("res://scripts/valley/VigilLessonGlyph.gd")
const GOLD := Color("#edc27d")
const PAPER := Color("#fff2da")
const MOON := Color("#bed7ef")
const LOW_HEALTH_RATIO := 0.30
var danger_edges: ColorRect
var phase_text: Label
var chapter: Label
var emblem: Control
var health: ProgressBar
var damage_band: ColorRect
var health_tween: Tween
var heal_tween: Tween
var health_field_id := 0
const HEALTH_COLOR := Color("#cf5851")
const HEAL_COLOR := Color("#87dc9a")
var healing: Label
var oil: ProgressBar
var hearth: ProgressBar
var inventory: Label
var rank: Label
var skills: HBoxContainer
var displayed_levels := {}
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
var epilogue_plate: Panel
var epilogue_title: Label
var epilogue_body: Label
var epilogue_meta: Label
var epilogue_btn: Button
var epilogue_mode := ""
var work_bar: ProgressBar
const InputHints := preload("res://scripts/ui/VigilInputHints.gd")
var brief: InputHints
var prompt: InputHints
var loot_ring: Control
var loot_tooltip: Panel
var loot_tooltip_label: Label
var loot_collected := 0
var loot_total := 0
var loot_hovered := false
var moonlit := false
signal gain_sound_requested
var gain_label: MaterialReceipt
var spend_label: MaterialReceipt

class MaterialReceipt extends Label:
	var tween: Tween
	var stamp := -1000
	var totals := Vector3i.ZERO
	var start_y: float

	func record(embers: int, bones: int, wood := 0) -> bool:
		var now := Time.get_ticks_msec()
		var fresh := now - stamp > 300
		if fresh: totals = Vector3i.ZERO
		stamp = now
		totals += Vector3i(embers,bones,wood)
		var parts := PackedStringArray()
		if totals.y: parts.append("骨材 %+d" % totals.y)
		if totals.x: parts.append("余烬 %+d" % totals.x)
		if totals.z: parts.append("干柴 %+d" % totals.z)
		text = "　".join(parts)
		if tween: tween.kill()
		position.y = start_y
		modulate.a = 1.
		tween = create_tween()
		tween.tween_property(self,"position:y",start_y-15.,.45).set_trans(Tween.TRANS_SINE)
		tween.tween_interval(.48)
		tween.tween_property(self,"modulate:a",0.,.32)
		return fresh

func _receipt(pack: Control, y: float, color: Color) -> MaterialReceipt:
	var line := MaterialReceipt.new()
	pack.add_child(line)
	line.start_y = y
	line.position = Vector2(2,y)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_override("font",Atlas.HEADER)
	line.add_theme_font_size_override("font_size",16)
	line.add_theme_color_override("font_color",color)
	outline(line)
	return line

func show_gain(embers: int, bones: int) -> void:
	gain_label.start_y = -97. if skills.visible else -55.
	if gain_label.record(embers,bones): gain_sound_requested.emit()

func show_spend(embers: int, bones: int) -> void:
	spend_label.start_y = -129. if skills.visible else -87.
	spend_label.record(-embers,-bones)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	danger_edges = ColorRect.new()
	danger_edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	danger_edges.color = Color("#b51823")
	var edge_material := ShaderMaterial.new()
	edge_material.shader = preload("res://scripts/valley/low_health_edges.gdshader")
	danger_edges.material = edge_material
	add_child(danger_edges)
	danger_edges.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	danger_edges.hide()
	var clock := plate(Control.PRESET_CENTER_TOP,Rect2(-146,12,292,80))
	emblem = Control.new()
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem.position = Vector2(42,36)
	clock.add_child(emblem)
	emblem.draw.connect(draw_emblem)
	phase_text = Atlas.label(clock,"",Rect2(74,9,212,35),22,PAPER,true,true)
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
	health = gauge(watcher,"生命",Rect2(0,26,192,9),HEALTH_COLOR)
	health.step = 0.
	damage_band = ColorRect.new()
	damage_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_band.color = Color("#fff7ec")
	health.add_child(damage_band)
	health.move_child(damage_band,0)
	damage_band.size.y = health.size.y
	damage_band.hide()
	healing = Atlas.label(watcher,"护心坠回血",Rect2(120,1,72,23),12,Color("#a9e7c6"))
	healing.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	outline(healing)
	healing.hide()
	oil = gauge(watcher,"灯油",Rect2(0,68,192,7),Color("#87b8c6"))
	loot_ring = Control.new()
	loot_ring.name = "LootProgressRing"
	loot_ring.mouse_filter = Control.MOUSE_FILTER_STOP
	loot_ring.mouse_default_cursor_shape = Control.CURSOR_HELP
	add_child(loot_ring)
	loot_ring.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	loot_ring.offset_left = -276
	loot_ring.offset_right = -238
	loot_ring.offset_top = -68
	loot_ring.offset_bottom = -30
	loot_ring.draw.connect(_draw_loot_ring)
	loot_ring.focus_mode = Control.FOCUS_ALL
	loot_ring.focus_entered.connect(_on_loot_ring_hover.bind(true))
	loot_ring.focus_exited.connect(_on_loot_ring_hover.bind(false))
	loot_ring.mouse_entered.connect(_on_loot_ring_hover.bind(true))
	loot_ring.mouse_exited.connect(_on_loot_ring_hover.bind(false))
	loot_tooltip = plate(Control.PRESET_BOTTOM_RIGHT, Rect2(-264, -146, 236, 34))
	loot_tooltip.z_index = 10
	loot_tooltip.hide()
	loot_tooltip_label = Atlas.label(loot_tooltip, "", Rect2(10, 4, 216, 26), 14, PAPER, true)
	loot_tooltip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loot_tooltip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var pack := plate(Control.PRESET_BOTTOM_LEFT,Rect2(20,-54,164,34))
	inventory = Atlas.label(pack,"",Rect2(10,5,144,24),14,PAPER,true)
	gain_label = _receipt(pack,-55.,GOLD)
	spend_label = _receipt(pack,-87.,Color("#ffa78e"))
	RunState.materials_spent.connect(show_spend)
	RunState.materials_gained.connect(show_gain)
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
	skills = HBoxContainer.new()
	skills.name = "LearnedSkills"
	skills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skills.add_theme_constant_override("separation", 4)
	add_child(skills)
	skills.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	skills.offset_left = 20
	skills.offset_top = -124
	skills.hide()
	bulletin = plate(Control.PRESET_CENTER_TOP,Rect2(-294,103,588,92))
	headline = Atlas.label(bulletin,"",Rect2(15,6,558,36),25,GOLD,true,true)
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dispatch = Atlas.label(bulletin,"",Rect2(14,46,560,43),16,PAPER,true)
	dispatch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bulletin.hide()
	guide_plate = plate(Control.PRESET_CENTER_TOP,Rect2(-340,148,680,36))
	guide_plate.hide()
	guide_label = Atlas.label(guide_plate,"",Rect2(16,4,648,28),14,GOLD,true)
	guide_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boss_plate = plate(Control.PRESET_CENTER_TOP,Rect2(-220,103,440,46))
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
	local_callout_label.language = "zh_CN"
	local_callout_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	local_callout_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	local_callout.hide()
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
	prompt = InputHints.new()
	note.add_child(prompt)
	prompt.configure(16,GOLD)
	prompt.position = Vector2(18,7)
	brief = InputHints.new()
	note.add_child(brief)
	brief.configure(14,PAPER)
	brief.position.x = 18.

	work_bar = gauge(note,"",Rect2(18,54,584,3),GOLD)

func set_notice(title: String, body: String) -> void:
	headline.language = "zh_CN"
	dispatch.language = "zh_CN"
	headline.text = title
	dispatch.text = body
	dispatch.visible = not body.is_empty()
	headline.size.y = maxf(36., headline.get_minimum_size().y)
	dispatch.position.y = headline.position.y + headline.size.y + 4.
	dispatch.size.y = dispatch.get_minimum_size().y
	var content_bottom := dispatch.position.y + dispatch.size.y if dispatch.visible else headline.position.y + headline.size.y
	bulletin.offset_bottom = bulletin.offset_top + content_bottom + 9.
	headline.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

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

func set_loot_progress(collected: int, total: int) -> void:
	var changed := collected != loot_collected or total != loot_total
	loot_collected = maxi(0, collected)
	loot_total = maxi(0, total)
	if is_instance_valid(loot_ring):
		loot_ring.visible = loot_total > 0
		if changed:
			loot_ring.queue_redraw()
	if loot_hovered:
		_refresh_loot_tooltip()

func _on_loot_ring_hover(over: bool) -> void:
	loot_hovered = over
	if is_instance_valid(loot_ring):
		loot_ring.queue_redraw()
	if over and loot_total > 0:
		_refresh_loot_tooltip()
		loot_tooltip.show()
	elif is_instance_valid(loot_tooltip):
		loot_tooltip.hide()

func _refresh_loot_tooltip() -> void:
	if not is_instance_valid(loot_tooltip_label):
		return
	var pct := 100 if loot_total <= 0 else clampi(roundi(float(loot_collected) / float(loot_total) * 100.0), 0, 100)
	var text := "本区物资已搜集完毕（100%）" if loot_collected >= loot_total and loot_total > 0 else ("本区可拾物资已搜集 %d%%（%d/%d）" % [pct, loot_collected, loot_total])
	loot_tooltip_label.text = text
	var span := clampf(Atlas.HEADER.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 28.0, 196.0, 320.0)
	loot_tooltip.offset_right = -218.0
	loot_tooltip.offset_left = loot_tooltip.offset_right - span
	loot_tooltip_label.size = Vector2(span - 20.0, 26.0)

func _draw_loot_ring() -> void:
	var center := loot_ring.size * 0.5
	var frac := 1.0 if loot_total <= 0 else clampf(float(loot_collected) / float(loot_total), 0.0, 1.0)
	# Forged obsidian medallion + bronze track + ember-gold progress arc
	loot_ring.draw_circle(center, 16.5, Color("#15110de0"), true, -1, true)
	loot_ring.draw_arc(center, 16.5, 0.0, TAU, 32, GOLD if loot_hovered else Color("#7d684c"), 1.3, true)
	loot_ring.draw_arc(center, 11.5, 0.0, TAU, 36, Color("#3f3227"), 4.2, true)
	if frac > 0.005:
		var fill_col := Color("#85d69a") if frac >= 0.999 else Color("#e07c45").lerp(Color("#f3be68"), frac)
		var start_a := -PI * 0.5
		var end_a := start_a + TAU * frac
		loot_ring.draw_arc(center, 11.5, start_a, end_a, maxi(8, int(36.0 * frac)), fill_col, 4.2, true)
		if frac < 0.999:
			var tip := center + Vector2(cos(end_a), sin(end_a)) * 11.5
			loot_ring.draw_circle(tip, 2.3, Color("#fff0cc"), true, -1, true)
	loot_ring.draw_circle(center, 2.4, Color("#e8be7a") if frac >= 0.999 else Color("#6e5b44"), true, -1, true)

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

func _refresh_health(field: Node2D) -> void:
	var hp: float = field.combat.player_hp
	var maximum: float = field.combat.player_hp_max
	var reset := health_field_id != field.get_instance_id() or not is_equal_approx(health.max_value,maximum)
	var previous := health.value
	health_field_id = field.get_instance_id()
	health.max_value = maximum
	health.value = hp
	var fill := health.get_theme_stylebox("fill") as StyleBoxFlat
	if reset:
		if health_tween: health_tween.kill()
		if heal_tween: heal_tween.kill()
		damage_band.hide()
		fill.bg_color = HEALTH_COLOR
	elif hp < previous and not is_equal_approx(hp,previous):
		if health_tween: health_tween.kill()
		if heal_tween: heal_tween.kill()
		fill.bg_color = HEALTH_COLOR
		var edge := health.size.x * previous / maximum
		if damage_band.visible: edge = maxf(edge,damage_band.get_rect().end.x)
		damage_band.position.x = health.size.x * health.ratio
		damage_band.size.x = edge - damage_band.position.x
		damage_band.show()
		health_tween = create_tween()
		health_tween.tween_interval(.18)
		health_tween.tween_property(damage_band,"size:x",0.,.32).set_trans(Tween.TRANS_SINE)
		health_tween.tween_callback(damage_band.hide)
	elif hp > previous and not is_equal_approx(hp,previous):
		if health_tween: health_tween.kill()
		damage_band.hide()
		if heal_tween: heal_tween.kill()
		fill.bg_color = HEAL_COLOR
		heal_tween = create_tween()
		heal_tween.tween_interval(.17)
		heal_tween.tween_property(fill,"bg_color",HEALTH_COLOR,.30)
	health.get_node("Readout").text = "生命     %d / %d" % [ceili(hp),ceili(maximum)]
	var actor = field.combat.player_sys
	healing.text = "营火回血" if actor.is_healing_at_camp() else "护心坠回血"
	healing.visible = actor.is_healing_at_camp() or (field.night and actor.is_vitality_healing())

func refresh_skills(levels: Dictionary, night: bool) -> void:
	skills.visible = night and not levels.is_empty()
	if not skills.visible or displayed_levels == levels:
		return
	displayed_levels = levels.duplicate()
	for child in skills.get_children():
		skills.remove_child(child)
		child.queue_free()
	for id: String in levels:
		var level: int = levels[id]
		var slot := Atlas.panel(skills, Rect2(), Color("#111714e8"), Color("#71674d"))
		slot.name = id
		slot.custom_minimum_size = Vector2(42, 36)
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		slot.tooltip_text = "%s · Lv.%d" % [Lessons.NAMES[id], level]
		var glyph := Glyph.new()
		glyph.equipment = id
		glyph.rank = level
		glyph.small = true
		glyph.position = Vector2(17, 17)
		slot.add_child(glyph)
		var number := Atlas.label(slot, str(level), Rect2(24, 19, 14, 14), 11, GOLD, true)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		outline(number)

func refresh(field: Node2D,mode: String,status: String,action: String,_night_number: int,marching: bool,opened: bool,_notice: String,progress: float,guide_text := "") -> void:
	if moonlit != field.night:
		moonlit = field.night
		emblem.queue_redraw()
	phase_text.text = mode
	var day_label := ("第%d夜 · " % (field.stage.campaign.active + 1)) if field.night and field.stage.campaign.active < field.stage.campaign.Sites.MAIN_COUNT else ""
	chapter.text = "%s%s · 火势 %d" % [day_label, field.manifest.title, ceili(field.fire_hp)]
	if marching:
		chapter.text = "返回营地" if opened else "前方营火未燃"
	hearth.visible = not marching
	hearth.value = field.fire_hp
	_refresh_health(field)
	var fraction: float = field.combat.player_hp / maxf(1.0, field.combat.player_hp_max)
	danger_edges.visible = fraction > 0.0 and fraction < LOW_HEALTH_RATIO
	if danger_edges.visible:
		danger_edges.modulate.a = 0.77 * clampf(1.0 - fraction / LOW_HEALTH_RATIO, 0.0, 1.0)
	oil.value = field.oil
	oil.get_node("Readout").text = "灯油     %d / 100" % ceili(oil.value)
	inventory.text = "余烬  %d     骨材  %d" % [field.run.embers,field.run.bone]
	var legacy = field.stage.campaign.legacy
	rank.text = "经验　%d / %d" % [legacy.xp, legacy.threshold()] if field.night and not legacy.fully_trained() else ""
	refresh_skills(legacy.levels, field.night)
	guide_label.text = guide_text
	guide_plate.visible = not guide_text.is_empty() and not bulletin.visible
	if guide_plate.visible:
		var span := clampf(Atlas.HEADER.get_string_size(guide_text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x + 44.,224.,620.)
		guide_plate.offset_left = -span*.5
		guide_plate.offset_right = span*.5
		guide_plate.offset_top = 102.
		guide_plate.offset_bottom = 140.
		guide_label.size = Vector2(span-32.,28.)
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
	bulletin.position.y = boss_plate.offset_bottom + 6. if boss_plate.visible else 103.
	var camp = field.stage.campaign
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
				epilogue_body.text = "寒雾吞没了这座烽台最后的余温。\n回到本关点火前的营火，调整工事和补给，再试一次。"
				epilogue_btn.text = "重试本关（Enter）"
		epilogue_meta.text = "第 %d 轮远征  ·  已铸誓言 %d  ·  随身遗物 %d  ·  本趟习得本领 %d 项" % [
			int(field.run.cycle), field.run.oaths.size(), field.run.relics.size(), int(legacy.learned)]
		epilogue_plate.show()
	else:
		epilogue_mode = ""
		epilogue_plate.hide()
	note.visible = not action.is_empty() and not camp.finished and not camp.failed
	if note.visible:
		_layout_interaction(action, status, progress)

func _layout_interaction(action: String, status: String, progress: float) -> void:
	var panel_width := clampf(size.x - 32., 40., 620.)
	note.offset_left = -panel_width * .5
	note.offset_right = panel_width * .5
	var text_width := panel_width - 36.
	prompt.set_hint(action,text_width)
	var bottom := prompt.get_rect().end.y
	brief.visible = not status.is_empty()
	if brief.visible:
		brief.position.y = bottom + 4.
		brief.set_hint(status,text_width)
		bottom = brief.get_rect().end.y
	work_bar.visible = progress >= 0.
	if work_bar.visible:
		work_bar.value = progress * 100.
		work_bar.size.x = text_width
		work_bar.position.y = bottom + 5.
		bottom = work_bar.get_rect().end.y
	note.offset_bottom = -28.
	note.offset_top = note.offset_bottom - bottom - 8.

func update_local_callout(screen_pos: Vector2, text: String, visible_now: bool) -> void:
	if not visible_now or text.is_empty():
		local_callout.hide()
		return
	local_callout_label.text = text
	var measured := Atlas.HEADER.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var w := clampf(measured + 36.0, 148.0, 380.0)
	local_callout_label.size = Vector2(w - 20., 0.)
	var h := maxf(34., local_callout_label.get_minimum_size().y + 10.)
	local_callout.size = Vector2(w,h)
	local_callout_label.size.y = h - 8.
	var vp := get_viewport_rect().size
	var clamped := Vector2(
		clampf(screen_pos.x + 26.0, 14.0, maxf(14.0, vp.x - w - 14.0)),
		clampf(screen_pos.y - h - 8., 96.0, maxf(96.0, vp.y - 156.0)))
	local_callout.position = clamped
	local_callout.show()
