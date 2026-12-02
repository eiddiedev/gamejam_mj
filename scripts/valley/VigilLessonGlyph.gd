extends Node2D
## Engraved equipment signs. Drawn once by the canvas at the card or inventory scale.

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
var technique := ""
var rank := 1
var small := false

func _draw() -> void:
	place()
	match equipment:
		"blade": sword()
		"ring": ring()
		"lamp": lantern()
		"spark": flint()
		"step": boot()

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
	var heavy := technique == "blade_heavy"
	if not small:
		if technique == "blade" and rank == 2:
			ribbon(Vector2(-4, 3), 59., -.45, 2.67, 5., GOLD)
		if technique == "blade_quick":
			face([-43,17,-43,7,-14,-44,-16,-29],SHADE)
			face([-55,12,-51,-1,-34,-24,-39,-9],BRASS)
		elif technique == "blade" and rank >= 3:
			stroke([-55,18,-20,-27], SHADE, 3.)
			stroke([-45,26,-32,8], GOLD, 2.)
	var width := 15. if heavy else 10.
	place(Vector2(-2, 0), .63)
	# Tapered leaf blade, bright cutting edge and a deep central fuller.
	face([0,-81,width,-54,width-1,12,5,21,-4,21,-width,12,-width,-46], STEEL)
	face([0,-78,2,-45,1,13,-4,20,-width,11,-width,-46], SHADE)
	face([0,-76,width-1,-54,width-1,11,6,16,6,-44], IVORY)
	if not small:
		stroke([0,-55,-2,7], INK, 1.8)
		jewel(0,8,2.4,GOLD)
		if technique == "blade_temper":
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

func ring() -> void:
	var double_loop := not small and technique == "ring" and rank >= 3
	var spins := technique == "ring_spin"
	var hooks := technique == "ring_catch"
	if double_loop:
		place(Vector2(24,16), -.12, .76)
		bronze_ring(false, false)
		place(Vector2(-17,-9), .46, .83)
	elif not small and spins:
		for i in 3:
			var a := i*TAU/3.
			ribbon(Vector2.ZERO,73.,a+.12,a+1.64,5.,GOLD)
			ribbon(Vector2.ZERO,67.,a+.60,a+1.46,2.,BRASS)
	elif not small and technique == "ring" and rank == 2:
		for i in 4:
			var radial := Vector2.from_angle(PI*.25+i*PI*.5)
			var tip := radial*74.
			var cross := radial.orthogonal()*3.
			draw_line(radial*61.,tip,GOLD,1.8,true)
			draw_polyline(PackedVector2Array([radial*68.+cross,tip,radial*68.-cross]),GOLD,1.8,true)
	bronze_ring(hooks, not small)

func bronze_ring(hooks: bool, detail: bool) -> void:
	# Three overlapping blade leaves; each has its own sharp break and open bore.
	for i in 3:
		var a := i * TAU / 3. - PI * .53
		ribbon(Vector2.ZERO,61.,a,a+2.42,20.,GOLD)
		ribbon(Vector2.ZERO,55.,a+.03,a+1.94,15.,BRASS)
		ribbon(Vector2.ZERO,49.,a+.05,a+1.34,9.,BRONZE)
		if detail:
			ribbon(Vector2.ZERO,59.,a+.08,a+1.65,2.1,IVORY)
			var radial := Vector2.from_angle(a+.26)
			draw_circle(radial*51.,2.65,INK,true,-1.,true)
			draw_circle(radial*51.,1.05,IVORY,true,-1.,true)
			if technique == "ring_temper":
				for tick in 3:
					var edge := Vector2.from_angle(a+.44+tick*.13)
					draw_line(edge*50.,edge.rotated(.035)*55.,IVORY,1.8,true)
		if hooks:
			var radial := Vector2.from_angle(a+.18)
			var claw := PackedVector2Array([radial*42.,radial.rotated(.27)*45.,radial.rotated(.50)*26.,radial.rotated(.11)*34.])
			draw_colored_polygon(claw,STEEL)

func lantern() -> void:
	var winter := technique == "lamp_frost"
	var burning := technique == "lamp_brand"
	var wick := ICE if winter else IVORY
	var pane := FROST if winter else (FIRE if burning else GOLD)
	var iron := STEEL if winter else BRASS
	var rim := ICE if winter else GOLD
	# Wrought handle, peaked cowl and a broad transparent pane framed by uprights.
	draw_arc(Vector2(0,-50),14.,PI-.1,TAU+.1,32,iron,4.0 if small else 3.2,true)
	face([-13,-49,12,-49,15,-42,6,-41,-8,-41],rim)
	face([-35,-29,-14,-42,0,-45,15,-41,34,-29,24,-24,-26,-24],iron)
	face([-32,-28,-1,-43,-9,-28],rim)
	face([1,-42,25,-30,10,-29],SHADE if winter else BRONZE)
	face([-35,-25,35,-25,30,-19,-30,-19],rim)
	face([-26,-15,-19,-15,-17,30,-9,42,-17,42,-25,31],iron)
	face([18,-15,26,-15,24,31,16,42,9,42,17,29],rim)
	if winter:
		# A cut-glass ice prism replaces the flame and splits into hanging points.
		face([0,-19,12,-2,9,17,0,33,-11,17,-13,1],FROST)
		face([0,-16,1,5,0,27,-5,10,-5,-2],ICE)
		face([1,5,12,-2,9,16,1,27],SHADE)
		stroke([-17,9,-7,11,0,18,8,10,16,8],ICE,2.)
	elif burning:
		# Offset tongues leave an open notch to the left of the tall flame.
		face([-11,27,-14,16,-11,5,-7,-3,-5,5,1,-1,6,-22,13,-9,10,0,15,12,13,24,6,32,-4,34],FIRE)
		face([-6,23,-4,15,2,9,5,0,8,11,7,18,9,23,3,29,-2,29],IVORY)
	else:
		jewel(0,9,21.,pane)
		jewel(0,11,10.,wick)
	face([-24,38,-13,42,15,42,25,37,20,47,10,50,-10,50,-20,47],rim)
	face([-15,52,15,52,9,58,0,61,-9,58],iron)
	if winter:
		face([-9,58,-4,59,-8,69],FROST)
		face([0,60,5,58,2,74],ICE)
	elif burning:
		jewel(0,63,5.,IVORY)
		jewel(33,-37,3.8,FIRE)
		jewel(40,-46,2.6,IVORY)
	if small:
		return
	if technique == "lamp" and rank >= 2:
		for side in [-1,1]:
			face([side*31,-10,side*46,-19,side*41,19,side*30,23],BRONZE)
			stroke([side*32,-9,side*43,-15,side*39,16],GOLD)
			if rank >= 3:
				stroke([side*48,-1,side*61,-7],IVORY,2.)
				stroke([side*48,10,side*59,12],BRASS,2.)
	if technique == "lamp_temper":
		for x in [-10,0,10]:
			jewel(x,-33+absf(x)*.25,2.8,IVORY)
	stroke([-30,-22,29,-22], INK, 1.3)
	stroke([-14,45,13,45], INK, 1.6)

func flint() -> void:
	var chained := technique == "spark_chain" or (technique == "spark" and rank > 2)
	var burst := technique == "spark_burst"
	# A chipped flint and curved fire steel throw sparks into the open corner.
	face([-57,16,-36,-13,-10,-20,6,-5,-3,15,-26,45,-49,46],STEEL)
	face([-54,16,-36,-10,-13,-17,-23,4],IVORY)
	face([-54,19,-23,7,-26,24,-45,42],SHADE)
	face([-23,7,0,-4,-7,15,-25,38,-22,21],BRASS)
	ribbon(Vector2(-3,19),38.,-.39,2.02,11.,GOLD)
	ribbon(Vector2(-3,19),34.,-.30,1.98,5.,BRONZE)
	var origin := Vector2(17,-22)
	if chained:
		stroke([13,-13,26,-23,31,-38,42,-34,53,-50],BRASS,2.8)
		star(origin,13.,IVORY)
		star(Vector2(35,-37),9.,GOLD)
		star(Vector2(54,-50),6.,FIRE)
	elif burst:
		for i in 8:
			var ray := Vector2.from_angle(i*TAU/8.+.15)
			draw_line(origin+ray*21.,origin+ray*36.,GOLD,3.,true)
		star(origin,24.,FIRE)
		star(origin,11.,IVORY)
	else:
		star(origin,22.,IVORY)
		if not small:
			star(Vector2(41,-46),7.,FIRE)
			stroke([31,-20,49,-29],BRASS,2.)
			if technique == "spark" and rank == 2:
				stroke([36,-47,53,-61],GOLD,2.)
				star(Vector2(56,-64),4.,IVORY)
	if technique == "spark_temper":
		stroke([-50,19,-37,17,-35,7,-27,4],GOLD,2.6)
		stroke([-44,31,-33,24,-31,17,-22,14],IVORY,1.8)

func star(at: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var ray := Vector2.from_angle(i * PI / 4. - PI * .5)
		var length := radius if i % 2 == 0 else radius * .26
		pts.append(at+ray*length*Vector2(.75,1.))
	draw_colored_polygon(pts,color)

func boot() -> void:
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
	if technique == "step_edge":
		face([38,28,52,29,69,20,59,39,47,44,37,43],STEEL)
		face([47,38,64,26,57,38,47,43],SHADE)
	elif technique == "step" and rank > 2:
		for x in [-29,8,33]:
			face([x,40,x+8,42,x+2,54],STEEL)
	elif technique == "step_oil":
		face([-43,13,-49,21,-51,28,-47,34,-41,34,-37,29,-37,25],FROST)
		jewel(-44,28,3.,ICE)
	elif technique == "step_temper":
		for i in 3:
			jewel(-11+i*5,-17+i*2,2.8,IVORY)
	elif not small:
		stroke([-53,-19,-33,-17],GOLD,2.5)
		stroke([-63,-6,-37,-6],BRASS,2.)
		if technique == "step" and rank == 2:
			stroke([-66,6,-42,5],STEEL,2.)
