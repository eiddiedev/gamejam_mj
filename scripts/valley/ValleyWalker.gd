extends CharacterBody3D

const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const Water = preload("res://scripts/valley/ValleyWater.gd")
const Figure = preload("res://scripts/valley/SurveyWatcher.gd")
const RENDER_LAYER := 1 << 12
const MAX_STEP_HEIGHT := .38
const STEP_CLEARANCE := .014
const JUMP_VELOCITY := 5.2
const JUMP_GRAVITY := 24.0
const FALL_GRAVITY := 28.0
const Climbing := preload("res://scripts/valley/ValleyClimbing.gd")
var climbing := Climbing.new()
var figure := Figure.new()
var camera_yaw := 0.0
var travel := Vector2.ZERO
var water: Water
var wading_depth := 0.0
var input_enabled := true
var reading_atlas := false
var speed_multiplier := 1.0
var allow_sprint := true
var safe_position := Vector3.ZERO
var previous_feet := Vector3.ZERO
var combat_motion := Vector3.ZERO
var previous_heading := PI
var heading := PI
var taking_step := false
var visual_step_offset := 0.0
var previous_step_offset := 0.0
var step_hit := KinematicCollision3D.new()
signal plunge_landed(world_pos: Vector3)

const CLIMB_HOLD_SECONDS := 0.20
var coyote_left := 0.0
var jump_buffer := 0.0
var climb_requested := false
var vault_requested := false
var space_holding := false
var space_hold_time := 0.0
var plunge_active := false

func request_jump_or_climb() -> void:
	if reading_atlas:
		return
	if climbing.state == Climbing.State.WALL:
		climb_requested = true
		space_holding = false
		space_hold_time = 0.0
		return
	if not input_enabled:
		climb_requested = true
		request_jump()
		return
	# Short tap: vault over fences/low ledges first, else jump; holding Space latches onto tall walls.
	vault_requested = true
	space_holding = true
	space_hold_time = 0.0
	request_jump()

func request_jump() -> bool:
	if reading_atlas or climbing.state != Climbing.State.FREE:
		return false
	jump_buffer = 0.16
	return true

func request_plunge() -> bool:
	if reading_atlas or climbing.state != Climbing.State.FREE or is_on_floor() or not climbing.jump_in_flight or plunge_active:
		return false
	plunge_active = true
	velocity.y = minf(velocity.y, -15.5)
	figure.trigger_relic_swing(&"sword", 0.50)
	return true

func request_climb() -> void:
	if not reading_atlas:
		climb_requested = true

func _ready() -> void:
	name = "Watcher"
	collision_mask |= Water.WADING_FLOOR_LAYER
	floor_snap_length = .43
	floor_max_angle = deg_to_rad(45)
	floor_constant_speed = true
	var capsule := CapsuleShape3D.new()
	capsule.radius = .29
	capsule.height = 1.73
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = .865
	add_child(shape)
	figure.top_level = true
	figure.name = "TravellingWatcher"
	add_child(figure)
	for piece: VisualInstance3D in figure.find_children("*","VisualInstance3D",true,false):
		piece.layers = RENDER_LAYER
	figure.rotation.y = PI
	climbing.figure = figure
	add_child(climbing)

func place_at(pixel: Vector2) -> void:
	var at := Layout.pixels_to_world(pixel)
	var floor_y := maxf(Relief.height_at(at), Water.surface_at(at) - Water.WADING_DEPTH)
	place_at_world(Vector3(at.x, floor_y + .11, at.y))

func place_at_world(feet: Vector3) -> void:
	climbing.reset()
	climb_requested = false
	vault_requested = false
	space_holding = false
	space_hold_time = 0.0
	plunge_active = false
	coyote_left = 0.0
	jump_buffer = 0.0
	combat_motion = Vector3.ZERO
	taking_step = false
	global_position = feet
	velocity = Vector3.ZERO
	wading_depth = 0.0
	if water:
		water.reset_contact()
	safe_position = global_position
	previous_feet = global_position
	visual_step_offset = 0.0
	previous_step_offset = 0.0
	figure.global_position = global_position
	figure.reset_motion()
	reset_physics_interpolation()

func _physics_process(delta: float) -> void:
	if reading_atlas:
		travel = Vector2.ZERO
	elif input_enabled:
		var right := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		var down := float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
		travel = Vector2(right, down).limit_length(1).rotated(-camera_yaw)
	previous_feet = global_position - combat_motion
	previous_heading = heading
	previous_step_offset = visual_step_offset
	visual_step_offset = move_toward(visual_step_offset, 0.0, delta * 3.1)
	combat_motion = Vector3.ZERO
	var climb_now := climb_requested and not reading_atlas
	var vault_now := vault_requested and not reading_atlas
	climb_requested = false
	vault_requested = false
	if space_holding:
		if reading_atlas or not input_enabled or not Input.is_physical_key_pressed(KEY_SPACE):
			space_holding = false
			space_hold_time = 0.0
		else:
			space_hold_time += delta
			if space_hold_time >= CLIMB_HOLD_SECONDS and climbing.state == Climbing.State.FREE:
				climb_now = true
	if climbing.state != Climbing.State.FREE:
		taking_step = false
		var axes := travel.rotated(camera_yaw).limit_length(1.0)
		if climb_now and climbing.state == Climbing.State.WALL:
			climbing.release(not axes.is_zero_approx())
		else:
			climbing.advance(axes, delta)
		jump_buffer = 0.0
		coyote_left = 0.0
		heading = atan2(-climbing.normal.x, -climbing.normal.z)
		return
	var speed := 6.7 if allow_sprint and Input.is_key_pressed(KEY_SHIFT) else 4.25
	var wish := travel * speed * speed_multiplier * Water.speed_scale(wading_depth)
	var at := Vector2(position.x,position.z)
	var limit := Climbing.MAP_LIMIT
	var next := (at+wish*delta).clamp(-limit,limit)
	wish = (next-at)/delta
	# Brake along the current travel line. Independent X/Z acceleration on
	# this rotated camera would briefly turn a left-to-right reversal backward.
	var planar := Vector2(velocity.x, velocity.z).move_toward(wish, delta * 23.0)
	velocity.x = planar.x
	velocity.z = planar.y
	var drift := Vector2(velocity.x, velocity.z) * delta
	if drift.length_squared() > .000001 and not can_wade_to(at + drift):
		# Keep the component that follows the bank when walking diagonally into it.
		var along_x := Vector2(drift.x, 0)
		var along_z := Vector2(0, drift.y)
		if absf(drift.x) > absf(drift.y) and can_wade_to(at + along_x):
			velocity.z = 0.0
		elif absf(drift.y) > .0001 and can_wade_to(at + along_z):
			velocity.x = 0.0
		elif can_wade_to(at + along_x):
			velocity.z = 0.0
		else:
			velocity.x = 0.0
			velocity.z = 0.0
	var was_grounded := is_on_floor()
	if was_grounded:
		coyote_left = 0.14
	else:
		coyote_left = maxf(0.0, coyote_left - delta)
	if vault_now and climbing.try_vault(Vector3(sin(heading), 0, cos(heading))):
		jump_buffer = 0.0
		coyote_left = 0.0
		taking_step = false
		space_holding = false
		space_hold_time = 0.0
		heading = atan2(-climbing.normal.x, -climbing.normal.z)
		return
	if climb_now and climbing.try_grab(Vector3(sin(heading), 0, cos(heading))):
		jump_buffer = 0.0
		coyote_left = 0.0
		taking_step = false
		space_holding = false
		space_hold_time = 0.0
		heading = atan2(-climbing.normal.x, -climbing.normal.z)
		return
	if jump_buffer > 0.0:
		jump_buffer = maxf(0.0, jump_buffer - delta)
		if coyote_left > 0.0:
			velocity.y = JUMP_VELOCITY
			floor_snap_length = 0.0
			climbing.jump_in_flight = true
			coyote_left = 0.0
			jump_buffer = 0.0
	if not is_on_floor():
		var gravity := JUMP_GRAVITY if velocity.y > 0.0 else FALL_GRAVITY
		velocity.y = maxf(-26.0, velocity.y - gravity * delta)
		if velocity.y <= 0.0:
			floor_snap_length = .43
	elif velocity.y <= 0.0:
		floor_snap_length = .43
		velocity.y = -.35
	var before := previous_feet
	var from := global_transform
	var grounded := is_on_floor()
	var horizontal := Vector3(velocity.x,0.0,velocity.z)*delta
	move_and_slide()
	if grounded and is_on_wall() and horizontal.length_squared() > .000001:
		var progress := (global_position-from.origin).dot(horizontal)
		if progress < horizontal.length_squared()*.97 and try_step_up(from,horizontal):
			visual_step_offset = maxf(-MAX_STEP_HEIGHT,visual_step_offset-(global_position.y-from.origin.y))
	elif climbing.jump_in_flight and is_on_wall() and not is_on_floor() and not reading_atlas:
		var inward := -get_wall_normal()
		inward.y = 0.0
		if horizontal.dot(inward) > .00001 and climbing.try_grab(inward.normalized()):
			heading = atan2(-climbing.normal.x, -climbing.normal.z)
			taking_step = false
			jump_buffer = 0.0
			return
	elif grounded and is_on_floor() and from.origin.y-global_position.y > .09:
		visual_step_offset = minf(MAX_STEP_HEIGHT,visual_step_offset+from.origin.y-global_position.y)
	wading_depth = Water.depth_at(global_position)
	if wading_depth > Water.WADE_LIMIT or position.y < -14:
		position = safe_position
		wading_depth = Water.depth_at(global_position)
		velocity = Vector3.ZERO
	elif is_on_floor():
		safe_position = position
	if plunge_active and is_on_floor():
		plunge_active = false
		plunge_landed.emit(global_position)
	climbing.free_tick(delta, is_on_floor())
	var step := Vector2(position.x-before.x,position.z-before.z)
	if step.length() < 1.0:
		if is_on_floor():
			animate(step,delta)
		else:
			taking_step = false
		figure.pose.probe_ground(self, _pelvis_yaw(heading))
		if water:
			water.update_contact(global_position, step, delta)

# Sample the tread just past the face the capsule actually touched. A single
# point only proposes the height; the entire capsule must still fit on the
# way up and across, including under overhanging lintels.
func try_step_up(from: Transform3D, horizontal: Vector3) -> bool:
	var wall_point := Vector3.ZERO
	var opposition := .0
	var forward := horizontal.normalized()
	var min_floor_normal := cos(floor_max_angle)
	for i in get_slide_collision_count():
		var slide := get_slide_collision(i)
		for j in slide.get_collision_count():
			var normal := slide.get_normal(j)
			if normal.y >= min_floor_normal:
				continue
			var inward := Vector3(-normal.x,0.0,-normal.z).normalized()
			var alignment := inward.dot(forward)
			if alignment > opposition:
				opposition = alignment
				wall_point = slide.get_position(j)+inward*.055
	if opposition < .05:
		return false
	wall_point.y = from.origin.y
	var probe := PhysicsRayQueryParameters3D.create(wall_point+Vector3.UP*(MAX_STEP_HEIGHT+.003),
			wall_point+Vector3.UP*.018,collision_mask,[get_rid()])
	var tread := get_world_3d().direct_space_state.intersect_ray(probe)
	if tread.is_empty() or tread.normal.y < min_floor_normal:
		return false
	var height: float = tread.position.y-from.origin.y
	if height < .025 or height > MAX_STEP_HEIGHT+.002:
		return false
	var lift := height+STEP_CLEARANCE
	if test_move(from,Vector3.UP*lift,step_hit):
		lift = step_hit.get_travel().y
		if lift < height+safe_margin:
			return false
	var raised := from.translated(Vector3.UP*lift)
	if test_move(raised,horizontal):
		return false
	var landing := raised.translated(horizontal)
	if test_move(landing,Vector3.DOWN*(lift+STEP_CLEARANCE),step_hit) and step_hit.get_normal().y >= min_floor_normal:
		landing.origin += step_hit.get_travel()
	global_transform = landing
	return true

func can_wade_to(point: Vector2) -> bool:
	var surface := Water.surface_at(point)
	return surface == -INF or Water.has_foothold(self, point, global_position.y + MAX_STEP_HEIGHT + .04, surface)

func animate(step: Vector2, delta: float) -> void:
	taking_step = step.length_squared() > .000001
	if taking_step:
		heading = lerp_angle(heading, atan2(step.x, step.y), 1.0 - exp(-20.0 * delta))
	elif _free_aim():
		heading = atan2(figure.look_direction.x, figure.look_direction.y)
	var local_step := step.rotated(_pelvis_yaw(heading))
	figure.animate_walk(step.length(), delta, wading_depth, local_step, travel.is_zero_approx(), _pelvis_yaw(heading))

var free_aim_enabled := false

func _free_aim() -> bool:
	return free_aim_enabled and input_enabled and not reading_atlas and not figure.reading_map and figure.work_time < 0.0 and figure.pickup_left <= 0.0 and not figure.look_direction.is_zero_approx()

func _pelvis_yaw(travel_yaw: float) -> float:
	if climbing.state != Climbing.State.FREE:
		return travel_yaw
	var focus := figure.action_bearing()
	if not focus.is_zero_approx():
		return atan2(focus.x, focus.y)
	if _free_aim():
		var aim_yaw := atan2(figure.look_direction.x, figure.look_direction.y)
		return aim_yaw - figure.walking_twist(travel_yaw) if taking_step else aim_yaw
	return travel_yaw

func face_point(point: Vector3) -> void:
	var offset := point - global_position
	if Vector2(offset.x, offset.z).length_squared() > .01:
		heading = atan2(offset.x, offset.z)


func ground_combat_motion(motion: Vector3) -> Vector3:
	if is_on_floor():
		var up := get_floor_normal()
		if up.y >= cos(floor_max_angle):
			motion.y = -(up.x * motion.x + up.z * motion.z) / up.y
	return motion

func apply_combat_motion(motion: Vector3) -> Vector3:
	if climbing.state != Climbing.State.FREE:
		return global_position
	var wanted := global_position + motion
	if can_wade_to(Vector2(wanted.x,wanted.z)):
		var start := global_position
		move_and_collide(ground_combat_motion(motion))
		combat_motion += global_position - start
	return global_position

# Render the travel figure and the following camera from the same two physics
# samples. The collider itself stays on the fixed physics tick.
func render_feet() -> Vector3:
	var fraction := Engine.get_physics_interpolation_fraction()
	return previous_feet.lerp(global_position,fraction) + Vector3.UP*lerpf(previous_step_offset,visual_step_offset,fraction)

func _process(_delta: float) -> void:
	present_facing()

func present_facing() -> void:
	figure.global_position = render_feet() + climbing.wall_visual_offset
	figure.rotation.x = climbing.wall_pitch
	# Only travel interpolates between physics samples. Aim belongs to the
	# current image, including a mouse turn after the most recent physics tick.
	var travel_yaw := lerp_angle(previous_heading, heading, Engine.get_physics_interpolation_fraction())
	figure.rotation.y = _pelvis_yaw(travel_yaw)
	figure.layer.torso_yaw = 0.0
	if taking_step and _free_aim() and figure.action_bearing().is_zero_approx():
		figure.layer.torso_yaw = angle_difference(figure.rotation.y, atan2(figure.look_direction.x, figure.look_direction.y))
