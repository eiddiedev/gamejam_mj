extends SceneTree
## Exercise the playable rig through the campaign input and combat clocks.
var world
var campaign
var figure
var errors := 0
const DT := 1.0 / 60.0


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


func check_pointer_flicks(chest: BoneAttachment3D, fps: int, moving: bool) -> void:
	var dt := 1.0 / fps
	var step := Vector2.DOWN * 3.0 * dt if moving else Vector2.ZERO
	for i in 30:
		world.walker.previous_heading = world.walker.heading
		world.walker.animate(step, dt)
		campaign.present(dt)
	var forward_chest := Vector2.ZERO
	for aim in [Vector2.DOWN, Vector2.UP, Vector2.RIGHT]:
		point_at(aim)
		# No game or locomotion tick occurs between the motion and this image.
		campaign.present(dt)
		check(campaign.current.aim.dot(aim) > .999, "Mouse motion reaches combat aim before the next tick")
		var yaw: float = figure.rotation.y + figure.layer.torso_yaw
		check(Vector2(sin(yaw), cos(yaw)).dot(aim) > .999, "Upper-body bearing follows the pointer on its first %d Hz frame" % fps)
		var axis := chest.global_basis.z
		var facing := Vector2(axis.x, axis.z).normalized()
		if aim == Vector2.DOWN:
			forward_chest = facing
		else:
			var target: Vector2 = forward_chest.rotated(Vector2.DOWN.angle_to(aim))
			check(facing.dot(target) > cos(deg_to_rad(3.0)), "Rendered chest tracks a cursor flick at %d Hz, moving=%s" % [fps, moving])
		if moving and aim == Vector2.RIGHT:
			check(absf(angle_difference(0.0, figure.rotation.y)) < deg_to_rad(20.0), "Side aim leaves the hips aligned for a forward step")
		if campaign.current.night:
			var lit_axis: Vector3 = -campaign.lighting.torch.global_basis.z
			check(Vector2(lit_axis.x, lit_axis.z).normalized().dot(aim) > .999, "The same image lights the indicated direction")


func present() -> void:
	campaign.present(DT)


func tick() -> void:
	campaign.current.step_guard(DT)
	present()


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
	world.walker.place_at(field.manifest.sites[0][1])
	campaign.step(DT)
	key(KEY_E)
	present()
	check(figure.layer.action == &"RepairStart", "Starting work reaches for the tool")
	campaign.step(.3)
	present()
	check(figure.layer.action == &"Repair" and figure._hammer.visible, "Holding work equips the hammer")
	key(KEY_E, false)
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
		check_pointer_flicks(chest, fps, false)
		check_pointer_flicks(chest, fps, true)
	var target: Vector3 = world.walker.global_position + Vector3(3.0, .60, -1.0)
	var click: Vector2 = world.guide_camera.unproject_position(target)
	var expected_aim := Vector2(3.0, -1.0).normalized()
	field.aim = -expected_aim
	mouse(true, click)
	present()
	check(field.aim.dot(expected_aim) > .999 and figure.action_bearing().is_zero_approx() and not figure.sword.visible, "Daytime click turns the watcher with the sword stowed")
	mouse(false, click)
	key(KEY_J)
	present()
	check(figure.action_bearing().is_zero_approx() and not figure.sword.visible, "The attack key leaves the daytime sword stowed")
	campaign.current.combat.towers[0].install("barricade",1,160.)
	campaign.current.combat.towers[1].install("ballista",1,160.)
	check(campaign.begin_night(), "Night starts at the hearth")
	for fps in [30, 60]:
		check_pointer_flicks(chest, fps, false)
		check_pointer_flicks(chest, fps, true)
	field.aim = Vector2.RIGHT
	present()
	# Keep the pointer across the road while travelling forward.
	for i in 30:
		world.walker.previous_heading = world.walker.heading
		world.walker.animate(Vector2.DOWN * 3.0 * DT, DT)
		present()
	check(figure._clip == &"Strides/WalkForward" and absf(angle_difference(world.walker.heading, 0.0)) < .02, "Night travel turns the hips and strides along real movement")
	check(is_equal_approx(figure.layer.torso_yaw, figure.MAX_TORSO_YAW), "The upper body takes most of a sideward aim while the hips keep walking")
	field.aim = Vector2.UP
	present()
	for i in 30: world.walker.animate(Vector2.DOWN * 3.0 * DT, DT)
	check(figure._clip == &"Strides/WalkBack" and absf(angle_difference(world.walker.heading, 0.0)) < .02, "A pointer behind a walking watcher selects a backstep along the same route")
	field.aim = Vector2.RIGHT
	var foe = fight.spawn(0, 0)
	foe.position = field.player + Vector2.RIGHT * 25
	key(KEY_J)
	present()
	for i in 30: world.walker.animate(Vector2.DOWN * 2.0 * DT, DT)
	present()
	check(figure.layer.action == &"LightAttack1" and figure._clip == &"Strides/WalkRight", "Side steps continue under the attack pose")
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
