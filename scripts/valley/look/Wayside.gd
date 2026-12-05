extends RefCounted
## Discontinuous drifts on the outer shoulders of the surveyed paths. Following a
## verge through a fork exposes a second strip leading down each outgoing arm.
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const OAT := 12
const HEATHER := 13
const COTTON := 14
const ROOT_SPACING := .41
const TALL_GRASS_SPACING := .34
var rng := RandomNumberGenerator.new()
var occupation := {}
var camp_axes := PackedVector2Array()
var junctions := PackedVector2Array()
var tall_grass := false


func populate(groups: Dictionary, cell_m: float, long_verges := false) -> void:
	tall_grass = long_verges
	rng.seed = 268413 if tall_grass else 141976
	var paths: Array[Curve2D] = []
	var lines: Array[PackedVector2Array] = Layout.routes().duplicate()
	lines.append(Layout.keep_approach())
	for line in lines:
		var path := Curve2D.new()
		path.bake_interval = .45
		for pixel in line:
			path.add_point(Layout.pixels_to_world(pixel))
		paths.append(path)
	for pixel in Layout.camps():
		camp_axes.append(Layout.pixels_to_world(pixel))
	camp_axes.append(Layout.pixels_to_world(Vector2(1191,598)))
	junctions = _find_junctions(paths)
	for i in paths.size():
		_follow(groups,cell_m,paths[i],i)


func _find_junctions(paths: Array[Curve2D]) -> PackedVector2Array:
	var forks := PackedVector2Array()
	for path in paths:
		for end in [path.get_point_position(0),path.get_point_position(path.point_count-1)]:
			if _near(forks,end,3.0):
				continue
			var arms := PackedVector2Array()
			for candidate in paths:
				var station := candidate.get_closest_offset(end)
				var center := candidate.sample_baked(station)
				if center.distance_squared_to(end)>2.45*2.45:
					continue
				for side: int in [-1,1]:
					var ahead := clampf(station+side*6.,0.,candidate.get_baked_length())
					if absf(ahead-station)<3.0:
						continue
					var opening := candidate.sample_baked(ahead)
					# The northern viaduct crosses a lower trail at another elevation.
					# Its raised deck has no surveyed earth, unlike a genuine fork.
					if Roads.verge_distance(opening)>-.15:
						continue
					var axis := (opening-center).normalized()
					var different := true
					for direction in arms:
						if direction.dot(axis)>.94:
							different=false
							break
					if different:
						arms.append(axis)
			if arms.size()>=3:
				forks.append(end)
	return forks


func _near(points: PackedVector2Array, p: Vector2, radius: float) -> bool:
	for at in points:
		if at.distance_squared_to(p)<radius*radius:
			return true
	return false


func _follow(groups: Dictionary, cell_m: float, path: Curve2D, route: int) -> void:
	var length_m := path.get_baked_length()
	# The valley march and the inhabited postern carry the longest paired sweeps.
	var main := route in [0,1,2,3,11]
	for bank: int in [-1,1]:
		var distance_m := rng.randf_range(.55,2.7)
		while distance_m<length_m-.55:
			var at := path.sample_baked(distance_m)
			var behind := path.sample_baked(maxf(0,distance_m-3.2))
			var ahead := path.sample_baked(minf(length_m,distance_m+3.2))
			var tangent := behind.direction_to(ahead)
			var side := Vector2(-tangent.y,tangent.x)*bank
			var curvature := behind.direction_to(at).cross(at.direction_to(ahead))
			var outside := curvature*bank < -.10
			var fork := _near(junctions,at,12.5)
			var step_m := rng.randf_range(2.10,3.9) if main else rng.randf_range(3.0,5.1)
			if outside or fork:
				step_m *= .62
			var count := rng.randi_range(6,9) if main else rng.randi_range(4,7)
			if outside or fork:
				count += 3
			if tall_grass:
				step_m *= .70
				count += 2
			if Roads.verge_distance(at)<-.30 and not _near(camp_axes,at,2.75):
				var edge := _shoulder(at,side)
				if edge.is_finite():
					_drift(groups,cell_m,edge,tangent,side,count,main,fork,outside)
			distance_m += step_m


func _shoulder(at: Vector2, side: Vector2) -> Vector2:
	# Ray-march the signed survey; at merging treads the shared negative area
	# naturally moves the inside beds out of the junction mouth.
	var reach := .0
	while reach<=7.0:
		var p := at+side*reach
		var clearance := Roads.verge_distance(p)
		if clearance>.45:
			return p
		reach += clampf(.50-clearance,.18,1.55)
	return Vector2(INF,INF)


func _drift(groups: Dictionary, cell_m: float, edge: Vector2, along: Vector2, side: Vector2,
		count: int, main: bool, fork: bool, outside: bool) -> void:
	var masks := Relief.surface_weights_at(edge)
	var sand := masks.r>.55
	var frost := masks.b>.48
	var damp := Relief.height_at(edge)-Relief.water_height_at(edge)<1.25
	var seedhead := COTTON if frost or (damp and not sand) else (OAT if main or sand else HEATHER)
	var spread := rng.randf_range(1.57,2.38) if outside or fork else rng.randf_range(1.05,1.82)
	for j in count:
		var t := (float(j)+rng.randf_range(.13,.87))/count
		var belly := sin(t*PI)
		var root := edge+along*((t-.5)*spread*2.)
		root += side*(.08+belly*rng.randf_range(.16,.87)+rng.randf_range(-.12,.19))
		if tall_grass:
			var height_scale := rng.randf_range(4.7, 7.2) * (.77 if sand or frost else 1.)
			_plant(groups, cell_m, root - side * .23, along, 9 + j % 3, height_scale)
			continue
		var kind: int
		var scale_m: float
		if j==count/2 or ((outside or fork) and j==count/2+2):
			kind=seedhead
			scale_m=rng.randf_range(.78,1.13)
		elif not sand and not frost and belly>.37 and rng.randf()<(.30 if damp else .22):
			kind=6+rng.randi_range(0,1)
			scale_m=rng.randf_range(.88,1.48)
		else:
			kind=9+rng.randi_range(0,1)
			scale_m=rng.randf_range(1.90,3.75)*(.83 if sand or frost else 1.)
		# A fork is readable at walking height; flowering culms sit behind the
		# short unobstructed margin and never protrude from the bank into a leg.
		if kind>=OAT:
			root += side*(.36 if fork else .19)
		_plant(groups,cell_m,root,along,kind,scale_m)


func _plant(groups: Dictionary, cell_m: float, at: Vector2, along: Vector2, kind: int, size_m: float) -> void:
	var cell := Vector2i((at/cell_m).floor())
	if kind<OAT:
		# Reuse the opaque herb batch already present in this cell. Wind-bent
		# silhouettes and tonal patches vary per stand inside the same draw.
		var family := 6 if kind<9 else 9
		for variant in 3:
			if groups.has(Vector3i(cell.x,cell.y,family+variant)):
				kind=family+variant
				break
	var radius := size_m*(.56 if kind<9 else (.34 if kind>=OAT else .18))
	if tall_grass:
		radius = .08
	var clearance := Roads.verge_distance(at)
	if clearance<radius+.095 or clearance>2.95 or _near(camp_axes,at,2.75):
		return
	var height := Relief.height_at(at)
	var normal := Relief.normal_at(at)
	if height<Relief.water_height_at(at)+.07 or normal.y<.49:
		return
	# On hewn banks only small tufts and heath hold the face. Their root
	# crowns follow the slope while the taller heads still bend towards the sky.
	var crag := normal.y<.68
	if crag and (kind<9 or kind in [OAT,COTTON]):
		return
	var spacing := TALL_GRASS_SPACING if tall_grass else ROOT_SPACING
	var patch := Vector2i((at/spacing).floor())
	if occupation.has(patch):
		return
	for x in range(-1,2):
		for y in range(-1,2):
			var neighbour := patch+Vector2i(x,y)
			if occupation.has(neighbour) and at.distance_squared_to(occupation[neighbour])<spacing*spacing:
				return
	occupation[patch]=at
	var bank_axis := atan2(along.x,along.y)+rng.randf_range(-1.06,1.06)
	var tilt := Basis(Quaternion(Vector3.UP,Vector3.UP.lerp(normal,.52 if crag else .21).normalized()))
	var upright := size_m*rng.randf_range(.78,1.0) if crag else size_m*rng.randf_range(.84,1.10)
	var width := size_m * .48 if tall_grass else size_m
	var basis := (tilt*Basis(Vector3.UP,bank_axis)).scaled_local(Vector3(width,upright,width))
	var key := Vector3i(cell.x,cell.y,kind)
	if not groups.has(key):
		groups[key]=[]
	groups[key].append(Transform3D(basis,Vector3(at.x,height-.02,at.y)))


static func seedheads() -> Dictionary:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	mat.roughness = .97
	mat.metallic_specular = .07
	var result := {}
	var names := ["WaysideOats","WaysideHeather","WaysideCotton"]
	for kind: int in [OAT,HEATHER,COTTON]:
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(mat)
		# Dried ears, bell heather and bog cotton form different silhouettes
		# against the same softly shaded pair of leaves at each stem's base.
		var head: Color = [Color("#b3a16a"),Color("#a08c9d"),Color("#c6c7b3")][kind-OAT]
		for i in (4 if kind==HEATHER else 3):
			var a := 2.39996*float(i)+.41*kind
			var out := Vector3(cos(a),0,sin(a))
			var lateral := Vector3(-out.z,0,out.x)
			var foot := out*(.046+.017*i) - Vector3.UP*.015
			var h := (.49+.14*sin(a*2.13))*(.67 if kind==HEATHER else 1.0)
			var neck := foot+out*(.09+.022*i)+Vector3.UP*h
			var stem := Color("#65764f")
			_tri(st,foot-lateral*.012,foot+lateral*.012,neck+lateral*.008,stem)
			_tri(st,foot-lateral*.012,neck+lateral*.008,neck-lateral*.008,stem)
			for flip: int in [-1,1]:
				var bend := foot+out*.11+lateral*.12*flip+Vector3.UP*.16
				_tri(st,foot,bend-out*.034,bend+out*.034,Color("#536f50"))
				_tri(st,bend-out*.034,foot+lateral*.26*flip+Vector3.UP*.17,bend+out*.034,Color("#8e9c6e"))
			if kind==HEATHER:
				for bell in 4:
					var side := 1. if bell%2==0 else -1.
					var p := neck+Vector3.UP*(.046*bell)-lateral*side*.037
					_head(st,p,head,.033,.055,out,3)
			elif kind==COTTON:
				_head(st,neck,head,.051,.084,out)
				_head(st,neck+lateral*.046-Vector3.UP*.020,head.darkened(.12),.039,.068,out)
			else:
				for bract in 5:
					var side := 1. if bract%2==0 else -1.
					var p := neck+Vector3.UP*bract*.031+out*bract*.006
					var end := p+out*.03+lateral*side*.069+Vector3.UP*.092
					var keel := p+out*.019+Vector3.UP*.052
					_tri(st,p,keel,end,head.darkened(.18))
					_tri(st,p,end,p+lateral*side*.022,head)
		st.index()
		var mesh := st.commit()
		mesh.resource_name=names[kind-OAT]
		result[kind]={"mesh":mesh,"material":mat,"mesh_name":mesh.resource_name,"foliage":true}
	return result


static func _head(st: SurfaceTool, base: Vector3, hue: Color, radius: float, h: float, lean: Vector3, sides := 5) -> void:
	var crown := base+Vector3.UP*h+lean*.010
	for i in sides:
		var a := TAU*i/sides
		var b := TAU*(i+1)/sides
		var v := base + Vector3(cos(a)*radius,h*.45,sin(a)*radius)
		var w := base + Vector3(cos(b)*radius,h*.45,sin(b)*radius)
		_tri(st,base,v,w,hue.darkened(.18))
		_tri(st,v,crown,w,hue.lightened(.035*i))


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tone: Color) -> void:
	var norm := (b-a).cross(c-a).normalized()
	norm.y=absf(norm.y)+.82
	for p in [a,b,c]:
		st.set_normal(norm.normalized())
		st.set_color(tone)
		st.add_vertex(p)
