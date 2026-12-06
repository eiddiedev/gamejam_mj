extends Node3D

signal boot_planted(speed: float)

## +Z faces the direction of travel. The origin is the ground under the boot soles.
const Watcher := preload("res://scripts/valley/watcher/lantern_guard.glb")

const Layer := preload("res://scripts/valley/watcher/WatcherActionLayer.gd")
const GuardPose := preload("res://scripts/valley/watcher/LanternGuardPose.gd")
const Cape := preload("res://scripts/valley/watcher/WatcherCape.gd")
const Footwork := preload("res://scripts/valley/watcher/WatcherFootwork.gd")
const CombatArtVFX := preload("res://scripts/valley/look/VigilCombatArtVFX.gd")
const GUARD_STRIDES := preload("res://scripts/valley/watcher/lantern_strides.res")
const STRIDES := preload("res://scripts/valley/watcher/directional_strides.res")
# In this rig +X is the left hand and +Z is forward.
const STRIDE_SUFFIX := ["Forward", "ForwardLeft", "Left", "BackLeft", "Back", "BackRight", "Right", "ForwardRight"]
const CUTS := [&"LightAttack1", &"LightAttack2", &"LightAttack3"]
const MAX_TORSO_YAW := deg_to_rad(72.0)

var model_scene: PackedScene = Watcher
var _body_meshes: Array[MeshInstance3D] = []
var _hurt_surfaces: Array[Dictionary] = []
var _hurt_tween: Tween
var _player: AnimationPlayer
var skeleton: Skeleton3D
var cape: Cape
var sword: MeshInstance3D
var hand_lantern: MeshInstance3D
var wick: OmniLight3D
var _lantern_glass: BaseMaterial3D
var in_combat := false
var layer: Layer
var footwork := preload("res://scripts/valley/watcher/WatcherFootwork.gd").new()
var pose := preload("res://scripts/valley/watcher/WatcherPose.gd").new()
var _traversal_clip: Animation
var _traversal_time := 0.0
var _support_fraction := 0.0
var _stride_changed := false
var reading_map := false
var pickup_left := 0.0
var look_direction := Vector2.ZERO
var work_time := -1.0
var relic_charge := -1.0
var relic_swing_left := 0.0
var relic_swing_duration := 0.52
var relic_swing_tool: StringName = &"hammer"
var lantern_focus := false
var combat_art: StringName = &""
var combat_art_left := 0.0
var combat_art_duration := 0.56
var _art_vfx_nodes: Array[Dictionary] = []
var _fight: PlayerCombat
var _map_age := 0.0
var _fall_age := 0.0
var _stow_age := 0.0
var _grip: BoneAttachment3D
var _chart: MeshInstance3D
var _hammer: Node3D
var _clip: StringName = &"Idle"
var _speed := 0.0
var _gait: StringName = &"Idle"
var _sector := 0
var _previous_distance := 0.0
var _distance := 0.0
var _presented_distance := 0.0
var _cycle_distance := 0.0
var _stag_touch_target := Vector3.ZERO
var _stag_touch_weight := 0.0
var _departure_subject: Node3D
var _reply_gesture := ""
var _departure_focus := Vector3.ZERO
var _departure_remaining := 0.0
var _departure_duration := 0.0
var _departure_hand: StringName = &""
var _departure_world_target := Vector3.ZERO


func _ready() -> void:
	var model := model_scene.instantiate() as Node3D
	model.name = "FieldWatcher"
	add_child(model)
	# Only tint the imported body. Hand tools and NPCs have their own materials.
	_body_meshes.assign(model.find_children("*", "MeshInstance3D", true, false))
	_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not _player:
		push_error("The field watcher requires its imported walk cycles.")
		return
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	layer = GuardPose.new() if model_scene == Watcher else Layer.new()
	_player.add_animation_library(&"Actions", Layer.Clips)
	_player.add_animation_library(&"Strides", GUARD_STRIDES if model_scene == Watcher else STRIDES)
	for clip in [&"Idle", &"Walk", &"Run"]:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_player.play(_clip)
	skeleton = model.find_child("*Skeleton*", true, false) as Skeleton3D
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	skeleton.add_child(footwork)
	skeleton.add_child(layer)
	pose.layer = layer
	pose.footwork = footwork
	skeleton.add_child(pose)
	if model_scene == Watcher:
		skeleton.add_child(preload("res://scripts/valley/watcher/TripoMotion.gd").new())
		cape = Cape.new()
		skeleton.add_child(cape)
	_grip = skeleton.get_node_or_null("Hand_R") as BoneAttachment3D
	if _grip:
		sword = _grip.get_node("KnightSword") as MeshInstance3D
		_body_meshes.erase(sword)
		sword.hide()
	else:
		# The deserter uses the original rig, which has no weapon socket.
		_grip = BoneAttachment3D.new()
		_grip.bone_name = "Hand.R"
		skeleton.add_child(_grip)
	var tools := preload("res://scenes/entities/WatcherHandTools.tscn").instantiate()
	_grip.add_child(tools)
	_chart = tools.get_node("Atlas")
	_hammer = tools.get_node("Hammer")
	if skeleton and skeleton.find_bone("Lamp") >= 0:
		var socket := BoneAttachment3D.new()
		socket.name = "MovingLampLight"
		skeleton.add_child(socket)
		socket.bone_name = "Lamp"
		wick = OmniLight3D.new()
		wick.name = "Wick"
		wick.light_color = Color("#ffb46a")
		wick.light_energy = .62
		wick.omni_range = 1.65
		wick.omni_attenuation = .55
		wick.light_specular = .08
		wick.position.y = .255 if model_scene == Watcher else .124
		wick.visible = model_scene != Watcher
		socket.add_child(wick)
		if model_scene == Watcher:
			var body := model.find_child("LanternGuard", true, false) as MeshInstance3D
			_lantern_glass = body.get_active_material(0).duplicate() as BaseMaterial3D
			_lantern_glass.emission_enabled = true
			_lantern_glass.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			_lantern_glass.emission_texture = preload("res://scripts/valley/watcher/lantern_glass.png")
			_lantern_glass.emission = wick.light_color
			_lantern_glass.emission_energy_multiplier = 2.4
			body.set_surface_override_material(0, _lantern_glass)
			hand_lantern = model.find_child("HandLantern", true, false) as MeshInstance3D
			hand_lantern.set_surface_override_material(0, _lantern_glass)
			hand_lantern.hide()


func flash_injury() -> void:
	if _hurt_surfaces.is_empty():
		# Opaque surfaces also appear in the camera's reveal through foreground trees.
		for piece in _body_meshes:
			for index in piece.mesh.get_surface_count():
				var base := piece.get_active_material(index) as BaseMaterial3D
				if base:
					var red := base.duplicate() as BaseMaterial3D
					if base == _lantern_glass:
						red.emission_texture = null
						red.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
					red.emission_enabled = true
					red.emission_energy_multiplier = 1.0
					_hurt_surfaces.append({"piece":piece, "index":index, "base":base, "red":red,
						"original":piece.get_surface_override_material(index)})
	if _hurt_tween:
		_hurt_tween.kill()
	for surface in _hurt_surfaces:
		surface.piece.set_surface_override_material(surface.index, surface.red)
	_tint_injury(1.0)
	_hurt_tween = create_tween()
	_hurt_tween.tween_method(_tint_injury, 1.0, 0.0, .16).set_delay(.055)
	_hurt_tween.tween_callback(func() -> void:
		for surface in _hurt_surfaces:
			surface.piece.set_surface_override_material(surface.index, surface.original))


func _tint_injury(strength: float) -> void:
	for surface in _hurt_surfaces:
		var base: BaseMaterial3D = surface.base
		var red: BaseMaterial3D = surface.red
		var light := base.emission * base.emission_energy_multiplier if base.emission_enabled and base != _lantern_glass else Color.BLACK
		red.albedo_color = base.albedo_color.lerp(Color("#ed3438"), strength * .92)
		red.emission = light.lerp(Color("#a62b2a"), strength)


func set_swimming(active: bool, speed_ratio: float, hold_lantern := false) -> void:
	if active:
		_clear_departure()
	pose.swimming = active
	pose.swim_speed = speed_ratio
	pose.swim_hold_lantern = hold_lantern

func animate_walk(distance_m: float, delta: float, depth := 0.0, local_direction := Vector2.DOWN, stopping := false, motion_yaw := NAN) -> void:
	if not _player or delta <= 0.0:
		return
	var yaw := rotation.y if is_nan(motion_yaw) else motion_yaw
	var velocity := local_direction.normalized().rotated(-yaw) * (distance_m / delta)
	pose.dynamics.motion(velocity, yaw, delta)
	_previous_distance = _distance
	_distance += absf(distance_m)
	_speed = lerpf(_speed, absf(distance_m) / delta, 1.0 - exp(-13.0 * delta))
	if layer is GuardPose:
		(layer as GuardPose).travel_speed = _speed
	var previous_sector := _sector
	var was_idle := _gait == &"Idle"
	if _speed < .10 or (stopping and distance_m < .0001):
		_gait = &"Idle"
	elif depth > (.09 if _gait == &"Wade" else .14):
		_gait = &"Wade"
	# Both thresholds sit above the normal 4.25 m/s travel speed so that
	# releasing sprint returns to the walking cycle while still moving.
	elif _speed > 4.65 or (_gait == &"Run" and _speed >= 4.4):
		_gait = &"Run"
	elif model_scene == Watcher and _speed < (1.9 if _gait == &"Step" else 1.55):
		_gait = &"Step"
	else:
		_gait = &"Walk"

	var next := _gait
	if _gait != &"Idle":
		if not local_direction.is_zero_approx():
			var angle := atan2(local_direction.x, local_direction.y)
			# Give sector boundaries a small dead band when sliding along walls.
			if was_idle or absf(angle_difference(_sector * PI / 4.0, angle)) > deg_to_rad(26.0):
				_sector = posmod(roundi(angle / (PI / 4.0)), 8)
		next = StringName("Strides/%s%s" % [_gait, STRIDE_SUFFIX[_sector]])
	if next != _clip:
		if _cycle_distance > 0.0 and next == &"Idle":
			footwork.collect(_player.current_animation_position / _player.current_animation_length)
		elif next != &"Idle":
			footwork.resume_travel()
		var reversed := _cycle_distance > 0.0 and next != &"Idle" and absi(previous_sector - _sector) == 4
		# Leave idle with the supporting boot under the hip, midway through
		# stance. The first world anchor then matches the foot that is on the ground.
		var stride_phase := .25 if was_idle and model_scene == Watcher else 0.0
		if _clip != &"Idle" and next != &"Idle":
			stride_phase = _player.current_animation_position / _player.current_animation_length
		if reversed:
			# The same boot stays down at the same offset in the mirrored cycle.
			var braking_distance := _previous_distance - _presented_distance
			stride_phase = fposmod(.5 - stride_phase - 2.0 * braking_distance / _cycle_distance, 1.0)
		_stride_changed = true
		skeleton.reset_bone_poses()
		_player.play(next, 0.0)
		if stride_phase > 0.0:
			_player.seek(stride_phase * _player.get_animation(next).length, true)
		_clip = next
		var clip := _player.get_animation(next)
		_cycle_distance = float(clip.get_meta(&"cycle_distance_m", 0.0))
		_support_fraction = float(clip.get_meta(&"support_fraction", 0.0))
		footwork.ankle_centers = clip.get_meta(&"ankle_centers", PackedVector3Array())
	if _cycle_distance > 0.0:
		if not local_direction.is_zero_approx():
			footwork.steer(angle_difference(_sector * PI / 4.0, atan2(local_direction.x, local_direction.y)))
		return
	footwork.steer(0.0)
	_player.speed_scale = 1.0


## A retargeted sparse or full-body clip sampled on the traversal controller's clock.
## Pass null to release back to normal locomotion and actions.
func set_traversal_action(clip: Animation, time := 0.0) -> void:
	if clip:
		_clear_departure()
	_traversal_clip = clip
	_traversal_time = time


func set_limb_target(tip: StringName, world_pose: Transform3D, weight := 1.0) -> void:
	pose.set_limb_target(tip, world_pose, weight)


## A quiet, non-combat greeting used by the pale stag encounter.  The target is
## the bridge of the animal's nose, measured in world space.  The encounter
## drives the weight through its approach, contact and release phases.
func set_stag_touch(target_world: Vector3, weight: float) -> void:
	_stag_touch_target = target_world
	_stag_touch_weight = clampf(weight, 0.0, 1.0)
	if _stag_touch_weight > 0.0:
		pickup_left = 0.0
		work_time = -1.0
	else:
		# Releasing only happens when the encounter explicitly ends.  Do not clear
		# this endpoint every ordinary frame, because climbing owns hand IK too.
		set_limb_target(&"Hand.L", Transform3D.IDENTITY, 0.0)


## Track a departing creature, then wave with the hand free of the lantern.
## The focus is stored in subject-local space so it follows flying creatures.
func watch_departure(subject: Node3D, local_focus: Vector3, duration: float, reply_gesture := "") -> void:
	if not is_instance_valid(subject) or duration <= 0.0:
		_clear_departure()
		return
	if _departure_subject != subject or _departure_remaining <= 0.0:
		_departure_subject = subject
		_departure_duration = duration
		_departure_remaining = duration
	_reply_gesture = reply_gesture
	_departure_focus = local_focus


func _clear_departure() -> void:
	if not _departure_hand.is_empty():
		set_limb_target(_departure_hand, Transform3D.IDENTITY, 0.0)
	_departure_hand = &""
	_reply_gesture = ""
	_departure_subject = null
	_departure_remaining = 0.0
	_departure_duration = 0.0
	_departure_world_target = Vector3.ZERO


func reset_motion() -> void:
	if not _player:
		return
	_stag_touch_weight = 0.0
	_clear_departure()
	pose.set_limb_target(&"Hand.L", Transform3D.IDENTITY, 0.0)
	pose.reset()
	_stride_changed = false
	_traversal_clip = null
	relic_charge = -1.0
	relic_swing_left = 0.0
	lantern_focus = false
	combat_art = &""
	combat_art_left = 0.0
	for v: Dictionary in _art_vfx_nodes:
		if is_instance_valid(v.node):
			v.node.queue_free()
	_art_vfx_nodes.clear()
	_speed = 0.0
	if layer is GuardPose:
		(layer as GuardPose).travel_speed = 0.0
	_gait = &"Idle"
	_clip = &"Idle"
	_cycle_distance = 0.0
	_support_fraction = 0.0
	_previous_distance = 0.0
	_distance = 0.0
	_presented_distance = 0.0
	_player.play(_clip, 0.0)
	_player.speed_scale = 1.0
	skeleton.reset_bone_poses()
	_player.seek(0.0, true)
	if cape:
		cape.reset_motion()


func trigger_combat_art(art: StringName, duration := 0.56) -> void:
	_clear_departure()
	combat_art = art
	combat_art_duration = maxf(0.25, duration)
	combat_art_left = combat_art_duration
	pose.combat_art = art
	pose.combat_art_phase = 0.0

func spawn_art_vfx(art: StringName, world_pos: Vector3, facing_yaw := 0.0) -> void:
	var root_parent: Node3D = get_parent() as Node3D
	if root_parent == null:
		root_parent = self
	_art_vfx_nodes.append(CombatArtVFX.spawn(root_parent, art, world_pos, facing_yaw))

func _step_art_vfx(delta: float) -> void:
	if _art_vfx_nodes.is_empty():
		return
	_art_vfx_nodes = CombatArtVFX.step(_art_vfx_nodes, delta)


func trigger_relic_swing(tool_kind: StringName = &"hammer", duration := 0.52) -> void:
	_clear_departure()
	relic_swing_tool = tool_kind
	relic_swing_duration = maxf(0.25, duration)
	relic_swing_left = relic_swing_duration
	relic_charge = -1.0
	pickup_left = 0.0

func set_battle_pose(night: bool, fight: Node2D) -> void:
	if night:
		_clear_departure()
	if in_combat != night:
		pickup_left = 0.0
	in_combat = night
	_fight = fight.player_sys
	wick.visible = (fight.battle.lantern_on or lantern_focus) and fight.battle.oil > 0.
	if _lantern_glass:
		_lantern_glass.emission = wick.light_color if wick.visible else Color.BLACK
	look_direction = fight.battle.aim

func set_lantern_lit(lit: bool) -> void:
	if not wick:
		return
	wick.visible = lit
	wick.light_energy = 1.5 if lantern_focus else .62
	wick.omni_range = 3.4 if lantern_focus else 1.65
	if _lantern_glass:
		_lantern_glass.emission = wick.light_color if lit else Color.BLACK

func using_sword_hand() -> bool:
	return in_combat and _fight != null and (_fight.strike_clock >= 0.0 or _fight.charge_started)


# Strike and sprint display the same direction as their gameplay motion.
func action_bearing() -> Vector2:
	if reading_map or not _fight:
		return Vector2.ZERO
	if in_combat:
		if _fight.dash_travel > 0.0:
			return _fight.dash_direction
		if _fight.strike_clock >= 0.0:
			return _fight.strike_facing
		if _fight.charge_started:
			return look_direction
	return Vector2.ZERO


# A sideward glance leaves the feet travelling forward. Looking farther back
# turns the pelvis and calls for a backstep instead of twisting the spine 180°.
func walking_twist(travel_yaw: float) -> float:
	var aim_yaw := atan2(look_direction.x, look_direction.y)
	var offset := angle_difference(travel_yaw, aim_yaw)
	var front := clampf(offset, -MAX_TORSO_YAW, MAX_TORSO_YAW)
	var back := clampf(angle_difference(travel_yaw + PI, aim_yaw), -MAX_TORSO_YAW, MAX_TORSO_YAW)
	return lerpf(front, back, smoothstep(deg_to_rad(92.0), deg_to_rad(135.0), absf(offset)))


func present_pose(delta: float, in_place_velocity := Vector3.INF) -> void:
	if layer is GuardPose:
		layer.carrying_lantern = in_combat or wick.visible
		hand_lantern.visible = layer.carrying_lantern
	var previous_action := layer.clip
	_select_action(delta)
	_present_stag_touch()
	_present_departure(delta)
	pose.transition = _stride_changed or previous_action != layer.clip
	_stride_changed = false
	var paused_on_contact := in_combat and _fight != null and _fight.hit_pause > 0.0 and not reading_map
	var recoil := 0.0
	if paused_on_contact and not Engine.get_meta("vigil_original_feedback", false):
		recoil = 0.145 if _fight.strike_heavy or _fight.combo == 3 else 0.075
	layer.arm_recoil = move_toward(layer.arm_recoil, recoil, delta * (10.0 if paused_on_contact else 2.0))
	# Interpolate between the same physics ticks as the rendered body. This
	# makes contact distance independent of render FPS and speed modifiers.
	var distance := lerpf(_previous_distance, _distance, Engine.get_physics_interpolation_fraction())
	if _cycle_distance > 0.0 and delta > 0.0:
		var meters := maxf(0.0, distance - _presented_distance)
		_player.speed_scale = meters * _player.current_animation_length / (_cycle_distance * delta)
	_presented_distance = distance
	var motion_delta := 0.0 if paused_on_contact else delta
	var phase_before := _player.current_animation_position / _player.current_animation_length if _cycle_distance > 0. else 0.
	_player.advance(motion_delta)
	pose.supports = 0
	if _cycle_distance > 0.0:
		var phase := _player.current_animation_position / _player.current_animation_length
		# Each half cycle starts a new stance. Compare phases across this advance
		# only, so a direction-change seek cannot produce a second heel strike.
		var heel_phase := .25 - _support_fraction * .5
		if fposmod(phase - heel_phase, .5) < fposmod(phase - phase_before, 1.) and not (in_combat and _fight and _fight.dash_travel > 0.):
			boot_planted.emit(_speed)
		for i in 2:
			if absf(fposmod(phase + i * .5, 1.0) - .25) < _support_fraction * .5:
				pose.supports |= 1 << i
	if cape:
		cape.drive(motion_delta, in_place_velocity)
	skeleton.advance(motion_delta)
	# Resolve the hand socket before this frame's blade trail samples it.
	skeleton.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	_present_departure_look()
	var hammer_swing := relic_swing_left > 0.0 and relic_swing_tool == &"hammer"
	var sword_swing := (relic_swing_left > 0.0 and relic_swing_tool == &"sword") or (combat_art_left > 0.0 and combat_art in [&"whirlwind", &"leap_slam"])
	_hammer.visible = layer.action in [&"RepairStart", &"Repair", &"RepairEnd"] or relic_charge >= 0.0 or hammer_swing
	if sword:
		sword.visible = (in_combat or sword_swing) and layer.action != &"ReadAtlas" and not _hammer.visible
	_chart.visible = layer.action == &"ReadAtlas" and layer.sample_time > .12
	if wick:
		var target_e := 1.5 if lantern_focus else .62
		var target_r := 3.4 if lantern_focus else 1.65
		wick.light_energy = lerpf(wick.light_energy, target_e, 1.0 - exp(-10.0 * delta))
		wick.omni_range = lerpf(wick.omni_range, target_r, 1.0 - exp(-10.0 * delta))
		if _lantern_glass:
			_lantern_glass.emission = wick.light_color if wick.visible else Color.BLACK


func _present_stag_touch() -> void:
	if _stag_touch_weight <= 0.0:
		return
	# Use the empty left hand. The daytime stag encounter has no lantern or sword
	# in that hand, and the target lies at the soft bridge above the stag's nose.
	set_limb_target(&"Hand.L", Transform3D(Basis.IDENTITY, _stag_touch_target), _stag_touch_weight)


func _present_departure(delta: float) -> void:
	if _departure_remaining <= 0.0:
		return
	# Modal pages set the owning Walker's reading_atlas flag, while the atlas
	# itself sets reading_map.  Either one returns the body to normal control.
	var walker_reading := is_instance_valid(get_parent()) and bool(get_parent().get("reading_atlas"))
	if not is_instance_valid(_departure_subject) or in_combat or reading_map or walker_reading or _traversal_clip or relic_swing_left > 0.0 or relic_charge >= 0.0 or work_time >= 0.0 or pickup_left > 0.0 or _stag_touch_weight > 0.0 or pose.swimming:
		_clear_departure()
		return
	_departure_remaining = maxf(0.0, _departure_remaining - delta)
	if _departure_remaining <= 0.0:
		_clear_departure()
		return
	_departure_world_target = _departure_subject.to_global(_departure_focus)
	var progress := 1.0 - _departure_remaining / _departure_duration
	var wave_weight := smoothstep(0.36, 0.56, progress) * (1.0 - smoothstep(0.90, 1.0, progress))
	if wave_weight <= 0.001:
		return
	var next_hand: StringName = &"Hand.R" if wick and wick.visible else &"Hand.L"
	if not _departure_hand.is_empty() and _departure_hand != next_hand:
		# A lantern state change switches the free hand. Release the former IK
		# target first so it cannot retain a raised-arm pose.
		set_limb_target(_departure_hand, Transform3D.IDENTITY, 0.0)
	_departure_hand = next_hand
	var arm_name := &"Arm.R" if _departure_hand == &"Hand.R" else &"Arm.L"
	var arm := skeleton.find_bone(arm_name)
	if arm < 0:
		_clear_departure()
		return
	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(arm).origin)
	var rig_basis := skeleton.global_transform.basis.orthonormalized()
	var side := -1.0 if _departure_hand == &"Hand.R" else 1.0
	var waggle := sin(progress * TAU * 3.0)
	var target := shoulder + rig_basis.x.normalized() * side * (.20 + .06 * waggle) + Vector3.UP * (.30 + .10 * waggle) + rig_basis.z.normalized() * .15
	var across := rig_basis.x * side
	var forward := rig_basis.z
	match _reply_gesture:
		"bell": # Reach forward to pass the bell.
			target = shoulder + forward * .44 - Vector3.UP * .16
		"hearth": # Accept the bowl, then bring it up for a sip.
			target = shoulder + forward * lerpf(.43, .18, progress) - across * .15 + Vector3.UP * lerpf(-.30, .15, progress)
		"crystals": # Return the apprentice's wave after the path is cleared.
			target = shoulder + forward * .20 + across * .22 + Vector3.UP * (.22 + .11 * waggle)
		"pilings":
			target = shoulder + forward * .48 - Vector3.UP * .10
		"mud_tags": # Answer the veteran with a salute at the brow.
			target = shoulder - across * .12 + forward * .16 + Vector3.UP * .27
	set_limb_target(_departure_hand, Transform3D(Basis.IDENTITY, target), wave_weight)


func _present_departure_look() -> void:
	if _departure_remaining <= 0.0 or _departure_world_target == Vector3.ZERO:
		return
	var neck := skeleton.find_bone("Neck")
	var head := skeleton.find_bone("Head")
	if head < 0:
		return
	var head_pos := skeleton.to_global(skeleton.get_bone_global_pose(head).origin)
	var to_subject := _departure_world_target - head_pos
	var flat := Vector2(to_subject.x, to_subject.z)
	if flat.length_squared() < .001:
		return
	var body_forward := skeleton.global_transform.basis.z.normalized()
	var body_yaw := atan2(body_forward.x, body_forward.z)
	var target_yaw := atan2(flat.x, flat.y)
	var twist := clampf(angle_difference(body_yaw, target_yaw), -deg_to_rad(60.0), deg_to_rad(60.0))
	var elapsed := _departure_duration - _departure_remaining
	var scan := sin(elapsed * 7.0) * deg_to_rad(6.0)
	var elevation := clampf(atan2(to_subject.y, flat.length()), -deg_to_rad(12.0), deg_to_rad(24.0))
	var up_turn := Basis(Vector3.UP, twist)
	var up_pitch := Basis(skeleton.global_transform.basis.x.normalized(), -elevation)
	if neck >= 0:
		var neck_pose := skeleton.get_bone_global_pose(neck)
		Footwork.set_bone_basis(skeleton, neck, (up_pitch * Basis(Vector3.UP, twist * .32 + scan * .35) * neck_pose.basis).orthonormalized())
	var head_pose := skeleton.get_bone_global_pose(head)
	Footwork.set_bone_basis(skeleton, head, (up_pitch * up_turn * Basis(Vector3.UP, scan * .65) * head_pose.basis).orthonormalized())


func _select_action(delta: float) -> void:
	_step_art_vfx(delta)
	_map_age = move_toward(_map_age, .32 if reading_map else 0.0, delta)
	if _fight and _fight.player_hp <= 0.0:
		_fall_age += delta
		layer.sample(&"Fall", _fall_age)
		return
	_fall_age = 0.0
	if reading_map:
		pickup_left = 0.0
		layer.sample(&"ReadAtlas", _map_age)
		return
	if in_combat and _fight.recovery_left > 0.0:
		layer.sample(&"Recover", PlayerCombat.RECOVERY_TIME - _fight.recovery_left)
	elif in_combat and _fight.strike_clock >= 0.0:
		var cut: StringName = &"HeavyAttack" if _fight.strike_heavy else CUTS[clampi(_fight.combo - 1, 0, 2)]
		layer.sample(cut, _strike_phase(_fight))
	elif in_combat and _fight.injury > PlayerCombat.INJURY_TIME - .22:
		layer.sample(&"Hurt", PlayerCombat.INJURY_TIME - _fight.injury)
	elif in_combat and _fight.charge_started and _fight.dash_travel <= 0.0:
		layer.sample(&"Charge", _fight.charge_seconds)
	elif _traversal_clip:
		layer.sample_clip(_traversal_clip.resource_name, _traversal_clip, _traversal_time)
	elif relic_swing_left > 0.0:
		var phase := clampf(1.0 - relic_swing_left / maxf(0.1, relic_swing_duration), 0.0, 1.0)
		layer.sample(&"HeavyAttack", phase)
	elif relic_charge >= 0.0:
		layer.sample(&"Charge", minf(0.95, relic_charge))
	elif work_time >= 0.0:
		pickup_left = 0.0
		_stow_age = 0.0
		if work_time < .22:
			layer.sample(&"RepairStart", work_time)
		else:
			layer.sample(&"Repair", fmod(work_time, .54))
	elif lantern_focus:
		layer.sample(&"GuardLit", 0.0)
	elif pickup_left > 0.0:
		layer.sample(&"Pickup", .44 - pickup_left)
	elif layer.action in [&"RepairStart", &"Repair", &"RepairEnd"] and _stow_age < .18:
		_stow_age += delta
		layer.sample(&"RepairEnd", _stow_age)
	elif _map_age > 0.0 and layer.action == &"ReadAtlas":
		layer.sample(&"ReadAtlas", _map_age)
	elif in_combat:
		layer.sample(&"GuardLit" if wick.visible else &"Guard", 0.0)
	else:
		layer.sample(&"", 0.0)
	pickup_left = maxf(0.0, pickup_left - delta)
	relic_swing_left = maxf(0.0, relic_swing_left - delta)
	if combat_art_left > 0.0:
		combat_art_left = maxf(0.0, combat_art_left - delta)
		pose.combat_art = combat_art
		pose.combat_art_phase = clampf(1.0 - combat_art_left / maxf(0.1, combat_art_duration), 0.0, 1.0)
		if sword and combat_art in [&"whirlwind", &"leap_slam"]:
			sword.show()
		if combat_art_left <= 0.0:
			combat_art = &""
			pose.combat_art = &""
			pose.combat_art_phase = 0.0


# The four authored intervals meet at wind-up, contact, follow-through
# and recovery. Sampling the gameplay clock also holds the blade on hit-stop.
func _strike_phase(combat: PlayerCombat) -> float:
	var age := combat.strike_clock
	var timing := combat.strike_timing
	var contact := combat.strike_contact_time()
	if age <= timing.x:
		return .30 * age / timing.x
	if age <= contact:
		return lerpf(.30, .50, inverse_lerp(timing.x, contact, age))
	var release_end := timing.x + timing.y
	if age <= release_end:
		return lerpf(.50, .67, inverse_lerp(contact, release_end, age))
	return lerpf(.67, 1.0, inverse_lerp(release_end, combat.strike_total, age))
