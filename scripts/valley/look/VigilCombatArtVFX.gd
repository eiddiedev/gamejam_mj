extends RefCounted

const SlashShader := preload("res://scripts/valley/look/combat_art_slash.gdshader")
const SigilShader := preload("res://scripts/valley/look/combat_art_sigil.gdshader")
const EmberShader := preload("res://scripts/valley/look/ember_fire.gdshader")

static var _needle_mesh: CylinderMesh
static var _spire_magma_mesh: ArrayMesh
static var _spire_amethyst_mesh: ArrayMesh
static var _diamond_mesh: SphereMesh
static var _ground_quad: PlaneMesh


static func _build_gradient_spire_mesh(base_col: Color, mid_col: Color, tip_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 5
	var r_bot := 0.20
	var r_mid := 0.11
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var b0 := Vector3(cos(a0) * r_bot, 0.0, sin(a0) * r_bot)
		var b1 := Vector3(cos(a1) * r_bot, 0.0, sin(a1) * r_bot)
		var m0 := Vector3(cos(a0 + 0.12) * r_mid, 0.48, sin(a0 + 0.12) * r_mid)
		var m1 := Vector3(cos(a1 + 0.12) * r_mid, 0.48, sin(a1 + 0.12) * r_mid)
		var tip := Vector3(0.0, 1.0, 0.0)
		# Lower obsidian-to-elemental facet
		st.set_color(base_col); st.add_vertex(b0)
		st.set_color(mid_col); st.add_vertex(m0)
		st.set_color(base_col); st.add_vertex(b1)
		st.set_color(base_col); st.add_vertex(b1)
		st.set_color(mid_col); st.add_vertex(m0)
		st.set_color(mid_col); st.add_vertex(m1)
		# Upper elemental-to-hot-tip facet
		st.set_color(mid_col); st.add_vertex(m0)
		st.set_color(tip_col); st.add_vertex(tip)
		st.set_color(mid_col); st.add_vertex(m1)
	return st.commit()


static func _ensure_shared_meshes() -> void:
	if _needle_mesh == null:
		_needle_mesh = CylinderMesh.new()
		_needle_mesh.top_radius = 0.004
		_needle_mesh.bottom_radius = 0.052
		_needle_mesh.height = 0.56
		_needle_mesh.radial_segments = 4
		_needle_mesh.rings = 1
	if _spire_magma_mesh == null:
		_spire_magma_mesh = _build_gradient_spire_mesh(
			Color(0.08, 0.06, 0.06, 1.0),
			Color(0.88, 0.26, 0.07, 1.0),
			Color(1.75, 1.18, 0.42, 1.0)
		)
	if _spire_amethyst_mesh == null:
		_spire_amethyst_mesh = _build_gradient_spire_mesh(
			Color(0.07, 0.10, 0.14, 1.0),
			Color(0.22, 0.56, 0.78, 1.0),
			Color(0.88, 1.48, 1.75, 1.0)
		)
	if _diamond_mesh == null:
		_diamond_mesh = SphereMesh.new()
		_diamond_mesh.radius = 0.09
		_diamond_mesh.height = 0.22
		_diamond_mesh.radial_segments = 4
		_diamond_mesh.rings = 2
	if _ground_quad == null:
		_ground_quad = PlaneMesh.new()
		_ground_quad.size = Vector2(2.0, 2.0)


static func _make_slash_mat(edge: Vector3, mid: Vector3, wake: Vector3, accent: Vector3, ink := Vector3(0.06, 0.02, 0.13), span := 0.86, speed := 11.0, jag := 24.0, opac := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SlashShader
	m.render_priority = 24
	m.set_shader_parameter("progress", 0.05)
	m.set_shader_parameter("sweep_span", span)
	m.set_shader_parameter("flow_speed", speed)
	m.set_shader_parameter("jag_scale", jag)
	m.set_shader_parameter("edge_color", edge)
	m.set_shader_parameter("mid_color", mid)
	m.set_shader_parameter("wake_color", wake)
	m.set_shader_parameter("accent_color", accent)
	m.set_shader_parameter("ink_color", ink)
	m.set_shader_parameter("opacity", opac)
	return m


static func _make_sigil_mat(mode: int, core: Vector3, primary: Vector3, secondary: Vector3, accent: Vector3, ink := Vector3(0.05, 0.02, 0.10)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SigilShader
	m.render_priority = 18
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("progress", 0.05)
	m.set_shader_parameter("col_core", core)
	m.set_shader_parameter("col_primary", primary)
	m.set_shader_parameter("col_secondary", secondary)
	m.set_shader_parameter("col_accent", accent)
	m.set_shader_parameter("col_ink", ink)
	return m


static func _make_flame_mat(outer_c: Vector3, mid_c: Vector3, core_c: Vector3, spark_c: Vector3) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = EmberShader
	m.render_priority = 22
	m.set_shader_parameter("flame_outer", outer_c)
	m.set_shader_parameter("flame_mid", mid_c)
	m.set_shader_parameter("flame_core", core_c)
	m.set_shader_parameter("spark_color", spark_c)
	return m


static func _make_glow_mat(col: Color, energy := 2.4, alpha := 0.95, additive := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.render_priority = 26
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


static func _build_conical_slash_mesh(r_outer: float, r_inner: float, arc_rad: float, cone_rise: float, wave_amp: float, segs := 44) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in segs + 1:
		var t := float(i) / float(segs)
		var ang := lerpf(-arc_rad, 0.0, t)
		var env := sin(clampf(t * 1.04, 0.02, 0.99) * PI * 0.92)
		var ri := lerpf(r_outer, r_inner, pow(env, 0.65) * lerpf(0.28, 1.0, t))
		var y_out := sin(t * PI) * cone_rise + sin(t * TAU * 2.5) * wave_amp
		var y_in := -sin(t * PI) * cone_rise * 0.35
		var c := cos(ang)
		var s := sin(ang)
		st.set_color(Color.WHITE)
		st.set_uv(Vector2(t, 0.0))
		st.add_vertex(Vector3(c * r_outer, y_out, s * r_outer))
		st.set_color(Color.WHITE)
		st.set_uv(Vector2(t, 1.0))
		st.add_vertex(Vector3(c * ri, y_in, s * ri))
	return st.commit()


static func _build_helix_ribbon_mesh(r_bottom: float, r_top: float, y_bottom: float, y_top: float, turns: float, half_w: float, phase_offset := 0.0, segs := 46) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in segs + 1:
		var t := float(i) / float(segs)
		var ang := phase_offset + t * turns * TAU
		var rad := lerpf(r_bottom, r_top, pow(t, 0.82))
		var yc := lerpf(y_bottom, y_top, t)
		var w := half_w * sin(clampf(t, 0.04, 0.97) * PI)
		var c := cos(ang)
		var s := sin(ang)
		st.set_color(Color.WHITE)
		st.set_uv(Vector2(t, 0.0))
		st.add_vertex(Vector3(c * (rad + w * 0.42), yc + w, s * (rad + w * 0.42)))
		st.set_color(Color.WHITE)
		st.set_uv(Vector2(t, 1.0))
		st.add_vertex(Vector3(c * maxf(0.06, rad - w * 0.52), yc - w * 0.85, s * maxf(0.06, rad - w * 0.52)))
	return st.commit()


static func _build_vertical_cleave_mesh(r_outer: float, r_inner: float, ang_from: float, ang_to: float, center_y: float, z_bias: float, segs := 42) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in segs + 1:
		var t := float(i) / float(segs)
		var ang := lerpf(ang_from, ang_to, t)
		var env := sin(clampf(t, 0.03, 0.98) * PI * 0.90)
		var ri := lerpf(r_outer, r_inner, pow(env, 0.62) * lerpf(0.30, 1.0, t))
		var z_out := sin(ang) * r_outer + z_bias
		var y_out := maxf(0.04, center_y + cos(ang) * r_outer)
		var z_in := sin(ang) * ri + z_bias
		var y_in := maxf(0.03, center_y + cos(ang) * ri)
		var x_bow := sin(t * PI) * 0.14
		st.set_color(Color.WHITE)
		st.set_uv(Vector2(t, 0.0))
		st.add_vertex(Vector3(x_bow, y_out, z_out))
		st.set_color(Color.WHITE)
		st.set_uv(Vector2(t, 1.0))
		st.add_vertex(Vector3(-x_bow * 0.5, y_in, z_in))
	return st.commit()


static func _orient_along_velocity(node: Node3D, vel: Vector3, radius_scale: float, len_scale: float) -> void:
	var spd := vel.length()
	var dir := (vel / spd) if spd > 0.001 else Vector3.UP
	var up_ref := Vector3.FORWARD if absf(dir.y) > 0.94 else Vector3.UP
	var x_ax := up_ref.cross(dir).normalized()
	var z_ax := dir.cross(x_ax).normalized()
	node.basis = Basis(x_ax * radius_scale, dir * len_scale, z_ax * radius_scale)


static func spawn(parent: Node3D, art: StringName, world_pos: Vector3, facing_yaw: float) -> Dictionary:
	_ensure_shared_meshes()
	var holder := Node3D.new()
	holder.top_level = true
	parent.add_child(holder)
	holder.global_position = world_pos
	holder.rotation.y = facing_yaw

	var shader_mats: Array[ShaderMaterial] = []
	var glow_mats: Array[StandardMaterial3D] = []
	var spinners: Array[Dictionary] = []
	var plumes: Array[Dictionary] = []
	var spires: Array[Dictionary] = []
	var pillars: Array[Dictionary] = []
	var sparks: Array[Dictionary] = []
	var ground_node: Node3D = null
	var corona_node: Node3D = null
	var light: OmniLight3D = null
	var dur := 0.62

	match art:
		&"whirlwind":
			dur = 0.60
			# 1. Hearth-Ember Gold -> Weathered Rust-Crimson -> Cold Steel-Blue filament (grounded woodcut palette)
			var fire_slash_mat := _make_slash_mat(
				Vector3(1.88, 1.56, 0.94),
				Vector3(1.36, 0.54, 0.11),
				Vector3(0.68, 0.11, 0.08),
				Vector3(0.52, 0.88, 1.08),
				Vector3(0.06, 0.05, 0.06),
				0.90, 13.5, 26.0, 0.96
			)
			# 2. Forged-Steel Ice-Blue -> Nordic Slate -> Hearth-Amber filament
			var cyan_slash_mat := _make_slash_mat(
				Vector3(1.52, 1.76, 1.90),
				Vector3(0.28, 0.62, 0.86),
				Vector3(0.10, 0.18, 0.32),
				Vector3(1.42, 0.78, 0.20),
				Vector3(0.04, 0.05, 0.08),
				0.86, 15.0, 22.0, 0.92
			)
			# 3. Rising wind-ember corkscrew helix mat (Parchment-Bronze -> Rust -> Ice-Steel)
			var helix_mat := _make_slash_mat(
				Vector3(1.75, 1.58, 1.15),
				Vector3(0.95, 0.48, 0.16),
				Vector3(0.32, 0.14, 0.14),
				Vector3(0.58, 0.95, 1.15),
				Vector3(0.05, 0.05, 0.07),
				0.82, 12.0, 18.0, 0.88
			)
			shader_mats.append_array([fire_slash_mat, cyan_slash_mat, helix_mat])

			# Layer A: 3 multi-height X-crossed conical 3D blade waves
			var wave_specs := [
				{"ro": 3.35, "ri": 1.45, "arc": PI * 1.72, "rise": 0.42, "amp": 0.12, "y": 0.96, "rot": Vector3(0.24, 0.0, -0.20), "spin": -17.5, "mat": fire_slash_mat},
				{"ro": 3.05, "ri": 1.30, "arc": PI * 1.58, "rise": 0.38, "amp": 0.10, "y": 1.22, "rot": Vector3(-0.28, PI * 0.72, 0.24), "spin": -22.0, "mat": cyan_slash_mat},
				{"ro": 2.10, "ri": 0.82, "arc": PI * 1.65, "rise": 0.24, "amp": 0.08, "y": 0.68, "rot": Vector3(0.14, PI * 1.35, 0.15), "spin": -26.0, "mat": fire_slash_mat},
			]
			for ws: Dictionary in wave_specs:
				var pivot := Node3D.new()
				pivot.position.y = float(ws.y)
				pivot.rotation = Vector3(ws.rot)
				holder.add_child(pivot)
				var mi := MeshInstance3D.new()
				mi.mesh = _build_conical_slash_mesh(float(ws.ro), float(ws.ri), float(ws.arc), float(ws.rise), float(ws.amp))
				mi.material_override = ws.mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pivot.add_child(mi)
				spinners.append({"node": pivot, "vel": Vector3(0.0, float(ws.spin), 0.0), "scale_from": 0.68, "scale_to": 1.16})

			# Layer B: 3 rising 3D corkscrew tornado ribbons wrapping from ground (0.15m) up above head (2.45m)
			for hi in 3:
				var hpiv := Node3D.new()
				holder.add_child(hpiv)
				var hmi := MeshInstance3D.new()
				hmi.mesh = _build_helix_ribbon_mesh(1.15, 2.85, 0.14, 2.45, 1.15, 0.26, TAU * float(hi) / 3.0)
				hmi.material_override = helix_mat if (hi % 2 == 0) else cyan_slash_mat
				hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				hpiv.add_child(hmi)
				spinners.append({"node": hpiv, "vel": Vector3(0.0, -14.0 - float(hi) * 2.5, 0.0), "scale_from": 0.72, "scale_to": 1.18})

			# Layer C: Crisp cutout dual-tone hearthfire & cold-steel cyclone sickles on ground
			var g_mat := _make_sigil_mat(
				0,
				Vector3(1.85, 1.52, 0.92),
				Vector3(1.32, 0.48, 0.11),
				Vector3(0.62, 0.11, 0.08),
				Vector3(0.45, 0.88, 1.12),
				Vector3(0.06, 0.05, 0.06)
			)
			shader_mats.append(g_mat)
			var gmi := MeshInstance3D.new()
			gmi.mesh = _ground_quad
			gmi.material_override = g_mat
			gmi.position.y = 0.08
			gmi.scale = Vector3(3.45, 1.0, 3.45)
			gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(gmi)
			ground_node = gmi

			# Layer D: 30 tangential velocity-stretched sparks in Hearth-Amber, Cold-Steel & Ember-Rust!
			var sp_gold := _make_glow_mat(Color("#ebb45b"), 2.1, 0.95, true)
			var sp_cyan := _make_glow_mat(Color("#8cc8e4"), 2.0, 0.92, true)
			var sp_rose := _make_glow_mat(Color("#c94a24"), 2.1, 0.94, true)
			glow_mats.append_array([sp_gold, sp_cyan, sp_rose])
			for i in 30:
				var a := TAU * float(i) / 30.0
				var r0 := 1.15 + float(i % 4) * 0.48
				var sn := MeshInstance3D.new()
				sn.mesh = _needle_mesh
				sn.material_override = sp_gold if (i % 3 == 0) else (sp_cyan if (i % 3 == 1) else sp_rose)
				sn.position = Vector3(cos(a) * r0, 0.35 + float(i % 5) * 0.36, sin(a) * r0)
				sn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var tang := Vector3(-sin(a), 0.0, cos(a))
				var outw := Vector3(cos(a), 0.0, sin(a))
				var vel := tang * (6.2 + float(i % 3) * 1.6) + outw * 3.4 + Vector3.UP * (1.8 + float(i % 4) * 0.75)
				_orient_along_velocity(sn, vel, 1.0, 1.35)
				holder.add_child(sn)
				sparks.append({"node": sn, "vel": vel, "grav": 1.6, "swirl": 5.5, "r_sc": 1.0, "l_sc": 1.45})

			light = OmniLight3D.new()
			light.light_color = Color("#ffbe6b")
			light.light_energy = 6.2
			light.omni_range = 9.5
			light.position = Vector3(0.0, 1.35, 0.0)
			holder.add_child(light)

		&"leap_slam":
			dur = 0.70
			# 1. Molten Hearthfire Orange-Crimson + Spirit-Blue Crackles overhead sky-cleave shader
			var cleave_main_mat := _make_slash_mat(
				Vector3(2.05, 1.64, 0.88),
				Vector3(1.48, 0.46, 0.08),
				Vector3(0.62, 0.09, 0.07),
				Vector3(0.45, 1.05, 1.35),
				Vector3(0.05, 0.04, 0.05),
				0.92, 14.0, 22.0, 0.98
			)
			# 2. Campfire Spirit-Blue Flame + Deep Slate-Iron + Ember-Gold wing-cleave shader
			var cleave_wing_mat := _make_slash_mat(
				Vector3(1.45, 1.85, 2.05),
				Vector3(0.28, 0.78, 1.12),
				Vector3(0.08, 0.20, 0.34),
				Vector3(1.52, 0.76, 0.16),
				Vector3(0.04, 0.05, 0.08),
				0.88, 15.5, 25.0, 0.94
			)
			shader_mats.append_array([cleave_main_mat, cleave_wing_mat])

			# Layer A: Towering 3.7m Vertical Overhead Sky-Cleave Crescent + Twin ±38° Diagonal X-Wing Cleaves!
			var main_arc := MeshInstance3D.new()
			main_arc.mesh = _build_vertical_cleave_mesh(3.25, 1.25, -0.46 * PI, 0.52 * PI, 0.52, -0.35)
			main_arc.material_override = cleave_main_mat
			main_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(main_arc)
			spinners.append({"node": main_arc, "vel": Vector3.ZERO, "scale_from": 0.78, "scale_to": 1.08})

			for wi in 2:
				var side := -1.0 if wi == 0 else 1.0
				var wing_piv := Node3D.new()
				wing_piv.rotation = Vector3(0.0, side * 0.26, side * 0.64)
				holder.add_child(wing_piv)
				var wmi := MeshInstance3D.new()
				wmi.mesh = _build_vertical_cleave_mesh(2.65, 1.08, -0.38 * PI, 0.50 * PI, 0.42, -0.15)
				wmi.material_override = cleave_wing_mat if wi == 0 else cleave_main_mat
				wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wing_piv.add_child(wmi)
				spinners.append({"node": wing_piv, "vel": Vector3.ZERO, "scale_from": 0.72, "scale_to": 1.14})

			# Layer B: Low horizontal shock-shear slash ring sweeping outward around crater
			var shock_piv := Node3D.new()
			shock_piv.position.y = 0.34
			shock_piv.rotation = Vector3(0.10, 0.0, -0.08)
			holder.add_child(shock_piv)
			var shock_mi := MeshInstance3D.new()
			shock_mi.mesh = _build_conical_slash_mesh(3.10, 1.65, PI * 1.85, 0.25, 0.10)
			shock_mi.material_override = cleave_wing_mat
			shock_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shock_piv.add_child(shock_mi)
			spinners.append({"node": shock_piv, "vel": Vector3(0.0, 14.0, 0.0), "scale_from": 0.48, "scale_to": 1.32})

			# Layer C: 8 Billboarded Roaring Procedural Flame Plumes (Warm Brazier Fire + Campfire Spirit-Blue Fire!)
			var magma_flame := _make_flame_mat(
				Vector3(0.95, 0.16, 0.05),
				Vector3(1.75, 0.54, 0.08),
				Vector3(2.65, 1.85, 0.72),
				Vector3(2.15, 0.95, 0.22)
			)
			var violet_flame := _make_flame_mat(
				Vector3(0.14, 0.34, 0.58),
				Vector3(0.38, 0.92, 1.32),
				Vector3(1.25, 1.88, 2.25),
				Vector3(0.75, 1.45, 1.85)
			)
			for fi in 8:
				var fa := TAU * float(fi) / 8.0 + 0.2
				var fr := 0.28 if fi < 2 else (0.95 + float(fi % 3) * 0.52)
				var qm := QuadMesh.new()
				var fh := 2.45 if fi < 2 else (1.55 + float(fi % 3) * 0.35)
				var fw := 1.35 if fi < 2 else 0.95
				qm.size = Vector2(fw, fh)
				qm.center_offset = Vector3(0.0, fh * 0.46, 0.0)
				var fmi := MeshInstance3D.new()
				fmi.mesh = qm
				fmi.material_override = magma_flame if (fi % 2 == 0) else violet_flame
				fmi.position = Vector3(cos(fa) * fr, 0.02, sin(fa) * fr)
				fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(fmi)
				plumes.append({"node": fmi, "max_s": 1.15 if fi < 2 else 0.95, "delay": 0.0 if fi < 2 else 0.05 * float(fi % 3)})

			# Layer D: 12 Erupting 3D Gradient Obsidian-Magma & Amethyst-Cyan Crystal Spikes!
			var spire_vcol_mat := StandardMaterial3D.new()
			spire_vcol_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			spire_vcol_mat.vertex_color_use_as_albedo = true
			spire_vcol_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			spire_vcol_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			spire_vcol_mat.render_priority = 23
			var spire_violet := _make_glow_mat(Color("#7ec8e8"), 2.0, 0.94, true)
			var spire_gold := _make_glow_mat(Color("#ebb95e"), 2.2, 0.96, true)
			glow_mats.append_array([spire_vcol_mat, spire_violet, spire_gold])
			for si in 12:
				var ring_idx := 0 if si < 5 else 1
				var cnt := 5 if ring_idx == 0 else 7
				var local_i := si if ring_idx == 0 else (si - 5)
				var sa := TAU * float(local_i) / float(cnt) + float(ring_idx) * 0.35
				var sr := 0.82 if ring_idx == 0 else 1.85
				var sh := (1.62 if ring_idx == 0 else 1.20) + float(si % 3) * 0.24
				var tilt := 0.28 if ring_idx == 0 else 0.54
				var sp_piv := Node3D.new()
				sp_piv.position = Vector3(cos(sa) * sr, -0.05, sin(sa) * sr)
				sp_piv.rotation = Vector3(sin(sa) * tilt, float(si) * 0.5, -cos(sa) * tilt)
				holder.add_child(sp_piv)
				var smi := MeshInstance3D.new()
				smi.mesh = _spire_magma_mesh if (si % 2 == 0) else _spire_amethyst_mesh
				smi.scale = Vector3(1.0, sh, 1.0)
				smi.material_override = spire_vcol_mat
				smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sp_piv.add_child(smi)
				sp_piv.scale = Vector3(1.0, 0.01, 1.0)
				spires.append({"node": sp_piv, "delay": float(ring_idx) * 0.07 + float(local_i) * 0.014})

			# Layer E: Crisp fractal volcanic fissures + spirit-blue lightning veins on ground
			var g_slam := _make_sigil_mat(
				1,
				Vector3(1.98, 1.52, 0.78),
				Vector3(1.38, 0.42, 0.08),
				Vector3(0.58, 0.10, 0.07),
				Vector3(0.48, 1.12, 1.42),
				Vector3(0.05, 0.04, 0.05)
			)
			shader_mats.append(g_slam)
			var gs_mi := MeshInstance3D.new()
			gs_mi.mesh = _ground_quad
			gs_mi.material_override = g_slam
			gs_mi.position.y = 0.07
			gs_mi.scale = Vector3(3.85, 1.0, 3.85)
			gs_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(gs_mi)
			ground_node = gs_mi

			# Layer F: 26 Ballistic High-Velocity Sparks (Hearth-Amber, Ember-Rust, Spirit-Blue)
			var sp_c := _make_glow_mat(Color("#8cd6f2"), 2.2, 0.94, true)
			glow_mats.append(sp_c)
			for bi in 26:
				var ba := TAU * float(bi) / 26.0
				var bn := MeshInstance3D.new()
				bn.mesh = _needle_mesh
				bn.material_override = spire_gold if (bi % 3 == 0) else (sp_c if (bi % 4 == 1) else spire_violet)
				bn.position = Vector3(cos(ba) * 0.55, 0.32, sin(ba) * 0.55)
				bn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var h_spd := 3.8 + float(bi % 4) * 1.45
				var v_spd := 5.6 + float(bi % 5) * 1.35
				var bvel := Vector3(cos(ba) * h_spd, v_spd, sin(ba) * h_spd)
				_orient_along_velocity(bn, bvel, 1.1, 1.5)
				holder.add_child(bn)
				sparks.append({"node": bn, "vel": bvel, "grav": 15.5, "swirl": 0.0, "r_sc": 1.1, "l_sc": 1.55})

			light = OmniLight3D.new()
			light.light_color = Color("#ff884d")
			light.light_energy = 8.8
			light.omni_range = 12.0
			light.position = Vector3(0.0, 1.5, 0.0)
			holder.add_child(light)

		&"lantern_nova":
			dur = 0.78
			# Grounded ancient brass-lantern, pale spirit-ice & weathered verdigris palette (ZERO neon pink/magenta!)
			var aurora_gold_rose := _make_slash_mat(
				Vector3(1.92, 1.62, 0.96),
				Vector3(1.32, 0.76, 0.15),
				Vector3(0.56, 0.24, 0.07),
				Vector3(0.45, 0.98, 1.25),
				Vector3(0.06, 0.05, 0.07),
				0.92, 11.5, 20.0, 0.94
			)
			var aurora_cyan_violet := _make_slash_mat(
				Vector3(1.52, 1.82, 1.96),
				Vector3(0.32, 0.84, 1.12),
				Vector3(0.10, 0.24, 0.38),
				Vector3(1.48, 0.98, 0.26),
				Vector3(0.04, 0.06, 0.09),
				0.90, 12.5, 18.0, 0.92
			)
			var aurora_orchid_mint := _make_slash_mat(
				Vector3(1.78, 1.68, 1.22),
				Vector3(0.24, 0.76, 0.72),
				Vector3(0.08, 0.22, 0.24),
				Vector3(1.55, 1.05, 0.28),
				Vector3(0.05, 0.06, 0.07),
				0.88, 13.0, 21.0, 0.90
			)
			shader_mats.append_array([aurora_gold_rose, aurora_cyan_violet, aurora_orchid_mint])

			# Layer A: 3-Axis 3D Spinning Celestial Armillary Sphere (centered at chest/lantern y = 1.35m, expanding outward!)
			var gyro_specs := [
				{"rot": Vector3(0.66, 0.0, 0.22), "vel": Vector3(1.8, 9.5, -1.2), "mat": aurora_gold_rose, "ro": 1.65, "ri": 1.15},
				{"rot": Vector3(-0.62, 1.05, -0.42), "vel": Vector3(-2.1, -10.5, 1.6), "mat": aurora_cyan_violet, "ro": 1.58, "ri": 1.10},
				{"rot": Vector3(0.28, 2.15, -0.92), "vel": Vector3(1.5, 8.8, 2.4), "mat": aurora_orchid_mint, "ro": 1.52, "ri": 1.06},
			]
			for gs: Dictionary in gyro_specs:
				var gpiv := Node3D.new()
				gpiv.position = Vector3(0.0, 1.35, 0.0)
				gpiv.rotation = Vector3(gs.rot)
				holder.add_child(gpiv)
				var g_ring := MeshInstance3D.new()
				g_ring.mesh = _build_conical_slash_mesh(float(gs.ro), float(gs.ri), PI * 1.88, 0.16, 0.06)
				g_ring.material_override = gs.mat
				g_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				gpiv.add_child(g_ring)
				spinners.append({"node": gpiv, "vel": Vector3(gs.vel), "scale_from": 0.52, "scale_to": 2.45})

			# Layer B: 4 Tall Rising Iridescent Aurora Helix Curtains spiraling from 0.12m up to 3.25m!
			var h_mats := [aurora_gold_rose, aurora_cyan_violet, aurora_orchid_mint, aurora_cyan_violet]
			for hi in 4:
				var hp := Node3D.new()
				holder.add_child(hp)
				var hm := MeshInstance3D.new()
				hm.mesh = _build_helix_ribbon_mesh(0.75, 3.65, 0.12, 3.25, 0.95, 0.30, TAU * float(hi) / 4.0)
				hm.material_override = h_mats[hi]
				hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				hp.add_child(hm)
				spinners.append({"node": hp, "vel": Vector3(0.0, 7.5 + float(hi % 2) * 2.2, 0.0), "scale_from": 0.55, "scale_to": 1.32})

			# Layer C: Raised Lantern 3D Brass-Gold & Spirit-Ice Starburst Corona at y = 2.05m!
			var m_ivory := _make_glow_mat(Color("#fff2cc"), 2.3, 0.96, true)
			var m_gold := _make_glow_mat(Color("#e3b04b"), 2.1, 0.92, true)
			var m_cyan := _make_glow_mat(Color("#82cbe8"), 2.0, 0.92, true)
			var m_rose := _make_glow_mat(Color("#60ad9e"), 1.9, 0.90, true)
			var m_violet := _make_glow_mat(Color("#c97e38"), 2.0, 0.92, true)
			glow_mats.append_array([m_ivory, m_gold, m_cyan, m_rose, m_violet])
			var pal := [m_ivory, m_cyan, m_gold, m_rose, m_violet]

			corona_node = Node3D.new()
			corona_node.position = Vector3(0.0, 2.05, 0.0)
			holder.add_child(corona_node)
			for ri in 16:
				var ra := TAU * float(ri) / 16.0
				var elev := 0.42 if (ri % 4 == 0) else (-0.32 if (ri % 4 == 2) else (0.14 if (ri % 2 == 1) else -0.10))
				var ray := MeshInstance3D.new()
				ray.mesh = _needle_mesh
				ray.material_override = pal[ri % pal.size()]
				var rdir := Vector3(cos(ra) * cos(elev), sin(elev), sin(ra) * cos(elev)).normalized()
				var len_s := 3.8 if (ri % 2 == 0) else 2.4
				ray.position = rdir * (len_s * 0.28)
				_orient_along_velocity(ray, rdir, 1.35 if (ri % 2 == 0) else 0.95, len_s)
				ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				corona_node.add_child(ray)

			# Layer D: 8 Ascending Vertical Starlight Pillars sweeping outward with floating prism diamonds!
			for pi in 8:
				var pa := TAU * float(pi) / 8.0
				var ppiv := Node3D.new()
				holder.add_child(ppiv)
				var shaft := MeshInstance3D.new()
				shaft.mesh = _needle_mesh
				shaft.material_override = pal[(pi + 1) % pal.size()]
				shaft.position.y = 1.55
				shaft.scale = Vector3(1.5, 5.4, 1.5)
				shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ppiv.add_child(shaft)
				var gem := MeshInstance3D.new()
				gem.mesh = _diamond_mesh
				gem.material_override = m_ivory if (pi % 2 == 0) else pal[pi % pal.size()]
				gem.position.y = 1.85 + float(pi % 2) * 0.45
				gem.scale = Vector3(1.4, 1.8, 1.4)
				gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ppiv.add_child(gem)
				pillars.append({"node": ppiv, "gem": gem, "angle": pa, "r_from": 0.75, "r_to": 5.15})

			# Layer E: Crisp Scalloped Brass-Gold & Spirit-Ice Celestial Astrolabe on ground
			var g_nova := _make_sigil_mat(
				2,
				Vector3(1.88, 1.58, 0.92),
				Vector3(1.38, 0.86, 0.18),
				Vector3(0.28, 0.78, 0.76),
				Vector3(0.45, 1.08, 1.32),
				Vector3(0.05, 0.06, 0.08)
			)
			shader_mats.append(g_nova)
			var gn_mi := MeshInstance3D.new()
			gn_mi.mesh = _ground_quad
			gn_mi.material_override = g_nova
			gn_mi.position.y = 0.08
			gn_mi.scale = Vector3(5.6, 1.0, 5.6)
			gn_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(gn_mi)
			ground_node = gn_mi

			# Layer F: 36 Buoyant Swirling 4-Color Starlight Streaks!
			for mi_i in 36:
				var ma := TAU * float(mi_i) / 36.0
				var mr := 0.85 + float(mi_i % 4) * 0.55
				var mn := MeshInstance3D.new()
				mn.mesh = _needle_mesh if (mi_i % 2 == 0) else _diamond_mesh
				mn.material_override = pal[mi_i % pal.size()]
				mn.position = Vector3(cos(ma) * mr, 0.35 + float(mi_i % 5) * 0.42, sin(ma) * mr)
				mn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var tang := Vector3(-sin(ma), 0.0, cos(ma))
				var outw := Vector3(cos(ma), 0.0, sin(ma))
				var mvel := outw * (4.6 + float(mi_i % 3) * 1.6) + tang * 2.8 + Vector3.UP * (1.6 + float(mi_i % 4) * 0.65)
				_orient_along_velocity(mn, mvel, 1.0, 1.25)
				holder.add_child(mn)
				sparks.append({"node": mn, "vel": mvel, "grav": -1.8, "swirl": 3.2, "r_sc": 1.0, "l_sc": 1.25})

			light = OmniLight3D.new()
			light.light_color = Color("#fff0b8")
			light.light_energy = 9.5
			light.omni_range = 16.0
			light.position = Vector3(0.0, 2.05, 0.0)
			holder.add_child(light)

	return {
		"node": holder,
		"kind": art,
		"age": 0.0,
		"dur": dur,
		"shader_mats": shader_mats,
		"glow_mats": glow_mats,
		"spinners": spinners,
		"plumes": plumes,
		"spires": spires,
		"pillars": pillars,
		"sparks": sparks,
		"ground_node": ground_node,
		"corona_node": corona_node,
		"light": light,
	}


static func step(list: Array[Dictionary], delta: float) -> Array[Dictionary]:
	var alive: Array[Dictionary] = []
	for v: Dictionary in list:
		var node: Node3D = v.node
		if not is_instance_valid(node):
			continue
		v.age = float(v.age) + delta
		var p := clampf(float(v.age) / maxf(0.05, float(v.dur)), 0.0, 1.0)
		if p >= 1.0:
			node.queue_free()
			continue

		var ease_out := 1.0 - pow(1.0 - p, 2.5)
		for sm: ShaderMaterial in v.shader_mats:
			sm.set_shader_parameter("progress", p)

		var glow_fade := 1.0 - smoothstep(0.55, 1.0, p)
		for gm: StandardMaterial3D in v.glow_mats:
			gm.albedo_color.a = glow_fade * 0.95

		for sp: Dictionary in v.spinners:
			var sn: Node3D = sp.node
			if is_instance_valid(sn):
				var rv: Vector3 = sp.vel
				sn.rotation += rv * delta
				var sc := lerpf(float(sp.scale_from), float(sp.scale_to), ease_out)
				sn.scale = Vector3.ONE * sc

		for pl: Dictionary in v.plumes:
			var pn: Node3D = pl.node
			if is_instance_valid(pn):
				var lp := clampf((p - float(pl.delay)) / maxf(0.1, 1.0 - float(pl.delay)), 0.0, 1.0)
				var grow := smoothstep(0.0, 0.22, lp) * (1.0 - smoothstep(0.56, 1.0, lp))
				var ms := float(pl.max_s)
				pn.scale = Vector3(ms * lerpf(0.55, 1.18, lp), maxf(0.01, ms * grow * 1.25), ms)

		for sr: Dictionary in v.spires:
			var srn: Node3D = sr.node
			if is_instance_valid(srn):
				var lp := clampf((p - float(sr.delay)) / maxf(0.1, 1.0 - float(sr.delay)), 0.0, 1.0)
				var burst := smoothstep(0.0, 0.18, lp) * (1.0 + 0.18 * sin(minf(1.0, lp * 3.5) * PI))
				var sink := 1.0 - smoothstep(0.64, 1.0, lp)
				srn.scale = Vector3(sink, maxf(0.01, burst * sink), sink)

		for pil: Dictionary in v.pillars:
			var piln: Node3D = pil.node
			if is_instance_valid(piln):
				var pa := float(pil.angle) + ease_out * 0.85
				var pr := lerpf(float(pil.r_from), float(pil.r_to), ease_out)
				piln.position = Vector3(cos(pa) * pr, 0.0, sin(pa) * pr)
				var v_sc := smoothstep(0.0, 0.16, p) * (1.0 - smoothstep(0.58, 1.0, p))
				piln.scale = Vector3(maxf(0.02, v_sc), maxf(0.02, lerpf(0.6, 1.25, ease_out) * v_sc), maxf(0.02, v_sc))
				var gem: Node3D = pil.gem
				if is_instance_valid(gem):
					gem.rotation.y += delta * 6.5

		if is_instance_valid(v.ground_node):
			var g_sc := 1.0
			match v.kind:
				&"whirlwind": g_sc = lerpf(2.35, 3.65, ease_out)
				&"leap_slam": g_sc = lerpf(2.20, 4.05, ease_out)
				&"lantern_nova": g_sc = lerpf(2.10, 6.35, ease_out)
			v.ground_node.scale = Vector3(g_sc, 1.0, g_sc)

		if is_instance_valid(v.corona_node):
			v.corona_node.rotation.y += delta * 3.8
			v.corona_node.rotation.z -= delta * 1.9
			var c_sc := lerpf(0.45, 1.85, ease_out) * (1.0 - smoothstep(0.55, 1.0, p))
			v.corona_node.scale = Vector3.ONE * maxf(0.02, c_sc)

		for sk: Dictionary in v.sparks:
			var skn: Node3D = sk.node
			if is_instance_valid(skn):
				var vel: Vector3 = sk.vel
				vel.y -= float(sk.grav) * delta
				var sw := float(sk.swirl)
				if absf(sw) > 0.01:
					var flat := Vector2(skn.position.x, skn.position.z)
					if flat.length_squared() > 0.001:
						var tang := Vector3(-flat.y, 0.0, flat.x).normalized()
						vel += tang * (sw * delta)
				sk.vel = vel
				skn.position += vel * delta
				var fade_s := maxf(0.04, 1.0 - smoothstep(0.42, 1.0, p))
				_orient_along_velocity(skn, vel, float(sk.r_sc) * fade_s, float(sk.l_sc) * fade_s)

		if is_instance_valid(v.light):
			match v.kind:
				&"whirlwind":
					v.light.light_energy = 5.4 * (1.0 - p)
					v.light.light_color = Color("#ebb45b").lerp(Color("#8cc8e4"), p * 0.55)
				&"leap_slam":
					v.light.light_energy = 7.8 * pow(1.0 - p, 1.35)
					v.light.light_color = Color("#e86c2c").lerp(Color("#7ec8e8"), p * 0.50)
				&"lantern_nova":
					v.light.light_energy = 8.4 * pow(1.0 - p, 1.25)
					v.light.light_color = Color("#ffe6a3").lerp(Color("#84cce8"), sin(p * PI) * 0.45)

		alive.append(v)
	return alive
