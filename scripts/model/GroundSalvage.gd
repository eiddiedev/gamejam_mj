extends Node3D

const MeshPen = preload("res://scripts/model/MeshBuilder.gd")
const WOOD := Color("#71553d")
const ROPE := Color("#b6976c")
const LINEN := Color("#a18459")
const IRON := Color("#525957")
const BONE := Color("#d6c7a2")
const COAL := Color("#332f30")
const EMBER := Color("#f08348")
const CLAY := [Color("#845d4d"), Color("#b48261"), Color("#697f72"), Color("#7d7780")]

var level
var containers: Array[Node3D] = []
var cargo: Array[MeshInstance3D] = []
var current_contents: Array[int] = []

func setup(model, battle) -> void:
	level = battle
	name = "Salvage left by the road wardens"
	for i in battle.supplies.size():
		var rack := Node3D.new()
		rack.name = "Field cache %02d" % i
		rack.position = model.screen_floor(battle.supplies[i].position, 0.025)
		rack.rotation.y = sin(i * 4.31 + battle.biome) * 0.88
		add_child(rack)
		containers.append(rack)
		var pen := MeshPen.new()
		match i % 4:
			0: broken_kiln(pen, CLAY[battle.biome])
			1: field_sledge(pen)
			2: wicker_pannier(pen)
			3: survey_roll(pen, CLAY[battle.biome])
		var vessel := MeshInstance3D.new()
		vessel.material_override = model.material
		vessel.mesh = pen.build()
		rack.add_child(vessel)
		var load_mesh := MeshInstance3D.new()
		load_mesh.material_override = model.material
		rack.add_child(load_mesh)
		cargo.append(load_mesh)
		current_contents.append(-1)
	sync()

func sync() -> void:
	for i in cargo.size():
		var item: Dictionary = level.supplies[i]
		cargo[i].visible = item.available
		var kind := int(item.bone > 0)
		if current_contents[i] == kind:
			continue
		current_contents[i] = kind
		var pen := MeshPen.new()
		var elevation: float = [0.21, 0.14, 0.27, 0.09][i % 4]
		if kind == 1:
			bone_bundle(pen, elevation)
		else:
			charcoal(pen, elevation)
		cargo[i].mesh = pen.build()

func rod(pen, points: Array, widths: Array, tone: Color, sides := 7) -> void:
	pen.tube(PackedVector3Array(points), PackedFloat32Array(widths), tone, sides, 0.015)

func loop_band(pen, x: float, y: float, z: float, rx: float, rz: float, width: float, tone: Color) -> void:
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	for j in 21:
		var a := j * TAU / 20.0
		points.append(Vector3(x + rx * cos(a), y, z + rz * sin(a)))
		widths.append(width)
	pen.tube(points, widths, tone, 5, 0.0)

func broken_kiln(pen, clay: Color) -> void:
	# Fragmented rim, blackened inner wall and vent holes in a thick earthen bowl.
	for j in 18:
		var a := TAU * j / 18.0
		var b := TAU * (j + 1) / 18.0
		var va := Vector3(cos(a),0,sin(a))
		var vb := Vector3(cos(b),0,sin(b))
		var ha := 0.30 if j not in [2,3,4] else 0.15
		var hb := 0.30 if (j+1) % 18 not in [2,3,4] else 0.15
		var rim_a := va * 0.37 + Vector3.UP * ha
		var rim_b := vb * 0.37 + Vector3.UP * hb
		var low_a := va * 0.29 + Vector3.UP * 0.09
		var low_b := vb * 0.29 + Vector3.UP * 0.09
		pen.quad(low_a, rim_a, rim_b, low_b, clay.darkened((j % 3) * 0.045))
		pen.quad(rim_a, rim_a - va * 0.05, rim_b - vb * 0.05, rim_b, clay.lightened(0.18))
		pen.quad(rim_b-vb*0.05, rim_a-va*0.05, va*0.23, vb*0.23, COAL)
		if j % 4 != 1:
			pen.quad(va*0.23,low_a,low_b,vb*0.23, clay.darkened(0.18))
	loop_band(pen, 0, 0.12, 0, 0.302, 0.302, 0.017, IRON)

func field_sledge(pen) -> void:
	for side in [-1,1]:
		var x: float = side * 0.28
		rod(pen,[Vector3(x,0.03,-0.43),Vector3(x,0.04,0.37),Vector3(x,0.14,0.53)],[0.05,0.05,0.035],WOOD)
	for j in 5:
		pen.block(Vector3(0,0.065,j*0.16-0.32),0.78,0.075,0.135,sin(j)*0.024,WOOD.lightened(j%2 * 0.09),0.02,0,false)
	# Iron cheek plates and square nail heads hold the two runners to the deck.
	for side in [-1,1]:
		pen.block(Vector3(0.375*side,0.057,0),0.032,0.092,0.58,0,IRON,0.008,0,false)
		for n in [-2,0,2]:
			pen.block(Vector3(side*0.342,0.137,n*0.14),0.044,0.013,0.042,0.1,IRON.lightened(0.28),0.004,0,false)
	for x in [-0.25,0.25]:
		rod(pen,[Vector3(x,0.13,0.26),Vector3(x*0.75,0.18,0.41),Vector3(x*0.6,0.09,0.65),Vector3(0,0.02,0.81)],[0.02,0.025,0.02,0.018],ROPE)

func wicker_pannier(pen) -> void:
	# Split willow strips pass alternately in front of and behind the uprights.
	const SPOKES := 18
	for j in SPOKES:
		var a := TAU * j / SPOKES
		var direction := Vector3(cos(a),0,sin(a))
		var flare := Vector3(0.37,0,0.27)
		rod(pen, [direction * Vector3(0.24,0,0.17), direction * flare + Vector3.UP * 0.35],
			[0.015,0.012], WOOD.lightened(0.08))
	for row in 9:
		var y := 0.027 + row * 0.036
		var inner := Vector3(0.247 + y*0.34, y, 0.177 + y*0.26)
		var hue := ROPE.darkened(0.13 + 0.08 * sin(row*1.81))
		for j in SPOKES*2:
			var edges := PackedVector3Array()
			for sample in 2:
				var k := j + sample
				var a := TAU*k/(SPOKES*2.0)
				var swell := cos(a*SPOKES*0.5 + row*PI) * 0.019
				var center := Vector3((inner.x+swell)*cos(a),y+0.008*sin(a*3+row*0.16),(inner.z+swell)*sin(a))
				edges.append(center-Vector3.UP*0.013)
				edges.append(center+Vector3.UP*0.013)
			pen.quad(edges[0],edges[1],edges[3],edges[2], hue.lightened(0.025 * sin(j)))
	loop_band(pen,0,0.342,0,0.37,0.275,0.023,ROPE)
	rod(pen,[Vector3(-0.32,0.31,0),Vector3(-0.26,0.48,0),Vector3(-0.12,0.57,-0.02),Vector3(0.10,0.57,-0.02),Vector3(0.28,0.46,0),Vector3(0.32,0.31,0)],[0.025,0.027,0.026,0.024,0.028,0.027],WOOD.lightened(0.12),10)
	for n in 6:
		var x := n*0.027-0.085
		rod(pen,[Vector3(x,0.548,-0.045),Vector3(x+0.009,0.591,-0.019),Vector3(x+0.017,0.546,0.005)],[0.009,0.009,0.008],ROPE)

func survey_roll(pen, tone: Color) -> void:
	pen.quad(Vector3(-0.38,0.018,-0.31),Vector3(-0.41,0.034,0.44),Vector3(0.40,0.018,0.34),Vector3(0.35,0.037,-0.37),LINEN)
	rod(pen,[Vector3(-0.33,0.115,-0.24),Vector3(0,0.13,-0.23),Vector3(0.35,0.108,-0.25)],[0.10,0.126,0.104],tone,12)
	for x in [-0.23,0.22]:
		rod(pen,[Vector3(x,0.03,-0.32),Vector3(x,0.19,-0.33),Vector3(x,0.25,-0.23),Vector3(x,0.18,-0.13),Vector3(x,0.03,-0.14)],[0.016,0.019,0.018,0.017,0.016],ROPE)
	for j in 7:
		var x := -0.32+j*0.10
		rod(pen,[Vector3(x,0.035,0.33),Vector3(x+0.01,0.017,0.39+(j%3)*0.035)],[0.012,0.004],LINEN)

func bone_bundle(pen, y: float) -> void:
	for j in 4:
		var x := (j-1.5)*0.073
		var base := Vector3(x,y+0.065+(j%2)*0.06,-0.17)
		var end := base + Vector3(0.055*sin(j*2.0),0.08,0.42-j*0.03)
		rod(pen,[base,base.lerp(end,0.1),base.lerp(end,0.48)+Vector3(-0.037,0.035,0),end-Vector3(0,0,0.035),end],[0.053,0.063,0.036,0.051,0.069],BONE.darkened(0.045*j),9)
		rod(pen,[end-Vector3.UP*0.034,end+Vector3(0.064,0.032,0.015)],[0.043,0.036],BONE,8)
	# A torn field dressing under the lashed bones, deliberately folded over one edge.
	var cloth := Color("#b39a72")
	var fold := Vector3(-0.17,y+0.125,0.04)
	pen.quad(fold,fold+Vector3(0.07,0.018,0.16),fold+Vector3(0.28,0.002,0.12),fold+Vector3(0.25,-0.026,-0.06),cloth)
	pen.quad(fold,fold+Vector3(-0.043,-0.095,-0.018),fold+Vector3(0.022,-0.12,0.125),fold+Vector3(0.07,0.018,0.16),cloth.darkened(0.18))
	for z in [-0.045,0.06]:
		rod(pen,[Vector3(-0.16,y+0.055,z),Vector3(-0.13,y+0.19,z),Vector3(0.01,y+0.22,z+0.018),Vector3(0.14,y+0.17,z),Vector3(0.16,y+0.05,z)],[0.016,0.019,0.02,0.017,0.017],ROPE.darkened(0.3))

func charcoal(pen, y: float) -> void:
	for j in 8:
		var a := j * 2.4
		var base := Vector3(cos(a)*0.17,y+float(j%3)*0.026,sin(a)*0.15)
		pen.block(base,0.14+j%2*0.05,0.10,0.13,a,COAL.lightened(0.033*(j%3)),0.038,0.03,false)
		var vein := base+Vector3(0,0.103,0)
		rod(pen,[vein+Vector3(-0.044,0,0.025),vein,vein+Vector3(0.043,0,0.014)],[0.008,0.014,0.005],EMBER)
