extends Control

# Static copper tooling. The Control clips the impression to the page and ignores input.
const PAPER := preload("res://scripts/campaign/folio_wash.gdshader")
const COPPER := Color("#aa885caa")
const GILT := Color("#e0c395a6")
const BLIND := Color("#bea57a20")
var marks := Control.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var wash := ColorRect.new()
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pigment := ShaderMaterial.new()
	pigment.shader = PAPER
	wash.material = pigment
	add_child(wash)
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(marks)
	marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marks.draw.connect(tool_page)
	resized.connect(marks.queue_redraw)

func tool_page() -> void:
	var compact := size.y < 125.
	var radius := minf(size.x*.38, size.y*(.90 if compact else .58))
	var center := Vector2(size.x*.98,size.y*.18)
	# Compass rose and the surveyor's circles, blind-stamped under the writing.
	for fraction in [.38,.67,.72,.98,1.]:
		marks.draw_arc(center,radius*fraction,0.,TAU,120,BLIND,1.,true)
	for i in 32:
		var a := Vector2.from_angle(TAU*i/32.)
		marks.draw_line(center+a*radius*.94,center+a*radius,BLIND,1.,true)
		if i%4 == 0:
			var edge := a.orthogonal()*radius*.085
			var point := center+a*radius*(.88 if i%8==0 else .54)
			marks.draw_polyline(PackedVector2Array([center+edge,point,center-edge,center]),BLIND,1.,true)
			marks.draw_line(center,point,BLIND,1.,true)
	var length := 13. if compact else 32.
	for side in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
		var origin := Vector2(5. if side.x>0 else size.x-5.,5. if side.y>0 else size.y-5.)
		corner(origin,side,length)
	if not compact:
		marks.draw_rect(Rect2(Vector2(4,4),size-Vector2(8,8)),Color("#b699692e"),false,1.)

func corner(at: Vector2, side: Vector2, length: float) -> void:
	var line := PackedVector2Array()
	for uv: Vector2 in [Vector2(0,1),Vector2(0,.48),Vector2(.13,.36),Vector2(.13,.13),Vector2(.36,.13),Vector2(.48,0),Vector2(1,0)]:
		line.append(at+uv*side*length)
	marks.draw_polyline(line,COPPER,1.15,true)
	var leaf := PackedVector2Array()
	for i in 23:
		var t := float(i)*TAU/22.
		var axis := (1.-cos(t))*.26
		var width := sin(t)*.075
		leaf.append(at+Vector2(axis+width,axis-width)*side*length)
	marks.draw_polyline(leaf,GILT,1.,true)
