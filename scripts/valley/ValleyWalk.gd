extends Node3D

signal startup_prepared

const BuildBudget := preload("res://scripts/valley/VigilBuildBudget.gd")
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Walker = preload("res://scripts/valley/ValleyWalker.gd")
const WalkerOcclusion = preload("res://scripts/valley/ValleyOcclusion.gd")
const Water = preload("res://scripts/valley/ValleyWater.gd")
const TrailGuide = preload("res://scripts/valley/ValleyTrailGuide.gd")
const Minimap = preload("res://scripts/valley/ValleyMinimap.gd")
const Landmarks = preload("res://scripts/valley/look/SurveyLandmarks.gd")
const GiantRelics = preload("res://scripts/valley/look/GiantRelics.gd")
const ValleyGuidance = preload("res://scripts/valley/look/ValleyGuidance.gd")
const LivingWorld = preload("res://scripts/valley/look/ValleyLivingWorld.gd")
const GroundCover = preload("res://scripts/valley/look/GroundCover.gd")
const CAMPS = preload("res://scripts/valley/ValleyCamps.gd")
const VigilSites := preload("res://scripts/valley/ValleyVigilSites.gd")
const START_PIXELS := [Vector2(397,824),Vector2(401,472),Vector2(1182,615),Vector2(925,232)]
const FIELD_YAW := deg_to_rad(-37.0)
const FIELD_PITCH := deg_to_rad(29.0)
const FIELD_DIRECTION := Vector3(sin(FIELD_YAW)*cos(FIELD_PITCH),sin(FIELD_PITCH),cos(FIELD_YAW)*cos(FIELD_PITCH))
const FOLLOW_DISTANCE := 35.0
const MIN_ZOOM := 8.0
const MAX_ZOOM := 22.0
const DEFAULT_ZOOM := 13.8
const PROLOGUE_FPS := 60
const OVERVIEW_FPS := 30
const BACKGROUND_FPS := 12
const MAP_INK_LAYER := 1 << 13

var walker := Walker.new()
var occlusion_view := WalkerOcclusion.new()
var camera := Camera3D.new()
var guide_camera := Camera3D.new()
@onready var scenery: Node3D = $ValleyLandmarks
var hud := CanvasLayer.new()
var stamina_ring := preload("res://scripts/valley/ValleyStaminaRing.gd").new()
var location_name := Label.new()
var controls := Label.new()
var focus := Vector3.ZERO
var cinematic_focus := Vector3.INF
var zoom_size := DEFAULT_ZOOM
var target_zoom := DEFAULT_ZOOM
var in_overview := false
var terrain_only := false
var nearest := -1
var help_left := 12.0
var player_dot := Panel.new()
var field_look := preload("res://scripts/valley/ValleyLook.gd").new()
var atlas_environment: Environment
var camp_sites := Layout.camps()
var trail_guide := TrailGuide.new()
var minimap := Minimap.new()
var giant_relics: Node3D
var guidance: Node3D
var living_world: Node3D
var roadside_grass: ShaderMaterial
var grass_trail := Vector3.INF
@export var campaign_mode := false
@export var campaign_script: Script
var campaign: Node3D
var foreground := true
var previous_fps := 0
var manages_frame_limit := false
var prologue_open := false
var prologue_preview := false
var startup_loading := false
var startup_ready := false

func _ready() -> void:
	DisplayServer.window_set_title("长夜守望者 · 陨王河谷")
	setup_frame_limits()
	var budget := BuildBudget.new(get_tree()) if startup_loading else null
	for slot: InstancePlaceholder in find_children("*", "InstancePlaceholder", true, false):
		slot.create_instance(true)
		if budget: await budget.checkpoint()
	var environment: Environment = $Daylight/ValleyAtmosphere.environment
	adjust_display()
	get_window().size_changed.connect(adjust_display)
	atlas_environment = environment.duplicate()
	atlas_environment.background_mode = Environment.BG_COLOR
	atlas_environment.background_color = Color("#263339")
	atlas_environment.fog_enabled = false
	var fires := CAMPS.new()
	scenery.add_child(fires)
	if budget: await budget.checkpoint()
	$ValleyLandmarks/PlacedScenery.add_child(Landmarks.new())
	if budget: await budget.checkpoint()
	giant_relics = GiantRelics.new()
	scenery.add_child(giant_relics)
	if budget: await budget.checkpoint()
	guidance = ValleyGuidance.new()
	scenery.add_child(guidance)
	if budget: await budget.checkpoint()
	living_world = LivingWorld.new()
	scenery.add_child(living_world)
	if budget: await budget.checkpoint()
	walker.water = Water.new()
	add_child(walker.water)
	walker.water.bind_to($RiverAndCrossings)
	if budget: await budget.checkpoint()
	add_child(walker)
	roadside_grass = GroundCover.populate_roadside_grass(scenery)
	roadside_grass.set_shader_parameter("responsive_verge", true)
	camera.name = "FieldCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = .65
	camera.far = 950
	camera.cull_mask &= ~MAP_INK_LAYER
	add_child(camera)
	camera.make_current()
	guide_camera.name = "StableFieldProjection"
	guide_camera.projection = camera.projection
	guide_camera.near = camera.near
	guide_camera.far = camera.far
	add_child(guide_camera)
	if budget: await budget.checkpoint()
	await add_illustration_pass(budget)
	field_look.setup($Daylight, occlusion_view.cameras[0].environment, occlusion_view.composite)
	if budget: await budget.checkpoint()
	make_hud(fires)
	if giant_relics:
		var markers: Array[Dictionary] = giant_relics.poi_markers()
		minimap.set_giant_pois(markers)
		trail_guide.set_giant_pois(markers)
	if living_world:
		var l_markers: Array[Dictionary] = living_world.map_markers()
		minimap.set_living_pois(l_markers)
		trail_guide.set_living_pois(l_markers)
	# The solo field survey opens at the illustrated hearth. The atlas and
	# camp shortcuts provide access to the full valley from the first frame.
	move_to_camp(0 if campaign_mode else 2)
	if campaign_mode:
		var source: Script = campaign_script if campaign_script else load("res://scripts/valley/ValleyVigil.gd")
		campaign = source.new()
		campaign.name = "Vigil"
		add_child(campaign)
		await campaign.setup(self, budget)
		if not campaign.survey:
			controls.modulate.a = 0.
			help_left = 0.
	if "--terrain-only" in OS.get_cmdline_user_args():
		set_terrain_only(true)
	if manages_frame_limit and not startup_loading:
		capture_map()
	startup_ready = true
	startup_prepared.emit()

func begin_watch() -> void:
	if startup_loading:
		startup_loading = false
		apply_frame_limit()
		if campaign and not campaign.survey:
			campaign.guide.setup()

func set_prologue_open(open: bool) -> void:
	prologue_open = open
	prologue_preview = false
	apply_frame_limit()

func render_prologue_preview() -> void:
	prologue_preview = true
	apply_frame_limit()

func setup_frame_limits() -> void:
	if DisplayServer.get_name() == "headless":
		if startup_loading:
			apply_frame_limit()
		return
	manages_frame_limit = true
	previous_fps = Engine.max_fps
	get_window().focus_entered.connect(set_foreground.bind(true))
	get_window().focus_exited.connect(set_foreground.bind(false))
	set_foreground(get_window().has_focus())

func _exit_tree() -> void:
	if manages_frame_limit:
		Engine.max_fps = previous_fps
	var viewport := get_viewport()
	if viewport and (in_overview or not foreground or prologue_open or startup_loading):
		viewport.disable_3d = false

func set_foreground(active: bool) -> void:
	foreground = active
	if not active and campaign:
		campaign.cancel_pointer_charge()
	process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	apply_frame_limit()

func apply_frame_limit() -> void:
	if manages_frame_limit:
		# In the field, let VSync and the caller's FPS limit govern presentation.
		var limit := previous_fps
		if not foreground and not startup_loading:
			limit = BACKGROUND_FPS
		elif in_overview:
			limit = OVERVIEW_FPS
		elif startup_loading or prologue_open:
			limit = PROLOGUE_FPS
		Engine.max_fps = mini(limit,previous_fps) if previous_fps > 0 else limit
	get_viewport().disable_3d = in_overview or not foreground or (prologue_open and not prologue_preview) or startup_loading

func capture_map() -> void:
	# The north-up capture and the route overlays use the same world extent.
	var viewport := SubViewport.new()
	viewport.name = "ValleyMapCapture"
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.gui_disable_input = true
	viewport.world_3d = get_world_3d()
	viewport.size = Vector2i(Layout.MAP_SIZE)
	add_child(viewport)
	var survey := Camera3D.new()
	survey.projection = Camera3D.PROJECTION_ORTHOGONAL
	survey.size = Layout.MAP_SIZE.y * Layout.METERS_PER_PIXEL
	survey.far = 620.
	# Duplicate the neutral pre-grade environment captured before field_look.setup().
	survey.environment = atlas_environment.duplicate()
	survey.environment.background_mode = Environment.BG_COLOR
	survey.environment.background_color = Color("#456563")
	survey.environment.fog_enabled = false
	survey.environment.volumetric_fog_enabled = false
	survey.environment.ssao_enabled = false
	survey.environment.ambient_light_color = Color("#e0dfbe")
	survey.environment.ambient_light_energy = .82
	survey.cull_mask = camera.cull_mask & ~(Walker.RENDER_LAYER | WalkerOcclusion.PAPER_LAYER | preload("res://scripts/valley/look/VigilMark.gd").LAYER)
	viewport.add_child(survey)
	survey.transform = Transform3D(Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP),Vector3.UP * 385.)
	survey.make_current()
	var overlay := ShaderMaterial.new()
	overlay.shader = preload("res://scripts/valley/look/valley_map_ink.gdshader")
	overlay.render_priority = -120
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	quad.material = overlay
	var ink := MeshInstance3D.new()
	ink.mesh = quad
	ink.layers = MAP_INK_LAYER
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink.position.z = -2.
	survey.cull_mask |= ink.layers
	survey.add_child(ink)
	var mark_cls := preload("res://scripts/valley/look/VigilMark.gd")
	mark_cls.set_capture_hidden(true)
	await RenderingServer.frame_post_draw
	# Freeze a mipmapped copy on the GPU so the temporary 3D buffers can be freed.
	var page := preload("res://scripts/valley/ValleyMapTexture.gd").snapshot(viewport.get_texture(),viewport.size)
	mark_cls.set_capture_hidden(false)
	viewport.queue_free()
	minimap.set_map_texture(page)
	trail_guide.set_map_texture(page)

# Keep the interface at native resolution. On a Retina-sized window, the
# temporal upscaler reconstructs the 3D image from a smaller shading buffer.
func adjust_display() -> void:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	var viewport := get_viewport()
	var extent := get_window().size
	if extent.x < 1 or extent.y < 1:
		return
	var pixel_budget := 1_600_000.0
	var scale_factor := clampf(sqrt(pixel_budget / float(extent.x * extent.y)),.5,1.0)
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	if scale_factor < .94:
		viewport.use_taa = false
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL if RenderingServer.get_current_rendering_driver_name() == "metal" else Viewport.SCALING_3D_MODE_FSR2
		viewport.scaling_3d_scale = scale_factor
	else:
		viewport.scaling_3d_scale = 1.0
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		viewport.use_taa = true

func add_illustration_pass(budget: BuildBudget = null) -> void:
	var paper := ShaderMaterial.new()
	paper.shader = preload("res://scripts/valley/look/valley_illustration.gdshader")
	# Draw over opaque stone and ground, then let translucent flames and water
	# render normally. The HUD uses its own CanvasLayer above the whole 3D pass.
	paper.render_priority = -120
	var page := QuadMesh.new()
	page.size = Vector2(2,2)
	page.material = paper
	var pass_mesh := MeshInstance3D.new()
	pass_mesh.name = "IllustratedLandscape"
	pass_mesh.layers = WalkerOcclusion.PAPER_LAYER
	pass_mesh.mesh = page
	pass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pass_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	pass_mesh.ignore_occlusion_culling = true
	pass_mesh.position.z = -2.0
	camera.add_child(pass_mesh)
	add_child(occlusion_view)
	await occlusion_view.setup(self,camera,walker.figure,paper,budget)


func move_to_camp(index: int) -> void:
	walker.place_at(START_PIXELS[index])
	if in_overview:
		set_atlas_open(false)
	focus = walker.position
	location_name.text = Layout.CAMP_NAMES[index]
	update_camera(1.0)
	trail_guide.set_destination((index + 1) % START_PIXELS.size())
	trail_guide.update_position(walker.global_position, false)
	update_hints()

func set_terrain_only(enabled: bool) -> void:
	terrain_only = enabled
	scenery.visible = not enabled
	scenery.process_mode = Node.PROCESS_MODE_DISABLED if enabled else Node.PROCESS_MODE_INHERIT
	update_hints()
	help_left = 0.0 if campaign_mode and campaign and not campaign.survey else 5.0

func _process(delta: float) -> void:
	var focus_target := cinematic_focus if cinematic_focus.is_finite() else walker.render_feet()
	focus = focus.lerp(focus_target, 1-exp(-10*delta))
	update_camera(delta)
	stamina_ring.follow(camera, walker.render_feet() + walker.climbing.wall_visual_offset, walker.climbing.stamina, delta,
			not walker.reading_atlas and not prologue_open)
	if campaign:
		campaign.present(delta)
	else:
		walker.figure.present_pose(delta)
	var feet := walker.global_position
	var rendered_feet := walker.render_feet()
	if grass_trail.distance_squared_to(rendered_feet) > 9.0:
		grass_trail = rendered_feet
	grass_trail = grass_trail.lerp(rendered_feet, 1.0 - exp(-9.0 * delta))
	roadside_grass.set_shader_parameter("walker_feet", rendered_feet)
	roadside_grass.set_shader_parameter("walker_trail", grass_trail)
	var pos2 := Vector2(feet.x, feet.z)
	var p := Layout.world_to_pixels(pos2)
	var which := 0
	var best := INF
	for i in camp_sites.size():
		var d := p.distance_squared_to(camp_sites[i])
		if d<best:
			which=i
			best=d
	if which!=nearest:
		nearest = which
		location_name.text = Layout.CAMP_NAMES[which]
	if not campaign and field_look.environment and not in_overview:
		field_look.update_field(walker.render_feet(), nearest, 0., 0., delta)
	help_left = maxf(0.0,help_left-delta)
	controls.modulate.a = move_toward(controls.modulate.a,1.0 if help_left>0 or in_overview else 0.0,delta*2)
	player_dot.visible = false
	trail_guide.update_position(walker.render_feet(),in_overview,walker.heading)

func _physics_process(delta: float) -> void:
	if campaign:
		campaign.step(delta)

func update_camera(delta: float) -> void:
	var feet := walker.render_feet()
	walker.reading_atlas = in_overview or (campaign != null and (campaign.modal_open() or campaign.failed or campaign.finished))
	var finale: bool = campaign != null and (campaign.walking_to_stele or campaign.finished)
	location_name.visible = not in_overview and not finale
	trail_guide.visible = not finale
	minimap.visible = not in_overview and not finale and (not campaign or not campaign.modal_open())
	if minimap.visible:
		var heading := lerp_angle(walker.previous_heading,walker.heading,Engine.get_physics_interpolation_fraction())
		minimap.update_view(feet,heading)
	walker.camera_yaw = 0.0 if in_overview else FIELD_YAW
	var impact = campaign.lighting.impact if campaign else null
	var offset := Vector2.ZERO
	if is_instance_valid(impact):
		if walker.reading_atlas or not is_instance_valid(campaign.current) or not campaign.current.night:
			impact.clear_impulse()
		elif not Engine.get_meta("vigil_original_feedback", false):
			offset = impact.camera_offset()
	if in_overview:
		camera.environment = atlas_environment
		camera.size = maxf(338,450.0/get_viewport().get_visible_rect().size.aspect())
		camera.look_at_from_position(Vector3(0,418,85),Vector3(0,8,0),Vector3.UP)
		guide_camera.size = camera.size
		guide_camera.global_transform = camera.global_transform
		occlusion_view.follow(camera,feet,false,delta)
		return
	camera.environment = null
	zoom_size = lerpf(zoom_size,target_zoom,1-exp(-14.0*delta))
	camera.size = zoom_size
	var center := focus + Vector3.UP*.92 - Vector3(sin(FIELD_YAW),0.0,cos(FIELD_YAW))*zoom_size*.12
	camera.look_at_from_position(center+field_view_direction(Vector2(focus.x,focus.z))*FOLLOW_DISTANCE,center,Vector3.UP)
	guide_camera.size = camera.size
	guide_camera.global_transform = camera.global_transform
	# The combat impulse uses ground-plane coordinates and pixel-sized amplitudes.
	if not offset.is_zero_approx():
		# Normalize the projection so a cut into the screen reads as clearly as a side cut.
		var ground := Vector3(offset.x, 0., offset.y)
		var rig := guide_camera.global_basis
		var across := Vector2(ground.dot(rig.x),ground.dot(rig.y)).normalized() * offset.length()
		camera.global_position += (rig.x*across.x + rig.y*across.y) * zoom_size / 800.0
	occlusion_view.follow(camera,feet,true,delta)

func field_view_direction(_point: Vector2) -> Vector3:
	return FIELD_DIRECTION

func _play_map_zoom() -> void:
	if campaign and not campaign.survey and is_instance_valid(campaign.current):
		var norm := clampf(log(trail_guide.atlas_zoom) / log(8.0), 0.0, 1.0) if in_overview else clampf(1.0 - log(minimap.view_meters / minimap.NEAREST_METERS) / log(minimap.FARTHEST_METERS / minimap.NEAREST_METERS), 0.0, 1.0)
		campaign.current.play_cue("map_zoom", lerpf(0.86, 1.42, norm))

func _on_map_region_revealed() -> void:
	minimap.trigger_reveal_glow()
	if campaign and not campaign.survey and not campaign.restoring and is_instance_valid(campaign.current):
		campaign.current.play_cue("map_reveal")

func _input(event: InputEvent) -> void:
	if in_overview and event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE):
		if campaign and is_instance_valid(campaign.tip_overlay):
			campaign.dismiss_tip_card()
		else:
			set_atlas_open(false)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if campaign and not campaign.survey and campaign.handle(event):
		get_viewport().set_input_as_handled()
		return
	if in_overview and (event is InputEventMagnifyGesture or event is InputEventPanGesture):
		if trail_guide.handle_map_gesture(event):
			get_viewport().set_input_as_handled()
			return
	if in_overview and event is InputEventKey and event.pressed:
		if trail_guide.handle_map_key(event.physical_keycode):
			get_viewport().set_input_as_handled()
			return
	if not in_overview and (event is InputEventMagnifyGesture or event is InputEventPanGesture) and not (campaign and campaign.modal_open()):
		if minimap.visible:
			var mini_at: Vector2 = minimap.get_global_transform_with_canvas().affine_inverse() * event.position
			if minimap.handle_gesture(event, mini_at):
				get_viewport().set_input_as_handled()
				return
	if event is InputEventMouseButton:
		if not in_overview and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var steps: float = event.factor if event.factor > .0 else 1.0
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				steps = -steps
			target_zoom = clampf(target_zoom*pow(.88,steps),MIN_ZOOM,MAX_ZOOM)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE:
				if not campaign or campaign.survey:
					walker.request_jump_or_climb()
			KEY_EQUAL, KEY_KP_ADD:
				target_zoom = clampf(target_zoom * .88, MIN_ZOOM, MAX_ZOOM)
			KEY_MINUS, KEY_KP_SUBTRACT:
				target_zoom = clampf(target_zoom / .88, MIN_ZOOM, MAX_ZOOM)
			KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
				if not in_overview: minimap.zoom_by(-1. if event.physical_keycode == KEY_BRACKETRIGHT else 1.)
			KEY_TAB:
				if not in_overview and not get_viewport().gui_get_focus_owner() and minimap.is_visible_in_tree():
					minimap.focus_filter()
					get_viewport().set_input_as_handled()
			KEY_M:
				set_atlas_open(not in_overview)
			KEY_F2:
				if not campaign or campaign.survey:
					set_terrain_only(not terrain_only)
			KEY_F1:
				help_left = 12.0
			KEY_1,KEY_2,KEY_3,KEY_4:
				if not campaign or campaign.survey:
					move_to_camp(event.physical_keycode-KEY_1)

func set_atlas_open(open: bool, sound := true) -> void:
	if open and campaign and (campaign.modal_open() or campaign.walking_to_stele or campaign.finished): return
	if sound and open != in_overview and campaign and not campaign.survey:
		campaign.current.play_cue("map_open" if open else "map_close")
	in_overview = open
	location_name.visible = not open
	if open and campaign and not campaign.survey: campaign._refresh_map_access()
	walker.figure.reading_map = open
	if not open and campaign and campaign.next_camp:
		trail_guide.set_destination(campaign.active)
	if open and campaign:
		campaign.cancel_pointer_charge()
	apply_frame_limit()
	update_camera(0.0)
	trail_guide.update_position(walker.render_feet(),open)
	if open: trail_guide.close_button.grab_focus()
	update_hints()
	help_left = 0.0 if campaign_mode and campaign and not campaign.survey else 5.0

func make_hud(fires: Node3D) -> void:
	# macOS can deliver the activating click before the world resumes on focus_entered.
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	hud.add_child(stamina_ring)
	hud.add_child(location_name)
	var font := preload("res://heading.tres")
	location_name.add_theme_font_override("font",font)
	location_name.add_theme_font_size_override("font_size",26)
	location_name.add_theme_color_override("font_color",Color("#f3e8cb"))
	location_name.add_theme_color_override("font_outline_color",Color("#162019"))
	location_name.add_theme_constant_override("outline_size",4)
	location_name.position = Vector2(26,20)
	hud.add_child(trail_guide)
	var starts: Array = START_PIXELS.duplicate()
	var titles: Array = Layout.CAMP_NAMES.duplicate()
	if campaign_mode:
		starts = VigilSites.CAMPS.map(func(site): return site.fire)
		titles = VigilSites.CAMPS.map(func(site): return site.title)
	trail_guide.setup(guide_camera,starts,font,titles)
	trail_guide.close_requested.connect(set_atlas_open.bind(false))
	trail_guide.zoom_changed.connect(_play_map_zoom)
	trail_guide.region_revealed.connect(_on_map_region_revealed)
	minimap.zoom_changed.connect(_play_map_zoom)
	minimap.help_requested.connect(func():
		if campaign and not campaign.survey and not campaign.modal_open():
			campaign._open_settings())
	trail_guide.filters_changed.connect(func():
		if campaign and not campaign.survey: campaign.current.play_cue("map_filter"))
	trail_guide.difficulty_requested.connect(func(tier: int):
		if campaign and campaign.request_difficulty(tier): campaign.current.play_cue("map_filter"))
	trail_guide.travel_requested.connect(func(index: int, hard: bool):
		if not campaign or campaign.survey: return
		if campaign.travel_to_site(index,hard):
			campaign.current.play_cue("map_travel")
		else:
			campaign.current.play_cue("refused"))
	hud.add_child(minimap)
	minimap.setup(trail_guide,fires,font)
	if campaign_mode:
		minimap.campfires.clear()
		for site: Dictionary in VigilSites.CAMPS:
			minimap.add_camp(Layout.pixels_to_world(site.fire))
	minimap.atlas_requested.connect(set_atlas_open.bind(true))
	hud.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	controls.offset_left = 22
	controls.offset_top = -37
	controls.offset_bottom = -8
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_theme_font_size_override("font_size",15)
	controls.add_theme_constant_override("outline_size",5)
	controls.add_theme_color_override("font_outline_color",Color("#18201c"))
	update_hints()
	hud.add_child(player_dot)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#ffdd81")
	style.border_color = Color("#342b1d")
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	player_dot.add_theme_stylebox_override("panel",style)
	player_dot.size = Vector2(13,13)
	player_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player_dot.hide()

func update_hints() -> void:
	var terrain_hint := "显示景观" if terrain_only else "单看地形"
	if in_overview:
		controls.text = "WASD 平移   + / − 缩放   Tab 选项   Enter 确认   Esc 返回"
	elif campaign_mode and (not campaign or not campaign.survey):
		controls.text = "WASD 移动   左键/J 攻击   空格 跳跃、攀爬或松手   T 环营建造   E 拾取   E 或右键 机关   F 提灯   B 归火   Enter 守夜   M 总图   Esc 手册"
	else:
		controls.text = "WASD 行走     空格 跳跃、攀爬或松手     Shift  跑步     滚轮  缩放     M / 点击小地图  总览     1–4  去营地     F2  " + terrain_hint
