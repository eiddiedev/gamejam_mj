extends RefCounted

const WROUGHT := Color("#4a4130")
const IRON := Color("#889188")
const BONE := Color("#c0b398")
const BRASS := Color("#94775a")
const CHAR := Color("#49352e")
const OIL := Color("#885b39")

static func brazier(mesh: RefCounted, rank: int) -> void:
	for index in range(3):
		var theta := index*TAU/3.0 + 0.4
		var rim := Vector3(cos(theta),0,sin(theta))
		mesh.tube(PackedVector3Array([rim*0.285, rim*0.21+Vector3.UP*0.19, rim*0.32+Vector3.UP*0.34]),
			PackedFloat32Array([0.054,0.039,0.05]),BRASS,6,0.13)
	var pan := 0.34 + 0.035 * rank
	mesh.tube(PackedVector3Array([Vector3.UP*0.25,Vector3.UP*0.37]),PackedFloat32Array([pan*0.66,pan]),WROUGHT,11,0.0)
	rim_band(mesh, pan, 0.365, 0.025, BRASS)
	if rank >= 2:
		rim_band(mesh, pan * 0.72, 0.29, 0.024, IRON)
	if rank >= 3:
		for side in [-1.0,1.0]:
			mesh.block(Vector3(side*pan,0.33,0.01),0.113,0.12,0.18,0,BRASS.lightened(0.16),0.021,0,false)

static func bow(mesh: RefCounted, stock: RefCounted, rank: int) -> void:
	var bed := 0.73
	var height := 0.24
	var span := 0.53 + rank*0.046
	stock.block(Vector3(0,0.022,0),0.40,0.070,0.47,0,CHAR,0.030,0.0,false)
	mesh.tube(PackedVector3Array([Vector3(0,0.070,0),Vector3(0,0.24,0)]),
		PackedFloat32Array([0.134,0.080]),IRON,9,0.03,false)
	mesh.block(Vector3(0,0.19,-0.005),0.21,0.060,0.34,0,WROUGHT,0.022,0.0,false)
	stock.block(Vector3(0,height,0),0.13,0.14,bed,0,CHAR,0.025,0,false)
	for side in [-1.0,1.0]:
		var wing := Vector3(side*span,height+0.14,0.05)
		var points := PackedVector3Array([Vector3(0,height+0.04,0.16),Vector3(side*span*0.53,height+0.13,0.23),wing,wing+Vector3(side*0.06,-0.02,-0.14)])
		mesh.smooth_tube(points,PackedFloat32Array([0.075,0.062,0.044,0.019]),BONE,7,0.08,false)
		mesh.tube(PackedVector3Array([wing+Vector3(side*0.06,-0.02,-0.14),Vector3(0,height+0.092,-0.20)]),
			PackedFloat32Array([0.012,0.012]),WROUGHT,5)
		if rank >= 2:
			mesh.block(Vector3(side*0.095,height-0.015,-0.08),0.07,0.074,0.32,0,IRON,0.016,0,false)
	mesh.block(Vector3(0,height+0.15,0.17),0.066,0.058,0.45,0,BRASS if rank == 3 else IRON,0.018,0,false)

static func oil_bed(mesh: RefCounted, rank: int) -> void:
	mesh.block(Vector3(0,0.024,0),0.75,0.035,0.47,0,OIL.lightened(rank*0.06),0.088,0,false)
	for index in range(rank+1):
		mesh.block(Vector3((index-1)*0.18,0.06,0),0.05,0.047,0.36,0,BRASS,0.013,0,false)

static func rim_band(mesh: RefCounted, radius: float, height: float, weight: float, tone: Color) -> void:
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	for index in range(13):
		var theta := index*TAU/12.0
		points.append(Vector3(cos(theta)*radius,height,sin(theta)*radius))
		widths.append(weight)
	mesh.tube(points,widths,tone,5,0.051,false)
