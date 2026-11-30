extends Sprite2D

const Puppets = preload("res://scripts/model/CombatPuppets.gd")
const Landscape = preload("res://scripts/model/BattleModel.gd")
const SIZE := Vector2i(154, 166)
const FOOT := Vector2(77, 119)
var view := SubViewport.new()
var bones := Puppets.new()
var rig: Dictionary
var eye := Camera3D.new()

func setup(level) -> void:
	name = "Watcher on the connecting roads"
	centered = false
	offset = -FOOT
	z_index = 3
	view.size = SIZE
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-50,-32,0)
	lamp.light_color = Color("#ebe0c9")
	lamp.light_energy = 1.15
	view.add_child(lamp)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b1bbc2")
	environment.ambient_light_energy = 0.95
	eye.environment = environment
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.size = SIZE.y / Landscape.PIXELS
	view.add_child(eye)
	eye.rotation.x = -Landscape.PITCH
	view.add_child(bones)
	bones.floor_model = level.scenery.model
	bones.battle = level
	bones.lantern_asset = preload("res://assets/props/watch_lantern.glb")
	rig = bones.make_biped(-1)
	texture = view.get_texture()
	hide()

func follow(level, at: Vector2, on_road: bool, delta: float) -> void:
	if visible != on_road:
		visible = on_road
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	if not on_road:
		return
	bones.floor_model = level.scenery.model
	bones.battle = level
	position = at
	bones.pose_watcher(level.combat.watcher, rig, at, delta, false)
	var center: Vector3 = level.scenery.model.screen_floor(at + Vector2(0, SIZE.y * 0.5 - FOOT.y))
	eye.position = center + Vector3(0, sin(Landscape.PITCH), cos(Landscape.PITCH)) * 12.0
