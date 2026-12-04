extends HBoxContainer
## Sample the playable rig in place. The preview clock can be stopped or moved
## backwards, so world-space foot anchors and transition history are not carried
## across samples. The game action layer, flat-sole IK and skinning still run.
const Watcher := preload("res://scripts/valley/SurveyWatcher.gd")
const MotionSettings := preload("res://scripts/valley/watcher/LanternMotionSettings.gd")
const GuardPose := preload("res://scripts/valley/watcher/LanternGuardPose.gd")
const RATES := [.25, .5, 1.0]
const GAITS := [&"Strides/StepForward", &"Strides/WalkForward", &"Strides/RunForward"]
const METERS_PER_SECOND := [1.35, 4.25, 6.7]
enum Mode { WALK, JOG, RUN, SWORD }

class Dial:
	var path: NodePath
	var unit: String
	var row := VBoxContainer.new()
	var slider := HSlider.new()
	var readout := Label.new()

	func scale_factor() -> float:
		return 100.0 if unit == "cm" else 1.0

	func display_value(value: float) -> void:
		readout.text = ("%.1f cm" % value) if unit == "cm" else ("%d°" % roundi(value))

@onready var guard: Watcher = %Guard
@onready var camera: Camera3D = %Camera
@onready var timeline: HSlider = %Timeline
@onready var cut: OptionButton = %Cut
@onready var guard_layer := guard.layer as GuardPose

var settings_path := GuardPose.SETTINGS.resource_path
var _saved: MotionSettings
var _draft: MotionSettings
var _dials: Array[Dial] = []
var _combat := PlayerCombat.new()
var _mode := Mode.WALK
var _playing := true
var _phase := 0.0
var _duration := 1.0
var _rate := 1.0
var _yaw := -.56
var _pitch := .13


func _ready() -> void:
	if get_parent() == get_tree().root:
		get_window().title = "主角动作预览 · 长夜守望者"
	_saved = load(settings_path) as MotionSettings
	_draft = _saved.duplicate() as MotionSettings
	guard_layer.settings = _draft
	guard._fight = _combat
	var group := ButtonGroup.new()
	for title: String in ["行走", "慢跑", "冲刺", "挥剑"]:
		var button := Button.new()
		var mode := %Modes.get_child_count()
		button.text = title
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_mode.bind(mode))
		%Modes.add_child(button)
		button.button_pressed = mode == Mode.WALK
	for title: String in ["第一剑", "第二剑", "第三剑", "重击"]:
		cut.add_item(title)
	cut.item_selected.connect(func(_index: int) -> void: _select_mode(Mode.SWORD))
	for rate: float in RATES:
		%Speed.add_item("%s×" % str(rate).trim_suffix(".0"))
	%Speed.select(RATES.find(1.0))
	%Speed.item_selected.connect(func(index: int) -> void: _rate = RATES[index])
	_add_dial(^"lantern_offset:y", "提灯高度", -55, -10, .5, "cm")
	_add_dial(^"lantern_offset:z", "提灯前伸", 0, 42, .5, "cm")
	_add_dial(^"lantern_offset:x", "提灯侧距", 2, 32, .5, "cm")
	_add_dial(^"travel_lean", "上身前倾", -15, 25, 1, "°")
	_add_dial(^"wrist_limit", "剑手弯曲上限", 0, 90, 1, "°")
	_add_dial(^"guard_stagger", "持剑前后站距", 0, 20, .5, "cm")
	timeline.value_changed.connect(_scrub)
	%Playback.pressed.connect(_toggle_playback)
	%ResetView.pressed.connect(_reset_camera)
	%Stage.gui_input.connect(_orbit_input)
	%Save.pressed.connect(_save_settings)
	%Revert.pressed.connect(_revert_settings)
	_sync_dials()
	_select_mode(Mode.WALK)
	_reset_camera()
	%Modes.get_child(0).grab_focus()


func _select_mode(mode: int) -> void:
	_mode = mode
	var armed := mode == Mode.SWORD
	cut.visible = armed
	for dial in _dials:
		match dial.path:
			^"travel_lean":
				dial.row.visible = not armed
			^"wrist_limit", ^"guard_stagger":
				dial.row.visible = armed
	guard.reset_motion()
	guard.in_combat = armed
	guard.wick.visible = true
	_phase = 0.0
	if armed:
		_combat.strike_heavy = cut.selected == 3
		_combat.combo = mini(cut.selected + 1, 3)
		_combat.strike_timing = PlayerCombat.STRIKE_TIMINGS[cut.selected]
		var timing := _combat.strike_timing
		_combat.strike_total = timing.x + timing.y + timing.z
		_duration = _combat.strike_total
	else:
		_combat.strike_clock = -1.0
		var clip := guard._player.get_animation(GAITS[mode])
		guard._player.play(GAITS[mode], 0.0)
		guard_layer.travel_speed = METERS_PER_SECOND[mode]
		_duration = float(clip.get_meta(&"cycle_distance_m")) / guard_layer.travel_speed
	# The timeline samples the clip. Only the modifiers consume playback time.
	guard._player.speed_scale = 0.0
	# A static flat stage supplies the same tread to each boot at any scrub time.
	for boot in guard.pose._boots:
		boot.ground = {"normal": Vector3.UP, "position": Vector3.ZERO}
	_sample()


func _sample(delta := 0.0) -> void:
	var clip_time := _phase * guard._player.current_animation_length
	if _mode == Mode.SWORD:
		_combat.strike_clock = _phase * _duration
		clip_time = 0.0
	guard._player.seek(clip_time, true)
	var speed: float = 0.0 if _mode == Mode.SWORD else METERS_PER_SECOND[_mode]
	guard.present_pose(delta, guard.global_basis.z * speed)
	timeline.set_value_no_signal(_phase)
	%Time.text = "%.2f / %.2f s" % [_phase * _duration, _duration]


func _process(delta: float) -> void:
	if _playing:
		_phase = fposmod(_phase + delta * _rate / _duration, 1.0)
		_sample(delta * _rate)


func _scrub(phase: float) -> void:
	_playing = false
	%Playback.text = "播放"
	_phase = clampf(phase, 0.0, 1.0)
	guard.cape.reset_motion()
	_sample()


func _toggle_playback() -> void:
	_playing = not _playing
	%Playback.text = "暂停" if _playing else "播放"


func _add_dial(path: NodePath, title: String, low: float, high: float, step_size: float, unit: String) -> void:
	var dial := Dial.new()
	dial.path = path
	dial.unit = unit
	dial.row.add_theme_constant_override("separation", 3)
	var heading := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(label)
	dial.readout.add_theme_color_override("font_color", Color("#e0bd89"))
	heading.add_child(dial.readout)
	dial.row.add_child(heading)
	dial.slider.min_value = low
	dial.slider.max_value = high
	dial.slider.step = step_size
	dial.slider.custom_minimum_size.y = 22
	dial.slider.tooltip_text = title
	dial.row.add_child(dial.slider)
	%Fields.add_child(dial.row)
	_dials.append(dial)
	dial.slider.value_changed.connect(func(value: float) -> void:
		_draft.set_indexed(path, value / dial.scale_factor())
		dial.display_value(value)
		_update_dirty()
		_sample()
	)


func _sync_dials() -> void:
	for dial in _dials:
		var value := float(_draft.get_indexed(dial.path)) * dial.scale_factor()
		dial.slider.set_value_no_signal(value)
		dial.display_value(value)
	_update_dirty()


func _changed(dial: Dial) -> bool:
	return not is_equal_approx(_draft.get_indexed(dial.path), _saved.get_indexed(dial.path))


func _update_dirty() -> void:
	var dirty := _dials.any(_changed)
	%Save.disabled = not dirty
	%Revert.disabled = not dirty
	%Status.text = "修改尚未保存" if dirty else ""


func _revert_settings() -> void:
	_draft = _saved.duplicate() as MotionSettings
	guard_layer.settings = _draft
	_sync_dials()
	_sample()


func _save_settings() -> void:
	# Merge only controls changed here. Preserve independent edits made in the
	# inspector, including baked stride settings that this scene doesn't edit.
	var latest := ResourceLoader.load(settings_path, "", ResourceLoader.CACHE_MODE_IGNORE) as MotionSettings
	if latest == null:
		%Status.text = "无法读取游戏的姿势设置。"
		return
	for dial in _dials:
		if _changed(dial):
			latest.set_indexed(dial.path, _draft.get_indexed(dial.path))
	var err := ResourceSaver.save(latest, settings_path)
	if err != OK:
		%Status.text = "保存失败（%s）" % error_string(err)
		return
	# Refresh the shared resource as well, so a guard instantiated later in
	# this editor run sees the same settings as a freshly started game.
	_saved = ResourceLoader.load(settings_path, "", ResourceLoader.CACHE_MODE_REPLACE) as MotionSettings
	_revert_settings()
	%Status.text = "已保存到游戏"


func _reset_camera() -> void:
	_yaw = -.56
	_pitch = .13
	camera.size = 2.45
	_position_camera()


func _position_camera() -> void:
	var target := Vector3(0, .89, 0)
	var offset := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	camera.position = target + offset * 4.5
	camera.look_at(target)


func _orbit_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_yaw -= event.relative.x * .009
		_pitch = clampf(_pitch + event.relative.y * .007, -.03, 1.12)
		_position_camera()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.size = maxf(1.25, camera.size / 1.12)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.size = minf(4.0, camera.size * 1.12)
