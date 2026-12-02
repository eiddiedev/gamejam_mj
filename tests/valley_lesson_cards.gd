extends SceneTree
## Drive nighttime card input, existing profiles and the combat effects advertised on the cards.
const Legacy := preload("res://scripts/valley/VigilLegacy.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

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
	var reread := Legacy.new()
	reread.setup()
	check(reread.levels==book.levels and reread.pending==1,"Migration is idempotent")
	DirAccess.remove_absolute(profile)

func verify_pool() -> void:
	var book := Legacy.new()
	book.new_seed()
	for i in 45:
		book.pending = 1
		var hand := book.lesson_offers()
		check(hand.size()==3 and hand[0]!=hand[1] and hand[1]!=hand[2] and hand[0]!=hand[2], "Distinct choices at every level")
		check(hand==book.lesson_offers(),"Draft remains stable until a card is taken")
		var picked := ""
		for id in hand:
			if not id.ends_with("_temper"):
				picked=id
				break
		if picked.is_empty():
			# Selecting another perfected tool moves the reserved slot away on the next draft.
			picked=hand[0]
		check(book.learn(picked),"A displayed upgrade can be learned")
	var families := {}
	for n in range(1, 30):
		book.seed_value=n
		book.levels={}
		book.last_family=""
		families[str(book.lesson_offers())]=true
	check(families.size()>3,"Different expeditions offer different opening hands")

func run() -> void:
	var profile := OS.get_cache_dir().path_join("vigil-lessons-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()])
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	verify_profile_upgrade(profile)
	verify_pool()
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	var c = world.campaign
	await process_frame
	check(c.training==null and not c.modal_open(),"First launch starts at the hearth")
	send_key(KEY_B)
	check(c.training==null,"No daytime equipment selection")
	check(c.begin_night(true),"Begin watch")
	var f=c.current
	if DisplayServer.get_name() == "headless":
		c.audio.setup()
	send_key(KEY_SHIFT)
	check(c.audio.resolve_stream("dash") != null and c.audio.last_played_ms.has("dash"), "A successful nighttime dash sounds")
	c.audio.last_played_ms.erase("dash")
	send_key(KEY_SHIFT)
	check(not c.audio.last_played_ms.has("dash"), "A dash on cooldown stays silent")
	for i in 3:
		f.spawner.release(f.spawner.schedule[i][0], f.scheduled_spawn)
		f.combat.damage_enemy(f.combat.enemies.back(),1000.)
	c.step(.01)
	var menu=c.training
	check(menu!=null,"Three west-road kills open the first draft")
	if menu == null:
		world.free()
		DirAccess.remove_absolute(profile)
		quit(1)
		return
	check(c.audio.resolve_stream("level_up") != null and c.audio.last_played_ms.has("level_up"), "Opening the draft sounds its own cue")
	var age: float = f.night_age
	c.step(1.)
	check(is_equal_approx(age,f.night_age),"Selection pauses the watch")
	var buttons: Array = menu.panel.find_children("*","Button",true,false)
	for b: Button in buttons:
		check(b.accessibility_name.length()>8 and b.get_child(0) is Node2D,"Card has its own icon and a spoken effect")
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
	check(c.training==null and c.legacy.strength(chosen)==1,"First activating click learns the pictured effect")
	world.set_foreground(true)
	var saved:=Legacy.new()
	saved.setup()
	check(saved.strength(chosen)==1 and saved.pending==0,"Choice survives a real file reload")
	c.legacy.levels={"lamp":3}
	c.legacy.last_family="lamp"
	c.legacy.award("fork-test", c.legacy.threshold())
	c.step(.01)
	check("lamp_brand" in c.training.order and "lamp_frost" in c.training.order,"Both lamp branches offered together")
	var branch_index: int=c.training.order.find("lamp_brand")
	send_key(KEY_1+branch_index)
	check(c.training==null and c.legacy.strength("lamp_brand")==1,"Keyboard grants the selected branch")
	verify_combat(f,c)
	world.free()
	if DisplayServer.get_name()!="headless": await create_timer(.18).timeout
	DirAccess.remove_absolute(profile)
	OS.unset_environment("NIGHTWATCH_PROFILE")
	print("Night upgrade card checks finished with %d errors" % failures)
	quit(1 if failures else 0)

func verify_combat(f,c) -> void:
	f.combat.clear_enemies()
	c.legacy.levels={"lamp":3,"lamp_frost":2,"lamp_brand":3}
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
	c.legacy.levels={"spark":3,"spark_chain":1,"spark_burst":1}
	var target=f.combat.spawn(3,0)
	var third=f.combat.spawn(3,0)
	target.position=foe.position+Vector2(18,2)
	third.position=target.position+Vector2(22,3)
	check(f.shoot_spark() and third.health<third.max_health and target.health<target.max_health,"A spark chains to a third target and bursts")
	c.legacy.levels={"step":3,"step_edge":2,"step_oil":2}
	f.oil=10.
	f.dash_hits.clear()
	foe.position=f.player+Vector2.RIGHT*25.
	var before: float=foe.health
	f.dash_sweep(f.player,f.player+Vector2.RIGHT*50.)
	var after: float=foe.health
	f.dash_sweep(f.player,f.player+Vector2.RIGHT*50.)
	check(before>after and is_equal_approx(foe.health,after) and is_equal_approx(f.oil,14.),"One sweep hit and one oil refund per dash")
