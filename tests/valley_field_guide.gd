extends SceneTree
const TestSupport := preload("res://tests/ValleyTestSupport.gd")

# Run with -- --test-guide to exercise the same journal flow as the graphical campaign.
const Legacy := preload("res://scripts/valley/VigilLegacy.gd")
var errors := 0
var world
var c
var guide

func _initialize() -> void:
	test.call_deferred()

func check(ok: bool, reason: String) -> void:
	if not ok:
		errors += 1
		push_error(reason)

func key_event(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = down
	root.push_input(e,true)

func press(key: Key) -> void:
	key_event(key, true)
	key_event(key, false)

func click(button: Control) -> void:
	var at := button.get_global_transform_with_canvas() * (button.size*.5)
	var move := InputEventMouseMotion.new()
	move.position = at
	root.push_input(move,true)
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e,true)

func mouse_button(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	root.push_input(move,true)
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = button
	event.pressed = pressed
	root.push_input(event,true)

func click_ring(index: int) -> void:
	world.focus = world.walker.position
	world.update_camera(1.)
	var anchor: Vector3 = c.works[c.active].sites[index].anchor.global_position
	var point: Vector2 = world.guide_camera.unproject_position(anchor + Vector3.UP * .35)
	mouse_button(point,MOUSE_BUTTON_LEFT,true)
	mouse_button(point,MOUSE_BUTTON_LEFT,false)

func check_map_input() -> void:
	var mini = world.minimap
	var wheel_at: Vector2 = mini.get_global_transform_with_canvas() * mini.MID
	var camera_zoom: float = world.target_zoom
	mouse_button(wheel_at,MOUSE_BUTTON_WHEEL_UP,true)
	mouse_button(wheel_at,MOUSE_BUTTON_WHEEL_UP,false)
	check(mini.view_meters < mini.VIEW_METERS and is_equal_approx(world.target_zoom,camera_zoom),"Minimap wheel changes only its own view")
	var after_wheel: float = mini.view_meters
	var pinch_mini := InputEventMagnifyGesture.new()
	pinch_mini.position = wheel_at
	pinch_mini.factor = 1.4
	root.push_input(pinch_mini,true)
	check(mini.view_meters < after_wheel and is_equal_approx(world.target_zoom,camera_zoom),"Minimap trackpad pinch zooms in without changing camera zoom")
	var after_pinch: float = mini.view_meters
	var pan_mini := InputEventPanGesture.new()
	pan_mini.position = wheel_at
	pan_mini.delta = Vector2(0.,2.0)
	root.push_input(pan_mini,true)
	check(mini.view_meters > after_pinch and is_equal_approx(world.target_zoom,camera_zoom),"Minimap trackpad scroll zooms out without changing camera zoom")
	var view_before_field_gesture: float = mini.view_meters
	var pinch_field := InputEventMagnifyGesture.new()
	pinch_field.position = Vector2(80., 80.)
	pinch_field.factor = 1.5
	root.push_input(pinch_field,true)
	var pan_field := InputEventPanGesture.new()
	pan_field.position = Vector2(80., 80.)
	pan_field.delta = Vector2(0., -3.0)
	root.push_input(pan_field,true)
	check(is_equal_approx(world.target_zoom,camera_zoom) and is_equal_approx(mini.view_meters,view_before_field_gesture),"Trackpad gestures outside the minimap do not zoom the 3D scene or minimap")
	mouse_button(wheel_at,MOUSE_BUTTON_LEFT,true)
	mouse_button(wheel_at,MOUSE_BUTTON_LEFT,false)
	check(world.in_overview,"Clicking the minimap opens the atlas")
	world.trail_guide.close_button.grab_focus()
	press(KEY_ESCAPE)
	check(not world.in_overview and not c.modal_open() and c.active == 0,"Esc from the clicked map resumes gameplay in place")
	press(KEY_M)
	check(world.in_overview and c.active == 0,"M opens the map at the current camp")
	var trail = world.trail_guide
	var center: Vector2 = trail.get_global_transform_with_canvas()*trail.atlas_rect().get_center()
	mouse_button(center,MOUSE_BUTTON_WHEEL_UP,true)
	mouse_button(center,MOUSE_BUTTON_WHEEL_UP,false)
	check(trail.atlas_zoom > 1. and is_equal_approx(world.target_zoom,camera_zoom),"Atlas wheel magnifies the atlas")
	mouse_button(center,MOUSE_BUTTON_LEFT,true)
	var old: Vector2 = trail.atlas_center
	var move := InputEventMouseMotion.new()
	move.position = center + Vector2(40.,25.)
	move.relative = Vector2(40.,25.)
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(move,true)
	mouse_button(move.position,MOUSE_BUTTON_LEFT,false)
	check(trail.atlas_center.distance_to(old) > .001,"Dragging pans the zoomed atlas")
	trail.zoom_at(trail.atlas_rect().get_center(),.01)
	var pinch_atlas := InputEventMagnifyGesture.new()
	pinch_atlas.position = center
	pinch_atlas.factor = 1.6
	root.push_input(pinch_atlas,true)
	check(trail.atlas_zoom > 1.05 and is_equal_approx(world.target_zoom,camera_zoom),"Atlas trackpad pinch magnifies the atlas")
	var zoomed_atlas: float = trail.atlas_zoom
	var pan_atlas := InputEventPanGesture.new()
	pan_atlas.position = center
	pan_atlas.delta = Vector2(0.,2.0)
	root.push_input(pan_atlas,true)
	check(trail.atlas_zoom < zoomed_atlas and is_equal_approx(world.target_zoom,camera_zoom),"Atlas trackpad scroll zooms out the atlas")
	var zoom_before_btn: float = trail.atlas_zoom
	var pinch_btn := InputEventMagnifyGesture.new()
	pinch_btn.position = trail.camp_buttons[0].get_global_transform_with_canvas() * (trail.camp_buttons[0].size * .5)
	pinch_btn.factor = 1.5
	root.push_input(pinch_btn,true)
	check(trail.atlas_zoom > zoom_before_btn and is_equal_approx(world.target_zoom,camera_zoom),"Trackpad pinch over a camp pin still zooms the atlas")
	var zoom_before_sidebar: float = trail.atlas_zoom
	var pan_sidebar := InputEventPanGesture.new()
	pan_sidebar.position = trail.atlas_sidebar.get_global_transform_with_canvas() * (trail.atlas_sidebar.size * .5)
	pan_sidebar.delta = Vector2(0.,-3.0)
	root.push_input(pan_sidebar,true)
	check(is_equal_approx(trail.atlas_zoom,zoom_before_sidebar),"Trackpad scroll over atlas sidebar does not zoom the map")
	trail.zoom_at(trail.atlas_rect().get_center(),.01)
	click(trail.camp_buttons[1])
	check(world.in_overview and c.active==0,"Clicking a locked destination cannot travel")
	click(trail.camp_buttons[0])
	var arrived_dist: float = c.current.field_point(world.walker.global_position).length()
	check(not world.in_overview and arrived_dist >= c.FIRE_EXCLUDE_RADIUS_M * c.Field.UNITS and arrived_dist <= c.HEARTH_REACH and not c.current.night,"A real click on an unlocked node arrives beside its fire in daylight")
	var saved_open: Array[int] = trail.unlocked.duplicate()
	var saved_hist: Array[int] = trail.explored.duplicate()
	var saved_hard: Array[int] = trail.challenges.duplicate()
	var saved_ground: Array[int] = trail.open_ground.duplicate()
	var revealed := [0]
	var on_rev := func(): revealed[0] += 1
	trail.region_revealed.connect(on_rev)
	var next_open: Array[int] = [0, 1]
	trail.set_camp_access(next_open, saved_hist, saved_hard, saved_ground, true)
	check(trail.reveal_progress < 0.05 and is_equal_approx(float(mini.illustration.get_shader_parameter("reveal_progress")), trail.reveal_progress) and is_equal_approx(float(trail.atlas_style.get_shader_parameter("reveal_progress")), trail.reveal_progress),"Unlocking a new region starts a watercolor bloom reveal on both maps")
	check(revealed[0] == 1 and c.audio.resolve_stream("map_reveal") != null,"Unlocking a new region emits region_revealed and resolves map_reveal audio")
	trail.region_revealed.disconnect(on_rev)
	trail._process(1.0)
	check(trail.reveal_progress > 0.2 and trail.reveal_progress < 0.99,"Region bloom progresses smoothly over time")
	trail._process(2.0)
	check(is_equal_approx(trail.reveal_progress, 1.0) and is_equal_approx(float(mini.illustration.get_shader_parameter("reveal_progress")), 1.0) and trail.atlas_style.get_shader_parameter("access_mask") == mini.illustration.get_shader_parameter("access_mask"),"Region bloom finishes cleanly and commits shared access mask")
	trail.set_camp_access(saved_open, saved_hist, saved_hard, saved_ground, false)
	var saved_view_meters: float = mini.view_meters
	var north_edge: Vector2 = c.Layout.pixels_to_world(Vector2(1123, 114))
	mini.update_view(Vector3(north_edge.x, 0.0, north_edge.y), 0.0)
	mini.zoom_by(20.0)
	var mc: Vector2 = mini.illustration.get_shader_parameter("map_center")
	var ms: Vector2 = mini.illustration.get_shader_parameter("map_span")
	check(mc.x - ms.x * 0.5 >= 0.004 and mc.x + ms.x * 0.5 <= 0.996 and mc.y - ms.y * 0.5 >= 0.004 and mc.y + ms.y * 0.5 <= 0.996,"Minimap viewport stays strictly inside painted map bounds near edges")
	check(mini.player_arrow.position.y < mini.MID.y and mini.player_arrow.position.distance_to(mini.MID) <= mini.RADIUS,"Player arrow shifts toward the northern rim when minimap center clamps")
	mini.view_meters = saved_view_meters
	mini.pixels_per_meter = mini.RADIUS * 2.0 / saved_view_meters
	mini.illustration.set_shader_parameter("map_span", Vector2.ONE * (saved_view_meters / c.Layout.METERS_PER_PIXEL) / c.Layout.MAP_SIZE)
	mini.update_view(world.walker.render_feet(), world.walker.heading)

func open_manual_tab(title: String) -> void:
	for button: Button in c.settings.find_children("*","Button",true,false):
		if button.text == title:
			click(button)
			return
	check(false,"Manual is missing tab "+title)

func check_restart_watch() -> void:
	c.chapter = c.Sites.index_of("watermill")
	c.select_site(c.chapter)
	world.walker.place_at(c.current.manifest.fire)
	c.cleared_sites["fallen_king"] = 1
	c.run.bone = 73
	c.current.combat.towers[0].install("barricade",2,160.)
	TestSupport.prepare_complete_ring(c.current)
	var seed_before: int = c.legacy.seed_value
	check(c.begin_night(), "Start a later camp after building in daylight")
	c.run.bone = 10
	c._open_settings()
	open_manual_tab("退出本夜")
	check(c.manual_page == "confirm_camp", "Night exit opens a camp-specific confirmation")
	open_manual_tab("取消")
	check(c.current.night and c.run.bone == 10 and c.manual_page == "preferences", "Cancel resumes the same watch menu")
	open_manual_tab("退出本夜")
	open_manual_tab("返回本关白天")
	check(c.settings == null and not c.current.night and c.current.manifest.id == "watermill", "Exit night returns to the current camp in daylight")
	check(c.run.bone == 73 and c.current.combat.towers[0].level == 2 and c.cleared_sites.has("fallen_king") and c.legacy.seed_value == seed_before, "Day supplies, defenses and campaign progress survive")
	c._open_settings()
	open_manual_tab("营火存档")
	open_manual_tab("从第一关重新开始")
	check(c.manual_page == "confirm", "Full expedition reset has its own confirmation")
	open_manual_tab("取消")
	check(c.manual_page == "saves", "Cancelling the expedition reset returns to saves")
	c._close_settings()

func check_bulletins() -> void:
	c.notice_left=0.
	c.announce("拾取  骨材 +2")
	check(c.notice_key == "pickup" and c.notice_left <= 2.5, "A pickup receipt is brief")
	c._tend_fire(false)
	check(c.notice_key == "camp_fuel" and c.notice_left <= 2.5, "A full fire immediately replaces a pickup receipt")
	c.notice("西路敌潮","举灯守住入口。","wave",2,"wave")
	check(c.notice_left <= 2.5, "Tactical notices use the short live duration")
	c.announce("拾取  余烬 +1")
	c.announce("拾取  余烬 +2")
	c._tend_fire(true)
	check(c.notice_key == "camp_fuel" and c.chronicle.headline.text != "西路敌潮","Newest notification immediately replaces the preceding bulletin")
	c.announce("危急警钟 · 回营添火")
	check(c.chronicle.headline.text=="危急警钟","An urgent warning immediately replaces the preceding bulletin")
	c.notice_left=0.
	c.notice("营地汤锅","需要举灯。","",1,"pot")
	var short_read: float = c.notice_left
	c.notice_left = .1
	var description := "锅底已经生火，汤冒起了热气。生命和灯油已经回满，下一夜守在河谷时还会缓慢恢复生命。"
	c.notice("营地汤锅",description,"",1,"pot")
	check(short_read <= 2.5 and c.notice_left <= 2.5,"Changed text keeps the same short live duration")
	c.notice_left = 1.
	c.notice("营地汤锅",description,"",1,"pot")
	check(c.notice_left <= 2.5,"Repeated identical text keeps a short live duration")
	c.announce("危急警钟 · 回营添火")
	check(c.notice_key == "fire","Replaced bulletins do not return later")
	c.notice_left=0.

func check_interaction_layout() -> void:
	var hud = c.chronicle
	var original_width: float = hud.size.x
	var actions := "长按 E 或右键  旧窑风箱 升级至 Lv.2    Enter  开始守夜    T  环营建造（1/12）    H  营火存档    I  添火"
	var detail := "守夜时消耗 3 余烬，喷火烧伤所选窑道上的敌人。修复需骨材和风箱皮。"
	for width: float in [1280., 480.]:
		hud.size.x = width
		hud._layout_interaction(actions, detail, .5)
		check(hud.prompt.get_rect().end.y + 3. <= hud.brief.position.y,"Wrapped actions leave space for the fixture description")
		check(hud.brief.get_rect().end.y + 4. <= hud.work_bar.position.y,"Work progress sits below all description lines")
		check(hud.note.get_rect().size.y >= hud.work_bar.get_rect().end.y + 7.,"Everything fits within the interaction panel")
		if width < 620.:
			check(hud.prompt.get_line_count() >= 2 and hud.brief.get_line_count() >= 2,"Narrow layout wraps both controls and details")
		var tall: float = hud.note.size.y
		hud._layout_interaction("E  拾取骨材", "", -1.)
		check(hud.note.size.y < tall and not hud.brief.visible and not hud.work_bar.visible,"A single pickup hint shrinks to one row")
	hud.size.x = original_width
	c._refresh_hud()

func check_locked_region_clock() -> void:
	var hud = c.chronicle
	var start: Vector3 = world.walker.global_position
	world.walker.place_at(Vector2(766, 585))
	c._refresh_hud()
	check(hud.phase_text.text == "未解锁区" and hud.chapter.text == "断桨水磨", "Locked region shows the status and location on separate lines")
	check(hud.phase_text.get_rect().end.y <= hud.chapter.position.y, "The clock title does not overlap the location")
	for row: Label in [hud.phase_text, hud.chapter]:
		var width := row.get_theme_font("font").get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size("font_size")).x
		check(row.get_line_count() == 1 and width <= row.size.x, "The full clock text fits on one line")
	world.walker.place_at_world(start)
	c._refresh_hud()

func load_world() -> void:
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	c = world.campaign
	guide = c.guide
	world.set_physics_process(false)
	world.walker.set_physics_process(false)

func check_layout(card) -> void:
	card.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	for view in [Vector2(1280,800),Vector2(960,540),Vector2(640,360)]:
		card.size = view
		await process_frame
		await process_frame
		check(card.page.get_global_rect().encloses(card.bar.get_global_rect()),"Footer remains inside the page")
		check(card.folio.get_rect().end.y < card.bar.position.y,"Reading area cannot overlap the footer")
		for caption: Label in card.text_scroll.find_children("*","Label",true,false):
			check(caption.size.x <= card.text_scroll.size.x+1.,"Text stays in reading column at %d px"%view.x)

func check_boss_plates() -> void:
	c.bestiary_seen_only = false
	c._open_codex("怪物")
	var known: Array = guide.known_pages()
	var hidden := 0
	for label: Label in c.settings.find_children("*","Label",true,false):
		if label.text == "？？？": hidden += 1
	check(hidden == 10 - known.size(),"Each undiscovered species or champion has only a hidden entry")
	check(c.settings.find_children("Portrait","TextureRect",true,false).size() == known.size(),"Only discovered monsters show their portrait")
	check(not guide.seen("boss/ossuary_hunt"),"Browsing does not fabricate an encounter")
	c._close_settings()
	var regions := []
	for page: int in guide.REGIONAL_PAGES:
		var data: Dictionary = guide.REGIONAL_PAGES[page]
		world.walker.place_at(c.Sites.CAMPS[c.Sites.index_of(data.site)].fire)
		world.focus = world.walker.position
		world.update_camera(1.)
		c.select_site(c.Sites.index_of(data.site), false)
		var field = c.current
		c.night_number = field.manifest.nights
		field.night = true
		field.ended = false
		guide.night_started()
		field.spawner.schedule = [[1.0,data.kind,0,true]]
		field.spawner.cursor = 0
		field.scheduled_spawn(data.kind,0)
		var foe = field.combat.enemies.back()
		check(foe.boss_title.contains(data.title), "Champion matches the real encounter: " + data.title)
		foe.age = 1.
		foe.position = field.field_point(world.walker.position)
		guide.night_seen[data.kind] = true
		if foe.kind == guide.Enemy.SHADE:
			foe.lit = false
			guide.check_field()
			check(not guide.seen("boss/" + data.site), "An unlit distant wraith has no field note")
		foe.lit = true
		guide.check_field()
		check(c.modal_open() and guide.kind == page and page in guide.known_pages(), "A new regional champion gets its own first-meeting card even when the base species is familiar")
		var plate = guide.overlay.portrait.texture
		check(plate.atlas == guide.overlay.REGIONAL_PLATES and plate.region not in regions, "Each champion has distinct artwork")
		regions.append(plate.region)
		await check_layout(guide.overlay)
		guide.close_entry()
		guide.check_field()
		check(not c.modal_open(), "A known champion does not interrupt the same wave twice")
		field.night = false
	var saved := Legacy.new()
	saved.setup()
	check(saved.journal.has("boss/ossuary_hunt") and saved.journal.has("boss/sandstone") and saved.journal.has("boss/root_keep"),
		"All three regional sightings survive a real save reload")

func test() -> void:
	var profile := OS.get_cache_dir().path_join("field-guide-%d.save"%OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE",profile)
	load_world()
	await process_frame
	check(guide.overlay != null and guide.overlay.get_script() == guide.Prologue,"Fresh campaign opens on the oath")
	if not guide.overlay:
		world.free()
		quit(1)
		return
	c.step(10.)
	check(not c.current.night,"Reading keeps the campaign in daylight")
	var story = guide.overlay
	check(world.get_viewport().disable_3d, "The full-screen movie suspends the hidden 3D pass")
	check(story.player.stream != null and story.layers["c1-en"].material.get_shader_parameter("timing") != null and story.layers["gold-face"].texture != null,"The clean picture, ink timing and original gold lettering load")
	check(not story.skip_hint.visible,"Skip hint is hidden on entry")
	click(story)
	check(story.skip_hint.visible and story.skip_hint.modulate.a == 0.,"A click starts the hint transparent")
	story._process(.1)
	check(story.skip_hint.modulate.a > 0. and story.skip_hint.modulate.a < 1.,"The grey hint fades in")
	check(c.audio.resolve_stream("skip_hint") != null,"The skip chime is available")
	press(KEY_ENTER)
	check(story.phase == story.Phase.OPENING,"Input during the opening cannot start the campaign")
	story._process(2.8)
	var fading: float = story.skip_hint.modulate.a
	check(fading > 0. and fading < 1.,"The hint fades out")
	click(story)
	check(is_equal_approx(story.skip_hint.modulate.a, fading),"Repeated input preserves the fade level")
	story._process(3.2)
	check(not story.skip_hint.visible,"The hint fades after a tap")
	story._draw_frame(story.cuts.title - 2)
	var before: float = story.paper.modulate.a
	story._draw_frame(story.cuts.title)
	var during: float = story.paper.modulate.a
	story._draw_frame(story.cuts.title + 2)
	check(story.wash.visible and story.paper.visible and 1. > before and before > during and during > story.paper.modulate.a and story.paper.modulate.a > 0., "Paper and camp crossfade across the cut")
	story.player.finished.emit()
	story._process(0.)
	await process_frame
	c.step(15.)
	check(story.phase == story.Phase.TITLE and story.title_plate.visible and story.has_live_frame and story.prompt.visible,"The last plate holds until input")
	check(not c.current.night,"Waiting on the title cannot start the watch")
	for label: Label in story.title_plate.find_children("*","Label",true,false):
		check(not label.is_visible_in_tree() or not label.text.contains("白天"),"Daytime instructions wait for title confirmation")
	click(story)
	check(c.notice_key == "day_prep_tip","The first daytime briefing appears when the title is confirmed")
	check(not c.modal_open() and guide.route_kind == "bone","A click on the title immediately starts the first watch")
	check(not world.get_viewport().disable_3d, "The live valley is rendered again on release")
	var trail = world.trail_guide
	check(trail.lesson_target.distance_to(c.works[0].caches[1].node.global_position)<.01,"Trail targets actual pickup")
	world.set_atlas_open(true)
	check(trail.lesson_stops.size()==3 and world.in_overview,"Opening work shows three stages ending at the bow part until it is collected")
	check(trail.camp_buttons[0].visible and trail.camp_buttons[1].disabled and not trail.camp_buttons[8].visible,"Map shows a lit first fire, muted northern fires, and no undiscovered side")
	check(trail.atlas_style.get_shader_parameter("access_mask") == world.minimap.illustration.get_shader_parameter("access_mask"),"Both maps use the same access mask")
	check(trail.point_unlocked(c.Layout.pixels_to_world(c.Sites.CAMPS[0].cache[0][0])) and not trail.point_unlocked(c.Layout.pixels_to_world(c.Sites.CAMPS[2].cache[0][0])),"Ownership covers the local part without exposing the kiln cache")
	var pin: Vector2 = trail.map_pin(0)
	trail.zoom_at(pin,2.)
	check(trail.atlas_zoom == 2. and pin.distance_to(trail.map_pin(0)) < 1.,"Atlas zoom retains the cursor's ground position")
	check(trail._sidebar_buttons.keys() == ["tracked", "camps", "npc", "giants", "creatures", "actions"] and world.minimap._filter_checks.keys() == trail._sidebar_buttons.keys(), "Both maps show the same six map symbols in reading order")
	trail.toggle_filter("tracked")
	check(not trail.is_layer_visible("guide") and not trail.is_layer_visible("supplies") and not trail.is_layer_visible("parts") and world.minimap._filter_checks.tracked.text.contains("关"),"Targets, routes and supplies share one switch on both maps")
	trail.toggle_filter("tracked")
	world.set_atlas_open(false)
	check_map_input()
	check_bulletins()
	check_interaction_layout()
	check_locked_region_clock()
	world.walker.global_position = c.works[0].caches[1].node.global_position
	c.pick_up()
	check(c.run.bone==8 and guide.route_kind=="fence","Pickup changes the route")
	var f = c.current
	world.walker.global_position = f.floor_at(f.slot_points[0])
	f.player = f.slot_points[0]
	c.interact()
	c._step_work(2.6,false)
	check(f.combat.towers[0].level == 0, "Holding the facility button cannot bypass building the west segment")
	press(KEY_T)
	click_ring(0)
	check(f.combat.towers[0].level == 1 and guide.route_kind == "part", "T and a real click on the west segment advances the bow lesson")
	press(KEY_T)
	world.walker.place_at(f.manifest.fire)
	check(not c.begin_night(),"First night stays locked before the old bow is repaired")
	world.walker.global_position = c.works[0].caches[0].node.global_position
	c.collect(0)
	check(guide.route_kind=="bow","The starting bones cover the west segment and the bow once its part is recovered")
	c.run.bone = 0
	guide.update_route()
	check(guide.route_kind=="bow_bone","A returning player who spent the early bones is directed to replacement materials")
	for attempt in 10:
		if guide.route_kind != "bow_bone": break
		world.walker.global_position = trail.lesson_target
		var id: int = c._near_supply()
		if id < 0 or not c.collect(id): break
	check(guide.route_kind=="bow","Enough bones redirect the trail to the actual bow")
	world.walker.global_position = f.floor_at(f.slot_points[1])
	f.player = f.slot_points[1]
	press(KEY_T)
	c._refresh_hud()
	check(c.build_mode and not c.chronicle.prompt.source.contains("退出建造") and not c.chronicle.prompt.source.contains("右键"), "Construction at the bow only offers available controls")
	press(KEY_T)
	c._refresh_hud()
	check(c.chronicle.prompt.source.begins_with("长按 E 或右键  修复"), "Leaving construction restores the bow repair prompt")
	c.interact()
	c._step_work(2.6,false)
	check(guide.route_kind=="ring" and not c.first_night_ready(),"Both repairs redirect the lesson to the remaining ring segments")
	var reserve = c.works[0].caches.back()
	world.walker.global_position = reserve.node.global_position
	c.collect(c.works[0].caches.size()-1)
	world.walker.place_at(f.manifest.fire)
	c._refresh_hud()
	# A broken west segment makes every authored flag span available in the same session.
	f.combat.towers[0].health = 0.
	press(KEY_T)
	c._clear_announcements()
	var placed := 0
	for i: int in f.ring_slot_indices:
		click_ring(i)
		placed += 1
		var progress: Vector2i = f.ring_progress()
		c._refresh_hud()
		var counter := "%d/%d" % [placed, progress.y]
		check(progress.x == placed and not c.chronicle.prompt.source.contains("退出建造"),"Building later segments keeps the introductory controls hidden")
		check(c.notice_left <= 2.5 and c.chronicle.headline.text.contains(counter), "Every placement immediately updates the displayed segment count, even during the facility lesson")
		if placed == 3: c.notice("旧弩床","修好的弩床会射击西路敌人。","",1,"fixture_lesson")
		check((c.notice_key == "fixture_lesson" if placed == 3 else c.notice_title.contains(counter)), "Each new bulletin replaces the preceding one")
	var span_count: int = c.Sites.flag_posts(f.manifest).size()
	check(placed == span_count and f.ring_progress() == Vector2i(span_count,span_count), "Every first-camp flag span was placed through the camera")
	var selected: int = f.ring_slot_indices[0]
	var next_segment: int = f.ring_slot_indices[1]
	var level_two_cost: Vector2i = f.combat.tower_sys.cost("barricade", 2, selected)
	c.run.bone = 100
	click_ring(selected)
	check(f.combat.towers[selected].level == 2 and c.run.bone == 100 - level_two_cost.y,
		"Clicking a built segment buys only its next rank")
	check(c.chronicle.headline.text.contains("Lv.2"), "The level two result replaces the construction count on click")
	check(f.combat.towers[next_segment].level == 1, "Reinforcing a segment leaves its neighbour at level one")
	press(KEY_RIGHT)
	check(c.keyboard_build_slot == selected, "Built segments remain selectable by keyboard")
	press(KEY_ENTER)
	check(f.combat.towers[selected].level == 3 and f.combat.towers[next_segment].level == 1,
		"A separate keyboard confirmation buys the third rank for that segment")
	check(c.chronicle.headline.text.contains("Lv.3"), "A second upgrade replaces level two immediately")
	check(c.begin_night() and c.notice_left>0,"First watch teaches fire")
	check(c.notice_key != "ring_build", "Starting the watch replaces the preparation message")
	c._refresh_hud()
	check(c.chronicle.bulletin.visible and c.chronicle.headline.text.contains("西路") and c.chronicle.dispatch.text.contains("被拦住"),"The visible dusk bulletin names the approach and the repaired fence")
	var clock_line: Label = c.chronicle.chapter
	check(clock_line.get_theme_font("font").get_string_size(clock_line.text,HORIZONTAL_ALIGNMENT_LEFT,-1,clock_line.get_theme_font_size("font_size")).x <= clock_line.size.x, "The entire camp name and three-digit fire strength fit in the clock")
	var camp_position: Vector3 = world.walker.global_position
	for poi in world.giant_relics.pois:
		if poi.id != "south_cauldron": continue
		world.walker.global_position = poi.position
		f.player = f.field_point(poi.position)
		c._refresh_hud()
		check(world.giant_relics.nearest_poi(poi.position) >= 0 and (not c.chronicle.note.visible or not c.chronicle.prompt.source.contains("生火")), "A night visit to the soup pot never offers daytime cooking")
		break
	world.walker.global_position = camp_position
	f.player = f.field_point(camp_position)
	world.focus = world.walker.position
	world.update_camera(1.)
	f.combat.clear_enemies()
	var shade = f.combat.spawn(1,1)
	shade.position = f.player
	shade.age = 1.
	shade.lit = false
	world.update_camera(1.)
	guide.check_field()
	check(not c.modal_open() and guide.seen("oil"),"Hidden shade prompts aiming without opening a card")
	shade.lit = true
	guide.check_field()
	check(guide.kind == 1 and c.modal_open(),"Revealed shade opens its dossier")
	var age: float = f.night_age
	var oil: float = f.oil
	c.step(4.)
	check(f.night_age==age and f.oil==oil,"Dossier freezes time and fuel")
	if guide.overlay:
		await check_layout(guide.overlay)
		click(guide.overlay.find_children("*","Button",true,false).back())
	check(guide.seen("foe/1") and not c.modal_open(),"Click releases combat and records entry")
	for i in guide.ENTRIES.size():
		if i == 1: continue
		var foe = f.combat.spawn(i,0)
		foe.position = f.player
		foe.age = .5
		guide.check_field()
		check(guide.kind==i,"Correct page for kind %d"%i)
		if guide.overlay:
			await process_frame
			var card = guide.overlay
			check(card.portrait.texture.region.size.x>0,"Card uses an illustrated plate")
			await check_layout(card)
			guide.close_entry()
	f.combat.player_hp -= 5.
	guide.check_field()
	check(guide.seen("health"),"First wound explains life")
	c.notice_left = 0.
	c.announce("苔沼迷雾升起 · 所有光照半径缩小 30%")
	check(c.chronicle.headline.text=="苔沼迷雾升起" and c.audio.resolve_stream("weather")!=null,"Fog bulletin and audio resolve")
	var broken = f.combat.towers[next_segment]
	broken.clear()
	c.works[c.active].sync()
	world.walker.place_at_world(f.floor_at(broken.position))
	f.player = f.field_point(world.walker.global_position)
	c._refresh_hud()
	check(c.chronicle.prompt.source.contains("补建"), "A collapsed ring segment displays its night rebuild action")
	var repair_cost: Vector2i = f.combat.tower_sys.repair_price(next_segment)
	var supplies := Vector2i(c.run.embers, c.run.bone)
	key_event(KEY_E, true)
	check(c.work_site == next_segment, "Holding E targets a destroyed ring segment at night")
	c._step_work(c.WORK_SECONDS, false)
	key_event(KEY_E, false)
	check(broken.health > 0. and f.navigation.wall_segments.has(next_segment)
		and Vector2i(c.run.embers, c.run.bone) == supplies - repair_cost, "Night rebuilding restores the barrier and charges the repair once")
	world.free()
	load_world()
	check(guide.overlay == null and guide.seen("foe/1"),"Reload keeps acknowledged pages")
	c._open_settings()
	open_manual_tab("随身行囊")
	open_manual_tab("物资")
	check(c.manual_page == "bag" and c.bag_section == "物资","Bag categories switch in place")
	open_manual_tab("图鉴")
	open_manual_tab("遗物")
	check(c.manual_page == "codex" and c.codex_section == "遗物","Landmarks share the codex")
	open_manual_tab("怪物")
	check(c.manual_page == "codex" and guide.overlay == null,"All known monsters can be read in the shared collection")
	var has_counter := false
	for label: Label in c.settings.find_children("*","Label",true,false):
		if label.text == "应对　" + str(guide.ENTRIES[0][1]): has_counter = true
	check(has_counter,"The archive includes tactics without opening a second page")
	await process_frame
	await process_frame
	for art: TextureRect in c.settings.find_children("Portrait","TextureRect",true,false):
		var row := art.get_parent()
		var info := row.get_child(1) as VBoxContainer
		check(info != null and info.get_child_count() == 3,"Each monster card owns its name, description and tactics")
		check(info.global_position.x >= art.get_global_rect().end.x,"Each card has its own picture on the left and text on the right")
	open_manual_tab("碑文")
	for id: String in root.get_node("OathDatabase").OATHS:
		if id in c.run.oaths or c.legacy.oath_archive.has(id): continue
		for label: Label in c.settings.find_children("*","Label",true,false):
			check(not label.text.contains(id),"Locked oaths hide their rewritten word")
	c._open_journal()
	c._replay_story()
	var replay = guide.overlay
	replay.player.finished.emit()
	replay._process(0.)
	press(KEY_ENTER)
	check(replay.phase == replay.Phase.CLOSED, "Enter dismisses the replay title immediately")
	check(c.settings != null and guide.overlay == null,"Finishing a replay returns to the manual")
	c._replay_story()
	replay = guide.overlay
	press(KEY_ESCAPE)
	check(c.manual_page == "journal" and guide.overlay == null,"Esc exits a replay directly to the journal")
	c._replay_story()
	replay = guide.overlay
	press(KEY_J)
	check(replay.skip_hint.visible and replay.phase == replay.Phase.OPENING,"A key reveals the skip hint")
	key_event(KEY_ENTER, true)
	replay._process(.7)
	key_event(KEY_ENTER, false)
	check(replay.hold_time == 0. and not replay.skip_progress.visible,"Letting go cancels the hold")
	key_event(KEY_KP_ENTER, true)
	replay._process(.7)
	check(replay.phase == replay.Phase.OPENING,"A second hold starts at zero")
	replay._process(.6)
	key_event(KEY_KP_ENTER, false)
	check(guide.overlay == replay and replay.phase == replay.Phase.TITLE and replay.prompt.visible,"Holding Enter stops at the title after release")
	click(replay)
	check(c.settings != null and guide.overlay == null,"A separate confirmation returns to the manual")
	await check_boss_plates()
	check_restart_watch()
	check_auto_attack_badge_first_night_only()
	check_zcool_glyphs()
	c.select_site(2)
	c.next_camp = true
	c.failed = false
	c.finished = false
	c.retreat_left = 0.
	c.dawn_left = 0.
	c.walking_to_stele = false
	c._refresh_hud()
	check(c.chronicle.prompt.source == "B  抵达", "Later marches show the compact B shortcut")
	check(c.hint_for("pickup", "full", "short") == "short", "Later camps skip basic pickup teaching")
	check("WASD 自行探索" in c.TIP_CATALOG[0][2] and "按 B 抵达营火" in c.TIP_CATALOG[0][2], "First-camp teaching and its replay include movement and camp travel")
	c.select_site(4)
	c.chapter = 4
	var fifth_camp = c.current
	c._begin_retreat()
	check(c.chronicle.bulletin.visible and c.chronicle.headline.text == "守住了", "Victory appears on the fifth camp immediately")
	c.retreat_left = 0.
	c._begin_dawn()
	c.dawn_left = 0.
	c.select_site(5, true)
	check(c.notice_left == 0.0 and not c.chronicle.bulletin.visible, "Marching to camp six removes camp five's notice")
	c._finish_march_at_fire()
	var picked := false
	for i in c.field_supplies.size():
		var supply: Dictionary = c.field_supplies[i]
		if supply.get("camp", "") != c.current.manifest.id or not c._supply_ready(supply): continue
		world.walker.place_at_world(supply.node.global_position)
		picked = c.collect(i)
		if picked: break
	check(picked and c.chronicle.headline.text.begins_with("已拾取"), "Collecting at camp six immediately shows the pickup")
	fifth_camp.report.emit("过期的第五关提示")
	check(c.chronicle.headline.text.begins_with("已拾取"), "A report from camp five cannot overwrite the pickup")
	c.show_commission_complete()
	check(c.chronicle.headline.text == "委托完成" and not c.chronicle.dispatch.visible and not c.chronicle.bulletin_folio.visible and c.chronicle.bulletin.self_modulate.a == 0., "A completed commission shows only the four-character caption")
	check(is_equal_approx(c.notice_left, 1.6), "A commission caption expires in 1.6 seconds")
	c.interaction_feedback("下一次拾取")
	check(c.chronicle.bulletin_folio.visible and c.chronicle.bulletin.self_modulate.a == 1.0, "A new interaction immediately restores the normal bulletin")
	world.free()
	var saved := Legacy.new()
	saved.setup()
	saved.start_expedition()
	check(saved.journal.has("oath"),"Journal survives a new expedition")
	DirAccess.remove_absolute(profile)
	print("Field guide failures: ", errors)
	quit(int(errors>0))

func check_zcool_glyphs() -> void:
	var font := preload("res://art/ZCOOLXiaoWei-Regular.ttf") as FontFile
	var ts := TextServerManager.get_primary_interface()
	var rid: RID = font.find_variation(Dictionary())
	var hui_idx := ts.font_get_glyph_index(rid, 32, 0x56DE, 0)
	var hui := ts.font_get_glyph_contours(rid, 32, hui_idx)
	check(hui_idx > 0 and hui.get("contours", PackedInt32Array()).size() == 4,
		"ZCOOLXiaoWei retains patched 4-contour 回 glyph")
	var zhou_idx := ts.font_get_glyph_index(rid, 32, 0x663C, 0)
	var zhou := ts.font_get_glyph_contours(rid, 32, zhou_idx)
	check(zhou_idx > 0 and zhou.get("contours", PackedInt32Array()).size() == 5,
		"ZCOOLXiaoWei retains patched 5-contour 昼 glyph")
	var zhang_idx := ts.font_get_glyph_index(rid, 32, 0x7AE0, 0)
	check(zhang_idx > 0, "ZCOOLXiaoWei contains 章 glyph")

func check_auto_attack_badge_first_night_only() -> void:
	var prev_watches: Dictionary = c.completed_watches.duplicate()
	var prev_night: bool = c.current.night
	var prev_ended: bool = c.current.ended
	var prev_auto: bool = c.legacy.auto_attack
	var prev_survey: bool = c.survey
	c.survey = false
	c.mark_hint_used("auto_attack_shown")
	c.mark_hint_used("auto_attack_choice")
	c.current.night = true
	c.current.ended = false
	c.failed = false
	c.finished = false
	c.next_camp = false
	world.focus = world.walker.global_position
	world.update_camera(1.0)
	c.completed_watches.clear()
	c.present(0.016)
	check(c.chronicle.auto_attack_follow_btn.visible and not c.chronicle.auto_attack_head_btn.visible,
		"First night shows the floating V auto-attack badge once unlocked")
	c.completed_watches[c.current.manifest.id] = 1
	c.present(0.016)
	check(not c.chronicle.auto_attack_follow_btn.visible and not c.chronicle.auto_attack_head_btn.visible,
		"Later nights hide the floating V auto-attack badge")
	var toggled_before: bool = c.legacy.auto_attack
	c.toggle_auto_attack()
	check(c.legacy.auto_attack != toggled_before,
		"Toggling auto-attack with V still works on later nights")
	c.completed_watches = prev_watches
	c.current.night = prev_night
	c.current.ended = prev_ended
	c.legacy.auto_attack = prev_auto
	c.survey = prev_survey
	c.present(0.016)
