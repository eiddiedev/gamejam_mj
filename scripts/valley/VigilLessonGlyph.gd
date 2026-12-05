extends Node2D
## Engraved equipment signs. Drawn once by the canvas at the card or inventory scale.

const Lessons := preload("res://scripts/valley/VigilLessons.gd")
const AMETHYST := Color("#ab80dc")
const LILAC := Color("#e4ccff")
const INK := Color("#192320")
const BRASS := Color("#b98550")
const BRONZE := Color("#785743")
const GOLD := Color("#e7bd7d")
const IVORY := Color("#f8dfaf")
const STEEL := Color("#b1c9c4")
const SHADE := Color("#536d70")
const ICE := Color("#bee6e4")
const FROST := Color("#70b8cb")
const FIRE := Color("#e68255")
const RED := Color("#a64d40")
const LEATHER := Color("#966853")

var equipment := ""
var rank := 1
var small := false

func _draw() -> void:
	place()
	match equipment:
		"blade": sword()
		"ring": ring()
		"lamp": lantern()
		"spark": falcon_flight()
		"step": boot()
		"hook": hunter_hook()
		"bolt": crossbow()
		"oil": oil_flask()
		"vitality": heart_pendant()
		"quake": war_hammer()
		"frost": frost_nova()
		"reaper": soul_scythe()

# Everything below shares a 152-unit drawing area. Slots have larger solid shapes
# and omit etching so they still read at a glance beside a rank number.
func place(offset := Vector2.ZERO, angle := 0.0, size_factor := 1.0) -> void:
	var unit := .23 if small else 1.0
	draw_set_transform(offset * unit, angle, Vector2.ONE * (unit * size_factor))

func vertices(xy: PackedFloat32Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		pts.append(Vector2(xy[i], xy[i + 1]))
	return pts

func face(xy: PackedFloat32Array, tint: Color) -> void:
	var pts := vertices(xy)
	draw_colored_polygon(pts, tint)
	pts.append(pts[0])
	draw_polyline(pts, tint, .9, true)

func stroke(xy: PackedFloat32Array, tint: Color, width := 1.8) -> void:
	draw_polyline(vertices(xy), tint, width, true)

func jewel(x: float, y: float, radius: float, tint: Color) -> void:
	face([x, y-radius, x+radius*.65, y, x, y+radius, x-radius*.65, y], tint)

func heart_pendant() -> void:
	var enamel := Color("#a3374f")
	var ruby := Color("#dd5972")
	var leaf := Color("#71cba8")
	# The chain leads into a ruby locket. The later ranks sprout pairs of leaves
	# around the bezel as the pendant gains its recovery effect.
	for side: int in [-1, 1]:
		stroke([side*40,-63, side*31,-44, side*14,-29, side*4,-20], BRONZE, 6.)
		stroke([side*40,-63, side*31,-45, side*14,-30, side*4,-21], GOLD, 2.3)
		if rank >= 4:
			stroke([0,49, side*25,39, side*43,23], BRASS, 4.)
			face([side*21,40, side*27,25, side*51,13, side*45,31, side*34,40], leaf)
		if rank >= 5:
			stroke([side*40,30, side*52,9, side*53,-2], BRASS, 3.)
			face([side*47,19, side*46,4, side*61,-17, side*63,1, side*56,13], leaf)
		if rank >= 6:
			face([side*51,0, side*42,-14, side*43,-38, side*56,-25, side*58,-11], ICE)
	draw_arc(Vector2(0,-23), 8., 0., TAU, 24, GOLD, 4., true)
	face([0,-8,-12,-19,-27,-17,-38,-6,-38,9,-29,24,0,51,29,24,38,9,38,-6,27,-17,12,-19], BRASS)
	face([0,0,-14,-12,-25,-11,-31,-4,-31,7,-22,20,0,41,22,20,31,7,31,-4,25,-11,14,-12], enamel)
	face([-25,-11,-14,-12,0,0,-9,11,-30,5,-31,-4], ruby)
	face([-30,6,-9,11,0,40,-22,20], RED)
	face([0,0,14,-12,25,-11,30,-4,9,10,-9,11], Color("#bf4358"))
	stroke([-36,0,-33,-8,-26,-15,-14,-16], IVORY, 2.8)
	if rank >= 2:
		for side: int in [-1,1]:
			face([side*18,32, side*34,17, side*43,2, side*43,14, side*36,27, side*23,38], GOLD)
	if rank >= 3:
		jewel(0,50,12., GOLD)
		jewel(0,50,7., ruby)
	if rank >= 6:
		stroke([-20,8,-10,8,-5,1,1,16,7,4,11,8,20,8], IVORY, 3.5)

# One end of a forged ribbon tapers to a point as it follows the circumference.
func ribbon(center: Vector2, radius: float, start: float, finish: float, width: float, tint: Color) -> void:
	var pts := PackedVector2Array()
	const STEPS := 32
	for i in STEPS+1:
		var t := float(i) / STEPS
		pts.append(center + Vector2.from_angle(lerpf(start, finish, t)) * radius)
	for i in range(STEPS, -1, -1):
		var t := float(i) / STEPS
		pts.append(center + Vector2.from_angle(lerpf(start, finish, t)) * (radius-width*lerpf(1.,.04,t)))
	draw_colored_polygon(pts, tint)
	pts.append(pts[0])
	draw_polyline(pts, tint, .8, true)

func sword() -> void:
	# A detached wave leaves a strip of open air ahead of the weapon.
	match mini(rank, 6):
		2:
			ribbon(Vector2(-5, 3), 61., -.38, 2.92, 16., SHADE)
			ribbon(Vector2(-5, 3), 61., -.38, 2.92, 4., ICE)
		3:
			sword_wave(Vector2(36, -42), .68, .55)
		4:
			sword_wave(Vector2(28, -33), .68, 1.02)
		5:
			sword_wave(Vector2(-15, -48), -.08, .49)
			sword_wave(Vector2(33, -43), .67, .61)
			sword_wave(Vector2(57, -1), 1.43, .49)
		6:
			sword_wave(Vector2(22, -28), .68, 1.32)
			place(Vector2(39, -47), .68)
			face([-23,-14,-17,-30,-17,-17], STEEL)
			face([8,-18,19,-33,15,-18], ICE)
			face([26,-6,35,-18,32,-5], FROST)
	var heavy := rank >= 4
	var width := 15. if heavy else 10.
	if rank >= 3:
		place(Vector2(-19, 21), .68, .74)
	else:
		place(Vector2(-2, 0), .63)
	# Tapered leaf blade, bright cutting edge and a deep central fuller.
	face([0,-81,width,-54,width-1,12,5,21,-4,21,-width,12,-width,-46], STEEL)
	face([0,-78,2,-45,1,13,-4,20,-width,11,-width,-46], SHADE)
	face([0,-76,width-1,-54,width-1,11,6,16,6,-44], IVORY)
	if not small:
		stroke([0,-55,-2,7], INK, 1.8)
		jewel(0,8,2.4,GOLD)
		if rank >= 6:
			for y in [-35,-24,-13]:
				stroke([-5,y,0,y+3,4,y-1],IVORY,2.)
	if heavy:
		face([-width,0,-width-5,7,-9,16,0,19,-4,11], GOLD)
	# The quillons curve toward the tip. Their open angle reads even in the rack.
	face([-32,10,-21,16,-6,16,0,13,7,16,21,16,32,8,28,21,10,26,0,23,-11,26,-27,22], GOLD)
	face([-27,22,-9,20,0,23,-10,27,-24,25], BRONZE)
	jewel(0,21,5.,INK)
	face([-5,25,5,25,4,50,0,56,-5,50], LEATHER)
	if not small:
		for y in [29,36,43]:
			stroke([-4,y+3,4,y], IVORY, 1.8)
	jewel(0,58,8.,GOLD)
	jewel(0,58,3.,BRONZE)

func sword_wave(origin: Vector2, tilt: float, factor: float) -> void:
	place(origin, tilt, factor)
	face([-43,12,-37,-3,-24,-16,-8,-23,7,-24,25,-18,36,-6,43,12,
		27,1,14,-3,19,3,0,-3,-12,-2,-8,-6,-23,-2], Color("#42536d"))
	face([-43,12,-37,-3,-24,-16,-8,-23,7,-24,25,-18,36,-6,43,12,
		28,-5,13,-14,-5,-15,-23,-10], FROST)
	face([-37,-3,-24,-16,-8,-23,7,-24,23,-18,6,-19,-8,-18,-24,-11], ICE)

func ring() -> void:
	var count := Lessons.ring_count(rank)
	if count == 1:
		place(Vector2.ZERO, -.26, 1.02)
		cutting_ring(true)
		return
	if count == 2:
		for side: int in [-1, 1]:
			place(Vector2(33, -24) * side, side * .42, .57)
			cutting_ring(false)
		return
	if rank == 4:
		# One inner blade has left its orbit. Its return stroke curls back beneath it.
		stroke([29,-17, 25,-11, 16,-3, 5,1, -1,-3], AMETHYST, 5.)
		if not small:
			stroke([28,-16, 24,-11, 14,-2], LILAC, 1.7)
			stroke([0,3, -2,-4, 5,-4], LILAC, 2.5)
	for i in count:
		var angle := TAU * i / count - .68
		var axis := Vector2.from_angle(angle)
		var inner := i % 2 == 0
		var orbit_radius := 24. if inner else 55.
		var blade_size := .27 if inner else .35
		if count == 4:
			blade_size = .31 if inner else .43
		if rank == 5:
			# The trails start at the trailing edge, leaving each hole clear.
			var edge := angle + (.67 if inner else -.36)
			var turn := .86 if inner else -.57
			ribbon(Vector2.ZERO, orbit_radius, edge, edge + turn, 5., AMETHYST)
		if rank >= 6:
			orbit_radius = 51. if inner else 58.
			blade_size = .32
			place(Vector2.ZERO, angle)
			var heel := orbit_radius - 18.
			face([7,-1, heel-4,-5, heel,0, heel-5,4], AMETHYST)
			if not small:
				face([16,-1, heel-4,-3, heel-2,0, heel-5,1], LILAC)
			place()
		var at := axis * orbit_radius
		if rank == 4 and i == 0:
			at = Vector2(33, -34)
		place(at, angle, blade_size)
		cutting_ring(false)
		place()

func cutting_ring(engrave: bool) -> void:
	# Each blade has an open bore, a bronze shank and three swept cutting teeth.
	draw_arc(Vector2.ZERO, 45., 0., TAU, 48, BRONZE, 12., true)
	for tooth in 3:
		var a := TAU * tooth / 3. - 1.41
		var radial := Vector2.from_angle(a)
		ribbon(Vector2.ZERO, 59., a, a + 2.21, 17., GOLD)
		ribbon(Vector2.ZERO, 55., a + .03, a + 1.76, 10., BRASS)
		var barb := PackedVector2Array([radial * 64.,radial.rotated(.19) * 56.,
				radial.rotated(.48) * 55.,radial.rotated(.20) * 44.])
		draw_colored_polygon(barb, IVORY)
		if engrave and not small:
			ribbon(Vector2.ZERO, 51., a + .25, a + 1.35, 3.3, AMETHYST)
			draw_circle(radial.rotated(.12) * 51., 2.4, INK, true, -1., true)
			draw_circle(radial.rotated(.12) * 51., 1.1, LILAC, true, -1., true)

func lantern() -> void:
	var winter := rank == 4 or rank >= 6
	var burning := rank >= 5
	var iron := STEEL if winter else BRASS
	var rim := ICE if winter else GOLD
	var glass := FROST if winter else FIRE if burning else GOLD
	var radius := 48.0 + 8.0 * mini(rank, 3)
	for band in range(6, 0, -1):
		draw_circle(Vector2.ZERO, radius * band / 6.0, Color(glass, .09), true, -1.0, true)
	place(Vector2.ZERO, 0., .84 if rank >= 2 else .9)
	# Wrought handle, split reflector and glass frame.
	draw_arc(Vector2(0,-50),14.,PI-.1,TAU+.1,32,iron,4.,true)
	face([-14,-48,12,-48,16,-41,7,-37,-10,-40], rim)
	face([-35,-28,-18,-40,0,-45,15,-41,35,-28,24,-24,-26,-24], iron)
	face([-32,-28,-1,-43,-9,-28], rim)
	face([1,-42,25,-30,10,-29], SHADE if winter else BRONZE)
	face([-35,-25,35,-25,29,-18,-30,-18], rim)
	face([-27,-16,-19,-16,-17,28,-9,41,-17,41,-25,30], iron)
	face([18,-16,26,-16,24,30,16,41,9,41,17,28], rim)
	if winter:
		face([0,-20,13,-2,10,16,0,34,-12,17,-14,1], FROST)
		face([0,-18,1,5,0,29,-6,11,-5,-2], ICE)
		face([1,5,13,-2,9,17,1,29], SHADE)
	else:
		lantern_flame(burning)
	face([-25,37,-13,41,15,41,25,37,20,46,9,50,-10,50,-20,46], rim)
	face([-15,52,15,52,9,58,0,61,-9,58], iron)
	if rank == 4 or rank >= 6:
		# Facets grow out of the guard and rupture at the frost-fire tier.
		face([-24,30,-41,13,-35,38,-22,46], FROST)
		face([-41,13,-31,32,-22,46,-35,38], ICE)
		face([-21,44,-34,43,-30,57,-22,54], SHADE)
		face([-13,48,-6,49,-11,70], FROST)
		if rank >= 6:
			face([-35,13,-51,5,-45,18,-38,23], ICE)
			face([-42,34,-54,29,-50,40], FROST)
			face([16,42,12,27,22,13,21,24,39,4,37,23,43,15,40,35,32,44,23,48], FIRE)
			face([21,42,23,31,34,19,29,36], IVORY)
			face([38,7,43,-7,49,-11,45,2], FIRE)
			jewel(48,-21,4.5,IVORY)
		else:
			face([16,38,31,22,26,39,19,46], ICE)
	elif rank == 5:
		face([-24,37,-37,20,-32,23,-37,0,-25,14,-26,5,-18,25], RED)
		face([23,38,19,23,38,0,35,20,43,12,39,29,32,39], FIRE)
		jewel(43,-8,4.,IVORY)
	if not small:
		stroke([-30,-22,29,-22], INK, 1.3)
		stroke([-14,45,13,45], INK, 1.6)

func lantern_flame(flared: bool) -> void:
	if flared:
		face([-11,27,-15,16,-9,0,-6,8,2,-3,6,-22,14,-9,9,1,15,11,13,24,5,33,-3,34], FIRE)
		face([-6,23,-4,15,3,8,6,-1,8,11,7,18,9,23,3,29,-2,29], IVORY)
	else:
		jewel(0,9,21.,GOLD)
		jewel(0,11,10.,IVORY)

func falcon_flight() -> void:
	var count := Lessons.spark_count(rank)
	var mounts: Array[Vector2] = [Vector2(-4,7)]
	var headings: Array[float] = [-.07]
	var unit := .91
	if count == 2:
		mounts = [Vector2(-32,-13), Vector2(30,23)]
		headings = [-.27,.08]
		unit = .56
	elif count == 3:
		if rank == 3:
			mounts = [Vector2(-42,-5),Vector2(42,-5),Vector2(0,34)]
			headings = [-.74,.64,-.1]
		else:
			mounts = [Vector2(-43,25),Vector2(43,25),Vector2(0,-4)]
			headings = [-.33,.25,-.20]
		unit = .47
	elif count == 4:
		if rank == 5:
			mounts = [Vector2(-44,27),Vector2(44,27),Vector2(-29,-17),Vector2(29,-17)]
			headings = [-.31,.25,-.24,.22]
		else:
			mounts = [Vector2(-53,14),Vector2(-20,40),Vector2(16,-1),Vector2(50,26)]
			headings = [-.20,-.20,-.20,-.20]
		unit = .35
	elif count == 5:
		mounts = [Vector2(-51,28), Vector2(-29,0), Vector2(0,-22), Vector2(29,0), Vector2(51,28)]
		headings = [-.32,-.16,0.,.16,.32]
		unit = .29
	for i in count:
		# Emit from the beak, so the visible shot belongs to a particular iron wing.
		var muzzle := mounts[i] + Vector2(14,-32).rotated(headings[i]) * unit
		place(muzzle, headings[i])
		var length := 23.
		match mini(rank, 6):
			2: length = 32. if i == 0 else 10.
			3: length = 19.
			4: length = 48. if i == 2 else 12.
			5: length = 33. if i >= 2 else 12.
			6: length = 47.
		if rank == 4 and i == 2:
			for y: float in [-22.,-34.]:
				face([-14,y+5, -9,y-2, -3,y-4, -5,y+2], STEEL)
				face([4,y-5, 14,y-7, 9,y-1, 4,y+1], SHADE)
		if rank == 5 and i >= 2:
			stroke([-1,-12, -9,-22, -14,-31], FIRE, 3.3)
			stroke([0,-13, 9,-22, 15,-28], GOLD, 3.3)
		else:
			face([-2,0, -3,-length*.57, 0,-length, 2,-length*.4], FIRE)
			if rank >= 6 or count == 1:
				stroke([0,-4, 0,-length*.80], IVORY, 1.5)
		place(mounts[i], headings[i], unit)
		falcon(not small and count <= 2)

func falcon(detail: bool) -> void:
	# The wings bend at the shoulder and open into separate, swept iron pinions.
	for side in [-1, 1]:
		face([side*6,-13, side*31,-31, side*46,-21, side*72,22,
			side*48,8, side*58,27, side*37,16, side*43,33, side*22,17, side*9,10], SHADE)
		face([side*7,-12, side*31,-31, side*46,-21, side*62,5, side*32,-16, side*18,-2], STEEL)
		face([side*30,-25, side*44,-18, side*69,19, side*48,4], STEEL)
		face([side*24,-11, side*38,-10, side*56,24, side*36,10], STEEL)
		if detail:
			stroke([side*12,-12, side*29,-25, side*40,-22], IVORY, 1.8)
			stroke([side*30,-12, side*39,-6, side*47,8], SHADE, 1.8)
			draw_circle(Vector2(side*18,-8), 2.8, BRASS, true, -1., true)
		# Forked tail spreads out behind the keel.
		face([side*4,13, side*10,25, side*17,54, side*4,46, 0,35], STEEL)
	face([-8,-28, 4,-36, 11,-26, 15,-8, 10,14, 0,37, -10,18, -14,-4], BRONZE)
	face([-8,-29, 1,-38, 10,-38, 15,-31, 8,-24, -1,-17, -10,-18], STEEL)
	face([5,-33, 13,-36, 22,-31, 19,-22, 17,-28, 9,-27], GOLD)
	face([-5,-13, 2,-6, 7,-15, 9,0, 5,10, -1,21, -8,6], FIRE)
	face([2,-6, 4,1, 1,12, -3,4], IVORY)
	if detail:
		stroke([-9,-25, -1,-28, 6,-30], IVORY, 1.8)
		draw_circle(Vector2(8,-31), 1.7, INK, true, -1., true)

func boot() -> void:
	match mini(rank, 6):
		2:
			face([-73,-4,-31,-9,-18,-6,-32,-2], STEEL)
			face([-61,12,-30,7,-17,9,-30,13], BRASS)
		3:
			face([-58,40,-41,27,-31,27,-41,34], FROST)
			face([-45,48,-35,37,-29,36,-33,44], STEEL)
		4:
			ribbon(Vector2(-37, 1), 25., 2.53, .34, 5., GOLD)
			face([-62,-2,-55,-14,-52,-27,-43,-13,-43,-6,-49,2,-57,4], FROST)
			face([-55,-13,-52,-23,-52,-12,-58,-4], ICE)
		5:
			boot_print(Vector2(-53, 33), .9)
			boot_print(Vector2(-25, 46), .76)
		6:
			# Three points of impact ignite a single continuous wake under the boot.
			face([-73,53,-59,45,-64,29,-52,41,-42,42,-47,19,-37,30,
				-31,37,-14,36,-19,19,-8,32,2,32,13,19,11,29,39,17,
				26,30,9,39,-13,43,-33,48,-55,54], RED)
			face([-63,50,-49,44,-40,45,-43,33,-34,42,-17,41,-11,38,6,36,25,26,
				14,36,-9,44,-31,49,-53,53], FIRE)
			for x in [-52, -25, 3]:
				jewel(x, 27 - (x + 52) * .19, 4., IVORY)
	if rank >= 2:
		place(Vector2(14, -9 if rank >= 5 else -1), -.23, .91)
	# A high riding boot in profile with a forward-pointed solleret and lifted heel.
	face([-28,-55,16,-48,11,-28,6,-13,7,3,18,17,42,23,52,32,54,39,42,43,17,43,-5,35,-15,34,-20,41,-38,35,-38,22,-28,5,-22,-9],LEATHER)
	face([-29,-55,17,-48,15,-37,-26,-43],GOLD)
	face([-24,-40,10,-34,5,-13,-4,-4,-15,-6,-19,-23],BRASS)
	face([-20,-37,-11,-34,-8,-10,-14,-9],GOLD)
	face([-25,4,-18,-5,-7,-3,7,11,-2,19,-15,16],BRONZE)
	face([3,5,16,15,27,20,20,27,4,23,-2,18],GOLD)
	face([19,28,31,22,44,25,51,32,50,36,35,36],BRASS)
	face([-38,25,-22,29,-7,27,14,34,32,37,53,34,54,41,43,46,15,45,-7,38,-18,36,-20,43,-38,38],GOLD)
	if not small:
		stroke([-21,-27,9,-22],IVORY,2.)
		stroke([-19,-19,7,-14],INK,2.)
		draw_circle(Vector2(-8,8),3.,GOLD,true,-1.,true)
		stroke([27,25,34,32,44,32],IVORY,1.8)
	if rank >= 3:
		for x in [-29,8,34]:
			face([x,39,x+9,41,x+1,53], STEEL)
	if rank == 1:
		face([-26,10,-39,6,-45,-9,-38,-4,-44,-20,-25,-9,-21,-2], STEEL)
		face([-39,-13,-25,-6,-24,1,-33,-2], SHADE)
	elif rank >= 5:
		face([-29,32,-14,34,7,40,39,43,49,41,41,47,13,46,-9,40,-28,38], FIRE)

func boot_print(origin: Vector2, factor: float) -> void:
	place(origin, .72, factor)
	face([-7,-11,-3,-19,0,-10,4,-15,9,-5,8,4,3,11,-4,10,-8,3], FIRE)
	face([-3,-7,0,-2,4,-6,4,1,0,6,-4,4], IVORY)
	face([-4,14,3,15,2,21,-4,21], RED)

func hunter_hook() -> void:
	# Chain and eyes share their endpoints so the pose also shows which way the hooks pull.
	match mini(rank, 6):
		1:
			hook_chain([-28,-64,-29,-46,-17,-26])
			hook_iron(Vector2(-17,-26), -.31, 1.25)
		2:
			hook_chain([-56,31,-62,5,-53,-22,-27,-44,1,-55,27,-51])
			hook_iron(Vector2(27,-51), .22, 1.13)
		3:
			hook_chain([-52,-31,-27,-55,0,-48,26,-47,52,-22])
			hook_iron(Vector2(-52,-31), .16, .96)
			hook_iron(Vector2(52,-22), -.16, .96, true)
		4:
			hook_chain([-54,-17,-49,-44,0,-65,49,-44,54,-17])
			hook_sword()
			hook_iron(Vector2(-54,-17), -.26, .86)
			hook_iron(Vector2(54,-17), .26, .86, true)
		5:
			hook_chain([-53,-37,-50,2,-32,25,-4,35,28,27,52,2,57,-32])
			for x: float in [-28.,0.,28.]:
				var y := 32. - absf(x)*.27
				face([x-5,y+3,x-9,y-18,x+5,y-1,x+8,y+13], STEEL)
			hook_iron(Vector2(-53,-37), -.50, .75)
			hook_iron(Vector2(57,-32), .42, .75, true)
		6:
			hook_chain([-57,-7,-41,-36,-11,-63,30,-43,57,-7])
			hook_chain([-57,-7,-35,19,0,34,35,19,57,-7])
			hook_iron(Vector2(-11,-63), .15, .70)
			hook_iron(Vector2(-57,-7), -.16, .85)
			hook_iron(Vector2(57,-7), .16, .85, true)
			place()
			jewel(0,32,7.,GOLD)

func hook_chain(xy: PackedFloat32Array) -> void:
	place()
	var path := vertices(xy)
	draw_polyline(path, BRONZE, 6.5, true)
	for i in range(1, path.size()):
		var segment := path[i] - path[i-1]
		var links := maxi(1, roundi(segment.length()/14.))
		var side := segment.normalized().orthogonal() * (3.8 if small else 3.)
		for j in links:
			var a := path[i-1] + segment * float(j)/links
			var b := path[i-1] + segment * float(j+1)/links
			var mid := (a+b)*.5
			draw_polyline(PackedVector2Array([a,mid+side,b,mid-side,a]), BRASS, 2.5, true)
			draw_line(a,mid+side,GOLD,2.1,true)

func hook_iron(eye: Vector2, angle: float, factor: float, mirrored := false) -> void:
	var unit := .23 if small else 1.
	draw_set_transform(eye*unit,angle,Vector2(-1. if mirrored else 1.,1.)*unit*factor)
	# A dark forged bevel carries the bright, backwards-facing barb.
	face([-8,8,5,8,1,42,7,55,17,57,27,50,32,36,22,38,39,13,46,34,42,55,30,70,15,76,-1,70,-12,54,-14,37], SHADE)
	face([2,10,5,8,1,42,7,55,17,57,27,50,32,36,22,38,39,13,38,43,28,59,15,65,2,59,-5,45], STEEL)
	face([39,13,41,32,31,40,32,36,22,38], ICE)
	draw_arc(Vector2.ZERO,8.5,0.,TAU,22,GOLD,5.5,true)
	stroke([-11,12,4,13],BRASS,5.)
	if not small:
		stroke([-9,43,-5,55,3,64,14,69],IVORY,1.7)

func hook_sword() -> void:
	face([-6,35,-8,-12,0,-38,8,-12,6,35], BRASS)
	face([0,-38,8,-12,5,34,0,31], IVORY)
	stroke([-13,35,0,38,13,35], GOLD, 4.)
	stroke([0,38,0,53], BRASS, 5.)

func crossbow() -> void:
	# Tilt the entire shooting diagram along one axis. Double shots are staggered along that axis.
	place(Vector2(0,2),.64)
	match mini(rank, 6):
		1:
			bow_frame(1.)
			bow_quarrel(0.,-62.,76.)
		2:
			bow_frame(.83,14.)
			bow_armor(0.,-36.,1.)
			bow_quarrel(0.,-72.,70.)
		3:
			bow_frame(.86,11.)
			bow_quarrel(-12.,-68.,54.)
			bow_quarrel(12.,-42.,55.)
		4:
			bow_frame(.74,24.)
			face([17,-61,28,-69,43,-65,47,-54,41,-38,26,-32,17,-46], BRONZE)
			stroke([17,-61,28,-69,43,-65,47,-54,41,-38,26,-32], GOLD, 3.)
			face([31,-60,38,-56,34,-48,28,-50], BRASS)
			stroke([30,-20,34,-27], STEEL, 3.)
			stroke([40,-21,44,-34], FROST, 2.)
			bow_quarrel(-9.,-63.,48.)
			bow_quarrel(10.,-40.,47.)
		5:
			bow_frame(.70,26.)
			for y: float in [-58.,-36.,-14.]:
				bow_armor(0.,y,.79)
			bow_quarrel(-7.,-77.,70.)
			bow_quarrel(7.,-48.,50.)
		6:
			bow_frame(.73,26.)
			for i in 7:
				var direction := Vector2.UP.rotated((i-3)*.32)
				var side := direction.orthogonal()
				var origin := Vector2(0,-37) + direction * (9. if i % 2 == 0 else 15.)
				var tip := origin + direction * (24. if i % 2 == 0 else 16.)
				draw_colored_polygon(PackedVector2Array([origin-side*2.5,tip,origin+side*3.,origin-direction*3.]), ICE if i % 2 == 0 else FROST)
			bow_quarrel(0.,-40.,57.,1.65)

func bow_frame(factor: float, y := 0.) -> void:
	# Preserve the parent shooting axis while placing the shorter stock below the action.
	var origin := Vector2(0,2) + Vector2(0,y).rotated(.64)
	place(origin,.64,factor)
	face([-6,-33,5,-33,10,29,7,43,12,54,4,65,-10,61,-11,48,-6,31],LEATHER)
	face([-4,8,0,10,-2,46,-7,57,-9,48],BRASS)
	for side: int in [-1,1]:
		face([side*4,-31,side*25,-36,side*48,-27,side*62,-5,side*59,3,side*42,-13,side*24,-17,side*7,-13],SHADE)
		face([side*4,-31,side*25,-36,side*46,-27,side*59,-8,side*43,-20,side*23,-24,side*7,-19],STEEL)
		face([side*45,-25,side*50,-21,side*44,-14,side*39,-16],GOLD)
	stroke([-60,-4,0,16,60,-4],IVORY,2.8)
	face([-10,-22,0,-27,9,-21,8,8,0,14,-8,8],BRASS)
	face([-4,-19,0,-21,3,-18,3,8,-3,8],SHADE)
	stroke([-8,45,8,45],GOLD,4.)
	place(Vector2(0,2),.64)

func bow_quarrel(x: float, tip: float, length: float, width := 1.) -> void:
	var tail := tip+length
	stroke([x,tip+6,x,tail],STEEL,3.8*width)
	face([x,tip,x+8*width,tip+20*width,x+2*width,tip+16*width,x-6*width,tip+21*width], FROST)
	face([x,tip,x+2.3*width,tip+16*width,x-6*width,tip+21*width],ICE)
	for side: int in [-1,1]:
		face([x,tail-9,x+side*6*width,tail-4,x+side*7*width,tail+4,x,tail], SHADE)

func bow_armor(x: float, y: float, factor: float) -> void:
	# Two pieces of the same bronze plate open around the shaft.
	face([x-27*factor,y-8*factor,x-7*factor,y-5*factor,x-12*factor,y+1,x-5*factor,y+9*factor,x-21*factor,y+5*factor],BRONZE)
	face([x+8*factor,y-4*factor,x+24*factor,y-12*factor,x+23*factor,y+4*factor,x+6*factor,y+10*factor,x+12*factor,y+2],BRASS)
	stroke([x-26*factor,y-8*factor,x-7*factor,y-5*factor],GOLD,2.5)
	stroke([x+8*factor,y-4*factor,x+23*factor,y-11*factor],GOLD,2.5)

func oil_flask() -> void:
	match mini(rank, 6):
		1:
			draw_flask(Vector2(0,4), .28, 1.18)
		2:
			oil_pool(Vector2(-3,37),1.17)
			draw_flask(Vector2(9,-10), .55, .97)
		3:
			draw_flask(Vector2(-30,-9), -.39, .87)
			draw_flask(Vector2(32,10), .38, .77)
		4:
			oil_pool(Vector2(-1,41),1.19)
			oil_tongue(Vector2(-51,40), .97)
			oil_tongue(Vector2(46,37), 1.22)
			draw_flask(Vector2(-25,-14), -.47, .75)
			draw_flask(Vector2(28,-11), .34, .73)
		5:
			oil_pool(Vector2(-33,32),.64)
			oil_pool(Vector2(32,22),.72)
			place()
			stroke([-34,25,-14,35,-2,24,8,28,18,19,37,18],FIRE,5.5)
			oil_tongue(Vector2(-43,34),.89)
			oil_tongue(Vector2(47,22),.53)
			draw_flask(Vector2(-29,-19),-.34,.69)
			draw_flask(Vector2(24,-34),.32,.63)
		6:
			place()
			face([-67,47,-46,33,-39,34,-21,22,-6,23,26,-1,61,-8,48,9,28,15,16,28,-6,32,-22,42,-46,48], RED)
			face([-60,45,-41,39,-20,27,-6,28,25,5,44,0,27,10,8,26,-11,32,-30,42], FIRE)
			for i in 3:
				var center := Vector2(-42+i*42,14-i*19)
				oil_tongue(center+Vector2(9,30), .56)
				draw_flask(center, -.45+float(i)*.23, .57)

func draw_flask(center: Vector2, angle: float, factor: float) -> void:
	place(center,angle,factor)
	# Burgundy clay, a beaten copper strap and the lit linen wick read as separate materials.
	face([-10,-42,10,-42,11,-24,24,-14,33,0,35,17,29,33,16,44,-9,48,-24,41,-34,28,-36,9,-31,-6,-18,-18,-11,-25],Color("#713d38"))
	face([-9,-36,7,-36,8,-22,23,-9,28,4,27,19,13,34,-5,38,-21,30,-30,16,-27,0,-17,-14,-9,-20], Color("#ba634e"))
	face([-15,-14,-6,-19,4,-17,-7,-9,-18,5,-20,15,-23,7,-22,-3],Color("#e6966d"))
	face([-35,6,-20,13,4,14,25,7,33,1,34,11,21,18,0,23,-20,21,-34,16],BRASS)
	stroke([-34,6,-20,12,3,14,21,9,32,2],GOLD,2.6)
	face([-12,-45,10,-45,13,-37,8,-33,-9,-33,-13,-37],GOLD)
	stroke([-3,-44,-3,-51,3,-54,8,-52],IVORY,3.8)
	face([6,-51,6,-57,12,-62,13,-72,19,-60,16,-54,11,-51],FIRE)
	face([9,-51,11,-57,14,-60,13,-55],IVORY)
	if not small:
		draw_circle(Vector2(-5,18),2.4,BRONZE,true,-1.,true)
		draw_circle(Vector2(15,14),2.1,IVORY,true,-1.,true)

func oil_pool(center: Vector2, factor: float) -> void:
	place(center,0.,factor)
	face([-57,2,-44,-7,-27,-8,-17,-14,8,-12,17,-17,39,-12,53,-5,48,0,60,4,40,12,18,11,0,16,-25,12,-31,14,-48,10], Color("#783d3c"))
	face([-50,3,-27,0,-15,-7,1,-5,17,-10,37,-8,48,-3,31,-4,13,0,7,5,-15,6,-28,10], RED)
	stroke([-53,4,-38,8,-28,7],FIRE,2.6)
	stroke([17,7,35,7,48,2],BRASS,2.4)

func oil_tongue(base: Vector2, factor: float) -> void:
	place(base,0.,factor)
	face([-12,0,-15,-10,-11,-21,-8,-15,-2,-24,0,-32,6,-41,8,-29,6,-20,10,-24,13,-12,9,-3,0,2], FIRE)
	face([-6,-1,-6,-11,0,-16,3,-24,5,-16,2,-10,5,-11,5,-5,0,0],IVORY)

func war_hammer() -> void:
	# Forged seismic warhammer + golden shockwave arcs.
	place(Vector2.ZERO, 0.0, 1.0)
	if rank >= 2:
		draw_arc(Vector2(0, 36), 44., -2.55, -.58, 22, GOLD, 3.6, true)
	if rank >= 5:
		draw_arc(Vector2(0, 36), 58., -2.65, -.48, 26, FIRE, 2.8, true)
	# Handle
	face([-6,-46, 6,-46, 8,54, -8,54], LEATHER)
	stroke([-5,-44, -5,52], GOLD, 2.0)
	# Heavy iron-gold hammerhead
	face([-46,-42, 46,-42, 52,-22, 44,-4, -44,-4, -52,-22], BRONZE)
	face([-38,-36, 38,-36, 42,-22, 36,-10, -36,-10, -42,-22], BRASS)
	face([-18,-36, 18,-36, 14,-10, -14,-10], GOLD)
	jewel(0, -23, 10., IVORY if rank >= 7 else FIRE)

func frost_nova() -> void:
	# Six-pointed winter crystal star with orbiting ice shards.
	place(Vector2.ZERO, 0.0, 1.0)
	var spokes := 6 if rank < 5 else 8
	var outer := 54.0 if rank >= 3 else 46.0
	for i in spokes:
		var ang := TAU * float(i) / float(spokes) - PI * 0.5
		var tip := Vector2.from_angle(ang) * outer
		var left := Vector2.from_angle(ang - 0.24) * 18.0
		var right := Vector2.from_angle(ang + 0.24) * 18.0
		face([0, 0, left.x, left.y, tip.x, tip.y, right.x, right.y], FROST if i % 2 == 0 else ICE)
		stroke([0, 0, tip.x, tip.y], IVORY, 2.2)
	draw_arc(Vector2.ZERO, 30.0, 0.0, TAU, 24, ICE, 2.6, true)
	jewel(0, 0, 13., IVORY)

func soul_scythe() -> void:
	# Curved amethyst-and-gold spectral reaper crescent.
	place(Vector2.ZERO, 0.0, 1.0)
	ribbon(Vector2(6, 4), 52., -2.45, .65, 22., AMETHYST)
	ribbon(Vector2(6, 4), 52., -2.35, .55, 8., LILAC)
	stroke([-34, 48, 22, -40], BRONZE, 6.5)
	stroke([-34, 48, 22, -40], GOLD, 2.6)
	if rank >= 3:
		ribbon(Vector2(-8, 12), 40., .55, 2.65, 13., AMETHYST)
	jewel(18, -34, 9.5, LILAC if rank >= 6 else GOLD)
