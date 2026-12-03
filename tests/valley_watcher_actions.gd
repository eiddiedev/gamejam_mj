extends SceneTree
## Exercise the playable rig through the campaign input and combat clocks.
var world
var campaign
var figure
var errors := 0
const DT := 1.0 / 60.0


func right_click(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = down
	campaign.handle(event)

func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)


func key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	campaign.handle(event)


func mouse(down: bool, at := Vector2.ZERO) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	campaign.handle(event)


func point_at(bearing: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	var target: Vector3 = world.walker.global_position + Vector3(bearing.x * 4.0, .60, bearing.y * 4.0)
	motion.position = world.guide_camera.unproject_position(target)
	world._unhandled_input(motion)


func check_keyboard_facing_and_mouse_ignored(fps: int, moving: bool) -> void:
	var dt := 1.0 / fps
	var step := Vector2.DOWN * 3.0 * dt if moving else Vector2.ZERO
	for i in 30:
		world.walker.previous_heading = world.walker.heading
		world.walker.animate(step, dt)
		campaign.present(dt)
	var before_aim: Vector2 = campaign.current.aim
	var before_yaw: float = figure.rotation.y
	for pointer in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT]:
		point_at(pointer)
		campaign.present(dt)
		check(campaign.current.aim.dot(before_aim) > .999, "Mouse motion does not alter aim at %d Hz, moving=%s" % [fps, moving])
		check(absf(angle_difference(figure.rotation.y, before_yaw)) < .001 and absf(figure.layer.torso_yaw) < .001, "Mouse motion does not twist or turn the watcher at %d Hz, moving=%s" % [fps, moving])
		if campaign.current.night:
			var lit_axis: Vector3 = -campaign.lighting.torch.global_basis.z
			check(Vector2(lit_axis.x, lit_axis.z).normalized().dot(before_aim) > .999, "Lantern follows character facing rather than cursor at %d Hz" % fps)


func present() -> void:
	campaign.present(DT)


func tick() -> void:
	campaign.current.step_guard(DT)
	present()


func check_sword_lock(field) -> void:
	var fight = field.combat
	var actor: PlayerCombat = fight.player_sys
	var original_travel: Vector2 = world.walker.travel
	world.walker.travel = Vector2.ZERO
	field.aim = Vector2.RIGHT
	var rear = fight.spawn(fight.Enemy.CRAWLER, 0)
	var front = fight.spawn(fight.Enemy.CRAWLER, 0)
	var hidden = fight.spawn(fight.Enemy.SHADE, 0)
	rear.position = field.player + Vector2.LEFT * 40.
	front.position = field.player + Vector2.RIGHT * 65.
	hidden.position = field.player + Vector2.UP * 25.
	hidden.lit = false
	key(KEY_J)
	check(actor.strike_facing.dot(Vector2.LEFT) > .999, "J turns the sword toward the nearest visible enemy behind the watcher")
	var rear_hp: float = rear.health
	for i in 66: actor.tick(DT, fight.enemies)
	check(rear.health < rear_hp and front.health == front.max_health, "The locked light attack hits its selected target")
	mouse(true)
	for i in 30: actor.tick(DT, fight.enemies)
	rear.position = field.player + Vector2.LEFT * 190.
	front.position = field.player + Vector2.DOWN * 36.
	mouse(false)
	check(actor.strike_heavy and actor.strike_facing.dot(Vector2.DOWN) > .999, "A charged mouse attack chooses the nearest target on release")
	for i in 90: actor.tick(DT, fight.enemies)
	front.position = field.player + Vector2.DOWN * 230.
	hidden.position = field.player + Vector2.RIGHT * 30.
	field.aim = Vector2.RIGHT
	var hidden_hp: float = hidden.health
	check(field.sword_lock_direction(Vector2.UP,92.).is_equal_approx(Vector2.UP), "An unseen shade or an enemy outside sword reach cannot turn the blade")
	key(KEY_J)
	for i in 90: actor.tick(DT, fight.enemies)
	check(hidden.health < hidden_hp and not hidden.lit, "A manually aimed sword can still strike an unseen shade")
	fight.clear_enemies()
	world.walker.travel = original_travel


func run() -> void:
	world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.walker.set_physics_process(false)
	await physics_frame
	world.set_foreground(true)
	campaign = world.campaign
	figure = world.walker.figure
	var field = campaign.current
	var fight = field.combat
	var actor: PlayerCombat = fight.player_sys
	world.walker.place_at(field.manifest.cache[1][0])
	campaign.step(DT)
	key(KEY_E)
	present()
	check(figure.layer.action == &"Pickup", "Successful pickup reaches the character rig")
	campaign.run.embers = 40
	world.walker.place_at(field.manifest.sites[2][1])
	campaign.step(DT)
	right_click(true)
	present()
	check(figure.layer.action == &"RepairStart", "Starting work reaches for the tool")
	campaign.step(.3)
	present()
	check(figure.layer.action == &"Repair" and figure._hammer.visible, "Holding work equips the hammer")
	right_click(false)
	present()
	check(figure.layer.action == &"RepairEnd", "Ending work lowers the hammer")
	for i in 12: present()
	check(not figure._hammer.visible, "Releasing work puts the tool away")
	world.set_atlas_open(true)
	for i in 10: present()
	check(figure.layer.action == &"ReadAtlas" and figure._chart.visible, "Reading raises the field atlas")
	world.set_atlas_open(false)
	for i in 30: figure.animate_walk(2.0 * DT, DT, .28)
	check(figure._clip == &"Strides/WadeForward", "Travel through shallow water selects the high stepping gait")
	for i in 60: figure.animate_walk(0, DT)
	check(figure._clip == &"Idle", "Stopping in water settles the feet")
	world.walker.place_at(field.manifest.fire)
	campaign.step(DT)
	var chest := BoneAttachment3D.new()
	figure.skeleton.add_child(chest)
	chest.bone_name = "Chest"
	for fps in [30, 60]:
		check_keyboard_facing_and_mouse_ignored(fps, false)
		check_keyboard_facing_and_mouse_ignored(fps, true)
	var target: Vector3 = world.walker.global_position + Vector3(3.0, .60, -1.0)
	var click: Vector2 = world.guide_camera.unproject_position(target)
	var before_day_aim: Vector2 = field.aim
	mouse(true, click)
	present()
	check(field.aim.dot(before_day_aim) > .999 and figure.action_bearing().is_zero_approx() and not figure.sword.visible, "Daytime click neither turns the watcher nor draws the sword")
	mouse(false, click)
	key(KEY_J)
	present()
	check(figure.action_bearing().is_zero_approx() and not figure.sword.visible, "The attack key leaves the daytime sword stowed")
	campaign.current.combat.towers[0].install("barricade",1,160.)
	campaign.current.combat.towers[1].install("ballista",1,160.)
	check(campaign.begin_night(), "Night starts at the hearth")
	check_sword_lock(field)
	for fps in [30, 60]:
		check_keyboard_facing_and_mouse_ignored(fps, false)
		check_keyboard_facing_and_mouse_ignored(fps, true)
	# Travel right so the watcher faces Vector2.RIGHT, then click on the opposite side of the screen.
	for i in 45:
		world.walker.previous_heading = world.walker.heading
		world.walker.animate(Vector2.RIGHT * 3.0 * DT, DT)
		present()
	check(figure._clip == &"Strides/WalkForward" and absf(angle_difference(world.walker.heading, PI * .5)) < .02, "Night travel turns the watcher into a forward stride along movement")
	check(absf(figure.layer.torso_yaw) < .001, "Keyboard movement keeps the torso aligned without sideways strafe twist")
	var foe = fight.spawn(0, 0)
	foe.position = field.player + Vector2.RIGHT * 25
	var opposite_click: Vector2 = world.guide_camera.unproject_position(world.walker.global_position + Vector3(-4.0, .60, 0.0))
	mouse(true, opposite_click)
	mouse(false, opposite_click)
	present()
	check(actor.strike_facing.dot(Vector2.RIGHT) > .99, "Left click attacks in the character's facing direction regardless of cursor position")
	for i in 30: world.walker.animate(Vector2.DOWN * 2.0 * DT, DT)
	present()
	check(figure.layer.action == &"LightAttack1" and figure._clip == &"Strides/WalkRight", "Side steps continue under the locked attack pose")
	var held_tip := Vector3.ZERO
	var measured_pause := false
	var hp: float = foe.health
	for i in 15:
		tick()
		if actor.hit_pause > 0.0:
			var tip: Vector3 = figure.sword.to_global(Vector3.UP * .71)
			check(figure.layer.action == &"LightAttack1" and is_equal_approx(figure.layer.sample_time, .50), "Contact holds the authored crossing pose")
			if measured_pause:
				check(tip.distance_to(held_tip) < .002, "Blade tip stays still throughout the hit pause")
			held_tip = tip
			measured_pause = true
	check(measured_pause and foe.health < hp, "First cut reaches a live enemy")
	fight.clear_enemies()
	for expected in [&"LightAttack2", &"LightAttack3"]:
		for i in 40:
			if actor.slash_left <= .12: break
			tick()
		key(KEY_J)
		check(actor.queued_strike == 0, "An early follow-up enters the light attack buffer")
		for i in 12:
			tick()
			if figure.layer.action == expected: break
		check(figure.layer.action == expected, "Buffered combo enters %s" % expected)
	var start: Vector3 = world.walker.global_position
	key(KEY_SHIFT)
	check(actor.dash_travel > 0.0 and actor.strike_clock < 0.0, "Dash cancels the third strike")
	check(world.walker.global_position.is_equal_approx(start), "Testing the dash destination leaves the body at its start")
	tick()
	var partial: float = start.distance_to(world.walker.global_position)
	check(Vector2(sin(figure.rotation.y), cos(figure.rotation.y)).dot(actor.dash_direction) > .999, "The sprint faces its physical path from the first moving frame")
	check(figure.layer.action == &"GuardLit" and partial > .01 and partial < 2.0 and figure.rotation.x == 0., "Short sprint crosses space upright without a dodge pose")
	for i in 36: tick()
	mouse(true)
	for i in 30: tick()
	check(figure.layer.action == &"Charge", "Holding the pointer charges the blade")
	mouse(false)
	tick()
	check(figure.layer.action == &"HeavyAttack", "Releasing a charge selects the heavy clip")
	fight.hurt_player(1.0, field.player - Vector2.RIGHT)
	present()
	check(actor.strike_clock < 0 and figure.layer.action == &"Hurt", "Early damage interrupts the heavy wind-up")
	actor.safety_grace = 0.0
	fight.hurt_player(1000, field.player)
	present()
	key(KEY_J)
	check(field.rescued and figure.layer.action == &"Recover" and actor.strike_clock < 0 and actor.player_move_factor() == 0.0, "Hearth rescue holds control during the rise")
	for i in 46: tick()
	check(actor.player_move_factor() == 1.0 and figure.layer.action == &"GuardLit", "Standing restores movement and the raised lamp")
	key(KEY_F)
	present()
	check(figure.layer.action == &"Guard" and not figure.wick.visible, "Extinguishing the lantern lowers it")
	actor.safety_grace = 0.0
	fight.hurt_player(1000, field.player)
	present()
	check(campaign.failed and figure.layer.action == &"Fall", "Final defeat enters the fall pose")
	key(KEY_ENTER)
	present()
	check(not campaign.failed and figure.layer.action == &"", "Restart clears the fallen pose")
	print("Watcher action checks completed with %d errors" % errors)
	world.queue_free()
	await process_frame
	quit(1 if errors else 0)
