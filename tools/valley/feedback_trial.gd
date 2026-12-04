extends Node
## An isolated, repeatable entry into the same playable ValleyVigil scene as the campaign.
signal restarted

class TrialCampaign extends "res://scripts/valley/ValleyVigil.gd":
	func _init() -> void:
		# Editor runs start fresh; this rehearsal always reads its own seeded profile.
		legacy.fresh_start = false

const Stage := preload("res://scenes/valley/ValleyVigil.tscn")
const Legacy := preload("res://scripts/valley/VigilLegacy.gd")
const Atlas := preload("res://scripts/ui/AtlasUI.gd")
const Enemy := preload("res://scripts/entities/EnemyController.gd")
const CASES := ["西路三只爬尸", "盾甲近身", "双环迎敌", "选本领与铸字"]
const PROMPTS := [
	"点左键连斩，长按松手重斩。\n让重斩同时扫过两只爬尸。",
	"巨尸抬臂时按 Shift 冲刺。\nF8 换样，再冲一次。",
	"沿敌群外缘移动。\n听铜环、弩矢与剑的声音。",
	"连续选两次本领。\n守到夜尽，铸字后天亮。"
]
const TRIAL_SEED := 31847
const START := Vector2(376, 816)
const CROWDED := [Enemy.CRAWLER, Enemy.SHADE, Enemy.CRAWLER, Enemy.COLOSSUS, Enemy.MOTH, Enemy.CRAWLER]
var scenario := 0
var original := false
var world
var profile: String
var previous_profile: String
var had_profile: bool
var loading := false
var hint: Label
var caption: Label
var mode_button: Button
var reveal_button: Button
var sample_a_primary := false
var hearing_a := true
var revealed := false
var restart_button: Button
var next_button: Button
var compact_controls := false
var controls_layer := CanvasLayer.new()

func _ready() -> void:
	sample_a_primary = Crypto.new().generate_random_bytes(1)[0] % 2 == 0
	had_profile = OS.has_environment("NIGHTWATCH_PROFILE")
	previous_profile = OS.get_environment("NIGHTWATCH_PROFILE")
	profile = OS.get_cache_dir().path_join("vigil-feedback-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()])
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	make_controls()
	start_trial()

func _exit_tree() -> void:
	if had_profile:
		OS.set_environment("NIGHTWATCH_PROFILE", previous_profile)
	else:
		OS.unset_environment("NIGHTWATCH_PROFILE")
	for path in [profile, profile + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	Engine.remove_meta("vigil_original_feedback")

func start_trial() -> void:
	if is_instance_valid(world):
		world.free()
	seed(TRIAL_SEED)
	Engine.set_meta("vigil_original_feedback", original and scenario != 1)
	var book := Legacy.new()
	book.seed_value = TRIAL_SEED
	book.file_path = profile
	book.journal = {"oath":true, "fence":true, "fire":true, "health":true, "oil":true}
	for kind in Enemy.NAMES.size():
		book.journal["foe/%d" % kind] = true
	if scenario == 2:
		book.levels = {"ring":2, "blade":2}
		book.learned = 4
	book.save()
	world = Stage.instantiate()
	world.campaign_script = TrialCampaign
	add_child(world)
	var c = world.campaign
	if scenario == 1: set_dash_sample()
	c.forge_opened.connect(on_forge_opened)
	controls_layer.show()
	var field = c.current
	# Start through the same defended hearth as a normal patrol, then stage the encounter.
	field.combat.towers[0].install("barricade", 1, 160.)
	field.combat.towers[1].install("ballista", 1, 160.)
	world.walker.place_at(field.manifest.fire)
	c.begin_night()
	world.walker.place_at(START)
	world.focus = world.walker.position
	world.update_camera(1.0)
	field.player = field.field_point(world.walker.position)
	field.spawner.schedule.clear()
	match scenario:
		0:
			field.combat.towers[0].install("barricade", 1, 160.)
			for i in 3:
				spawn_on_road(field, Enemy.CRAWLER, i, true)
		1:
			spawn_on_road(field, Enemy.COLOSSUS, 0, false)
		2:
			field.combat.towers[1].install("ballista", 1, 160.)
			field.combat.towers[2].install("brazier", 1, 120.)
			for i in 18:
				spawn_on_road(field, CROWDED[i % CROWDED.size()], i, false)
		3:
			for pick in 2:
				c.legacy.award("rehearsal-%d" % pick, c.legacy.threshold())
			field.watch_length = 9.0
			spawn_on_road(field, Enemy.CRAWLER, 0, false)
	c.works[0].sync()
	# This rehearsal has its own instructions for the four loadouts.
	c.chronicle.guide_plate.modulate.a = 0.0
	loading = false
	update_controls()
	restarted.emit()

func _process(_delta: float) -> void:
	if not is_instance_valid(world) or not is_instance_valid(world.campaign): return
	controls_layer.visible = not world.in_overview and not world.campaign.modal_open()

func on_forge_opened(stone: Control) -> void:
	controls_layer.hide()
	stone.tree_exited.connect(controls_layer.show, CONNECT_ONE_SHOT)

func spawn_on_road(field, kind: int, index: int, earns_xp: bool) -> void:
	var foe = field.combat.spawn(kind, 0)
	var gap := 65.0 + (index / 3) * 36.0
	if scenario == 1:
		gap = 42.
	# Place each enemy on the real west approach and resume its route from there.
	var aim_at: Vector2 = field.player - Vector2(gap, 0.0)
	var closest := 0
	for j in foe.path.size():
		if aim_at.distance_squared_to(foe.path[j]) < aim_at.distance_squared_to(foe.path[closest]):
			closest = j
	var along: Vector2 = (foe.path[mini(closest + 1, foe.path.size()-1)] - foe.path[closest]).normalized()
	foe.position = foe.path[closest] + along.orthogonal() * float(index % 3 - 1) * 22.
	foe.waypoint = mini(closest + 1, foe.path.size()-1)
	foe.facing = along
	if earns_xp:
		foe.receipt = "trial-west-%d" % index

func make_controls() -> void:
	controls_layer.layer = 15
	add_child(controls_layer)
	var panel := PanelContainer.new()
	panel.name = "TrialControls"
	var plate := Atlas.InkPlate.new()
	plate.set_content_margin(SIDE_LEFT, 12.)
	plate.set_content_margin(SIDE_RIGHT, 12.)
	plate.set_content_margin(SIDE_TOP, 9.)
	plate.set_content_margin(SIDE_BOTTOM, 13.)
	panel.add_theme_stylebox_override("panel", plate)
	panel.custom_minimum_size.x = 246
	controls_layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	column.minimum_size_changed.connect(panel.reset_size, CONNECT_DEFERRED)
	caption = Atlas.label(column, "", Rect2(), 13, Atlas.GOLD, true)
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 4)
	column.add_child(controls)
	mode_button = trial_button(controls, "", func(): command(KEY_F8 if scenario == 1 else KEY_F3))
	restart_button = trial_button(controls, "F6 重开", command.bind(KEY_F6))
	next_button = trial_button(controls, "F7 下一段", command.bind(KEY_F7))
	mode_button.tooltip_text = "F3 切换原版与新版"
	restart_button.tooltip_text = "F6 重开本段"
	next_button.tooltip_text = "F7 下一段"
	reveal_button = trial_button(column, "揭晓样音", func():
		revealed = true
		update_controls())
	reveal_button.add_theme_color_override("font_disabled_color", Atlas.CREAM)
	hint = Atlas.label(column, "", Rect2(), 13, Atlas.CREAM)
	hint.name = "Instructions"
	hint.language = "zh_CN"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_constant_override("line_spacing", 2)
	position_controls(panel)
	get_viewport().size_changed.connect(position_controls.bind(panel))

func position_controls(panel: PanelContainer) -> void:
	var canvas := get_viewport().get_visible_rect().size
	compact_controls = canvas.x < 900.
	var ink := panel.get_theme_stylebox("panel")
	ink.set_content_margin(SIDE_LEFT, 8. if compact_controls else 12.)
	ink.set_content_margin(SIDE_RIGHT, 8. if compact_controls else 12.)
	ink.set_content_margin(SIDE_TOP, 6. if compact_controls else 9.)
	var column := caption.get_parent() as VBoxContainer
	column.add_theme_constant_override("separation", 3 if compact_controls else 6)
	panel.custom_minimum_size.x = 188. if compact_controls else 246.
	for b: Button in [mode_button, restart_button, next_button]:
		b.custom_minimum_size.x = 50. if compact_controls else 70.
	update_controls()
	panel.size = Vector2(panel.custom_minimum_size.x, 0)
	panel.position = Vector2(6. if compact_controls else 18., clampf((canvas.y-480.)*.30+6., 6., 105.))

func trial_button(parent: Container, label: String, action: Callable) -> Button:
	var b := Atlas.button(parent, label, Rect2(0,0,70,29), action, false, 13)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var ink := b.get_theme_stylebox(state)
		ink.set_content_margin(SIDE_LEFT, 5.)
		ink.set_content_margin(SIDE_RIGHT, 5.)
	b.custom_minimum_size = Vector2(70, 29)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_ALL
	return b

func update_controls() -> void:
	var prefix := "" if compact_controls else "手感对照  ·  "
	caption.text = prefix + "%d/4  %s" % [scenario+1, CASES[scenario]]
	hint.text = PROMPTS[scenario]
	reveal_button.visible = scenario == 1
	if scenario == 1:
		mode_button.text = ("样音 " if compact_controls else "F8 样音 ") + ("A" if hearing_a else "B")
		mode_button.tooltip_text = "F8 切至下一个冲刺样音"
		reveal_button.disabled = revealed
		reveal_button.text = ("A 正式版 · B 对照版" if sample_a_primary else "A 对照版 · B 正式版") if revealed else "揭晓样音"
	else:
		mode_button.text = ("" if compact_controls else "F3 ") + ("原版" if original else "新版")
		mode_button.tooltip_text = "F3 切换原版与新版"
	restart_button.text = "重开" if compact_controls else "F6 重开"
	next_button.text = "下一段" if compact_controls else "F7 下一段"

func set_dash_sample() -> void:
	world.campaign.audio.dash_sample_override = "dash" if hearing_a == sample_a_primary else "dash_alt"

func command(key: Key) -> void:
	if loading:
		return
	match key:
		KEY_F8:
			if scenario != 1: return
			hearing_a = not hearing_a
			set_dash_sample()
			update_controls()
			return
		KEY_F3:
			if scenario == 1: return
			original = not original
		KEY_F6: pass
		KEY_F7: scenario = (scenario + 1) % CASES.size()
		_: return
	loading = true
	caption.text = "正在重置本段…"
	start_trial.call_deferred()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_TAB and not get_viewport().gui_get_focus_owner() and is_instance_valid(reveal_button) and reveal_button.is_visible_in_tree() and not world.campaign.modal_open():
			reveal_button.grab_focus()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode in [KEY_F3, KEY_F6, KEY_F7] or (event.physical_keycode == KEY_F8 and scenario == 1):
			get_viewport().set_input_as_handled()
			command(event.physical_keycode)
