extends ColorRect

const Atlas := preload("res://scripts/campaign/AtlasUI.gd")
const Lessons := preload("res://scripts/valley/VigilLessons.gd")
const Glyph := preload("res://scripts/valley/VigilLessonGlyph.gd")
const CLICK_GUARD_MS := 450

var accept_click_at := 0
var fresh_press := false
var campaign
var panel: Panel
var order: Array[String] = []
var locked := false

func open(owner_campaign) -> void:
	campaign = owner_campaign
	color = Color("#16120e70")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()

func refresh() -> void:
	accept_click_at = Time.get_ticks_msec() + CLICK_GUARD_MS
	fresh_press = false
	campaign.current.play_cue("level_up")
	if panel:
		remove_child(panel)
		panel.queue_free()
	panel = Atlas.panel(self, Rect2(0, 0, 832, 418), Atlas.PANEL, Atlas.EDGE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	Atlas.label(panel, "夜战升阶", Rect2(26, 18, 242, 48), 28, Atlas.GOLD, true, true)
	var hint := "选一项本领，继续守夜"
	if not campaign.legacy.journal.has("upgrade"):
		hint = "击敌积累经验。三选一，习得的本领在失守后也会保留。"
	Atlas.label(panel, hint, Rect2(241, 25, 563, 45), 17, Atlas.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	order = campaign.legacy.lesson_offers()
	for i in order.size():
		add_offer(order[i], i)
	locked = false

func add_offer(id: String, index: int) -> void:
	var family := Lessons.family(id)
	var rank: int = campaign.legacy.strength(id) + 1
	var lesson := Lessons.card(id, rank)
	var b := Atlas.button(panel, "", Rect2(24 + 264 * index, 83, 254, 308), choose.bind(id))
	b.accessibility_name = "%s，%s。%s" % [Lessons.NAMES[family], lesson[0], lesson[1]]
	var glyph := Glyph.new()
	glyph.equipment = family
	glyph.technique = id
	glyph.position = Vector2(127, 48)
	b.add_child(glyph)
	Atlas.label(b, str(index+1), Rect2(15, 10, 25, 24), 16, Atlas.GOLD, true)
	centered(b, Lessons.NAMES[family] + "  ·  " + ("第 %d 阶" % rank if id == family else "第 %d 级" % rank), 86, 22, 15, Atlas.MUTED)
	centered(b, str(Lessons.LORE.get(family, "")), 109, 20, 12, Color("#b5a587"))
	centered(b, lesson[0], 132, 40, 24, Atlas.CREAM, true)
	centered(b, lesson[1], 175, 116, 15, Atlas.CREAM)
	if index == 0:
		b.grab_focus()

func centered(parent: Control, caption: String, y: int, height: int, points: int, ink: Color, heading := false) -> void:
	var line := Atlas.label(parent, caption, Rect2(16, y, 222, height), points, ink, heading)
	# Atlas sets text before wrapping. Fit long CJK captions to the card after shaping.
	line.size = Vector2(222, height)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func choose(id: String) -> void:
	if locked or id not in order:
		return
	locked = true
	var book = campaign.legacy
	if not book.learn(id):
		locked = false
		return
	campaign.guide.remember("upgrade")
	campaign.current.play_cue("rite")
	campaign.announce("已习得 · " + str(Lessons.card(id, book.strength(id))[0]))
	if book.pending > 0:
		refresh()
	else:
		campaign.training = null
		hide()
		queue_free()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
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
