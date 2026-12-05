extends Node
## All positions are capsule sole or world contact positions, in metres.
## Unified geometry-driven traversal solver: classifies any scene collider into
## Vault (thin barrier), Mantle (ledge/platform), or Wall Climb using volume sweeps
## and depth-profile sampling, with no per-prop manual tagging required.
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

const PROBE_RADIUS := .21
const LOW_PROBE_RADIUS := .15
const GROUND_REACH := .86
const AUTO_TURN_REACH := .78
const AIR_REACH := .84
const AIR_LEDGE_REACH := .62
const MIN_LEDGE_RISE := .28
const MAX_STEP_UP := .92
const MAX_VAULT_HEIGHT := 1.48
const MAX_VAULT_THICKNESS := .74
const MAX_VAULT_DROP := 8.5
const VAULT_DROP_RELEASE_HEIGHT := 1.65
const RELEASE_COOLDOWN := .26
const LANDING_CLEARANCE := .06
const AUTO_TURN_ANGLES := [30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 120.0, -120.0, 150.0, -150.0, 180.0]

enum State { FREE, WALL, MANTLING }
enum Takeoff { NONE, GROUND_JUMP, WALL_KICK }
static var mantle_pose := _mantle_pose()
static var rail_stride := _rail_stride()

static func _mantle_pose() -> Animation:
	var clip := MANTLE.duplicate() as Animation
	clip.resource_name = "Mantle"
	# The source mocap raises both arms overhead at the end to reach another bar;
	# contact IK already places the hands on the lip during brace/push-up.
	for track in range(clip.get_track_count() - 1, -1, -1):
		var bone := String(clip.track_get_path(track).get_subname(0)).get_slice(".", 0)
		if bone in ["Shoulder", "Arm", "Fore", "Hand"]:
			clip.remove_track(track)
	return clip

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
var takeoff := Takeoff.NONE
var wall_visual_offset := Vector3.ZERO
var wall_pitch := 0.0

var _phase := 0.0
var _age := 0.0
var _start := Vector3.ZERO
var _brace := Vector3.ZERO
var _lip := Vector3.ZERO
var _landing := Vector3.ZERO
var _duration := 1.0
var _vaulting := false
var _vault_drop := false
var _vault_inward := Vector3.ZERO
var _stepping := false
var _raised_y := 0.0
var _lateral_sign := 1.0
var _stuck_time := 0.0
var _mantle_stuck_time := 0.0
var _release_cooldown := 0.0
var _auto_step_cooldown := 0.0
var _auto_step_fail_pos := Vector3.INF
var _auto_step_fail_id := 0
var _contacts: Dictionary[StringName, Transform3D] = {}
var _weights: Dictionary[StringName, float] = {}

var _torso_shape := CapsuleShape3D.new()
var _low_shape := SphereShape3D.new()

func _init() -> void:
	_torso_shape.radius = PROBE_RADIUS
	_torso_shape.height = 1.04
	_low_shape.radius = LOW_PROBE_RADIUS

func reset() -> void:
	release(false, true)
	for tip: StringName in TIPS:
		figure.set_limb_target(tip, Transform3D.IDENTITY, 0.0)
	_contacts.clear()
	_weights.clear()
	exhausted = false
	wall_visual_offset = Vector3.ZERO
	wall_pitch = 0.0
	stamina = 1.0
	_release_cooldown = 0.0
	_auto_step_cooldown = 0.0
	_auto_step_fail_pos = Vector3.INF
	_auto_step_fail_id = 0

func release(kick := false, clean_finish := false) -> void:
	var prev_state := state
	takeoff = Takeoff.NONE
	if state != State.FREE:
		body.velocity = Vector3.DOWN * .7
		if kick and stamina >= KICK_COST:
			takeoff = Takeoff.WALL_KICK
			body.velocity = Vector3(normal.x, 0, normal.z).normalized() * 4.4 + Vector3.UP * 4.6
			stamina = maxf(0.0, stamina - KICK_COST)
			exhausted = stamina <= .0001
		body.floor_snap_length = 0.0
		body.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		figure.set_traversal_action(null)
		for tip: StringName in [&"Hand.L", &"Hand.R"]:
			figure.set_limb_target(tip, Transform3D.IDENTITY, 0.0)
			_contacts.erase(tip)
			_weights.erase(tip)
	state = State.FREE
	_vaulting = false
	_vault_drop = false
	_vault_inward = Vector3.ZERO
	_stepping = false
	_stuck_time = 0.0
	_mantle_stuck_time = 0.0
	if prev_state != State.FREE and not clean_finish:
		_release_cooldown = RELEASE_COOLDOWN

func release_on_cooldown() -> bool:
	return _release_cooldown > 0.0

func can_air_catch() -> bool:
	return state == State.FREE and not exhausted and not release_on_cooldown()

func free_tick(delta: float, landed: bool) -> void:
	_relax_lean(delta)
	if _release_cooldown > 0.0:
		_release_cooldown = maxf(0.0, _release_cooldown - delta)
	if _auto_step_cooldown > 0.0:
		_auto_step_cooldown = maxf(0.0, _auto_step_cooldown - delta)
	if landed:
		takeoff = Takeoff.NONE
		_release_cooldown = 0.0
		stamina = move_toward(stamina, 1.0, delta * .78)
		if stamina >= 1.0:
			exhausted = false
	for tip: StringName in _contacts.keys():
		_weight_contact(tip, 0.0, delta)

func _is_traversable_body(collider: Object) -> bool:
	return collider is StaticBody3D and collider.name != &"RiverValleyGround"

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
	if hit.is_empty() or not _is_traversable_body(hit.collider) or absf(hit.normal.y) >= cos(body.floor_max_angle):
		return {}
	if hit.normal.dot(inward) > -.36 or not _allowed(hit.position, false):
		return {}
	return hit

func _sweep_shape_wall(shape: Shape3D, origin: Vector3, dir: Vector3, travel: float, rails_only: bool) -> Dictionary:
	if travel <= 0.02:
		return {}
	var space := body.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, origin)
	q.motion = dir * travel
	q.collision_mask = body.collision_mask
	q.exclude = [body.get_rid()]
	var frac := space.cast_motion(q)
	if frac.size() < 2 or frac[1] >= 1.0:
		return {}
	q.transform.origin = origin + q.motion * frac[1]
	q.motion = Vector3.ZERO
	var info := space.get_rest_info(q)
	if info.is_empty():
		return {}
	var collider := instance_from_id(int(info.get("collider_id", 0)))
	if not _is_traversable_body(collider):
		return {}
	if rails_only and not (collider as Node).is_in_group(VAULTABLE_RAIL):
		return {}
	var hit_pos: Vector3 = info.point
	var hit_n: Vector3 = info.normal
	if hit_n.dot(dir) > 0.0:
		hit_n = -hit_n
	# Refine contact with a short ray right across the contact point to avoid edge/margin skew.
	var refined := _ray(hit_pos - dir * .14, hit_pos + dir * .14)
	if not refined.is_empty() and refined.collider == collider and refined.normal.dot(dir) <= -.30:
		hit_pos = refined.position
		hit_n = refined.normal
	if absf(hit_n.y) >= cos(body.floor_max_angle) or hit_n.dot(dir) > -.36:
		return {}
	if not _allowed(hit_pos, false):
		return {}
	return {"position": hit_pos, "normal": hit_n.normalized(), "collider": collider}

func _probe_direction_faces(dir: Vector3, reach: float, rails_only: bool, airborne: bool) -> Array[Dictionary]:
	var faces: Array[Dictionary] = []
	var feet := body.global_position
	var torso_hit := _sweep_shape_wall(_torso_shape, feet + Vector3.UP * .92, dir, maxf(.05, reach - PROBE_RADIUS), rails_only)
	if not torso_hit.is_empty():
		faces.append(torso_hit)
	# Multi-height ray scan supplements the sweep (catches faces right below an overhang or on stepped edges).
	var heights := [1.15, .75, .14] if airborne else [.85, 1.38, .22]
	for h: float in heights:
		var hit := _face(feet + Vector3.UP * h, dir, reach)
		if hit.is_empty() or (rails_only and not hit.collider.is_in_group(VAULTABLE_RAIL)):
			continue
		var dup := false
		for existing in faces:
			if existing.collider == hit.collider and existing.position.distance_squared_to(hit.position) < .04 and existing.normal.dot(hit.normal) > .94:
				dup = true
				break
		if not dup:
			faces.append(hit)
	# Low sphere sweep ensures thin low ledges/rails (0.25m - 0.50m) are never missed by thin rays.
	var low_hit := _sweep_shape_wall(_low_shape, feet + Vector3.UP * .33, dir, maxf(.05, reach - LOW_PROBE_RADIUS), rails_only)
	if not low_hit.is_empty():
		var dup_low := false
		for existing in faces:
			if existing.collider == low_hit.collider and existing.position.distance_squared_to(low_hit.position) < .05:
				dup_low = true
				break
		if not dup_low:
			faces.append(low_hit)
	return faces

## Unified contextual traversal entry point:
## Automatically selects Vault / Mantle / Wall Climb from obstacle geometry alone.
func try_traverse(preferred: Vector3, allow_wall := true, rails_only := false, airborne := false) -> bool:
	if exhausted or state != State.FREE:
		return false
	if (airborne and not can_air_catch()) or not _allowed(body.global_position):
		return false
	var pref := Vector3(preferred.x, 0.0, preferred.z)
	pref = pref.normalized() if pref.length_squared() > 0.001 else Vector3.FORWARD

	# Pass 1: Preferred direction (travel input or facing) has strict priority.
	var primary_reach := GROUND_REACH
	if airborne:
		primary_reach = AIR_REACH if allow_wall else AIR_LEDGE_REACH
	var best := _best_plan_in_direction(pref, primary_reach, allow_wall, rails_only, airborne)
	if not best.is_empty():
		return _commit_plan(best)

	# Pass 2: Close-proximity 360-degree auto-turn fallback on grounded press so the player
	# does not have to align facing pixel-perfectly against a nearby fence, jar, or wall.
	if not airborne:
		var best_score := INF
		for ang_deg: float in AUTO_TURN_ANGLES:
			var dir := pref.rotated(Vector3.UP, deg_to_rad(ang_deg))
			var cand := _best_plan_in_direction(dir, AUTO_TURN_REACH, allow_wall, rails_only, false)
			if cand.is_empty():
				continue
			var hit_pos: Vector3 = cand.face.position
			var dist := Vector2(hit_pos.x - body.global_position.x, hit_pos.z - body.global_position.z).length()
			# Slightly prefer Vault/Mantle over Wall Climb when equidistant, and smaller turns.
			var kind_bias := -.06 if cand.kind != &"wall" else 0.0
			var score := dist + absf(ang_deg) * 0.0022 + kind_bias
			if score < best_score:
				best_score = score
				best = cand
		if not best.is_empty():
			return _commit_plan(best)
	return false

func facility_wall_plan(facility: Node3D, start: Vector3, target: Vector3) -> Dictionary:
	var inward := Vector3(target.x - start.x, 0., target.z - start.z).normalized()
	var face := _face(start + Vector3.UP * .85, inward, GROUND_REACH)
	if face.is_empty() or (face.collider != facility and not facility.is_ancestor_of(face.collider)): return {}
	return _wall_plan(face, true)

func try_facility_step(facility: Node3D, target: Vector3, wall: bool) -> bool:
	if exhausted or state != State.FREE or not _allowed(body.global_position): return false
	if wall:
		var plan := facility_wall_plan(facility, body.global_position, target)
		return not plan.is_empty() and _commit_plan(plan)
	var transfer := plan_facility_mantle(facility, body.global_transform, target)
	return not transfer.is_empty() and _commit_plan(transfer)

func plan_facility_mantle(facility: Node3D, from: Transform3D, target: Vector3) -> Dictionary:
	var rise := target.y - from.origin.y
	if rise < MIN_LEDGE_RISE or rise > MAX_LEDGE: return {}
	var tread := _ray(target + Vector3.UP * .16, target - Vector3.UP * .16)
	if tread.is_empty() or (tread.collider != facility and not facility.is_ancestor_of(tread.collider)): return {}
	if tread.normal.y < cos(body.floor_max_angle): return {}
	var dir := Vector3(target.x - from.origin.x, 0., target.z - from.origin.z).normalized()
	return _plan_transfer(from, {"normal": -dir}, tread.position, tread.position, dir, rise, false)

## Walk straight onto knee-to-hip ledges (0.36m - 0.92m) without pressing Space.
## Reuses the wall contact already reported by move_and_slide() and rejects tall
## walls or overhangs with cheap raycasts before doing any capsule test_move().
func try_auto_step(face: Dictionary, direction: Vector3) -> bool:
	if state != State.FREE or release_on_cooldown() or face.is_empty():
		return false
	var collider: Object = face.collider
	if not _is_traversable_body(collider) or (collider as Node).is_in_group(VAULTABLE_RAIL):
		return false
	var dir := Vector3(direction.x, 0.0, direction.z)
	if dir.length_squared() <= .001:
		return false
	dir = dir.normalized()
	var face_n: Vector3 = face.normal
	var horiz_n := Vector3(face_n.x, 0.0, face_n.z)
	if horiz_n.length_squared() < .001:
		return false
	var inward := -horiz_n.normalized()
	if inward.dot(dir) < .55:
		return false
	var feet := body.global_position
	var cid := collider.get_instance_id()
	if _auto_step_cooldown > 0.0 and cid == _auto_step_fail_id and feet.distance_squared_to(_auto_step_fail_pos) < .06:
		return false
	if not _allowed(feet):
		return false
	# Fast single-ray rejection for tall walls, barrels, crates and overhangs.
	var head_probe := feet + Vector3.UP * (MAX_STEP_UP + .18)
	if not _ray(head_probe, head_probe + inward * .72).is_empty():
		_note_auto_step_fail(feet, cid)
		return false
	var base_edge: Vector3 = face.position
	if absf(face_n.y) > .05:
		var along := face_n.cross(Vector3.UP.cross(face_n)).normalized()
		if along.y > .05:
			var span := (feet.y + MAX_STEP_UP - base_edge.y) / along.y
			if span > 0.0 and not _face(base_edge + along * span - inward * .16, inward, .32).is_empty():
				_note_auto_step_fail(feet, cid)
				return false
			if span > 0.0:
				base_edge += along * minf(span, MAX_STEP_UP)
	var min_floor := cos(body.floor_max_angle)
	for depth: float in [.10, .28]:
		var edge := base_edge + inward * depth
		edge.y = feet.y
		var top := _ray(edge + Vector3.UP * (MAX_STEP_UP + .02), edge + Vector3.UP * .06)
		if top.is_empty() or not _is_traversable_body(top.collider) or top.normal.y < min_floor:
			continue
		var rise: float = top.position.y - feet.y
		if rise < .36 or rise > MAX_STEP_UP + .005:
			continue
		if not _allowed(top.position, false):
			continue
		for land_in: float in [.34, .48]:
			var tread: Vector3 = top.position + inward * land_in
			var support := _ray(tread + Vector3.UP * .42, tread - Vector3.UP * .35)
			if support.is_empty() or support.normal.y < min_floor or support.position.y < top.position.y - .35:
				continue
			# Reject overhangs (e.g. under a drum barrel) with one cheap ray before test_move.
			if not _ray(support.position + Vector3.UP * .15, support.position + Vector3.UP * 1.72).is_empty():
				continue
			var plan := _plan_transfer(body.global_transform, face, top.position, support.position, inward, rise, false, true)
			if not plan.is_empty():
				_auto_step_cooldown = 0.0
				return _commit_plan(plan)
		break
	_note_auto_step_fail(feet, cid)
	return false

func _note_auto_step_fail(feet: Vector3, cid: int) -> void:
	_auto_step_cooldown = .15
	_auto_step_fail_pos = feet
	_auto_step_fail_id = cid

## Proactive ledge catch before a wall contact supplies an inward direction.
func try_air_ledge(direction: Vector3) -> bool:
	return not direction.is_zero_approx() and try_traverse(direction, false, false, true)

## Backwards-compatible wrapper used by ValleyEscort and tests.
func try_vault(inward: Vector3) -> bool:
	return try_traverse(inward, false)

## Backwards-compatible wrapper used by ValleyEscort and tests.
func try_grab(inward: Vector3, rails_only := false) -> bool:
	return try_traverse(inward, not rails_only, rails_only)

func _best_plan_in_direction(dir: Vector3, reach: float, allow_wall: bool, rails_only: bool, airborne: bool) -> Dictionary:
	var faces := _probe_direction_faces(dir, reach, rails_only, airborne)
	if faces.is_empty():
		return {}
	var wall_fallback := {}
	var max_rise := 1.68 if airborne else MAX_LEDGE
	for face in faces:
		var plan := _plan_obstacle(face, max_rise, allow_wall, rails_only, airborne)
		if plan.is_empty():
			continue
		if plan.kind == &"vault" or plan.kind == &"step" or plan.kind == &"mantle":
			return plan
		if wall_fallback.is_empty() and plan.kind == &"wall":
			wall_fallback = plan
	return wall_fallback

func _commit_plan(plan: Dictionary) -> bool:
	var was_free := state == State.FREE
	normal = plan.normal
	_age = 0.0
	if plan.kind == &"wall":
		state = State.WALL
		_phase = 0.0
		_lateral_sign = 1.0
		_stuck_time = 0.0
		figure.set_traversal_action(CLIMB, _phase)
	else:
		_lip = plan.lip
		_landing = plan.landing
		_start = body.global_position
		_brace = plan.brace
		_raised_y = plan.raised_y
		_duration = plan.duration
		_vaulting = plan.kind == &"vault"
		_vault_drop = bool(plan.get("vault_drop", false))
		_vault_inward = plan.get("inward", Vector3.ZERO)
		_stepping = plan.kind == &"step"
		_mantle_stuck_time = 0.0
		state = State.MANTLING
		figure.set_traversal_action(rail_stride if (_vaulting or _stepping) else mantle_pose, 0.0)
	if was_free:
		body.velocity = Vector3.ZERO
		body.floor_snap_length = 0.0
		# Swept moves do not refresh CharacterBody floor flags.
		body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		body.move_and_slide()
	takeoff = Takeoff.NONE
	return true

func _plan_obstacle(face: Dictionary, reach: float, allow_wall: bool, rails_only: bool, airborne: bool) -> Dictionary:
	var feet := body.global_position
	var face_n: Vector3 = face.normal
	var horiz_n := Vector3(face_n.x, 0.0, face_n.z)
	if horiz_n.length_squared() < 0.001:
		return {}
	var inward := -horiz_n.normalized()
	var base_edge: Vector3 = face.position

	# Follow inclined/battered faces upward to locate the actual top edge.
	if absf(face_n.y) > .05:
		var along := face_n.cross(Vector3.UP.cross(face_n)).normalized()
		if along.y > .05:
			var span := (feet.y + reach - base_edge.y) / along.y
			if span > 0.0 and not _face(base_edge + along * span - inward * .16, inward, .32).is_empty():
				# Steep face continues above our mantle reach -> eligible for wall climb only.
				return _wall_plan(face, allow_wall)
			var lo := 0.0
			var hi := maxf(0.0, span)
			for _i in 7:
				var mid := (lo + hi) * .5
				if _face(face.position + along * mid - inward * .16, inward, .32).is_empty():
					hi = mid
				else:
					lo = mid
			base_edge += along * lo

	# Read the crest at several depths so bevels and rounded shoulders can expose their tread.
	var min_rise := .12 if airborne else MIN_LEDGE_RISE
	for depth: float in [.045, .14, .26, .38]:
		var edge := base_edge + inward * depth
		edge.y = feet.y
		var top := _ray(edge + Vector3.UP * (reach + .02), edge + Vector3.UP * .06)
		if top.is_empty() or not _is_traversable_body(top.collider) or top.normal.y < cos(body.floor_max_angle):
			continue
		var rise: float = top.position.y - feet.y
		if rise < min_rise or rise > reach + .005:
			continue
		if top.collider != face.collider:
			# A cap on a separate collider must meet the wall just below its lip.
			var rim: Vector3 = top.position - Vector3.UP * .06 - inward * .24
			if _face(rim, inward, .48).is_empty():
				continue
		if rise <= MAX_VAULT_HEIGHT and (not airborne or rails_only):
			var vault := _try_plan_vault(face, base_edge, top, rise, inward)
			if not vault.is_empty():
				return vault
		if not rails_only:
			var mantle := _try_plan_mantle_top(face, top, rise, inward)
			if not mantle.is_empty():
				return mantle
	var thin_vault := _try_plan_thin_vault(face, base_edge, inward, min_rise)
	if not thin_vault.is_empty():
		return thin_vault
	return _wall_plan(face, allow_wall)

func _wall_plan(face: Dictionary, allow_wall: bool) -> Dictionary:
	if not allow_wall or face.position.y - body.global_position.y < .50 or face.normal.y < -.55:
		return {}
	var horiz_n := Vector3(face.normal.x, 0.0, face.normal.z)
	if horiz_n.length_squared() > 0.001:
		var inward := -horiz_n.normalized()
		var high := Vector3(face.position.x, body.global_position.y + 1.25, face.position.z)
		if _face(high - inward * .28, inward, .86).is_empty():
			return {}
	return {"kind": &"wall", "normal": face.normal, "face": face}

func _try_plan_thin_vault(face: Dictionary, base_edge: Vector3, inward: Vector3, min_rise: float) -> Dictionary:
	var feet := body.global_position
	if not _face(Vector3(base_edge.x, feet.y + MAX_VAULT_HEIGHT + .08, base_edge.z) - inward * .18, inward, .42).is_empty():
		return {}
	var lo := maxf(min_rise, face.position.y - feet.y)
	var hi := MAX_VAULT_HEIGHT + .08
	for _i in 7:
		var mid := (lo + hi) * .5
		if _face(Vector3(base_edge.x, feet.y + mid, base_edge.z) - inward * .18, inward, .42).is_empty():
			hi = mid
		else:
			lo = mid
	var rise := lo
	if rise < min_rise or rise > MAX_VAULT_HEIGHT:
		return {}
	var lip := Vector3(base_edge.x, feet.y + rise, base_edge.z)
	if not _allowed(lip, false):
		return {}
	var probe := Vector3(base_edge.x, lip.y - minf(.20, rise * .5), base_edge.z)
	var far_face := _ray(probe + inward * (MAX_VAULT_THICKNESS + .35), probe - inward * .08)
	if far_face.is_empty() or far_face.collider != face.collider or far_face.normal.dot(inward) < .48:
		return {}
	var thickness: float = (far_face.position - base_edge).dot(inward)
	if thickness < -0.04 or thickness > MAX_VAULT_THICKNESS:
		return {}
	for over: float in [STANDOFF + .24, STANDOFF + .44, STANDOFF + .68]:
		var behind := base_edge + inward * (maxf(0.0, thickness) + over)
		behind.y = lip.y
		var support := _ray(behind + Vector3.UP * .05, behind - Vector3.UP * MAX_VAULT_DROP)
		if support.is_empty() or support.normal.y < cos(body.floor_max_angle):
			continue
		if support.position.y > lip.y - .26:
			continue
		var plan := _plan_transfer(body.global_transform, face, lip, support.position, inward, rise, true)
		if not plan.is_empty():
			return plan
	return {}

func _try_plan_vault(face: Dictionary, base_edge: Vector3, top: Dictionary, rise: float, inward: Vector3) -> Dictionary:
	var probe := Vector3(base_edge.x, top.position.y - minf(.20, rise * .6), base_edge.z)
	var far_face := _ray(probe + inward * (MAX_VAULT_THICKNESS + .35), probe + inward * .02)
	if far_face.is_empty() or far_face.collider != face.collider or far_face.normal.dot(inward) < .48:
		return {}
	var thickness: float = (far_face.position - base_edge).dot(inward)
	if thickness < .03 or thickness > MAX_VAULT_THICKNESS:
		return {}
	var behind: Vector3 = far_face.position + inward * (STANDOFF + .17)
	behind.y = top.position.y
	var support := _ray(behind + Vector3.UP * .05, behind - Vector3.UP * MAX_VAULT_DROP)
	if support.is_empty() or support.normal.y < cos(body.floor_max_angle):
		return {}
	if support.position.y > top.position.y - .26 or not _allowed(top.position):
		return {}
	return _plan_transfer(body.global_transform, face, top.position, support.position, inward, rise, true)

func _try_plan_mantle_top(face: Dictionary, top: Dictionary, rise: float, inward: Vector3) -> Dictionary:
	if not _allowed(top.position, false):
		return {}
	var right := Vector3.UP.cross(inward).normalized()
	for side: float in [0.0, 0.45, -0.45, 0.85, -0.85]:
		for land_in: float in [.32, .46, .22, .60]:
			var tread: Vector3 = top.position + inward * land_in + right * side
			var support := _ray(tread + Vector3.UP * .48, tread - Vector3.UP * .45)
			if support.is_empty() or support.normal.y < cos(body.floor_max_angle):
				continue
			if support.position.y < top.position.y - .35:
				continue
			if not _ray(support.position + Vector3.UP * .15, support.position + Vector3.UP * 1.72).is_empty():
				continue
			var plan := _plan_transfer(body.global_transform, face, top.position + right * (side * 0.5), support.position, inward, rise, false)
			if not plan.is_empty():
				return plan
	return {}

func _plan_transfer(from: Transform3D, face: Dictionary, lip: Vector3, landing: Vector3, inward: Vector3, rise: float, vault: bool, fast_step := false) -> Dictionary:
	if not _allowed(landing):
		return {}
	var step_up := not vault and rise <= MAX_STEP_UP
	var base_raised_y := maxf(landing.y, lip.y) + LANDING_CLEARANCE
	if vault:
		base_raised_y += .22 * rise
	# These are the same segments followed by _mantle_tick. Test the actual player capsule.
	for extra_lift: float in ([0.0] if (vault or fast_step) else [0.0, 0.18]):
		var raised_y := base_raised_y + extra_lift
		for backoff: float in ([0.0] if fast_step else ([0.0, .12] if step_up else [0.0, .12, .24, .36])):
			var back := -inward * backoff
			if backoff > 0.0 and body.test_move(from, back):
				continue
			var brace := from.translated(back)
			var lift := Vector3.UP * (raised_y - brace.origin.y)
			if body.test_move(brace, lift):
				continue
			var raised := brace.translated(lift)
			var cross := Vector3(landing.x - raised.origin.x, 0.0, landing.z - raised.origin.z)
			if body.test_move(raised, cross):
				continue
			if body.test_move(raised.translated(cross), Vector3.UP * (landing.y + LANDING_CLEARANCE - raised_y)):
				continue
			return {
				"kind": &"vault" if vault else (&"step" if step_up else &"mantle"),
				"normal": face.normal,
				"face": face,
				"lip": lip,
				"landing": landing,
				"brace": brace.origin,
				"raised_y": raised_y,
				"duration": (.39 + rise * .13 if vault else (.24 + rise * .14 if step_up else .63 + rise * .24)) + backoff * .55,
				"vault_drop": vault and (lip.y - landing.y) > VAULT_DROP_RELEASE_HEIGHT,
				"inward": inward,
			}
	return {}

func _plan_mantle_from_wall(face: Dictionary, reach: float) -> bool:
	var plan := _plan_obstacle(face, reach, false, false, true)
	return not plan.is_empty() and _commit_plan(plan)

func _sample_wall(at: Vector3, inward: Vector3, right: Vector3) -> Dictionary:
	var primary := _face(at + Vector3.UP * .85 - inward * .14, inward, 1.18)
	if primary.is_empty():
		# Fallback slightly higher/lower on irregular rocks/jars.
		primary = _face(at + Vector3.UP * 1.18 - inward * .14, inward, 1.18)
	if primary.is_empty():
		primary = _face(at + Vector3.UP * .52 - inward * .14, inward, 1.18)
	if primary.is_empty():
		return {}
	# Blend nearby tangent samples to smooth polygonal/curved relic normals without distorting flat planes.
	var n_sum: Vector3 = primary.normal * 2.0
	for offset: Vector3 in [right * .16, -right * .16, Vector3.UP * .36]:
		var extra := _face(at + Vector3.UP * .85 + offset - inward * .14, inward, 1.18)
		if not extra.is_empty() and extra.normal.dot(primary.normal) > .68:
			n_sum += extra.normal
	primary.normal = n_sum.normalized()
	return primary

func _move_on_wall(step: Vector3, wall_normal: Vector3) -> void:
	var rem := step
	var nudged := false
	for _i in 4:
		if rem.length_squared() <= 1e-8:
			break
		var col := body.move_and_collide(rem)
		if col == null:
			break
		var hit_n := col.get_normal()
		var left := col.get_remainder()
		var slid := left.slide(hit_n)
		if not nudged and (hit_n.y < -.20 or slid.length_squared() < left.length_squared() * .30):
			var out_n := Vector3(wall_normal.x, 0.0, wall_normal.z)
			if out_n.length_squared() > .01:
				var nudge := out_n.normalized() * .05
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
	var lateral := axes.x * _lateral_sign
	if absf(lateral) > .15:
		var corner := _face(old + Vector3.UP * .85, right * signf(lateral), STANDOFF + .035)
		if not corner.is_empty() and corner.normal.dot(normal) < .68:
			var next_right := Vector3.UP.cross(corner.normal).normalized()
			# Continue around an inside corner by moving away from the old wall.
			if (next_right * lateral).dot(normal) < 0.0:
				_lateral_sign = -_lateral_sign
				lateral = -lateral
			normal = corner.normal
			right = next_right
	var up := normal.cross(right).normalized()
	var motion := (right * lateral - up * axes.y) * CLIMB_SPEED * delta
	var inward := -Vector3(normal.x, 0.0, normal.z).normalized()

	var next := old + motion
	var face := _sample_wall(next, inward, right)
	if face.is_empty():
		# Smoothly wrap around curved pillars/oil jars when moving laterally along a convex curve.
		if absf(lateral) > .15:
			var turn := signf(lateral) * deg_to_rad(36.0)
			var wrap_in := inward.rotated(Vector3.UP, turn)
			var wrapped := _face(next + Vector3.UP * .85 - wrap_in * .18, wrap_in, 1.05)
			if not wrapped.is_empty() and wrapped.normal.dot(normal) > .55 and wrapped.normal.dot(normal) < .985:
				face = wrapped
	if face.is_empty():
		# An input crossing a sharp flat side edge stops there. A vanished support drops us.
		face = _sample_wall(old, inward, right)
		if face.is_empty():
			release()
			return
		normal = face.normal
		if axes.y < -.05:
			if _plan_mantle_from_wall(face, MAX_LEDGE):
				return
			if _try_shoulder_mantle(old, next, inward):
				return
		motion = Vector3.ZERO
	normal = face.normal
	var surface_distance: float = (old + motion + Vector3.UP * .85 - face.position).dot(normal)
	if axes.y < -.05:
		if _plan_mantle_from_wall(face, 1.56):
			return
		# Check a protruding rim before moving the capsule's head under it.
		var head := old + Vector3.UP * 1.66
		var rim := _face(head - inward * .30, inward, 1.30)
		if not rim.is_empty() and rim.normal.dot(normal) > .45:
			if _plan_mantle_from_wall(rim, 2.02):
				return
			var rim_distance: float = (head + motion - rim.position).dot(normal)
			surface_distance = minf(surface_distance, rim_distance)
	# The vertical capsule touches an incline with its lower hemisphere and
	# an overhang with its upper one. Preserve clearance at that hemisphere.
	var clearance := STANDOFF + maxf(.56 * normal.y, -.59 * normal.y)
	var correction := normal * clampf(clearance - surface_distance, -delta * 3.0, delta * 3.0)
	if _allowed(old + motion + correction):
		_move_on_wall(motion + correction, normal)
	var chest_distance: float = (body.global_position + Vector3.UP * .85 - face.position).dot(normal)
	var offset := (Vector3.UP - up) * .85 + normal * (STANDOFF - chest_distance)
	wall_visual_offset = wall_visual_offset.lerp(offset, 1.0 - exp(-20.0 * delta))
	wall_pitch = lerpf(wall_pitch, asin(clampf(normal.y, -1.0, 1.0)), 1.0 - exp(-20.0 * delta))

	var moved := minf(motion.length(), (body.global_position - old).slide(normal).length())
	if axes.length() > .25 and moved < maxf(.002, motion.length() * .15):
		_stuck_time += delta
		if _stuck_time >= .14 and axes.y < -.15:
			if _plan_mantle_from_wall(face, 2.05) or _try_shoulder_mantle(old, next, inward):
				_stuck_time = 0.0
				return
		if _stuck_time >= .28:
			var out_h := Vector3(normal.x, 0.0, normal.z)
			if out_h.length_squared() > .01:
				var clear_step := out_h.normalized() * .12
				if _allowed(body.global_position + clear_step):
					body.move_and_collide(clear_step)
			_stuck_time = 0.0
	else:
		_stuck_time = 0.0

	if not _spend_travel(moved):
		return
	if axes.y > .05:
		var floor_hit := _ray(body.global_position + Vector3.UP * .10, body.global_position - Vector3.UP * .08)
		if not floor_hit.is_empty() and floor_hit.normal.y >= cos(body.floor_max_angle):
			release(false, true)
			return
	var stride := -1.0 if axes.y > .1 or (absf(axes.y) <= .1 and axes.x < 0) else 1.0
	_phase = fposmod(_phase + stride * moved * CLIMB.length / .88, CLIMB.length)
	figure.set_traversal_action(CLIMB, _phase)
	_probe_limbs(0.0, delta)

func _try_shoulder_mantle(old: Vector3, next: Vector3, inward: Vector3) -> bool:
	# Curved rock / oil jar shoulder flattening into a walkable slope (< 45 deg) ahead.
	var shoulder := _ray(next + Vector3.UP * 1.25 - inward * .12, next + Vector3.UP * .45 + inward * 1.15)
	if shoulder.is_empty() or not _is_traversable_body(shoulder.collider):
		return false
	if shoulder.normal.y < cos(body.floor_max_angle):
		return false
	var rise: float = shoulder.position.y - old.y
	if rise < .10 or rise > MAX_LEDGE:
		return false
	var plan := _plan_transfer(body.global_transform, shoulder, shoulder.position, shoulder.position, inward, rise, false)
	if plan.is_empty():
		return false
	plan.normal = normal
	return _commit_plan(plan)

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
	var goal: Vector3
	if _vaulting:
		var backed_off := not _brace.is_equal_approx(_start)
		var lift_start := .15 if backed_off else 0.0
		goal = _start.lerp(_brace, smoothstep(0.0, .15, t))
		goal = goal.lerp(_landing, smoothstep(.33, .72, t))
		goal.y = lerpf(_start.y, _raised_y, smoothstep(lift_start, .33, t))
		if not _vault_drop:
			goal.y = lerpf(goal.y, _landing.y + LANDING_CLEARANCE, smoothstep(.72, 1.0, t))
	elif _stepping:
		var backed_off := not _brace.is_equal_approx(_start)
		var lift_start := .10 if backed_off else 0.0
		goal = _start.lerp(_brace, smoothstep(0.0, .10, t))
		goal = goal.lerp(_landing, smoothstep(.42, .90, t))
		goal.y = lerpf(_start.y, _raised_y, smoothstep(lift_start, .42, t))
		goal.y = lerpf(goal.y, _landing.y + LANDING_CLEARANCE, smoothstep(.90, 1.0, t))
	else:
		goal = _start.lerp(_brace, smoothstep(0.0, .22, t))
		goal = goal.lerp(_landing, smoothstep(.62, .94, t))
		goal.y = lerpf(_start.y, _raised_y, smoothstep(.22, .62, t))
		goal.y = lerpf(goal.y, _landing.y + LANDING_CLEARANCE, smoothstep(.94, 1.0, t))
	var tread := _ray(_landing + Vector3.UP * .12, _landing - Vector3.UP * .12)
	if not _allowed(goal) or tread.is_empty() or tread.normal.y < cos(body.floor_max_angle):
		release()
		return
	var before := body.global_position
	body.move_and_collide(goal - before)
	if not _stepping and not _spend_travel(body.global_position.distance_to(before)):
		return
	var err := body.global_position.distance_to(goal)
	if err > .24:
		_mantle_stuck_time += delta
		if _mantle_stuck_time > .12:
			release()
			return
	else:
		_mantle_stuck_time = 0.0
	if _vaulting or _stepping:
		figure.set_traversal_action(rail_stride, t * rail_stride.length)
	else:
		figure.set_traversal_action(mantle_pose, t * mantle_pose.length)
		_probe_limbs(t, delta)
	if _vault_drop and t >= .72:
		var drop_dir := _vault_inward
		release(false, true)
		body.velocity = Vector3(drop_dir.x * 1.4, -1.6, drop_dir.z * 1.4)
		return
	if t >= 1.0:
		var landed := body.global_position.distance_to(_landing) < .08
		release(false, landed)
		if landed:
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
				if old.distance_to(grip) < .16 and absf((old - grip).dot(hit.normal)) < .013:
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
