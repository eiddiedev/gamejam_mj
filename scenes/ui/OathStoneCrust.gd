extends Node3D
## A small section of the stele's face, including its original intaglio.
## XZ is the face of the stone. Its exposed surface normal points along +Y.

const SEEDS := [
	Vector2(-.43,-.22), Vector2(-.09,-.43), Vector2(.36,-.29),
	Vector2(-.22,-.015), Vector2(.055,.105),
	Vector2(-.35,.35), Vector2(.025,.53), Vector2(.40,.27)
]
const OUTLINE := [
	Vector2(-.495,-.515), Vector2(-.435,-.568), Vector2(.277,-.562),
	Vector2(.462,-.542), Vector2(.498,-.458), Vector2(.493,.463),
	Vector2(.455,.540), Vector2(.295,.566), Vector2(-.421,.566),
	Vector2(-.485,.523), Vector2(-.500,.407)
]
const EPS := .000001
const BOTTOM := -.076
const STONE_SURFACE := -.15
const IMPULSE := Vector2(-.17,.085)
const LANDING := [
	Vector2(-.35,-.65), Vector2(-.12,-.79), Vector2(.31,-.72), Vector2(-.43,-.46),
	Vector2(.29,.64), Vector2(-.38,.70), Vector2(.10,.82), Vector2(.43,.48)
]
const TURNOVER := [2.78,1.75,2.92,-1.92,2.59,-2.61,1.38,2.35]

class Chip:
	var polygon: PackedVector2Array
	var regions: Array[PackedVector2Array] = []
	var bounds: Rect2
	var pivot: Vector2
	var outward: Vector2
	var solid := SurfaceTool.new()
	var lettering := SurfaceTool.new()
	var has_letter := false
	var body := MeshInstance3D.new()
	var shadow := MeshInstance3D.new()

var chips: Array[Chip] = []
var face_y := .10
var seam_bed: MeshInstance3D
var spalls: Array[MeshInstance3D] = []
var settled := false

func build(old_mesh: Mesh, surface_material: Material, inscription_material: Material) -> void:
	for chip in chips:
		chip.body.free()
		chip.shadow.free()
	chips.clear()
	settled = false
	for splinter in spalls:
		splinter.free()
	spalls.clear()
	if not seam_bed:
		seam_bed = MeshInstance3D.new()
		add_child(seam_bed)
	# Even the bottom of the V-gouge is just above the highest point of the buried rune.
	face_y = maxf(.060, .028 - old_mesh.get_aabb().position.y)
	for site: Vector2 in SEEDS:
		var chip := Chip.new()
		chip.polygon = PackedVector2Array(OUTLINE)
		for neighbour: Vector2 in SEEDS:
			if neighbour != site:
				var inward := site - neighbour
				chip.polygon = half_plane(chip.polygon, inward, inward.dot((site + neighbour) * .5))
		chip.bounds = bounds_of(chip.polygon)
		for corner in chip.polygon:
			chip.pivot += corner
		chip.pivot /= chip.polygon.size()
		chip.outward = (chip.pivot - IMPULSE).normalized()
		chip.solid.begin(Mesh.PRIMITIVE_TRIANGLES)
		chip.lettering.begin(Mesh.PRIMITIVE_TRIANGLES)
		chips.append(chip)
	jagged_seams()
	var borders := cut_inscription(old_mesh)
	fill_between_strokes(borders)
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.vertex_color_use_as_albedo = true
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	for chip in chips:
		add_sides_and_back(chip)
		var mesh := chip.solid.commit()
		if chip.has_letter:
			chip.lettering.commit(mesh)
		chip.solid = null
		chip.lettering = null
		chip.body.mesh = mesh
		chip.body.set_surface_override_material(0,surface_material)
		if chip.has_letter:
			chip.body.set_surface_override_material(1,inscription_material)
		chip.body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(chip.body)
		add_contact_shadow(chip,shade)
	# The die sits below the last paper-thin bed. It must not shine through
	# the opening hairlines before the strike physically splits this layer.
	var bed := SurfaceTool.new()
	bed.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1,OUTLINE.size()-1):
		for p: Vector2 in [OUTLINE[0], OUTLINE[i], OUTLINE[i+1]]:
			bed.set_normal(Vector3.DOWN)
			bed.add_vertex(Vector3(p.x,.015,p.y))
	seam_bed.mesh = bed.commit()
	seam_bed.material_override = surface_material
	seam_bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_spalls(surface_material)
	pose(0.,0.)

# Sutherland-Hodgman clipping. Intersect in the plane of the face so the old
# cut, the unlettered face, and the back all end at precisely the same crack.
func half_plane(poly: PackedVector2Array, normal: Vector2, cutoff: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	if poly.is_empty():
		return result
	var inside := 0
	for p in poly:
		if normal.dot(p) >= cutoff:
			inside += 1
	if inside == poly.size():
		return poly
	if not inside:
		return result
	var a := poly[-1]
	var da := normal.dot(a)-cutoff
	for b in poly:
		var db := normal.dot(b)-cutoff
		if (da < 0.) != (db < 0.):
			result.append(a.lerp(b,da/(da-db)))
		if db >= 0.:
			result.append(b)
		a = b
		da = db
	return result

func jagged_seams() -> void:
	var uses := {}
	for chip in chips:
		for i in chip.polygon.size():
			var a := chip.polygon[i]
			var b := chip.polygon[(i+1)%chip.polygon.size()]
			var key := seam_key(a,b)
			uses[key] = uses.get(key,0) + 1
	for chip in chips:
		var outline := PackedVector2Array()
		for i in chip.polygon.size():
			var a := chip.polygon[i]
			var b := chip.polygon[(i+1)%chip.polygon.size()]
			outline.append(a)
			var key := seam_key(a,b)
			if uses[key] == 2 and a.distance_to(b) > .14:
				# Both sides of a fracture interpolate the very same chipped ridge.
				var forward := Vector2i((a*10000.).round()) == Vector2i(key.x,key.y)
				var first := a if forward else b
				var last := b if forward else a
				var direction := last-first
				var normal := Vector2(-direction.y,direction.x).normalized()
				var nick := clampf(direction.length()*.11,.015,.039)
				var corner := first.lerp(last,.32) + normal*nick
				var shoulder := first.lerp(last,.63) - normal*nick*.52
				outline.append(corner if forward else shoulder)
				outline.append(shoulder if forward else corner)
		chip.polygon = outline
		chip.bounds = bounds_of(outline)
		chip.regions = Geometry2D.decompose_polygon_in_convex(outline)

func seam_key(a: Vector2, b: Vector2) -> Vector4i:
	var va := Vector2i((a*10000.).round())
	var vb := Vector2i((b*10000.).round())
	return Vector4i(va.x,va.y,vb.x,vb.y) if va < vb else Vector4i(vb.x,vb.y,va.x,va.y)

func clip_to_chip(poly: PackedVector2Array, chip: Chip) -> Array[PackedVector2Array]:
	var surfaces: Array[PackedVector2Array] = []
	for region in chip.regions:
		var result := poly
		var a := region[-1]
		for b in region:
			var side := b-a
			var inward := Vector2(-side.y,side.x)
			result = half_plane(result,inward,inward.dot(a))
			if result.size() < 3: break
			a = b
		if result.size() >= 3:
			surfaces.append(result)
	return surfaces

func bounds_of(points: PackedVector2Array) -> Rect2:
	var box := Rect2(points[0],Vector2.ZERO)
	for i in range(1,points.size()):
		box = box.expand(points[i])
	return box

func vertex(chip: Chip, tool: SurfaceTool, at: Vector2, height: float, normal: Vector3) -> void:
	tool.set_normal(normal)
	tool.add_vertex(Vector3(at.x-chip.pivot.x,height,at.y-chip.pivot.y))

# Welding only the planar positions removes the duplicate vertices in the GLB
# that give adjacent cut facets different normals. Unpaired edges trace every
# letter outline, including the inner bowls of letters like B and D.
func cut_inscription(old_mesh: Mesh) -> Dictionary:
	var borders := {}
	for surface in old_mesh.get_surface_count():
		var arrays := old_mesh.surface_get_arrays(surface)
		var coords: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count := indices.size() if not indices.is_empty() else coords.size()
		for i in range(0,count,3):
			var ia := indices[i] if not indices.is_empty() else i
			var ib := indices[i+1] if not indices.is_empty() else i+1
			var ic := indices[i+2] if not indices.is_empty() else i+2
			var a := coords[ia]
			var b := coords[ib]
			var c := coords[ic]
			var tri := PackedVector2Array([Vector2(a.x,a.z),Vector2(b.x,b.z),Vector2(c.x,c.z)])
			var ab := tri[1] - tri[0]
			var ac := tri[2] - tri[0]
			var area := ab.cross(ac)
			if absf(area) < 1e-12:
				continue
			var facet := (c-a).cross(b-a).normalized()
			for j in 3:
				var v := tri[j]
				var w := tri[(j+1)%3]
				var vi := Vector2i((v*100000.).round())
				var wi := Vector2i((w*100000.).round())
				var key := Vector4i(vi.x,vi.y,wi.x,wi.y) if vi < wi else Vector4i(wi.x,wi.y,vi.x,vi.y)
				if borders.has(key):
					borders.erase(key)
				else:
					borders[key] = Rect2(v,w-v)
			var box := bounds_of(tri)
			for chip in chips:
				if not chip.bounds.intersects(box,true):
					continue
				for segment in clip_to_chip(tri,chip):
					for k in range(1,segment.size()-1):
						var face := PackedVector2Array([segment[0],segment[k],segment[k+1]])
						if absf((face[1]-face[0]).cross(face[2]-face[0])) < 1e-12:
							continue
						chip.has_letter = true
						for at in face:
							var delta := at-tri[0]
							var wb := delta.cross(ac)/area
							var wc := ab.cross(delta)/area
							var wa := 1.-wb-wc
							var depth := a.y*wa + b.y*wb + c.y*wc
							var n := facet if normals.is_empty() else (normals[ia]*wa + normals[ib]*wb + normals[ic]*wc).normalized()
							vertex(chip,chip.lettering,at,face_y+depth,n)
	return borders

# Scan-convert the *complement* of the glyph into trapezoids. This leaves real
# holes for the recessed lettering and preserves a complete skin over the new
# letter underneath. A solid raised quad behind the old cut would fill its V.
func fill_between_strokes(borders: Dictionary) -> void:
	var rows := PackedFloat32Array([-.58,.58])
	var edges: Array[Rect2] = []
	for edge: Rect2 in borders.values():
		if absf(edge.size.y) > EPS:
			edges.append(edge)
			rows.append(edge.position.y)
			rows.append(edge.end.y)
	rows.sort()
	var z0 := rows[0]
	for z1 in rows:
		if z1-z0 <= EPS:
			continue
		var mid := (z0+z1)*.5
		var cuts: Array[Vector3] = [Vector3(-.51,-.51,-.51),Vector3(.51,.51,.51)]
		for edge in edges:
			if (edge.position.y <= mid) == (edge.end.y <= mid):
				continue
			var slope := edge.size.x / edge.size.y
			var x0 := edge.position.x + (z0-edge.position.y)*slope
			var x1 := edge.position.x + (z1-edge.position.y)*slope
			cuts.append(Vector3((x0+x1)*.5,x0,x1))
		cuts.sort()
		for i in range(0,cuts.size()-1,2):
			var left := cuts[i]
			var right := cuts[i+1]
			var fill := PackedVector2Array([Vector2(left.y,z0),Vector2(right.y,z0),Vector2(right.z,z1),Vector2(left.z,z1)])
			var box := bounds_of(fill)
			for chip in chips:
				if chip.bounds.intersects(box,true):
					for span in clip_to_chip(fill,chip):
						flat_face(chip,span,face_y,false)
		z0 = z1

func flat_face(chip: Chip, loop: PackedVector2Array, height: float, underside: bool) -> void:
	for i in range(1,loop.size()-1):
		var a := loop[0]
		var b := loop[i]
		var c := loop[i+1]
		if absf((b-a).cross(c-a)) < 1e-11:
			continue
		var n := Vector3.DOWN if underside else Vector3.UP
		vertex(chip,chip.solid,a,height,n)
		vertex(chip,chip.solid,c if underside else b,height,n)
		vertex(chip,chip.solid,b if underside else c,height,n)

func add_sides_and_back(chip: Chip) -> void:
	for region in chip.regions:
		var back := PackedVector2Array()
		for p in region: back.append(p.lerp(chip.pivot,.13))
		flat_face(chip,back,BOTTOM,true)
	for j in chip.polygon.size():
		var a := chip.polygon[j]
		var b := chip.polygon[(j+1)%chip.polygon.size()]
		# Two sloping fracture facets expose the thickness of the rock in flight.
		var a0 := Vector3(a.x-chip.pivot.x,face_y,a.y-chip.pivot.y)
		var b0 := Vector3(b.x-chip.pivot.x,face_y,b.y-chip.pivot.y)
		var a1 := Vector3(a0.x*.972,face_y-.035+sin(a.x*53.+a.y*22.)*.015,a0.z*.972)
		var b1 := Vector3(b0.x*.972,face_y-.035+sin(b.x*53.+b.y*22.)*.015,b0.z*.972)
		var a2 := Vector3(a0.x*.87,BOTTOM,a0.z*.87)
		var b2 := Vector3(b0.x*.87,BOTTOM,b0.z*.87)
		facet(chip.solid,b0,a0,a1)
		facet(chip.solid,a1,b1,b0)
		facet(chip.solid,b1,a1,a2)
		facet(chip.solid,a2,b2,b1)

func facet(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for pt: Vector3 in [a,b,c]:
		tool.set_normal(normal)
		tool.add_vertex(pt)

func add_spalls(surface: Material) -> void:
	for i in 6:
		# Long asymmetric splinters from the arrises, including a flat cleavage face.
		var geom := SurfaceTool.new()
		geom.begin(Mesh.PRIMITIVE_TRIANGLES)
		var width := .026 + .005*(i%3)
		var tip := Vector3(-width*.65,.015,-.055-i*.003)
		var left := Vector3(-width,.01,.024)
		var right := Vector3(width*.94,-.008,.043)
		var ridge := Vector3(width*.35,.035,-.005)
		var base := Vector3(-width*.20,-.026,.018)
		facet(geom,tip,left,ridge)
		facet(geom,left,right,ridge)
		facet(geom,right,tip,ridge)
		facet(geom,tip,base,left)
		facet(geom,left,base,right)
		facet(geom,right,base,tip)
		var spall := MeshInstance3D.new()
		spall.mesh = geom.commit()
		spall.material_override = surface
		spall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(spall)
		spalls.append(spall)

# The mural supplies baked lighting, so project each flake's own outline onto
# the receiving face. Its narrow contact edge opens up as the stone lifts.
func add_contact_shadow(chip: Chip, material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in chip.polygon.size():
		var a := chip.polygon[i]-chip.pivot
		var b := chip.polygon[(i+1)%chip.polygon.size()]-chip.pivot
		shadow_vertex(tool,Vector2.ZERO,.42)
		shadow_vertex(tool,a*.75,.34)
		shadow_vertex(tool,b*.75,.34)
		shadow_vertex(tool,a*.75,.34)
		shadow_vertex(tool,a*1.1,0.)
		shadow_vertex(tool,b*1.1,0.)
		shadow_vertex(tool,b*1.1,0.)
		shadow_vertex(tool,b*.75,.34)
		shadow_vertex(tool,a*.75,.34)
	chip.shadow.mesh = tool.commit()
	chip.shadow.material_override = material
	chip.shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chip.shadow)

func shadow_vertex(tool: SurfaceTool, p: Vector2, opacity: float) -> void:
	tool.set_color(Color(.029,.020,.013,opacity))
	tool.add_vertex(Vector3(p.x,0.,p.y))

func pose(charge: float, break_progress: float, t := 0.) -> void:
	var p := clampf(break_progress,0.,1.)
	if settled and p == 1.: return
	settled = p == 1.
	if seam_bed:
		seam_bed.visible = p == 0.
	var pressure := smoothstep(.08,1.,charge)
	var tremble := Vector3(sin(53.*t)+.32*sin(91.*t),.29*sin(67.*t),.69*cos(61.*t))
	var bind := (1.-smoothstep(0.,.07,p))*pressure*pressure
	for i in chips.size():
		var chip := chips[i]
		var split := .008 + chip.pivot.distance_to(IMPULSE)*.058
		var age := maxf(p-split,0.)
		var airborne := .43 + .045*(i%4)
		var fly := clampf(age/airborne,0.,1.)
		var bounce := clampf((age-airborne)/.18,0.,1.)
		var skid := clampf((age-airborne-.18)/.12,0.,1.)
		var burst := 1.-pow(1.-fly,2.4)
		var radial := chip.outward
		var side := signf(chip.pivot.y - .03)
		# The broad faces open like the leaves of a split slab. Their landing
		# spots straddle the word so no surviving fragment covers the new rune.
		var landing: Vector2 = LANDING[i]
		var at := chip.pivot.lerp(landing,burst)
		at += Vector2(radial.x*.035,side*.075) * (1.-pow(1.-bounce,1.7))
		at.y += side*.03*skid
		var phase := i*1.73
		var stress := Vector2(sin(64.*t+phase),cos(59.*t-phase))
		at += (radial*.006 + stress*.004)*bind
		var local_shake := tremble*.018*bind
		var axis := Vector3(-side*.91,0.,radial.x*.62).normalized()
		var angle := float(TURNOVER[i])*burst + sin(PI*fly)*.28
		angle += .30*sin(PI*bounce)*(1. if i%2 == 0 else -1.) + .037*sin(PI*skid)
		angle += .026*(sin(57.*t+phase)+.36)*bind
		var twist := sin(phase+.3)*.51*burst
		var basis := Basis(Vector3.UP,twist) * Basis(axis,angle)
		var mesh_bounds := Transform3D(basis,Vector3.ZERO)*chip.body.get_aabb()
		var anchor := Vector3(at.x,0.,at.y) + local_shake
		anchor.x = clampf(anchor.x,-.512-mesh_bounds.position.x,.512-mesh_bounds.end.x)
		# At touchdown the actual sloping rim touches the stone. The second arc
		# is much smaller and the sliding distance damps out independently.
		var contact := contact_extent(chip,basis)
		var landing_y := STONE_SURFACE - contact.x
		var launch_height := .42+.073*(i%4)
		anchor.y += lerpf(0.,landing_y,fly) + 4.*launch_height*fly*(1.-fly)
		anchor.y += (.046+.025*(i%3))*4.*bounce*(1.-bounce)
		anchor.y += .012*4.*skid*(1.-skid)
		# In this orthographic view, height projects slightly up the tablet. Keep
		# the lower flakes from swinging back across the letter when they bounce.
		var centre_z := anchor.z - .228*anchor.y
		var clear := maxf(0., .535-centre_z-contact.y) if side > 0 else minf(0., -.535-centre_z-contact.z)
		anchor.z += clear*smoothstep(.17,.37,p)
		chip.body.transform = Transform3D(basis,anchor)
		# Two scoured pieces settle face-down on the border as tangible debris.
		var fades := i not in [1,6]
		chip.body.transparency = smoothstep(.80+.015*(i%3),1.,p) if fades else 0.
		chip.body.visible = not fades or p < 1.
		var clearance := maxf(0.,anchor.y-landing_y)
		var penumbra := Vector3(1.+.27*clearance,1.,.51+absf(basis.y.y)*.49+.26*clearance)
		var shade_basis := Basis(Vector3.UP,twist).scaled_local(penumbra)
		var shade_at := Vector3(anchor.x-clearance*.15,STONE_SURFACE+.003,anchor.z+clearance*.23)
		chip.shadow.transform = Transform3D(shade_basis,shade_at)
		chip.shadow.visible = age>0. and chip.body.visible
		chip.shadow.transparency = maxf(chip.body.transparency,minf(.68,clearance*.95))
	for i in spalls.size():
		pose_spall(i,p)

func contact_extent(chip: Chip, rotation_basis: Basis) -> Vector3:
	var limits := Vector3(INF,INF,-INF)
	for p in chip.polygon:
		var rel := p - chip.pivot
		for point: Vector3 in [Vector3(rel.x,face_y,rel.y),Vector3(rel.x*.87,BOTTOM,rel.y*.87)]:
			var q := rotation_basis*point
			var projected_z := q.z - .228*q.y
			limits.x = minf(limits.x,q.y)
			limits.y = minf(limits.y,projected_z)
			limits.z = maxf(limits.z,projected_z)
	return limits

func pose_spall(i: int, p: float) -> void:
	var spall := spalls[i]
	var delay := .028+.013*(i%3)
	var local := maxf(0.,p-delay)
	var permanent := i in [0,4]
	spall.visible = local > 0. and (permanent or p < 1.)
	if not spall.visible: return
	var origin := chips[(i+2)%chips.size()].pivot*.72
	var side := -1. if i%2 == 0 else 1.
	var launch := .44+.025*(i%4)
	var fly := minf(1.,local/launch)
	var rebound := clampf((local-launch)/.24,0.,1.)
	var skid := clampf((local-launch-.24)/.16,0.,1.)
	var target := Vector2(-.43 + .165*i,side*(.75+.047*(i%3)))
	var offset := origin.lerp(target,1.-pow(1.-fly,2.))
	offset.y += side*(.088*rebound+.025*skid)
	var angle := .61*i+(3.8+.30*i)*(fly+.14*rebound)
	var basis := Basis(Vector3(.70+.04*i,.29,.45).normalized(),angle)
	var box := Transform3D(basis,Vector3.ZERO)*spall.get_aabb()
	var y := lerpf(face_y,STONE_SURFACE-box.position.y,fly)
	y += (.59+.054*(i%3))*4.*fly*(1.-fly) + .105*4.*rebound*(1.-rebound)
	spall.transform = Transform3D(basis,Vector3(offset.x,y,offset.y))
	spall.transparency = 0. if permanent else smoothstep(.79,.98,p)
