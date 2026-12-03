extends SceneTree
## Drive nighttime card input, existing profiles and the combat effects advertised on the cards.
const Legacy := preload("res://scripts/valley/VigilLegacy.gd")
const LessonGlyph := preload("res://scripts/valley/VigilLessonGlyph.gd")
const Lessons := preload("res://scripts/valley/VigilLessons.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func verify_return_character(label: Label) -> void:
	var server := TextServerManager.get_primary_interface()
	var font := label.get_theme_font("font").get_rids()[0]
	var size := Vector2i(label.get_theme_font_size("font_size"), 0)
	var glyph := server.font_get_glyph_index(font, size.x, "回".unicode_at(0), 0)
	server.font_render_glyph(font, size, glyph)
	var page := server.font_get_glyph_texture_idx(font, size, glyph)
	var atlas := server.font_get_texture_image(font, size, page)
	if atlas == null:
		check(false, "The bulletin must render 回 into its font atlas")
		return
	var bounds := Rect2i(server.font_get_glyph_uv_rect(font, size, glyph))
	var strokes := 0
	var ink := false
	for x in range(bounds.position.x, bounds.end.x):
		var filled := atlas.get_pixel(x, bounds.get_center().y).a >= .3
		if filled and not ink:
			strokes += 1
		ink = filled
	check(strokes == 4, "The two hollow boxes of 回 must show four vertical strokes at bulletin size")

func mouse(button: Button, pressed: bool) -> void:
	var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	check(root.gui_get_hovered_control() == button, "Pointer hits " + button.text)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.global_position = point
	event.pressed = pressed
	root.push_input(event, true)

func click(button: Button) -> void:
	mouse(button, true)
	mouse(button, false)

func send_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)

func verify_profile_upgrade(profile: String) -> void:
	var v1 := {"version":1, "primary":"blade", "secondary":"ring", "levels":{"blade":3,"lamp":2,"ring":3},
		"xp":5, "learned":8, "pending":1, "seed_value":876, "credits":2, "claims":{"past":true},
		"checkpoint":{"phase":"day"}}
	var file := FileAccess.open(profile, FileAccess.WRITE)
	file.store_var(v1)
	file.close()
	var book := Legacy.new()
	book.setup()
	check(book.strength("blade")==3 and book.strength("lamp")==2 and book.strength("ring")==3, "Old mastery survives without slot limits")
	check(book.pending==1 and book.credits==2 and book.claims.has("past") and book.checkpoint.phase=="day","Convert the whole v1 profile")
	var v4 := {"version":4, "levels":{"ring":3,"ring_catch":2,"ring_spin":3,"ring_temper":6}, "pending":2, "learned":14,
		"checkpoint":{"expedition":{"levels":{"lamp":3,"lamp_brand":2},"xp":17},"phase":"dusk"},
		"manual_save":{"expedition":{"levels":{"blade":3,"blade_heavy":1},"learned":4},"phase":"day"}}
	file = FileAccess.open(profile, FileAccess.WRITE)
	file.store_var(v4)
	file.close()
	book = Legacy.new()
	book.setup()
	check(book.levels == {"ring":6} and book.learned == 14, "Legacy branches collapse, retaining spent refinements in historical investment")
	check(book.checkpoint.expedition.levels == {"lamp":5} and book.checkpoint.expedition.xp == 17, "Auto-save equipment converts independently")
	check(book.manual_save.expedition.levels == {"blade":4} and book.manual_save.expedition.learned == 4, "Manual expedition keeps its own rank")
	var reread := Legacy.new()
	reread.setup()
	check(reread.levels==book.levels and reread.pending==2 and reread.manual_save == book.manual_save,"Migration is idempotent")
	DirAccess.remove_absolute(profile)

func verify_pool() -> void:
	var book := Legacy.new()
	book.new_seed()
	for i in 25:
		book.pending = 1
		var hand := book.lesson_offers()
		check(not hand.is_empty() and hand.size()<=3 and hand==book.lesson_offers(), "Draft is stable and nonempty")
		for id in hand: check(hand.count(id)==1 and book.strength(id)<5,"Unique offers respect the fifth-camp gate")
		check(book.learn(hand[0]),"A displayed upgrade can be learned")
	check(book.levels.size()==5 and book.lesson_offers().is_empty(),"Five held rank-five items wait for camp five")
	book.finale_unlocked = true
	for i in 5:
		book.pending = 1
		var hand := book.lesson_offers()
		check(hand.size()==mini(3,5-i) and book.learn(hand[0]), "Terminal offers contract to the remaining legal equipment")
	check(book.fully_trained() and book.lesson_offers().is_empty(),"Full loadout closes the pool")
	book.award("full-pick",500)
	check(book.pending == 0 and book.xp == 0, "Full loadout stops banking upgrades")
	book.start_expedition()
	check(not book.finale_unlocked and book.levels.is_empty(),"Next expedition resets loadout and rank gate")
	var families := {}
	for n in range(1, 30):
		book.seed_value=n
		book.levels={}
		book.last_family=""
		families[str(book.lesson_offers())]=true
	check(families.size()>3,"Different expeditions offer different opening hands")

func verify_card_type(menu) -> void:
	var effect: Label = menu.cards[menu.order[0]].get_node("Effect")
	var original_text := effect.text
	for gear: String in Lessons.FORMS:
		for rank in range(1,7):
			effect.text = Lessons.choice_effect(gear,rank)
			check(effect.get_line_count() <= 2, "%s rank %d fits the effect area" % [gear,rank])
	effect.text = original_text
	var full_size: Vector2 = menu.size
	for canvas: Vector2 in [Vector2(1280,800),Vector2(960,600),Vector2(680,430)]:
		menu.size = canvas
		menu.fit_spread()
		var safe := Rect2(Vector2(10,8),canvas - Vector2(20,16))
		var spread: Rect2 = menu.panel.get_transform() * Rect2(Vector2.ZERO,menu.panel.size)
		check(safe.encloses(spread), "All three cards fit the logical canvas at "+str(canvas))
		var y := effect.global_position.y
		for b: Button in menu.cards.values():
			var other: Label = b.get_node("Effect")
			check(is_equal_approx(other.global_position.y,y) and other.vertical_alignment == VERTICAL_ALIGNMENT_TOP,"Card descriptions share a first-line baseline")
	menu.size = full_size
	menu.fit_spread()

func verify_rehearsal_type() -> void:
	var trial = load("res://tools/valley/feedback_trial.gd").new()
	root.add_child(trial)
	var prior_canvas := root.content_scale_size
	var prior_size := root.size
	for canvas: Vector2i in [Vector2i(1280,800),Vector2i(680,430)]:
		root.content_scale_size = canvas
		root.size = canvas
		for idx in trial.CASES.size():
			trial.scenario = idx
			trial.update_controls()
			await process_frame
			await process_frame
			var hint: Label = trial.hint
			var panel := hint.get_parent().get_parent() as PanelContainer
			check(hint.get_line_count() == 2, "Trial instructions have two intentional lines in scenario "+str(idx+1))
			var bottom_gap := panel.get_global_rect().end.y - hint.get_global_rect().end.y
			check(bottom_gap >= 12. and bottom_gap <= 15., "Trial panel follows both lines with consistent bottom padding")
			for b: Button in panel.find_children("*","Button",true,false):
				var face := b.get_theme_font("font")
				var available := b.size.x-b.get_theme_stylebox("normal").get_minimum_size().x
				var measured := face.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
				check(measured<=available,"Trial shortcut fits without an ellipsis: "+b.text)
	root.content_scale_size = prior_canvas
	root.size = prior_size
	var campaign = trial.world.campaign
	campaign._open_forge("SWORE")
	check(not trial.controls_layer.visible, "The rehearsal legend gives the stone the whole screen")
	var stone = campaign.forge
	campaign.forge = null
	stone.free()
	check(trial.controls_layer.visible, "Rehearsal shortcuts return after engraving closes")
	trial.free()

func run() -> void:
	var profile := OS.get_cache_dir().path_join("vigil-lessons-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()])
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	verify_profile_upgrade(profile)
	verify_pool()
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	var c = world.campaign
	await process_frame
	verify_return_character(c.chronicle.dispatch)
	verify_return_character(c.chronicle.headline)
	check(c.training==null and not c.modal_open(),"First launch starts at the hearth")
	send_key(KEY_B)
	check(c.training==null,"No daytime equipment selection")
	c.current.combat.towers[0].install("barricade",1,160.)
	c.current.combat.towers[1].install("ballista",1,160.)
	world.walker.place_at(c.current.manifest.fire)
	check(c.begin_night(true),"Begin watch")
	var f=c.current
	if DisplayServer.get_name() == "headless":
		c.audio.setup()
	send_key(KEY_SHIFT)
	check(c.audio.resolve_stream("dash") != null and c.audio.last_played_ms.has("dash"), "A successful nighttime dash sounds")
	c.audio.last_played_ms.erase("dash")
	send_key(KEY_SHIFT)
	check(not c.audio.last_played_ms.has("dash"), "A dash on cooldown stays silent")
	var opening_kills := 0
	for i in f.spawner.schedule.size():
		f.spawner.release(f.spawner.schedule[i][0], f.scheduled_spawn)
		f.combat.damage_enemy(f.combat.enemies.back(),1000.)
		opening_kills += 1
		if c.legacy.pending > 0: break
	var early_fraction := float(opening_kills) / float(f.spawner.schedule.size())
	check(early_fraction >= .20 and early_fraction <= .42, "First draft follows several full packs in the opening half (%d kills, %.2f of watch)" % [opening_kills,early_fraction])
	c.step(.01)
	check(c.training == null, "The last kill has a short readable beat before the draft")
	c.step(.12)
	var menu=c.training
	check(menu!=null,"Banked opening kills earn the first draft")
	if menu == null:
		world.free()
		DirAccess.remove_absolute(profile)
		quit(1)
		return
	check(menu.presenting and menu.panel.modulate.a == 0.0, "Combat stops before the cards appear")
	send_key(KEY_1)
	check(c.legacy.pending == 1, "An attack key during the transition cannot spend the upgrade")
	while menu.presenting: await process_frame
	check(c.audio.resolve_stream("level_up") != null and c.audio.last_played_ms.has("level_up"), "Opening the draft sounds its own cue")
	var age: float = f.night_age
	c.step(1.)
	check(is_equal_approx(age,f.night_age),"Selection pauses the watch")
	var buttons: Array = menu.panel.find_children("*","Button",true,false)
	for i in buttons.size():
		var b: Button = buttons[i]
		var glyph := b.get_child(0) as LessonGlyph
		var id: String = menu.order[i]
		check(glyph != null and glyph.equipment == Lessons.family(id) and glyph.rank == c.legacy.strength(id) + 1 and not glyph.small,
			"Every card illustrates the equipment at its offered rank")
		check(b.accessibility_name.length()>8,"Card has a spoken effect")
		for line: Label in b.find_children("*","Label",true,false):
			check(Rect2(Vector2.ZERO,b.size).encloses(line.get_rect()),"Full caption fits inside the card")
			var face: FontVariation=line.get_theme_font("font")
			for ch: String in line.text:
				var cp:=ch.unicode_at(0)
				if cp>=0x4e00 and cp<=0x9fff:
					var covered := face.base_font.has_char(cp) or face.fallbacks.any(func(font: Font): return font.has_char(cp))
					check(covered,"Missing bundled glyph "+ch)
	var chosen: String=menu.order[1]
	click(buttons[1])
	check(c.training == menu and c.legacy.pending == 1, "Combat clicks cannot spend an upgrade when cards first appear")
	mouse(buttons[1], true)
	while Time.get_ticks_msec() <= menu.accept_click_at:
		await process_frame
	mouse(buttons[1], false)
	check(c.training == menu and c.legacy.pending == 1, "Releasing a guarded press after the delay cannot choose a card")
	world.set_foreground(false)
	click(buttons[1])
	check(c.training==menu and menu.locked and c.legacy.strength(chosen)==1,"The activating click learns immediately and stamps the chosen card")
	send_key(KEY_1)
	menu.choose(chosen)
	await create_timer(.28).timeout
	check(c.training==null and c.legacy.learned==1, "Extra input during the stamp cannot grant another lesson")
	world.set_foreground(true)
	var saved:=Legacy.new()
	saved.setup()
	check(saved.strength(chosen)==1 and saved.pending==0,"Choice survives a real file reload")
	c.legacy.levels={"lamp":3}
	c.legacy.last_family="lamp"
	c.legacy.award("fork-test", c.legacy.threshold() * 2 + 8)
	c.step(.01)
	check("lamp" in c.training.order and c.training.order.size()==3,"The last equipment can advance alongside new choices")
	while c.training.presenting: await process_frame
	var kit = c.training.panel.get_node("Equipment/lamp")
	check(kit.tooltip_text.contains("3") and kit.get_child_count() == 2, "Learned equipment occupies its slot")
	var compact := kit.get_child(0) as LessonGlyph
	check(compact != null and compact.equipment == "lamp" and compact.small and compact.rank == 3,
		"The rack illustrates the owned lamp at rank three while its card previews rank four")
	var branch_index: int=c.training.order.find("lamp")
	verify_card_type(c.training)
	send_key(KEY_1+branch_index)
	check(c.training != null and c.training.locked and c.legacy.strength("lamp")==4,"Keyboard grants the selected branch at confirmation")
	await create_timer(.28).timeout
	check(c.training != null and not c.training.locked and c.legacy.pending == 1, "Next queued choice starts with its own input guard")
	while c.training.presenting: await process_frame
	send_key(KEY_1)
	await create_timer(.28).timeout
	check(c.training == null and c.legacy.pending == 0, "Two consecutive rewards consume exactly two choices")
	verify_combat(f,c)
	verify_debuts(f, c)
	Engine.set_meta("vigil_original_feedback", true)
	c.legacy.award("original-draft", c.legacy.threshold())
	c.step(.02)
	if c.training:
		var old_choice: String = c.training.order[0]
		c.training.choose(old_choice)
		check(c.training == null and c.skill_debuts.is_empty(), "Original feedback confirms immediately without debut accents")
	else:
		check(false, "Original feedback still offers lessons")
	Engine.remove_meta("vigil_original_feedback")
	world.free()
	await verify_rehearsal_type()
	# The dummy audio driver releases queued WAV playbacks in wall time, even with --fixed-fps.
	var audio_drained_at := Time.get_ticks_msec() + 180
	while Time.get_ticks_msec() < audio_drained_at:
		OS.delay_msec(10)
		await process_frame
	DirAccess.remove_absolute(profile)
	OS.unset_environment("NIGHTWATCH_PROFILE")
	print("Night upgrade card checks finished with %d errors" % failures)
	quit(1 if failures else 0)

func verify_combat(f,c) -> void:
	f.combat.clear_enemies()
	c.legacy.levels={"lamp":5}
	f.aim=Vector2.RIGHT
	f.four_way=true
	f.oil=90.
	f.lantern_on=true
	var foe=f.combat.spawn(3,0)
	foe.position=f.player+Vector2.LEFT*80.
	f._advance_skills(.1)
	check(is_equal_approx(foe.chill_fraction,.40) and foe.lamp_brand_left==4.,"Rear beam applies the chosen cold and burn effects")
	f.lantern_on=false
	var hp: float=foe.health
	f.combat.enemy_sys.step_enemy(foe,.5)
	check(foe.health<hp and foe.lamp_brand_left<4.,"Scorch continues after the lantern turns off")
	c.legacy.levels={"spark":5}
	var target=f.combat.spawn(3,0)
	var third=f.combat.spawn(3,0)
	target.position=foe.position+Vector2(18,2)
	third.position=target.position+Vector2(22,3)
	check(f.shoot_spark(),"Emitter acquires a target and visibly primes")
	for tick in 95: f.advance_spark(1./60.)
	check(third.health<third.max_health and target.health<target.max_health,"Piercing and forked sparks reach the nearby group")
	c.legacy.levels={"step":4}
	f.oil=10.
	f.dash_hits.clear()
	foe.position=f.player+Vector2.RIGHT*25.
	var before: float=foe.health
	f.dash_sweep(f.player,f.player+Vector2.RIGHT*50.)
	var after: float=foe.health
	f.dash_sweep(f.player,f.player+Vector2.RIGHT*50.)
	check(before>after and is_equal_approx(foe.health,after) and is_equal_approx(f.oil,14.),"One sweep hit and one oil refund per dash")

func verify_debuts(f, c) -> void:
	f.combat.clear_enemies()
	c.legacy.levels = {"blade":4, "lamp":4, "spark":1}
	c.skill_debuts.assign({"blade":"blade", "lamp":"lamp", "spark":"spark"})
	f.combat.blade_cuts.emit(f.player, Vector2.RIGHT, false)
	check(c.skill_debuts.has("blade"), "A light cut keeps a new heavy-strike accent in reserve")
	f.combat.blade_cuts.emit(f.player, Vector2.RIGHT, true)
	check(not c.skill_debuts.has("blade"), "The first heavy swing consumes its accent")
	f.lantern_on = true
	f.oil = 90.
	f._advance_skills(.01)
	check(c.skill_debuts.has("lamp") and c.skill_debuts.has("spark"), "A cold wick and a spark wait for a real target")
	var foe = f.combat.spawn(0, 0)
	foe.health = 600.
	foe.position = f.player + Vector2.RIGHT*50.
	f.spark_wait = 0.
	f._advance_skills(.01)
	for i in 45: f.advance_spark(1./60.)
	check(foe.chill_left > 0. and not c.skill_debuts.has("lamp") and not c.skill_debuts.has("spark"), "Cold lamp and spark accent a real use exactly once")
