extends SceneTree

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
	check(c.preparation == c.day_budget_for(0),"Reading does not spend daylight")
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
	check(c.preparation == c.day_budget_for(0),"Waiting on the title does not spend daylight")
	click(story)
	check(not c.modal_open() and guide.route_kind == "bone","A click on the title immediately starts the first watch")
	check(not world.get_viewport().disable_3d, "The live valley is rendered again on release")
	var trail = world.trail_guide
	check(trail.lesson_target.distance_to(c.works[0].caches[1].node.global_position)<.01,"Trail targets actual pickup")
	world.set_atlas_open(true)
	check(trail.atlas_line.size()>=2 and world.in_overview,"Expanded atlas projects the lesson")
	world.set_atlas_open(false)
	world.walker.global_position = c.works[0].caches[1].node.global_position
	c.interact()
	check(c.run.bone==8 and guide.route_kind=="fence","Pickup changes the route")
	var f = c.current
	world.walker.global_position = f.floor_at(f.slot_points[0])
	f.player = f.slot_points[0]
	c.interact()
	c._step_work(2.6,false)
	check(f.combat.towers[0].level==1 and not trail.lesson_target.is_finite(),"Holding repair ends the guided trail")
	check(c.begin_night(true) and c.notice_left>0,"First watch teaches fire")
	c._refresh_hud()
	check(c.chronicle.bulletin.visible and c.chronicle.headline.text.contains("西路") and c.chronicle.dispatch.text.contains("被拦住"),"The visible dusk bulletin names the approach and the repaired fence")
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
	c.announce("苔沼迷雾升起 · 所有光照半径缩小 30%")
	check(c.chronicle.headline.text=="苔沼迷雾升起" and c.audio.resolve_stream("weather")!=null,"Fog bulletin and audio resolve")
	world.free()
	load_world()
	check(guide.overlay == null and guide.seen("foe/1"),"Reload keeps acknowledged pages")
	c._open_settings()
	c._open_book()
	check(guide.browsing and guide.kind == 0,"Book can be reopened at camp")
	guide.turn(5)
	check(guide.kind==5,"Browse unlocked boss")
	guide.close_entry()
	check(c.settings != null,"Review returns to the manual")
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
	world.free()
	var file := FileAccess.open(profile,FileAccess.WRITE)
	file.store_var({"version":2,"seed_value":444,"learned":2,"levels":{"lamp":2},"checkpoint":{"phase":"day"}})
	file.close()
	var old := Legacy.new()
	old.setup()
	check(old.journal.has("oath") and old.learned==2 and old.strength("lamp")==2,"Existing expedition migrates without a forced prologue")
	old.new_seed()
	check(old.journal.has("oath"),"Journal survives a lost expedition")
	DirAccess.remove_absolute(profile)
	print("Field guide failures: ", errors)
	quit(int(errors>0))
