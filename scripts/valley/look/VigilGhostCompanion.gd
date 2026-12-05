extends Node3D

const Specials := preload("res://scripts/valley/VigilSpecialMaterials.gd")
const LABEL_FONT: Font = preload("res://heading.tres")

const FOLLOW_HEIGHT := 1.38
const GHOST_SCALE := 0.66
const ATTACK_RANGE_M := 15.5
const ATTACK_COOLDOWN := 1.55
const BASE_DAMAGE := 14.0
const BOLT_SPEED_M := 21.0

var rig: Node3D
var head_flame: MeshInstance3D
var flame_tip: MeshInstance3D
var left_hand: MeshInstance3D
var right_hand: MeshInstance3D
var halo_ring: MeshInstance3D
var hat_charm: MeshInstance3D
var scallops: Array[MeshInstance3D] = []
var motes: Array[MeshInstance3D] = []
var body_mat := StandardMaterial3D.new()
var flame_mat := StandardMaterial3D.new()
var cheek_mat := StandardMaterial3D.new()
var collar_mat := StandardMaterial3D.new()
var accent_mat := StandardMaterial3D.new()
var eye_mat_shared := StandardMaterial3D.new()
var glint_mat_shared := StandardMaterial3D.new()
var ink_mat_shared := StandardMaterial3D.new()
var face_root: Node3D
var costume_root: Node3D
var glow_light := OmniLight3D.new()
var badge: Label3D
var cage_root: Node3D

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
	badge.position = Vector3(0.0, 0.82, 0.0)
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

	collar_mat.albedo_color = Color("#4a6274")
	collar_mat.roughness = 0.65
	collar_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON

	accent_mat.albedo_color = Color("#ffd56b")
	accent_mat.emission_enabled = true
	accent_mat.emission = Color("#ffd56b")
	accent_mat.emission_energy_multiplier = 1.45
	accent_mat.metallic = 0.35
	accent_mat.roughness = 0.28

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

	eye_mat_shared = eye_mat
	glint_mat_shared = glint_mat
	ink_mat_shared = ink_mat

	# 3. Dynamic face & costume containers (rebuilt per skin in apply_skin!)
	face_root = Node3D.new()
	face_root.name = "GhostFace"
	rig.add_child(face_root)
	costume_root = Node3D.new()
	costume_root.name = "GhostCostume"
	rig.add_child(costume_root)

	# 3.7 Delicate floating mini halo ring & 3 orbiting stardust motes
	halo_ring = MeshInstance3D.new()
	var halo_m := TorusMesh.new()
	halo_m.inner_radius = 0.115
	halo_m.outer_radius = 0.132
	halo_m.rings = 18
	halo_m.ring_segments = 8
	halo_ring.mesh = halo_m
	halo_ring.material_override = accent_mat
	halo_ring.position = Vector3(0.08, 0.43, -0.01)
	halo_ring.rotation = Vector3(0.22, 0.0, -0.18)
	halo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(halo_ring)

	var mote_m := SphereMesh.new()
	mote_m.radius = 0.026
	mote_m.height = 0.052
	for m_i in 3:
		var mote := MeshInstance3D.new()
		mote.mesh = mote_m
		mote.material_override = flame_mat
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(mote)
		motes.append(mote)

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
	head_flame.position = Vector3(0.08, 0.49, -0.01)
	head_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(head_flame)

	var f_tip := SphereMesh.new()
	f_tip.radius = 0.046
	f_tip.height = 0.105
	flame_tip = MeshInstance3D.new()
	flame_tip.mesh = f_tip
	flame_tip.material_override = flame_mat
	flame_tip.position = Vector3(0.08, 0.65, -0.01)
	flame_tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(flame_tip)

	# 6. Cozy spirit glow light
	glow_light.light_color = Color("#ffd873")
	glow_light.light_energy = 1.65
	glow_light.omni_range = 4.6
	glow_light.position = Vector3(0.0, 0.35, 0.0)
	rig.add_child(glow_light)

func apply_skin(skin_id: String) -> void:
	if active_skin_id == skin_id:
		return
	active_skin_id = skin_id
	var skin: Dictionary = Specials.skin_data(skin_id)
	var f_col: Color = skin.get("ghost_flame", Color("#ffd873"))
	var b_col: Color = skin.get("ghost_body", Color("#f7f1e3"))
	var c_col: Color = skin.get("ghost_cloak", skin.get("banner", Color("#4a6274")))
	var a_col: Color = skin.get("ghost_accent", f_col)
	body_mat.albedo_color = Color(b_col.r, b_col.g, b_col.b, 0.94)
	body_mat.emission = f_col.lerp(Color.WHITE, 0.45)
	flame_mat.albedo_color = f_col
	flame_mat.emission = f_col
	collar_mat.albedo_color = c_col
	accent_mat.albedo_color = a_col
	accent_mat.emission = a_col
	glow_light.light_color = f_col
	cheek_mat.albedo_color = f_col.lerp(Color("#ff9ea8"), 0.55)
	_rebuild_face(skin_id)
	_rebuild_costume(skin_id)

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
		ink.scale = Vector3(1.08, 1.08, 1.08)
		ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(ink)
	return mi

func _rebuild_face(skin_id: String) -> void:
	if not is_instance_valid(face_root):
		return
	for c in face_root.get_children():
		c.queue_free()
	var cheek_m := SphereMesh.new()
	cheek_m.radius = 0.040
	cheek_m.height = 0.050
	for side: float in [-1.0, 1.0]:
		var c_scl := Vector3(1.35, 0.82, 0.45) if skin_id == "sakura_blush" else Vector3(1.15, 0.72, 0.45)
		_add_piece(face_root, cheek_m, cheek_mat, Vector3(side * 0.155, 0.085, 0.215), Vector3.ZERO, c_scl)
	var eye_m := SphereMesh.new()
	eye_m.radius = 0.046
	eye_m.height = 0.105
	var glint_m := SphereMesh.new()
	glint_m.radius = 0.016
	glint_m.height = 0.032
	var bar_m := BoxMesh.new()
	bar_m.size = Vector3(0.082, 0.022, 0.026)
	var smile_m := TorusMesh.new()
	smile_m.inner_radius = 0.018
	smile_m.outer_radius = 0.030
	smile_m.rings = 10
	smile_m.ring_segments = 6
	match skin_id:
		"sakura_blush", "mint_wisp":
			# Happy curved ^ ^ eyes
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, bar_m, eye_mat_shared, Vector3(side * 0.080, 0.152, 0.246), Vector3(0.0, 0.0, 0.42))
				_add_piece(face_root, bar_m, eye_mat_shared, Vector3(side * 0.122, 0.152, 0.246), Vector3(0.0, 0.0, -0.42))
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.095, 0.248), Vector3.ZERO, Vector3(1.35, 0.62, 0.45))
		"lavender_mist":
			# Playful wink (^ on left, sparkling round eye on right)
			_add_piece(face_root, bar_m, eye_mat_shared, Vector3(-0.080, 0.152, 0.246), Vector3(0.0, 0.0, 0.42))
			_add_piece(face_root, bar_m, eye_mat_shared, Vector3(-0.122, 0.152, 0.246), Vector3(0.0, 0.0, -0.42))
			_add_piece(face_root, eye_m, eye_mat_shared, Vector3(0.098, 0.145, 0.238), Vector3.ZERO, Vector3(1.0, 1.18, 0.55))
			_add_piece(face_root, glint_m, glint_mat_shared, Vector3(0.085, 0.168, 0.264))
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.095, 0.248), Vector3(0.0, 0.0, 0.12), Vector3(1.20, 0.58, 0.45))
		"crimson_ember", "honey_pumpkin":
			# Mischievous angled brows & glowing cheeky grin
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, eye_m, eye_mat_shared, Vector3(side * 0.098, 0.142, 0.238), Vector3.ZERO, Vector3(1.05, 0.92, 0.55))
				_add_piece(face_root, glint_m, flame_mat, Vector3(side * 0.095, 0.152, 0.264), Vector3.ZERO, Vector3.ONE * 1.15)
				_add_piece(face_root, bar_m, eye_mat_shared, Vector3(side * 0.096, 0.205, 0.242), Vector3(0.0, 0.0, -side * 0.36))
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.092, 0.248), Vector3.ZERO, Vector3(1.65, 0.65, 0.45))
		"frost_gold":
			# Sparkling diamond-star eyes
			var star_m := BoxMesh.new()
			star_m.size = Vector3(0.068, 0.068, 0.032)
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, star_m, eye_mat_shared, Vector3(side * 0.098, 0.148, 0.242), Vector3(0.0, 0.0, PI * 0.25))
				_add_piece(face_root, glint_m, accent_mat, Vector3(side * 0.098, 0.148, 0.264), Vector3.ZERO, Vector3.ONE * 1.25)
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.096, 0.248), Vector3.ZERO, Vector3(1.15, 0.55, 0.45))
		_:
			# Classic bright round eyes + double catchlights + gentle smile
			for side: float in [-1.0, 1.0]:
				_add_piece(face_root, eye_m, eye_mat_shared, Vector3(side * 0.098, 0.145, 0.238), Vector3.ZERO, Vector3(1.0, 1.15, 0.55))
				_add_piece(face_root, glint_m, glint_mat_shared, Vector3(side * 0.085, 0.168, 0.264))
				_add_piece(face_root, glint_m, glint_mat_shared, Vector3(side * 0.112, 0.125, 0.262), Vector3.ZERO, Vector3.ONE * 0.55)
			_add_piece(face_root, smile_m, eye_mat_shared, Vector3(0.0, 0.095, 0.246), Vector3.ZERO, Vector3(1.15, 0.55, 0.45))

func _rebuild_costume(skin_id: String) -> void:
	if not is_instance_valid(costume_root):
		return
	for c in costume_root.get_children():
		c.queue_free()
	hat_charm = null
	# 1. Outfit / Collar / Scarf / Mantle
	var collar_m := CylinderMesh.new()
	collar_m.top_radius = 0.235
	collar_m.bottom_radius = 0.315
	collar_m.height = 0.115
	collar_m.radial_segments = 16
	if skin_id == "moonlight_pearl":
		# Cozy wrapped winter scarf + hanging scarf tail
		var scarf_m := TorusMesh.new()
		scarf_m.inner_radius = 0.21
		scarf_m.outer_radius = 0.29
		scarf_m.rings = 16
		scarf_m.ring_segments = 10
		_add_piece(costume_root, scarf_m, collar_mat, Vector3(0.0, 0.03, 0.0), Vector3.ZERO, Vector3(1.0, 1.15, 1.0), true)
		var tail_m := BoxMesh.new()
		tail_m.size = Vector3(0.11, 0.26, 0.04)
		_add_piece(costume_root, tail_m, collar_mat, Vector3(0.14, -0.09, 0.26), Vector3(0.15, 0.0, 0.18), Vector3.ONE, true)
		_add_piece(costume_root, tail_m, accent_mat, Vector3(0.15, -0.18, 0.27), Vector3(0.15, 0.0, 0.18), Vector3(1.05, 0.22, 1.15))
	elif skin_id == "frost_gold":
		# Royal mantle + twin miniature gold shoulder pauldrons
		_add_piece(costume_root, collar_m, collar_mat, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, Vector3(1.05, 1.15, 1.05), true)
		var pauldron_m := SphereMesh.new()
		pauldron_m.radius = 0.095
		pauldron_m.height = 0.12
		for side: float in [-1.0, 1.0]:
			_add_piece(costume_root, pauldron_m, accent_mat, Vector3(side * 0.27, 0.07, 0.02), Vector3(0.0, 0.0, -side * 0.35), Vector3(1.1, 0.85, 1.0), true)
	elif skin_id == "sakura_blush":
		# Frilly sakura petal collar + big chest ribbon
		var petal_m := SphereMesh.new()
		petal_m.radius = 0.085
		petal_m.height = 0.075
		for pi in 8:
			var a := TAU * float(pi) / 8.0
			_add_piece(costume_root, petal_m, collar_mat, Vector3(cos(a) * 0.26, 0.02, sin(a) * 0.26), Vector3.ZERO, Vector3(1.1, 0.7, 1.1))
		var gem_m := SphereMesh.new()
		gem_m.radius = 0.045
		gem_m.height = 0.085
		_add_piece(costume_root, gem_m, accent_mat, Vector3(0.0, 0.02, 0.305))
	elif skin_id == "crimson_ember":
		# Spiked imp collar
		_add_piece(costume_root, collar_m, collar_mat, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, Vector3.ONE, true)
		var spike_m := CylinderMesh.new()
		spike_m.top_radius = 0.008
		spike_m.bottom_radius = 0.042
		spike_m.height = 0.14
		for si in 6:
			var a := TAU * float(si) / 6.0
			_add_piece(costume_root, spike_m, accent_mat, Vector3(cos(a) * 0.28, 0.06, sin(a) * 0.28), Vector3(sin(a) * 0.55, 0.0, -cos(a) * 0.55))
	else:
		# Classic watcher capelet + bow + brass chest bell
		_add_piece(costume_root, collar_m, collar_mat, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, Vector3.ONE, true)
		var bow_m := SphereMesh.new()
		bow_m.radius = 0.048
		bow_m.height = 0.072
		for side_b: float in [-1.0, 1.0]:
			_add_piece(costume_root, bow_m, collar_mat, Vector3(side_b * 0.068, 0.015, 0.285), Vector3(0.0, 0.0, -side_b * 0.26), Vector3(1.25, 0.85, 0.52))
		var bell_m := SphereMesh.new()
		bell_m.radius = 0.042
		bell_m.height = 0.084
		_add_piece(costume_root, bell_m, accent_mat, Vector3(0.0, 0.008, 0.302))

	# 2. Distinct Headgear / Hat per Skin
	var hat_root := Node3D.new()
	costume_root.add_child(hat_root)
	match skin_id:
		"frost_gold":
			# Five-pointed Golden Royal Crown!
			hat_root.position = Vector3(-0.04, 0.34, 0.0)
			hat_root.rotation = Vector3(-0.06, 0.0, 0.12)
			var band := CylinderMesh.new()
			band.top_radius = 0.165; band.bottom_radius = 0.155; band.height = 0.085; band.radial_segments = 14
			_add_piece(hat_root, band, accent_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, true)
			var pt_m := CylinderMesh.new()
			pt_m.top_radius = 0.01; pt_m.bottom_radius = 0.045; pt_m.height = 0.12; pt_m.radial_segments = 6
			var orb_m := SphereMesh.new()
			orb_m.radius = 0.024; orb_m.height = 0.048
			for ci in 5:
				var ca := TAU * float(ci) / 5.0
				_add_piece(hat_root, pt_m, accent_mat, Vector3(cos(ca) * 0.14, 0.09, sin(ca) * 0.14))
				var tip := _add_piece(hat_root, orb_m, flame_mat, Vector3(cos(ca) * 0.14, 0.16, sin(ca) * 0.14))
				if ci == 0: hat_charm = tip
		"sakura_blush":
			# Slanted Cute Beret + Giant Twin Ribbon Bow!
			hat_root.position = Vector3(-0.09, 0.35, -0.02)
			hat_root.rotation = Vector3(-0.10, 0.12, 0.28)
			var beret_m := SphereMesh.new()
			beret_m.radius = 0.22; beret_m.height = 0.15
			_add_piece(hat_root, beret_m, collar_mat, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, Vector3(1.12, 0.72, 1.08), true)
			var stem := CylinderMesh.new()
			stem.top_radius = 0.015; stem.bottom_radius = 0.02; stem.height = 0.07
			_add_piece(hat_root, stem, collar_mat, Vector3(0.0, 0.12, 0.0))
			var bow_l := SphereMesh.new()
			bow_l.radius = 0.075; bow_l.height = 0.09
			for sb: float in [-1.0, 1.0]:
				_add_piece(hat_root, bow_l, accent_mat, Vector3(sb * 0.09, 0.08, 0.15), Vector3(0.0, 0.0, -sb * 0.35), Vector3(1.3, 0.85, 0.55), true)
			var b_center := SphereMesh.new()
			b_center.radius = 0.04; b_center.height = 0.08
			hat_charm = _add_piece(hat_root, b_center, flame_mat, Vector3(0.0, 0.08, 0.17))
		"mint_wisp":
			# Adorable Spotted Mushroom Cap Hat + Sprouting Green Leaf!
			hat_root.position = Vector3(-0.04, 0.34, 0.0)
			hat_root.rotation = Vector3(-0.06, 0.0, 0.14)
			var cap_m := SphereMesh.new()
			cap_m.radius = 0.27; cap_m.height = 0.22
			_add_piece(hat_root, cap_m, collar_mat, Vector3(0.0, 0.04, 0.0), Vector3.ZERO, Vector3(1.12, 0.80, 1.12), true)
			var spot_m := SphereMesh.new()
			spot_m.radius = 0.042; spot_m.height = 0.025
			for si in 5:
				var sa := TAU * float(si) / 5.0 + 0.3
				_add_piece(hat_root, spot_m, body_mat, Vector3(cos(sa) * 0.21, 0.08, sin(sa) * 0.21), Vector3(sin(sa) * 0.4, 0.0, -cos(sa) * 0.4))
			var leaf_m := SphereMesh.new()
			leaf_m.radius = 0.065; leaf_m.height = 0.03
			hat_charm = _add_piece(hat_root, leaf_m, accent_mat, Vector3(0.05, 0.17, 0.0), Vector3(0.0, 0.0, -0.45), Vector3(1.4, 0.5, 0.7))
		"honey_pumpkin":
			# Pumpkin Cap + Curled Vine Tendril!
			hat_root.position = Vector3(-0.04, 0.35, 0.0)
			hat_root.rotation = Vector3(-0.05, 0.0, 0.15)
			var rim_m := CylinderMesh.new()
			rim_m.top_radius = 0.19; rim_m.bottom_radius = 0.25; rim_m.height = 0.07; rim_m.radial_segments = 10
			_add_piece(hat_root, rim_m, collar_mat, Vector3(0.0, 0.02, 0.0), Vector3.ZERO, Vector3.ONE, true)
			var stalk_m := CylinderMesh.new()
			stalk_m.top_radius = 0.028; stalk_m.bottom_radius = 0.048; stalk_m.height = 0.16; stalk_m.radial_segments = 8
			_add_piece(hat_root, stalk_m, collar_mat, Vector3(0.02, 0.11, 0.0), Vector3(0.15, 0.0, -0.28), Vector3.ONE, true)
			var curl_m := TorusMesh.new()
			curl_m.inner_radius = 0.04; curl_m.outer_radius = 0.058
			hat_charm = _add_piece(hat_root, curl_m, accent_mat, Vector3(0.11, 0.12, 0.04), Vector3(0.6, 0.4, 0.0))
		"azure_flame":
			# Conical Bamboo Hat (小斗笠) + Hanging Paper Lantern!
			hat_root.position = Vector3(-0.03, 0.35, 0.0)
			hat_root.rotation = Vector3(-0.08, 0.0, 0.10)
			var bamboo_m := CylinderMesh.new()
			bamboo_m.top_radius = 0.02; bamboo_m.bottom_radius = 0.34; bamboo_m.height = 0.16; bamboo_m.radial_segments = 14
			_add_piece(hat_root, bamboo_m, collar_mat, Vector3(0.0, 0.07, 0.0), Vector3.ZERO, Vector3.ONE, true)
			var l_m := CylinderMesh.new()
			l_m.top_radius = 0.045; l_m.bottom_radius = 0.045; l_m.height = 0.095; l_m.radial_segments = 8
			hat_charm = _add_piece(hat_root, l_m, flame_mat, Vector3(0.28, -0.04, 0.10))
		"crimson_ember":
			# Twin Curved Imp Horns!
			hat_root.position = Vector3(0.0, 0.32, 0.0)
			var horn_m := CylinderMesh.new()
			horn_m.top_radius = 0.012; horn_m.bottom_radius = 0.058; horn_m.height = 0.22; horn_m.radial_segments = 8
			for sh: float in [-1.0, 1.0]:
				var h := _add_piece(hat_root, horn_m, collar_mat, Vector3(sh * 0.15, 0.08, 0.02), Vector3(-0.18, 0.0, -sh * 0.48), Vector3.ONE, true)
				if sh > 0.0: hat_charm = h
		"moonlight_pearl":
			# Cozy Winter Pom-Pom Beanie!
			hat_root.position = Vector3(-0.06, 0.33, -0.01)
			hat_root.rotation = Vector3(-0.08, 0.0, 0.18)
			var cuff_m := TorusMesh.new()
			cuff_m.inner_radius = 0.15; cuff_m.outer_radius = 0.21; cuff_m.rings = 14
			_add_piece(hat_root, cuff_m, accent_mat, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 0.85, 1.0), true)
			var dome_m := SphereMesh.new()
			dome_m.radius = 0.185; dome_m.height = 0.26
			_add_piece(hat_root, dome_m, collar_mat, Vector3(0.0, 0.08, 0.0), Vector3.ZERO, Vector3.ONE, true)
			var pom_m := SphereMesh.new()
			pom_m.radius = 0.072; pom_m.height = 0.144
			hat_charm = _add_piece(hat_root, pom_m, accent_mat, Vector3(0.0, 0.23, 0.0), Vector3.ZERO, Vector3.ONE, true)
		"lavender_mist":
			# Tall Starry Wizard Hat + Hanging Silver Crescent Moon!
			hat_root.position = Vector3(-0.095, 0.355, -0.02)
			hat_root.rotation = Vector3(-0.08, 0.14, 0.26)
			var brim_m := CylinderMesh.new()
			brim_m.top_radius = 0.24; brim_m.bottom_radius = 0.255; brim_m.height = 0.024; brim_m.radial_segments = 16
			_add_piece(hat_root, brim_m, collar_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, true)
			var cone_m := CylinderMesh.new()
			cone_m.top_radius = 0.014; cone_m.bottom_radius = 0.135; cone_m.height = 0.34; cone_m.radial_segments = 14
			_add_piece(hat_root, cone_m, collar_mat, Vector3(0.0, 0.17, 0.0), Vector3.ZERO, Vector3.ONE, true)
			var moon_m := TorusMesh.new()
			moon_m.inner_radius = 0.042; moon_m.outer_radius = 0.062
			hat_charm = _add_piece(hat_root, moon_m, accent_mat, Vector3(0.06, 0.34, 0.04), Vector3(0.0, 0.4, 0.2))
		_:
			# Default: Classic Tilted Watcher Witch Hat!
			hat_root.position = Vector3(-0.105, 0.355, -0.02)
			hat_root.rotation = Vector3(-0.08, 0.14, 0.30)
			var brim_m := CylinderMesh.new()
			brim_m.top_radius = 0.22; brim_m.bottom_radius = 0.235; brim_m.height = 0.024; brim_m.radial_segments = 16
			_add_piece(hat_root, brim_m, collar_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, true)
			var band_m := CylinderMesh.new()
			band_m.top_radius = 0.125; band_m.bottom_radius = 0.142; band_m.height = 0.042; band_m.radial_segments = 16
			_add_piece(hat_root, band_m, accent_mat, Vector3(0.0, 0.028, 0.0))
			var cone_m := CylinderMesh.new()
			cone_m.top_radius = 0.012; cone_m.bottom_radius = 0.132; cone_m.height = 0.24; cone_m.radial_segments = 14
			_add_piece(hat_root, cone_m, collar_mat, Vector3(0.0, 0.145, 0.0), Vector3.ZERO, Vector3.ONE, true)
			var charm_m := SphereMesh.new()
			charm_m.radius = 0.032; charm_m.height = 0.064
			hat_charm = _add_piece(hat_root, charm_m, accent_mat, Vector3(0.0, 0.275, 0.0))

func _animate_ornaments(cast_kick := 0.0) -> void:
	if is_instance_valid(halo_ring):
		halo_ring.rotation.y = phase * 1.4
		halo_ring.position.y = 0.43 + sin(phase * 4.2) * 0.022
	if is_instance_valid(hat_charm):
		hat_charm.scale = Vector3.ONE * (1.0 + sin(phase * 6.5) * 0.14 + cast_kick * 0.35)
	for i in motes.size():
		var ang := phase * 1.85 + float(i) * (TAU / 3.0)
		var r := 0.44 + sin(phase * 2.5 + float(i)) * 0.04
		motes[i].position = Vector3(cos(ang) * r, 0.06 + sin(phase * 3.4 + float(i) * 2.1) * 0.16, sin(ang) * r)
		motes[i].scale = Vector3.ONE * (0.78 + sin(phase * 7.0 + float(i) * 1.7) * 0.25)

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

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color("#7a6240")
	trim_mat.metallic = 0.55
	trim_mat.roughness = 0.38

	var lock_mat := StandardMaterial3D.new()
	lock_mat.albedo_color = Color("#ffb85c")
	lock_mat.emission_enabled = true
	lock_mat.emission = Color("#ff9d3b")
	lock_mat.emission_energy_multiplier = 1.8

	# Base plate
	var base := MeshInstance3D.new()
	var base_m := CylinderMesh.new()
	base_m.top_radius = 0.58
	base_m.bottom_radius = 0.62
	base_m.height = 0.08
	base_m.radial_segments = 16
	base.mesh = base_m
	base.material_override = iron_mat
	base.position = Vector3(0.0, 0.04, 0.0)
	cage_root.add_child(base)

	# 8 vertical wrought-iron bars
	var bar_m := CylinderMesh.new()
	bar_m.top_radius = 0.022
	bar_m.bottom_radius = 0.022
	bar_m.height = 1.06
	bar_m.radial_segments = 8
	for i in 8:
		var ang := float(i) * (TAU / 8.0)
		var bar := MeshInstance3D.new()
		bar.mesh = bar_m
		bar.material_override = iron_mat
		bar.position = Vector3(cos(ang) * 0.52, 0.58, sin(ang) * 0.52)
		cage_root.add_child(bar)

	# Mid & top decorative hoops
	for y_ring: float in [0.56, 1.08]:
		var hoop := MeshInstance3D.new()
		var hoop_m := TorusMesh.new()
		hoop_m.inner_radius = 0.50
		hoop_m.outer_radius = 0.54
		hoop_m.rings = 20
		hoop_m.ring_segments = 8
		hoop.mesh = hoop_m
		hoop.material_override = trim_mat
		hoop.position = Vector3(0.0, y_ring, 0.0)
		cage_root.add_child(hoop)

	# Domed roof ribs + top hanging ring
	var cap := MeshInstance3D.new()
	var cap_m := CylinderMesh.new()
	cap_m.top_radius = 0.14
	cap_m.bottom_radius = 0.53
	cap_m.height = 0.28
	cap_m.radial_segments = 8
	cap.mesh = cap_m
	cap.material_override = iron_mat
	cap.position = Vector3(0.0, 1.24, 0.0)
	cage_root.add_child(cap)

	var top_ring := MeshInstance3D.new()
	var tr_m := TorusMesh.new()
	tr_m.inner_radius = 0.07
	tr_m.outer_radius = 0.10
	tr_m.rings = 14
	tr_m.ring_segments = 8
	top_ring.mesh = tr_m
	top_ring.material_override = trim_mat
	top_ring.position = Vector3(0.0, 1.44, 0.0)
	top_ring.rotation.x = PI * 0.5
	cage_root.add_child(top_ring)

	# Glowing rune padlock on the front
	var lock := MeshInstance3D.new()
	var lock_m := BoxMesh.new()
	lock_m.size = Vector3(0.14, 0.17, 0.07)
	lock.mesh = lock_m
	lock.material_override = lock_mat
	lock.position = Vector3(0.0, 0.54, 0.54)
	cage_root.add_child(lock)

func set_caged(caged: bool, perch_pos := Vector3.ZERO) -> void:
	if not is_instance_valid(cage_root):
		return
	cage_root.visible = caged and visible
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
		scallops[i].position.y = -0.21 + sin(phase * 5.6 + float(i) * 1.1) * 0.028
	var arm_wave := sin(phase * 4.4) * 0.26
	left_hand.rotation.z = 0.55 + arm_wave
	right_hand.rotation.z = -0.55 - arm_wave
	var flame_pulse := 1.0 + sin(phase * 9.0) * 0.12
	head_flame.scale = Vector3(1.0 / sqrt(flame_pulse), flame_pulse, 1.0 / sqrt(flame_pulse))
	flame_tip.position.y = 0.65 + sin(phase * 7.2) * 0.045
	flame_tip.position.x = 0.08 + sin(phase * 5.1) * 0.024
	glow_light.light_energy = 1.85 + sin(phase * 5.0) * 0.25
	_animate_ornaments(0.0)

func step(delta: float, walker: Node3D, field: Node2D, bonus_damage := 0.0) -> void:
	if not visible or not is_instance_valid(walker):
		return
	phase += delta
	cast_anim = maxf(0.0, cast_anim - delta)
	attack_cooldown = maxf(0.0, attack_cooldown - delta)

	# Compute cute orbiting follow anchor beside the watcher's shoulder
	var forward := Vector3(sin(walker.heading), 0.0, cos(walker.heading))
	var right := Vector3(forward.z, 0.0, -forward.x)
	var orbit_x := 0.72 + sin(phase * 1.45) * 0.13
	var orbit_z := -0.42 + cos(phase * 1.15) * 0.14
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
	flame_tip.position.x = 0.08 + sin(phase * 5.1) * 0.024
	glow_light.light_energy = 1.65 + sin(phase * 5.0) * 0.20 + cast_kick * 1.25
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
