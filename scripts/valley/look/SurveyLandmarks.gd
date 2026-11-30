extends Node3D
## Hand-placed remains on road shoulders with their own silhouettes and collision.
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const MeshPen := preload("res://scripts/model/MeshBuilder.gd")
const Stone := preload("res://scripts/valley/crossings/cut_stone.gdshader")

func _ready() -> void:
	name = "WaysideLandmarks"
	# Each palette belongs to one region, as does the shape of its ruins.
	_settlement("FerryWarehouse",Vector2(441,916),.25,Color("#737b58"),[
		Vector4(-3,-2,1.25,1.4),Vector4(-1,-2,2.9,1.15),Vector4(1.35,-2,1.6,.62),
		Vector4(-3,-.5,1.2,1.2),Vector4(-3,1,1.2,.92),Vector4(1.6,.85,2.55,.45)])
	_settlement("SandstoneWaystones",Vector2(443,528),-.33,Color("#a88461"),[
		Vector4(-3,0,1.10,2.7),Vector4(0,0,1.55,3.7),Vector4(2.9,.2,1.14,1.25),
		Vector4(2.6,2,1.7,.62),Vector4(-2.2,2.0,1.4,.46)])
	_settlement("BrokenCloister",Vector2(1157,638),-.31,Color("#68796a"),[
		Vector4(-3,-2,1.95,1.35),Vector4(-.7,-2,2.5,.57),Vector4(1.8,-2,1.52,1.65),
		Vector4(1.8,.3,1.25,1.88),Vector4(1.8,2.4,1.21,1.0),Vector4(-2.8,1,1.05,.5)])
	_settlement("SnowCairns",Vector2(1098,124),-.5,Color("#889898"),[
		Vector4(-3,0,1.3,1.55),Vector4(.65,1,2.24,3.3),Vector4(4,-.82,1.3,1.82),
		Vector4(-.7,-2.8,1.5,.34),Vector4(2,3,1.2,.53)])

func _settlement(label: String, pixel: Vector2, angle: float, tone: Color, stones: Array) -> void:
	var masonry := MeshPen.new()
	var center := Layout.pixels_to_world(pixel)
	var ground_y := Relief.height_at(center)
	for i in stones.size():
		var stone: Vector4 = stones[i]
		var at := center+Vector2(stone.x,stone.y).rotated(angle)
		var surface := Relief.height_at(at)
		if Roads.verge_distance(at) < stone.z*.57+.22 or surface < Relief.water_height_at(at)+.3:
			continue
		var layers := maxi(1,roundi(stone.w/.40))
		var pos := Vector3(at.x-center.x,surface-ground_y-.16,at.y-center.y)
		for layer in layers:
			var drift := .09*sin(i*1.89+layer*.8)
			var width := stone.z*(1.-.19*layer/layers)
			var colour := tone.lightened(.15-.07*layer/layers+.09*sin(i*3.5+layer))
			masonry.block(pos+Vector3(drift,float(layer)*stone.w/layers,0.),width,
				stone.w/layers+.035,minf(1.17,stone.z*.70),angle+drift,colour,.14,drift*.36,false)
		for piece in 3:
			var chip := Vector2.from_angle(i*1.25+piece*2.3) * (stone.z*.65+.55)
			var scattered := at+chip
			if Roads.verge_distance(scattered) < .58:
				continue
			var bed := Relief.height_at(scattered)
			masonry.block(Vector3(scattered.x-center.x,bed-ground_y-.09,scattered.y-center.y),
				.37+.20*piece,.18+.08*piece,.45,angle+piece*1.6,tone.darkened(.12),.11,.14,false)
	if masonry.vertices.is_empty():
		return
	var result := MeshInstance3D.new()
	result.name = label
	# MeshBuilder emits outward normals with counter-clockwise vertices.
	# Godot's native scene draws the opposite winding as the front face.
	var arrays := masonry.build().surface_get_arrays(0)
	var indices := PackedInt32Array()
	indices.resize(masonry.vertices.size())
	for i in range(0,indices.size(),3):
		indices[i] = i
		indices[i+1] = i+2
		indices[i+2] = i+1
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	result.mesh = mesh
	var pigment := ShaderMaterial.new()
	pigment.shader = Stone
	pigment.set_shader_parameter("dry_stone",tone)
	pigment.set_shader_parameter("wet_stone",tone.darkened(.43))
	pigment.set_shader_parameter("moss",tone.lerp(Color("#4f6946"),.68))
	pigment.set_shader_parameter("mineral_map",preload("res://scripts/valley/crossings/rock_face_03_diff.jpg"))
	pigment.set_shader_parameter("mineral_normal",preload("res://scripts/valley/crossings/rock_face_03_nor_gl.jpg"))
	result.material_override = pigment
	result.position = Vector3(center.x,ground_y,center.y)
	result.set_meta("reveal_only_from_below",true)
	add_child(result)
	result.create_trimesh_collision()
