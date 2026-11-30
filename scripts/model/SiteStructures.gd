extends RefCounted

const STONE := [Color("#586363"), Color("#917252"), Color("#617066"), Color("#4e585d")]
const WOOD := Color("#514036")
const IRON := Color("#74817c")
const BRASS := Color("#aa8051")
const DARK := Color("#292925")
const WATER := Color("#627f7d")


static func build_ruin(mesh: RefCounted, trait_id: String, biome: int, index: int) -> void:
	var stone: Color = STONE[biome]
	match trait_id:
		"battery":
			build_battery_bed(mesh, stone, biome, index)
		"gate":
			for side: float in [-1,1]:
				mesh.block(Vector3(side*0.61,-0.06,0),0.26,0.20,0.39,side*0.08,stone,0.04)
				beam(mesh,Vector3(side*0.62,0,0),Vector3(side*0.58,0.76+side*0.08,-0.07),0.081,WOOD)
				beam(mesh,Vector3(side*0.60,0.36,0),Vector3(side*0.76,0.01,0.26),0.05,WOOD.darkened(0.22))
				mesh.block(Vector3(side*0.59,0.27,0.09),0.17,0.11,0.042,0,IRON,0.016,0.0,false)
		"beacon":
			mesh.block(Vector3(0,-0.19,0),0.89,0.34,0.75,0.1,stone,0.09)
			for side: float in [-1,1]:
				mesh.block(Vector3(side*0.32,0,-0.17),0.22,0.18,0.26,side*0.17,stone.lightened(0.10),0.048)
				beam(mesh,Vector3(side*0.28,-0.025,0.22),Vector3(side*0.24,0.20,0.12),0.043,IRON)
			mesh.block(Vector3(0,-0.02,0),0.51,0.05,0.52,0,DARK,0.03,0.0,false)
		"alarm":
			for side: float in [-1,1]:
				mesh.block(Vector3(side*0.39,-0.04,-0.11),0.25,0.22,0.30,side*0.1,stone,0.06)
				beam(mesh,Vector3(side*0.37,0,-0.12),Vector3(side*0.34,1.08,-0.10),0.077,WOOD)
				beam(mesh,Vector3(side*0.35,0.70,-0.10),Vector3(side*0.14,1.03,-0.08),0.044,WOOD.lightened(0.17))
			beam(mesh,Vector3(-0.44,1.05,-0.10),Vector3(0.41,1.10,-0.10),0.072,WOOD)
			beam(mesh,Vector3(-0.39,0.03,0.26),Vector3(0.05,0.11,0.38),0.047,WOOD.darkened(0.16))
			mesh.block(Vector3(0.41,-0.05,0.31),0.27,0.13,0.18,0.28,stone,0.041)
		"kiln":
			mesh.block(Vector3(0,-0.025,0.01),1.03,0.12,0.97,0,stone,0.10)
			for angle: float in [-2.83,-2.27,-1.71,-1.15,-0.59,-0.03,2.95]:
				var at := Vector3(cos(angle)*0.39,0,sin(angle)*0.40)
				mesh.block(at+Vector3.UP*0.16,0.25,0.37,0.31,-angle,stone.lightened(0.11),0.052)
				if angle < -0.50:
					mesh.block(at*0.83+Vector3.UP*0.40,0.20,0.17,0.27,-angle,stone.darkened(0.14),0.039)
			mesh.block(Vector3(0,0.045,0.13),0.49,0.041,0.60,0,DARK,0.034,0.0,false)
			for log in range(5):
				var x := 0.43 + log * 0.068
				beam(mesh,Vector3(x,0.04,0.02),Vector3(x+0.06,0.10,0.37),0.043,WOOD.lightened(log*0.028))
			mesh.block(Vector3(-0.37,-0.04,0.45),0.31,0.16,0.26,0.28,stone,0.045)
			mesh.block(Vector3(-0.58,-0.052,0.51),0.20,0.10,0.16,-0.43,stone.darkened(0.16),0.035)
		"capstan":
			mesh.block(Vector3(0,-0.065,0),1.14,0.22,0.84,0,stone,0.10)
			for side: float in [-1,1]:
				mesh.block(Vector3(side*0.34,0.16,-0.07),0.21,0.50,0.29,0,WOOD,0.044)
				beam(mesh,Vector3(side*0.34,0.039,0.31),Vector3(side*0.34,0.30,-0.04),0.059,WOOD.darkened(0.25))
		"sluice", "tar":
			mesh.block(Vector3(0,-0.060,0.01),1.04,0.16,1.15,0,stone,0.08)
			for side: float in [-1,1]:
				mesh.block(Vector3(side*0.40,0.038,0),0.19,0.21,1.05,side*0.015,stone.lightened(0.12),0.04)
				if trait_id == "sluice":
					beam(mesh,Vector3(side*0.36,0.07,-0.30),Vector3(side*0.35,0.65,-0.30),0.044,WOOD)
			mesh.block(Vector3(0,-0.003,0),0.55,0.046,0.95,0,DARK,0.02,0.0,false)
			for flag in range(3):
				var x := -0.37 + flag*0.18
				mesh.block(Vector3(x,-0.039,0.54+flag*0.13),0.17,0.084,0.16,0.1+flag*0.13,stone,0.036)


static func build_battery_bed(mesh: RefCounted, stone: Color, biome: int, index: int) -> void:
	# The battery stands on its surviving stone deck. Rails, broken timbers and the
	# courses leading away from it stay in place when the firing assembly is repaired.
	for course in range(2):
		for block in range(3):
			var at := Vector3((block-1)*0.41 + course*0.055,-0.57+course*0.26,0.027*block)
			mesh.block(at,0.47,0.28,0.88-block*0.052,0.08*(block-1),stone.lightened((course+block)*0.018),0.076,0.027)
	for slat in range(5):
		var x := (slat-2)*0.178
		mesh.block(Vector3(x,-0.036,0.027),0.219,0.075,0.70-0.07*(slat%3),0.06*(slat-2),WOOD.lightened(slat*0.026),0.027,0.019,false)
	for side: float in [-1,1]:
		mesh.block(Vector3(side*0.48,0.008,-0.05),0.15,0.16,0.59,side*0.07,WOOD,0.033)
		mesh.block(Vector3(side*0.26,0.037,-0.04),0.065,0.06,0.47,side*0.06,IRON,0.015,0.0,false)
		beam(mesh,Vector3(side*0.41,0.04,-0.28),Vector3(side*0.53,0.21,-0.04),0.029,WOOD.lightened(0.13))
	mesh.block(Vector3(0.36,0.02,-0.23),0.15,0.085,0.19,0.16,BRASS.darkened(0.25),0.029,0.0,false)
	var trim := 3 if biome == 0 and index == 1 else 2
	for side: float in [-1,1]:
		for span in range(trim):
			var x := side*(0.64 + span*0.43)
			var z := -0.54 + span*0.084*side
			var angle := 0.14 * side + span * 0.06
			mesh.block(Vector3(x,-0.53,z),0.48,0.28,0.41,angle,stone.darkened(span*0.05),0.079,0.027)
			if span < trim-1 or side > 0.0:
				mesh.block(Vector3(x+side*0.047,-0.27,z-0.016),0.44,0.22+sin(span*2.2+side)*0.09,0.34,angle,stone.lightened(span*0.03),0.074,-0.052)
			if span == 0 and side < 0.0:
				mesh.block(Vector3(x-0.09,-0.06,z-0.018),0.36,0.17,0.35,angle,stone.lightened(0.10),0.056,0.11)
	for tread in range(3):
		var x := -0.58-tread*0.145
		mesh.block(Vector3(x,-0.57,0.32+tread*0.10),0.47,0.46-tread*0.145,0.22,0.12,stone.darkened(tread*0.06),0.058,-0.036)
	beam(mesh,Vector3(0.72,-0.21,-0.16),Vector3(1.16,-0.24,0.19),0.044,WOOD.darkened(0.12))


static func build_machine(mesh: RefCounted, trait_id: String, rank: int, biome: int) -> void:
	match trait_id:
		"alarm":
			mesh.tube(PackedVector3Array([Vector3(0,0.59,-0.12),Vector3(0,0.69,-0.12),
				Vector3(0,0.90,-0.12),Vector3(0,0.98,-0.12)]),PackedFloat32Array([0.185,0.155,0.116,0.061]),BRASS,12,0.025,false)
			beam(mesh,Vector3(0,0.98,-0.12),Vector3(0,1.09,-0.10),0.034,IRON)
			beam(mesh,Vector3(0,0.57,-0.12),Vector3(0.19,0.09,0.21),0.016,Color("#b49769"))
			beam(mesh,Vector3(0,0.61,-0.12),Vector3(0,0.54,-0.12),0.045,IRON)
		"kiln":
			var stone: Color = STONE[biome]
			mesh.block(Vector3(0,0.53,-0.08),0.68,0.23,0.55,0,stone,0.115)
			mesh.block(Vector3(0,0.70,-0.30),0.29,0.38,0.32,0,stone.darkened(0.11),0.038)
			mesh.block(Vector3(0,0.88,-0.29),0.24,0.035,0.24,0,DARK,0.019,0.0,false)
			for row in range(rank + 1):
				mesh.block(Vector3(-0.15+row*0.09,0.18,0.13),0.045,0.08,0.50,0.17,WOOD,0.011,0.0,false)
			beam(mesh,Vector3(-0.26,0.38,0.35),Vector3(0.26,0.38,0.35),0.041,IRON)
		"capstan":
			mesh.tube(PackedVector3Array([Vector3(-0.33,0.33,-0.08),Vector3(0.33,0.33,-0.08)]),
				PackedFloat32Array([0.15,0.15]),WOOD.lightened(0.09),10,0.036,false)
			for ring in range(rank+3):
				var x := -0.20 + ring*0.40 / float(rank+2)
				mesh.tube(PackedVector3Array([Vector3(x-0.006,0.33,-0.08),Vector3(x+0.006,0.33,-0.08)]),
					PackedFloat32Array([0.164,0.165]),Color("#9b8059"),10,0.0,false)
			beam(mesh,Vector3(0.34,0.33,-0.08),Vector3(0.56,0.59,-0.08),0.045,IRON)
			beam(mesh,Vector3(0.53,0.59,-0.08),Vector3(0.69,0.59,-0.02),0.058,WOOD)
			beam(mesh,Vector3(-0.04,0.18,0.01),Vector3(-0.02,0.05,0.47),0.024,Color("#af8c59"))
		"sluice":
			for index in range(4):
				mesh.block(Vector3(-0.22+index*0.146,0.26,-0.31),0.137,0.30,0.09,0.0,WOOD.lightened(index*0.04),0.02,0.0,false)
			beam(mesh,Vector3(-0.36,0.61,-0.30),Vector3(0.37,0.61,-0.30),0.050,IRON)
			beam(mesh,Vector3(0.04,0.42,-0.29),Vector3(0.04,0.70,-0.29),0.032,IRON)
			mesh.block(Vector3(0,0.024,0.13),0.59,0.040,0.73,0,WATER,0.049,0.0,false)
			for index in range(rank+1):
				beam(mesh,Vector3(-0.24,0.05,-0.02+index*0.13),Vector3(0.23,0.05,0.10+index*0.13),0.006,WATER.lightened(0.32))


static func beam(mesh: RefCounted, start: Vector3, end: Vector3, width: float, tone: Color) -> void:
	mesh.tube(PackedVector3Array([start,end]),PackedFloat32Array([width,width*0.86]),tone,6,0.045,false)
