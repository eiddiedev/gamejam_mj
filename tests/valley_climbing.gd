extends SceneTree
## Exercise production capsule, world probes, animation modifiers, sockets and HUD.
const Walker := preload("res://scripts/valley/ValleyWalker.gd")
const Climb := preload("res://scripts/valley/ValleyClimbing.gd")
const Ring := preload("res://scripts/valley/ValleyStaminaRing.gd")
const DT := 1.0 / 60
const GROUND := 35.0
var walker := Walker.new()
var ring := Ring.new()
var camera := Camera3D.new()
var fixtures := Node3D.new()
var sockets: Dictionary[StringName, BoneAttachment3D] = {}
var failures := 0
var checks := 0
var worst_wall_error := 0.0
var worst_target_error := 0.0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func block(size: Vector3, center: Vector3) -> StaticBody3D:
	var box := BoxShape3D.new()
	box.size = size
	return obstacle(box, center)

func cylinder(radius: float, height: float, center: Vector3) -> StaticBody3D:
	var round_shape := CylinderShape3D.new()
	round_shape.radius = radius
	round_shape.height = height
	return obstacle(round_shape, center)

func obstacle(geometry: Shape3D, center: Vector3) -> StaticBody3D:
	var solid := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = geometry
	solid.add_child(shape)
	solid.position = center
	fixtures.add_child(solid)
	return solid

func run() -> void:
	# Fixed-FPS traversal runs faster than the audio mixer can drain boot sounds.
	root.get_node("RunState").sfx_volume = 0.
	root.add_child(fixtures)
	fixtures.add_child(walker)
	fixtures.add_child(camera)
	fixtures.add_child(ring)
	camera.look_at_from_position(Vector3(3, GROUND+4, 8), Vector3.UP * GROUND)
	walker.input_enabled = false
	walker.set_physics_process(false)
	walker.set_process(false)
	var rig := walker.figure.skeleton
	for tip: StringName in Climb.TIPS:
		var socket := BoneAttachment3D.new()
		rig.add_child(socket)
		socket.bone_name = tip
		sockets[tip] = socket
	block(Vector3(60, 1, 12), Vector3(0, GROUND-.5, 0))
	block(Vector3(6, 4.2, 2), Vector3(0, GROUND+2.1, -1))
	block(Vector3(6, 18, 2), Vector3(10, GROUND+9, -1))
	await wall_travel()
	await inclined_wall()
	check(worst_target_error < .003, "Solved hand and boot sockets reach their raycast targets within 3mm")
	await exhaust_and_recover()
	await jump_and_release()
	await rail_vault()
	await contextual_traversal()
	await steer_out_of_approach()
	await release_assist()
	await curved_wall()
	await oil_jar_contact_mesh()
	await inside_corner()
	await auto_step_low_stone()
	for i in 3:
		var h: float = [.30, .95, 1.80][i]
		var x := -6.0 - i * 4.0
		block(Vector3(3, h, 2), Vector3(x, GROUND+h/2, -1))
		await low_ledge(x, h)
	await prohibited_surfaces()
	await thin_bridge_railing_vault()
	await night_hit()
	print("Climbing: %d checks, %d failures; worst planted hand/foot wall distance %.1f mm; maximum IK target error %.2f mm." % [checks, failures, worst_wall_error*1000, worst_target_error*1000])
	fixtures.free()
	quit(1 if failures else 0)

func tick(axes := Vector2.ZERO, count := 1) -> void:
	for i in count:
		await physics_frame
		walker.travel = axes.rotated(-walker.camera_yaw)
		walker._physics_process(DT)
		walker.present_facing()
		walker.figure.present_pose(DT)
		ring.follow(camera, walker.render_feet(), walker.climbing.stamina, DT, true)

func rail_vault() -> void:
	var rail := block(Vector3(3, 1.32, .44), Vector3(-24, GROUND+.66, 0))
	rail.add_to_group(Climb.VAULTABLE_RAIL)
	for side: float in [-1., 1.]:
		await spawn(-24, .60 * side)
		walker.heading = PI if side > 0 else 0.
		walker.request_climb()
		await tick()
		check(walker.climbing.state == Climb.State.MANTLING, "One climb press starts the fence vault")
		var moving_down := false
		var continuous := true
		var hands_low := true
		var frames := 0
		while walker.climbing.state == Climb.State.MANTLING and frames < 60:
			var previous := walker.position
			await tick()
			frames += 1
			var rise := walker.position.y - previous.y
			continuous = continuous and (not moving_down or rise < .001)
			moving_down = moving_down or rise < -.001
			var rig := walker.figure.skeleton
			var shoulder := rig.get_bone_global_pose(rig.find_bone("Shoulder.L")).origin.y
			for hand in ["Hand.L", "Hand.R"]:
				hands_low = hands_low and rig.get_bone_global_pose(rig.find_bone(hand)).origin.y < shoulder
		await tick(Vector2.ZERO, 5)
		check(hands_low and continuous and moving_down and frames < 40, "Vault follows a single arc with both hands below the shoulders")
		check(walker.is_on_floor() and walker.position.z * side < -.60, "Vault lands on the far side without another input")
	rail.queue_free()

func contextual_traversal() -> void:
	var barrier := block(Vector3(3, .90, .64), Vector3(-24, GROUND + .45, 0))
	await spawn(-24, .64)
	walker.heading = PI * .75
	walker.request_jump_or_climb()
	await tick(Vector2(1, -1).normalized())
	check(walker.climbing.state == Climb.State.MANTLING and walker.figure.layer.clip == Climb.rail_stride,
		"One Space press at an oblique angle vaults an untagged wall")
	await tick(Vector2.ZERO, 50)
	check(walker.is_on_floor() and walker.position.z < -.70, "Untagged vault clears both corners and lands beyond the wall")
	barrier.queue_free()

	await spawn(10, .30)
	walker.request_jump_or_climb()
	await tick()
	check(walker.climbing.state == Climb.State.WALL and not walker.is_on_floor(),
		"One Space press grabs the high wall on the next tick")
	await tick(Vector2.UP, 190)
	walker.request_jump_or_climb()
	await tick()
	walker.request_jump_or_climb()
	await tick(Vector2.ZERO, 21)
	await tick(Vector2.UP, 4)
	check(not walker.is_on_floor() and walker.climbing.state == Climb.State.FREE, "A press during release cooldown cannot reattach later")
	walker.request_jump_or_climb()
	await tick(Vector2.UP)
	check(walker.climbing.state == Climb.State.WALL, "A fresh press after release cooldown regrabs the wall")

	var ledge := block(Vector3(3, 1.96, 2), Vector3(-24, GROUND + .98, -1))
	await spawn(-24, 1.20)
	walker.request_jump_or_climb()
	await tick(Vector2.UP)
	check(walker.climbing.state == Climb.State.FREE and not walker.is_on_floor(), "Space jumps when the ledge is out of reach")
	var caught := false
	for i in 32:
		await tick(Vector2.UP)
		if walker.climbing.state == Climb.State.MANTLING:
			caught = true
			break
	await tick(Vector2.ZERO, 80)
	check(caught and walker.is_on_floor() and absf(walker.position.y - GROUND - 1.96) < .012,
		"Jump automatically mantles onto the ledge without another press")
	ledge.queue_free()

func steer_out_of_approach() -> void:
	await spawn(-20, 4.)
	walker.input_enabled = true
	var goal := walker.global_position + Vector3.FORWARD * 3.
	walker.facility_approach.begin(fixtures, goal)
	await tick(Vector2.ZERO, 14)
	check(walker.travel.is_equal_approx(Vector2.UP), "With no steering input the walker follows the approach")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_S
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await tick()
	check(walker.facility_approach.facility == null and walker.travel.is_equal_approx(Vector2.DOWN),
		"Pressing S cancels the approach and steers backward in the same tick")
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	walker.input_enabled = false

func release_assist() -> void:
	var ledge := block(Vector3(3, 1.2, 2), Vector3(-24, GROUND + .6, -1))
	await spawn(-24, 2.8)
	walker.input_enabled = true
	walker.facility_approach.begin(ledge, ledge.position + Vector3.UP * .6)
	await tick(Vector2.ZERO, 4)
	walker.release_facility_climb()
	await tick()
	check(not walker.is_on_floor() and walker.climbing.takeoff == Climb.Takeoff.GROUND_JUMP, "A short facility tap still jumps on release")
	await tick(Vector2.ZERO, 60)
	walker.facility_approach.begin(ledge, ledge.position + Vector3.UP * .6)
	for i in 150:
		await tick()
		if walker.climbing.state == Climb.State.MANTLING: break
	check(walker.climbing.state == Climb.State.MANTLING, "The hold starts a physical mantle")
	walker.release_facility_climb()
	await tick(Vector2.ZERO, 100)
	check(walker.is_on_floor() and walker.position.y > GROUND + 1.19 and walker.travel.is_zero_approx(), "Releasing Space completes the current mantle and stops steering")
	ledge.queue_free()
	walker.input_enabled = false
	await spawn(-20, 4.)
	walker.input_enabled = true
	var empty := Node3D.new()
	fixtures.add_child(empty)
	walker.facility_approach.begin(empty, walker.global_position + Vector3.UP)
	await tick(Vector2.ZERO, 13)
	check(walker.facility_approach.facility == null and walker.is_on_floor(), "An unreachable facility ends the hold without jumping")
	empty.queue_free()
	walker.input_enabled = false

func curved_wall() -> void:
	var center := Vector3(25, GROUND, 2)
	var shaft := cylinder(.82, 3.10, center + Vector3.UP * 1.55)
	var rim := cylinder(1.08, .30, center + Vector3.UP * 3.20)
	await spawn(center.x, center.z + 1.14)
	walker.request_jump_or_climb()
	await tick()
	var initial_normal := walker.climbing.normal
	await tick(Vector2.RIGHT, 80)
	check(walker.climbing.state == Climb.State.WALL and walker.climbing.normal.dot(initial_normal) < .65,
		"Lateral climbing follows the curved cylinder beyond its original face")
	var rim_mantled := false
	for i in 180:
		await tick(Vector2.UP)
		rim_mantled = rim_mantled or walker.climbing.state == Climb.State.MANTLING
		if rim_mantled and walker.climbing.state == Climb.State.FREE:
			break
	await tick(Vector2.ZERO, 10)
	check(rim_mantled and walker.is_on_floor() and absf(walker.position.y - GROUND - 3.35) < .012,
		"Climbing the curved shaft clears its protruding rim and lands on top")
	shaft.queue_free()
	rim.queue_free()

func oil_jar_contact_mesh() -> void:
	const Contacts = preload("res://assets/maps/valley/giants/RelicContacts.tres")
	var item := Contacts.find_item_by_name("giant_oil_jar.glb")
	var jar_shape: ConcavePolygonShape3D = Contacts.get_item_shapes(item)[0]
	var faces := jar_shape.get_faces()
	var bounds := AABB(faces[0], Vector3.ZERO)
	for point: Vector3 in faces:
		bounds = bounds.expand(point)
	var scale_factor := 2.28 / bounds.size.y
	var center := Vector3(-24, GROUND, 2)
	var jar := obstacle(jar_shape, center - Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * scale_factor)
	jar.scale = Vector3.ONE * scale_factor
	var approach := maxf(bounds.size.x, bounds.size.z) * scale_factor * .5 + .22
	for side: float in [-1.0, 1.0]:
		await spawn(center.x, center.z + side * approach)
		walker.heading = PI if side > 0.0 else 0.0
		walker.request_jump_or_climb()
		await tick()
		var mantled := walker.climbing.state == Climb.State.MANTLING
		check(mantled or walker.climbing.state == Climb.State.WALL, "Space starts a mantle or attaches to the oil jar wall")
		for i in 180:
			await tick(Vector2.UP)
			mantled = mantled or walker.climbing.state == Climb.State.MANTLING
			if mantled and walker.climbing.state == Climb.State.FREE:
				break
		await tick(Vector2.ZERO, 10)
		check(mantled and walker.is_on_floor() and walker.position.y > GROUND + 2.18,
			"Climbing the production oil jar clears its real mesh lip")
	jar.queue_free()

func inside_corner() -> void:
	var front := block(Vector3(4, 5, 1), Vector3(-21, GROUND + 2.5, -.5))
	var side := block(Vector3(1, 5, 4), Vector3(-18.5, GROUND + 2.5, 1))
	await spawn(-20, .32)
	walker.request_jump_or_climb()
	await tick()
	await tick(Vector2.RIGHT, 96)
	check(walker.climbing.state == Climb.State.WALL and walker.position.z > .90 and walker.climbing.normal.x < -.95,
		"Holding right rounds the inside corner and continues along the adjacent wall")
	var height := walker.position.y
	await tick(Vector2.UP, 45)
	check(walker.climbing.state == Climb.State.WALL and walker.position.y > height + .85,
		"Upward climbing remains available after rounding the inside corner")
	await spawn(-22.7, .32)
	walker.request_jump_or_climb()
	await tick(Vector2.UP, 25)
	await tick(Vector2.LEFT, 70)
	check(walker.climbing.state == Climb.State.WALL,
		"Holding sideways at a flat wall edge stops cleanly instead of dropping")
	front.queue_free()
	side.queue_free()

func contact_error(tip: StringName) -> float:
	if not walker.climbing._contacts.has(tip):
		return INF
	var target: Transform3D = walker.climbing._contacts[tip]
	return sockets[tip].global_position.distance_to(target.origin)

func spawn(x: float, z: float) -> void:
	walker.heading = PI
	walker.previous_heading = PI
	walker.camera_yaw = 0.0
	walker.place_at_world(Vector3(x, GROUND+.02, z))
	await tick(Vector2.ZERO, 12)

func wall_travel() -> void:
	await spawn(0, 1.1)
	await tick(Vector2.UP, 32)
	check(walker.climbing.state == Climb.State.FREE and walker.is_on_floor(), "Walking against stone keeps ground locomotion")
	check(not ring.visible, "Full stamina hides the ring")
	walker.request_climb()
	await tick()
	check(walker.climbing.state == Climb.State.WALL, "A ground press grabs the high wall")
	walker.camera_yaw = -.67
	var start := walker.position
	await tick(Vector2.UP, 45)
	check(walker.position.y > start.y + .85, "Up climbs independently of field camera yaw")
	check(ring.visible and ring.modulate.a > .95 and walker.climbing.stamina < .93, "Movement drains stamina and reveals the ring")
	var painted := camera.unproject_position(walker.render_feet() + Vector3.UP * 1.24)
	check(ring.position.x > painted.x and absf(ring.position.y-painted.y) < .1, "Ring follows the projected torso")
	var still := walker.position
	var energy := walker.climbing.stamina
	var pose_time := walker.figure.layer.sample_time
	await tick(Vector2.ZERO, 30)
	check(walker.figure.layer.clip == Climb.CLIMB and is_equal_approx(walker.figure.layer.sample_time, pose_time), "Hanging holds the retargeted climb pose on its motion clock")
	check(still.distance_to(walker.position) < .005 and is_equal_approx(energy, walker.climbing.stamina), "Hanging holds position and stamina")
	var wall_error := 0.0
	for axes: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN]:
		var before := walker.position
		for i in 19:
			await tick(axes)
			for tip: StringName in Climb.TIPS:
				wall_error = maxf(wall_error, absf(sockets[tip].global_position.z))
				worst_target_error = maxf(worst_target_error, contact_error(tip))
		var actual := Vector2(walker.position.x-before.x, before.y-walker.position.y)
		check(actual.dot(axes) > .35 and absf(walker.position.z-.32) < .025, "Tangent motion for %s" % axes)
	worst_wall_error = maxf(worst_wall_error, wall_error)
	check(wall_error < .055, "Rendered four-limb IK strayed %.3f m from stone" % wall_error)
	check(walker.figure.wick.get_parent_node_3d().global_position.distance_to(sockets[&"Hand.L"].global_position) < .11, "Lamp follows the solved left wrist")
	check(walker.figure._grip.global_position.distance_to(sockets[&"Hand.R"].global_position) < .002, "Tool socket follows the solved right wrist")
	var mantled := false
	var hands_relaxed := true
	var shoulder_idx := walker.figure.skeleton.find_bone("Shoulder.L")
	for i in 220:
		await tick(Vector2.UP)
		mantled = mantled or walker.climbing.state == Climb.State.MANTLING
		if walker.climbing.state == Climb.State.MANTLING and walker.climbing._age > walker.climbing._duration * .75:
			var shoulder_y := walker.figure.skeleton.to_global(walker.figure.skeleton.get_bone_global_pose(shoulder_idx).origin).y
			hands_relaxed = hands_relaxed and sockets[&"Hand.L"].global_position.y < shoulder_y and sockets[&"Hand.R"].global_position.y < shoulder_y
		if mantled and walker.climbing.state == Climb.State.FREE:
			break
	for i in 10:
		await tick(Vector2.ZERO)
		var shoulder_y := walker.figure.skeleton.to_global(walker.figure.skeleton.get_bone_global_pose(shoulder_idx).origin).y
		hands_relaxed = hands_relaxed and sockets[&"Hand.L"].global_position.y < shoulder_y and sockets[&"Hand.R"].global_position.y < shoulder_y
	check(mantled and walker.is_on_floor() and absf(walker.position.y-GROUND-4.2)<.012, "Ascending the high wall transitions over its lip onto the tread")
	check(hands_relaxed, "Finishing a mantle lowers both hands below shoulder height")

func inclined_wall() -> void:
	var slope := Basis(Vector3.RIGHT, deg_to_rad(-24))
	var foot := Vector3(20, GROUND, 0)
	var stone := block(Vector3(3, 4, 2), foot + slope * Vector3(0,2,-1))
	stone.basis = slope
	await spawn(20, .28)
	walker.request_climb()
	await tick(Vector2.UP, 60)
	var start := walker.position
	check(walker.climbing.state == Climb.State.WALL and start.y > GROUND+.95 and start.z < -.12, "Inclined rock lifts and carries the capsule inward")
	var wall_plane := Plane(slope.z, foot)
	var error := 0.0
	for i in 30:
		await tick(Vector2.RIGHT)
		for tip: StringName in Climb.TIPS:
			error = maxf(error, absf(wall_plane.distance_to(sockets[tip].global_position)))
			worst_target_error = maxf(worst_target_error, contact_error(tip))
	check(error < .055 and walker.position.x > start.x+.55, "Four contacts on an inclined rock during lateral travel (%.3fm)" % error)
	worst_wall_error = maxf(worst_wall_error, error)
	var crossed := false
	for i in 220:
		await tick(Vector2.UP)
		crossed = crossed or walker.climbing.state == Climb.State.MANTLING
		if crossed and walker.climbing.state == Climb.State.FREE:
			break
	await tick(Vector2.ZERO, 10)
	check(crossed and walker.is_on_floor() and walker.position.y > GROUND+3.3, "Found and cleared the recessed crest of an inclined rock")

func exhaust_and_recover() -> void:
	await spawn(10, .34)
	walker.request_climb()
	await tick()
	var low_visible := false
	var warning_min := 1.0
	var warning_max := 0.0
	for i in 600:
		await tick(Vector2.UP)
		low_visible = low_visible or (walker.climbing.stamina < Ring.LOW and ring.visible)
		if walker.climbing.stamina < Ring.LOW and ring.fill_color.r > ring.fill_color.g:
			warning_min = minf(warning_min, ring.fill_color.g)
			warning_max = maxf(warning_max, ring.fill_color.g)
		if walker.climbing.exhausted:
			break
	check(low_visible and walker.climbing.exhausted and walker.climbing.stamina == 0.0 and walker.climbing.state == Climb.State.FREE, "Climbing exhausts the ring and releases the wall")
	check(warning_max - warning_min > .20, "Low stamina pulses through the warning colours")
	var y := walker.position.y
	walker.request_climb()
	await tick(Vector2.UP, 9)
	check(walker.position.y < y-.10 and walker.climbing.state == Climb.State.FREE and walker.climbing.stamina == 0.0, "No midair refill or regrab after exhaustion")
	for i in 160:
		await tick()
		if walker.is_on_floor():
			break
	check(walker.climbing.exhausted and walker.climbing.stamina < .1, "Landing starts recovery with the exhaustion lock held")
	walker.request_climb()
	await tick()
	check(walker.climbing.state == Climb.State.FREE, "Recovery lock also rejects an immediate grounded regrab")
	await tick(Vector2.ZERO, 160)
	check(not walker.climbing.exhausted and walker.climbing.stamina == 1.0 and not ring.visible, "Ground recovery fills the ring and fades it out")
	walker.request_climb()
	await tick()
	check(walker.climbing.state == Climb.State.WALL, "Recovered walker can grab again")
	await tick(Vector2.UP, 25)
	await tick(Vector2.DOWN, 32)
	check(walker.climbing.state == Climb.State.FREE and walker.is_on_floor(), "Climbing back down releases onto solid ground")

func jump_and_release() -> void:
	await spawn(10, 1.15)
	walker.request_jump_or_climb()
	await tick(Vector2.UP, 2)
	check(not walker.is_on_floor() and walker.climbing.state == Climb.State.FREE, "Ordinary jump starts outside grab range")
	await tick(Vector2.UP, 25)
	check(walker.climbing.state == Climb.State.WALL, "Jumping into a wall catches it without a second press")
	var energy := walker.climbing.stamina
	var at := walker.position
	walker.request_jump_or_climb()
	await tick()
	await tick(Vector2.ZERO, 6)
	check(walker.climbing.state == Climb.State.FREE and walker.position.y < at.y-.06 and is_equal_approx(energy, walker.climbing.stamina), "Stationary release falls without paying for a kick")
	await spawn(10, .35)
	walker.request_jump_or_climb()
	await tick(Vector2.UP, 34)
	at = walker.position
	energy = walker.climbing.stamina
	walker.request_jump_or_climb()
	await tick(Vector2.UP)
	await tick(Vector2.ZERO, 6)
	check(walker.position.z > at.z+.23 and walker.position.y > at.y+.20 and is_equal_approx(energy-walker.climbing.stamina, Climb.KICK_COST), "Directional release kicks away with a discrete stamina cost")
	check(walker.request_plunge() and walker.velocity.y < 0., "A wall kick can transition into a plunge")

func auto_step_low_stone() -> void:
	var x := -24.0
	var stones: Array[StaticBody3D] = [
		block(Vector3(3, .74, 2.0), Vector3(x, GROUND + .37, -1.0)),
		block(Vector3(3, 1.44, 2.0), Vector3(x, GROUND + .72, -3.0)),
		block(Vector3(3, 2.14, 2.0), Vector3(x, GROUND + 1.07, -5.0)),
	]
	await spawn(x, .90)
	walker.heading = PI
	var energy := walker.climbing.stamina
	var stepped := false
	var used_hands := false
	for i in 160:
		await tick(Vector2.UP)
		if walker.climbing.state == Climb.State.MANTLING:
			stepped = stepped or walker.figure.layer.clip == Climb.rail_stride
			used_hands = used_hands or walker.figure.layer.clip == Climb.mantle_pose
		if walker.position.z < -4.7 and walker.is_on_floor():
			break
	await tick(Vector2.ZERO, 10)
	check(stepped and not used_hands and walker.is_on_floor() and absf(walker.position.y - GROUND - 2.14) < .02,
		"Walking straight up three 0.74m/0.70m stone tiers steps up automatically without Space or hands-on-lip climb")
	check(is_equal_approx(walker.climbing.stamina, energy), "Automatic low step-ups spend no climbing stamina")
	for stone in stones:
		stone.queue_free()

	var rail := block(Vector3(3, .70, .44), Vector3(x, GROUND + .35, -1.0))
	rail.add_to_group(Climb.VAULTABLE_RAIL)
	await spawn(x, .40)
	walker.heading = PI
	await tick(Vector2.UP, 25)
	check(walker.climbing.state == Climb.State.FREE and walker.position.y < GROUND + .20,
		"Walking into a vaultable fence does not auto-step onto it")
	rail.queue_free()

	var crate := block(Vector3(3, 1.12, 2.0), Vector3(x, GROUND + .56, -1.0))
	await spawn(x, .90)
	walker.heading = PI
	await tick(Vector2.UP, 25)
	check(walker.climbing.state == Climb.State.FREE and walker.position.y < GROUND + .20,
		"Walking into a taller 1.12m obstacle still requires Space")
	crate.queue_free()

	var foot := block(Vector3(2.4, .60, 1.0), Vector3(x, GROUND + .30, -.8))
	var overhang := block(Vector3(2.4, 2.0, 2.0), Vector3(x, GROUND + 2.25, -1.2))
	await spawn(x, .60)
	walker.heading = PI
	await tick(Vector2.UP, 25)
	check(walker.climbing.state == Climb.State.FREE and walker.position.y < GROUND + .20,
		"Walking into a low base beneath an overhang does not trigger auto-step")
	foot.queue_free()
	overhang.queue_free()

func low_ledge(x: float, height: float) -> void:
	await spawn(x, .34)
	walker.request_climb()
	var start := walker.position
	await tick()
	var is_step := height <= Climb.MAX_STEP_UP
	check(walker.climbing.state == Climb.State.MANTLING and walker.position.distance_to(start) < .005, "Active %.2fm ledge starts without teleporting" % height)
	var peak_step := 0.0
	var hand_error := INF
	var clip_ok := true
	for i in 80:
		var before := walker.position
		await tick()
		peak_step = maxf(peak_step, walker.position.distance_to(before))
		if walker.climbing.state != Climb.State.MANTLING:
			break
		if is_step:
			clip_ok = clip_ok and walker.figure.layer.clip == Climb.rail_stride
		var l := sockets[&"Hand.L"].global_position
		var r := sockets[&"Hand.R"].global_position
		hand_error = minf(hand_error, maxf(l.distance_to(Vector3(x-.22, GROUND+height, -.045)), r.distance_to(Vector3(x+.22, GROUND+height, -.045))))
	await tick(Vector2.ZERO, 10)
	check(walker.is_on_floor() and absf(walker.position.y-GROUND-height) < .012 and walker.position.z < -.20 and peak_step < .13, "Capsule smoothly lands on %.2fm tread (peak tick %.3f)" % [height,peak_step])
	if is_step:
		check(clip_ok, "Low %.2fm ledge uses lightweight stride instead of hands-on-lip climb" % height)
	else:
		check(hand_error < .075, "Both wrists support the %.2fm lip (error %.3fm)" % [height,hand_error])

func prohibited_surfaces() -> void:
	var bank := block(Vector3(3, 2.5, 2), Vector3(20, GROUND + 1.25, -1))
	bank.name = "RiverValleyGround"
	await spawn(20, .38)
	walker.heading = PI
	walker.request_jump_or_climb()
	await tick(Vector2.UP, 5)
	check(walker.climbing.state == Climb.State.FREE, "A jump into the steep river terrain cannot start a wall climb")
	var edge := Climb.MAP_LIMIT.x
	block(Vector3(5, 1, 5), Vector3(edge - 2.4, GROUND-.5, 0))
	block(Vector3(1, 4, 4), Vector3(edge + .36, GROUND+2, 0))
	await spawn(edge - .51, 0)
	walker.heading = PI/2
	walker.request_climb()
	await tick(Vector2.RIGHT, 20)
	check(walker.climbing.state == Climb.State.FREE and walker.position.x < edge, "Cannot attach to or cross the map perimeter")
	var wet := Walker.Layout.pixels_to_world(Vector2(1262, 655))
	var surface := Walker.Water.surface_at(wet)
	check(is_finite(surface), "Deep-water test samples a real channel")
	if is_finite(surface):
		var feet := Vector3(wet.x, surface - 1.2, wet.y)
		block(Vector3(2, 5, 1), feet + Vector3(0, 1.5, -.86))
		walker.place_at_world(feet)
		await physics_frame
		check(not walker.climbing.try_grab(Vector3.FORWARD), "Submerged feet cannot grab a channel wall")
		walker.place_at_world(feet + Vector3.UP * 1.8)
		check(not walker.climbing.try_grab(Vector3.FORWARD), "An airborne approach over an unsupported deep channel also rejects the wall")

func _thin_quad_shape(half_width: float, height: float) -> ConcavePolygonShape3D:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	var a := Vector3(-half_width, 0.0, 0.0)
	var b := Vector3(half_width, 0.0, 0.0)
	var c := Vector3(half_width, height, 0.0)
	var d := Vector3(-half_width, height, 0.0)
	shape.set_faces(PackedVector3Array([a, c, b, a, d, c]))
	return shape

func thin_bridge_railing_vault() -> void:
	var x := -38.0
	var lower := block(Vector3(8, 1, 8), Vector3(x, GROUND - .5, 0))
	var deck := block(Vector3(6, .2, 3), Vector3(x, GROUND + 2.3, 1.5))
	var rail := obstacle(_thin_quad_shape(3.0, .81), Vector3(x, GROUND + 2.4, .12))
	walker.place_at_world(Vector3(x, GROUND + 2.45, .65))
	for i in 10:
		await tick()
	walker.heading = PI
	walker.request_jump_or_climb()
	await tick(Vector2.UP)
	check(walker.climbing.state == Climb.State.MANTLING and walker.figure.layer.clip == Climb.rail_stride,
		"Space at a zero-thickness 0.81m bridge railing starts a vault instead of wall-climbing")
	var ever_wall := false
	for i in 120:
		await tick()
		ever_wall = ever_wall or walker.climbing.state == Climb.State.WALL
		if walker.climbing.state == Climb.State.FREE and walker.is_on_floor():
			break
	await tick(Vector2.ZERO, 8)
	check(not ever_wall and walker.is_on_floor() and walker.position.z < -.15 and absf(walker.position.y - GROUND) < .05,
		"Vaulting a zero-thickness bridge railing clears the deck drop and lands below")
	lower.queue_free()
	deck.queue_free()
	rail.queue_free()

	var orphan_deck := block(Vector3(6, .2, 3), Vector3(x - 10.0, GROUND + 2.3, 1.5))
	var orphan_rail := obstacle(_thin_quad_shape(3.0, .81), Vector3(x - 10.0, GROUND + 2.4, .12))
	walker.place_at_world(Vector3(x - 10.0, GROUND + 2.45, .65))
	for i in 10:
		await tick()
	walker.heading = PI
	walker.request_jump_or_climb()
	for i in 15:
		await tick(Vector2.UP)
		check(walker.climbing.state != Climb.State.WALL, "Waist-high zero-thickness rail without a landing never traps the walker in WALL climb")
	orphan_deck.queue_free()
	orphan_rail.queue_free()

func night_hit() -> void:
	var stage = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(stage)
	var field = stage.campaign.current
	var actor: Walker = stage.walker
	actor.set_physics_process(false)
	actor.input_enabled = false
	stage.set_physics_process(false)
	field.begin_guard(1)
	var base := actor.global_position
	block(Vector3(5, 1, 3), base + Vector3(0, 2.5, 0))
	block(Vector3(4, 6, 1), base + Vector3(0, 6, -.86))
	actor.place_at_world(base + Vector3.UP * 3.02)
	actor.heading = PI
	for i in 12:
		await physics_frame
		actor._physics_process(DT)
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_C
	stage._unhandled_input(key)
	actor._physics_process(DT)
	check(actor.climbing.state == Climb.State.FREE and actor.jump_buffer == 0, "C no longer triggers traversal")
	key.physical_keycode = KEY_SPACE
	stage._unhandled_input(key)
	actor._physics_process(DT)
	check(actor.climbing.state == Climb.State.WALL, "Space grabs a wall during the night watch")
	actor.travel = Vector2.UP
	for i in 30:
		await physics_frame
		actor._physics_process(DT)
	key.physical_keycode = KEY_J
	stage._unhandled_input(key)
	key.pressed = false
	stage._unhandled_input(key)
	check(field.combat.strike_clock >= 0 and actor.jump_buffer == 0, "Night attack swings the sword while climbing")
	actor.travel = Vector2.ZERO
	for i in 10:
		await physics_frame
		actor._physics_process(DT)
	check(not actor.climbing._contacts.has(&"Hand.R") and actor.climbing._contacts.has(&"Hand.L"), "A wall strike frees the sword wrist and retains the opposite grip")
	var at := actor.global_position
	field.combat.player_sys.safety_grace = 0.0
	check(field.combat.player_sys.hurt_player(2.0, field.player + Vector2.UP), "Night combat resolves an actual hit")
	check(actor.climbing.state == Climb.State.FREE and actor.velocity.y < 0, "Hit interrupts climbing synchronously")
	actor.travel = Vector2.ZERO
	for i in 7:
		await physics_frame
		actor._physics_process(DT)
	check(actor.global_position.y < at.y-.1, "Injured watcher falls under gravity")
	await cross_keep_river(actor)
	await walk_obsidian_bank(actor)
	stage.free()

func cross_keep_river(actor: Walker) -> void:
	actor.place_at(Vector2(1136, 497))
	var destination := actor.Layout.pixels_to_world(Vector2(1136, 549))
	var crossed_channel := false
	for i in 570:
		await physics_frame
		var xz := Vector2(actor.position.x, actor.position.z)
		if xz.distance_to(destination) < .4: break
		actor.travel = xz.direction_to(destination)
		actor._physics_process(DT)
		if actor.Water.surface_at(xz) - actor.Relief.height_at(xz) > actor.Water.WADE_LIMIT:
			crossed_channel = crossed_channel or (actor.is_on_floor() and actor.wading_depth > .25)
	check(crossed_channel, "The player keeps their footing in the deep water at the keep")
	check(Vector2(actor.position.x, actor.position.z).distance_to(destination) < .4 and actor.wading_depth < .03, "Holding movement crosses the river and reaches the opposite bank")

func walk_obsidian_bank(actor: Walker) -> void:
	# Three approaches from the shallows to the snow shelf east of the beacon.
	for column: float in [1068., 1080., 1095.]:
		actor.place_at(Vector2(column, 254))
		var crest := Walker.Layout.pixels_to_world(Vector2(column, 198))
		var pause_line := Walker.Layout.pixels_to_world(Vector2(column, 218)).y
		var paused := false
		var stayed_free := true
		var steepest := 0.
		for i in 650:
			await physics_frame
			if actor.position.z <= crest.y: break
			actor.travel = Vector2.UP
			actor._physics_process(DT)
			stayed_free = stayed_free and actor.climbing.state == Climb.State.FREE
			if actor.is_on_floor():
				steepest = maxf(steepest, actor.get_floor_angle())
			if not paused and actor.position.z <= pause_line:
				paused = true
				actor.travel = Vector2.ZERO
				for j in 20:
					await physics_frame
					actor._physics_process(DT)
				var resting := actor.position
				for j in 30:
					await physics_frame
					actor._physics_process(DT)
				check(actor.is_on_floor() and actor.position.distance_to(resting) < .04, "Releasing movement holds the watcher on the snow bank")
		check(stayed_free and paused and actor.position.z <= crest.y and steepest > deg_to_rad(58.), "Walk from the water up the steep northern bank at atlas x=%d without jumping or grabbing" % int(column))
