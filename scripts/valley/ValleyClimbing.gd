extends Node
## All positions are capsule sole or world contact positions, in metres.
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Water := preload("res://scripts/valley/ValleyWater.gd")
const Figure := preload("res://scripts/valley/SurveyWatcher.gd")
const CLIMB := preload("res://scripts/valley/watcher/climb.res")
const MANTLE := preload("res://scripts/valley/watcher/mantle.res")
const TIPS := [&"Hand.L", &"Hand.R", &"Foot.L", &"Foot.R"]
const MAP_LIMIT := Layout.MAP_SIZE * Layout.METERS_PER_PIXEL * .5 - Vector2.ONE
const STANDOFF := .32
const MAX_LEDGE := 1.80
const CLIMB_SPEED := 1.25
const COST_PER_METRE := .105
const KICK_COST := .18
const VAULTABLE_RAIL := &"vaultable_rail"
enum State { FREE, WALL, MANTLING }
static var rail_stride := _rail_stride()

static func _rail_stride() -> Animation:
	var clip := MANTLE.duplicate() as Animation
	clip.resource_name = "RailVault"
	for track in range(clip.get_track_count() - 1, -1, -1):
		var bone := String(clip.track_get_path(track).get_subname(0)).get_slice(".", 0)
		if bone not in ["Thigh", "Calf", "Foot"]:
			clip.remove_track(track)
	return clip

@onready var body := get_parent() as CharacterBody3D
var figure: Figure
var state := State.FREE
var normal := Vector3.ZERO
var stamina := 1.0
var exhausted := false
var jump_in_flight := false
var wall_visual_offset := Vector3.ZERO
var wall_pitch := 0.0
var _phase := 0.0
var _age := 0.0
var _start := Vector3.ZERO
var _brace := Vector3.ZERO
var _lip := Vector3.ZERO
var _landing := Vector3.ZERO
var _duration := 1.0
var _over_rail := false
var _stuck_time := 0.0
var _contacts: Dictionary[StringName, Transform3D] = {}
var _weights: Dictionary[StringName, float] = {}

func reset() -> void:
	release()
	for tip: StringName in TIPS:
		figure.set_limb_target(tip, Transform3D.IDENTITY, 0.0)
	_contacts.clear()
	_weights.clear()
	exhausted = false
	wall_visual_offset = Vector3.ZERO
	wall_pitch = 0.0
	stamina = 1.0

func release(kick := false) -> void:
	if state != State.FREE:
		body.velocity = Vector3.DOWN * .7
		if kick and stamina >= KICK_COST:
			body.velocity = Vector3(normal.x, 0, normal.z).normalized() * 4.4 + Vector3.UP * 4.6
			stamina = maxf(0.0, stamina - KICK_COST)
			exhausted = stamina <= .0001
		body.floor_snap_length = 0.0
		body.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		figure.set_traversal_action(null)
	state = State.FREE
	jump_in_flight = false
	_stuck_time = 0.0

func free_tick(delta: float, landed: bool) -> void:
	_relax_lean(delta)
	if landed:
		jump_in_flight = false
		stamina = move_toward(stamina, 1.0, delta * .78)
		if stamina >= 1.0:
			exhausted = false
	for tip: StringName in _contacts.keys():
		_weight_contact(tip, 0.0, delta)

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return body.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(a, b, body.collision_mask, [body.get_rid()]))

func _allowed(at: Vector3, require_foothold := true) -> bool:
	if absf(at.x) >= MAP_LIMIT.x - .30 or absf(at.z) >= MAP_LIMIT.y - .30:
		return false
	var xz := Vector2(at.x, at.z)
	var surface := Water.surface_at(xz)
	if surface == -INF:
		return true
	return at.y >= surface - Water.WADE_LIMIT and (not require_foothold or Water.has_foothold(body, xz, at.y + .42, surface))

func _face(at: Vector3, inward: Vector3, reach: float) -> Dictionary:
	var hit := _ray(at, at + inward * reach)
	if hit.is_empty() or not hit.collider is StaticBody3D or hit.collider.name == &"RiverValleyGround" or absf(hit.normal.y) >= cos(body.floor_max_angle):
		return {}
	if hit.normal.dot(inward) > -.42 or not _allowed(hit.position, false):
		return {}
	return hit

const AUTO_TURN_ANGLES := [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 120.0, -120.0, 150.0, -150.0, 180.0]

func _find_nearby_face(preferred: Vector3, rails_only: bool, allow_low_only_mantle: bool) -> Dictionary:
	var pref := Vector3(preferred.x, 0.0, preferred.z)
	pref = pref.normalized() if pref.length_squared() > 0.001 else Vector3.FORWARD
	# Pass 1: exact facing direction first (preserves priority when already facing a wall).
	for height: float in [.85, 1.40, .20]:
		var hit := _face(body.global_position + Vector3.UP * height, pref, .74)
		if hit.is_empty() or (rails_only and not hit.collider.is_in_group(VAULTABLE_RAIL)):
			continue
		if not allow_low_only_mantle and height < .3 and not hit.collider.is_in_group(VAULTABLE_RAIL):
			# Only accept ankle-height hit if it can mantle; checked by caller if needed.
			hit["_low"] = true
		return hit
	# Pass 2: 360-degree auto-turn scan around the character so player never has to spin awkwardly.
	var best_hit := {}
	var best_score := INF
	for ang_deg: float in AUTO_TURN_ANGLES:
		if ang_deg == 0.0:
			continue
		var dir := pref.rotated(Vector3.UP, deg_to_rad(ang_deg))
		for height: float in [.85, 1.40, .20]:
			var hit := _face(body.global_position + Vector3.UP * height, dir, .96)
			if hit.is_empty() or (rails_only and not hit.collider.is_in_group(VAULTABLE_RAIL)):
				continue
			var dist := Vector2(hit.position.x - body.global_position.x, hit.position.z - body.global_position.z).length()
			# Slight preference for closer walls and smaller turn angles.
			var score := dist + absf(ang_deg) * 0.0012
			if score < best_score:
				best_score = score
				best_hit = hit
				if height < .3 and not hit.collider.is_in_group(VAULTABLE_RAIL):
					best_hit["_low"] = true
			break
	return best_hit

func try_vault(inward: Vector3) -> bool:
	if exhausted or state != State.FREE or not _allowed(body.global_position):
		return false
	var pref := Vector3(inward.x, 0.0, inward.z)
	pref = pref.normalized() if pref.length_squared() > 0.001 else Vector3.FORWARD
	# Try facing direction first, then 360-degree auto-turn around nearby obstacles/fences.
	for ang_deg: float in AUTO_TURN_ANGLES:
		var dir := pref.rotated(Vector3.UP, deg_to_rad(ang_deg))
		var reach := .76 if ang_deg == 0.0 else .96
		for height: float in [.85, .20, 1.40]:
			var hit := _face(body.global_position + Vector3.UP * height, dir, reach)
			if hit.is_empty():
				continue
			normal = hit.normal
			if _plan_mantle(hit, MAX_LEDGE):
				body.velocity = Vector3.ZERO
				body.floor_snap_length = 0.0
				body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
				body.move_and_slide()
				jump_in_flight = false
				_age = 0.0
				return true
			break
	return false

func try_grab(inward: Vector3, rails_only := false) -> bool:
	if exhausted or state != State.FREE or not _allowed(body.global_position):
		return false
	var hit := _find_nearby_face(inward, rails_only, false)
	if hit.is_empty():
		return false
	normal = hit.normal
	if not _plan_mantle(hit, MAX_LEDGE):
		if hit.collider.is_in_group(VAULTABLE_RAIL):
			return false
		# A short ankle-only face without a safe tread cannot support the torso.
		if bool(hit.get("_low", false)):
			return false
		state = State.WALL
		_phase = 0.0
		figure.set_traversal_action(CLIMB, _phase)
	body.velocity = Vector3.ZERO
	body.floor_snap_length = 0.0
	# move_and_collide sweeps below do not refresh CharacterBody floor flags.
	# Clear the previous grounded slide before the first attached tick.
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body.move_and_slide()
	jump_in_flight = false
	_age = 0.0
	return true

func _plan_mantle(face: Dictionary, reach: float) -> bool:
	var feet := body.global_position
	var inward := -Vector3(normal.x, 0, normal.z).normalized()
	var base_edge: Vector3 = face.position
	if absf(normal.y) > .05:
		# On battered stone the lip can sit well behind the waist-height hit.
		# Find the last steep contact along the inclined face before probing down.
		var along := normal.cross(Vector3.UP.cross(normal)).normalized()
		if along.y > .05:
			var span := (feet.y + reach - base_edge.y) / along.y
			if span > 0.0 and not _face(base_edge + along * span - inward * .16, inward, .32).is_empty():
				return false
			var lo := 0.0
			var hi := maxf(0.0, span)
			for i in 7:
				var mid := (lo + hi) * .5
				if _face(face.position + along * mid - inward * .16, inward, .32).is_empty():
					hi = mid
				else:
					lo = mid
			base_edge += along * lo
	var rail: bool = face.collider.is_in_group(VAULTABLE_RAIL)
	if not rail:
		var lip_probe := _ray(feet + Vector3.UP * minf(reach - .05, 1.66) - inward * .24, feet + Vector3.UP * minf(reach - .05, 1.66) + inward * 1.05)
		if not lip_probe.is_empty() and lip_probe.collider is StaticBody3D:
			if (lip_probe.position - base_edge).dot(inward) < -.02:
				base_edge = lip_probe.position
	var edge_depths: Array = [.045] if rail else [.045, .14, .26]
	var top := {}
	var edge := base_edge
	var rise := 0.0
	for depth: float in edge_depths:
		var cand_edge := base_edge + inward * depth
		cand_edge.y = feet.y
		var cand_top := _ray(cand_edge + Vector3.UP * (reach + .006), cand_edge + Vector3.UP * .07)
		if cand_top.is_empty() or cand_top.normal.y < cos(body.floor_max_angle):
			continue
		if cand_top.collider != face.collider:
			# A separate capstone must meet a vertical face immediately below its lip.
			var rim: Vector3 = cand_top.position - Vector3.UP * .06 - inward * .24
			if _face(rim, inward, .48).is_empty():
				continue
		var cand_rise: float = cand_top.position.y - feet.y
		if cand_rise < .295 or cand_rise > reach + .003:
			continue
		top = cand_top
		edge = cand_edge
		rise = cand_rise
		break
	if top.is_empty():
		return false
	# A palisade has a narrow crest. Probe the ground beyond its far face so
	# the same climb input lands the watcher outside or inside the camp.
	var destination := Vector3.ZERO
	var found_dest := false
	var backoff_vec := Vector3.ZERO
	if rail:
		var far_face := _ray(face.position + inward * 1.65, face.position + inward * .02)
		if far_face.is_empty() or far_face.collider != face.collider or far_face.normal.dot(inward) < .55:
			return false
		var dest_cand: Vector3 = far_face.position + inward * (STANDOFF + .17)
		dest_cand.y = top.position.y
		var support := _ray(dest_cand + Vector3.UP * .04, dest_cand - Vector3.UP * (MAX_LEDGE + .22))
		if support.is_empty() or support.normal.y < cos(body.floor_max_angle):
			return false
		if support.collider.is_in_group(VAULTABLE_RAIL) or support.position.y > top.position.y - .15:
			return false
		destination = support.position
		if not _allowed(top.position) or not _allowed(destination):
			return false
		var clearance := .055 + .22 * rise
		var lift := maxf(destination.y, top.position.y) + clearance - feet.y
		var raised := body.global_transform.translated(Vector3.UP * lift)
		var cross := Vector3(destination.x - feet.x, 0, destination.z - feet.z)
		if body.test_move(body.global_transform, Vector3.UP * lift) or body.test_move(raised, cross):
			return false
		var descent := destination.y + .05 - raised.origin.y
		if body.test_move(raised.translated(cross), Vector3.UP * descent):
			return false
		found_dest = true
	else:
		if not _allowed(top.position):
			return false
		for land_in: float in [.32, .46, .20]:
			var dest_probe: Vector3 = top.position + inward * land_in
			var support := _ray(dest_probe + Vector3.UP * .36, dest_probe - Vector3.UP * .36)
			if support.is_empty() or support.normal.y < cos(body.floor_max_angle):
				continue
			var dest_cand: Vector3 = support.position
			if not _allowed(dest_cand):
				continue
			var lift := maxf(dest_cand.y, top.position.y) + .055 - feet.y
			for back_d: float in [0.0, .12, .24]:
				var back := -inward * back_d
				if back_d > 0.0 and body.test_move(body.global_transform, back):
					continue
				var start_xf := body.global_transform.translated(back)
				if body.test_move(start_xf, Vector3.UP * lift):
					continue
				var raised := start_xf.translated(Vector3.UP * lift)
				var cross := Vector3(dest_cand.x - raised.origin.x, 0, dest_cand.z - raised.origin.z)
				if body.test_move(raised, cross):
					continue
				destination = dest_cand
				backoff_vec = back
				found_dest = true
				break
			if found_dest:
				break
	if not found_dest:
		return false
	_lip = top.position
	_landing = destination
	_start = feet
	_brace = feet + backoff_vec
	if backoff_vec.is_zero_approx() and absf(normal.y) < .05:
		_brace += inward * maxf(0, (edge-feet).dot(inward) - .045 - STANDOFF)
	_age = 0.0
	_duration = .39 + rise * .13 if rail else .63 + rise * .24
	_over_rail = rail
	state = State.MANTLING
	figure.set_traversal_action(rail_stride if rail else MANTLE, 0.0)
	return true

func _move_on_wall(step: Vector3, wall_normal: Vector3) -> void:
	var rem := step
	var nudged := false
	for _i in 3:
		if rem.length_squared() <= 1e-8:
			break
		var col := body.move_and_collide(rem)
		if col == null:
			break
		var hit_n := col.get_normal()
		var left := col.get_remainder()
		var slid := left.slide(hit_n)
		if not nudged and (hit_n.y < -0.25 or slid.length_squared() < left.length_squared() * 0.25):
			var out_n := Vector3(wall_normal.x, 0.0, wall_normal.z)
			if out_n.length_squared() > 0.01:
				var nudge := out_n.normalized() * 0.045
				if _allowed(body.global_position + nudge):
					body.move_and_collide(nudge)
					nudged = true
					rem = left
					continue
		rem = slid

func advance(axes: Vector2, delta: float) -> void:
	_age += delta
	if state == State.MANTLING:
		_mantle_tick(delta)
		return
	var old := body.global_position
	if not _allowed(old):
		release()
		return
	var right := Vector3.UP.cross(normal).normalized()
	var up := normal.cross(right).normalized()
	var motion := (right * axes.x - up * axes.y) * CLIMB_SPEED * delta
	var inward := -Vector3(normal.x, 0, normal.z).normalized()
	var next := old + motion
	var face := _face(next + Vector3.UP * .85 - inward * .12, inward, 1.14)
	if face.is_empty():
		# An input crossing a side edge stops there. A vanished support drops us.
		face = _face(old + Vector3.UP * .85 - inward * .12, inward, 1.14)
		if face.is_empty():
			release()
			return
		normal = face.normal
		if axes.y < -.05:
			if _plan_mantle(face, MAX_LEDGE):
				return
			# If a curved rock or jar shoulder flattened into a walkable slope (< 45°) ahead,
			# smoothly mantle onto it instead of freezing halfway up.
			var shoulder := _ray(next + Vector3.UP * 1.15 - inward * .12, next + Vector3.UP * .55 + inward * 1.15)
			if not shoulder.is_empty() and shoulder.collider is StaticBody3D and shoulder.normal.y >= cos(body.floor_max_angle) and _allowed(shoulder.position):
				var rise_s: float = shoulder.position.y - old.y
				if rise_s >= .10 and rise_s <= MAX_LEDGE:
					var lift_s := rise_s + .06
					if not body.test_move(body.global_transform, Vector3.UP * lift_s):
						var raised_s := body.global_transform.translated(Vector3.UP * lift_s)
						var cross_s := Vector3(shoulder.position.x - old.x, 0.0, shoulder.position.z - old.z)
						if not body.test_move(raised_s, cross_s):
							_lip = shoulder.position
							_landing = shoulder.position
							_start = old
							_brace = old
							_age = 0.0
							_duration = .42 + rise_s * .18
							_over_rail = false
							state = State.MANTLING
							figure.set_traversal_action(MANTLE, 0.0)
							return
		motion = Vector3.ZERO
	normal = face.normal
	if axes.y < -.05 and _plan_mantle(face, 1.52):
		return
	var surface_distance: float = (old + motion + Vector3.UP * .85 - face.position).dot(normal)
	if axes.y < -.05:
		var head_hit := _ray(old + Vector3.UP * 1.66 - inward * .22, old + Vector3.UP * 1.66 + inward * 1.05)
		if not head_hit.is_empty() and head_hit.collider is StaticBody3D:
			var head_dist: float = (old + motion + Vector3.UP * 1.66 - head_hit.position).dot(normal)
			if head_dist < surface_distance:
				surface_distance = head_dist
	# The vertical capsule touches an incline with its lower hemisphere and
	# an overhang with its upper one. Preserve clearance at that hemisphere.
	var clearance := STANDOFF + maxf(.56 * normal.y, -.59 * normal.y)
	var correction := normal * clampf(clearance - surface_distance, -delta * 3.0, delta * 3.0)
	if _allowed(old + motion + correction):
		_move_on_wall(motion + correction, normal)
	var chest_distance: float = (body.global_position + Vector3.UP * .85 - face.position).dot(normal)
	var offset := (Vector3.UP - up) * .85 + normal * (STANDOFF - chest_distance)
	wall_visual_offset = wall_visual_offset.lerp(offset, 1.0-exp(-20.0*delta))
	wall_pitch = lerpf(wall_pitch, asin(normal.y), 1.0-exp(-20.0*delta))
	var moved := minf(motion.length(), (body.global_position - old).slide(normal).length())
	if axes.length() > .25 and moved < maxf(.002, motion.length() * .12):
		_stuck_time += delta
		if _stuck_time >= .20 and axes.y < -.15 and _plan_mantle(face, 2.05):
			_stuck_time = 0.0
			return
		if _stuck_time >= .38:
			var out_h := Vector3(normal.x, 0.0, normal.z)
			if out_h.length_squared() > .01:
				var clear_step := out_h.normalized() * .14
				if _allowed(body.global_position + clear_step):
					body.move_and_collide(clear_step)
			_stuck_time = 0.0
	else:
		_stuck_time = 0.0
	if not _spend_travel(moved):
		return
	if axes.y > .05:
		var floor_hit := _ray(body.global_position + Vector3.UP * .10, body.global_position - Vector3.UP * .075)
		if not floor_hit.is_empty() and floor_hit.normal.y >= cos(body.floor_max_angle):
			release()
			return
	var stride := -1.0 if axes.y > .1 or (absf(axes.y) <= .1 and axes.x < 0) else 1.0
	_phase = fposmod(_phase + stride * moved * CLIMB.length / .88, CLIMB.length)
	figure.set_traversal_action(CLIMB, _phase)
	_probe_limbs(0.0, delta)

func _relax_lean(delta: float) -> void:
	wall_visual_offset = wall_visual_offset.move_toward(Vector3.ZERO, 4.0 * delta)
	wall_pitch = move_toward(wall_pitch, 0.0, 5.0 * delta)

func _spend_travel(distance: float) -> bool:
	stamina = maxf(0.0, stamina - distance * COST_PER_METRE)
	if stamina > 0.0:
		return true
	exhausted = true
	release()
	return false

func _mantle_tick(delta: float) -> void:
	_relax_lean(delta)
	var t := minf(1.0, _age / _duration)
	var raised_y := maxf(_lip.y, _landing.y) + .055
	var goal: Vector3
	if _over_rail:
		# Move up to the face on takeoff, clear the crest in flight and land beyond it.
		goal = _start.lerp(_brace, smoothstep(0., .28, t)).lerp(_landing, smoothstep(.22, .81, t))
		var apex := raised_y + .22 * (_lip.y - _start.y)
		var ground := _start.y if t < .5 else _landing.y + .002
		goal.y = lerpf(apex, ground, pow(absf(2.0 * t - 1.0), 2.5))
	else:
		goal = _start.lerp(_brace, smoothstep(0, .23, t)).lerp(_landing, smoothstep(.65, .95, t))
		goal.y = lerpf(_start.y, raised_y, smoothstep(.28, .65, t))
		goal.y = lerpf(goal.y, _landing.y + .002, smoothstep(.95, 1.0, t))
	var tread := _ray(_landing + Vector3.UP * .08, _landing - Vector3.UP * .08)
	if not _allowed(goal) or tread.is_empty() or tread.normal.y < cos(body.floor_max_angle):
		release()
		return
	var before := body.global_position
	var rem_m := goal - before
	for _mi in (1 if _over_rail else 2):
		var mcol := body.move_and_collide(rem_m)
		if mcol == null:
			break
		rem_m = mcol.get_remainder().slide(mcol.get_normal())
	if not _spend_travel(body.global_position.distance_to(before)):
		return
	var max_err := .025 if _over_rail else .075
	if body.global_position.distance_to(goal) > max_err:
		release()
		return
	if _over_rail:
		figure.set_traversal_action(rail_stride, t * rail_stride.length)
	else:
		figure.set_traversal_action(MANTLE, t * MANTLE.length)
		_probe_limbs(t, delta)
	if t >= 1.0:
		release()
		body.floor_snap_length = .43

func _probe_limbs(progress: float, delta: float) -> void:
	var outward := Vector3(normal.x, 0, normal.z).normalized()
	var right := Vector3.UP.cross(outward)
	var facing := Basis(Vector3.UP, atan2(-normal.x, -normal.z))
	var mantle := state == State.MANTLING
	for i in TIPS.size():
		var hand := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var beat := sin(TAU * _phase / CLIMB.length) * side
		var across := side * (.22 if hand else .14)
		var h := 1.46 + .13 * beat if hand else .40 - .10 * beat
		var at := body.global_position + wall_visual_offset + right * across + normal.cross(right) * h
		var hit: Dictionary
		var weight := 1.0
		if mantle and hand:
			at = _lip + right * across
			hit = _ray(at + Vector3.UP * .17, at - Vector3.UP * .18)
			weight = 1.0 - smoothstep(.40, .74, progress)
		elif mantle and progress < .53 and _lip.y - _start.y < 1.05:
			at = _brace + right * across
			hit = _ray(at + Vector3.UP * .18, at - Vector3.UP * .22)
		elif mantle and progress > .54:
			at = _landing + right * across
			hit = _ray(at + Vector3.UP * .22, at - Vector3.UP * .24)
			weight = smoothstep(.54, .85, progress)
		else:
			hit = _face(at + outward * .30, -outward, 1.25)
		var tip: StringName = TIPS[i]
		if mantle and not hand and progress < .54:
			weight = 1.0 - smoothstep(.30, .50, progress)
		if tip == &"Hand.R" and figure.using_sword_hand():
			weight = 0.0
		if not hit.is_empty():
			var rest := figure.skeleton.get_bone_global_rest(figure.skeleton.find_bone(tip))
			var basis := facing * rest.basis.orthonormalized()
			if hand and mantle and hit.normal.y > .7:
				# Turn the fingers over the rim during the palm support phase.
				basis = facing * Basis(Vector3.RIGHT, -1.12) * rest.basis.orthonormalized()
			elif absf(hit.normal.y) < .7:
				var wall_basis := Basis.looking_at(-hit.normal, Vector3.UP, true)
				if not hand:
					# Flex the ankle so the toe points up along the rock.
					wall_basis *= Basis(Vector3.RIGHT, -1.1)
				basis = wall_basis * rest.basis.orthonormalized()
			var clearance := .018 if hand else .035
			if hit.normal.y > .7 and not hand:
				clearance = rest.origin.y
			var grip: Vector3 = hit.position + hit.normal * clearance
			if mantle and hand and _contacts.has(tip):
				grip = _contacts[tip].origin.move_toward(grip, 3.0 * delta)
			# Hold each planted contact while its opposite reaches. Refresh the
			# anchor on a change of face or before it leaves the limb's workspace.
			var planted := beat < 0.0 if hand else beat > 0.0
			if not mantle and planted and _contacts.has(tip):
				var old := _contacts[tip].origin
				if old.distance_to(grip) < .16 and absf((old-grip).dot(hit.normal)) < .013:
					grip = old
			if not mantle and _contacts.has(tip):
				var previous := _contacts[tip].origin
				# Limit tangential catch-up while keeping the effector on this plane.
				grip += (previous.move_toward(grip, 3.5 * delta) - grip).slide(hit.normal)
			_contacts[tip] = Transform3D(basis, grip)
		else:
			weight = 0.0
		_weight_contact(tip, weight, delta)

func _weight_contact(tip: StringName, target: float, delta: float) -> void:
	if not _contacts.has(tip):
		return
	var weight := move_toward(_weights.get(tip, 0.0), target, delta * 8.0)
	_weights[tip] = weight
	figure.set_limb_target(tip, _contacts[tip], weight)
	if weight <= 0.0:
		_weights.erase(tip)
		_contacts.erase(tip)
