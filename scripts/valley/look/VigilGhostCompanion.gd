extends Node3D

const Specials := preload("res://scripts/valley/VigilSpecialMaterials.gd")
const LABEL_FONT: Font = preload("res://heading.tres")

const FOLLOW_HEIGHT := 1.40
const GHOST_SCALE := 0.74
const ATTACK_RANGE_M := 15.5
const ATTACK_COOLDOWN := 1.55
const BASE_DAMAGE := 14.0
const BOLT_SPEED_M := 21.0

var rig: Node3D
var head_flame: MeshInstance3D
var flame_core: MeshInstance3D
var flame_tip: MeshInstance3D
var flame_anchor: Node3D
var left_hand: MeshInstance3D
var right_hand: MeshInstance3D
var halo_ring: MeshInstance3D
var hat_charm: Node3D
var scallops: Array[MeshInstance3D] = []
var body_mat := StandardMaterial3D.new()
var inner_core_mat := StandardMaterial3D.new()
var flame_mat := StandardMaterial3D.new()
var flame_core_mat := StandardMaterial3D.new()
var cheek_mat := StandardMaterial3D.new()
var collar_mat := StandardMaterial3D.new()
var trim_mat := StandardMaterial3D.new()
var accent_mat := StandardMaterial3D.new()
var gem_mat := StandardMaterial3D.new()
var wing_mat := StandardMaterial3D.new()
var pearl_mat := StandardMaterial3D.new()
var eye_mat_shared := StandardMaterial3D.new()
var glint_mat_shared := StandardMaterial3D.new()
var ink_mat_shared := StandardMaterial3D.new()
var face_root: Node3D
var costume_root: Node3D
var orbit_root: Node3D
var glow_light := OmniLight3D.new()
var badge: Label3D
var cage_outline: Node3D
var cage_root: Node3D

# Dynamic animated costume hooks (rebuilt per skin)
var left_wings: Array[Dictionary] = []
var right_wings: Array[Dictionary] = []
var extra_halos: Array[Dictionary] = []
var sway_parts: Array[Dictionary] = []
var orbit_charms: Array[Dictionary] = []

var twin_bolts_unlocked := false
var frost_splash_unlocked := false
var soul_siphon_unlocked := false
var _siphon_kills := 0

var active_skin_id := ""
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
	badge.position = Vector3(0.0, 0.90, 0.0)
	badge.visible = false
	add_child(badge)
	_build_cage()
	bolt_root = Node3D.new()
	bolt_root.name = "GhostBolts"
	bolt_root.top_level = true
	add_child(bolt_root)
	apply_skin("default")

func _build_visual() -> void:
	rig = Node3D.new()
	rig.scale = Vector3.ONE * GHOST_SCALE
	add_child(rig)

	# Creamy luminous ghost body material (gentle soft glow without white bloom blowout)
	body_mat.albedo_color = Color("#f9f3e6")
	body_mat.emission_enabled = true
	body_mat.emission = Color("#ffe7bd")
	body_mat.emission_energy_multiplier = 0.22
	body_mat.roughness = 0.46
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	body_mat.albedo_color.a = 0.96

	# Warm inner lantern core
	inner_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_core_mat.albedo_color = Color("#fff4cc")
	inner_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inner_core_mat.albedo_color.a = 0.35

	# Subtle hand-inked outline shell
	ink_mat_shared.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink_mat_shared.cull_mode = BaseMaterial3D.CULL_FRONT
	ink_mat_shared.albedo_color = Color("#241b14")

	# Glowing cute head flame materials
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color("#ffd873")
	flame_mat.emission_enabled = true
	flame_mat.emission = Color("#ffd873")
	flame_mat.emission_energy_multiplier = 1.15

	flame_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_core_mat.albedo_color = Color("#fffdf0")

	# Big glossy dark eyes + sparkle highlights
	eye_mat_shared.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye_mat_shared.albedo_color = Color("#1d1612")

	glint_mat_shared.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glint_mat_shared.albedo_color = Color("#ffffff")

	cheek_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cheek_mat.albedo_color = Color("#ffb399")

	collar_mat.albedo_color = Color("#4a6274")
	collar_mat.roughness = 0.56
	collar_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

	trim_mat.albedo_color = Color("#7c93a6")
	trim_mat.roughness = 0.50
	trim_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

	accent_mat.albedo_color = Color("#ffd56b")
	accent_mat.emission_enabled = true
	accent_mat.emission = Color("#ffd56b")
	accent_mat.emission_energy_multiplier = 0.45
	accent_mat.metallic = 0.55
	accent_mat.roughness = 0.24

	gem_mat.albedo_color = Color("#ff5a8a")
	gem_mat.emission_enabled = true
	gem_mat.emission = Color("#ff5a8a")
	gem_mat.emission_energy_multiplier = 0.72
	gem_mat.metallic = 0.20
	gem_mat.roughness = 0.16

	wing_mat.albedo_color = Color(0.75, 0.90, 1.0, 0.86)
	wing_mat.emission_enabled = true
	wing_mat.emission = Color("#9ad8ff")
	wing_mat.emission_energy_multiplier = 0.48
	wing_mat.roughness = 0.24
	wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wing_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	pearl_mat.albedo_color = Color("#f6efe4")
	pearl_mat.emission_enabled = true
	pearl_mat.emission = Color("#fff2dc")
	pearl_mat.emission_energy_multiplier = 0.14
	pearl_mat.metallic = 0.14
	pearl_mat.roughness = 0.26

	# 1. Plump marshmallow chibi head + soft pinched bell-skirt torso
	var head := MeshInstance3D.new()
	var head_m := SphereMesh.new()
	head_m.radius = 0.285
	head_m.height = 0.52
	head_m.radial_segments = 22
	head_m.rings = 12
	head.mesh = head_m
	head.material_override = body_mat
	head.position = Vector3(0.0, 0.155, 0.0)
	head.scale = Vector3(1.04, 0.96, 1.0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(head)

	var head_ink := MeshInstance3D.new()
	head_ink.mesh = head_m
	head_ink.material_override = ink_mat_shared
	head_ink.scale = Vector3.ONE * 1.08
	head_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(head_ink)

	# Soft lower cheeks / waist bridge for seamless teardrop silhouette
	var waist_m := SphereMesh.new()
	waist_m.radius = 0.265
	waist_m.height = 0.44
	waist_m.radial_segments = 18
	waist_m.rings = 10
	_add_piece(rig, waist_m, body_mat, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, Vector3(1.0, 0.92, 0.98), false)

	var cloak := MeshInstance3D.new()
	var cloak_m := CylinderMesh.new()
	cloak_m.top_radius = 0.235
	cloak_m.bottom_radius = 0.315
	cloak_m.height = 0.31
	cloak_m.radial_segments = 20
	cloak_m.cap_top = false
	cloak_m.cap_bottom = false
	cloak.mesh = cloak_m
	cloak.material_override = body_mat
	cloak.position = Vector3(0.0, -0.065, 0.0)
	cloak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(cloak)

	var cloak_ink := MeshInstance3D.new()
	cloak_ink.mesh = cloak_m
	cloak_ink.material_override = ink_mat_shared
	cloak_ink.scale = Vector3(1.07, 1.0, 1.07)
	cloak_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloak.add_child(cloak_ink)

	# Warm luminous inner spirit core
	var core_m := SphereMesh.new()
	core_m.radius = 0.145
	core_m.height = 0.29
	_add_piece(rig, core_m, inner_core_mat, Vector3(0.0, 0.02, 0.0))

	# 2. 8 sculpted wavy pleated floating skirt scallops around the hem
	var nub_m := SphereMesh.new()
	nub_m.radius = 0.108
	nub_m.height = 0.255
	nub_m.radial_segments = 12
	nub_m.rings = 8
	for i in 8:
		var ang := float(i) * TAU / 8.0
		var nub := MeshInstance3D.new()
		nub.mesh = nub_m
		nub.material_override = body_mat
		var r_hem := 0.235 + (0.015 if (i % 2 == 0) else -0.008)
		nub.position = Vector3(cos(ang) * r_hem, -0.22, sin(ang) * r_hem)
		nub.rotation = Vector3(sin(ang) * 0.18, 0.0, -cos(ang) * 0.18)
		nub.scale = Vector3(0.95, 1.18 if (i % 2 == 0) else 1.02, 0.95)
		nub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(nub)
		scallops.append(nub)

	# 3. Dynamic face, costume & orbit containers (rebuilt per skin in apply_skin)
	face_root = Node3D.new()
	face_root.name = "GhostFace"
	rig.add_child(face_root)
	costume_root = Node3D.new()
	costume_root.name = "GhostCostume"
	rig.add_child(costume_root)
	orbit_root = Node3D.new()
	orbit_root.name = "GhostOrbit"
	rig.add_child(orbit_root)

	# 3.7 Delicate floating mini halo ring (adjusted per tier in apply_skin)
	halo_ring = MeshInstance3D.new()
	var halo_m := TorusMesh.new()
	halo_m.inner_radius = 0.125
	halo_m.outer_radius = 0.144
	halo_m.rings = 22
	halo_m.ring_segments = 10
	halo_ring.mesh = halo_m
	halo_ring.material_override = accent_mat
	halo_ring.position = Vector3(0.08, 0.44, -0.01)
	halo_ring.rotation = Vector3(0.22, 0.0, -0.18)
	halo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(halo_ring)

	# 4. Cute tucked rounded chibi paws with soft ink outline
	var hand_m := CapsuleMesh.new()
	hand_m.radius = 0.062
	hand_m.height = 0.175
	hand_m.radial_segments = 12
	hand_m.rings = 6
	left_hand = _add_piece(rig, hand_m, body_mat, Vector3(-0.285, 0.015, 0.115), Vector3(0.32, 0.12, 0.62), Vector3.ONE, true)
	right_hand = _add_piece(rig, hand_m, body_mat, Vector3(0.285, 0.015, 0.115), Vector3(0.32, -0.12, -0.62), Vector3.ONE, true)

	# 5. Layered spirit-flame ahoge tuft floating on top of head
	flame_anchor = Node3D.new()
	flame_anchor.position = Vector3(0.085, 0.48, -0.01)
	rig.add_child(flame_anchor)

	var f_base := SphereMesh.new()
	f_base.radius = 0.088
	f_base.height = 0.23
	head_flame = _add_piece(flame_anchor, f_base, flame_mat, Vector3.ZERO)

	var f_core_m := SphereMesh.new()
	f_core_m.radius = 0.048
	f_core_m.height = 0.12
	flame_core = _add_piece(head_flame, f_core_m, flame_core_mat, Vector3(0.0, -0.02, 0.01))

	var f_tip := SphereMesh.new()
	f_tip.radius = 0.042
	f_tip.height = 0.095
	flame_tip = _add_piece(flame_anchor, f_tip, flame_mat, Vector3(0.0, 0.16, 0.0))

	# 6. Cozy spirit glow light
	glow_light.light_color = Color("#ffd873")
	glow_light.light_energy = 1.75
	glow_light.omni_range = 4.8
	glow_light.position = Vector3(0.0, 0.35, 0.0)
	rig.add_child(glow_light)

func apply_skin(skin_id: String) -> void:
	if active_skin_id == skin_id:
		return
	active_skin_id = skin_id
	var skin: Dictionary = Specials.skin_data(skin_id)
	var f_col: Color = skin.get("ghost_flame", Color("#ffd873"))
	var b_col: Color = skin.get("ghost_body", Color("#f9f3e6"))
	var c_col: Color = skin.get("ghost_cloak", skin.get("banner", Color("#4a6274")))
	var a_col: Color = skin.get("ghost_accent", f_col)
	var t_col: Color = skin.get("ghost_trim", c_col.lightened(0.28))
	var g_col: Color = skin.get("ghost_gem", a_col)
	var w_col: Color = skin.get("ghost_wing", f_col.lerp(Color.WHITE, 0.35))
	var tier: int = int(skin.get("tier", 1))

	body_mat.albedo_color = Color(b_col.r, b_col.g, b_col.b, 0.96)
	body_mat.emission = f_col.lerp(Color.WHITE, 0.35)
	body_mat.emission_energy_multiplier = 0.20 + float(tier - 1) * 0.025
	inner_core_mat.albedo_color = Color(f_col.r, f_col.g, f_col.b, 0.32).lightened(0.25)
	flame_mat.albedo_color = f_col
	flame_mat.emission = f_col
	flame_mat.emission_energy_multiplier = 1.05 + float(tier - 1) * 0.08
	collar_mat.albedo_color = c_col
	trim_mat.albedo_color = t_col
	accent_mat.albedo_color = a_col
	accent_mat.emission = a_col
	accent_mat.emission_energy_multiplier = 0.42 + float(tier - 1) * 0.06
	gem_mat.albedo_color = g_col
	gem_mat.emission = g_col
	gem_mat.emission_energy_multiplier = 0.72
	wing_mat.albedo_color = Color(w_col.r, w_col.g, w_col.b, 0.86)
	wing_mat.emission = w_col
	wing_mat.emission_energy_multiplier = 0.42
	glow_light.light_color = f_col
	glow_light.omni_range = 4.6 + float(tier - 1) * 0.35
	cheek_mat.albedo_color = f_col.lerp(Color("#ff8fa6"), 0.62)

	# Adjust flame tuft & base halo position per headgear silhouette so crowns/diadems shine cleanly
	match skin_id:
		"frost_gold":
			flame_anchor.position = Vector3(0.32, 0.56, -0.05)
			flame_anchor.scale = Vector3.ONE * 0.68
			halo_ring.visible = false
		"moonlight_pearl":
			flame_anchor.position = Vector3(0.34, 0.58, -0.05)
			flame_anchor.scale = Vector3.ONE * 0.68
			halo_ring.visible = false
		"crimson_ember":
			flame_anchor.position = Vector3(0.30, 0.54, -0.05)
			flame_anchor.scale = Vector3.ONE * 0.72
			halo_ring.visible = true
			halo_ring.position = Vector3(0.0, 0.58, -0.05)
			halo_ring.scale = Vector3.ONE * 1.42
		"azure_flame":
			flame_anchor.position = Vector3(0.28, 0.56, -0.04)
			flame_anchor.scale = Vector3.ONE * 0.72
			halo_ring.visible = true
			halo_ring.position = Vector3(0.0, 0.58, -0.02)
			halo_ring.scale = Vector3.ONE * 1.25
		_:
			flame_anchor.position = Vector3(0.12, 0.49, -0.01)
			flame_anchor.scale = Vector3.ONE * 0.92
			halo_ring.visible = true
			halo_ring.position = Vector3(0.12, 0.45, -0.01)
			halo_ring.scale = Vector3.ONE * (1.0 if tier <= 1 else 1.12)

	_rebuild_face(skin_id)
	_rebuild_costume(skin_id, skin)
	_rebuild_orbit_charms(skin_id, skin)

func _make_emissive_mat(col: Color, energy := 1.65, alpha := 1.0, metallic := 0.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.metallic = metallic
	m.roughness = 0.22
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _add_piece(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE, outline := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if outline:
		var ink := MeshInstance3D.new()
		ink.mesh = mesh
		ink.material_override = ink_mat_shared
		ink.scale = Vector3(1.075, 1.075, 1.075)
		ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(ink)
	return mi

func _add_gem_star(parent: Node3D, mat: Material, pos: Vector3, size := 0.065) -> Node3D:
	var star := Node3D.new()
	star.position = pos
	parent.add_child(star)
	var b := BoxMesh.new()
	b.size = Vector3(size, size, size * 0.45)
	_add_piece(star, b, mat, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.25))
	_add_piece(star, b, mat, Vector3.ZERO, Vector3(0.0, PI * 0.5, PI * 0.25))
	var spike := CylinderMesh.new()
	spike.top_radius = 0.004
	spike.bottom_radius = size * 0.28
	spike.height = size * 1.45
	spike.radial_segments = 4
	_add_piece(star, spike, mat, Vector3(0.0, size * 0.55, 0.0))
	_add_piece(star, spike, mat, Vector3(0.0, -size * 0.55, 0.0), Vector3(PI, 0.0, 0.0))
	return star

func _add_crescent_moon(parent: Node3D, mat: Material, pos: Vector3, radius := 0.14, thickness := 0.036, rot := Vector3.ZERO) -> Node3D:
	var moon := Node3D.new()
	moon.position = pos
	moon.rotation = rot
	parent.add_child(moon)
	var seg_m := SphereMesh.new()
	seg_m.radius = thickness
	seg_m.height = thickness * 2.0
	seg_m.radial_segments = 10
	seg_m.rings = 6
	var count := 9
	for i in count:
		var t := float(i) / float(count - 1) # 0..1
		var ang := lerpf(-2.15, 2.15, t)
		var pinch := sin(t * PI)
		var scl := lerpf(0.28, 1.18, pinch)
		var p := Vector3(cos(ang) * radius, sin(ang) * radius, 0.0)
		_add_piece(moon, seg_m, mat, p, Vector3.ZERO, Vector3(scl, scl * 1.15, scl * 0.65))
	return moon

func _add_heart(parent: Node3D, mat: Material, pos: Vector3, scale_val := 1.0, rot := Vector3.ZERO) -> Node3D:
	var h := Node3D.new()
	h.position = pos
	h.rotation = rot
	h.scale = Vector3.ONE * scale_val
	parent.add_child(h)
	var lobe := SphereMesh.new()
	lobe.radius = 0.042
	lobe.height = 0.084
	_add_piece(h, lobe, mat, Vector3(-0.028, 0.022, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 0.65))
	_add_piece(h, lobe, mat, Vector3(0.028, 0.022, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 0.65))
	var tip := CylinderMesh.new()
	tip.top_radius = 0.056
	tip.bottom_radius = 0.005
	tip.height = 0.085
	tip.radial_segments = 8
	_add_piece(h, tip, mat, Vector3(0.0, -0.026, 0.0), Vector3.ZERO, Vector3(1.15, 1.0, 0.55))
	return h

func _add_sakura_blossom(parent: Node3D, petal_mat: Material, center_mat: Material, pos: Vector3, rot := Vector3.ZERO, scale_val := 1.0) -> Node3D:
	var fl := Node3D.new()
	fl.position = pos
	fl.rotation = rot
	fl.scale = Vector3.ONE * scale_val
	parent.add_child(fl)
	var pm := SphereMesh.new()
	pm.radius = 0.046
	pm.height = 0.032
	for i in 5:
		var a := float(i) * TAU / 5.0
		_add_piece(fl, pm, petal_mat, Vector3(cos(a) * 0.052, 0.01, sin(a) * 0.052), Vector3(0.0, -a, 0.0), Vector3(1.25, 0.55, 0.85))
	var cm := SphereMesh.new()
	cm.radius = 0.026
	cm.height = 0.04
	_add_piece(fl, cm, center_mat, Vector3(0.0, 0.022, 0.0))
	return fl

func _add_ribbon_streamer(parent: Node3D, mat: Material, trim_m: Material, pos: Vector3, base_rot: Vector3, length := 0.34, phase_off := 0.0) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.rotation = base_rot
	parent.add_child(pivot)
	var seg_box := BoxMesh.new()
	seg_box.size = Vector3(0.068, length * 0.36, 0.016)
	for s in 3:
		var y_off := -length * (0.18 + float(s) * 0.31)
		var z_off := -float(s) * 0.042
		var m_use := trim_m if s == 2 else mat
		_add_piece(pivot, seg_box, m_use, Vector3(0.0, y_off, z_off), Vector3(0.18 + float(s) * 0.14, 0.0, 0.0), Vector3(1.0 - float(s) * 0.14, 1.0, 1.0))
	sway_parts.append({
		"node": pivot,
		"base_rot": base_rot,
		"amp_x": 0.18,
		"amp_z": 0.12,
		"speed": 3.4,
		"phase_off": phase_off,
	})
	return pivot

func _add_lantern_charm(parent: Node3D, body_m: Material, glow_m: Material, gold_m: Material, pos: Vector3, phase_off := 0.0) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	var cord := CylinderMesh.new()
	cord.top_radius = 0.008; cord.bottom_radius = 0.008; cord.height = 0.10; cord.radial_segments = 6
	_add_piece(pivot, cord, gold_m, Vector3(0.0, -0.05, 0.0))
	var cap := CylinderMesh.new()
	cap.top_radius = 0.036; cap.bottom_radius = 0.042; cap.height = 0.018; cap.radial_segments = 8
	_add_piece(pivot, cap, gold_m, Vector3(0.0, -0.10, 0.0))
	_add_piece(pivot, cap, gold_m, Vector3(0.0, -0.20, 0.0))
	var globe := SphereMesh.new()
	globe.radius = 0.056; globe.height = 0.115
	_add_piece(pivot, globe, glow_m, Vector3(0.0, -0.15, 0.0))
	var tassel := CylinderMesh.new()
	tassel.top_radius = 0.008; tassel.bottom_radius = 0.022; tassel.height = 0.065; tassel.radial_segments = 6
	_add_piece(pivot, tassel, body_m, Vector3(0.0, -0.24, 0.0))
	sway_parts.append({
		"node": pivot,
		"base_rot": Vector3.ZERO,
		"amp_x": 0.14,
		"amp_z": 0.16,
		"speed": 3.0,
		"phase_off": phase_off,
	})
	return pivot

func _rebuild_face(skin_id: String) -> void:
	if not is_instance_valid(face_root):
		return
	for c in face_root.get_children():
		c.queue_free()
	var cheek_m := SphereMesh.new()
	cheek_m.radius = 0.044
	cheek_m.height = 0.052
	for side: float in [-1.0, 1.0]:
		var c_scl := Vector3(1.42, 0.85, 0.45) if skin_id in ["sakura_blush", "moonlight_pearl"] else Vector3(1.18, 0.74, 0.45)
		_add_piece(face_root, cheek_m, cheek_mat, Vector3(side * 0.165, 0.095, 0.232), Vector3.ZERO, c_scl)
	var eye_m := SphereMesh.new()
	eye_m.radius = 0.050
	eye_m.height = 0.116
	var glint_m := SphereMesh.new()
	glint_m.radius = 0.018
	glint_m.height = 0.036
	var bar_m := BoxMesh.new()
	bar_m.size = Vector3(0.088, 0.024, 0.026)
	var smile_m := TorusMesh.new()
	smile_m.inner_radius = 0.019
	smile_m.outer_radius = 0.031
	smile_m.rings = 10
	smile_m.ring_segments = 6
	match skin_id:
		"sakura_blush", "mint_wisp":
			# Happy curved ^ ^ eyes + rosy sparkle
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, bar_m, eye_mat_shared, Vector3(side * 0.082, 0.168, 0.264), Vector3(0.0, 0.0, 0.44))
				_add_piece(face_root, bar_m, eye_mat_shared, Vector3(side * 0.128, 0.168, 0.264), Vector3(0.0, 0.0, -0.44))
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.105, 0.265), Vector3.ZERO, Vector3(1.42, 0.65, 0.45))
		"lavender_mist":
			# Playful wink (^ on left, sparkling star eye on right)
			_add_piece(face_root, bar_m, eye_mat_shared, Vector3(-0.082, 0.168, 0.264), Vector3(0.0, 0.0, 0.44))
			_add_piece(face_root, bar_m, eye_mat_shared, Vector3(-0.128, 0.168, 0.264), Vector3(0.0, 0.0, -0.44))
			_add_piece(face_root, eye_m, eye_mat_shared, Vector3(0.104, 0.160, 0.254), Vector3.ZERO, Vector3(1.06, 1.24, 0.55))
			_add_piece(face_root, glint_m, glint_mat_shared, Vector3(0.090, 0.186, 0.282))
			_add_piece(face_root, glint_m, accent_mat, Vector3(0.118, 0.138, 0.280), Vector3.ZERO, Vector3.ONE * 0.65)
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.105, 0.265), Vector3(0.0, 0.0, 0.12), Vector3(1.25, 0.60, 0.45))
		"honey_pumpkin":
			# Cute cat-mouth (ω) & mischievous sparkling amber eyes
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, eye_m, eye_mat_shared, Vector3(side * 0.102, 0.158, 0.254), Vector3.ZERO, Vector3(1.06, 1.05, 0.55))
				_add_piece(face_root, glint_m, flame_mat, Vector3(side * 0.095, 0.174, 0.282), Vector3.ZERO, Vector3.ONE * 1.15)
				_add_piece(face_root, bar_m, eye_mat_shared, Vector3(side * 0.102, 0.222, 0.258), Vector3(0.0, 0.0, -side * 0.28))
				_add_piece(face_root, smile_m, eye_mat_shared, Vector3(side * 0.026, 0.104, 0.266), Vector3.ZERO, Vector3(0.95, 0.62, 0.45))
		"crimson_ember":
			# Dazzling mischievous demon-princess ruby eyes + cute tiny white fang!
			var fang_m := CylinderMesh.new()
			fang_m.top_radius = 0.015; fang_m.bottom_radius = 0.002; fang_m.height = 0.032; fang_m.radial_segments = 6
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, eye_m, eye_mat_shared, Vector3(side * 0.104, 0.158, 0.254), Vector3.ZERO, Vector3(1.08, 1.02, 0.55))
				_add_piece(face_root, glint_m, gem_mat, Vector3(side * 0.104, 0.152, 0.280), Vector3.ZERO, Vector3.ONE * 1.35)
				_add_piece(face_root, glint_m, glint_mat_shared, Vector3(side * 0.088, 0.180, 0.284), Vector3.ZERO, Vector3.ONE * 0.78)
				_add_piece(face_root, bar_m, eye_mat_shared, Vector3(side * 0.104, 0.224, 0.256), Vector3(0.0, 0.0, -side * 0.36))
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.104, 0.265), Vector3.ZERO, Vector3(1.62, 0.65, 0.45))
			_add_piece(face_root, fang_m, glint_mat_shared, Vector3(0.034, 0.092, 0.276))
		"frost_gold":
			# Regal diamond-star sparkling eyes in gold & ice-cyan!
			var star_m := BoxMesh.new()
			star_m.size = Vector3(0.076, 0.076, 0.032)
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, eye_m, eye_mat_shared, Vector3(side * 0.104, 0.162, 0.252), Vector3.ZERO, Vector3(1.12, 1.24, 0.55))
				_add_piece(face_root, star_m, gem_mat, Vector3(side * 0.104, 0.160, 0.274), Vector3(0.0, 0.0, PI * 0.25), Vector3(0.75, 0.75, 0.6))
				_add_piece(face_root, glint_m, glint_mat_shared, Vector3(side * 0.088, 0.184, 0.284), Vector3.ZERO, Vector3.ONE * 0.95)
				_add_piece(face_root, glint_m, accent_mat, Vector3(side * 0.118, 0.140, 0.282), Vector3.ZERO, Vector3.ONE * 0.68)
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.105, 0.265), Vector3.ZERO, Vector3(1.22, 0.58, 0.45))
		"moonlight_pearl":
			# Dreamy oversized cosmic starry-galaxy eyes + twin star catchlights!
			var star_c := BoxMesh.new()
			star_c.size = Vector3(0.044, 0.044, 0.022)
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, eye_m, eye_mat_shared, Vector3(side * 0.104, 0.162, 0.252), Vector3.ZERO, Vector3(1.16, 1.32, 0.55))
				_add_piece(face_root, star_c, gem_mat, Vector3(side * 0.104, 0.148, 0.278), Vector3(0.0, 0.0, PI * 0.25))
				_add_piece(face_root, glint_m, glint_mat_shared, Vector3(side * 0.086, 0.188, 0.285), Vector3.ZERO, Vector3.ONE * 1.05)
				_add_piece(face_root, glint_m, accent_mat, Vector3(side * 0.120, 0.172, 0.283), Vector3.ZERO, Vector3.ONE * 0.60)
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.104, 0.265), Vector3.ZERO, Vector3(1.20, 0.58, 0.45))
		"azure_flame":
			# Serene shimmering jade-gold eyes
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, eye_m, eye_mat_shared, Vector3(side * 0.104, 0.162, 0.252), Vector3.ZERO, Vector3(1.06, 1.18, 0.55))
				_add_piece(face_root, glint_m, flame_mat, Vector3(side * 0.104, 0.146, 0.278), Vector3.ZERO, Vector3.ONE * 0.95)
				_add_piece(face_root, glint_m, glint_mat_shared, Vector3(side * 0.090, 0.184, 0.282), Vector3.ZERO, Vector3.ONE * 0.85)
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.106, 0.265), Vector3.ZERO, Vector3(1.18, 0.55, 0.45))
		_:
			# Classic bright round eyes + double catchlights + gentle smile
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, eye_m, eye_mat_shared, Vector3(side * 0.102, 0.160, 0.254), Vector3.ZERO, Vector3(1.04, 1.18, 0.55))
				_add_piece(face_root, glint_m, glint_mat_shared, Vector3(side * 0.088, 0.184, 0.282))
				_add_piece(face_root, glint_m, glint_mat_shared, Vector3(side * 0.116, 0.138, 0.280), Vector3.ZERO, Vector3.ONE * 0.58)
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.106, 0.264), Vector3.ZERO, Vector3(1.15, 0.55, 0.45))

func _rebuild_costume(skin_id: String, skin: Dictionary) -> void:
	if not is_instance_valid(costume_root):
		return
	for c in costume_root.get_children():
		c.queue_free()
	hat_charm = null
	left_wings.clear()
	right_wings.clear()
	extra_halos.clear()
	sway_parts.clear()

	# 1. Outfit / Collar / Cape / Wings / Tail per Skin (Tier 1 -> Tier 5 opulence scaling!)
	var collar_m := CylinderMesh.new()
	collar_m.top_radius = 0.245
	collar_m.bottom_radius = 0.335
	collar_m.height = 0.12
	collar_m.radial_segments = 18

	match skin_id:
		"sakura_blush":
			# Tier 2: Two-tone layered sakura petal collar + twin back ribbon streamers + pearl brooch
			var petal_pink := _make_emissive_mat(Color("#f48fb4"), 0.18)
			var petal_m := SphereMesh.new()
			petal_m.radius = 0.092; petal_m.height = 0.072
			for pi in 8:
				var a := TAU * float(pi) / 8.0
				var pmat := collar_mat if (pi % 2 == 0) else petal_pink
				_add_piece(costume_root, petal_m, pmat, Vector3(cos(a) * 0.29, 0.022, sin(a) * 0.29), Vector3(sin(a) * 0.25, 0.0, -cos(a) * 0.25), Vector3(1.18, 0.72, 1.18), true)
			var bow_m := SphereMesh.new()
			bow_m.radius = 0.056; bow_m.height = 0.078
			for sb: float in [-1.0, 1.0]:
				_add_piece(costume_root, bow_m, trim_mat, Vector3(sb * 0.075, 0.015, 0.312), Vector3(0.0, 0.0, -sb * 0.28), Vector3(1.28, 0.85, 0.52))
			var pearl_b := SphereMesh.new()
			pearl_b.radius = 0.040; pearl_b.height = 0.075
			_add_piece(costume_root, pearl_b, accent_mat, Vector3(0.0, 0.015, 0.326))
			_add_ribbon_streamer(costume_root, collar_mat, trim_mat, Vector3(-0.10, -0.02, -0.27), Vector3(0.25, 0.0, -0.18), 0.26, 0.0)
			_add_ribbon_streamer(costume_root, collar_mat, trim_mat, Vector3(0.10, -0.02, -0.27), Vector3(0.25, 0.0, 0.18), 0.26, 1.6)

		"lavender_mist":
			# Tier 2: Starry midnight-violet pleated shawl with gold star studs + hanging star brooch
			_add_piece(costume_root, collar_m, collar_mat, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, Vector3(1.04, 1.15, 1.04), true)
			var rim_ring := TorusMesh.new()
			rim_ring.inner_radius = 0.31; rim_ring.outer_radius = 0.34; rim_ring.rings = 18
			_add_piece(costume_root, rim_ring, accent_mat, Vector3(0.0, -0.04, 0.0), Vector3.ZERO, Vector3(1.0, 0.5, 1.0))
			var stud := SphereMesh.new()
			stud.radius = 0.022; stud.height = 0.044
			for si in 6:
				var a := TAU * float(si) / 6.0 + 0.52
				_add_piece(costume_root, stud, gem_mat if (si % 2 == 0) else accent_mat, Vector3(cos(a) * 0.305, 0.005, sin(a) * 0.305))
			_add_gem_star(costume_root, accent_mat, Vector3(0.0, 0.012, 0.325), 0.055)

		"mint_wisp":
			# Tier 2: Clover-leaf woodland collar + cute fluttering translucent fairy leaf-wings!
			var leaf_c := SphereMesh.new()
			leaf_c.radius = 0.088; leaf_c.height = 0.042
			for li in 6:
				var a := TAU * float(li) / 6.0
				_add_piece(costume_root, leaf_c, collar_mat if (li % 2 == 0) else trim_mat, Vector3(cos(a) * 0.27, 0.02, sin(a) * 0.27), Vector3(0.0, -a, 0.0), Vector3(1.32, 0.65, 0.85))
			var berry := SphereMesh.new()
			berry.radius = 0.036; berry.height = 0.072
			_add_piece(costume_root, berry, gem_mat, Vector3(0.0, 0.015, 0.315))
			# Cute woodland fairy leaf-wings spreading gracefully behind (flat front-to-back so silhouette reads clearly)!
			var lw_m := SphereMesh.new()
			lw_m.radius = 0.12; lw_m.height = 0.22
			for side: float in [-1.0, 1.0]:
				var wp := Node3D.new()
				wp.position = Vector3(side * 0.18, 0.06, -0.22)
				var base_r := Vector3(0.08, side * 0.22, 0.0)
				wp.rotation = base_r
				costume_root.add_child(wp)
				_add_piece(wp, lw_m, wing_mat, Vector3(side * 0.23, 0.08, 0.0), Vector3(0.0, 0.0, -side * 0.68), Vector3(0.85, 1.32, 0.20), true)
				_add_piece(wp, lw_m, trim_mat, Vector3(side * 0.18, -0.08, 0.0), Vector3(0.0, 0.0, side * 0.55), Vector3(0.72, 0.96, 0.18), true)
				var entry := {"node": wp, "base_rot": base_r, "amp": 0.26, "speed": 6.5, "phase_off": 0.0}
				if side < 0.0: left_wings.append(entry)
				else: right_wings.append(entry)

		"honey_pumpkin":
			# Tier 2: Autumn jagged leafy calyx collar + striped candy bow + glowing pumpkin button
			var leaf_p := CylinderMesh.new()
			leaf_p.top_radius = 0.018; leaf_p.bottom_radius = 0.065; leaf_p.height = 0.13; leaf_p.radial_segments = 6
			_add_piece(costume_root, collar_m, collar_mat, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, Vector3(1.0, 0.95, 1.0), true)
			for li in 7:
				var a := TAU * float(li) / 7.0
				_add_piece(costume_root, leaf_p, trim_mat, Vector3(cos(a) * 0.28, 0.055, sin(a) * 0.28), Vector3(sin(a) * 0.85, 0.0, -cos(a) * 0.85))
			var bow_p := SphereMesh.new()
			bow_p.radius = 0.055; bow_p.height = 0.075
			for sb: float in [-1.0, 1.0]:
				_add_piece(costume_root, bow_p, accent_mat, Vector3(sb * 0.075, 0.015, 0.312), Vector3(0.0, 0.0, -sb * 0.28), Vector3(1.25, 0.82, 0.52))
			var btn := SphereMesh.new()
			btn.radius = 0.038; btn.height = 0.076
			_add_piece(costume_root, btn, gem_mat, Vector3(0.0, 0.015, 0.326))

		"azure_flame":
			# Tier 3 (隐藏支线首通): Layered Hanfu Cloud-Collar (云肩) + Gold Tassels + Twin Flowing Jade Silk Streamers (仙气飘带)!
			_add_piece(costume_root, collar_m, collar_mat, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, Vector3(1.08, 1.22, 1.08), true)
			var cloud_lobe := SphereMesh.new()
			cloud_lobe.radius = 0.115; cloud_lobe.height = 0.052
			var tassel_m := CylinderMesh.new()
			tassel_m.top_radius = 0.010; tassel_m.bottom_radius = 0.024; tassel_m.height = 0.095; tassel_m.radial_segments = 6
			for ci in 4:
				var a := float(ci) * (PI * 0.5)
				_add_piece(costume_root, cloud_lobe, trim_mat, Vector3(cos(a) * 0.30, 0.035, sin(a) * 0.30), Vector3(0.0, -a, 0.0), Vector3(1.25, 0.65, 1.15), true)
				_add_piece(costume_root, tassel_m, accent_mat, Vector3(cos(a) * 0.35, -0.04, sin(a) * 0.35))
			# Glowing coral-jade chest jade pendant
			var jade_p := TorusMesh.new()
			jade_p.inner_radius = 0.032; jade_p.outer_radius = 0.054; jade_p.rings = 14
			_add_piece(costume_root, jade_p, accent_mat, Vector3(0.0, 0.01, 0.335), Vector3(PI * 0.5, 0.0, 0.0))
			var jade_c := SphereMesh.new()
			jade_c.radius = 0.028; jade_c.height = 0.056
			_add_piece(costume_root, jade_c, gem_mat, Vector3(0.0, 0.01, 0.342))
			# Twin ethereal floating silk ribbons arching gracefully from shoulders
			var arch_m := TorusMesh.new()
			arch_m.inner_radius = 0.38; arch_m.outer_radius = 0.415; arch_m.rings = 24; arch_m.ring_segments = 8
			var ribbon_arch := _add_piece(costume_root, arch_m, wing_mat, Vector3(0.0, 0.16, -0.18), Vector3(0.55, 0.0, 0.0), Vector3(1.18, 0.65, 0.85))
			sway_parts.append({"node": ribbon_arch, "base_rot": Vector3(0.55, 0.0, 0.0), "amp_x": 0.10, "amp_z": 0.14, "speed": 2.6, "phase_off": 0.4})
			_add_ribbon_streamer(costume_root, wing_mat, accent_mat, Vector3(-0.24, 0.02, -0.22), Vector3(0.28, 0.15, -0.32), 0.38, 0.0)
			_add_ribbon_streamer(costume_root, wing_mat, accent_mat, Vector3(0.24, 0.02, -0.22), Vector3(0.28, -0.15, 0.32), 0.38, 2.0)

		"crimson_ember":
			# Tier 4 (困难 2 胜): Royal Gothic High-Collar Ruffled Cape + Ruby Heart Brooch + Articulated Crimson-Gold Bat Wings + Heart-Tipped Imp Tail!
			_add_piece(costume_root, collar_m, collar_mat, Vector3(0.0, 0.015, 0.0), Vector3.ZERO, Vector3(1.12, 1.25, 1.12), true)
			# Standing velvet royal gothic collar behind head
			var hc_m := CylinderMesh.new()
			hc_m.top_radius = 0.36; hc_m.bottom_radius = 0.25; hc_m.height = 0.22; hc_m.radial_segments = 14
			_add_piece(costume_root, hc_m, trim_mat, Vector3(0.0, 0.12, -0.11), Vector3(-0.24, 0.0, 0.0), Vector3(1.0, 1.0, 0.62), true)
			# Golden filigree spiked shoulder lace
			var spike_m := CylinderMesh.new()
			spike_m.top_radius = 0.008; spike_m.bottom_radius = 0.044; spike_m.height = 0.14; spike_m.radial_segments = 6
			for si in 8:
				var a := TAU * float(si) / 8.0
				_add_piece(costume_root, spike_m, accent_mat, Vector3(cos(a) * 0.31, 0.055, sin(a) * 0.31), Vector3(sin(a) * 0.65, 0.0, -cos(a) * 0.65))
			# Glowing ruby heart chest brooch
			_add_heart(costume_root, gem_mat, Vector3(0.0, 0.015, 0.355), 1.25)
			# Articulated crimson-and-gold ember bat-wings spreading wide!
			var bone_m := CylinderMesh.new()
			bone_m.top_radius = 0.015; bone_m.bottom_radius = 0.024; bone_m.height = 0.42; bone_m.radial_segments = 8
			var web_m := BoxMesh.new()
			web_m.size = Vector3(0.36, 0.25, 0.024)
			var web_tip := SphereMesh.new()
			web_tip.radius = 0.14; web_tip.height = 0.24
			for side: float in [-1.0, 1.0]:
				var wp := Node3D.new()
				wp.position = Vector3(side * 0.18, 0.08, -0.22)
				var base_r := Vector3(0.08, side * 0.22, 0.0)
				wp.rotation = base_r
				costume_root.add_child(wp)
				_add_piece(wp, bone_m, accent_mat, Vector3(side * 0.22, 0.18, 0.0), Vector3(0.0, 0.0, -side * 1.08))
				_add_piece(wp, bone_m, accent_mat, Vector3(side * 0.42, 0.16, 0.0), Vector3(0.0, 0.0, -side * 2.05), Vector3(0.85, 0.85, 0.85))
				_add_piece(wp, web_m, collar_mat, Vector3(side * 0.26, 0.04, -0.015), Vector3(0.0, 0.0, side * 0.20), Vector3(1.15, 0.95, 1.0), true)
				_add_piece(wp, web_tip, wing_mat, Vector3(side * 0.42, 0.10, -0.015), Vector3(0.0, 0.0, -side * 0.45), Vector3(1.15, 0.85, 0.18))
				_add_piece(wp, web_tip, gem_mat, Vector3(side * 0.24, -0.09, -0.015), Vector3(0.0, 0.0, side * 0.30), Vector3(0.75, 0.65, 0.16))
				var entry := {"node": wp, "base_rot": base_r, "amp": 0.32, "speed": 5.4, "phase_off": 0.0}
				if side < 0.0: left_wings.append(entry)
				else: right_wings.append(entry)
			# Cute curved devil tail with glowing ruby heart tip!
			var tail_pivot := Node3D.new()
			tail_pivot.position = Vector3(0.0, -0.14, -0.24)
			costume_root.add_child(tail_pivot)
			var t_seg := SphereMesh.new()
			t_seg.radius = 0.026; t_seg.height = 0.052
			for ti in 6:
				var ft := float(ti) / 5.0
				_add_piece(tail_pivot, t_seg, collar_mat, Vector3(sin(ft * PI) * 0.16, -0.04 + ft * 0.16, -0.06 - ft * 0.28))
			_add_heart(tail_pivot, gem_mat, Vector3(0.03, 0.15, -0.37), 1.15, Vector3(0.25, 0.0, -0.35))
			sway_parts.append({"node": tail_pivot, "base_rot": Vector3.ZERO, "amp_x": 0.10, "amp_z": 0.24, "speed": 4.2, "phase_off": 0.7})

		"frost_gold":
			# Tier 5 (极困难首胜): Royal Coronation Sapphire Cape + Snow-White Ermine Fur + Ornate Gold Pauldrons + Dual-Layer Seraphic Ice-Crystal Wings + Dual Astrolabe Halo!
			_add_piece(costume_root, collar_m, collar_mat, Vector3(0.0, 0.01, 0.0), Vector3.ZERO, Vector3(1.16, 1.32, 1.16), true)
			# Fluffy snow-white ermine fur collar puffs around neck
			var fur_m := SphereMesh.new()
			fur_m.radius = 0.072; fur_m.height = 0.115
			for fi in 10:
				var a := TAU * float(fi) / 10.0
				_add_piece(costume_root, fur_m, pearl_mat, Vector3(cos(a) * 0.275, 0.068, sin(a) * 0.275), Vector3.ZERO, Vector3(1.12, 0.88, 1.12))
			# Ornate twin gold royal pauldrons with sapphire gems & hanging gold tassels
			var pauldron_m := SphereMesh.new()
			pauldron_m.radius = 0.108; pauldron_m.height = 0.135
			var tassel_g := CylinderMesh.new()
			tassel_g.top_radius = 0.012; tassel_g.bottom_radius = 0.025; tassel_g.height = 0.10; tassel_g.radial_segments = 6
			for side: float in [-1.0, 1.0]:
				_add_piece(costume_root, pauldron_m, accent_mat, Vector3(side * 0.305, 0.088, 0.01), Vector3(0.0, 0.0, -side * 0.35), Vector3(1.15, 0.85, 1.05), true)
				_add_piece(costume_root, fur_m, gem_mat, Vector3(side * 0.335, 0.095, 0.06), Vector3.ZERO, Vector3(0.45, 0.45, 0.45))
				_add_piece(costume_root, tassel_g, accent_mat, Vector3(side * 0.34, -0.02, 0.01))
			# Royal sunburst chest crest
			_add_gem_star(costume_root, accent_mat, Vector3(0.0, 0.01, 0.365), 0.075)
			_add_gem_star(costume_root, gem_mat, Vector3(0.0, 0.01, 0.378), 0.042)
			# Flowing royal back cape banner
			_add_ribbon_streamer(costume_root, collar_mat, accent_mat, Vector3(0.0, 0.0, -0.30), Vector3(0.24, 0.0, 0.0), 0.42, 0.0)
			# Dual-Layer Seraphic Ice-Crystal & Gold Feathered Wings spreading wide!
			var ice_wing_mat := _make_emissive_mat(Color("#52cfff"), 0.45, 0.88)
			var feather_m := SphereMesh.new()
			feather_m.radius = 0.072; feather_m.height = 0.34
			for side: float in [-1.0, 1.0]:
				var wp := Node3D.new()
				wp.position = Vector3(side * 0.18, 0.09, -0.24)
				var base_r := Vector3(0.06, side * 0.20, 0.0)
				wp.rotation = base_r
				costume_root.add_child(wp)
				# Upper grand wing fan (4 crystal feathers + gold rib)
				for fi in 4:
					var ang := lerpf(1.05, 1.98, float(fi) / 3.0)
					var len_s := lerpf(1.48, 0.92, float(fi) / 3.0)
					var fmat := ice_wing_mat if (fi % 2 == 0) else pearl_mat
					_add_piece(wp, feather_m, fmat, Vector3(side * (0.24 + float(fi) * 0.065), 0.18 - float(fi) * 0.085, -0.02), Vector3(0.0, 0.0, -side * ang), Vector3(0.82, len_s, 0.26), true)
				# Gold wing spine filigree
				_add_piece(wp, feather_m, accent_mat, Vector3(side * 0.24, 0.19, 0.015), Vector3(0.0, 0.0, -side * 1.12), Vector3(0.36, 1.25, 0.25))
				# Lower mini seraph winglet
				for li in 2:
					_add_piece(wp, feather_m, collar_mat, Vector3(side * (0.20 + float(li) * 0.055), -0.10 - float(li) * 0.05, -0.01), Vector3(0.0, 0.0, -side * (2.30 + float(li) * 0.24)), Vector3(0.62, 0.76, 0.24), true)
				var entry := {"node": wp, "base_rot": base_r, "amp": 0.28, "speed": 4.8, "phase_off": 0.0}
				if side < 0.0: left_wings.append(entry)
				else: right_wings.append(entry)
			# Dual Counter-Rotating Astrolabe Halo behind head!
			var astro1 := TorusMesh.new()
			astro1.inner_radius = 0.34; astro1.outer_radius = 0.365; astro1.rings = 28; astro1.ring_segments = 8
			var h1 := _add_piece(costume_root, astro1, accent_mat, Vector3(0.0, 0.32, -0.20), Vector3(PI * 0.44, 0.0, 0.0))
			for si in 6:
				var a := TAU * float(si) / 6.0
				_add_gem_star(h1, gem_mat if (si % 2 == 0) else accent_mat, Vector3(cos(a) * 0.365, 0.0, sin(a) * 0.365), 0.042)
			extra_halos.append({"node": h1, "axis_speed": Vector3(0.0, 0.95, 0.0), "bob_amp": 0.025, "base_y": 0.32})
			var astro2 := TorusMesh.new()
			astro2.inner_radius = 0.24; astro2.outer_radius = 0.258; astro2.rings = 24; astro2.ring_segments = 8
			var h2 := _add_piece(costume_root, astro2, gem_mat, Vector3(0.0, 0.32, -0.22), Vector3(PI * 0.44, 0.0, 0.0))
			extra_halos.append({"node": h2, "axis_speed": Vector3(0.0, -1.55, 0.0), "bob_amp": 0.025, "base_y": 0.32})

		"moonlight_pearl":
			# Tier 5 ULTIMATE (极困难 3 胜 · 终极压轴): Starry-Galaxy Mantle + Pearl Necklace Garland + Aurora Pink Bow & Moon-Pearl Brooch + 4-Lobe Iridescent Aurora Butterfly Wings + Grand Celestial Moon-Phase Halo + Twin Swirling Aurora Ribbons!
			var pink_aurora := _make_emissive_mat(Color("#f46ec8"), 0.52, 0.88)
			var cyan_aurora := _make_emissive_mat(Color("#4ee2f5"), 0.55, 0.88)
			var indigo_wing := _make_emissive_mat(Color("#6b58d6"), 0.42, 0.90)
			var gold_celest := _make_emissive_mat(Color("#ffd970"), 0.58, 1.0, 0.55)
			_add_piece(costume_root, collar_m, collar_mat, Vector3(0.0, 0.01, 0.0), Vector3.ZERO, Vector3(1.18, 1.35, 1.18), true)
			# Scalloped golden starlight trim & star studs on galaxy mantle
			var pearl_b := SphereMesh.new()
			pearl_b.radius = 0.036; pearl_b.height = 0.072
			for pi in 12:
				var a := TAU * float(pi) / 12.0
				_add_piece(costume_root, pearl_b, pearl_mat, Vector3(cos(a) * 0.272, 0.068, sin(a) * 0.272))
				if pi % 2 == 0:
					_add_piece(costume_root, pearl_b, gold_celest if (pi % 4 == 0) else cyan_aurora, Vector3(cos(a) * 0.34, -0.028, sin(a) * 0.34), Vector3.ZERO, Vector3.ONE * 0.72)
			# Lush aurora-pink silk chest bow + glowing moon-pearl centerpiece
			var bow_l := SphereMesh.new()
			bow_l.radius = 0.072; bow_l.height = 0.095
			for sb: float in [-1.0, 1.0]:
				_add_piece(costume_root, bow_l, pink_aurora, Vector3(sb * 0.095, 0.015, 0.34), Vector3(0.0, 0.0, -sb * 0.28), Vector3(1.35, 0.85, 0.45))
			var moon_p := SphereMesh.new()
			moon_p.radius = 0.052; moon_p.height = 0.104
			_add_piece(costume_root, moon_p, cyan_aurora, Vector3(0.0, 0.015, 0.365))
			# Twin swirling iridescent aurora silk streamers behind
			_add_ribbon_streamer(costume_root, pink_aurora, cyan_aurora, Vector3(-0.24, 0.02, -0.24), Vector3(0.28, 0.18, -0.30), 0.44, 0.0)
			_add_ribbon_streamer(costume_root, cyan_aurora, pink_aurora, Vector3(0.24, 0.02, -0.24), Vector3(0.28, -0.18, 0.30), 0.44, 1.8)
			# Lush 4-Lobe Iridescent Aurora Butterfly Fairy Wings spreading WIDE & vibrantly!
			var wing_upper := SphereMesh.new()
			wing_upper.radius = 0.185; wing_upper.height = 0.255
			var wing_lower := SphereMesh.new()
			wing_lower.radius = 0.14; wing_lower.height = 0.205
			var spot_m := SphereMesh.new()
			spot_m.radius = 0.052; spot_m.height = 0.052
			for side: float in [-1.0, 1.0]:
				var wp := Node3D.new()
				wp.position = Vector3(side * 0.19, 0.08, -0.24)
				var base_r := Vector3(0.06, side * 0.22, 0.0)
				wp.rotation = base_r
				costume_root.add_child(wp)
				# Upper cosmic-indigo main wing + vivid aurora-pink inner lobe + cyan eye-spot + gold star!
				_add_piece(wp, wing_upper, indigo_wing, Vector3(side * 0.30, 0.16, -0.02), Vector3(0.0, 0.0, -side * 0.42), Vector3(1.38, 1.05, 0.14), true)
				_add_piece(wp, wing_upper, pink_aurora, Vector3(side * 0.28, 0.15, 0.0), Vector3(0.0, 0.0, -side * 0.42), Vector3(0.95, 0.72, 0.16))
				_add_piece(wp, spot_m, cyan_aurora, Vector3(side * 0.38, 0.20, 0.018), Vector3.ZERO, Vector3(1.0, 1.0, 0.32))
				_add_piece(wp, spot_m, gold_celest, Vector3(side * 0.38, 0.20, 0.026), Vector3.ZERO, Vector3(0.55, 0.55, 0.32))
				# Lower cyan-violet swallowtail winglet + pink spot + gold star tail tip
				_add_piece(wp, wing_lower, cyan_aurora, Vector3(side * 0.24, -0.11, -0.02), Vector3(0.0, 0.0, side * 0.32), Vector3(1.20, 1.15, 0.14), true)
				_add_piece(wp, spot_m, pink_aurora, Vector3(side * 0.26, -0.15, 0.012), Vector3.ZERO, Vector3(0.75, 0.75, 0.32))
				_add_gem_star(wp, gold_celest, Vector3(side * 0.30, -0.25, 0.0), 0.048)
				var entry := {"node": wp, "base_rot": base_r, "amp": 0.32, "speed": 5.0, "phase_off": 0.0}
				if side < 0.0: left_wings.append(entry)
				else: right_wings.append(entry)
			# Grand Celestial Moon-Phase Halo behind head (rotating gold-silver filigree ring + 4 miniature moon/star medallions!)
			var cel_ring := TorusMesh.new()
			cel_ring.inner_radius = 0.39; cel_ring.outer_radius = 0.415; cel_ring.rings = 32; cel_ring.ring_segments = 8
			var ch := _add_piece(costume_root, cel_ring, gold_celest, Vector3(0.0, 0.34, -0.22), Vector3(PI * 0.45, 0.0, 0.0))
			for mi in 4:
				var a := float(mi) * (PI * 0.5)
				var p := Vector3(cos(a) * 0.415, 0.0, sin(a) * 0.415)
				if mi % 2 == 0:
					_add_crescent_moon(ch, pearl_mat, p, 0.055, 0.016, Vector3(PI * 0.5, a, 0.0))
				else:
					_add_gem_star(ch, pink_aurora if mi == 1 else cyan_aurora, p, 0.052)
			extra_halos.append({"node": ch, "axis_speed": Vector3(0.0, 0.85, 0.0), "bob_amp": 0.030, "base_y": 0.34})
			var inner_cel := TorusMesh.new()
			inner_cel.inner_radius = 0.27; inner_cel.outer_radius = 0.286; inner_cel.rings = 24; inner_cel.ring_segments = 8
			var ch2 := _add_piece(costume_root, inner_cel, pink_aurora, Vector3(0.0, 0.34, -0.24), Vector3(PI * 0.45, 0.0, 0.0))
			extra_halos.append({"node": ch2, "axis_speed": Vector3(0.0, -1.35, 0.0), "bob_amp": 0.030, "base_y": 0.34})

		_:
			# Tier 1 Default: Classic cozy watcher capelet + bow + brass chest bell
			_add_piece(costume_root, collar_m, collar_mat, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, Vector3.ONE, true)
			var bow_m := SphereMesh.new()
			bow_m.radius = 0.048; bow_m.height = 0.072
			for side_b: float in [-1.0, 1.0]:
				_add_piece(costume_root, bow_m, trim_mat, Vector3(side_b * 0.072, 0.015, 0.302), Vector3(0.0, 0.0, -side_b * 0.26), Vector3(1.25, 0.85, 0.52))
			var bell_m := SphereMesh.new()
			bell_m.radius = 0.042; bell_m.height = 0.084
			_add_piece(costume_root, bell_m, accent_mat, Vector3(0.0, 0.008, 0.320))

	# 2. Distinct Headgear / Crown / Diadem per Skin
	var hat_root := Node3D.new()
	costume_root.add_child(hat_root)
	match skin_id:
		"sakura_blush":
			# Tier 2: Slanted Cherry Beret + Sculpted 5-Petal Sakura Blossom + Twin Silk Ribbon Bow!
			hat_root.position = Vector3(-0.08, 0.37, -0.01)
			hat_root.rotation = Vector3(-0.08, 0.12, 0.26)
			var beret_m := SphereMesh.new()
			beret_m.radius = 0.24; beret_m.height = 0.16
			_add_piece(hat_root, beret_m, collar_mat, Vector3(0.0, 0.055, 0.0), Vector3.ZERO, Vector3(1.14, 0.72, 1.08), true)
			var stem := CylinderMesh.new()
			stem.top_radius = 0.016; stem.bottom_radius = 0.022; stem.height = 0.07
			_add_piece(hat_root, stem, trim_mat, Vector3(0.0, 0.125, 0.0))
			hat_charm = _add_sakura_blossom(hat_root, trim_mat, accent_mat, Vector3(0.11, 0.11, 0.14), Vector3(0.55, 0.25, -0.35), 1.35)
			var leaf_s := SphereMesh.new()
			leaf_s.radius = 0.048; leaf_s.height = 0.022
			var leaf_mat := _make_emissive_mat(Color("#7ee0a0"), 0.55)
			_add_piece(hat_root, leaf_s, leaf_mat, Vector3(0.19, 0.09, 0.12), Vector3(0.3, 0.0, -0.45), Vector3(1.3, 0.5, 0.7))

		"lavender_mist":
			# Tier 2: Tall Curled Starry Astronomer Witch Hat + Dangling Sculpted Crescent Moon & Star!
			hat_root.position = Vector3(-0.085, 0.37, -0.02)
			hat_root.rotation = Vector3(-0.08, 0.14, 0.24)
			var brim_m := CylinderMesh.new()
			brim_m.top_radius = 0.27; brim_m.bottom_radius = 0.285; brim_m.height = 0.026; brim_m.radial_segments = 20
			_add_piece(hat_root, brim_m, collar_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, true)
			var band_m := CylinderMesh.new()
			band_m.top_radius = 0.142; band_m.bottom_radius = 0.158; band_m.height = 0.048; band_m.radial_segments = 18
			_add_piece(hat_root, band_m, accent_mat, Vector3(0.0, 0.032, 0.0))
			var cone1 := CylinderMesh.new()
			cone1.top_radius = 0.068; cone1.bottom_radius = 0.146; cone1.height = 0.22; cone1.radial_segments = 16
			_add_piece(hat_root, cone1, collar_mat, Vector3(0.0, 0.14, 0.0), Vector3.ZERO, Vector3.ONE, true)
			# Cute bent/curled wizard tip!
			var cone2 := CylinderMesh.new()
			cone2.top_radius = 0.012; cone2.bottom_radius = 0.068; cone2.height = 0.20; cone2.radial_segments = 14
			_add_piece(hat_root, cone2, trim_mat, Vector3(0.06, 0.31, -0.02), Vector3(0.08, 0.0, -0.58), Vector3.ONE, true)
			hat_charm = _add_crescent_moon(hat_root, accent_mat, Vector3(0.16, 0.34, 0.04), 0.068, 0.018, Vector3(0.0, 0.3, -0.2))
			_add_gem_star(hat_root, gem_mat, Vector3(0.0, 0.045, 0.16), 0.048)

		"mint_wisp":
			# Tier 2: Plump Spotted Woodland Mushroom Cap + Cute Red Berry + Twin Sprouting Leaves + Cyan Dewdrop!
			hat_root.position = Vector3(-0.03, 0.36, 0.0)
			hat_root.rotation = Vector3(-0.05, 0.0, 0.12)
			var cap_m := SphereMesh.new()
			cap_m.radius = 0.295; cap_m.height = 0.24
			_add_piece(hat_root, cap_m, collar_mat, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, Vector3(1.14, 0.82, 1.14), true)
			var gill_m := CylinderMesh.new()
			gill_m.top_radius = 0.29; gill_m.bottom_radius = 0.24; gill_m.height = 0.04; gill_m.radial_segments = 18
			_add_piece(hat_root, gill_m, pearl_mat, Vector3(0.0, -0.02, 0.0))
			var spot_m := SphereMesh.new()
			spot_m.radius = 0.046; spot_m.height = 0.026
			for si in 6:
				var sa := TAU * float(si) / 6.0 + 0.3
				_add_piece(hat_root, spot_m, pearl_mat, Vector3(cos(sa) * 0.24, 0.09, sin(sa) * 0.24), Vector3(sin(sa) * 0.45, 0.0, -cos(sa) * 0.45))
			# Cute tiny red berry/ladybug + twin sprouting leaves!
			var berry_h := SphereMesh.new()
			berry_h.radius = 0.044; berry_h.height = 0.066
			_add_piece(hat_root, berry_h, gem_mat, Vector3(-0.14, 0.145, 0.13), Vector3.ZERO, Vector3.ONE, true)
			var leaf_m := SphereMesh.new()
			leaf_m.radius = 0.070; leaf_m.height = 0.028
			hat_charm = _add_piece(hat_root, leaf_m, trim_mat, Vector3(0.07, 0.185, 0.0), Vector3(0.0, 0.0, -0.45), Vector3(1.45, 0.5, 0.72))
			_add_piece(hat_root, leaf_m, accent_mat, Vector3(-0.04, 0.195, -0.02), Vector3(0.0, 0.3, 0.55), Vector3(1.15, 0.45, 0.65))

		"honey_pumpkin":
			# Tier 2: Sculpted 8-Ribbed Pumpkin Beret + Emerald Calyx + Curled Gold Vine + Hanging Mini Lantern!
			hat_root.position = Vector3(-0.03, 0.36, 0.0)
			hat_root.rotation = Vector3(-0.05, 0.0, 0.13)
			var rib_m := SphereMesh.new()
			rib_m.radius = 0.115; rib_m.height = 0.19
			for ri in 8:
				var ra := TAU * float(ri) / 8.0
				_add_piece(hat_root, rib_m, collar_mat, Vector3(cos(ra) * 0.125, 0.06, sin(ra) * 0.125), Vector3.ZERO, Vector3(1.0, 0.85, 1.0))
			var stalk_m := CylinderMesh.new()
			stalk_m.top_radius = 0.026; stalk_m.bottom_radius = 0.055; stalk_m.height = 0.18; stalk_m.radial_segments = 8
			_add_piece(hat_root, stalk_m, trim_mat, Vector3(0.02, 0.16, 0.0), Vector3(0.15, 0.0, -0.32), Vector3.ONE, true)
			var curl_m := TorusMesh.new()
			curl_m.inner_radius = 0.042; curl_m.outer_radius = 0.060
			_add_piece(hat_root, curl_m, trim_mat, Vector3(0.12, 0.16, 0.04), Vector3(0.6, 0.4, 0.0))
			hat_charm = _add_lantern_charm(hat_root, collar_mat, accent_mat, trim_mat, Vector3(0.24, 0.06, 0.08), 0.2)

		"azure_flame":
			# Tier 3: Exquisite Gold-Rimmed Jade Bamboo Hat (青玉斗笠) + Translucent Cyan Veil + Dual Hanging Glowing Palace Lanterns!
			hat_root.position = Vector3(0.0, 0.37, 0.0)
			hat_root.rotation = Vector3(-0.06, 0.0, 0.05)
			var bamboo_m := CylinderMesh.new()
			bamboo_m.top_radius = 0.024; bamboo_m.bottom_radius = 0.40; bamboo_m.height = 0.185; bamboo_m.radial_segments = 18
			_add_piece(hat_root, bamboo_m, collar_mat, Vector3(0.0, 0.08, 0.0), Vector3.ZERO, Vector3.ONE, true)
			# Gold rim ring & lotus finial top
			var brim_ring := TorusMesh.new()
			brim_ring.inner_radius = 0.385; brim_ring.outer_radius = 0.410; brim_ring.rings = 24; brim_ring.ring_segments = 8
			_add_piece(hat_root, brim_ring, accent_mat, Vector3(0.0, -0.01, 0.0))
			var finial := SphereMesh.new()
			finial.radius = 0.052; finial.height = 0.095
			hat_charm = _add_piece(hat_root, finial, accent_mat, Vector3(0.0, 0.20, 0.0))
			# Translucent cyan veil curtains draping down back/sides of bamboo hat
			var veil_m := CylinderMesh.new()
			veil_m.top_radius = 0.36; veil_m.bottom_radius = 0.42; veil_m.height = 0.24; veil_m.radial_segments = 14
			_add_piece(hat_root, veil_m, wing_mat, Vector3(0.0, -0.13, -0.06), Vector3.ZERO, Vector3(0.95, 1.0, 0.65))
			# TWO hanging glowing palace lanterns off left & right brim!
			var lantern_glow := _make_emissive_mat(Color("#ffcf6e"), 2.15)
			_add_lantern_charm(hat_root, gem_mat, lantern_glow, accent_mat, Vector3(0.36, -0.01, 0.12), 0.0)
			_add_lantern_charm(hat_root, gem_mat, flame_mat, accent_mat, Vector3(-0.36, -0.01, 0.12), 2.2)

		"crimson_ember":
			# Tier 4 (困难 2 胜): Sculpted Twin Curved Demon-Princess Horns with Gold Filigree Rings + Floating Ruby-Gold Flaming Tiara!
			hat_root.position = Vector3(0.0, 0.33, 0.0)
			var h_base := CylinderMesh.new()
			h_base.top_radius = 0.044; h_base.bottom_radius = 0.072; h_base.height = 0.18; h_base.radial_segments = 10
			var h_tip := CylinderMesh.new()
			h_tip.top_radius = 0.010; h_tip.bottom_radius = 0.044; h_tip.height = 0.19; h_tip.radial_segments = 10
			var h_ring := TorusMesh.new()
			h_ring.inner_radius = 0.052; h_ring.outer_radius = 0.068; h_ring.rings = 14
			for sh: float in [-1.0, 1.0]:
				var hp := Node3D.new()
				hp.position = Vector3(sh * 0.155, 0.07, 0.02)
				hp.rotation = Vector3(-0.18, 0.0, -sh * 0.48)
				hat_root.add_child(hp)
				_add_piece(hp, h_base, trim_mat, Vector3(0.0, 0.06, 0.0), Vector3.ZERO, Vector3.ONE, true)
				_add_piece(hp, h_ring, accent_mat, Vector3(0.0, 0.04, 0.0))
				_add_piece(hp, h_ring, accent_mat, Vector3(0.0, 0.12, 0.0), Vector3.ZERO, Vector3.ONE * 0.85)
				_add_piece(hp, h_tip, collar_mat, Vector3(-sh * 0.04, 0.21, -0.02), Vector3(0.18, 0.0, sh * 0.42), Vector3.ONE, true)
			# Floating ruby-gold flaming tiara nestled between the horns!
			var tiara := Node3D.new()
			tiara.position = Vector3(0.0, 0.12, 0.06)
			hat_root.add_child(tiara)
			var t_band := TorusMesh.new()
			t_band.inner_radius = 0.11; t_band.outer_radius = 0.128; t_band.rings = 16
			_add_piece(tiara, t_band, accent_mat, Vector3.ZERO, Vector3(0.25, 0.0, 0.0))
			var t_pt := CylinderMesh.new()
			t_pt.top_radius = 0.008; t_pt.bottom_radius = 0.034; t_pt.height = 0.11; t_pt.radial_segments = 6
			for ti in 3:
				var x_off := float(ti - 1) * 0.078
				var h_scl := 1.25 if ti == 1 else 0.88
				_add_piece(tiara, t_pt, accent_mat, Vector3(x_off, 0.06 * h_scl, 0.06), Vector3(-0.15, 0.0, -x_off * 1.4), Vector3(1.0, h_scl, 1.0))
			hat_charm = _add_heart(tiara, gem_mat, Vector3(0.0, 0.145, 0.075), 1.05)

		"frost_gold":
			# Tier 5 (极困难首胜): 7-Pointed Royal Jeweled Imperial Crown + Sapphire Velvet Cushion + Alternating Gems + Floating Rotating Ice-Star!
			hat_root.position = Vector3(0.0, 0.36, 0.0)
			hat_root.rotation = Vector3(-0.06, 0.0, 0.04)
			var band := CylinderMesh.new()
			band.top_radius = 0.215; band.bottom_radius = 0.188; band.height = 0.095; band.radial_segments = 20
			_add_piece(hat_root, band, accent_mat, Vector3(0.0, 0.03, 0.0), Vector3.ZERO, Vector3.ONE, true)
			# Royal sapphire velvet inner dome cushion
			var cush := SphereMesh.new()
			cush.radius = 0.175; cush.height = 0.19
			_add_piece(hat_root, cush, collar_mat, Vector3(0.0, 0.09, 0.0))
			# 7 golden crown spires + alternating sapphire/rose/ice gems!
			var rose_gem := _make_emissive_mat(Color("#ff78b8"), 1.85)
			var pt_m := CylinderMesh.new()
			pt_m.top_radius = 0.012; pt_m.bottom_radius = 0.046; pt_m.height = 0.155; pt_m.radial_segments = 6
			var orb_m := SphereMesh.new()
			orb_m.radius = 0.028; orb_m.height = 0.056
			for ci in 7:
				var ca := TAU * float(ci) / 7.0
				var g_use := gem_mat if (ci % 2 == 0) else rose_gem
				_add_piece(hat_root, pt_m, accent_mat, Vector3(cos(ca) * 0.185, 0.125, sin(ca) * 0.185), Vector3(sin(ca) * 0.18, 0.0, -cos(ca) * 0.18))
				_add_piece(hat_root, orb_m, g_use, Vector3(cos(ca) * 0.205, 0.21, sin(ca) * 0.205))
				_add_piece(hat_root, orb_m, pearl_mat, Vector3(cos(ca) * 0.205, 0.03, sin(ca) * 0.205), Vector3.ZERO, Vector3.ONE * 0.72)
			# Floating rotating imperial ice-star finial crowning the dome!
			hat_charm = _add_gem_star(hat_root, gem_mat, Vector3(0.0, 0.275, 0.0), 0.092)

		"moonlight_pearl":
			# Tier 5 ULTIMATE (极困难 3 胜): Sculpted Grand Crescent Moon Diadem opening UPWARD + Aurora Gemstones + Pearl Teardrops + Floating Ringed Mini-Planet!
			hat_root.position = Vector3(0.0, 0.37, 0.0)
			hat_root.rotation = Vector3(-0.06, 0.0, 0.04)
			var pink_gem := _make_emissive_mat(Color("#f46ec8"), 0.85)
			var cyan_gem := _make_emissive_mat(Color("#4ce6f8"), 0.85)
			var silver_g := _make_emissive_mat(Color("#dce8ff"), 0.45, 1.0, 0.65)
			# Delicate silver-pearl diadem circlet
			var circ := TorusMesh.new()
			circ.inner_radius = 0.185; circ.outer_radius = 0.205; circ.rings = 24; circ.ring_segments = 8
			_add_piece(hat_root, circ, silver_g, Vector3(0.0, 0.02, 0.0))
			# Grand sculpted luminous crescent moon curving UPWARD cradling the ringed planet!
			_add_crescent_moon(hat_root, accent_mat, Vector3(0.0, 0.26, 0.03), 0.19, 0.044, Vector3(0.0, 0.0, -PI * 0.5))
			# Central aurora star-gem + pearl side teardrops
			_add_gem_star(hat_root, pink_gem, Vector3(0.0, 0.075, 0.195), 0.068)
			var drop := SphereMesh.new()
			drop.radius = 0.028; drop.height = 0.056
			for sd: float in [-1.0, 1.0]:
				_add_piece(hat_root, drop, cyan_gem, Vector3(sd * 0.14, 0.045, 0.15))
				_add_piece(hat_root, drop, pearl_mat, Vector3(sd * 0.21, 0.015, 0.04))
				# Mini dangling star charm off moon horns
				var st := _add_gem_star(hat_root, accent_mat, Vector3(sd * 0.19, 0.34, 0.06), 0.044)
				sway_parts.append({"node": st, "base_rot": Vector3.ZERO, "amp_x": 0.12, "amp_z": 0.20, "speed": 3.8, "phase_off": sd})
			# Floating ringed celestial mini-planet cradling inside the crescent!
			var planet := Node3D.new()
			planet.position = Vector3(0.0, 0.285, 0.04)
			hat_root.add_child(planet)
			var orb_p := SphereMesh.new()
			orb_p.radius = 0.066; orb_p.height = 0.132
			_add_piece(planet, orb_p, cyan_gem, Vector3.ZERO)
			var sat_ring := TorusMesh.new()
			sat_ring.inner_radius = 0.092; sat_ring.outer_radius = 0.112; sat_ring.rings = 18; sat_ring.ring_segments = 6
			_add_piece(planet, sat_ring, pink_gem, Vector3.ZERO, Vector3(0.45, 0.0, 0.35))
			hat_charm = planet

		_:
			# Tier 1 Default: Classic Tilted Watcher Witch Hat with Gold Buckle Band!
			hat_root.position = Vector3(-0.10, 0.37, -0.02)
			hat_root.rotation = Vector3(-0.08, 0.14, 0.28)
			var brim_m := CylinderMesh.new()
			brim_m.top_radius = 0.235; brim_m.bottom_radius = 0.250; brim_m.height = 0.025; brim_m.radial_segments = 18
			_add_piece(hat_root, brim_m, collar_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, true)
			var band_m := CylinderMesh.new()
			band_m.top_radius = 0.130; band_m.bottom_radius = 0.148; band_m.height = 0.044; band_m.radial_segments = 16
			_add_piece(hat_root, band_m, accent_mat, Vector3(0.0, 0.028, 0.0))
			var cone_m := CylinderMesh.new()
			cone_m.top_radius = 0.012; cone_m.bottom_radius = 0.138; cone_m.height = 0.25; cone_m.radial_segments = 16
			_add_piece(hat_root, cone_m, collar_mat, Vector3(0.0, 0.15, 0.0), Vector3.ZERO, Vector3.ONE, true)
			var charm_m := SphereMesh.new()
			charm_m.radius = 0.034; charm_m.height = 0.068
			hat_charm = _add_piece(hat_root, charm_m, accent_mat, Vector3(0.0, 0.285, 0.0))

func _rebuild_orbit_charms(skin_id: String, skin: Dictionary) -> void:
	if not is_instance_valid(orbit_root):
		return
	for c in orbit_root.get_children():
		c.queue_free()
	orbit_charms.clear()

	var tier: int = int(skin.get("tier", 1))
	var count := 3
	match skin_id:
		"moonlight_pearl": count = 8
		"frost_gold": count = 6
		"crimson_ember": count = 6
		"azure_flame": count = 5
		"sakura_blush", "lavender_mist", "mint_wisp", "honey_pumpkin": count = 4
		_: count = 3

	var palette: Array[Material] = [flame_mat, accent_mat, gem_mat]
	if skin_id == "moonlight_pearl":
		palette = [
			_make_emissive_mat(Color("#7ef7ff"), 2.1),
			_make_emissive_mat(Color("#ff9ee0"), 2.1),
			_make_emissive_mat(Color("#ffe89c"), 2.1),
			_make_emissive_mat(Color("#caa6ff"), 2.1),
		]
	elif skin_id == "frost_gold":
		palette = [
			accent_mat,
			gem_mat,
			_make_emissive_mat(Color("#ff9ed0"), 1.9),
			pearl_mat,
		]

	var mote_m := SphereMesh.new()
	mote_m.radius = 0.028; mote_m.height = 0.056
	var shard_m := CylinderMesh.new()
	shard_m.top_radius = 0.004; shard_m.bottom_radius = 0.026; shard_m.height = 0.075; shard_m.radial_segments = 4
	var petal_m := SphereMesh.new()
	petal_m.radius = 0.032; petal_m.height = 0.016

	for i in count:
		var mat_use: Material = palette[i % palette.size()]
		var holder := Node3D.new()
		orbit_root.add_child(holder)
		match skin_id:
			"sakura_blush":
				_add_piece(holder, petal_m, mat_use, Vector3.ZERO, Vector3(0.4, 0.0, 0.3), Vector3(1.3, 0.5, 0.9))
			"lavender_mist":
				_add_gem_star(holder, mat_use, Vector3.ZERO, 0.038)
			"crimson_ember":
				_add_piece(holder, shard_m, mat_use, Vector3.ZERO, Vector3(0.0, 0.0, 0.25))
			"frost_gold":
				if i % 2 == 0:
					_add_gem_star(holder, mat_use, Vector3.ZERO, 0.044)
				else:
					_add_piece(holder, shard_m, mat_use, Vector3.ZERO)
			"moonlight_pearl":
				if i % 4 == 0:
					_add_crescent_moon(holder, mat_use, Vector3.ZERO, 0.036, 0.011)
				elif i % 2 == 1:
					_add_gem_star(holder, mat_use, Vector3.ZERO, 0.046)
				else:
					_add_piece(holder, mote_m, mat_use, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.15)
			_:
				_add_piece(holder, mote_m, mat_use, Vector3.ZERO)

		var r := 0.45 + float(tier - 1) * 0.038 + (0.06 if (i % 2 == 1 and tier >= 4) else 0.0)
		orbit_charms.append({
			"node": holder,
			"radius": r,
			"height": 0.08 + float(i % 3) * 0.07,
			"speed": (1.75 if (i % 2 == 0) else -1.35) if tier >= 5 else 1.85,
			"phase_off": float(i) * (TAU / float(count)),
			"bob_amp": 0.14 + float(tier - 1) * 0.02,
			"spin": 2.4 + float(i % 3) * 0.7,
		})

func _animate_ornaments(cast_kick := 0.0) -> void:
	if is_instance_valid(halo_ring) and halo_ring.visible:
		halo_ring.rotation.y = phase * 1.4
		halo_ring.position.y = (0.58 if active_skin_id in ["crimson_ember", "azure_flame"] else 0.45) + sin(phase * 4.2) * 0.022
	if is_instance_valid(hat_charm):
		hat_charm.scale = Vector3.ONE * (1.0 + sin(phase * 6.5) * 0.12 + cast_kick * 0.32)
		if active_skin_id in ["frost_gold", "moonlight_pearl"]:
			hat_charm.rotation.y = phase * 1.65
	# Animate articulated wings!
	for w: Dictionary in left_wings:
		var wn: Node3D = w.node
		if is_instance_valid(wn):
			var br: Vector3 = w.base_rot
			var flap := sin(phase * float(w.speed) + float(w.phase_off)) * (float(w.amp) + cast_kick * 0.35)
			wn.rotation = Vector3(br.x, br.y + flap, br.z + flap * 0.25)
	for w: Dictionary in right_wings:
		var wn: Node3D = w.node
		if is_instance_valid(wn):
			var br: Vector3 = w.base_rot
			var flap := sin(phase * float(w.speed) + float(w.phase_off)) * (float(w.amp) + cast_kick * 0.35)
			wn.rotation = Vector3(br.x, br.y - flap, br.z - flap * 0.25)
	# Animate counter-rotating celestial/astrolabe halos!
	for h: Dictionary in extra_halos:
		var hn: Node3D = h.node
		if is_instance_valid(hn):
			var spd: Vector3 = h.axis_speed
			hn.rotation.y = phase * spd.y
			hn.position.y = float(h.base_y) + sin(phase * 2.8) * float(h.bob_amp)
	# Animate swaying lanterns, silk ribbons, devil tail & charms
	for s: Dictionary in sway_parts:
		var sn: Node3D = s.node
		if is_instance_valid(sn):
			var br: Vector3 = s.base_rot
			var t := phase * float(s.speed) + float(s.phase_off)
			sn.rotation = Vector3(br.x + sin(t) * float(s.amp_x), br.y, br.z + cos(t * 0.85) * float(s.amp_z))
	# Animate tier-scaled orbiting charms
	for o: Dictionary in orbit_charms:
		var on: Node3D = o.node
		if is_instance_valid(on):
			var ang := phase * float(o.speed) + float(o.phase_off)
			var r := float(o.radius) + sin(phase * 2.4 + float(o.phase_off)) * 0.045
			on.position = Vector3(cos(ang) * r, float(o.height) + sin(phase * 3.2 + float(o.phase_off) * 1.7) * float(o.bob_amp), sin(ang) * r)
			on.rotation.y = phase * float(o.spin)
			on.scale = Vector3.ONE * (0.82 + sin(phase * 6.4 + float(o.phase_off)) * 0.22)

func snap_to_walker(walker: Node3D) -> void:
	if not is_instance_valid(walker):
		return
	var forward := Vector3(sin(walker.heading), 0.0, cos(walker.heading))
	var right := Vector3(forward.z, 0.0, -forward.x)
	global_position = walker.global_position + right * 0.72 - forward * 0.42 + Vector3.UP * FOLLOW_HEIGHT
	velocity = Vector3.ZERO
	clear_bolts()

func clear_bolts() -> void:
	for b: Dictionary in bolts:
		if is_instance_valid(b.get("mesh")):
			b.mesh.queue_free()
	bolts.clear()

func _build_cage() -> void:
	cage_root = Node3D.new()
	cage_root.name = "GhostCage"
	cage_root.top_level = true
	cage_root.visible = false
	add_child(cage_root)

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#262220")
	iron_mat.metallic = 0.65
	iron_mat.roughness = 0.45

	var trim_m := StandardMaterial3D.new()
	trim_m.albedo_color = Color("#7a6240")
	trim_m.metallic = 0.55
	trim_m.roughness = 0.38

	var lock_mat := StandardMaterial3D.new()
	lock_mat.albedo_color = Color("#ffb85c")
	lock_mat.emission_enabled = true
	lock_mat.emission = Color("#ff9d3b")
	lock_mat.emission_energy_multiplier = 1.8

	var base := MeshInstance3D.new()
	var base_m := CylinderMesh.new()
	base_m.top_radius = 0.58; base_m.bottom_radius = 0.62; base_m.height = 0.08; base_m.radial_segments = 16
	base.mesh = base_m
	base.material_override = iron_mat
	base.position = Vector3(0.0, 0.04, 0.0)
	cage_root.add_child(base)

	var bar_m := CylinderMesh.new()
	bar_m.top_radius = 0.022; bar_m.bottom_radius = 0.022; bar_m.height = 1.06; bar_m.radial_segments = 8
	for i in 8:
		var ang := float(i) * (TAU / 8.0)
		var bar := MeshInstance3D.new()
		bar.mesh = bar_m
		bar.material_override = iron_mat
		bar.position = Vector3(cos(ang) * 0.52, 0.58, sin(ang) * 0.52)
		cage_root.add_child(bar)

	for y_ring: float in [0.56, 1.08]:
		var hoop := MeshInstance3D.new()
		var hoop_m := TorusMesh.new()
		hoop_m.inner_radius = 0.50; hoop_m.outer_radius = 0.54; hoop_m.rings = 20; hoop_m.ring_segments = 8
		hoop.mesh = hoop_m
		hoop.material_override = trim_m
		hoop.position = Vector3(0.0, y_ring, 0.0)
		cage_root.add_child(hoop)

	var cap := MeshInstance3D.new()
	var cap_m := CylinderMesh.new()
	cap_m.top_radius = 0.14; cap_m.bottom_radius = 0.53; cap_m.height = 0.28; cap_m.radial_segments = 8
	cap.mesh = cap_m
	cap.material_override = iron_mat
	cap.position = Vector3(0.0, 1.24, 0.0)
	cage_root.add_child(cap)

	var top_ring := MeshInstance3D.new()
	var tr_m := TorusMesh.new()
	tr_m.inner_radius = 0.07; tr_m.outer_radius = 0.10; tr_m.rings = 14; tr_m.ring_segments = 8
	top_ring.mesh = tr_m
	top_ring.material_override = trim_m
	top_ring.position = Vector3(0.0, 1.44, 0.0)
	top_ring.rotation.x = PI * 0.5
	cage_root.add_child(top_ring)

	var lock := MeshInstance3D.new()
	var lock_m := BoxMesh.new()
	lock_m.size = Vector3(0.14, 0.17, 0.07)
	lock.mesh = lock_m
	lock.material_override = lock_mat
	lock.position = Vector3(0.0, 0.54, 0.54)
	cage_root.add_child(lock)
	cage_outline = preload("res://scripts/valley/look/VigilMark.gd").mark_prop(cage_root, cage_root)
	cage_outline.hide()

func set_caged(caged: bool, perch_pos := Vector3.ZERO, interactable := false) -> void:
	if not is_instance_valid(cage_root):
		return
	cage_root.visible = caged and visible
	cage_outline.visible = caged and interactable
	if caged and perch_pos != Vector3.ZERO:
		cage_root.global_position = perch_pos - Vector3.UP * 0.58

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
	var bob := Vector3(sin(phase * 1.35) * 0.08, sin(phase * 3.0) * 0.09, cos(phase * 1.15) * 0.08)
	global_position = perch_pos + bob
	if is_instance_valid(cage_root) and cage_root.visible:
		cage_root.global_position = perch_pos - Vector3.UP * 0.58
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
		scallops[i].position.y = -0.22 + sin(phase * 5.6 + float(i) * 0.85) * 0.030
	var arm_wave := sin(phase * 4.4) * 0.24
	left_hand.rotation.z = 0.62 + arm_wave
	right_hand.rotation.z = -0.62 - arm_wave
	var flame_pulse := 1.0 + sin(phase * 9.0) * 0.12
	head_flame.scale = Vector3(1.0 / sqrt(flame_pulse), flame_pulse, 1.0 / sqrt(flame_pulse))
	flame_tip.position.y = 0.16 + sin(phase * 7.2) * 0.042
	flame_tip.position.x = sin(phase * 5.1) * 0.022
	glow_light.light_energy = 1.95 + sin(phase * 5.0) * 0.25
	_animate_ornaments(0.0)

func step(delta: float, walker: Node3D, field: Node2D, bonus_damage := 0.0) -> void:
	if not visible or not is_instance_valid(walker):
		return
	phase += delta
	cast_anim = maxf(0.0, cast_anim - delta)
	attack_cooldown = maxf(0.0, attack_cooldown - delta)

	var forward := Vector3(sin(walker.heading), 0.0, cos(walker.heading))
	var right := Vector3(forward.z, 0.0, -forward.x)
	var orbit_x := 0.74 + sin(phase * 1.45) * 0.13
	var orbit_z := -0.42 + cos(phase * 1.15) * 0.14
	var target_pos := walker.global_position + right * orbit_x + forward * orbit_z + Vector3.UP * (FOLLOW_HEIGHT + sin(phase * 3.2) * 0.14)

	if global_position.distance_to(target_pos) > 14.0:
		global_position = target_pos
		velocity = Vector3.ZERO
	else:
		var spring := 6.5 if (field and field.night) else 4.8
		var prev := global_position
		global_position = global_position.lerp(target_pos, clampf(delta * spring, 0.0, 1.0))
		if delta > 0.0001:
			velocity = (global_position - prev) / delta

	if field == null or not field.night:
		twirl_cooldown -= delta
		if twirl_cooldown <= 0.0 and velocity.length() < 1.2:
			twirl_left = 0.55
			twirl_cooldown = 7.0 + fmod(phase * 1.7, 5.0)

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
				attack_cooldown = ATTACK_COOLDOWN * (0.80 if twin_bolts_unlocked else 1.0)
				cast_anim = 0.34
				var bolt_dmg := (BASE_DAMAGE + bonus_damage) * (1.30 if soul_siphon_unlocked else 1.0)
				_fire_spirit_bolt(target_foe, field, bolt_dmg)
				if twin_bolts_unlocked:
					var second_foe = _find_nearest_enemy(field, target_foe)
					_fire_spirit_bolt(second_foe if second_foe != null else target_foe, field, bolt_dmg * 0.70)
	elif velocity.length() > 0.45:
		var vel_flat := Vector3(velocity.x, 0.0, velocity.z)
		if vel_flat.length_squared() > 0.04:
			face_dir = vel_flat.normalized()

	var desired_yaw := atan2(face_dir.x, face_dir.z)
	if twirl_left > 0.0:
		twirl_left = maxf(0.0, twirl_left - delta)
		rig.rotation.y += delta * (TAU / 0.55)
	else:
		rig.rotation.y = lerp_angle(rig.rotation.y, desired_yaw, clampf(delta * 8.5, 0.0, 1.0))

	var cast_kick := sin((cast_anim / 0.34) * PI) if cast_anim > 0.0 else 0.0
	rig.rotation.x = clampf(velocity.length() * 0.045, 0.0, 0.26) + cast_kick * 0.28
	rig.position.z = 0.0
	rig.position.y = cast_kick * 0.12

	for i in scallops.size():
		scallops[i].position.y = -0.22 + sin(phase * 5.6 + float(i) * 0.85) * 0.030
	var arm_wave := sin(phase * 4.4) * 0.22 + cast_kick * 0.85
	left_hand.rotation.z = 0.62 + arm_wave
	right_hand.rotation.z = -0.62 - arm_wave
	left_hand.position.z = 0.115 + cast_kick * 0.14
	right_hand.position.z = 0.115 + cast_kick * 0.14

	var flame_pulse := 1.0 + sin(phase * 9.0) * 0.12 + cast_kick * 0.42
	head_flame.scale = Vector3(1.0 / sqrt(flame_pulse), flame_pulse, 1.0 / sqrt(flame_pulse))
	flame_tip.position.y = 0.16 + sin(phase * 7.2) * 0.045 + cast_kick * 0.08
	flame_tip.position.x = sin(phase * 5.1) * 0.022
	glow_light.light_energy = 1.75 + sin(phase * 5.0) * 0.20 + cast_kick * 1.25
	_animate_ornaments(cast_kick)

	_step_bolts(delta, field)

func _find_nearest_enemy(field: Node2D, excluded = null):
	var best = null
	var best_sq: float = (ATTACK_RANGE_M * float(field.UNITS)) ** 2
	var my_field: Vector2 = field.field_point(global_position)
	for foe in field.combat.enemies:
		if foe.removed or foe.health <= 0.0 or foe == excluded:
			continue
		var d_sq := my_field.distance_squared_to(foe.position)
		if d_sq < best_sq:
			best_sq = d_sq
			best = foe
	return best

func _fire_spirit_bolt(target_foe, field: Node2D, dmg: float) -> void:
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.135
	sm.height = 0.27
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
				var was_alive: bool = not foe.removed
				field.combat.damage_enemy(foe, float(b.damage), true, false, false)
				foe.burned = maxf(foe.burned, 2.0)
				if foe.kind == field.combat.Enemy.CRAWLER:
					foe.stagger = maxf(foe.stagger, 0.08)
				if frost_splash_unlocked:
					field.chill(foe, 0.30, 2.2)
					field.combat.add_ring(foe.position, 48.0, Color("#8ce0ff"), 0.38)
					for other in field.combat.enemies:
						if other != foe and not other.removed and other.position.distance_squared_to(foe.position) <= 48.0 ** 2:
							field.combat.damage_enemy(other, float(b.damage) * 0.45, true, false, false)
							field.chill(other, 0.30, 2.2)
				if soul_siphon_unlocked and was_alive and foe.removed:
					_siphon_kills += 1
					if _siphon_kills >= 5:
						_siphon_kills = 0
						field.combat.player_sys.player_hp = minf(field.combat.player_sys.player_hp_max, field.combat.player_sys.player_hp + 3.0)
						field.oil = minf(100.0, field.oil + 5.0)
						field.combat.add_ring(field.player, 28.0, Color("#ffe08a"), 0.35)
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
