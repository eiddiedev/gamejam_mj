extends StyleBox

## Hand-drawn style tag plate: chamfered cut-paper silhouette, ink outline,
## inset accent line, offset drop shadow and optional end diamonds.

var fill := Color("#30251dbd")
var edge := Color("#120e0a")
var accent := Color("#8f7a55")
var shadow := Color("#0e0b082b")
var chamfer := 9.0
var sink := 0.0
var diamonds := false
var ring_only := false

func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var r := Rect2(rect.position + Vector2(0, sink), rect.size)
	var c := minf(chamfer, r.size.y * 0.18)
	if ring_only:
		var ring := shape(r.grow(2.0), c + 1.0)
		ring.append(ring[0])
		RenderingServer.canvas_item_add_polyline(to_canvas_item, ring, PackedColorArray([accent]), 1.4, true)
		return
	if shadow.a > 0.0:
		var drop := shape(Rect2(r.position + Vector2(1.0, 3.0 - sink), r.size), c)
		RenderingServer.canvas_item_add_polygon(to_canvas_item, drop, PackedColorArray([shadow]))
	var body := shape(r, c)
	RenderingServer.canvas_item_add_polygon(to_canvas_item, body, PackedColorArray([fill]))
	if r.size.x > 12.0 and r.size.y > 12.0:
		var inner := shape(r.grow(-3.5), maxf(1.0, c - 1.5))
		inner.append(inner[0])
		RenderingServer.canvas_item_add_polyline(to_canvas_item, inner, PackedColorArray([accent]), 1.0, true)
	body.append(body[0])
	RenderingServer.canvas_item_add_polyline(to_canvas_item, body, PackedColorArray([edge]), 1.6, true)
	if diamonds:
		var mid := r.get_center().y
		for x: float in [r.position.x + 14.0, r.end.x - 14.0]:
			var m := Vector2(x, mid)
			RenderingServer.canvas_item_add_polygon(to_canvas_item, PackedVector2Array([
				m + Vector2(0, -3.5), m + Vector2(3.5, 0), m + Vector2(0, 3.5), m + Vector2(-3.5, 0)]),
				PackedColorArray([accent]))

func shape(r: Rect2, c: float) -> PackedVector2Array:
	return PackedVector2Array([
		r.position + Vector2(c, 0), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.end.y - c), Vector2(r.end.x - c, r.end.y),
		Vector2(r.position.x, r.end.y), r.position + Vector2(0, c)])
