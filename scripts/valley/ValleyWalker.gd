extends CharacterBody3D

const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const Water = preload("res://scripts/valley/ValleyWater.gd")
const Figure = preload("res://scripts/valley/SurveyWatcher.gd")
const STRUCTURE_FLOOR_ANGLE := PI / 4.
const RENDER_LAYER := 1 << 12
const MAX_STEP_HEIGHT := .38
const STEP_CLEARANCE := .014
const JUMP_VELOCITY := 5.2
const JUMP_GRAVITY := 24.0
const FALL_GRAVITY := 28.0
const Climbing := preload("res://scripts/valley/ValleyClimbing.gd")
var climbing := Climbing.new()
var capsule := CapsuleShape3D.new()
var figure := Figure.new()
var footsteps := preload("res://scripts/valley/ValleyFootsteps.gd").new()
var camera_yaw := 0.0
var travel := Vector2.ZERO
var water: Water
var wading_depth := 0.0
var swimming := false
var _was_swimming := false
var _swim_audio_timer := 0.0
var stag_stand := Vector2.INF
var scripted_stand := Vector2.INF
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
signal jump_landed(world_pos: Vector3)

var coyote_left := 0.0
var jump_buffer := 0.0
var facility_approach := preload("res://scripts/valley/ValleyFacilityApproach.gd").new()
var climb_requested := false
var air_grab_buffer := 0.0
var _ledge_on_approach := false
var plunge_active := false
var ground_jump_active := false

func request_jump_or_climb() -> void:
	if reading_atlas or plunge_active or climbing.state == Climbing.State.MANTLING:
		return
	if climbing.state == Climbing.State.FREE and not is_on_floor() and climbing.release_on_cooldown():
		return
	request_climb()
	if request_jump():
		_ledge_on_approach = true
		if not is_on_floor():
			air_grab_buffer = .16

func release_facility_climb() -> bool:
	if not is_instance_valid(facility_approach.facility): return false
	var tapped := facility_approach.held < facility_approach.HOLD
	facility_approach.clear()
	if tapped and not reading_atlas:
		request_jump_or_climb()
	return true

func request_jump() -> bool:
	if reading_atlas or climbing.state != Climbing.State.FREE:
		return false
	jump_buffer = .16
	_ledge_on_approach = false
	return true

func request_plunge() -> bool:
	if reading_atlas or climbing.state != Climbing.State.FREE or is_on_floor() or climbing.takeoff == Climbing.Takeoff.NONE or plunge_active:
		return false
	plunge_active = true
	ground_jump_active = false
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
	floor_max_angle = STRUCTURE_FLOOR_ANGLE
	floor_constant_speed = true
	capsule.radius = .29
	capsule.height = 1.73
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = capsule.height * .5
	add_child(shape)
	figure.top_level = true
	figure.name = "TravellingWatcher"
	add_child(figure)
	add_child(footsteps)
	figure.boot_planted.connect(_on_boot_planted)
	for piece: VisualInstance3D in figure.find_children("*","VisualInstance3D",true,false):
		piece.layers = RENDER_LAYER
	figure.rotation.y = PI
	climbing.figure = figure
	add_child(climbing)

func _on_boot_planted(speed: float) -> void:
	if is_on_floor() and taking_step and not swimming and not reading_atlas and climbing.state == Climbing.State.FREE:
		footsteps.play_contact(self, wading_depth, speed)

func place_at(pixel: Vector2) -> void:
	var at := Layout.pixels_to_world(pixel)
	var floor_y := maxf(Relief.height_at(at), Water.surface_at(at) - Water.WADING_DEPTH)
	place_at_world(Vector3(at.x, floor_y + .11, at.y))

func place_at_world(feet: Vector3) -> void:
	if stag_stand.is_finite(): end_stag_touch()
	end_scripted_approach()
	climbing.reset()
	facility_approach.clear()
	climb_requested = false
	air_grab_buffer = 0.0
	_ledge_on_approach = false
	plunge_active = false
	ground_jump_active = false
	coyote_left = 0.0
	jump_buffer = 0.0
	combat_motion = Vector3.ZERO
	taking_step = false
	global_position = feet
	velocity = Vector3.ZERO
	wading_depth = 0.0
	swimming = false
	_was_swimming = false
	_swim_audio_timer = 0.0
	figure.set_swimming(false, 0.0, false)
	if water:
		water.reset_contact()
	safe_position = global_position
	previous_feet = global_position
	visual_step_offset = 0.0
	previous_step_offset = 0.0
	figure.global_position = global_position
	figure.reset_motion()
	reset_physics_interpolation()

func find_recovery_position(fallback: Vector3, prefer_fallback := false) -> Vector3:
	var space := get_world_3d().direct_space_state
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = capsule
	clearance.collision_mask = collision_mask
	clearance.exclude = [get_rid()]
	clearance.margin = safe_margin
	if prefer_fallback:
		var prescribed := _recovery_floor(fallback, space, clearance)
		if prescribed.is_finite():
			return prescribed
		var nearby_fallback := _recovery_near(fallback, space, clearance)
		if nearby_fallback.is_finite():
			return nearby_fallback
	var gap := global_position.distance_squared_to(safe_position)
	if gap >= .75 ** 2 and gap <= 12.0 ** 2:
		var previous := _recovery_floor(safe_position, space, clearance)
		if previous.is_finite():
			return previous
	var nearby := _recovery_near(global_position, space, clearance)
	if nearby.is_finite():
		return nearby
	var camp := _recovery_floor(fallback, space, clearance)
	if camp.is_finite():
		return camp
	return _recovery_near(fallback, space, clearance)

func _recovery_near(anchor: Vector3, space: PhysicsDirectSpaceState3D, clearance: PhysicsShapeQueryParameters3D) -> Vector3:
	for radius: float in [.9, 1.8, 3.2, 5.0]:
		for i in 8:
			var angle := i * TAU / 8.0
			var sample := anchor + Vector3(cos(angle), 0.0, sin(angle)) * radius
			var feet := _recovery_floor(sample, space, clearance)
			if feet.is_finite():
				return feet
	return Vector3.INF

func _recovery_floor(sample: Vector3, space: PhysicsDirectSpaceState3D, clearance: PhysicsShapeQueryParameters3D) -> Vector3:
	if absf(sample.x) > Climbing.MAP_LIMIT.x - capsule.radius or absf(sample.z) > Climbing.MAP_LIMIT.y - capsule.radius:
		return Vector3.INF
	var probe := PhysicsRayQueryParameters3D.create(sample + Vector3.UP * .55, sample - Vector3.UP * 1.8, collision_mask, clearance.exclude)
	probe.hit_from_inside = true
	var floor_hit := space.intersect_ray(probe)
	if floor_hit.is_empty() or floor_hit.normal.y < cos(STRUCTURE_FLOOR_ANGLE):
		return Vector3.INF
	var support := floor_hit.collider as Node
	if support and support.is_in_group(Climbing.VAULTABLE_RAIL):
		return Vector3.INF
	if Water.depth_at(floor_hit.position) > Water.WADE_LIMIT:
		return Vector3.INF
	var feet: Vector3 = floor_hit.position + Vector3.UP * .11
	clearance.transform.origin = feet + Vector3.UP * capsule.height * .5
	return feet if space.intersect_shape(clearance, 1).is_empty() else Vector3.INF

func _input(event: InputEvent) -> void:
	if not facility_approach.route.is_empty() and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_W, KEY_A, KEY_S, KEY_D]:
			facility_approach.clear()

func _physics_process(delta: float) -> void:
	if reading_atlas:
		travel = Vector2.ZERO
	elif scripted_stand.is_finite():
		var scripted_offset := scripted_stand - Vector2(position.x, position.z)
		travel = (scripted_offset * 2.4).limit_length(.74)
		jump_buffer = 0.0
		climb_requested = false
	elif stag_stand.is_finite():
		var offset := stag_stand - Vector2(position.x, position.z)
		travel = (offset * 2.0).limit_length(.52)
		jump_buffer = 0.0
		climb_requested = false
	elif input_enabled:
		var right := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		var down := float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
		travel = Vector2(right, down).limit_length(1).rotated(-camera_yaw)
	if not facility_approach.route.is_empty() and not is_instance_valid(facility_approach.facility):
		facility_approach.clear()
	if is_instance_valid(facility_approach.facility):
		if reading_atlas or not input_enabled or (climbing.exhausted and not facility_approach.route.is_empty()):
			facility_approach.clear()
		else:
			var was_pending := facility_approach.held < facility_approach.HOLD
			facility_approach.held += delta
			if was_pending and facility_approach.held >= facility_approach.HOLD:
				if not facility_approach.plan(self):
					facility_approach.clear()
			if not facility_approach.route.is_empty():
				if climbing.state == Climbing.State.WALL:
					facility_approach.monitor_wall(self, delta)
				elif climbing.state == Climbing.State.FREE:
					travel = facility_approach.steer(self, delta)
	previous_feet = global_position - combat_motion
	previous_heading = heading
	previous_step_offset = visual_step_offset
	visual_step_offset = move_toward(visual_step_offset, 0.0, delta * 3.1)
	combat_motion = Vector3.ZERO
	var climb_now := climb_requested and not reading_atlas
	climb_requested = false
	if air_grab_buffer > 0.0:
		air_grab_buffer = maxf(0.0, air_grab_buffer - delta)
	if climbing.state != Climbing.State.FREE:
		taking_step = false
		if swimming:
			swimming = false
			_was_swimming = false
			_swim_audio_timer = 0.0
			figure.set_swimming(false, 0.0, false)
		var axes := travel.rotated(camera_yaw).limit_length(1.0)
		if climb_now and climbing.state == Climbing.State.WALL:
			facility_approach.clear()
			climbing.release(not axes.is_zero_approx())
		else:
			var assisting := not facility_approach.route.is_empty()
			climbing.advance(Vector2.UP if assisting else axes, delta)
			if assisting and climbing.state == Climbing.State.FREE and climbing.release_on_cooldown():
				facility_approach.retry(global_position)
		jump_buffer = 0.0
		air_grab_buffer = 0.0
		coyote_left = 0.0
		heading = atan2(-climbing.normal.x, -climbing.normal.z)
		return
	var speed := 4.25
	if not stag_stand.is_finite() and not scripted_stand.is_finite() and allow_sprint and Input.is_key_pressed(KEY_SHIFT):
		speed = 7.5 if not swimming and not figure.wick.visible else 6.7
	var swim_boost := 1.24 if swimming else 1.0
	var wish := travel * speed * speed_multiplier * Water.speed_scale(wading_depth) * swim_boost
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
	var intent_dir := Vector3(travel.x, 0.0, travel.y).normalized() if travel.length_squared() > .01 else Vector3(sin(heading), 0.0, cos(heading))
	if climb_now and not plunge_active and climbing.try_traverse(intent_dir, true, false, not was_grounded):
		_begin_traversal()
		return
	if jump_buffer > 0.0:
		jump_buffer = maxf(0.0, jump_buffer - delta)
		if coyote_left > 0.0:
			velocity.y = JUMP_VELOCITY
			floor_snap_length = 0.0
			climbing.takeoff = Climbing.Takeoff.GROUND_JUMP
			ground_jump_active = true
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
	# Only ground locomotion borrows the steeper limit. Vaults, ledges and
	# stair probes still use the ordinary walkable tread angle.
	floor_max_angle = _ground_motion_angle()
	move_and_slide()
	floor_max_angle = STRUCTURE_FLOOR_ANGLE
	if grounded and is_on_wall() and horizontal.length_squared() > .000001:
		var progress := (global_position-from.origin).dot(horizontal)
		if progress < horizontal.length_squared()*.97 and try_step_up(from,horizontal):
			visual_step_offset = maxf(-MAX_STEP_HEIGHT,visual_step_offset-(global_position.y-from.origin.y))
		elif progress < horizontal.length_squared()*.85 and travel.length_squared() > .04 and not reading_atlas and not plunge_active and climbing.try_auto_step(_wall_contact_for(horizontal), intent_dir):
			_begin_traversal()
			return
	elif not is_on_floor() and _try_air_traversal(intent_dir, horizontal):
		_begin_traversal()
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
		if jump_buffer <= 0.0:
			_ledge_on_approach = false
	var swim_enter := 0.30 if swimming else 0.36
	swimming = climbing.state == Climbing.State.FREE and not reading_atlas and wading_depth >= swim_enter
	var swim_speed := Vector2(velocity.x, velocity.z).length()
	figure.set_swimming(swimming, clampf(swim_speed / 3.2, 0.0, 1.0), figure.in_combat or figure.wick.visible)
	if swimming:
		if not _was_swimming:
			footsteps.play_swim(maxf(swim_speed, 1.8), true)
			_swim_audio_timer = 0.72
		else:
			_swim_audio_timer -= delta
			if swim_speed > 0.35:
				var cadence := lerpf(1.25, 0.92, clampf(swim_speed / 3.5, 0.0, 1.0))
				_swim_audio_timer = minf(_swim_audio_timer, cadence)
				if _swim_audio_timer <= 0.0:
					footsteps.play_swim(swim_speed, false)
					_swim_audio_timer = cadence
			elif _swim_audio_timer <= 0.0:
				footsteps.play_swim(0.0, false)
				_swim_audio_timer = 2.55
	else:
		_swim_audio_timer = 0.0
	_was_swimming = swimming
	if plunge_active and is_on_floor():
		plunge_active = false
		plunge_landed.emit(global_position)
	elif ground_jump_active and is_on_floor():
		ground_jump_active = false
		jump_landed.emit(global_position)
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

func _ground_motion_angle() -> float:
	var on_steep_terrain := false
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		for j in hit.get_collision_count():
			var up := hit.get_normal(j).y
			if up >= cos(STRUCTURE_FLOOR_ANGLE) or up < cos(Relief.WALK_ANGLE):
				continue
			var collider := hit.get_collider(j) as StaticBody3D
			if not collider or collider.name != Relief.TERRAIN_BODY:
				return STRUCTURE_FLOOR_ANGLE
			on_steep_terrain = true
	return Relief.WALK_ANGLE if on_steep_terrain else STRUCTURE_FLOOR_ANGLE

func _begin_traversal() -> void:
	jump_buffer = 0.0
	ground_jump_active = false
	air_grab_buffer = 0.0
	_ledge_on_approach = false
	coyote_left = 0.0
	taking_step = false
	heading = atan2(-climbing.normal.x, -climbing.normal.z)

func _try_air_traversal(intent: Vector3, motion: Vector3) -> bool:
	var from_jump := climbing.takeoff == Climbing.Takeoff.GROUND_JUMP
	if not from_jump and air_grab_buffer <= 0.0:
		return false
	if reading_atlas or plunge_active or not climbing.can_air_catch():
		return false
	if is_on_wall():
		var wall := get_wall_normal()
		var inward := Vector3(-wall.x, 0.0, -wall.z).normalized()
		if motion.dot(inward) > .00001 or travel.dot(Vector2(inward.x, inward.z)) > .08:
			if climbing.try_traverse(inward, true, false, true):
				return true
	if air_grab_buffer > 0.0:
		return climbing.try_traverse(intent, true, false, true)
	# Space can anticipate a ledge. A direct jump request keeps its trajectory until contact.
	return from_jump and _ledge_on_approach and velocity.y < 3.6 and motion.length_squared() > .00001 and climbing.try_air_ledge(motion)

func _wall_contact_for(horizontal: Vector3) -> Dictionary:
	var best := {}
	var opposition := .05
	var forward := horizontal.normalized()
	var min_floor_normal := cos(floor_max_angle)
	for i in get_slide_collision_count():
		var slide := get_slide_collision(i)
		for j in slide.get_collision_count():
			var normal := slide.get_normal(j)
			if normal.y >= min_floor_normal:
				continue
			var inward := Vector3(-normal.x, 0.0, -normal.z)
			if inward.length_squared() < .001:
				continue
			var alignment := inward.normalized().dot(forward)
			if alignment > opposition:
				opposition = alignment
				best = {"position": slide.get_position(j), "normal": normal, "collider": slide.get_collider(j)}
	return best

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
	# Daytime tool swings have a deliberate target bearing. Keep mouse aim from
	# turning the actor away until the contact frame has passed.
	return not stag_stand.is_finite() and free_aim_enabled and input_enabled and not reading_atlas and not figure.reading_map and figure.work_time < 0.0 and figure.pickup_left <= 0.0 and figure.relic_swing_left <= 0.0 and not figure.look_direction.is_zero_approx()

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

func end_stag_touch() -> void:
	stag_stand = Vector2.INF
	figure.set_stag_touch(Vector3.ZERO, 0.0)


func begin_scripted_approach(stand: Vector3) -> void:
	if stag_stand.is_finite():
		end_stag_touch()
	input_enabled = false
	scripted_stand = Vector2(stand.x, stand.z)
	travel = Vector2.ZERO
	velocity.x = 0.0
	velocity.z = 0.0
	jump_buffer = 0.0
	climb_requested = false
	facility_approach.clear()


func end_scripted_approach() -> void:
	var was_scripted := scripted_stand.is_finite()
	scripted_stand = Vector2.INF
	travel = Vector2.ZERO
	velocity.x = 0.0
	velocity.z = 0.0
	if was_scripted and not reading_atlas:
		input_enabled = true

func reach_for(point: Vector3) -> void:
	face_point(point)
	figure.pickup_left = .44

func face_point(point: Vector3) -> void:
	var offset := point - global_position
	if Vector2(offset.x, offset.z).length_squared() > .01:
		heading = atan2(offset.x, offset.z)


func ground_combat_motion(motion: Vector3) -> Vector3:
	if is_on_floor():
		var up := get_floor_normal()
		if up.y > 0.:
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
