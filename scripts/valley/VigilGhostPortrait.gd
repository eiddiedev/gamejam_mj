extends Control

const Specials := preload("res://scripts/valley/VigilSpecialMaterials.gd")
const HEAD_FONT: Font = preload("res://heading.tres")

var skin_id := "default"
var owned := false

func setup(p_skin_id: String, p_owned: bool) -> void:
	skin_id = p_skin_id
	owned = p_owned
	custom_minimum_size = Vector2(86, 86)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()

func _poly_circle(center: Vector2, rx: float, ry: float, segs := 20, rot := 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cr := cos(rot)
	var sr := sin(rot)
	for i in segs:
		var a := TAU * float(i) / float(segs)
		var lx := cos(a) * rx
		var ly := sin(a) * ry
		pts.append(center + Vector2(lx * cr - ly * sr, lx * sr + ly * cr))
	return pts

func _draw_shape(pts: PackedVector2Array, fill: Color, outline: Color, width := 1.4) -> void:
	if pts.size() < 3:
		return
	draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, outline, width, true)

func _draw_star4(center: Vector2, r_outer: float, r_inner: float, col: Color, outline := Color.TRANSPARENT) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := float(i) * (PI * 0.25) - PI * 0.5
		var r := r_outer if (i % 2 == 0) else r_inner
		pts.append(center + Vector2(cos(a) * r, sin(a) * r))
	draw_colored_polygon(pts, col)
	if outline.a > 0.02:
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, outline, 1.0, true)

func _draw_heart_2d(center: Vector2, r: float, col: Color, outline: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var t := TAU * float(i) / 24.0
		var x := 16.0 * pow(sin(t), 3.0)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(center + Vector2(x, y) * (r / 16.0))
	_draw_shape(pts, col, outline, 1.1)

func _draw_crescent_2d(center: Vector2, r_mid: float, thickness: float, rot: float, col: Color, outline: Color) -> void:
	var outer_pts := PackedVector2Array()
	var inner_pts := PackedVector2Array()
	var segs := 16
	for i in segs + 1:
		var t := float(i) / float(segs)
		var a := lerpf(-2.05, 2.05, t) + rot
		var half_w := thickness * 0.5 * sin(t * PI)
		var dir := Vector2(cos(a), sin(a))
		outer_pts.append(center + dir * (r_mid + half_w))
		if i > 0 and i < segs:
			inner_pts.append(center + dir * maxf(1.0, r_mid - half_w))
	var pts := outer_pts
	for i in range(inner_pts.size() - 1, -1, -1):
		pts.append(inner_pts[i])
	_draw_shape(pts, col, outline, 1.2)

func _ghost_body_pts(mid: Vector2, s: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	# Smooth dome top (right cheek -> crown -> left cheek)
	for i in 21:
		var a := lerpf(-0.12, PI + 0.12, float(i) / 20.0)
		var rx := 14.5 * s
		var ry := 13.8 * s
		pts.append(mid + Vector2(cos(a) * rx, -4.5 * s - sin(a) * ry))
	# Softly flared left skirt edge
	pts.append(mid + Vector2(-15.8 * s, 4.0 * s))
	pts.append(mid + Vector2(-17.4 * s, 12.2 * s))
	# Smooth 4-wave scalloped floating hem (left -> right)
	for i in 25:
		var t := float(i) / 24.0
		var x := lerpf(-17.2 * s, 17.2 * s, t)
		var wave := sin(t * PI * 4.0) * 3.1 * s
		var arch := -absf(t - 0.5) * 1.8 * s
		pts.append(mid + Vector2(x, 12.6 * s + wave + arch))
	# Softly flared right skirt edge
	pts.append(mid + Vector2(15.8 * s, 4.0 * s))
	return pts

func _draw() -> void:
	var skin: Dictionary = Specials.skin_data(skin_id)
	var tier: int = int(skin.get("tier", 1))
	var tier_col: Color = skin.get("tier_color", Color("#cfc2a6"))
	var b_col: Color = skin.get("ghost_body", Color("#f9f3e6"))
	var c_col: Color = skin.get("ghost_cloak", Color("#4a6274"))
	var a_col: Color = skin.get("ghost_accent", Color("#ffd56b"))
	var t_col: Color = skin.get("ghost_trim", c_col.lightened(0.28))
	var g_col: Color = skin.get("ghost_gem", a_col)
	var w_col: Color = skin.get("ghost_wing", a_col)
	var f_col: Color = skin.get("ghost_flame", Color("#ffd873"))

	var center := Vector2(43.0, 43.0)
	var mid := Vector2(43.0, 48.0)
	var s := 1.02

	# 1. Medallion backdrop + radial mystical glow + ornate rarity frame
	var bg_col := Color("#161f22f0") if owned else Color("#0b1016f5")
	draw_circle(center, 39.5, bg_col, true, -1, true)
	var glow_tint := f_col if owned else tier_col
	draw_circle(center + Vector2(0.0, -2.0), 33.0, Color(glow_tint.r, glow_tint.g, glow_tint.b, 0.14 if owned else 0.10), true, -1, true)
	draw_circle(center + Vector2(0.0, -3.0), 22.0, Color(glow_tint.r, glow_tint.g, glow_tint.b, 0.16 if owned else 0.11), true, -1, true)
	if tier >= 3:
		# Subtle background starlight sparkles for higher-tier skins
		var star_a := 0.55 if owned else 0.42
		var sc := Color(tier_col.r, tier_col.g, tier_col.b, star_a)
		_draw_star4(center + Vector2(-26.0, -20.0), 3.6, 1.1, sc)
		_draw_star4(center + Vector2(27.0, -18.0), 3.2, 1.0, sc)
		if tier >= 5:
			_draw_star4(center + Vector2(-24.0, 18.0), 3.0, 0.9, Color(g_col.r, g_col.g, g_col.b, star_a))
			_draw_star4(center + Vector2(25.0, 17.0), 3.4, 1.0, Color(t_col.r, t_col.g, t_col.b, star_a))

	# Outer & inner medallion border scaled by rarity tier
	var rim_col := tier_col if owned else Color(tier_col.r, tier_col.g, tier_col.b, 0.62)
	draw_arc(center, 39.5, 0.0, TAU, 48, rim_col, 2.0 if tier >= 4 else 1.5, true)
	if tier >= 3:
		draw_arc(center, 36.2, 0.0, TAU, 48, Color(rim_col.r, rim_col.g, rim_col.b, 0.42), 1.0, true)

	# Palette selection: full color when owned vs cohesive starry silhouette when locked
	var sil_fill := Color("#121a24")
	var sil_mid := Color("#1a2433")
	var sil_edge := Color(tier_col.r, tier_col.g, tier_col.b, 0.88)
	var ink := Color("#1d1714")

	var fill_body := b_col if owned else sil_fill
	var fill_cloak := c_col if owned else sil_mid
	var fill_trim := t_col if owned else sil_fill
	var fill_acc := a_col if owned else sil_mid
	var fill_gem := g_col if owned else sil_mid
	var fill_wing := Color(w_col.r, w_col.g, w_col.b, 0.85) if owned else Color(0.10, 0.14, 0.22, 0.92)
	var line_col := ink if owned else sil_edge
	var lw := 1.45 if owned else 1.35

	# 2. BACK LAYER: Iconic Halos, Wings, Ribbons, Devil Tail (clearly visible in BOTH unlocked & silhouette!)
	match skin_id:
		"mint_wisp":
			for sd: float in [-1.0, 1.0]:
				var w1 := _poly_circle(mid + Vector2(sd * 21.0, -3.0), 10.5, 5.5, 16, -sd * 0.42)
				var w2 := _poly_circle(mid + Vector2(sd * 17.5, 5.0), 7.5, 4.2, 14, sd * 0.32)
				_draw_shape(w1, fill_wing, line_col, lw * 0.9)
				_draw_shape(w2, fill_trim if owned else sil_fill, line_col, lw * 0.85)
		"azure_flame":
			# Floating ethereal ribbon arch behind shoulders
			draw_arc(mid + Vector2(0.0, 1.0), 25.0, PI * 1.08, PI * 1.92, 24, fill_wing if owned else sil_edge, 3.0 if owned else 2.2, true)
			for sd: float in [-1.0, 1.0]:
				var rib := PackedVector2Array([
					mid + Vector2(sd * 15.0, 0.0), mid + Vector2(sd * 26.0, 7.0),
					mid + Vector2(sd * 23.0, 18.0), mid + Vector2(sd * 17.0, 14.0),
				])
				_draw_shape(rib, fill_wing, line_col, lw * 0.85)
		"crimson_ember":
			# Dual halo + articulated scalloped crimson bat-wings + curly heart-tip tail!
			draw_arc(mid + Vector2(0.0, -18.0), 19.0, PI * 1.05, PI * 1.95, 24, fill_acc if owned else sil_edge, 1.8, true)
			for sd: float in [-1.0, 1.0]:
				var bat := PackedVector2Array([
					mid + Vector2(sd * 11.0, -2.0), mid + Vector2(sd * 28.0, -14.0),
					mid + Vector2(sd * 32.0, -2.0), mid + Vector2(sd * 25.0, 4.0),
					mid + Vector2(sd * 23.0, 10.0), mid + Vector2(sd * 16.0, 7.0),
					mid + Vector2(sd * 13.0, 11.0),
				])
				_draw_shape(bat, fill_wing if owned else sil_fill, line_col, lw)
			# Curly devil tail on right
			var tail_pts := PackedVector2Array([
				mid + Vector2(12.0, 11.0), mid + Vector2(21.0, 14.0),
				mid + Vector2(27.0, 9.0), mid + Vector2(29.0, 2.0),
			])
			draw_polyline(tail_pts, fill_cloak if owned else sil_edge, 2.4, true)
			_draw_heart_2d(mid + Vector2(29.5, 0.0), 4.6, fill_gem if owned else sil_mid, line_col)
		"frost_gold":
			# Dual Concentric Astrolabe Halo + Dual-Layer Seraphic Ice-Crystal Wings!
			var hc := mid + Vector2(0.0, -12.0)
			draw_arc(hc, 24.5, 0.0, TAU, 32, fill_acc if owned else sil_edge, 1.6, true)
			draw_arc(hc, 18.5, 0.0, TAU, 28, fill_gem if owned else Color(sil_edge.r, sil_edge.g, sil_edge.b, 0.55), 1.1, true)
			for sd: float in [-1.0, 1.0]:
				# Upper seraph crystal wing
				var sw := PackedVector2Array([
					mid + Vector2(sd * 11.0, -3.0), mid + Vector2(sd * 27.0, -16.0),
					mid + Vector2(sd * 34.0, -8.0), mid + Vector2(sd * 30.0, 1.0),
					mid + Vector2(sd * 24.0, 4.0), mid + Vector2(sd * 14.0, 3.0),
				])
				_draw_shape(sw, fill_wing, line_col, lw)
				# Lower seraph winglet
				var lw_p := PackedVector2Array([
					mid + Vector2(sd * 12.0, 4.0), mid + Vector2(sd * 27.0, 8.0),
					mid + Vector2(sd * 21.0, 15.0), mid + Vector2(sd * 13.0, 11.0),
				])
				_draw_shape(lw_p, fill_gem if owned else sil_fill, line_col, lw * 0.9)
		"moonlight_pearl":
			# Grand Celestial Moon-Phase Halo + 4-Lobe Iridescent Aurora Butterfly Fairy Wings!
			var hc := mid + Vector2(0.0, -12.0)
			draw_arc(hc, 26.5, 0.0, TAU, 36, fill_acc if owned else sil_edge, 1.7, true)
			draw_arc(hc, 20.5, 0.0, TAU, 30, fill_trim if owned else Color(sil_edge.r, sil_edge.g, sil_edge.b, 0.55), 1.1, true)
			for sd: float in [-1.0, 1.0]:
				# Upper lush butterfly wing
				var up_w := _poly_circle(mid + Vector2(sd * 24.0, -8.0), 13.5, 8.8, 18, -sd * 0.45)
				_draw_shape(up_w, fill_wing, line_col, lw)
				if owned:
					var inner_w := _poly_circle(mid + Vector2(sd * 23.0, -8.0), 8.2, 5.2, 14, -sd * 0.45)
					draw_colored_polygon(inner_w, Color(t_col.r, t_col.g, t_col.b, 0.85))
					draw_circle(mid + Vector2(sd * 26.0, -9.5), 2.8, g_col, true, -1, true)
				# Lower swallowtail butterfly wing
				var lo_w := _poly_circle(mid + Vector2(sd * 20.5, 7.5), 9.5, 7.2, 16, sd * 0.35)
				_draw_shape(lo_w, fill_gem if owned else sil_fill, line_col, lw * 0.92)
				if owned:
					draw_circle(mid + Vector2(sd * 21.0, 8.0), 2.4, t_col, true, -1, true)
					_draw_star4(mid + Vector2(sd * 24.0, 15.0), 3.2, 1.0, a_col)

	# 3. PLUMP CHIBI GHOST BODY + SIDE PAWS
	var body_pts := _ghost_body_pts(mid, s)
	_draw_shape(body_pts, fill_body, line_col, lw)
	if owned:
		# Soft inner luminous core highlight on tummy
		draw_circle(mid + Vector2(0.0, 2.0), 9.5, Color(f_col.r, f_col.g, f_col.b, 0.18), true, -1, true)
	# Cute tucked chibi paws (omit internal paw outlines in locked silhouette for cleaner mystery outline)
	for sd: float in [-1.0, 1.0]:
		var paw := _poly_circle(mid + Vector2(sd * 14.5, 2.0), 4.2, 3.1, 12, sd * 0.45)
		_draw_shape(paw, fill_body, line_col if owned else sil_edge, lw * (0.85 if owned else 0.70))

	# 4. COLLAR / CAPE / BOW / BROOCH (drawn cleanly when owned; omitted inner seam in locked silhouette so silhouette reads sleek & iconic!)
	if owned:
		match skin_id:
			"sakura_blush":
				for pi in 5:
					var x := lerpf(-13.0, 13.0, float(pi) / 4.0)
					var y := 3.5 + absf(x) * 0.10
					draw_circle(mid + Vector2(x, y), 4.2, fill_cloak if (pi % 2 == 0) else fill_trim, true, -1, true)
					draw_arc(mid + Vector2(x, y), 4.2, 0.0, TAU, 14, line_col, 1.0, true)
				draw_circle(mid + Vector2(0.0, 4.2), 2.8, a_col, true, -1, true)
			"frost_gold":
				var cape := PackedVector2Array([
					mid + Vector2(-15.5, 1.5), mid + Vector2(-10.5, 7.5), mid + Vector2(0.0, 8.8),
					mid + Vector2(10.5, 7.5), mid + Vector2(15.5, 1.5), mid + Vector2(11.0, -0.5), mid + Vector2(-11.0, -0.5),
				])
				_draw_shape(cape, fill_cloak, line_col, lw * 0.85)
				for fi in 6:
					var x := lerpf(-12.0, 12.0, float(fi) / 5.0)
					draw_circle(mid + Vector2(x, 1.0), 3.1, Color("#fffaf2"), true, -1, true)
					draw_arc(mid + Vector2(x, 1.0), 3.1, 0.0, TAU, 12, line_col, 0.85, true)
				_draw_star4(mid + Vector2(0.0, 5.2), 4.2, 1.5, a_col, ink)
			"moonlight_pearl":
				var cape := PackedVector2Array([
					mid + Vector2(-16.0, 1.5), mid + Vector2(-11.5, 8.0), mid + Vector2(0.0, 9.2),
					mid + Vector2(11.5, 8.0), mid + Vector2(16.0, 1.5), mid + Vector2(11.0, -0.5), mid + Vector2(-11.0, -0.5),
				])
				_draw_shape(cape, fill_cloak, line_col, lw * 0.85)
				for pi in 7:
					var x := lerpf(-12.5, 12.5, float(pi) / 6.0)
					draw_circle(mid + Vector2(x, 1.2 + absf(x) * 0.08), 2.1, Color("#fffaf5"), true, -1, true)
				for sb: float in [-1.0, 1.0]:
					var bl := _poly_circle(mid + Vector2(sb * 4.8, 4.8), 4.0, 2.5, 12, -sb * 0.25)
					_draw_shape(bl, t_col, ink, 0.9)
				draw_circle(mid + Vector2(0.0, 4.8), 3.0, g_col, true, -1, true)
				draw_arc(mid + Vector2(0.0, 4.8), 3.0, 0.0, TAU, 12, ink, 0.85, true)
			"crimson_ember":
				var hc := PackedVector2Array([
					mid + Vector2(-15.5, -1.0), mid + Vector2(-12.0, 7.0), mid + Vector2(0.0, 8.5),
					mid + Vector2(12.0, 7.0), mid + Vector2(15.5, -1.0), mid + Vector2(10.0, 2.0), mid + Vector2(-10.0, 2.0),
				])
				_draw_shape(hc, fill_cloak, line_col, lw * 0.85)
				_draw_heart_2d(mid + Vector2(0.0, 4.8), 4.0, g_col, ink)
			"azure_flame":
				var cloud := PackedVector2Array([
					mid + Vector2(-15.5, 2.0), mid + Vector2(-9.5, 7.5), mid + Vector2(0.0, 9.0),
					mid + Vector2(9.5, 7.5), mid + Vector2(15.5, 2.0), mid + Vector2(10.0, 0.5), mid + Vector2(-10.0, 0.5),
				])
				_draw_shape(cloud, fill_cloak, line_col, lw * 0.85)
				draw_circle(mid + Vector2(0.0, 5.2), 3.0, a_col, true, -1, true)
				draw_circle(mid + Vector2(0.0, 5.2), 1.6, g_col, true, -1, true)
			_:
				var shawl := PackedVector2Array([
					mid + Vector2(-14.2, 2.0), mid + Vector2(-9.5, 6.8), mid + Vector2(0.0, 7.8),
					mid + Vector2(9.5, 6.8), mid + Vector2(14.2, 2.0), mid + Vector2(9.8, 0.8), mid + Vector2(-9.8, 0.8),
				])
				_draw_shape(shawl, fill_cloak, line_col, lw * 0.82)
				draw_circle(mid + Vector2(0.0, 4.6), 2.5, a_col, true, -1, true)

	# 5. ICONIC HEADGEAR / CROWN / DIADEM (rich distinctive shapes!)
	match skin_id:
		"sakura_blush":
			var beret := _poly_circle(mid + Vector2(-2.5, -19.0), 14.5, 7.8, 18, -0.18)
			_draw_shape(beret, fill_cloak, line_col, lw)
			# 5-petal sakura blossom on beret
			var fc := mid + Vector2(8.5, -21.0)
			for i in 5:
				var a := float(i) * TAU / 5.0
				draw_circle(fc + Vector2(cos(a) * 4.0, sin(a) * 4.0), 3.0, fill_trim if owned else sil_mid, true, -1, true)
				draw_arc(fc + Vector2(cos(a) * 4.0, sin(a) * 4.0), 3.0, 0.0, TAU, 10, line_col, 0.9, true)
			draw_circle(fc, 2.2, fill_acc if owned else sil_edge, true, -1, true)
		"lavender_mist":
			# Curled astronomer witch hat + dangling crescent moon!
			var brim := _poly_circle(mid + Vector2(-1.0, -15.5), 20.0, 4.2, 18, -0.10)
			_draw_shape(brim, fill_cloak, line_col, lw)
			var cone := PackedVector2Array([
				mid + Vector2(-12.5, -16.0), mid + Vector2(-5.0, -32.0),
				mid + Vector2(9.0, -34.0), mid + Vector2(14.5, -27.5),
				mid + Vector2(5.5, -26.5), mid + Vector2(11.0, -16.0),
			])
			_draw_shape(cone, fill_cloak, line_col, lw)
			_draw_crescent_2d(mid + Vector2(16.5, -23.5), 4.6, 3.0, -0.35, fill_acc if owned else sil_mid, line_col)
			if owned:
				_draw_star4(mid + Vector2(-2.0, -18.5), 3.4, 1.2, a_col)
		"mint_wisp":
			# Plump spotted mushroom cap + berry + twin leaves!
			var cap := PackedVector2Array()
			for i in 19:
				var a := lerpf(0.0, PI, float(i) / 18.0)
				cap.append(mid + Vector2(cos(a) * 20.5, -14.5 - sin(a) * 14.5))
			cap.append(mid + Vector2(-18.0, -12.5))
			cap.append(mid + Vector2(18.0, -12.5))
			_draw_shape(cap, fill_cloak, line_col, lw)
			if owned:
				for sp: Vector2 in [Vector2(-11.0, -19.0), Vector2(0.0, -24.0), Vector2(11.0, -18.5), Vector2(-4.0, -17.0)]:
					draw_circle(mid + sp, 3.0, Color("#fffaf2"), true, -1, true)
				draw_circle(mid + Vector2(-9.0, -24.5), 3.2, g_col, true, -1, true)
			# Sprouting twin leaves
			var l1 := _poly_circle(mid + Vector2(5.0, -30.5), 6.2, 2.8, 12, -0.5)
			var l2 := _poly_circle(mid + Vector2(-2.5, -31.0), 4.8, 2.4, 12, 0.55)
			_draw_shape(l1, fill_trim if owned else sil_mid, line_col, 1.1)
			_draw_shape(l2, fill_acc if owned else sil_mid, line_col, 1.0)
		"honey_pumpkin":
			# Ribbed pumpkin crown + curly vine + hanging mini lantern!
			for ox: float in [-9.0, 9.0, -4.5, 4.5, 0.0]:
				var rib := _poly_circle(mid + Vector2(ox, -19.5), 6.5, 6.2, 14)
				_draw_shape(rib, fill_cloak, line_col, 1.1)
			var stem := PackedVector2Array([
				mid + Vector2(-3.0, -24.5), mid + Vector2(1.0, -32.5), mid + Vector2(5.5, -31.0), mid + Vector2(3.0, -24.5),
			])
			_draw_shape(stem, fill_trim, line_col, 1.1)
			draw_line(mid + Vector2(14.0, -18.0), mid + Vector2(19.0, -11.0), line_col, 1.2, true)
			draw_circle(mid + Vector2(19.0, -7.5), 4.0, fill_acc if owned else sil_mid, true, -1, true)
			draw_arc(mid + Vector2(19.0, -7.5), 4.0, 0.0, TAU, 14, line_col, 1.1, true)
		"azure_flame":
			# Wide gold-rimmed bamboo conical hat + TWO hanging glowing palace lanterns!
			var bam := PackedVector2Array([
				mid + Vector2(-26.5, -13.0), mid + Vector2(0.0, -29.0), mid + Vector2(26.5, -13.0),
				mid + Vector2(0.0, -10.5),
			])
			_draw_shape(bam, fill_cloak, line_col, lw)
			draw_line(mid + Vector2(-26.5, -13.0), mid + Vector2(26.5, -13.0), fill_acc if owned else sil_edge, 2.0, true)
			draw_circle(mid + Vector2(0.0, -30.5), 3.0, fill_acc if owned else sil_mid, true, -1, true)
			# Twin hanging palace lanterns!
			for sd: float in [-1.0, 1.0]:
				var lx := sd * 22.0
				draw_line(mid + Vector2(lx, -13.0), mid + Vector2(lx, -7.5), fill_acc if owned else sil_edge, 1.2, true)
				draw_circle(mid + Vector2(lx, -3.5), 4.4, (Color("#ffcf6e") if sd > 0.0 else f_col) if owned else sil_mid, true, -1, true)
				draw_arc(mid + Vector2(lx, -3.5), 4.4, 0.0, TAU, 14, line_col, 1.1, true)
		"crimson_ember":
			# Sculpted curved twin horns with gold rings + floating ruby-gold flaming tiara!
			for sd: float in [-1.0, 1.0]:
				var horn := PackedVector2Array([
					mid + Vector2(sd * 7.5, -16.5),
					mid + Vector2(sd * 11.5, -23.5),
					mid + Vector2(sd * 14.5, -28.0),
					mid + Vector2(sd * 20.5, -33.5),
					mid + Vector2(sd * 18.5, -25.0),
					mid + Vector2(sd * 16.5, -19.5),
					mid + Vector2(sd * 13.0, -14.5),
				])
				_draw_shape(horn, fill_cloak, line_col, lw)
				if owned:
					draw_line(mid + Vector2(sd * 9.5, -19.5), mid + Vector2(sd * 15.5, -17.5), a_col, 2.0, true)
			# Central floating ruby tiara
			var tiara := PackedVector2Array([
				mid + Vector2(-8.0, -17.5), mid + Vector2(-6.0, -25.0), mid + Vector2(-2.5, -20.5),
				mid + Vector2(0.0, -28.5), mid + Vector2(2.5, -20.5), mid + Vector2(6.0, -25.0),
				mid + Vector2(8.0, -17.5),
			])
			_draw_shape(tiara, fill_acc if owned else sil_mid, line_col, 1.2)
			if owned:
				_draw_heart_2d(mid + Vector2(0.0, -23.0), 3.2, g_col, ink)
		"frost_gold":
			# 7-pointed Royal Jeweled Imperial Crown + Floating Ice-Star Finial!
			var crown := PackedVector2Array([
				mid + Vector2(-14.0, -16.5), mid + Vector2(-17.5, -29.0), mid + Vector2(-9.5, -22.5),
				mid + Vector2(-6.0, -31.5), mid + Vector2(0.0, -23.5), mid + Vector2(6.0, -31.5),
				mid + Vector2(9.5, -22.5), mid + Vector2(17.5, -29.0), mid + Vector2(14.0, -16.5),
			])
			_draw_shape(crown, fill_acc if owned else sil_mid, line_col, lw)
			_draw_star4(mid + Vector2(0.0, -34.5), 5.5, 2.0, fill_gem if owned else sil_edge, line_col)
			if owned:
				draw_circle(mid + Vector2(-10.5, -20.5), 2.1, g_col, true, -1, true)
				draw_circle(mid + Vector2(0.0, -20.5), 2.4, Color("#ff78b8"), true, -1, true)
				draw_circle(mid + Vector2(10.5, -20.5), 2.1, g_col, true, -1, true)
		"moonlight_pearl":
			# Grand Crescent Moon Diadem cradling a Ringed Mini-Planet + Aurora Star Gem!
			_draw_crescent_2d(mid + Vector2(0.0, -28.0), 13.5, 5.2, PI * 0.5, fill_acc if owned else sil_mid, line_col)
			# Mini ringed planet inside the crescent!
			draw_circle(mid + Vector2(0.0, -27.5), 4.6, fill_gem if owned else sil_mid, true, -1, true)
			draw_arc(mid + Vector2(0.0, -27.5), 4.6, 0.0, TAU, 16, line_col, 1.1, true)
			draw_polyline(_poly_circle(mid + Vector2(0.0, -27.5), 8.2, 2.3, 18, -0.35), fill_trim if owned else sil_edge, 1.4, true)
			_draw_star4(mid + Vector2(0.0, -16.8), 4.4, 1.5, fill_trim if owned else sil_edge, line_col)
			for sd: float in [-1.0, 1.0]:
				_draw_star4(mid + Vector2(sd * 14.0, -23.0), 3.0, 1.0, fill_acc if owned else sil_edge)
		_:
			# Tier 1 Default: Classic Tilted Watcher Witch Hat + tiny spirit flame tuft
			var brim := _poly_circle(mid + Vector2(-2.0, -15.5), 18.5, 3.8, 18, -0.15)
			_draw_shape(brim, fill_cloak, line_col, lw)
			var cone := PackedVector2Array([
				mid + Vector2(-12.0, -16.0), mid + Vector2(-5.5, -31.5), mid + Vector2(9.5, -16.5),
			])
			_draw_shape(cone, fill_cloak, line_col, lw)
			if owned:
				draw_line(mid + Vector2(-10.5, -18.0), mid + Vector2(8.0, -18.0), a_col, 2.4, true)
			# Little flame tuft beside hat
			var fl := _poly_circle(mid + Vector2(10.5, -24.5), 3.6, 5.2, 12, 0.25)
			_draw_shape(fl, f_col if owned else sil_mid, line_col, 1.1)

	# 6. CUTE FACE (unlocked) OR MYSTERIOUS STARLIGHT QUESTION EMBLEM (locked)
	if owned:
		var blush_col := Color(f_col.lerp(Color("#ff84a0"), 0.65).r, f_col.lerp(Color("#ff84a0"), 0.65).g, f_col.lerp(Color("#ff84a0"), 0.65).b, 0.65)
		draw_circle(mid + Vector2(-8.8, -1.8), 2.8, blush_col, true, -1, true)
		draw_circle(mid + Vector2(8.8, -1.8), 2.8, blush_col, true, -1, true)
		match skin_id:
			"sakura_blush", "mint_wisp":
				for sd: float in [-1.0, 1.0]:
					draw_arc(mid + Vector2(sd * 5.2, -5.2), 3.2, PI * 1.12, PI * 1.88, 10, ink, 1.8, true)
				draw_arc(mid + Vector2(0.0, -2.6), 2.4, 0.15, PI - 0.15, 10, ink, 1.4, true)
			"lavender_mist":
				draw_arc(mid + Vector2(-5.2, -5.2), 3.2, PI * 1.12, PI * 1.88, 10, ink, 1.8, true)
				draw_circle(mid + Vector2(5.4, -5.8), 3.1, ink, true, -1, true)
				draw_circle(mid + Vector2(4.6, -6.8), 1.2, Color.WHITE, true, -1, true)
				draw_circle(mid + Vector2(6.4, -4.6), 0.9, a_col, true, -1, true)
				draw_arc(mid + Vector2(0.0, -2.5), 2.2, 0.2, PI - 0.2, 10, ink, 1.4, true)
			"honey_pumpkin":
				for sd: float in [-1.0, 1.0]:
					draw_circle(mid + Vector2(sd * 5.4, -5.8), 2.9, ink, true, -1, true)
					draw_circle(mid + Vector2(sd * 5.2, -6.4), 1.3, f_col, true, -1, true)
					draw_arc(mid + Vector2(sd * 1.8, -2.4), 1.9, 0.1, PI - 0.1, 8, ink, 1.35, true)
			"crimson_ember":
				for sd: float in [-1.0, 1.0]:
					draw_circle(mid + Vector2(sd * 5.4, -5.8), 3.1, ink, true, -1, true)
					draw_circle(mid + Vector2(sd * 5.4, -5.6), 1.6, g_col, true, -1, true)
					draw_circle(mid + Vector2(sd * 4.6, -6.9), 0.9, Color.WHITE, true, -1, true)
				draw_arc(mid + Vector2(0.0, -2.6), 2.8, 0.15, PI - 0.15, 10, ink, 1.4, true)
				draw_colored_polygon(PackedVector2Array([mid + Vector2(1.4, -0.5), mid + Vector2(3.2, -0.5), mid + Vector2(2.3, 1.3)]), Color.WHITE)
			"frost_gold":
				for sd: float in [-1.0, 1.0]:
					draw_circle(mid + Vector2(sd * 5.4, -5.8), 3.3, ink, true, -1, true)
					_draw_star4(mid + Vector2(sd * 5.4, -5.8), 2.2, 0.8, g_col)
					draw_circle(mid + Vector2(sd * 4.4, -7.0), 1.0, Color.WHITE, true, -1, true)
				draw_arc(mid + Vector2(0.0, -2.4), 2.3, 0.2, PI - 0.2, 10, ink, 1.35, true)
			"moonlight_pearl":
				for sd: float in [-1.0, 1.0]:
					draw_circle(mid + Vector2(sd * 5.5, -5.8), 3.5, ink, true, -1, true)
					_draw_star4(mid + Vector2(sd * 5.5, -5.5), 2.2, 0.8, g_col)
					draw_circle(mid + Vector2(sd * 4.3, -7.2), 1.2, Color.WHITE, true, -1, true)
					draw_circle(mid + Vector2(sd * 6.5, -4.6), 0.9, t_col, true, -1, true)
				draw_arc(mid + Vector2(0.0, -2.4), 2.3, 0.2, PI - 0.2, 10, ink, 1.35, true)
			_:
				for sd: float in [-1.0, 1.0]:
					draw_circle(mid + Vector2(sd * 5.3, -5.8), 3.0, ink, true, -1, true)
					draw_circle(mid + Vector2(sd * 4.5, -6.9), 1.15, Color.WHITE, true, -1, true)
					draw_circle(mid + Vector2(sd * 6.2, -4.7), 0.75, Color.WHITE, true, -1, true)
				draw_arc(mid + Vector2(0.0, -2.5), 2.2, 0.2, PI - 0.2, 10, ink, 1.35, true)
	else:
		# Subtle glowing mystery emblem inside the refined silhouette
		draw_string(HEAD_FONT, mid + Vector2(-4.5, -0.5), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(tier_col.r, tier_col.g, tier_col.b, 0.88))

	# 7. Rarity Star Pips along bottom rim so difficulty tier is immediately clear!
	var star_count := clampi(tier, 1, 5)
	var span := float(star_count - 1) * 7.8
	for si in star_count:
		var sx := center.x - span * 0.5 + float(si) * 7.8
		var sy := 77.5 - absf(float(si) - float(star_count - 1) * 0.5) * 0.85
		_draw_star4(Vector2(sx, sy), 3.2, 1.3, tier_col, Color("#12171b"))
