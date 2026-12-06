extends Node3D

signal boot_planted(speed: float)

## +Z faces the direction of travel. The origin is the ground under the boot soles.
const Watcher := preload("res://scripts/valley/watcher/lantern_guard.glb")

const Layer := preload("res://scripts/valley/watcher/WatcherActionLayer.gd")
const GuardPose := preload("res://scripts/valley/watcher/LanternGuardPose.gd")
const Cape := preload("res://scripts/valley/watcher/WatcherCape.gd")
const Footwork := preload("res://scripts/valley/watcher/WatcherFootwork.gd")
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

func _make_vfx_mat(col: Color, energy := 2.0, alpha := 0.9, additive := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m

func _build_crescent_ribbon_mesh(r_outer: float, r_inner: float, arc_rad: float, segs := 28, tilt_y := 0.08) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in segs + 1:
		var t := float(i) / float(segs) # 0 = tail, 1 = blazing blade tip
		var ang := lerpf(-arc_rad, 0.0, t)
		var width_curve := pow(sin(t * PI * 0.85), 0.7) * lerpf(0.12, 1.0, t)
		var ri := lerpf(r_outer, r_inner, width_curve)
		var y_off := sin(t * PI) * tilt_y
		var c := cos(ang)
		var s := sin(ang)
		var v_col := Color(1.0, lerpf(0.55, 0.98, t), lerpf(0.18, 0.85, t), pow(t, 1.35))
		st.set_color(v_col)
		st.add_vertex(Vector3(c * r_outer, y_off, s * r_outer))
		st.set_color(Color(v_col.r, v_col.g * 0.72, v_col.b * 0.45, v_col.a * 0.35))
		st.add_vertex(Vector3(c * ri, y_off - 0.04, s * ri))
	return st.commit()

func spawn_art_vfx(art: StringName, world_pos: Vector3, facing_yaw := 0.0) -> void:
	var root_parent := get_parent()
	if root_parent == null:
		root_parent = self
	var holder := Node3D.new()
	holder.top_level = true
	root_parent.add_child(holder)
	holder.global_position = world_pos
	holder.rotation.y = facing_yaw
	var sparks: Array[Dictionary] = []
	var mats: Array[StandardMaterial3D] = []
	var sub_rings: Array[Node3D] = []
	var light: OmniLight3D = null
	var dur := 0.56
	match art:
		&"whirlwind":
			dur = 0.54
			# 3-layer swept crescent blade ribbons (ivory-white core + blazing gold + ember crimson trail!)
			var ribbon_mat := _make_vfx_mat(Color("#fff2c2"), 2.4, 0.95, true)
			ribbon_mat.vertex_color_use_as_albedo = true
			mats.append(ribbon_mat)
			var ribbon_specs := [
				[2.95, 1.65, PI * 1.65, 0.96, 0.0, 0.14],
				[2.45, 1.35, PI * 1.35, 1.14, PI * 0.65, -0.10],
				[3.20, 2.35, PI * 1.45, 0.76, PI * 1.25, 0.08],
			]
			for spec: Array in ribbon_specs:
				var mi := MeshInstance3D.new()
				mi.mesh = _build_crescent_ribbon_mesh(float(spec[0]), float(spec[1]), float(spec[2]), 30, float(spec[5]))
				mi.material_override = ribbon_mat
				mi.position.y = float(spec[3])
				mi.rotation.y = float(spec[4])
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(mi)
				sub_rings.append(mi)
			# Ground wind-vortex ember ring
			var g_mat := _make_vfx_mat(Color("#ff9b3d"), 1.8, 0.65, true)
			mats.append(g_mat)
			var gr := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 2.65; tm.outer_radius = 2.88; tm.rings = 36; tm.ring_segments = 6
			gr.mesh = tm
			gr.material_override = g_mat
			gr.position.y = 0.14
			gr.scale = Vector3(1.0, 0.15, 1.0)
			gr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(gr)
			# 18 spiraling fiery sparks!
			var sp_mat := _make_vfx_mat(Color("#ffe28a"), 2.6, 0.95, true)
			mats.append(sp_mat)
			var sp_m := BoxMesh.new()
			sp_m.size = Vector3(0.06, 0.06, 0.28)
			for i in 18:
				var a := TAU * float(i) / 18.0
				var smi := MeshInstance3D.new()
				smi.mesh = sp_m
				smi.material_override = sp_mat
				smi.position = Vector3(cos(a) * (1.4 + float(i % 3) * 0.45), 0.55 + float(i % 4) * 0.22, sin(a) * (1.4 + float(i % 3) * 0.45))
				smi.rotation = Vector3(0.0, -a, 0.0)
				smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(smi)
				sparks.append({"node": smi, "vel": Vector3(cos(a) * 3.8, 1.6 + float(i % 3) * 0.8, sin(a) * 3.8), "grav": 2.2, "spin": 8.0})
			light = OmniLight3D.new()
			light.light_color = Color("#ffbe5c")
			light.light_energy = 5.0
			light.omni_range = 8.5
			light.position = Vector3(0.0, 1.2, 0.0)
			holder.add_child(light)

		&"leap_slam":
			dur = 0.64
			# Blazing vertical sword-impact pillar + twin shockwave rings + 10 magma fissure rays + 14 ballistic volcanic shards!
			var core_mat := _make_vfx_mat(Color("#fff0b0"), 2.8, 0.92, true)
			var fire_mat := _make_vfx_mat(Color("#ff5a22"), 2.3, 0.88, true)
			var crack_mat := _make_vfx_mat(Color("#ff9838"), 2.2, 0.95, true)
			mats.append_array([core_mat, fire_mat, crack_mat])
			# Vertical blazing impact pillar
			var pillar := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.35; pm.bottom_radius = 1.05; pm.height = 3.4; pm.radial_segments = 16; pm.cap_top = false; pm.cap_bottom = false
			pillar.mesh = pm
			pillar.material_override = core_mat
			pillar.position.y = 1.7
			pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(pillar)
			sub_rings.append(pillar)
			# Twin concentric shockwaves (bright ivory inner + molten crimson outer)
			for ri in 2:
				var rmi := MeshInstance3D.new()
				var rtm := TorusMesh.new()
				rtm.inner_radius = 0.65 if ri == 0 else 0.95
				rtm.outer_radius = 0.88 if ri == 0 else 1.28
				rtm.rings = 32; rtm.ring_segments = 8
				rmi.mesh = rtm
				rmi.material_override = core_mat if ri == 0 else fire_mat
				rmi.position.y = 0.14 + float(ri) * 0.06
				rmi.scale = Vector3(1.0, 0.22, 1.0)
				rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(rmi)
				sub_rings.append(rmi)
			# 10 glowing jagged ground fissure cracks radiating outward!
			var crack_m := BoxMesh.new()
			crack_m.size = Vector3(0.14, 0.05, 1.85)
			for ci in 10:
				var a := TAU * float(ci) / 10.0 + float(ci % 2) * 0.12
				var cr := MeshInstance3D.new()
				cr.mesh = crack_m
				cr.material_override = crack_mat if (ci % 2 == 0) else fire_mat
				cr.position = Vector3(cos(a) * 1.15, 0.07, sin(a) * 1.15)
				cr.rotation = Vector3(0.0, -a + PI * 0.5, 0.0)
				cr.scale = Vector3(1.0, 1.0, 0.85 + float(ci % 3) * 0.35)
				cr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(cr)
			# 14 erupting ballistic magma shards & flame tongues!
			var sh_m := CylinderMesh.new()
			sh_m.top_radius = 0.015; sh_m.bottom_radius = 0.12; sh_m.height = 0.65; sh_m.radial_segments = 5
			for si in 14:
				var a := TAU * float(si) / 14.0
				var sh := MeshInstance3D.new()
				sh.mesh = sh_m
				sh.material_override = core_mat if (si % 3 == 0) else fire_mat
				sh.position = Vector3(cos(a) * 0.75, 0.28, sin(a) * 0.75)
				sh.rotation = Vector3(sin(a) * 0.5, a, -cos(a) * 0.5)
				sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(sh)
				sparks.append({"node": sh, "vel": Vector3(cos(a) * (3.2 + float(si % 3) * 1.1), 4.6 + float(si % 4) * 1.2, sin(a) * (3.2 + float(si % 3) * 1.1)), "grav": 13.5, "spin": 7.0})
			light = OmniLight3D.new()
			light.light_color = Color("#ff7e32")
			light.light_energy = 7.5
			light.omni_range = 10.5
			light.position = Vector3(0.0, 1.2, 0.0)
			holder.add_child(light)

		&"lantern_nova":
			dur = 0.72
			# Radiant 16-ray golden sunburst corona around raised lantern + ornate sacred ground rune rings + 8 orbiting diamond stars + 24 rising stardust motes!
			var gold_mat := _make_vfx_mat(Color("#ffea98"), 2.4, 0.90, true)
			var white_mat := _make_vfx_mat(Color("#fffaf0"), 2.8, 0.95, true)
			var aura_mat := _make_vfx_mat(Color("#ffd466"), 1.5, 0.18, true)
			mats.append_array([gold_mat, white_mat, aura_mat])
			# 16-ray radiant sunburst corona around the raised lantern (y = 2.05m)!
			var corona := Node3D.new()
			corona.position = Vector3(0.0, 2.05, 0.0)
			holder.add_child(corona)
			var ray_m := CylinderMesh.new()
			ray_m.top_radius = 0.008; ray_m.bottom_radius = 0.075; ray_m.height = 2.6; ray_m.radial_segments = 4
			for ri in 12:
				var a := TAU * float(ri) / 12.0
				var rmi := MeshInstance3D.new()
				rmi.mesh = ray_m
				rmi.material_override = white_mat if (ri % 2 == 0) else gold_mat
				var elev := 0.25 if (ri % 3 == 0) else (-0.15 if (ri % 3 == 1) else 0.0)
				rmi.position = Vector3(cos(a) * 1.2, elev * 0.9, sin(a) * 1.2)
				rmi.rotation = Vector3(sin(a) * (PI * 0.5 - elev), 0.0, -cos(a) * (PI * 0.5 - elev))
				rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				corona.add_child(rmi)
			sub_rings.append(corona)
			# Double ornate sacred ground light rings + 8 diamond stars along perimeter!
			var ground_wave := Node3D.new()
			ground_wave.position.y = 0.16
			holder.add_child(ground_wave)
			for gi in 2:
				var ring_m := TorusMesh.new()
				ring_m.inner_radius = 0.88 if gi == 0 else 0.62
				ring_m.outer_radius = 1.00 if gi == 0 else 0.68
				ring_m.rings = 40; ring_m.ring_segments = 6
				var gmi := MeshInstance3D.new()
				gmi.mesh = ring_m
				gmi.material_override = white_mat if gi == 0 else gold_mat
				gmi.scale = Vector3(1.0, 0.16, 1.0)
				gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ground_wave.add_child(gmi)
			var star_m := BoxMesh.new()
			star_m.size = Vector3(0.18, 0.18, 0.18)
			for si in 8:
				var a := TAU * float(si) / 8.0
				var st := MeshInstance3D.new()
				st.mesh = star_m
				st.material_override = white_mat
				st.position = Vector3(cos(a) * 0.95, 0.12, sin(a) * 0.95)
				st.rotation = Vector3(PI * 0.25, a, PI * 0.25)
				st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ground_wave.add_child(st)
			sub_rings.append(ground_wave)
			# Subtle translucent shimmer dome
			var dome := MeshInstance3D.new()
			var dm := SphereMesh.new()
			dm.radius = 0.95; dm.height = 1.9; dm.radial_segments = 24; dm.rings = 12
			dome.mesh = dm
			dome.material_override = aura_mat
			dome.position.y = 0.95
			dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(dome)
			sub_rings.append(dome)
			# 24 sparkling golden stardust motes drifting outward & upward!
			var mote_m := SphereMesh.new()
			mote_m.radius = 0.055; mote_m.height = 0.11; mote_m.radial_segments = 6; mote_m.rings = 4
			for mi_i in 24:
				var a := TAU * float(mi_i) / 24.0
				var mm := MeshInstance3D.new()
				mm.mesh = mote_m
				mm.material_override = white_mat if (mi_i % 2 == 0) else gold_mat
				mm.position = Vector3(cos(a) * 0.9, 0.4 + float(mi_i % 4) * 0.45, sin(a) * 0.9)
				mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(mm)
				sparks.append({"node": mm, "vel": Vector3(cos(a) * (4.2 + float(mi_i % 3) * 1.4), 1.4 + float(mi_i % 4) * 0.55, sin(a) * (4.2 + float(mi_i % 3) * 1.4)), "grav": -0.8, "spin": 4.0})
			light = OmniLight3D.new()
			light.light_color = Color("#ffefaa")
			light.light_energy = 9.0
			light.omni_range = 15.0
			light.position = Vector3(0.0, 2.05, 0.0)
			holder.add_child(light)
	_art_vfx_nodes.append({
		"node": holder, "mats": mats, "sub_rings": sub_rings, "sparks": sparks,
		"light": light, "kind": art, "age": 0.0, "dur": dur
	})

func _step_art_vfx(delta: float) -> void:
	if _art_vfx_nodes.is_empty():
		return
	var alive: Array[Dictionary] = []
	for v: Dictionary in _art_vfx_nodes:
		var node: Node3D = v.node
		if not is_instance_valid(node):
			continue
		v.age = float(v.age) + delta
		var p := clampf(float(v.age) / maxf(0.05, float(v.dur)), 0.0, 1.0)
		if p >= 1.0:
			node.queue_free()
			continue
		var mats: Array = v.mats
		var sub_rings: Array = v.sub_rings
		var sparks: Array = v.sparks
		var ease_out := 1.0 - pow(1.0 - p, 2.4)
		match v.kind:
			&"whirlwind":
				var s := lerpf(0.68, 1.24, ease_out)
				node.scale = Vector3(s, 1.0, s)
				for ri in sub_rings.size():
					var sr: Node3D = sub_rings[ri]
					if is_instance_valid(sr):
						sr.rotation.y -= delta * (15.5 + float(ri) * 3.5)
				var a := 1.0 - smoothstep(0.48, 1.0, p)
				for m: StandardMaterial3D in mats:
					m.albedo_color.a = a * 0.92
				if is_instance_valid(v.light):
					v.light.light_energy = 5.0 * (1.0 - p)
			&"leap_slam":
				if sub_rings.size() >= 3:
					var pil: Node3D = sub_rings[0]
					if is_instance_valid(pil):
						pil.scale = Vector3(lerpf(1.2, 0.15, p), lerpf(1.0, 1.55, p), lerpf(1.2, 0.15, p))
					var r0: Node3D = sub_rings[1]
					var r1: Node3D = sub_rings[2]
					var sc0 := lerpf(0.7, 3.6, ease_out)
					var sc1 := lerpf(0.6, 3.1, ease_out)
					if is_instance_valid(r0): r0.scale = Vector3(sc0, 0.22, sc0)
					if is_instance_valid(r1): r1.scale = Vector3(sc1, 0.22, sc1)
				var a := 1.0 - smoothstep(0.38, 1.0, p)
				for m: StandardMaterial3D in mats:
					m.albedo_color.a = a * 0.90
				if is_instance_valid(v.light):
					v.light.light_energy = 7.5 * pow(1.0 - p, 1.4)
			&"lantern_nova":
				if sub_rings.size() >= 3:
					var cor: Node3D = sub_rings[0]
					var gw: Node3D = sub_rings[1]
					var dm: Node3D = sub_rings[2]
					if is_instance_valid(cor):
						cor.rotation.y += delta * 3.6
						var cs := lerpf(0.45, 2.2, ease_out)
						cor.scale = Vector3(cs, cs, cs)
					if is_instance_valid(gw):
						gw.rotation.y -= delta * 2.2
						var gs := lerpf(0.6, 5.8, ease_out)
						gw.scale = Vector3(gs, 1.0, gs)
					if is_instance_valid(dm):
						var ds := lerpf(0.55, 5.6, ease_out)
						dm.scale = Vector3(ds, lerpf(0.8, 2.1, ease_out), ds)
				var a := 1.0 - smoothstep(0.30, 1.0, p)
				for mi in mats.size():
					var m: StandardMaterial3D = mats[mi]
					m.albedo_color.a = a * (0.16 if mi == 2 else 0.90)
				if is_instance_valid(v.light):
					v.light.light_energy = 9.0 * pow(1.0 - p, 1.3)
		for sp: Dictionary in sparks:
			var sn: Node3D = sp.node
			if is_instance_valid(sn):
				var vel: Vector3 = sp.vel
				vel.y -= float(sp.grav) * delta
				sp.vel = vel
				sn.position += vel * delta
				sn.rotation.y += float(sp.spin) * delta
				sn.scale = Vector3.ONE * maxf(0.05, 1.0 - p * 0.85)
		alive.append(v)
	_art_vfx_nodes = alive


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
	_step_art_vfx(delta)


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
