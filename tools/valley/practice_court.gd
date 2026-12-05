extends Node3D

const Field := preload("res://tools/valley/practice_field.gd")
const Cards := preload("res://tools/valley/practice_cards.gd")
const Walker := preload("res://scripts/valley/ValleyWalker.gd")
const Walk := preload("res://scripts/valley/ValleyWalk.gd")
const Atlas := preload("res://scripts/ui/AtlasUI.gd")

class CourtCampaign extends "res://scripts/valley/ValleyVigil.gd":
	func announce(_words: String) -> void:
		pass

class ConstantLight extends RefCounted:
	var key: DirectionalLight3D
	var bounce: DirectionalLight3D
	var detailed := true

	func update_field(_feet: Vector3,_biome: int,_night: float,_mist: float,_delta: float) -> void:
		pass

class OpenSightline extends RefCounted:
	var picker := preload("res://scripts/valley/ValleyBlockerPicker.gd").new()
	var actor: Node3D

var walker := Walker.new()
var campaign := CourtCampaign.new()
var field := Field.new()
var field_look := ConstantLight.new()
var occlusion_view := OpenSightline.new()
const CharacterArt := preload("res://scripts/model/ValleyCharacterArt.gd")
const LivingWorld := preload("res://scripts/valley/look/ValleyLivingWorld.gd")
const Stele := preload("res://scripts/valley/ruins/oath_stele.glb")
var exhibits: Array[Node3D] = []
var exhibit_clock := 0.0
var power_saver := false
var in_overview := false
var hud := CanvasLayer.new()
var toolbar := HBoxContainer.new()
var station_list := OptionButton.new()
var status := Label.new()
var open_button: Button
var labels: Array[Label3D] = []
var focus := Vector3.ZERO
var zoom := 17.5
var warmed := false
@onready var camera: Camera3D = $FieldCamera
@onready var guide_camera: Camera3D = $StableAim

func _ready() -> void:
	get_window().title = "长夜守望者 · 全怪物试招场"
	# This scene owns a memory-only book and never calls the campaign save loader.
	add_child(hud)
	add_child(walker)
	add_child(campaign)
	campaign.world = self
	campaign.run = get_node("/root/RunState")
	campaign.run.start_valley_expedition(1,{})
	campaign.legacy = Cards.FreeBook.new()
	campaign.legacy.finale_unlocked = true
	campaign.legacy.journal["upgrade"] = true
	campaign.add_child(campaign.audio)
	if DisplayServer.get_name() != "headless":
		campaign.audio.setup()
	campaign.chronicle.free()
	# The campaign normally parents this NPC when it builds its optional encounters.
	var unused_scout := campaign.discoveries.deserter
	unused_scout.footwork.free()
	unused_scout.pose.free()
	unused_scout.free()
	field_look.key = $Moonlight
	field_look.bounce = $SideLight
	campaign.add_child(campaign.lighting)
	campaign.lighting.setup(self)
	field.prepare(self)
	field.audio_sys = campaign.audio
	campaign.add_child(field)
	campaign.current = field
	campaign.lighting.bind(field)
	campaign.lighting.stars = 1.
	field.start_drill()
	build_stations()
	build_exhibits()
	build_hud()
	visit_station(0)
	walker.allow_sprint = false
	walker.camera_yaw = Walk.FIELD_YAW
	warmed = true
	get_window().focus_exited.connect(campaign.cancel_pointer_charge)

func build_stations() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 1.70
	ring.outer_radius = 1.73
	ring.rings = 48
	ring.ring_segments = 4
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color("#9a9174")
	bronze.roughness = .92
	ring.material = bronze
	for i in field.homes.size():
		var chalk := MeshInstance3D.new()
		chalk.mesh = ring
		chalk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(chalk)
		chalk.position = field.floor_at(field.homes[i],.019)
		var label := Label3D.new()
		label.text = field.titles[i]
		label.font = preload("res://typeface.tres")
		label.font_size = 38
		label.outline_size = 9
		label.pixel_size = .0085
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color("#eee5d1") if i < 6 else Color("#e9c795")
		label.outline_modulate = Color("#20232b")
		add_child(label)
		label.position = field.floor_at(field.homes[i],2.35 if i < 6 else 2.9)
		labels.append(label)

func build_exhibits() -> void:
	for i in LivingWorld.NPC_SPECS.size() + 1:
		var model: Node3D
		var title: String
		if i < LivingWorld.NPC_SPECS.size():
			var spec: Dictionary = LivingWorld.NPC_SPECS[i]
			model = CharacterArt.villager(spec.id)
			title = spec.title
		else:
			model = Stele.instantiate()
			title = "归魂石碑"
		add_child(model)
		model.position = Vector3(-20.0 + i * 8.0, Field.FLOOR_Y, -12.5)
		exhibits.append(model)
		var label := labels[0].duplicate() as Label3D
		label.text = title
		add_child(label)
		label.position = model.position + Vector3.UP * (2.5 if model.has_meta("pose_rig") else 5.0)

func build_hud() -> void:
	var frame := PanelContainer.new()
	var plate := Atlas.InkPlate.new()
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: plate.set_content_margin(side,10.)
	frame.add_theme_stylebox_override("panel",plate)
	hud.add_child(frame)
	frame.position = Vector2(14,14)
	var column := VBoxContainer.new()
	frame.add_child(column)
	column.add_child(toolbar)
	toolbar.add_theme_constant_override("separation",8)
	toolbar.add_child(station_list)
	for title in field.titles: station_list.add_item(title)
	for spec in LivingWorld.NPC_SPECS: station_list.add_item(spec.title)
	station_list.add_item("归魂石碑")
	station_list.item_selected.connect(visit_station)
	station_list.tooltip_text = "前往怪物所在的靶位"
	station_list.focus_mode = Control.FOCUS_ALL
	open_button = make_button("U  自由升级",open_cards)
	make_button("重置配装",reset_gear)
	column.add_child(status)
	status.add_theme_font_override("font",preload("res://typeface.tres"))
	status.add_theme_font_size_override("font_size",14)
	status.modulate = Atlas.MUTED
	status.text = "WASD 移动与转向 · J / 左键挥剑，长按松手重斩 · F 提灯 · Shift 冲刺 · Tab 选靶位 · Esc 返回操作"
	stage_ui()

func make_button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_ALL
	button.pressed.connect(callback)
	toolbar.add_child(button)
	return button

func visit_station(index: int) -> void:
	if is_instance_valid(campaign.training) or index < 0 or index >= field.homes.size() + exhibits.size(): return
	campaign.cancel_pointer_charge()
	if index >= field.homes.size():
		var exhibit := exhibits[index - field.homes.size()]
		var feet := exhibit.position + Vector3(0, .02, 2.0)
		walker.place_at_world(feet)
		walker.face_point(exhibit.position)
		field.player = field.field_point(feet)
		field.aim = Vector2.UP
		focus = feet
		station_list.select(index)
		update_camera(0.)
		return
	var center := field.homes[index]
	var bearing := Vector2.UP if index < 5 else Vector2.DOWN
	# Start outside aggression distance but with the target visible immediately.
	var feet := center - bearing * (Field.WAKE_RADIUS + 19.)
	walker.place_at_world(field.floor_at(feet,.02))
	walker.face_point(field.floor_at(center))
	field.player = feet
	field.aim = bearing
	focus = walker.global_position
	station_list.select(index)
	update_camera(0.)

func stage_ui() -> void:
	open_button.disabled = campaign.legacy.fully_trained()
	toolbar.visible = not is_instance_valid(campaign.training)
	status.visible = toolbar.visible
	toolbar.get_parent().get_parent().visible = toolbar.visible

func open_cards() -> void:
	if is_instance_valid(campaign.training) or campaign.legacy.fully_trained(): return
	campaign.cancel_pointer_charge()
	walker.reading_atlas = true
	campaign.legacy.page = 0
	campaign.legacy.pending = Cards.Lessons.SLOT_COUNT * Cards.Lessons.MAX_RANK - campaign.legacy.learned
	campaign.training = Cards.new()
	hud.add_child(campaign.training)
	campaign.training.open(campaign)
	campaign.training.tree_exited.connect(stage_ui,CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	stage_ui()

func reset_gear() -> void:
	if is_instance_valid(campaign.training): return
	campaign.cancel_pointer_charge()
	campaign.legacy.levels.clear()
	field.combat.set_vitality_rank(0)
	campaign.legacy.pending = 0
	campaign.legacy.learned = 0
	campaign.legacy.last_family = ""
	campaign.legacy.expedition_picks = 0
	campaign.skill_debuts.clear()
	field.primary = field.PrimaryArms.new(field)
	field.arsenal = field.Arsenal.new(field)
	field.return_ring()
	field.chase_phase = 0
	field.ring_origin = Vector2.INF
	field.spark_wait = 0.
	stage_ui()

func update_camera(delta: float) -> void:
	focus = focus.lerp(walker.render_feet(),1.-exp(-12.*delta))
	var center := focus + Vector3.UP * .9
	guide_camera.size = zoom
	guide_camera.look_at_from_position(center+Walk.FIELD_DIRECTION*Walk.FOLLOW_DISTANCE,center,Vector3.UP)
	camera.size = zoom
	camera.global_transform = guide_camera.global_transform
	if is_instance_valid(campaign.lighting.impact) and not is_instance_valid(campaign.training):
		var impulse: Vector2 = campaign.lighting.impact.camera_offset()
		var ground := Vector3(impulse.x,0,impulse.y)
		var rig := guide_camera.global_basis
		var offset := Vector2(ground.dot(rig.x),ground.dot(rig.y)).normalized() * impulse.length()
		camera.global_position += (rig.x*offset.x + rig.y*offset.y) * zoom / 800.

func _physics_process(delta: float) -> void:
	if not warmed: return
	walker.reading_atlas = is_instance_valid(campaign.training)
	if walker.reading_atlas: return
	campaign.sync_aim_to_facing()
	walker.speed_multiplier = field.combat.player_move_factor()
	if absf(walker.position.x) > 24. or absf(walker.position.z) > 13.:
		walker.place_at_world(Vector3(clampf(walker.position.x,-24.,24.),Field.FLOOR_Y+.02,clampf(walker.position.z,-13.,13.)))
	field.step_guard(delta)

func _process(delta: float) -> void:
	if not warmed: return
	exhibit_clock += delta
	for model in exhibits:
		if model.has_meta("pose_rig"):
			CharacterArt.pose_villager(model, exhibit_clock)
	update_camera(delta)
	campaign.lighting.step(0. if is_instance_valid(campaign.training) else delta)
	for i in labels.size():
		var foe = field.occupants[i]
		var at: Vector2 = foe.position if is_instance_valid(foe) else field.homes[i]
		var height := 2.35
		if is_instance_valid(foe):
			var rig: Dictionary = campaign.lighting.figures.actors.get(foe, {})
			if not rig.is_empty():
				var body: Node3D = rig.root
				height = maxf(0., body.global_position.y - Field.FLOOR_Y) + 1.85 * body.scale.y
		labels[i].position = field.floor_at(at,height) + camera.global_basis.y * .48
		var caption := field.titles[i]
		if not is_instance_valid(foe):
			caption += " · 复活中"
		elif foe.kind == Field.Enemy.SHADE and not foe.lit:
			caption += " · 举灯显形"
		labels[i].text = caption

func _unhandled_input(event: InputEvent) -> void:
	if not warmed or is_instance_valid(campaign.training): return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom * (.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14),10.,25.)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			campaign.handle(event)
	elif event is InputEventKey and event.physical_keycode == KEY_J:
		campaign.handle(event)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_TAB:
				if not get_viewport().gui_get_focus_owner():
					station_list.grab_focus()
					get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				var focused := get_viewport().gui_get_focus_owner()
				if focused: focused.release_focus()
			KEY_U: open_cards()
			KEY_EQUAL, KEY_KP_ADD: zoom = clampf(zoom * .88, 10., 25.)
			KEY_MINUS, KEY_KP_SUBTRACT: zoom = clampf(zoom * 1.14, 10., 25.)
			KEY_F,KEY_V,KEY_SPACE,KEY_SHIFT: campaign.handle(event)
