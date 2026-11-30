extends RefCounted

var blades := SurfaceTool.new()
var stalks := SurfaceTool.new()
var rng := RandomNumberGenerator.new()


func build() -> Mesh:
	rng.seed = 9053
	var blade_material := StandardMaterial3D.new()
	blade_material.vertex_color_use_as_albedo = true
	blade_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	blade_material.vertex_color_is_srgb = true
	blade_material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	blade_material.roughness = .98
	blade_material.backlight_enabled = true
	blade_material.backlight = Color("#302916")
	var stem_material := StandardMaterial3D.new()
	stem_material.vertex_color_use_as_albedo = true
	stem_material.vertex_color_is_srgb = true
	stem_material.roughness = 1.0
	for st in [blades,stalks]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	blades.set_material(blade_material)
	stalks.set_material(stem_material)
	for j in 8:
		var start := Vector3(rng.randf_range(-.36,.36),-.12,rng.randf_range(-.29,.29))
		var height := rng.randf_range(.77,1.85)
		var sway := Vector3(rng.randf_range(.07,.22),0,rng.randf_range(-.19,.15))
		var tip := start + Vector3.UP*height + sway
		_stem(start,tip,.010,.007,Color("#676841"),Color("#a89866"),6)
		if j%3 != 0:
			_stem(tip-Vector3.UP*.26,tip-Vector3.UP*.235,.012,.033,Color("#65583d"),Color("#70573e"),9)
			_stem(tip-Vector3.UP*.235,tip-Vector3.UP*.08,.033,.032,Color("#70573e"),Color("#866b49"),9)
			_stem(tip-Vector3.UP*.08,tip-Vector3.UP*.045,.032,.008,Color("#866b49"),Color("#8f7a58"),9)
		for k in 3:
			var az := rng.randf_range(0,TAU)
			var side := Vector3(cos(az),0,sin(az))
			var out := Vector3(-side.z,0,side.x)
			var root := start+Vector3.UP*height*rng.randf_range(.03,.37)
			var length := rng.randf_range(.52,1.19)
			var wide := rng.randf_range(.031,.057)
			var lush := rng.randf()<.74
			var last_l := root
			var last_r := root
			for row in range(1,5):
				var t := row/4.0
				var axis := root+out*length*(.16*t+.62*t*t)+Vector3.UP*length*(1.38*t-.76*t*t)
				var width := wide*sin(PI*t*.96)
				var l := axis-side*width
				var r := axis+side*width
				var c := Color("#467052").lerp(Color("#b8b97b"),t*.88) if lush else Color("#827949").lerp(Color("#ccb880"),t)
				for v in [last_l,last_r,r,last_l,r,l]:
					blades.set_normal((Vector3.UP+out*.28).normalized())
					blades.set_color(c)
					blades.add_vertex(v)
				last_l=l
				last_r=r
	var mesh:=blades.commit()
	stalks.commit(mesh)
	return mesh


func _stem(start:Vector3,end:Vector3,r0:float,r1:float,c0:Color,c1:Color,sides:int) -> void:
	for j in sides:
		var a:=TAU*j/sides
		var b:=TAU*(j+1)/sides
		var na:=Vector3(cos(a),0,sin(a))
		var nb:=Vector3(cos(b),0,sin(b))
		for row in [[start+na*r0,na,c0],[start+nb*r0,nb,c0],[end+nb*r1,nb,c1],[start+na*r0,na,c0],[end+nb*r1,nb,c1],[end+na*r1,na,c1]]:
			stalks.set_normal(row[1])
			stalks.set_color(row[2])
			stalks.add_vertex(row[0])
