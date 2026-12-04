extends ColorRect

const Atlas := preload("res://scripts/ui/AtlasUI.gd")
const Lessons := preload("res://scripts/valley/VigilLessons.gd")
const Glyph := preload("res://scripts/valley/VigilLessonGlyph.gd")
const CLICK_GUARD_MS := 450

var accept_click_at := 0
var fresh_press := false
var campaign
var panel: Panel
var order: Array[String] = []
var locked := false
var cards: Dictionary[String, Button] = {}

const SHADE := Color("#07100edb")
const CARD_W := 248.
const CARD_H := 302.
const INTRO_HOLD := .067
const DARKEN := .14
var presenting := false
var entrance_zoom := 1.0:
	set(value):
		entrance_zoom = value
		fit_spread()

func open(owner_campaign) -> void:
	campaign = owner_campaign
	color = Color(SHADE, 0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(fit_spread)
	refresh(true)

func fit_spread() -> void:
	if not is_instance_valid(panel) or size.x <= 0. or size.y <= 0.:
		return
	var available := (size - Vector2(28, 24)).max(Vector2.ONE)
	var fit := minf(1., minf(available.x / panel.size.x, available.y / panel.size.y))
	panel.scale = Vector2.ONE * fit * entrance_zoom

func refresh(first := false) -> void:
	fresh_press = false
	locked = false
	cards.clear()
	if panel:
		remove_child(panel)
		panel.queue_free()
	# Anchor the whole spread at its centre so the cards move together on resize.
	panel = Panel.new()
	panel.size = Vector2(828, 466)
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	panel.pivot_offset = panel.size * .5
	entrance_zoom = 1.
	var header := Atlas.label(panel, "选择本领", Rect2(190, 0, 448, 45), 33, Atlas.CREAM, true, true)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for x: float in [114., 507.]:
		Atlas.fill(panel, Rect2(x, 26, 207, 1), Color("#a1875966"))
	draw_slots()
	order = campaign.legacy.lesson_offers()
	for i in order.size():
		add_offer(order[i], i)
	if not campaign.legacy.journal.has("upgrade"):
		var tip := Atlas.label(panel, "九件装备中，每次远征最多可选五件。", Rect2(104, 435, 620, 25), 15, Atlas.MUTED)
		tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var original := bool(Engine.get_meta("vigil_original_feedback", false))
	presenting = not original
	accept_click_at = Time.get_ticks_msec() + CLICK_GUARD_MS
	if original:
		color = SHADE
		reveal_cards()
		return
	panel.modulate.a = 0.0
	entrance_zoom = .974
	var reveal := create_tween()
	if first:
		reveal.tween_interval(INTRO_HOLD)
		reveal.tween_property(self, "color", SHADE, DARKEN)
	reveal.tween_callback(reveal_cards)
	reveal.tween_property(panel, "modulate:a", 1.0, .13)
	reveal.parallel().tween_property(self, "entrance_zoom", 1., .13).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reveal.tween_callback(func(): presenting = false)

func reveal_cards() -> void:
	campaign.current.play_cue("level_up")
	cards[order[0]].grab_focus()

func draw_slots() -> void:
	var book = campaign.legacy
	var rack := Atlas.panel(panel, Rect2(234, 56, 360, 48), Color("#18201c"), Color("#71674d"))
	rack.name = "Equipment"
	var title := Atlas.label(rack, "已习得", Rect2(11, 6, 70, 36), 16, Atlas.MUTED, true)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var owned: Array = book.levels.keys()
	for index in Lessons.SLOT_COUNT:
		var gear: String = owned[index] if index < owned.size() else ""
		var total: int = book.strength(gear)
		var slot := Atlas.panel(rack, Rect2(88 + 52 * index, 5, 46, 38), Color("#111714"), Color("#514c3c"))
		slot.name = gear if total > 0 else "Empty%d" % index
		if total > 0:
			slot.mouse_filter = Control.MOUSE_FILTER_PASS
			slot.tooltip_text = "%s · %d 级" % [Lessons.NAMES[gear], total]
			var icon := Glyph.new()
			icon.equipment = gear
			icon.rank = total
			icon.small = true
			icon.position = Vector2(18, 17)
			slot.add_child(icon)
			var level := Atlas.label(slot, str(total), Rect2(29, 21, 14, 14), 11, Atlas.CREAM, true)
			level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func add_offer(id: String, index: int) -> void:
	var family := Lessons.family(id)
	var rank: int = campaign.legacy.strength(id) + 1
	var title: String = Lessons.NAMES[id] if id == "bolt" else Lessons.card(id, rank)[0]
	var effect := Lessons.choice_effect(id, rank)
	if id == "bolt":
		effect = Lessons.BOLT_TRIGGER + "。" + effect
	var b := Atlas.button(panel, "", Rect2(22 + 134 * (3-order.size()) + 268 * index, 118, CARD_W, CARD_H), choose.bind(id))
	cards[id] = b
	b.accessibility_name = "%d，%s。%s，第 %d 级" % [index + 1, title, effect, rank]
	for state in ["normal", "hover", "pressed"]:
		var ink := Atlas.plate(false, state, 8, false)
		ink.fill = Color("#192320") if state == "normal" else Color("#31372b")
		b.add_theme_stylebox_override(state, ink)
	var glyph := Glyph.new()
	glyph.equipment = family
	glyph.rank = rank
	glyph.position = Vector2(CARD_W * .5, 119)
	b.add_child(glyph)
	centered(b, title, 13, 35, 25, Atlas.CREAM, true)
	if id == "bolt":
		glyph.position.y = 84.
		glyph.scale = Vector2.ONE * .49
		draw_bolt_steps(b, rank)
	else:
		var description := centered(b, effect, 197, 50, 17, Atlas.CREAM)
		description.name = "Effect"
		description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		description.add_theme_constant_override("line_spacing", 0)
	Atlas.fill(b, Rect2(32, 271, CARD_W-64, 1), Color("#8f805955"))
	var rank_text := "第 %d 级" % rank
	if rank == 5 and id != "bolt":
		var preview := "%s · %s" % [Lessons.card(id, 6)[0], "终阶已开放" if campaign.legacy.finale_unlocked else "解锁第五关后可选"]
		centered(b, preview, 252, 18, 12, Atlas.GOLD)
	var rank_line := centered(b, rank_text, 272, 26, 16, Atlas.GOLD, true)
	rank_line.name = "Rank"

func draw_bolt_steps(button: Button, offered: int) -> void:
	var trigger := centered(button, Lessons.BOLT_TRIGGER, 121, 21, 14, Atlas.CREAM)
	trigger.name = "Effect"
	for rank in range(1, Lessons.MAX_RANK + 1):
		var ink := Atlas.MUTED
		var marker := ""
		var y := 146 + (rank - 1) * 20
		if rank == offered:
			ink = Atlas.GOLD
			marker = " · 本次"
			Atlas.fill(button, Rect2(16, y, CARD_W - 32, 20), Color("#a784583d"))
		elif rank == offered - 1:
			ink = Color("#bce2d4")
			marker = " · 当前"
			Atlas.fill(button, Rect2(16, y, CARD_W - 32, 20), Color("#57917b38"))
		elif rank == Lessons.MAX_RANK and not campaign.legacy.finale_unlocked:
			marker = " · 锁定"
		var step := Atlas.label(button, "Lv.%d  %s%s" % [rank, Lessons.choice_effect("bolt", rank), marker],
			Rect2(23, y, CARD_W - 42, 20), 13, ink)
		step.name = "BoltLv%d" % rank
		step.autowrap_mode = TextServer.AUTOWRAP_OFF
		step.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if rank == Lessons.MAX_RANK and not campaign.legacy.finale_unlocked:
			step.tooltip_text = "解锁第五关后可选"
			step.mouse_filter = MOUSE_FILTER_PASS

func centered(parent: Control, caption: String, y: int, height: int, points: int, ink: Color, heading := false) -> Label:
	var line := Atlas.label(parent, caption, Rect2(17, y, CARD_W-34, height), points, ink, heading)
	line.language = "zh_CN"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return line

func choose(id: String) -> void:
	if presenting or locked or id not in order:
		return
	locked = true
	var book = campaign.legacy
	if not book.learn(id):
		locked = false
		return
	var original := bool(Engine.get_meta("vigil_original_feedback", false))
	campaign.current.play_cue("rite" if original else "skill_confirm")
	campaign.announce("已习得 · " + str(Lessons.card(id, book.strength(id))[0]))
	if original:
		finish_choice()
		return
	if Lessons.family(id) != "vitality":
		campaign.skill_debuts[Lessons.family(id)] = id
	var picked := cards[id]
	var rank_line := picked.get_node("Rank") as Label
	rank_line.text = "已习得 · 第 %d 级" % book.strength(id)
	rank_line.add_theme_color_override("font_color", Atlas.GOLD)
	var glyph := picked.get_child(0) as Node2D
	var stamp := create_tween()
	# The inked emblem lands on the card while the receipt is already on disk.
	var resting_scale := glyph.scale
	glyph.scale = resting_scale * 1.34
	stamp.tween_property(glyph, "scale", resting_scale * .90, .075).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	for other: Button in cards.values():
		other.focus_mode = Control.FOCUS_NONE
		if other != picked:
			stamp.parallel().tween_property(other, "modulate", Color("#8b8881"), .10)
	stamp.tween_property(glyph, "scale", resting_scale, .12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	stamp.tween_callback(finish_choice)

func finish_choice() -> void:
	if is_queued_for_deletion() or campaign.training != self:
		return
	if campaign.legacy.can_train():
		refresh()
	else:
		campaign.training = null
		hide()
		queue_free()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if locked or presenting:
		if event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			fresh_press = Time.get_ticks_msec() >= accept_click_at
		if not fresh_press:
			get_viewport().set_input_as_handled()
		if not event.pressed:
			fresh_press = false
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var index: int = event.physical_keycode - KEY_1
	if index >= 0 and index < order.size():
		get_viewport().set_input_as_handled()
		choose(order[index])
