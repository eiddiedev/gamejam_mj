extends RefCounted
## Field positions used for damage are also the source for every weapon mark.
const IRON := Color("#71818b")
const EDGE := Color("#d4e6e9")

static func draw(look) -> void:
	var field = look.field
	var gear = field.arsenal
	for hook in gear.hooks:
		var anchor: Vector3 = look.screen_floor(field.player,.96)
		var tip: Vector3 = look.screen_floor(hook.at,.68)
		var axis := (tip-anchor).normalized()
		var side := axis.cross(Vector3.UP)
		var links := clampi(ceili(anchor.distance_to(tip)/.45),1,8 if look.valley.power_saver else 13)
		for i in links:
			var u := float(i)/links
			var v := float(i+1)/links
			var sag := .05 if hook.attached else .21
			var a := anchor.lerp(tip,u)-Vector3.UP*(sag*sin(PI*u))
			var b := anchor.lerp(tip,v)-Vector3.UP*(sag*sin(PI*v))
			var bulge := side*.058 if i%2 == 0 else Vector3.UP*.073
			var mid := (a+b)*.5
			look.stroke(a,mid+bulge,.022,EDGE)
			look.stroke(mid+bulge,b,.022,IRON)
			look.stroke(a,mid-bulge,.024,IRON.darkened(.3))
			look.stroke(mid-bulge,b,.024,IRON)
		for hand: float in [-1.,1.]:
			var barb := tip-axis*.33+side*hand*.22
			look.effect_triangle(tip,barb,tip-axis*.19,EDGE)
			look.effect_triangle(tip-axis*.19,barb,barb+axis*.14,IRON)
	for bolt in gear.bolts:
		if bolt.delay > 0.: continue
		var tip: Vector3 = look.screen_floor(bolt.at,.84)
		var axis := Vector3(bolt.dir.x,0,bolt.dir.y)
		var side := axis.cross(Vector3.UP)
		var size := 2.3 if bolt.giant else 1.
		look.stroke(tip-axis*.74*size,tip,.044*size,Color("#a57950"))
		var shoulder := tip-axis*.20*size
		var width := side*.10*size
		look.effect_triangle(shoulder-width,tip,shoulder+Vector3.UP*.052*size,EDGE)
		look.effect_triangle(shoulder+Vector3.UP*.052*size,tip,shoulder+width,IRON)
		if bolt.giant:
			look.effect_triangle(shoulder-width*.66,shoulder+width*.66,tip-axis*1.35,Color("#b5d8ea",.48))
			# A pair of broken pressure spirals hugs the giant bolt's line of flight.
			var phase := float(bolt.left)*.027
			for j in 14:
				if j%7 == 0: continue
				var tail := float(j)/14.
				var angle := phase + tail * TAU * 1.65
				var radial := side*cos(angle)+Vector3.UP*sin(angle)
				var next_radial := side*cos(angle+.46)+Vector3.UP*sin(angle+.46)
				var radius := .12+.28*tail
				var p := tip-axis*(.21+tail*2.15)+radial*radius
				var q := p-axis*.15+(next_radial-radial)*radius
				look.effect_triangle(p,q,p+radial*.066,Color("#ace6fa",(1.-tail)*.87))
		for hand in [-1.,1.]:
			look.stroke(tip-axis*.57*size,tip+(-axis*.76+side*hand*.09)*size,.044*size,IRON)
	for flask in gear.flasks:
		if flask.age < 0.: continue
		var t := clampf(flask.age/.47,0.,1.)
		var height := lerpf(1.1,.16,t)+1.75*sin(t*PI)
		var at: Vector3 = look.screen_floor(flask.from.lerp(flask.to,t),height)
		var axis := Vector3(cos(t*7.),sin(t*7.),.3).normalized()
		look.stroke(at-axis*.14,at+axis*.10,.13,Color("#a97045"))
		look.stroke(at+axis*.08,at+axis*.21,.058,EDGE)
	for pool in gear.pools:
		var hot: bool = pool.wait <= 0.
		draw_ground_fire(field,look.marks.elements,pool,pool.radius,hot,false)
	for mark in gear.prints:
		draw_ground_fire(field,look.marks.elements,mark,9.0,true,true)
	for q in gear.quakes:
		var frac := clampf(float(q.age) / float(q.duration), 0.0, 1.0)
		var cur_r := float(q.radius) * frac
		var spikes := 10 if int(q.rank) >= 6 else 6
		var col := Color("#f2b65a", 1.0 - frac * 0.7)
		var tip_col := Color("#ffe6a3", 1.0 - frac * 0.65)
		for s_i in spikes:
			var ang := TAU * float(s_i) / float(spikes) + float(q.age) * 0.8
			var pt: Vector2 = q.at + Vector2.from_angle(ang) * cur_r
			var base: Vector3 = look.screen_floor(pt, 0.04)
			var h := (0.95 if int(q.rank) >= 6 else 0.62) * sin(frac * PI)
			var side := Vector3(-sin(ang), 0.0, cos(ang)) * 0.16
			look.effect_triangle(base - side, base + side, base + Vector3.UP * h, tip_col)
			look.stroke(base, base + Vector3.UP * h, 0.05, col)
	for fn in gear.frost_novas:
		var frac := clampf(float(fn.age) / float(fn.duration), 0.0, 1.0)
		var cur_r := float(fn.radius) * (0.20 + 0.80 * smoothstep(0.0, 0.85, frac))
		var fade := 1.0 - smoothstep(0.55, 1.0, frac)
		var ring_col := Color("#78e8ff", 0.92 * fade)
		var ice_col := Color("#dffaff", 0.95 * fade)
		var segs := 18
		for si in segs:
			var a0 := TAU * float(si) / float(segs) + float(fn.age) * 1.4
			var a1 := TAU * float(si + 1) / float(segs) + float(fn.age) * 1.4
			var p0: Vector3 = look.screen_floor(fn.at + Vector2.from_angle(a0) * cur_r, 0.24)
			var p1: Vector3 = look.screen_floor(fn.at + Vector2.from_angle(a1) * cur_r, 0.24)
			look.stroke(p0, p1, 0.14 * fade + 0.04, ring_col)
			if si % 2 == 0:
				var h := (0.85 if int(fn.rank) >= 4 else 0.62) * sin(frac * PI)
				var side := Vector3(-sin(a0), 0.0, cos(a0)) * 0.20
				look.effect_triangle(p0 - side, p0 + side, p0 + Vector3.UP * h, ice_col)
				look.stroke(p0, p0 + Vector3.UP * h, 0.06, ring_col)
	for fs in gear.frost_shards:
		var tip: Vector3 = look.screen_floor(fs.at, 0.95)
		var axis := Vector3(fs.dir.x, 0.0, fs.dir.y).normalized()
		var side := axis.cross(Vector3.UP)
		look.effect_triangle(tip + axis * 0.72, tip - axis * 0.42 + side * 0.24, tip - axis * 0.42 - side * 0.24, Color("#8cf2ff", 0.96))
		look.effect_triangle(tip + axis * 0.56, tip - axis * 0.26 + Vector3.UP * 0.22, tip - axis * 0.26 - Vector3.UP * 0.14, Color("#e8fbff", 0.95))
		look.stroke(tip - axis * 0.95, tip + axis * 0.72, 0.09, Color("#bdf7ff", 0.94))
	for rp in gear.reapers:
		var center: Vector3 = look.screen_floor(rp.at, 0.88)
		var spin := float(rp.age) * 14.0
		for seg in 5:
			var a0 := spin + float(seg) * 0.52
			var a1 := a0 + 0.52
			var p0 := center + Vector3(cos(a0), 0.0, sin(a0)) * 0.68
			var p1 := center + Vector3(cos(a1), 0.0, sin(a1)) * 0.68
			var p_in := center + Vector3(cos(a0 + 0.26), 0.0, sin(a0 + 0.26)) * 0.38
			look.effect_triangle(p0, p1, p_in, Color("#c084fc", 0.92))
			look.stroke(p0, p1, 0.055, Color("#ffe4a0", 0.95))

static func draw_ground_fire(field, elements, mark: Dictionary, radius: float, hot: bool, boot: bool) -> void:
	if not mark.has("scorch_mesh"):
		var origin: Vector2 = mark.at
		var ground: Vector3 = field.floor_at(origin)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(origin)
		var phase := rng.randf_range(0.,TAU)
		mark.fire_phase = phase
		mark.scorch_at = ground
		mark.scorch_mesh = scorch_mesh(field,origin,ground,radius,boot)
		var roots := PackedVector3Array()
		var tongues := PackedVector3Array()
		var slopes := PackedVector2Array()
		var count := 2 if boot else 14
		for i in count:
			# Spread fuel across the whole puddle and break up its edge and skyline.
			var angle := phase+i*2.39996+rng.randf_range(-.38,.38)
			var distance := sqrt((i+.35)/count)*radius*rng.randf_range(.70,.97)
			var xz := origin+Vector2.from_angle(angle)*distance
			roots.append(field.floor_at(xz,-.018))
			# The sheet can rotate to any camera yaw. Sample both ground tangents at its root.
			var dx: float = field.floor_at(xz+Vector2(5.,0.)).y-field.floor_at(xz-Vector2(5.,0.)).y
			var dz: float = field.floor_at(xz+Vector2(0.,5.)).y-field.floor_at(xz-Vector2(0.,5.)).y
			slopes.append(Vector2(dx,dz)*field.UNITS/10.)
			var width: float = rng.randf_range(.68,1.13)*radius/field.UNITS
			var height := rng.randf_range(.85,1.48)*(1.-.35*distance/radius)
			if boot:
				width *= 1.27
				height *= .42
			tongues.append(Vector3(width,height,rng.randf_range(0.,TAU)))
		mark.fire_roots = roots
		mark.fire_tongues = tongues
		mark.fire_slopes = slopes
	var fade := clampf(float(mark.left)*(2.6 if boot else 1.8),0.,1.)
	elements.scorch(mark.scorch_mesh,mark.scorch_at,mark.fire_phase,hot,fade)
	if not hot: return
	var roots: PackedVector3Array = mark.fire_roots
	var tongues: PackedVector3Array = mark.fire_tongues
	for i in roots.size():
		var shape := tongues[i]
		elements.flame(roots[i],shape.x,shape.y*(.72+.28*fade),shape.z,fade,Vector2.ZERO,mark.fire_slopes[i])

static func scorch_mesh(field, origin: Vector2, ground: Vector3, radius: float, boot: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 2 if boot else 5
	var spokes := 10 if boot else 22
	surface.set_uv(Vector2.ZERO)
	surface.add_vertex(Vector3.UP*.019)
	for row in range(1,rows+1):
		for i in spokes:
			var offset := Vector2.from_angle(TAU*i/spokes)*row/float(rows)
			surface.set_uv(offset)
			surface.add_vertex(field.floor_at(origin+offset*radius,.019)-ground)
			var outer := 1+(row-1)*spokes
			var next := (i+1)%spokes
			if row == 1:
				for index in [0,outer+next,outer+i]: surface.add_index(index)
			else:
				var inner := outer-spokes
				for index in [inner+i,outer+next,outer+i,inner+i,inner+next,outer+next]:
					surface.add_index(index)
	return surface.commit()
