extends Node2D

const GOLD := Color("#ebc887")
const PALE := Color("#f4e7ca")
var equipment := ""
var technique := ""

func line(points: PackedVector2Array, ink := GOLD, width := 2.2) -> void:
	draw_polyline(points, ink, width, true)

func _draw() -> void:
	var accent := GOLD
	if technique == "lamp_frost" or technique == "ring_catch":
		accent = Color("#a5d9dc")
	elif technique == "lamp_brand" or technique == "spark_burst":
		accent = Color("#f69a66")
	draw_circle(Vector2.ZERO, 34., Color("#101b1b"), true, -1., true)
	draw_arc(Vector2.ZERO, 33., .18, PI-.18, 32, Color("#83765a"), 1., true)
	draw_arc(Vector2.ZERO, 33., PI+.18, TAU-.18, 32, Color("#83765a"), 1., true)
	match equipment:
		"blade":
			line([Vector2(-11,14),Vector2(12,-17),Vector2(19,-22),Vector2(16,-11),Vector2(-5,13)], PALE)
			line([Vector2(-16,6),Vector2(-2,17)])
			line([Vector2(-9,13),Vector2(-17,23)], GOLD, 3.)
		"lamp":
			draw_arc(Vector2(0,-13), 8., PI, TAU, 18, PALE, 2., true)
			line([Vector2(-12,-12),Vector2(12,-12),Vector2(9,14),Vector2(-9,14),Vector2(-12,-12)])
			line([Vector2(-12,18),Vector2(12,18)])
			if technique == "lamp_frost":
				for i in 3:
					var axis := Vector2.from_angle(i * PI / 3.)
					draw_line(-axis * 7., axis * 7., accent, 1.8, true)
			elif technique == "lamp_brand":
				draw_colored_polygon(PackedVector2Array([Vector2(-6,6),Vector2(-2,-2),Vector2(0,1),Vector2(3,-8),Vector2(6,4),Vector2(2,10)]), accent)
			else:
				draw_colored_polygon(PackedVector2Array([Vector2(-5,6),Vector2(1,-6),Vector2(5,6),Vector2(0,10)]), accent)
			for sign_x in [-1,1]:
				draw_line(Vector2(16*sign_x,0),Vector2(24*sign_x,-4),accent,2.,true)
		"ring":
			draw_set_transform(Vector2.ZERO,-.48,Vector2(1.,.65))
			draw_arc(Vector2.ZERO,22.,0.,TAU,50,accent,2.5,true)
			draw_circle(Vector2(22,0),4.,PALE,true,-1.,true)
			draw_set_transform(Vector2.ZERO,.57,Vector2(.75,1.))
			draw_arc(Vector2.ZERO,16.,0.,TAU,36,GOLD,1.7,true)
		"spark":
			line([Vector2(-20,13),Vector2(-6,7),Vector2(-9,14),Vector2(14,-8)], accent)
			draw_colored_polygon(PackedVector2Array([Vector2(8,-10),Vector2(17,-19),Vector2(22,-11),Vector2(12,-4)]),PALE)
			draw_line(Vector2(-16,3),Vector2(1,-7),GOLD,2.,true)
		"step":
			line([Vector2(-5,-18),Vector2(8,-16),Vector2(6,0),Vector2(17,8),Vector2(17,13),Vector2(-6,13),Vector2(-10,8),Vector2(-5,-18)],PALE)
			line([Vector2(-11,17),Vector2(18,17)])
			line([Vector2(-24,-4),Vector2(-13,-4)])
			line([Vector2(-21,3),Vector2(-14,3)])
