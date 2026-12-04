extends Node3D

const Specials := preload("res://scripts/valley/VigilSpecialMaterials.gd")
const LABEL_FONT: Font = preload("res://heading.tres")

const FOLLOW_HEIGHT := 1.42
const ATTACK_RANGE_M := 15.5
const ATTACK_COOLDOWN := 1.35
const BASE_DAMAGE := 18.0
const BOLT_SPEED_M := 21.0

var rig: Node3D
var head_flame: MeshInstance3D
var flame_tip: MeshInstance3D
var left_hand: MeshInstance3D
var right_hand: MeshInstance3D
var scallops: Array[MeshInstance3D] = []
var body_mat := StandardMaterial3D.new()
var flame_mat := StandardMaterial3D.new()
var cheek_mat := StandardMaterial3D.new()
var glow_light := OmniLight3D.new()
var badge: Label3D

var active_skin_id := "default"
var phase := 0.0
var twirl_left := 0.0
var twirl_cooldown := 5.5
var cast_anim := 0.0
var attack_cooldown := 0.0
var velocity := Vector3.ZERO
var bolts: Array[Dictionary] = []
var bolt_root: Node3D

func _ready() -> void:
	name = "VigilGhostCompanion"
	_build_visual()
	badge = Label3D.new()
	badge.font = LABEL_FONT
	badge.font_size = 24
	badge.pixel_size = 0.0075
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.no_depth_test = true
	badge.modulate = Color("#ffe7a8")
	badge.outline_modulate = Color("#131c1a")
	badge.outline_size = 8
	badge.position = Vector3(0.0, 1.08, 0.0)
	badge.visible = false
	add_child(badge)
	bolt_root = Node3D.new()
	bolt_root.name = "GhostBolts"
	bolt_root.top_level = true
	add_child(bolt_root)
	apply_skin(active_skin_id)

func _build_visual() -> void:
	rig = Node3D.new()
	add_child(rig)

	# Creamy luminous ghost body material
	body_mat.albedo_color = Color("#f7f1e3")
	body_mat.emission_enabled = true
	body_mat.emission = Color("#ffe7bd")
	body_mat.emission_energy_multiplier = 0.55
	body_mat.roughness = 0.42
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	body_mat.albedo_color.a = 0.94

	# Subtle hand-inked outline shell
	var ink_mat := StandardMaterial3D.new()
	ink_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	ink_mat.albedo_color = Color("#241b14")

	# Glowing cute head flame material
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color("#ffd873")
	flame_mat.emission_enabled = true
	flame_mat.emission = Color("#ffd873")
	flame_mat.emission_energy_multiplier = 2.4

	# Big glossy dark eyes + sparkle highlights
	var eye_mat := StandardMaterial3D.new()
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye_mat.albedo_color = Color("#1d1612")

	var glint_mat := StandardMaterial3D.new()
	glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glint_mat.albedo_color = Color("#ffffff")

	cheek_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cheek_mat.albedo_color = Color("#ffb399")

	# 1. Plump round head + tapered lower torso
	var head := MeshInstance3D.new()
	var head_m := SphereMesh.new()
	head_m.radius = 0.27
	head_m.height = 0.52
	head_m.radial_segments = 18
	head_m.rings = 10
	head.mesh = head_m
	head.material_override = body_mat
	head.position = Vector3(0.0, 0.14, 0.0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(head)

	var head_ink := MeshInstance3D.new()
	head_ink.mesh = head_m
	head_ink.material_override = ink_mat
	head_ink.scale = Vector3.ONE * 1.09
	head_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(head_ink)

	var cloak := MeshInstance3D.new()
	var cloak_m := CylinderMesh.new()
	cloak_m.top_radius = 0.255
	cloak_m.bottom_radius = 0.305
	cloak_m.height = 0.34
	cloak_m.radial_segments = 16
	cloak.mesh = cloak_m
	cloak.material_override = body_mat
	cloak.position = Vector3(0.0, -0.04, 0.0)
	cloak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(cloak)

	var cloak_ink := MeshInstance3D.new()
	cloak_ink.mesh = cloak_m
	cloak_ink.material_override = ink_mat
	cloak_ink.scale = Vector3(1.09, 1.03, 1.09)
	cloak_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloak.add_child(cloak_ink)

	# 2. 6 cute ruffled floating skirt nubs around the hem
	var nub_m := SphereMesh.new()
	nub_m.radius = 0.115
	nub_m.height = 0.24
	nub_m.radial_segments = 10
	nub_m.rings = 6
	for i in 6:
		var ang := float(i) * TAU / 6.0
		var nub := MeshInstance3D.new()
		nub.mesh = nub_m
		nub.material_override = body_mat
		nub.position = Vector3(cos(ang) * 0.22, -0.21, sin(ang) * 0.22)
		nub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(nub)
		scallops.append(nub)

	# 3. Expressive dark dot eyes (+Z forward) with white catchlights & rosy cheeks
	var eye_m := SphereMesh.new()
	eye_m.radius = 0.046
	eye_m.height = 0.105
	var glint_m := SphereMesh.new()
	glint_m.radius = 0.016
	glint_m.height = 0.032
	var cheek_m := SphereMesh.new()
	cheek_m.radius = 0.038
	cheek_m.height = 0.048
	for side: float in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = eye_m
		eye.material_override = eye_mat
		eye.position = Vector3(side * 0.098, 0.145, 0.238)
		eye.scale = Vector3(1.0, 1.15, 0.55)
		rig.add_child(eye)

		var glint := MeshInstance3D.new()
		glint.mesh = glint_m
		glint.material_override = glint_mat
		glint.position = Vector3(side * 0.085, 0.168, 0.264)
		rig.add_child(glint)

		var cheek := MeshInstance3D.new()
		cheek.mesh = cheek_m
		cheek.material_override = cheek_mat
		cheek.position = Vector3(side * 0.155, 0.085, 0.215)
		cheek.scale = Vector3(1.15, 0.72, 0.45)
		rig.add_child(cheek)

	# 4. Tiny cute floating stubby arms
	var hand_m := SphereMesh.new()
	hand_m.radius = 0.072
	hand_m.height = 0.16
	left_hand = MeshInstance3D.new()
	left_hand.mesh = hand_m
	left_hand.material_override = body_mat
	left_hand.position = Vector3(-0.30, 0.01, 0.08)
	left_hand.rotation = Vector3(0.3, 0.0, 0.55)
	left_hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(left_hand)

	right_hand = MeshInstance3D.new()
	right_hand.mesh = hand_m
	right_hand.material_override = body_mat
	right_hand.position = Vector3(0.30, 0.01, 0.08)
	right_hand.rotation = Vector3(0.3, 0.0, -0.55)
	right_hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(right_hand)

	# 5. Adorable little spirit-flame tuft floating on top of head
	var f_base := SphereMesh.new()
	f_base.radius = 0.095
	f_base.height = 0.24
	head_flame = MeshInstance3D.new()
	head_flame.mesh = f_base
	head_flame.material_override = flame_mat
	head_flame.position = Vector3(0.0, 0.48, -0.01)
	head_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(head_flame)

	var f_tip := SphereMesh.new()
	f_tip.radius = 0.048
	f_tip.height = 0.11
	flame_tip = MeshInstance3D.new()
	flame_tip.mesh = f_tip
	flame_tip.material_override = flame_mat
	flame_tip.position = Vector3(0.0, 0.65, -0.01)
	flame_tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(flame_tip)

	# 6. Cozy spirit glow light
	glow_light.light_color = Color("#ffd873")
	glow_light.light_energy = 1.65
	glow_light.omni_range = 4.6
	glow_light.position = Vector3(0.0, 0.35, 0.0)
	rig.add_child(glow_light)

func apply_skin(skin_id: String) -> void:
	active_skin_id = skin_id
	var skin: Dictionary = Specials.skin_data(skin_id)
	var f_col: Color = skin.get("ghost_flame", Color("#ffd873"))
	var b_col: Color = skin.get("ghost_body", Color("#f7f1e3"))
	body_mat.albedo_color = Color(b_col.r, b_col.g, b_col.b, 0.94)
	body_mat.emission = f_col.lerp(Color.WHITE, 0.45)
	flame_mat.albedo_color = f_col
	flame_mat.emission = f_col
	glow_light.light_color = f_col
	cheek_mat.albedo_color = f_col.lerp(Color("#ff9ea8"), 0.55)

func snap_to_walker(walker: Node3D) -> void:
	if not is_instance_valid(walker):
		return
	var forward := Vector3(sin(walker.heading), 0.0, cos(walker.heading))
	var right := Vector3(forward.z, 0.0, -forward.x)
	global_position = walker.global_position + right * 0.88 - forward * 0.62 + Vector3.UP * FOLLOW_HEIGHT
	velocity = Vector3.ZERO
	clear_bolts()

func clear_bolts() -> void:
	for b: Dictionary in bolts:
		if is_instance_valid(b.get("mesh")):
			b.mesh.queue_free()
	bolts.clear()

func set_perch_badge(text: String) -> void:
	if not is_instance_valid(badge):
		return
	badge.text = text
	badge.visible = not text.is_empty()

func snap_to_perch(perch_pos: Vector3) -> void:
	global_position = perch_pos
	velocity = Vector3.ZERO

func step_perch(delta: float, perch_pos: Vector3, walker: Node3D) -> void:
	if not visible:
		return
	phase += delta
	var bob := Vector3(sin(phase * 1.35) * 0.28, sin(phase * 3.0) * 0.16, cos(phase * 1.15) * 0.28)
	global_position = perch_pos + bob
	velocity = Vector3.ZERO
	var face_dir := Vector3.BACK
	if is_instance_valid(walker):
		var to_w := walker.global_position - global_position
		to_w.y = 0.0
		if to_w.length_squared() > 0.04 and to_w.length_squared() < 22.0 * 22.0:
			face_dir = to_w.normalized()
	twirl_cooldown -= delta
	if twirl_cooldown <= 0.0:
		twirl_left = 0.55
		twirl_cooldown = 6.5 + fmod(phase * 1.3, 4.0)
	var desired_yaw := atan2(face_dir.x, face_dir.z)
	if twirl_left > 0.0:
		twirl_left = maxf(0.0, twirl_left - delta)
		rig.rotation.y += delta * (TAU / 0.55)
	else:
		rig.rotation.y = lerp_angle(rig.rotation.y, desired_yaw, clampf(delta * 6.5, 0.0, 1.0))
	rig.rotation.x = 0.0
	rig.position = Vector3.ZERO
	for i in scallops.size():
		scallops[i].position.y = -0.21 + sin(phase * 5.6 + float(i) * 1.1) * 0.028
	var arm_wave := sin(phase * 4.4) * 0.26
	left_hand.rotation.z = 0.55 + arm_wave
	right_hand.rotation.z = -0.55 - arm_wave
	var flame_pulse := 1.0 + sin(phase * 9.0) * 0.12
	head_flame.scale = Vector3(1.0 / sqrt(flame_pulse), flame_pulse, 1.0 / sqrt(flame_pulse))
	flame_tip.position.y = 0.65 + sin(phase * 7.2) * 0.045
	flame_tip.position.x = sin(phase * 5.1) * 0.024
	glow_light.light_energy = 1.85 + sin(phase * 5.0) * 0.25

func step(delta: float, walker: Node3D, field: Node2D, bonus_damage := 0.0) -> void:
	if not visible or not is_instance_valid(walker):
		return
	phase += delta
	cast_anim = maxf(0.0, cast_anim - delta)
	attack_cooldown = maxf(0.0, attack_cooldown - delta)

	# Compute cute orbiting follow anchor beside the watcher's shoulder
	var forward := Vector3(sin(walker.heading), 0.0, cos(walker.heading))
	var right := Vector3(forward.z, 0.0, -forward.x)
	var orbit_x := 0.90 + sin(phase * 1.45) * 0.16
	var orbit_z := -0.62 + cos(phase * 1.15) * 0.18
	var target_pos := walker.global_position + right * orbit_x + forward * orbit_z + Vector3.UP * (FOLLOW_HEIGHT + sin(phase * 3.2) * 0.14)

	# Teleport smoothly if walker jumped far (e.g., fast travel)
	if global_position.distance_to(target_pos) > 14.0:
		global_position = target_pos
		velocity = Vector3.ZERO
	else:
		var spring := 6.5 if (field and field.night) else 4.8
		var prev := global_position
		global_position = global_position.lerp(target_pos, clampf(delta * spring, 0.0, 1.0))
		if delta > 0.0001:
			velocity = (global_position - prev) / delta

	# Occasional happy daytime twirl
	if field == null or not field.night:
		twirl_cooldown -= delta
		if twirl_cooldown <= 0.0 and velocity.length() < 1.2:
			twirl_left = 0.55
			twirl_cooldown = 7.0 + fmod(phase * 1.7, 5.0)

	# Nighttime enemy scan & auto spirit-fire attack!
	var face_dir := forward
	if field and field.night and not field.ended and field.combat != null:
		var target_foe = _find_nearest_enemy(field)
		if target_foe != null:
			var enemy_world: Vector3 = field.floor_at(target_foe.position, 0.95)
			var to_enemy := enemy_world - global_position
			to_enemy.y = 0.0
			if to_enemy.length_squared() > 0.01:
				face_dir = to_enemy.normalized()
			if attack_cooldown <= 0.0:
				attack_cooldown = ATTACK_COOLDOWN
				cast_anim = 0.34
				_fire_spirit_bolt(target_foe, field, BASE_DAMAGE + bonus_damage)
	elif velocity.length() > 0.45:
		var vel_flat := Vector3(velocity.x, 0.0, velocity.z)
		if vel_flat.length_squared() > 0.04:
			face_dir = vel_flat.normalized()

	# Smooth yaw toward facing direction + playful twirl
	var desired_yaw := atan2(face_dir.x, face_dir.z)
	if twirl_left > 0.0:
		twirl_left = maxf(0.0, twirl_left - delta)
		rig.rotation.y += delta * (TAU / 0.55)
	else:
		rig.rotation.y = lerp_angle(rig.rotation.y, desired_yaw, clampf(delta * 8.5, 0.0, 1.0))

	# Cute tilt into motion + lively cast lunge
	var cast_kick := sin((cast_anim / 0.34) * PI) if cast_anim > 0.0 else 0.0
	rig.rotation.x = clampf(velocity.length() * 0.045, 0.0, 0.26) + cast_kick * 0.28
	rig.position.z = 0.0
	rig.position.y = cast_kick * 0.12

	# Animate ruffled skirt scallops, stubby arms & head flame tuft
	for i in scallops.size():
		var ang := float(i) * TAU / 6.0
		scallops[i].position.y = -0.21 + sin(phase * 5.6 + float(i) * 1.1) * 0.028
	var arm_wave := sin(phase * 4.4) * 0.22 + cast_kick * 0.85
	left_hand.rotation.z = 0.55 + arm_wave
	right_hand.rotation.z = -0.55 - arm_wave
	left_hand.position.z = 0.08 + cast_kick * 0.14
	right_hand.position.z = 0.08 + cast_kick * 0.14

	var flame_pulse := 1.0 + sin(phase * 9.0) * 0.12 + cast_kick * 0.42
	head_flame.scale = Vector3(1.0 / sqrt(flame_pulse), flame_pulse, 1.0 / sqrt(flame_pulse))
	flame_tip.position.y = 0.65 + sin(phase * 7.2) * 0.045 + cast_kick * 0.08
	flame_tip.position.x = sin(phase * 5.1) * 0.024
	glow_light.light_energy = 1.65 + sin(phase * 5.0) * 0.20 + cast_kick * 1.25

	_step_bolts(delta, field)

func _find_nearest_enemy(field: Node2D):
	var best = null
	var best_sq: float = (ATTACK_RANGE_M * float(field.UNITS)) ** 2
	var my_field: Vector2 = field.field_point(global_position)
	for foe in field.combat.enemies:
		if foe.removed or foe.health <= 0.0:
			continue
		var d_sq := my_field.distance_squared_to(foe.position)
		if d_sq < best_sq:
			best_sq = d_sq
			best = foe
	return best

func _fire_spirit_bolt(target_foe, field: Node2D, dmg: float) -> void:
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.26
	orb.mesh = sm
	orb.material_override = flame_mat
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var start_pos := global_position + Vector3.UP * 0.18
	bolt_root.add_child(orb)
	orb.global_position = start_pos
	bolts.append({
		"mesh": orb,
		"pos": start_pos,
		"target": target_foe,
		"last_goal": field.floor_at(target_foe.position, 0.90),
		"damage": dmg,
		"age": 0.0,
	})
	field.combat.add_ring(field.field_point(start_pos), 14.0, flame_mat.albedo_color, 0.22)

func _step_bolts(delta: float, field: Node2D) -> void:
	var alive: Array[Dictionary] = []
	for b: Dictionary in bolts:
		b.age = float(b.age) + delta
		var orb: MeshInstance3D = b.mesh
		if not is_instance_valid(orb) or field == null or not field.night or field.ended or b.age > 2.2:
			if is_instance_valid(orb): orb.queue_free()
			continue
		var foe = b.target
		var goal: Vector3 = b.last_goal
		if is_instance_valid(foe) and not foe.removed and foe.health > 0.0:
			goal = field.floor_at(foe.position, 0.90)
			b.last_goal = goal
		var pos: Vector3 = b.pos
		var diff := goal - pos
		var dist := diff.length()
		var step_dist := BOLT_SPEED_M * delta
		if dist <= step_dist + 0.35:
			if is_instance_valid(foe) and not foe.removed and foe.health > 0.0:
				field.combat.damage_enemy(foe, float(b.damage), true, false, false)
				foe.burned = maxf(foe.burned, 2.0)
				if foe.kind == field.combat.Enemy.CRAWLER:
					foe.stagger = maxf(foe.stagger, 0.08)
				field.combat.add_ring(foe.position, 24.0, flame_mat.albedo_color, 0.34)
				field.combat.add_shot(field.field_point(global_position), foe.position, flame_mat.albedo_color, 0.16)
			orb.queue_free()
			continue
		pos += diff.normalized() * step_dist
		pos.y += sin(minf(1.0, b.age * 4.5) * PI) * 0.06
		b.pos = pos
		orb.global_position = pos
		orb.scale = Vector3.ONE * (1.0 + sin(b.age * 28.0) * 0.14)
		alive.append(b)
	bolts = alive
