extends Control

signal auto_attack_toggled
signal potion_requested
signal combat_art_requested(index: int)

const Atlas := preload("res://scripts/ui/AtlasUI.gd")
const Lessons := preload("res://scripts/valley/VigilLessons.gd")
const Glyph := preload("res://scripts/valley/VigilLessonGlyph.gd")
const GOLD := Color("#edc27d")
const PAPER := Color("#fff2da")
const MOON := Color("#bed7ef")
const LOW_HEALTH_RATIO := 0.30
const CAMPFIRE_LOW_HP := 20.0
const CAMPFIRE_CRIT_HP := 10.0
var danger_edges: ColorRect
var fire_danger_edges: ColorRect
var _fire_warn_phase := 0.0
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
var fire_bar_br: ProgressBar
var fire_num_lbl: Label
var fire_row: Control
var oil_ring: Control
var _oil_value := 100.0
var _oil_lit := true
var hearth: ProgressBar
var inventory: Label
var ember_count_lbl: Label
var bone_count_lbl: Label
var hp_num_lbl: Label
var oil_num_lbl: Label
var clock_plate: Panel
var watcher: Control
var pack: Panel
var hp_row: Control
var oil_row: Control
var ember_slot: Control
var bone_slot: Control
var hud_tooltip: Panel
var hud_tooltip_label: Label
var _hover_key := ""
var _last_fire_tip := ""
var _last_hp_tip := ""
var _last_oil_tip := ""
var _last_ember_tip := ""
var _last_bone_tip := ""
var rank: Label
var skills: GridContainer
var auto_attack_btn: Button
var auto_attack_head_btn: Button
var auto_attack_follow_btn: Button
var potion_btn: Button
var _potion_btn_style: Atlas.InkPlate
var art_bar: HBoxContainer
var art_btns: Array[Button] = []
var art_styles: Array[Atlas.InkPlate] = []
var art_cd_labels: Array[Label] = []
var _auto_attack_head_style: Atlas.InkPlate
var _auto_attack_follow_style: Atlas.InkPlate
var _auto_attack_btn_style_on: Atlas.InkPlate
var _auto_attack_btn_style_off: Atlas.InkPlate
var displayed_levels := {}
var note: Panel
var bulletin: Panel
var bulletin_folio: Control
var headline: Label
var outfit_hint: Label
var dispatch: Label
var guide_plate: Panel
var guide_label: Label
var boss_plate: Panel
var boss_label: Label
var boss_bar: ProgressBar
var campfire_plate: Panel
var _campfire_style: Atlas.InkPlate
var _campfire_glow: Control
var _campfire_icon: Control
var campfire_title: Label
var campfire_value: Label
var campfire_bar: ProgressBar
var _campfire_bar_fill: StyleBoxFlat
var _campfire_bar_rim: StyleBoxFlat
var campfire_damage_band: ColorRect
var campfire_damage_tween: Tween
var campfire_alert: Label
var _campfire_pulse := 0.0
var _campfire_hit_flash := 0.0
var _campfire_prev_hp := 100.0
var _campfire_field_id := 0
var _campfire_glow_color := Color.TRANSPARENT
var _campfire_icon_color := Color("#ff9d42")
var _campfire_core_color := Color("#ffe89c")
var _campfire_steady_band := -1
var world_chips: Dictionary = {}
var work_e_badges: Array[Panel] = []
const PROMPT_FADE_IN := 0.18
const PROMPT_FADE_OUT := 0.24
var fading_prompts: Dictionary[Control, bool] = {}
var epilogue_plate: Panel
var epilogue_meta: Label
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
	var rows := 1 if skills.visible else 0
	gain_label.start_y = -(54.0 + float(rows) * 40.0) if rows > 0 else -32.0
	if gain_label.record(embers,bones): gain_sound_requested.emit()

func show_spend(embers: int, bones: int) -> void:
	var rows := 1 if skills.visible else 0
	spend_label.start_y = -(82.0 + float(rows) * 40.0) if rows > 0 else -60.0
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
	fire_danger_edges = ColorRect.new()
	fire_danger_edges.name = "FireDangerEdges"
	fire_danger_edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fire_danger_edges.color = Color("#ff2410")
	var fire_edge_mat := ShaderMaterial.new()
	fire_edge_mat.shader = preload("res://scripts/valley/low_health_edges.gdshader")
	fire_danger_edges.material = fire_edge_mat
	add_child(fire_danger_edges)
	fire_danger_edges.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fire_danger_edges.hide()
	clock_plate = plate(Control.PRESET_CENTER_TOP,Rect2(-129,12,258,58))
	clock_plate.mouse_filter = Control.MOUSE_FILTER_STOP
	clock_plate.mouse_default_cursor_shape = Control.CURSOR_HELP
	clock_plate.mouse_entered.connect(_on_hud_hover.bind("fire", clock_plate, true))
	clock_plate.mouse_exited.connect(_on_hud_unhover.bind("fire"))
	emblem = Control.new()
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem.position = Vector2(38,29)
	clock_plate.add_child(emblem)
	emblem.draw.connect(draw_emblem)
	phase_text = Atlas.label(clock_plate,"",Rect2(68,1,182,32),21,PAPER,true,true)
	chapter = Atlas.label(clock_plate,"",Rect2(72,33,176,20),13,Atlas.MUTED)
	for row: Label in [phase_text, chapter]:
		row.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hearth = gauge(clock_plate,"营火",Rect2(20,52,218,4),Color("#ffae51"))
	hearth.hide()
	watcher = Control.new()
	watcher.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(watcher)
	watcher.size = Vector2(194, 24)
	watcher.hide()

	healing = Atlas.label(watcher,"护心坠回血",Rect2(104,-14,88,20),12,Color("#a9e7c6"))
	healing.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	outline(healing)
	healing.hide()

	hp_row = Control.new()
	hp_row.size = Vector2(194, 24)
	hp_row.mouse_filter = Control.MOUSE_FILTER_STOP
	hp_row.mouse_default_cursor_shape = Control.CURSOR_HELP
	hp_row.mouse_entered.connect(_on_hud_hover.bind("hp", hp_row, false))
	hp_row.mouse_exited.connect(_on_hud_unhover.bind("hp"))
	watcher.add_child(hp_row)
	var hp_icon := Control.new()
	hp_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_icon.position = Vector2(0, 2)
	hp_icon.size = Vector2(20, 20)
	hp_icon.draw.connect(func():
		var c := Vector2(10, 10)
		var pts := PackedVector2Array([c + Vector2(0, 7), c + Vector2(-7, -1), c + Vector2(-4, -6), c + Vector2(0, -2.5), c + Vector2(4, -6), c + Vector2(7, -1)])
		hp_icon.draw_colored_polygon(pts, Color("#df5f56"))
		hp_icon.draw_polyline(pts + PackedVector2Array([pts[0]]), Color("#201210"), 1.2, true))
	hp_row.add_child(hp_icon)
	health = gauge(hp_row,"生命",Rect2(25,7,128,10),HEALTH_COLOR)
	health.step = 0.
	damage_band = ColorRect.new()
	damage_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_band.color = Color("#fff7ec")
	health.add_child(damage_band)
	health.move_child(damage_band,0)
	damage_band.size.y = health.size.y
	damage_band.hide()
	hp_num_lbl = Atlas.label(hp_row,"100",Rect2(158,2,36,20),14,PAPER,true)
	outline(hp_num_lbl)

	fire_row = Control.new()
	fire_row.position = Vector2(0, 44)
	fire_row.size = Vector2(194, 24)
	fire_row.mouse_filter = Control.MOUSE_FILTER_STOP
	fire_row.mouse_default_cursor_shape = Control.CURSOR_HELP
	fire_row.mouse_entered.connect(_on_hud_hover.bind("fire_br", fire_row, false))
	fire_row.mouse_exited.connect(_on_hud_unhover.bind("fire_br"))
	watcher.add_child(fire_row)
	var fire_icon := Control.new()
	fire_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fire_icon.position = Vector2(0, 2)
	fire_icon.size = Vector2(20, 20)
	fire_icon.draw.connect(func():
		var c := Vector2(10, 10)
		var flame_pts := PackedVector2Array([
			c + Vector2(0, -7.8), c + Vector2(5.2, -0.5), c + Vector2(6.2, 4.2),
			c + Vector2(2.6, 7.2), c + Vector2(-2.6, 7.2), c + Vector2(-6.2, 4.2), c + Vector2(-5.2, -0.5)
		])
		fire_icon.draw_colored_polygon(flame_pts, Color("#ff9d42"))
		fire_icon.draw_polyline(flame_pts + PackedVector2Array([flame_pts[0]]), Color("#22120a"), 1.2, true)
		var core_pts := PackedVector2Array([c + Vector2(0, -2.5), c + Vector2(2.8, 3.2), c + Vector2(0, 5.8), c + Vector2(-2.8, 3.2)])
		fire_icon.draw_colored_polygon(core_pts, Color("#ffe89c")))
	fire_row.add_child(fire_icon)
	fire_bar_br = gauge(fire_row,"营火",Rect2(25,7,128,10),Color("#ffae51"))
	fire_num_lbl = Atlas.label(fire_row,"100",Rect2(158,2,36,20),14,PAPER,true)
	outline(fire_num_lbl)
	fire_row.hide()

	# Keep hidden legacy ProgressBar ref for compatibility while showing Lantern Oil as a crisp circular ring!
	oil_row = Control.new()
	oil_row.hide()
	watcher.add_child(oil_row)
	oil = gauge(oil_row,"灯油",Rect2(0,0,10,4),Color("#87b8c6"))
	oil_num_lbl = Atlas.label(oil_row,"100",Rect2(0,0,10,10),12,PAPER,true)

	oil_ring = Control.new()
	oil_ring.name = "LanternOilRing"
	oil_ring.mouse_filter = Control.MOUSE_FILTER_STOP
	oil_ring.mouse_default_cursor_shape = Control.CURSOR_HELP
	add_child(oil_ring)
	oil_ring.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	oil_ring.offset_left = -82
	oil_ring.offset_right = -44
	oil_ring.offset_top = -118
	oil_ring.offset_bottom = -80
	oil_ring.draw.connect(_draw_oil_ring)
	oil_ring.mouse_entered.connect(_on_hud_hover.bind("oil", oil_ring, false))
	oil_ring.mouse_exited.connect(_on_hud_unhover.bind("oil"))

	loot_ring = Control.new()
	loot_ring.name = "LootProgressRing"
	loot_ring.mouse_filter = Control.MOUSE_FILTER_STOP
	loot_ring.mouse_default_cursor_shape = Control.CURSOR_HELP
	add_child(loot_ring)
	loot_ring.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	loot_ring.offset_left = -66
	loot_ring.offset_right = -28
	loot_ring.offset_top = -72
	loot_ring.offset_bottom = -34
	loot_ring.draw.connect(_draw_loot_ring)
	loot_ring.focus_mode = Control.FOCUS_ALL
	loot_ring.focus_entered.connect(_on_loot_ring_hover.bind(true))
	loot_ring.focus_exited.connect(_on_loot_ring_hover.bind(false))
	loot_ring.mouse_entered.connect(_on_loot_ring_hover.bind(true))
	loot_ring.mouse_exited.connect(_on_loot_ring_hover.bind(false))
	loot_tooltip = plate(Control.PRESET_BOTTOM_RIGHT, Rect2(-264, -110, 236, 34))
	loot_tooltip.z_index = 12
	loot_tooltip.hide()
	loot_tooltip_label = Atlas.label(loot_tooltip, "", Rect2(10, 4, 216, 26), 14, PAPER, true)
	loot_tooltip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loot_tooltip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	potion_btn = Button.new()
	potion_btn.name = "PotionQuickButton"
	potion_btn.text = "Q ×1"
	potion_btn.focus_mode = Control.FOCUS_NONE
	potion_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	potion_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	potion_btn.offset_left = -98
	potion_btn.offset_right = -28
	potion_btn.offset_top = -72
	potion_btn.offset_bottom = -34
	potion_btn.add_theme_font_override("font", Atlas.HEADER)
	potion_btn.add_theme_font_size_override("font_size", 14)
	potion_btn.add_theme_color_override("font_color", Color("#c8f5d6"))
	potion_btn.add_theme_color_override("font_hover_color", Color("#ffffff"))
	_potion_btn_style = Atlas.InkPlate.new()
	_potion_btn_style.fill = Color("#13281fe8")
	_potion_btn_style.accent = Color("#6fcf97")
	_potion_btn_style.chamfer = 6.0
	potion_btn.add_theme_stylebox_override("normal", _potion_btn_style)
	potion_btn.add_theme_stylebox_override("hover", _potion_btn_style)
	potion_btn.add_theme_stylebox_override("pressed", _potion_btn_style)
	potion_btn.pressed.connect(func(): potion_requested.emit())
	potion_btn.tooltip_text = "疗伤药水（按 Q 随时回血，探索补给可拾取，上限 3 瓶）"
	add_child(potion_btn)

	# Bottom-center 3-slot active Combat Arts bar ([1] 回旋斩, [2] 裂地斩, [3] 提灯耀闪)
	art_bar = HBoxContainer.new()
	art_bar.name = "CombatArtBar"
	art_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_bar.add_theme_constant_override("separation", 10)
	add_child(art_bar)
	art_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	art_bar.offset_left = -102
	art_bar.offset_right = 102
	art_bar.offset_top = -78
	art_bar.offset_bottom = -20
	var art_defs := [
		["1", "回旋斩", Color("#e8b864"), "按 1 挥剑 360° 旋转横扫周围一圈敌人（冷却 5 秒）"],
		["2", "裂地斩", Color("#d96838"), "按 2 跃步高举重劈地面，前方重甲破甲与强打断（冷却 7.5 秒）"],
		["3", "耀闪", Color("#8ecae6"), "按 3 高举提灯爆发强光，大范围破隐、震退与灼烧（冷却 9 秒）"],
	]
	for ai in art_defs.size():
		var def: Array = art_defs[ai]
		var btn := Button.new()
		btn.name = "CombatArt%d" % (ai + 1)
		btn.custom_minimum_size = Vector2(64, 58)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.tooltip_text = str(def[3])
		var st := Atlas.InkPlate.new()
		st.fill = Color("#1d1914f0")
		st.accent = def[2]
		st.chamfer = 6.0
		btn.add_theme_stylebox_override("normal", st)
		btn.add_theme_stylebox_override("hover", st)
		btn.add_theme_stylebox_override("pressed", st)
		var idx := ai
		btn.pressed.connect(func(): combat_art_requested.emit(idx))
		art_bar.add_child(btn)
		art_btns.append(btn)
		art_styles.append(st)
		var icon := Control.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(9, 4)
		icon.size = Vector2(46, 36)
		icon.draw.connect(_draw_combat_art_icon.bind(icon, idx))
		btn.add_child(icon)
		var key_lbl := Atlas.label(btn, str(def[0]), Rect2(5, 2, 16, 16), 12, def[2], true)
		outline(key_lbl)
		var nm_lbl := Atlas.label(btn, str(def[1]), Rect2(2, 39, 60, 16), 11, PAPER, true)
		nm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		outline(nm_lbl)
		var cd_lbl := Atlas.label(btn, "", Rect2(2, 12, 60, 26), 16, Color("#fff2b8"), true)
		cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		outline(cd_lbl)
		art_cd_labels.append(cd_lbl)
	art_bar.hide()

	pack = plate(Control.PRESET_BOTTOM_LEFT,Rect2(20,-58,144,36))
	inventory = Atlas.label(pack,"",Rect2(10,5,124,24),14,PAPER,true)
	inventory.hide()
	ember_slot = Control.new()
	ember_slot.position = Vector2(8, 2)
	ember_slot.size = Vector2(62, 32)
	ember_slot.mouse_filter = Control.MOUSE_FILTER_STOP
	ember_slot.mouse_default_cursor_shape = Control.CURSOR_HELP
	ember_slot.mouse_entered.connect(_on_hud_hover.bind("ember", ember_slot, false))
	ember_slot.mouse_exited.connect(_on_hud_unhover.bind("ember"))
	pack.add_child(ember_slot)
	var ember_icon := Control.new()
	ember_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ember_icon.position = Vector2(4, 6)
	ember_icon.size = Vector2(20, 20)
	ember_icon.draw.connect(func():
		var coal := PackedVector2Array([Vector2(1, 12), Vector2(5, 5), Vector2(13, 2), Vector2(18, 7), Vector2(16, 15), Vector2(8, 18), Vector2(2, 16)])
		ember_icon.draw_colored_polygon(coal, Color("#754433"))
		ember_icon.draw_colored_polygon(PackedVector2Array([coal[0], coal[1], coal[2], Vector2(10, 10)]), Color("#b67950"))
		ember_icon.draw_polyline(PackedVector2Array([coal[2], Vector2(9, 9), Vector2(11, 11), Vector2(5, 16)]), Color("#ffbe75"), 1.4, true))
	ember_slot.add_child(ember_icon)
	ember_count_lbl = Atlas.label(ember_slot,"0",Rect2(26,5,34,22),15,PAPER,true)
	outline(ember_count_lbl)

	bone_slot = Control.new()
	bone_slot.position = Vector2(74, 2)
	bone_slot.size = Vector2(62, 32)
	bone_slot.mouse_filter = Control.MOUSE_FILTER_STOP
	bone_slot.mouse_default_cursor_shape = Control.CURSOR_HELP
	bone_slot.mouse_entered.connect(_on_hud_hover.bind("bone", bone_slot, false))
	bone_slot.mouse_exited.connect(_on_hud_unhover.bind("bone"))
	pack.add_child(bone_slot)
	var bone_icon := Control.new()
	bone_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bone_icon.position = Vector2(4, 6)
	bone_icon.size = Vector2(20, 20)
	bone_icon.draw.connect(func():
		var rib := PackedVector2Array([Vector2(2, 17), Vector2(4, 11), Vector2(9, 5), Vector2(15, 2), Vector2(18, 3), Vector2(16, 6), Vector2(11, 8), Vector2(7, 13), Vector2(6, 18)])
		bone_icon.draw_colored_polygon(rib, Color("#c9b18a"))
		bone_icon.draw_polyline(PackedVector2Array([rib[0], rib[1], rib[2], rib[3]]), Color("#f2e1b9"), 1.1, true)
		bone_icon.draw_line(Vector2(3, 16), Vector2(5, 17), Color("#735942"), 1.5, true))
	bone_slot.add_child(bone_icon)
	bone_count_lbl = Atlas.label(bone_slot,"0",Rect2(26,5,34,22),15,PAPER,true)
	outline(bone_count_lbl)

	gain_label = _receipt(pack,-55.,GOLD)
	spend_label = _receipt(pack,-87.,Color("#ffa78e"))
	RunState.materials_spent.connect(show_spend)
	RunState.materials_gained.connect(show_gain)
	rank = Atlas.label(self,"",Rect2(),13,PAPER,true)
	rank.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	rank.offset_left = 172
	rank.offset_right = 336
	rank.offset_top = -50
	rank.offset_bottom = -26
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	outline(rank)
	hud_tooltip = plate(Control.PRESET_TOP_LEFT, Rect2(0, 0, 200, 32))
	hud_tooltip.z_index = 14
	hud_tooltip.hide()
	hud_tooltip_label = Atlas.label(hud_tooltip, "", Rect2(10, 4, 180, 24), 13, PAPER, true)
	hud_tooltip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_tooltip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for chip_id in ["object", "departing_object", "hearth_night", "hearth_build", "hearth_fuel"]:
		world_chips[chip_id] = _make_world_chip(chip_id)
	skills = GridContainer.new()
	skills.name = "LearnedSkills"
	skills.columns = 5
	skills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skills.add_theme_constant_override("h_separation", 4)
	skills.add_theme_constant_override("v_separation", 4)
	add_child(skills)
	skills.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	skills.offset_left = 20
	skills.offset_top = -98
	skills.offset_right = 244
	skills.offset_bottom = -62
	skills.hide()
	auto_attack_btn = Atlas.button(self, "自动攻击：关  [V]", Rect2(-220, -124, 196, 38), func(): auto_attack_toggled.emit(), false, 15)
	auto_attack_btn.name = "AutoAttackToggle"
	auto_attack_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	auto_attack_btn.offset_left = -220
	auto_attack_btn.offset_right = -24
	auto_attack_btn.offset_top = -124
	auto_attack_btn.offset_bottom = -86
	auto_attack_btn.focus_mode = Control.FOCUS_NONE
	auto_attack_btn.tooltip_text = "按 V 或点击切换夜间自动攻击"
	_auto_attack_btn_style_on = Atlas.InkPlate.new()
	_auto_attack_btn_style_on.fill = Color("#3a2813f2")
	_auto_attack_btn_style_on.accent = Color("#f6cd7a")
	_auto_attack_btn_style_on.chamfer = 7.0
	_auto_attack_btn_style_off = Atlas.InkPlate.new()
	_auto_attack_btn_style_off.fill = Color("#161918e0")
	_auto_attack_btn_style_off.accent = Color("#5d6660")
	_auto_attack_btn_style_off.chamfer = 7.0
	auto_attack_btn.hide()

	# First-combat overhead prompt floating above the watcher's head until the player chooses once.
	auto_attack_head_btn = Button.new()
	auto_attack_head_btn.name = "AutoAttackHeadPrompt"
	auto_attack_head_btn.text = "按 [V] 开启自动攻击"
	auto_attack_head_btn.size = Vector2(218, 44)
	auto_attack_head_btn.focus_mode = Control.FOCUS_NONE
	auto_attack_head_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	auto_attack_head_btn.z_index = 10
	auto_attack_head_btn.tooltip_text = "按 V 或直接点击开启自动攻击（之后可在右下角随时切换）"
	auto_attack_head_btn.add_theme_font_override("font", Atlas.HEADER)
	auto_attack_head_btn.add_theme_font_size_override("font_size", 16)
	auto_attack_head_btn.add_theme_color_override("font_color", Color("#ffebb2"))
	auto_attack_head_btn.add_theme_color_override("font_hover_color", Color("#ffffff"))
	_auto_attack_head_style = Atlas.InkPlate.new()
	_auto_attack_head_style.fill = Color("#241a11f4")
	_auto_attack_head_style.accent = Color("#f5c973")
	_auto_attack_head_style.chamfer = 8.0
	auto_attack_head_btn.add_theme_stylebox_override("normal", _auto_attack_head_style)
	auto_attack_head_btn.add_theme_stylebox_override("hover", _auto_attack_head_style)
	auto_attack_head_btn.add_theme_stylebox_override("pressed", _auto_attack_head_style)
	auto_attack_head_btn.pressed.connect(func(): auto_attack_toggled.emit())
	auto_attack_head_btn.hide()
	add_child(auto_attack_head_btn)

	# Compact lit/dim [V] badge following the watcher's bottom-right after the first choice.
	auto_attack_follow_btn = Button.new()
	auto_attack_follow_btn.name = "AutoAttackFollowBadge"
	auto_attack_follow_btn.text = "V"
	auto_attack_follow_btn.size = Vector2(30, 30)
	auto_attack_follow_btn.focus_mode = Control.FOCUS_NONE
	auto_attack_follow_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	auto_attack_follow_btn.z_index = 9
	auto_attack_follow_btn.add_theme_font_override("font", Atlas.HEADER)
	auto_attack_follow_btn.add_theme_font_size_override("font_size", 15)
	_auto_attack_follow_style = Atlas.InkPlate.new()
	_auto_attack_follow_style.chamfer = 5.0
	auto_attack_follow_btn.add_theme_stylebox_override("normal", _auto_attack_follow_style)
	auto_attack_follow_btn.add_theme_stylebox_override("hover", _auto_attack_follow_style)
	auto_attack_follow_btn.add_theme_stylebox_override("pressed", _auto_attack_follow_style)
	auto_attack_follow_btn.pressed.connect(func(): auto_attack_toggled.emit())
	auto_attack_follow_btn.hide()
	add_child(auto_attack_follow_btn)
	bulletin = plate(Control.PRESET_CENTER_TOP,Rect2(-294,103,588,92))
	bulletin_folio = bulletin.get_child(0)
	headline = Atlas.label(bulletin,"",Rect2(15,6,558,36),25,GOLD,true,true)
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dispatch = Atlas.label(bulletin,"",Rect2(14,46,560,43),16,PAPER,true)
	dispatch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outfit_hint = Atlas.label(bulletin, "Esc 打开设置 → 随身行囊 → 特殊材料，可为小灵换装", Rect2(14, 0, 560, 24), 15, Color("#a6e8dd"))
	outfit_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outfit_hint.hide()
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
	_build_campfire_overhead()
	epilogue_plate = plate(Control.PRESET_CENTER, Rect2(-320, -150, 640, 286))
	epilogue_plate.mouse_filter = Control.MOUSE_FILTER_STOP
	epilogue_plate.hide()
	var epilogue_title := Atlas.label(epilogue_plate, "烽火暂熄 · 后继者接灯", Rect2(28, 18, 584, 40), 26, GOLD, true, true)
	epilogue_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Atlas.label(epilogue_plate, "寒雾吞没了这座烽台最后的余温。\n回到本关点火前的营火，调整工事和补给，再试一次。", Rect2(30, 66, 580, 118), 15, PAPER)
	epilogue_meta = Atlas.label(epilogue_plate, "", Rect2(30, 188, 580, 26), 13, Atlas.MUTED)
	epilogue_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Atlas.button(epilogue_plate, "重试本关（Enter）", Rect2(140, 224, 360, 44), _on_epilogue_pressed, true, 16)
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

func set_notice(title: String, body: String, text_only := false, show_outfit_hint := false) -> void:
	bulletin.self_modulate.a = 0.0 if text_only else 1.0
	bulletin_folio.visible = not text_only
	headline.language = "zh_CN"
	dispatch.language = "zh_CN"
	headline.text = title
	dispatch.text = body
	dispatch.visible = not body.is_empty()
	headline.size.y = maxf(36., headline.get_minimum_size().y)
	dispatch.position.y = headline.position.y + headline.size.y + 4.
	dispatch.size.y = dispatch.get_minimum_size().y
	var content_bottom := dispatch.position.y + dispatch.size.y if dispatch.visible else headline.position.y + headline.size.y
	outfit_hint.visible = show_outfit_hint
	if show_outfit_hint:
		outfit_hint.position.y = content_bottom + 4.
		content_bottom = outfit_hint.position.y + outfit_hint.size.y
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
		loot_ring.visible = (not moonlit) and loot_total > 0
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
	loot_tooltip.offset_right = loot_ring.offset_right
	loot_tooltip.offset_left = loot_tooltip.offset_right - span
	loot_tooltip_label.size = Vector2(span - 20.0, 26.0)

func _draw_oil_ring() -> void:
	var c := oil_ring.size * 0.5
	var r := 15.0
	oil_ring.draw_circle(c, r + 3.0, Color("#101a1de8"), true, -1, true)
	oil_ring.draw_arc(c, r, 0.0, TAU, 32, Color("#24353c"), 3.6, true)
	var frac := clampf(_oil_value / 100.0, 0.0, 1.0)
	if frac > 0.005:
		var arc_col := Color("#74d8f2") if (_oil_lit and _oil_value > 25.0) else (Color("#ff8a5c") if _oil_value <= 25.0 else Color("#5e8a96"))
		oil_ring.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * frac, 32, arc_col, 3.6, true)
	var drop := PackedVector2Array([c + Vector2(0, -6.5), c + Vector2(4.5, 1.2), c + Vector2(2.8, 5.2), c + Vector2(-2.8, 5.2), c + Vector2(-4.5, 1.2)])
	var drop_col := Color("#9be8ff") if _oil_lit else Color("#6b838c")
	oil_ring.draw_colored_polygon(drop, drop_col)
	oil_ring.draw_polyline(drop + PackedVector2Array([drop[0]]), Color("#101b20"), 1.0, true)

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
		if camp.failed:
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
	hp_num_lbl.text = "%d" % ceili(hp)
	_last_hp_tip = "生命值 %d / %d" % [ceili(hp), ceili(maximum)]
	var actor = field.combat.player_sys
	healing.text = "营火回血" if actor.is_healing_at_camp() else "护心坠回血"
	healing.visible = actor.is_healing_at_camp() or (field.night and actor.is_vitality_healing())

func _on_hud_hover(key: String, anchor: Control, below: bool) -> void:
	_hover_key = key
	_refresh_hud_tooltip(anchor, below)

func _on_hud_unhover(key: String) -> void:
	if _hover_key == key:
		_hover_key = ""
		if is_instance_valid(hud_tooltip):
			hud_tooltip.hide()

func _tip_text_for(key: String) -> String:
	match key:
		"fire", "fire_br": return _last_fire_tip
		"hp": return _last_hp_tip
		"oil": return _last_oil_tip
		"ember": return _last_ember_tip
		"bone": return _last_bone_tip
	return ""

func _refresh_hud_tooltip(anchor: Control, below: bool) -> void:
	if not is_instance_valid(hud_tooltip) or not is_instance_valid(anchor):
		return
	var text := _tip_text_for(_hover_key)
	if text.is_empty():
		hud_tooltip.hide()
		return
	hud_tooltip_label.text = text
	var w := clampf(Atlas.HEADER.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 30.0, 120.0, 360.0)
	var h := 32.0
	var rect := anchor.get_global_rect()
	var vp := get_viewport_rect().size
	var x := clampf(rect.position.x + (rect.size.x - w) * 0.5, 12.0, maxf(12.0, vp.x - w - 12.0))
	var y := (rect.end.y + 8.0) if below else maxf(12.0, rect.position.y - h - 8.0)
	hud_tooltip.offset_left = x
	hud_tooltip.offset_top = y
	hud_tooltip.offset_right = x + w
	hud_tooltip.offset_bottom = y + h
	hud_tooltip_label.size = Vector2(w - 20.0, 24.0)
	hud_tooltip.show()

func refresh_skills(levels: Dictionary, night: bool) -> void:
	skills.visible = night and not levels.is_empty()
	if not skills.visible or displayed_levels == levels:
		return
	displayed_levels = levels.duplicate()
	var rows := 1
	var grid_h := 36
	skills.offset_bottom = -62
	skills.offset_top = -62 - grid_h
	for child in skills.get_children():
		skills.remove_child(child)
		child.queue_free()
	var shown := 0
	for id: String in levels:
		if shown >= Lessons.SLOT_COUNT: break
		shown += 1
		var level: int = levels[id]
		var slot := Atlas.panel(skills, Rect2(), Color("#111714e8"), Color("#71674d"))
		slot.name = id
		slot.custom_minimum_size = Vector2(42, 36)
		slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
	for _i in range(shown, Lessons.SLOT_COUNT):
		var empty := Atlas.panel(skills, Rect2(), Color("#0d110fa0"), Color("#3f3b30"))
		empty.custom_minimum_size = Vector2(42, 36)
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE

func refresh(field: Node2D,mode: String,status: String,action: String,_night_number: int,marching: bool,opened: bool,_notice: String,progress: float,guide_text := "",clock_region := "") -> void:
	var camp = field.stage.campaign
	var finale: bool = camp.walking_to_stele or camp.finished
	pack.visible = not finale
	var combat_hud_on: bool = field.night and not finale
	if not combat_hud_on:
		_set_prompt_visible(world_chips.hearth_fuel.panel, false, true)
		watcher.hide()
	if is_instance_valid(oil_ring):
		oil_ring.visible = combat_hud_on
	if is_instance_valid(potion_btn):
		potion_btn.visible = combat_hud_on
	if is_instance_valid(art_bar):
		var any_art := false
		var vis_count := 0
		if combat_hud_on and field.get("art_cooldowns") != null:
			var cds: Array = field.art_cooldowns
			var base_cols := [Color("#e8b864"), Color("#d96838"), Color("#8ecae6")]
			for ai in mini(art_btns.size(), cds.size()):
				var unlocked: bool = camp.is_combat_art_unlocked(ai) if camp.has_method("is_combat_art_unlocked") else true
				art_btns[ai].visible = unlocked
				if not unlocked:
					continue
				any_art = true
				vis_count += 1
				var cd := float(cds[ai])
				var ready := cd <= 0.05
				art_styles[ai].fill = Color("#241d15f2") if ready else Color("#141618cc")
				art_styles[ai].accent = base_cols[ai] if ready else Color("#52575c")
				art_cd_labels[ai].text = "" if ready else "%.1f" % cd
				art_btns[ai].modulate = Color(1.0, 1.0, 1.0, 1.0) if ready else Color(0.68, 0.70, 0.74, 0.85)
				art_btns[ai].queue_redraw()
		art_bar.visible = combat_hud_on and any_art
		if art_bar.visible:
			var half_w := float(vis_count * 64 + maxi(0, vis_count - 1) * 10) * 0.5
			art_bar.offset_left = -half_w
			art_bar.offset_right = half_w
	clock_plate.visible = not camp.finished
	loot_ring.visible = (not field.night) and loot_total > 0 and not finale
	if not loot_ring.visible and is_instance_valid(loot_tooltip):
		loot_tooltip.hide()
	if not combat_hud_on and _hover_key in ["hp", "fire_br", "oil"] and is_instance_valid(hud_tooltip):
		hud_tooltip.hide()
	if moonlit != field.night:
		moonlit = field.night
		emblem.queue_redraw()
	var active_boss = field.active_boss() if field.night else null
	phase_text.text = mode
	var day_label := ("第%d夜 · " % (field.stage.campaign.active + 1)) if field.night and field.stage.campaign.active < field.stage.campaign.Sites.MAIN_COUNT else ""
	chapter.text = clock_region if not clock_region.is_empty() else "%s%s" % [day_label, field.manifest.title]
	if field.night and field.combat.enemy_sys.dawn_light:
		if active_boss != null or field.spawner.remaining() > 0:
			phase_text.text = "长夜未尽"
			chapter.text = "击败首领方可破晓"
		else:
			phase_text.text = "晨光焚敌"
	if marching:
		chapter.text = "返回营地" if opened else "前往下一营火"
	_last_fire_tip = "营火 %d/100 · 归零失守 · I 添火" % ceili(field.fire_hp)
	if camp.walking_to_stele: chapter.text = "雪盆孤碑"
	hearth.visible = false
	hearth.value = field.fire_hp
	_refresh_health(field)
	var fraction: float = field.combat.player_hp / maxf(1.0, field.combat.player_hp_max)
	danger_edges.visible = fraction > 0.0 and fraction < LOW_HEALTH_RATIO
	if danger_edges.visible:
		danger_edges.modulate.a = 0.77 * clampf(1.0 - fraction / LOW_HEALTH_RATIO, 0.0, 1.0)
	oil.value = field.oil
	oil_num_lbl.text = "%d" % ceili(oil.value)
	_oil_value = field.oil
	_oil_lit = field.lantern_on
	if is_instance_valid(oil_ring):
		oil_ring.queue_redraw()
	_last_oil_tip = "灯油 %d/100 · F 开关灯 · O 补油" % ceili(oil.value)
	ember_count_lbl.text = "%d" % field.run.embers
	bone_count_lbl.text = "%d" % field.run.bone
	inventory.text = "余烬 %d  骨材 %d" % [field.run.embers, field.run.bone]
	_last_ember_tip = "余烬 %d · 用于添火补油与升级图纸" % field.run.embers
	_last_bone_tip = "骨材 %d · 用于建造围栏与修复工事" % field.run.bone
	if not _hover_key.is_empty():
		var a: Control = clock_plate if _hover_key == "fire" else (fire_row if _hover_key == "fire_br" else (hp_row if _hover_key == "hp" else (oil_ring if _hover_key == "oil" else (ember_slot if _hover_key == "ember" else bone_slot))))
		_refresh_hud_tooltip(a, _hover_key == "fire")
	var legacy = field.stage.campaign.legacy
	rank.text = "经验　%d / %d" % [legacy.xp, legacy.threshold()] if field.night and not legacy.fully_trained() else ""
	if not rank.text.is_empty() and legacy.pending > 0:
		rank.text += " · 待选 %d" % legacy.pending
	refresh_skills(legacy.levels, field.night)
	if is_instance_valid(auto_attack_btn):
		auto_attack_btn.hide()
	if is_instance_valid(potion_btn):
		var pcount: int = int(field.run.potions)
		var pcd: float = float(field.combat.player_sys.potion_cooldown)
		potion_btn.text = "Q ×%d" % pcount if pcd <= 0.05 else "Q %.0fs" % ceilf(pcd)
		var usable: bool = pcount > 0 and pcd <= 0.05
		_potion_btn_style.fill = Color("#13281fe8") if usable else Color("#181c1acc")
		_potion_btn_style.accent = Color("#6fcf97") if usable else Color("#535d57")
		potion_btn.add_theme_color_override("font_color", Color("#c8f5d6") if usable else Color("#8a948e"))
		potion_btn.tooltip_text = "疗伤药水 ×%d / %d（按 Q 随时恢复约四成生命，冷却 5 秒，探索补给可拾取）" % [pcount, RunState.MAX_POTIONS]
		potion_btn.queue_redraw()
	guide_label.text = guide_text
	guide_plate.visible = not guide_text.is_empty() and not bulletin.visible
	if guide_plate.visible:
		var span := clampf(Atlas.HEADER.get_string_size(guide_text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x + 44.,224.,620.)
		guide_plate.offset_left = -span*.5
		guide_plate.offset_right = span*.5
		guide_plate.offset_top = 102.
		guide_plate.offset_bottom = 140.
		guide_label.size = Vector2(span-32.,28.)
	var top_stack_y := 103.0
	if active_boss != null:
		boss_plate.show()
		boss_plate.offset_top = top_stack_y
		boss_plate.offset_bottom = top_stack_y + 46.0
		boss_label.text = "%s  (%d / %d)" % [active_boss.boss_title, ceili(active_boss.health), ceili(active_boss.max_health)]
		boss_bar.max_value = active_boss.max_health
		boss_bar.value = active_boss.health
		guide_plate.hide()
	else:
		boss_plate.hide()
	bulletin.position.y = (boss_plate.offset_bottom + 6.0) if boss_plate.visible else top_stack_y
	if camp.failed:
		epilogue_meta.text = "第 %d 轮远征  ·  已铸誓言 %d  ·  随身遗物 %d  ·  本轮升级 %d 次" % [
			int(field.run.cycle), field.run.oaths.size(), field.run.relics.size(), int(legacy.learned)]
		epilogue_plate.show()
	else:
		epilogue_plate.hide()
	var show_note: bool = not action.is_empty() and not camp.finished and not camp.failed
	_set_prompt_visible(note, show_note, camp.finished or camp.failed or camp.retreat_left > 0. or camp.dawn_left > 0.)
	if show_note:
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

func _set_prompt_visible(panel: Control, wanted: bool, immediate := false) -> void:
	if immediate:
		fading_prompts.erase(panel)
		panel.modulate.a = float(wanted)
		panel.visible = wanted
		return
	if not panel.visible:
		if not wanted:
			return
		panel.modulate.a = 0.
		panel.show()
	if panel.modulate.a == float(wanted):
		fading_prompts.erase(panel)
		panel.visible = wanted
	else:
		fading_prompts[panel] = wanted

func advance_prompt_fades(delta: float) -> void:
	for panel: Control in fading_prompts.keys():
		var wanted := fading_prompts[panel]
		var duration := PROMPT_FADE_IN if wanted else PROMPT_FADE_OUT
		panel.modulate.a = move_toward(panel.modulate.a, float(wanted), delta / duration)
		if panel.modulate.a == float(wanted):
			panel.visible = wanted
			fading_prompts.erase(panel)

func _make_world_chip(chip_id: String) -> Dictionary:
	var is_canopy := chip_id == "hearth_night"
	var panel := Panel.new()
	panel.name = "WorldChip_" + chip_id
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.z_index = 11 if is_canopy else 6
	var style := Atlas.InkPlate.new()
	style.fill = Color("#21170ee8") if is_canopy else Color("#1b1510de")
	style.accent = Color("#f6c774") if is_canopy else Color("#c8a86b")
	style.chamfer = 8.0 if is_canopy else 6.0
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var hint := InputHints.new()
	panel.add_child(hint)
	hint.configure(16 if is_canopy else 15, GOLD)
	hint.position = Vector2(10, 5)
	var sub := Atlas.label(panel, "", Rect2(10, 31, 200, 18), 12, Color("#dfd1b4"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.language = "zh_CN"
	sub.hide()
	var bar := gauge(panel, "", Rect2(10, 34, 120, 3), GOLD)
	bar.hide()
	panel.hide()
	return {
		"panel": panel, "hint": hint, "sub": sub, "bar": bar,
		"active": false, "anchor": null, "world_pos": Vector3.ZERO, "offset": Vector2.ZERO, "size": Vector2(44, 34)
	}

func _measure_hint_width(words: String) -> float:
	var font_h: Font = Atlas.HEADER
	var w := 0.0
	var offset := 0
	if InputHints._pattern.get_pattern().is_empty():
		var tmp := InputHints.new()
		tmp.configure(15, GOLD)
		tmp.free()
	for token in InputHints._pattern.search_all(words):
		var seg := words.substr(offset, token.get_start() - offset)
		if not seg.is_empty():
			w += font_h.get_string_size(seg, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var key := token.get_string()
		var tex := InputHints.cap_texture(key)
		w += roundf(tex.region.size.x * 0.5) + 4.0
		offset = token.get_end()
	var tail := words.substr(offset)
	if not tail.is_empty():
		w += font_h.get_string_size(tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	return w

func clear_world_chips(immediate := false) -> void:
	for chip: Dictionary in world_chips.values():
		chip.active = false
		if immediate:
			_set_prompt_visible(chip.panel, false, true)
	for badge: Panel in work_e_badges:
		if is_instance_valid(badge):
			badge.hide()

func _get_work_e_badge(index: int) -> Panel:
	while work_e_badges.size() <= index:
		var badge := Panel.new()
		badge.name = "WorkEBadge_%d" % work_e_badges.size()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.z_index = 8
		badge.size = Vector2(28, 28)
		var st := Atlas.InkPlate.new()
		st.fill = Color("#1e1710eb")
		st.accent = Color("#e8c87e")
		st.chamfer = 4.0
		badge.add_theme_stylebox_override("panel", st)
		var lbl := Atlas.label(badge, "E", Rect2(0, 1, 28, 26), 14, Color("#fff0be"), true)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		outline(lbl)
		badge.hide()
		add_child(badge)
		work_e_badges.append(badge)
	return work_e_badges[index]

func sync_work_e_badges(cam: Camera3D, positions: Array[Vector3]) -> void:
	var shown := 0
	if visible and cam != null:
		var vp := get_viewport_rect().size
		for world_pos: Vector3 in positions:
			if cam.is_position_behind(world_pos):
				continue
			var sp := cam.unproject_position(world_pos)
			if sp.x < -20.0 or sp.x > vp.x + 20.0 or sp.y < -20.0 or sp.y > vp.y + 20.0:
				continue
			var badge := _get_work_e_badge(shown)
			badge.position = Vector2(
				clampf(sp.x - 14.0, 8.0, vp.x - 36.0),
				clampf(sp.y - 14.0, 8.0, vp.y - 36.0)
			)
			badge.show()
			shown += 1
	for i in range(shown, work_e_badges.size()):
		if is_instance_valid(work_e_badges[i]):
			work_e_badges[i].hide()

func set_world_chip(chip_id: String, world_pos: Vector3, text: String, sub_text := "", progress := -1.0, screen_offset := Vector2(26, -20), moving_anchor: StringName = &"") -> void:
	if not world_chips.has(chip_id):
		return
	var chip: Dictionary = world_chips[chip_id]
	if text.is_empty():
		chip.active = false
		return
	if chip_id == "object":
		var anchor: Variant = Vector2(world_pos.x, world_pos.z) if moving_anchor.is_empty() else moving_anchor
		if chip.panel.visible and not is_same(chip.anchor, anchor):
			# Keep the outgoing hint on its own object while the new one appears.
			var next: Dictionary = world_chips["departing_object"]
			if not is_same(next.anchor, anchor):
				_set_prompt_visible(next.panel, false, true)
			chip.active = false
			world_chips["departing_object"] = chip
			world_chips["object"] = next
			chip = next
		chip.anchor = anchor
	var hint: InputHints = chip.hint
	var sub: Label = chip.sub
	var bar: ProgressBar = chip.bar
	var text_w := clampf(_measure_hint_width(text) + 12.0, 26.0, 320.0)
	var sub_w := 0.0
	if not sub_text.is_empty():
		sub_w = clampf(Atlas.BODY.get_string_size(sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 8.0, 60.0, 320.0)
	var inner_w := maxf(text_w, sub_w)
	if progress >= 0.0:
		inner_w = maxf(inner_w, 132.0)
	hint.set_hint(text, inner_w)
	hint.position = Vector2(10.0, 5.0)
	var bottom := 5.0 + maxf(25.0, hint.size.y)
	sub.visible = not sub_text.is_empty()
	if sub.visible:
		sub.text = sub_text
		sub.position = Vector2(10.0, bottom + 2.0)
		sub.size = Vector2(inner_w, 0.0)
		sub.size.y = maxf(16.0, sub.get_minimum_size().y)
		bottom = sub.position.y + sub.size.y
	bar.visible = progress >= 0.0
	if bar.visible:
		bar.value = clampf(progress, 0.0, 1.0) * 100.0
		bar.position = Vector2(10.0, bottom + 4.0)
		bar.size = Vector2(inner_w, 3.0)
		bottom = bar.position.y + bar.size.y
	var total := Vector2(inner_w + 20.0, bottom + 6.0)
	chip.panel.size = total
	chip.size = total
	chip.world_pos = world_pos
	chip.offset = screen_offset
	chip.active = true

func show_corner_hint(id: String, text: String, location: Label, bearing: Label) -> void:
	set_world_chip(id, Vector3.ZERO, text)
	var panel: Panel = world_chips[id].panel
	panel.global_position = Vector2(location.get_global_rect().position.x, bearing.get_global_rect().end.y + 8.)

func _project_chip(chip: Dictionary, cam: Camera3D) -> bool:
	var panel: Panel = chip.panel
	if not chip.active and not panel.visible:
		return false
	var on_screen := visible and not cam.is_position_behind(chip.world_pos)
	_set_prompt_visible(panel, chip.active and on_screen, not on_screen)
	return panel.visible

func _watcher_screen_rect(cam: Camera3D, feet: Vector3, with_health: bool) -> Rect2:
	var top := cam.unproject_position(feet + Vector3.UP * 2.28)
	var bottom := cam.unproject_position(feet)
	var half_width := absf(cam.unproject_position(feet + cam.global_basis.x * .52).x - bottom.x)
	var body := Rect2(top - Vector2(half_width, 0.), Vector2(2. * half_width, bottom.y - top.y))
	if with_health:
		body = body.merge(Rect2(top - Vector2(watcher.size.x * .5, watcher.size.y + 4.), watcher.size))
	return body.grow(5.)

func sync_world_chips(cam: Camera3D, feet := Vector3.INF) -> void:
	if not is_instance_valid(cam):
		return
	var vp := get_viewport_rect().size
	var placed: Array[Rect2] = []
	var has_campfire_bar := is_instance_valid(campfire_plate) and campfire_plate.visible
	var campfire_rect := Rect2(campfire_plate.position, campfire_plate.size) if has_campfire_bar else Rect2()
	if feet.is_finite(): placed.append(_watcher_screen_rect(cam, feet, has_campfire_bar))
	if has_campfire_bar:
		placed.append(campfire_rect)
	var build: Dictionary = world_chips.hearth_build
	_set_prompt_visible(build.panel, build.active and visible, not build.active)
	if build.panel.visible:
		placed.append(Rect2(build.panel.position, build.size))
	var night: Dictionary = world_chips.hearth_night
	if _project_chip(night, cam):
		var screen := cam.unproject_position(night.world_pos)
		var sz: Vector2 = night.size
		var pos := Vector2(
			clampf(screen.x - sz.x * .5, 14., maxf(14., vp.x - sz.x - 14.)),
			clampf(screen.y - sz.y - 14., 96., maxf(96., vp.y - sz.y - 24.)))
		if has_campfire_bar and Rect2(pos, sz).grow(6.).intersects(campfire_rect):
			pos.y = maxf(96., campfire_rect.position.y - sz.y - 8.)
		night.panel.position = pos
		placed.append(Rect2(pos, sz))
	# Tier 2 (Object/world interaction layer, z_index=6): stays clear of Tier 1 canopy chips.
	for chip_id in ["object", "hearth_fuel", "departing_object"]:
		var chip: Dictionary = world_chips[chip_id]
		var panel: Panel = chip.panel
		if not _project_chip(chip, cam):
			continue
		var sp := cam.unproject_position(chip.world_pos)
		var sz: Vector2 = chip.size
		var pos := Vector2(sp.x - sz.x * 0.5 + chip.offset.x, sp.y - sz.y * 0.5 + chip.offset.y)
		pos.x = clampf(pos.x, 14.0, maxf(14.0, vp.x - sz.x - 14.0))
		pos.y = clampf(pos.y, 90.0, maxf(90.0, vp.y - sz.y - 24.0))
		# De-overlap against Tier 1 canopy & previously placed Tier 2 chips
		for _iter in 3:
			var rect := Rect2(pos, sz)
			var shifted := false
			for other in placed:
				if rect.grow(6.0).intersects(other):
					if pos.y + sz.y * 0.5 <= other.get_center().y:
						pos.y = maxf(90.0, other.position.y - sz.y - 8.0)
					else:
						pos.y = minf(vp.y - sz.y - 24.0, other.end.y + 8.0)
					shifted = true
			if not shifted:
				break
		panel.position = pos
		placed.append(Rect2(pos, sz))

func sync_auto_attack_follow(cam: Camera3D, walker_pos: Vector3, active_night: bool, has_enemies: bool, chosen_once: bool, enabled: bool, show_follow_badge := true) -> void:
	var head_world := walker_pos + Vector3.UP * 2.28
	watcher.visible = visible and active_night and is_instance_valid(cam) and not cam.is_position_behind(head_world)
	if watcher.visible:
		watcher.position = cam.unproject_position(head_world) - Vector2(watcher.size.x * .5, watcher.size.y + 4.)
	if not is_instance_valid(auto_attack_head_btn) or not is_instance_valid(auto_attack_follow_btn):
		return
	if not visible or not active_night or not is_instance_valid(cam):
		auto_attack_head_btn.hide()
		auto_attack_follow_btn.hide()
		return
	var vp := get_viewport_rect().size
	if not chosen_once and has_enemies:
		auto_attack_follow_btn.hide()
		if cam.is_position_behind(head_world):
			auto_attack_head_btn.hide()
			return
		var sp := cam.unproject_position(head_world)
		var sz := auto_attack_head_btn.size
		var pos := Vector2(
			clampf(sp.x - sz.x * 0.5, 16.0, maxf(16.0, vp.x - sz.x - 16.0)),
			clampf(sp.y - sz.y - watcher.size.y - 14.0 - (healing.size.y if healing.visible else 0.), 96.0, maxf(96.0, vp.y - sz.y - 24.0))
		)
		auto_attack_head_btn.position = pos
		auto_attack_head_btn.text = "开启自动攻击 [V]"
		auto_attack_head_btn.show()
	elif chosen_once and show_follow_badge:
		auto_attack_head_btn.hide()
		var badge_world := walker_pos + Vector3.UP * 0.35
		if cam.is_position_behind(badge_world):
			auto_attack_follow_btn.hide()
			return
		var sp := cam.unproject_position(badge_world)
		var sz := auto_attack_follow_btn.size
		auto_attack_follow_btn.position = Vector2(
			clampf(sp.x + 24.0, 12.0, maxf(12.0, vp.x - sz.x - 12.0)),
			clampf(sp.y + 4.0, 96.0, maxf(96.0, vp.y - sz.y - 12.0))
		)
		if enabled:
			_auto_attack_follow_style.fill = Color("#422d14f2")
			_auto_attack_follow_style.accent = Color("#ffd97d")
			auto_attack_follow_btn.add_theme_color_override("font_color", Color("#fff3c2"))
			auto_attack_follow_btn.add_theme_color_override("font_hover_color", Color("#ffffff"))
			auto_attack_follow_btn.modulate = Color(1.06, 1.02, 0.94, 1.0)
			auto_attack_follow_btn.tooltip_text = "自动攻击：已开启（按 V 或点击关闭）"
		else:
			_auto_attack_follow_style.fill = Color("#141716cc")
			_auto_attack_follow_style.accent = Color("#58615b")
			auto_attack_follow_btn.add_theme_color_override("font_color", Color("#7d857f"))
			auto_attack_follow_btn.add_theme_color_override("font_hover_color", Color("#cfd6d0"))
			auto_attack_follow_btn.modulate = Color(0.84, 0.84, 0.84, 0.72)
			auto_attack_follow_btn.tooltip_text = "自动攻击：已关闭（按 V 或点击开启）"
		auto_attack_follow_btn.show()
		auto_attack_follow_btn.queue_redraw()
	else:
		auto_attack_head_btn.hide()
		auto_attack_follow_btn.hide()

func _build_campfire_overhead() -> void:
	campfire_plate = Panel.new()
	campfire_plate.name = "CampfireOverheadBar"
	campfire_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	campfire_plate.size = Vector2(154.0, 38.0)
	campfire_plate.z_index = 8
	_campfire_style = Atlas.InkPlate.new()
	_campfire_style.fill = Color("#1c150fe0")
	_campfire_style.accent = Color("#c99e5b")
	_campfire_style.chamfer = 7.0
	campfire_plate.add_theme_stylebox_override("panel", _campfire_style)
	add_child(campfire_plate)

	_campfire_glow = Control.new()
	_campfire_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_campfire_glow.show_behind_parent = true
	_campfire_glow.position = Vector2(-5.0, -5.0)
	_campfire_glow.size = campfire_plate.size + Vector2(10.0, 10.0)
	_campfire_glow.draw.connect(_draw_campfire_glow)
	campfire_plate.add_child(_campfire_glow)

	_campfire_icon = Control.new()
	_campfire_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_campfire_icon.position = Vector2(8.0, 4.0)
	_campfire_icon.size = Vector2(16.0, 16.0)
	_campfire_icon.draw.connect(_draw_campfire_icon)
	campfire_plate.add_child(_campfire_icon)

	campfire_title = Atlas.label(campfire_plate, "营火", Rect2(26.0, 2.0, 64.0, 18.0), 13, PAPER, true)
	outline(campfire_title)

	campfire_value = Atlas.label(campfire_plate, "100 / 100", Rect2(76.0, 2.0, 70.0, 18.0), 13, GOLD, true)
	campfire_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	outline(campfire_value)

	campfire_bar = ProgressBar.new()
	campfire_bar.position = Vector2(9.0, 23.0)
	campfire_bar.size = Vector2(136.0, 8.0)
	campfire_bar.max_value = 100.0
	campfire_bar.value = 100.0
	campfire_bar.step = 0.0
	campfire_bar.show_percentage = false
	campfire_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#28201b")
	campfire_bar.add_theme_stylebox_override("background", bg)
	_campfire_bar_fill = StyleBoxFlat.new()
	_campfire_bar_fill.bg_color = Color("#f5b24e")
	campfire_bar.add_theme_stylebox_override("fill", _campfire_bar_fill)
	campfire_plate.add_child(campfire_bar)

	campfire_damage_band = ColorRect.new()
	campfire_damage_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	campfire_damage_band.color = Color("#fff3d4")
	campfire_damage_band.size.y = campfire_bar.size.y
	campfire_bar.add_child(campfire_damage_band)
	campfire_bar.move_child(campfire_damage_band, 0)
	campfire_damage_band.hide()

	var rim_panel := Panel.new()
	rim_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	campfire_bar.add_child(rim_panel)
	rim_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_campfire_bar_rim = StyleBoxFlat.new()
	_campfire_bar_rim.draw_center = false
	_campfire_bar_rim.set_border_width_all(1)
	_campfire_bar_rim.border_color = Color("#9b7c4f")
	rim_panel.add_theme_stylebox_override("panel", _campfire_bar_rim)

	campfire_alert = Atlas.label(campfire_plate, "", Rect2(8.0, 34.0, 172.0, 18.0), 12, Color("#ffd18a"), true)
	campfire_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outline(campfire_alert)
	campfire_alert.hide()
	campfire_plate.hide()

func _draw_campfire_glow() -> void:
	if _campfire_glow_color.a <= 0.01:
		return
	var outer := Rect2(Vector2.ZERO, _campfire_glow.size)
	_campfire_glow.draw_rect(outer, Color(_campfire_glow_color, _campfire_glow_color.a * 0.24), true)
	_campfire_glow.draw_rect(outer.grow(-1.0), _campfire_glow_color, false, 2.0)

func _draw_campfire_icon() -> void:
	var c := Vector2(8.0, 8.0)
	var flame_pts := PackedVector2Array([
		c + Vector2(0.0, -6.4), c + Vector2(4.2, -0.4), c + Vector2(5.0, 3.4),
		c + Vector2(2.1, 5.8), c + Vector2(-2.1, 5.8), c + Vector2(-5.0, 3.4), c + Vector2(-4.2, -0.4)
	])
	_campfire_icon.draw_colored_polygon(flame_pts, _campfire_icon_color)
	_campfire_icon.draw_polyline(flame_pts + PackedVector2Array([flame_pts[0]]), Color("#22120a"), 1.1, true)
	var core_pts := PackedVector2Array([c + Vector2(0.0, -2.0), c + Vector2(2.2, 2.6), c + Vector2(0.0, 4.7), c + Vector2(-2.2, 2.6)])
	_campfire_icon.draw_colored_polygon(core_pts, _campfire_core_color)

func flash_campfire_hit() -> void:
	_campfire_hit_flash = 0.45

func _sync_fire_emergency(fire_hp: float, enabled: bool, delta: float) -> void:
	var fire_low_active: bool = enabled and fire_hp > 0.0 and fire_hp <= CAMPFIRE_LOW_HP
	var fire_crit_active: bool = fire_low_active and fire_hp <= CAMPFIRE_CRIT_HP
	if fire_low_active:
		_fire_warn_phase = fmod(_fire_warn_phase + delta * (15.0 if fire_crit_active else 7.0), TAU)
	else:
		_fire_warn_phase = 0.0
	var f_wave := (0.5 + 0.5 * sin(_fire_warn_phase)) if fire_low_active else 0.0
	if is_instance_valid(fire_danger_edges):
		fire_danger_edges.visible = fire_low_active
		if fire_low_active:
			if fire_crit_active:
				fire_danger_edges.color = Color("#ff1810").lerp(Color("#ff621c"), f_wave)
				fire_danger_edges.modulate.a = lerpf(0.62, 0.98, f_wave)
			else:
				fire_danger_edges.color = Color("#e83814").lerp(Color("#ff7b24"), f_wave)
				fire_danger_edges.modulate.a = lerpf(0.28, 0.58, f_wave)
	if is_instance_valid(fire_bar_br):
		fire_bar_br.value = fire_hp
		fire_num_lbl.text = "%d" % ceili(fire_hp)
		var f_fill := fire_bar_br.get_theme_stylebox("fill") as StyleBoxFlat
		if f_fill:
			if fire_crit_active:
				f_fill.bg_color = Color("#ff241c").lerp(Color("#fff09c"), f_wave)
			elif fire_low_active:
				f_fill.bg_color = Color("#ff5b2e").lerp(Color("#ffd26b"), f_wave)
			else:
				f_fill.bg_color = Color("#ffae51")
		fire_num_lbl.add_theme_color_override("font_color", Color("#ff6854").lerp(Color("#ffffff"), f_wave) if fire_crit_active else (Color("#ffbe78") if fire_low_active else PAPER))

func sync_campfire_overhead(cam: Camera3D, fire_world: Vector3, fire_hp: float, show_bar: bool, active_night: bool, delta := 0.0, field_id := 0, feet := Vector3.INF) -> void:
	if not is_instance_valid(campfire_plate):
		return
	var clamped_hp := clampf(fire_hp, 0.0, 100.0)
	_sync_fire_emergency(clamped_hp, visible and show_bar and active_night, delta)
	if field_id != 0 and field_id != _campfire_field_id:
		_campfire_field_id = field_id
		_campfire_prev_hp = clamped_hp
		_campfire_hit_flash = 0.0
		if campfire_damage_tween:
			campfire_damage_tween.kill()
		campfire_damage_band.hide()
	if not visible or not show_bar or not is_instance_valid(cam):
		campfire_plate.hide()
		_campfire_prev_hp = clamped_hp
		return
	_campfire_hit_flash = maxf(0.0, _campfire_hit_flash - delta)
	var low_state := 2 if clamped_hp <= CAMPFIRE_CRIT_HP else (1 if clamped_hp <= CAMPFIRE_LOW_HP else 0)
	if low_state == 2:
		_campfire_pulse = fmod(_campfire_pulse + delta * 11.5, TAU)
	elif low_state == 1:
		_campfire_pulse = fmod(_campfire_pulse + delta * 6.0, TAU)
	else:
		_campfire_pulse = 0.0
	var sz := Vector2(188.0, 54.0) if low_state > 0 else Vector2(154.0, 38.0)
	campfire_plate.size = sz
	_campfire_glow.size = sz + Vector2(10.0, 10.0)
	campfire_value.position = Vector2(sz.x - 82.0, 2.0)
	campfire_value.size = Vector2(74.0, 18.0)
	campfire_bar.size = Vector2(sz.x - 18.0, 8.0)
	campfire_damage_band.size.y = campfire_bar.size.y
	campfire_alert.visible = low_state > 0
	if campfire_alert.visible:
		campfire_alert.size = Vector2(sz.x - 16.0, 18.0)
		campfire_alert.text = "⚠ 即将熄灭！按 I 添火" if low_state == 2 else "⚠ 火势偏低 · 按 I 添火"

	var prev_hp := _campfire_prev_hp
	campfire_bar.value = clamped_hp
	if clamped_hp < prev_hp - 1.5:
		if campfire_damage_tween:
			campfire_damage_tween.kill()
		var edge := campfire_bar.size.x * (prev_hp / 100.0)
		if campfire_damage_band.visible:
			edge = maxf(edge, campfire_damage_band.get_rect().end.x)
		campfire_damage_band.position.x = campfire_bar.size.x * campfire_bar.ratio
		campfire_damage_band.size.x = maxf(0.0, edge - campfire_damage_band.position.x)
		campfire_damage_band.show()
		campfire_damage_tween = create_tween()
		campfire_damage_tween.tween_interval(0.16)
		campfire_damage_tween.tween_property(campfire_damage_band, "size:x", 0.0, 0.34).set_trans(Tween.TRANS_SINE)
		campfire_damage_tween.tween_callback(campfire_damage_band.hide)
	elif clamped_hp > prev_hp + 0.5:
		if campfire_damage_tween:
			campfire_damage_tween.kill()
		campfire_damage_band.hide()
	_campfire_prev_hp = clamped_hp

	var vp := get_viewport_rect().size
	var behind := cam.is_position_behind(fire_world)
	var sp := cam.unproject_position(fire_world)
	var on_screen := (not behind) and sp.x >= 8.0 and sp.x <= vp.x - 8.0 and sp.y >= 72.0 and sp.y <= vp.y - 16.0
	var pos := Vector2.ZERO
	if on_screen:
		pos = Vector2(
			clampf(sp.x - sz.x * 0.5, 14.0, maxf(14.0, vp.x - sz.x - 14.0)),
			clampf(sp.y - sz.y, 92.0, maxf(92.0, vp.y - sz.y - 24.0))
		)
		if feet.is_finite():
			var body := _watcher_screen_rect(cam, feet, true)
			if Rect2(pos, sz).intersects(body):
				pos.y = maxf(8., body.position.y - sz.y - 6.)
		campfire_title.text = "营火"
	elif active_night and low_state > 0:
		var dir := sp - vp * 0.5
		if behind:
			dir = -dir
		if dir.length_squared() < 0.001:
			dir = Vector2.DOWN
		else:
			dir = dir.normalized()
		var min_x := 18.0
		var max_x := maxf(min_x, vp.x - sz.x - 18.0)
		var min_y := 98.0
		var max_y := maxf(min_y, vp.y - sz.y - 112.0)
		var center := Vector2((min_x + max_x) * 0.5, (min_y + max_y) * 0.5)
		var half_w := maxf(1.0, (max_x - min_x) * 0.5)
		var half_h := maxf(1.0, (max_y - min_y) * 0.5)
		var scale_t := minf(half_w / maxf(absf(dir.x), 0.001), half_h / maxf(absf(dir.y), 0.001))
		pos = Vector2(
			clampf(center.x + dir.x * scale_t, min_x, max_x),
			clampf(center.y + dir.y * scale_t, min_y, max_y)
		)
		var arrow := ("▶" if dir.x > 0.0 else "◀") if absf(dir.x) >= absf(dir.y) else ("▼" if dir.y > 0.0 else "▲")
		campfire_title.text = "%s 营火" % arrow
	else:
		campfire_plate.hide()
		return

	campfire_value.text = "%d / 100" % ceili(clamped_hp)
	campfire_plate.position = pos
	campfire_plate.show()
	var hit := clampf(_campfire_hit_flash / 0.45, 0.0, 1.0)
	# Moving the plate or changing its fill amount reuses the same painted frame.
	var steady_band := int(clamped_hp <= 60.0) if low_state == 0 and hit <= 0.01 else -1
	if steady_band >= 0 and steady_band == _campfire_steady_band:
		return
	_campfire_steady_band = steady_band
	var wave := (0.5 + 0.5 * sin(_campfire_pulse)) if low_state > 0 else 0.0
	var bar_col := Color("#f5b24e")
	var plate_fill := Color("#1c150fe0")
	var plate_accent := Color("#c99e5b")
	var rim_col := Color("#9b7c4f")
	var value_col := GOLD
	_campfire_icon_color = Color("#ff9d42")
	_campfire_core_color = Color("#ffe89c")
	_campfire_glow_color = Color.TRANSPARENT

	if low_state == 2:
		bar_col = Color("#e02d2b").lerp(Color("#ffe08a"), wave)
		plate_fill = Color("#2d0d0df0").lerp(Color("#691714f8"), wave)
		plate_accent = Color("#e03a32").lerp(Color("#fff099"), wave)
		rim_col = plate_accent
		value_col = Color("#ff8a78").lerp(Color("#ffffff"), wave)
		_campfire_icon_color = Color("#ff3d2e").lerp(Color("#ffe38a"), wave)
		_campfire_core_color = Color("#fff3bd")
		_campfire_glow_color = Color("#ff4c36", lerpf(0.32, 0.92, wave))
		campfire_alert.add_theme_color_override("font_color", Color("#ff8d7a").lerp(Color("#ffffff"), wave))
	elif low_state == 1:
		bar_col = Color("#e65435").lerp(Color("#ffbc5c"), wave)
		plate_fill = Color("#24130ee8").lerp(Color("#491e12f2"), wave)
		plate_accent = Color("#c45c36").lerp(Color("#ffd67d"), wave)
		rim_col = plate_accent
		value_col = Color("#ffb37c").lerp(Color("#fff2c9"), wave)
		_campfire_icon_color = Color("#ff6b35").lerp(Color("#ffd06b"), wave)
		_campfire_core_color = Color("#ffefb0")
		_campfire_glow_color = Color("#ff8a42", lerpf(0.18, 0.65, wave))
		campfire_alert.add_theme_color_override("font_color", Color("#ffba80").lerp(Color("#fff4cc"), wave))
	elif clamped_hp <= 60.0:
		bar_col = Color("#ee8a38")
		value_col = Color("#ffd096")

	if hit > 0.01:
		plate_accent = plate_accent.lerp(Color("#fff1c4"), hit)
		plate_fill = plate_fill.lerp(Color("#542014f4"), hit * 0.7)
		bar_col = bar_col.lerp(Color("#fff0c4"), hit * 0.5)
		_campfire_glow_color = Color("#ff7048", maxf(_campfire_glow_color.a, hit * 0.85))

	_campfire_bar_fill.bg_color = bar_col
	_campfire_bar_rim.border_color = rim_col
	_campfire_style.fill = plate_fill
	_campfire_style.accent = plate_accent
	campfire_value.add_theme_color_override("font_color", value_col)
	campfire_plate.queue_redraw()
	_campfire_glow.queue_redraw()
	_campfire_icon.queue_redraw()


static func _draw_taper_arc(ctrl: Control, center: Vector2, r: float, a0: float, a1: float, width: float, fill: Color, rim: Color) -> void:
	var pts := PackedVector2Array()
	const STEPS := 20
	for i in STEPS + 1:
		var t := float(i) / float(STEPS)
		pts.append(center + Vector2.from_angle(lerpf(a0, a1, t)) * r)
	for i in range(STEPS, -1, -1):
		var t := float(i) / float(STEPS)
		var w := width * sin(clampf(t, 0.02, 0.98) * PI * 0.85) * lerpf(0.25, 1.0, t)
		pts.append(center + Vector2.from_angle(lerpf(a0, a1, t)) * maxf(1.5, r - w))
	ctrl.draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	ctrl.draw_polyline(pts, rim, 1.0, true)


func _draw_combat_art_icon(ctrl: Control, idx: int) -> void:
	var ink := Color("#161918")
	var steel := Color("#bdd0cc")
	var shade := Color("#536c70")
	var brass := Color("#b98550")
	var gold := Color("#e8be76")
	var ivory := Color("#faecc8")
	var ember := Color("#df6d36")
	var rust := Color("#8f291c")
	var ice := Color("#9fd8ec")
	var c := Vector2(23.0, 18.0)
	match idx:
		0: # [1] 回旋斩 — 炽炭与冷钢双弯月旋弧 + 居中斜斩阔剑
			_draw_taper_arc(ctrl, c + Vector2(0, 1), 15.5, -2.55, 0.55, 5.8, rust, ink)
			_draw_taper_arc(ctrl, c + Vector2(0, 1), 15.5, -2.20, 0.55, 3.6, ember, gold)
			_draw_taper_arc(ctrl, c + Vector2(0, 1), 11.8, 0.50, 3.15, 4.4, shade, ink)
			_draw_taper_arc(ctrl, c + Vector2(0, 1), 11.8, 0.85, 3.15, 2.2, ice, ivory)
			# Forged angled greatsword cutting through the vortex
			var blade := PackedVector2Array([
				c + Vector2(13.5, -13.5), c + Vector2(8.2, -10.8), c + Vector2(-4.5, 2.0),
				c + Vector2(-2.0, 4.5), c + Vector2(10.8, -8.2)
			])
			ctrl.draw_colored_polygon(blade, steel)
			ctrl.draw_colored_polygon(PackedVector2Array([c + Vector2(13.5, -13.5), c + Vector2(-3.2, 3.2), c + Vector2(-2.0, 4.5), c + Vector2(10.8, -8.2)]), shade)
			var b_rim := blade.duplicate(); b_rim.append(blade[0])
			ctrl.draw_polyline(b_rim, ink, 1.2, true)
			ctrl.draw_line(c + Vector2(12.2, -12.2), c + Vector2(-2.5, 2.5), ivory, 1.1, true)
			# Crossguard & hilt
			ctrl.draw_line(c + Vector2(-7.8, -0.8), c + Vector2(0.8, 7.8), ink, 4.2, true)
			ctrl.draw_line(c + Vector2(-7.4, -0.4), c + Vector2(0.4, 7.4), gold, 2.2, true)
			ctrl.draw_line(c + Vector2(-4.0, 4.0), c + Vector2(-9.5, 9.5), brass, 2.4, true)
			ctrl.draw_circle(c + Vector2(-10.0, 10.0), 2.2, gold)
			# Ember sparks
			for sp: Vector2 in [Vector2(-12, -9), Vector2(15, 2), Vector2(4, 13)]:
				ctrl.draw_circle(c + sp, 1.4, ivory)
		1: # [2] 跃步裂地斩 — 竖直重剑劈裂黑曜岩地脉，熔岩与幽蓝灵焰迸发
			# Shattered obsidian ground slabs + glowing magma/ice fissure
			var rock_l := PackedVector2Array([Vector2(4, 33), Vector2(7, 24), Vector2(16, 22), Vector2(21, 29), Vector2(17, 33)])
			var rock_r := PackedVector2Array([Vector2(42, 33), Vector2(39, 24), Vector2(30, 22), Vector2(25, 29), Vector2(29, 33)])
			ctrl.draw_colored_polygon(rock_l, Color("#2f3940"))
			ctrl.draw_colored_polygon(rock_r, Color("#2f3940"))
			var rl := rock_l.duplicate(); rl.append(rock_l[0])
			var rr := rock_r.duplicate(); rr.append(rock_r[0])
			ctrl.draw_polyline(rl, ink, 1.3, true)
			ctrl.draw_polyline(rr, ink, 1.3, true)
			# Glowing fissure burst (ember + spirit-blue)
			ctrl.draw_colored_polygon(PackedVector2Array([Vector2(23, 33), Vector2(17, 25), Vector2(23, 18), Vector2(29, 25)]), ember)
			ctrl.draw_colored_polygon(PackedVector2Array([Vector2(23, 31), Vector2(20, 25), Vector2(23, 21), Vector2(26, 25)]), ivory)
			ctrl.draw_line(Vector2(15, 25), Vector2(8, 17), ice, 1.8, true)
			ctrl.draw_line(Vector2(31, 25), Vector2(38, 17), ice, 1.8, true)
			ctrl.draw_line(Vector2(19, 24), Vector2(12, 13), gold, 1.5, true)
			ctrl.draw_line(Vector2(27, 24), Vector2(34, 13), gold, 1.5, true)
			# Vertical plunging greatsword
			var sb := PackedVector2Array([Vector2(23, 29), Vector2(19.5, 22), Vector2(20.2, 9), Vector2(25.8, 9), Vector2(26.5, 22)])
			ctrl.draw_colored_polygon(sb, steel)
			ctrl.draw_colored_polygon(PackedVector2Array([Vector2(23, 29), Vector2(23, 9), Vector2(25.8, 9), Vector2(26.5, 22)]), shade)
			var sr := sb.duplicate(); sr.append(sb[0])
			ctrl.draw_polyline(sr, ink, 1.3, true)
			ctrl.draw_line(Vector2(23, 10), Vector2(23, 26), ivory, 1.1, true)
			ctrl.draw_line(Vector2(14.5, 9.5), Vector2(31.5, 9.5), ink, 4.2, true)
			ctrl.draw_line(Vector2(15.5, 9.5), Vector2(30.5, 9.5), gold, 2.2, true)
			ctrl.draw_line(Vector2(23, 3.0), Vector2(23, 8.5), brass, 2.8, true)
			ctrl.draw_circle(Vector2(23, 2.6), 2.2, gold)
		2: # [3] 提灯耀闪 — 锻铁守夜提灯 + 幽蓝与暖金星芒放射
			# Outer engraved astrolabe ring & alternating gold/ice rays
			ctrl.draw_arc(c + Vector2(0, 1), 15.2, 0.0, TAU, 24, Color("#608596aa"), 1.2, true)
			for k in 8:
				var a := float(k) * TAU / 8.0
				var r_in := 9.2 if (k % 2 == 0) else 10.5
				var r_out := 17.5 if (k % 2 == 0) else 14.5
				ctrl.draw_line(c + Vector2(0, 1) + Vector2.from_angle(a) * r_in, c + Vector2(0, 1) + Vector2.from_angle(a) * r_out, gold if (k % 2 == 0) else ice, 2.1 if (k % 2 == 0) else 1.5, true)
			# Lantern glow glass chamber
			var glass := PackedVector2Array([Vector2(17, 13), Vector2(29, 13), Vector2(27.5, 26), Vector2(18.5, 26)])
			ctrl.draw_colored_polygon(glass, Color("#4c8ba8"))
			ctrl.draw_colored_polygon(PackedVector2Array([Vector2(23, 14.5), Vector2(27, 20), Vector2(23, 25), Vector2(19, 20)]), gold)
			ctrl.draw_colored_polygon(PackedVector2Array([Vector2(23, 16.5), Vector2(25.2, 20.5), Vector2(23, 23.5), Vector2(20.8, 20.5)]), ivory)
			# Wrought iron cage, roof cap, handle ring & base
			var roof := PackedVector2Array([Vector2(15, 13), Vector2(23, 7.5), Vector2(31, 13)])
			ctrl.draw_colored_polygon(roof, Color("#3a464a"))
			var rr2 := roof.duplicate(); rr2.append(roof[0])
			ctrl.draw_polyline(rr2, ink, 1.3, true)
			ctrl.draw_arc(Vector2(23, 5.8), 2.5, 0.0, TAU, 12, gold, 1.5, true)
			ctrl.draw_line(Vector2(17, 13), Vector2(18.5, 26), ink, 1.6, true)
			ctrl.draw_line(Vector2(29, 13), Vector2(27.5, 26), ink, 1.6, true)
			ctrl.draw_line(Vector2(23, 13), Vector2(23, 26), Color("#252d30aa"), 1.0, true)
			var base := PackedVector2Array([Vector2(16, 26), Vector2(30, 26), Vector2(31, 29), Vector2(15, 29)])
			ctrl.draw_colored_polygon(base, brass)
			var br := base.duplicate(); br.append(base[0])
			ctrl.draw_polyline(br, ink, 1.2, true)
