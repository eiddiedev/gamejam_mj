extends RefCounted
## Opaque folded fronds and sedge tussocks. Their texture coordinates follow
## each blade lengthwise so the painted ribs stay on the leaf as it turns.
const WASH := preload("res://scripts/valley/look/field/herbarium.gdshader")


var positions := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var coords := PackedVector2Array()
var near_faces := PackedInt32Array()
var mid_faces := PackedInt32Array()
var far_faces := PackedInt32Array()


static func catalog() -> Dictionary:
	var entries := {}
	var material := ShaderMaterial.new()
	material.shader = WASH
	for family: int in [6,9]:
		for variant in 3:
			var rng := RandomNumberGenerator.new()
			rng.seed = 6083 + family*137 + variant*419
			var model := new()
			var sedge := family == 9
			var blade_count := (8+variant) if sedge else (6+variant)
			var head_wind := rng.randf_range(-PI,PI)
			for b in blade_count:
				var yaw := float(b)*2.39996 + rng.randf_range(-.21,.21)
				var outward := Vector3(cos(yaw),0,sin(yaw))
				var side := Vector3(-sin(yaw),0,cos(yaw))
				var arc := rng.randf_range(.68,1.22)
				var length_m := (.11+.022*variant)*arc if sedge else (.28+.052*variant)*arc
				var inner := b >= blade_count-2
				var fan := .96 if variant==1 else (.77 if variant==0 else 1.14)
				var reach := length_m*(.15 if inner else (.59 if sedge else .94))*fan
				var height := length_m*(1.10 if inner else (.96 if sedge else .58))
				var span := length_m*(rng.randf_range(.043,.090) if sedge else rng.randf_range(.095,.171))
				var size_h := (.94+.12*cos(yaw-head_wind))
				var root := outward*(.010 if sedge else .017)*rng.randf_range(.2,1.0)-Vector3.UP*.013
				var wind := Vector3(cos(head_wind),0,sin(head_wind))*length_m*rng.randf_range(.10,.28)
				var shades := Color(float(sedge),rng.randf_range(.06,.97),rng.randf())
				model._blade(root,outward,side,wind,reach,height*size_h,span,shades,sedge,not sedge and variant != 0)
			var mesh: ArrayMesh = model._mesh(material)
			var title := ("Sedge" if sedge else "Fern")+str(variant+1)
			mesh.resource_name = title
			entries[family+variant] = {"mesh":mesh,"material":material,"mesh_name":title,"foliage":true}
	return entries


func _blade(root: Vector3, out: Vector3, side: Vector3, wind: Vector3,
		reach: float, height: float, span: float, color: Color, sedge: bool, divided: bool) -> void:
	var start := positions.size()
	var shade_n := (Vector3.UP+out*.28+side*.09).normalized()
	# The first narrow joint anchors the frond to one crown. Alternating width
	# farther up gives a broad fern its notches while a sedge keeps one smooth blade.
	var profile := PackedFloat32Array([.11,.33,.89,1.0,.62,.05]) if sedge else PackedFloat32Array([.05,.09,.63,.93,.76,1.0,.59,.65,.04])
	if divided:
		# The incisions reach the midrib. Each opposed pair of pinnae points
		# towards the tip, with progressively shorter pairs on the distal half.
		profile = PackedFloat32Array([.055,.13,.075,.66,.10,1.0,.12,.93,.13,.78,.11,.59,.10,.38,.09,.20,.035])
	for row in profile.size():
		var t := float(row)/(profile.size()-1)
		var twist := side*reach*(color.b-.5)*.36*t*t
		var bend := root+out*reach*pow(t,1.38)+wind*t*t+twist+Vector3.UP*height*(1.65*t-(.62+.30*color.b)*t*t)
		var edge := bend
		if divided:
			edge += (out*reach + Vector3.UP*height*.47)*profile[row]*.115
		var section := PackedVector3Array([edge-side*span*profile[row],
			bend+Vector3.UP*span*.17*profile[row],edge+side*span*profile[row]])
		for k in 3:
			positions.append(section[k])
			normals.append(shade_n)
			colors.append(color)
			coords.append(Vector2(k*.5,t))
	for row in range(1,profile.size()):
		_connect(near_faces,start,row-1,row)
	var half := 7 if divided else (profile.size()-1)/2
	_connect(far_faces,start,0,half)
	_connect(far_faces,start,half,profile.size()-1)
	var last := 0
	for row in range(3 if divided else 2,profile.size(),2):
		_connect(mid_faces,start,last,row)
		last = row
	if last != profile.size()-1:
		_connect(mid_faces,start,last,profile.size()-1)


func _connect(indices: PackedInt32Array, start: int, row0: int, row1: int) -> void:
	for k in 2:
		var a := start+row0*3+k
		var b := start+row1*3+k
		indices.append_array(PackedInt32Array([a,b,b+1,a,b+1,a+1]))


func _mesh(mat: Material) -> ArrayMesh:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=positions
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_COLOR]=colors
	data[Mesh.ARRAY_TEX_UV]=coords
	data[Mesh.ARRAY_INDEX]=near_faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{.022:mid_faces,.064:far_faces})
	mesh.surface_set_material(0,mat)
	return mesh
