extends RefCounted

# One surface per material for the entire crossing; the structure can have many
# individual dressed stones and timbers without paying a draw call for each.
var positions := PackedVector3Array()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var colors := PackedColorArray()


func triangle(
	a: Vector3,
	b: Vector3,
	c: Vector3,
	out: Vector3,
	tint: Color,
	uv_a := Vector2.ZERO,
	uv_b := Vector2.RIGHT,
	uv_c := Vector2.DOWN
) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.000000001:
		return
	n = n.normalized()
	if n.dot(out) > 0.0:
		positions.append_array(PackedVector3Array([a, c, b]))
		uvs.append_array(PackedVector2Array([uv_a, uv_c, uv_b]))
	else:
		n = -n
		positions.append_array(PackedVector3Array([a, b, c]))
		uvs.append_array(PackedVector2Array([uv_a, uv_b, uv_c]))
	for i in 3:
		normals.append(n)
		colors.append(tint)


func quad(
	a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, tint: Color, uv_scale := Vector2.ONE
) -> void:
	triangle(a, b, c, out, tint, Vector2.ZERO, Vector2(uv_scale.x, 0.0), uv_scale)
	triangle(a, c, d, out, tint, Vector2.ZERO, uv_scale, Vector2(0.0, uv_scale.y))


func cylinder(
	a: Vector3, b: Vector3, ra: float, rb: float, sides: int, tint: Color, rotation := 0.0
) -> void:
	var delta := b - a
	if delta.length_squared() < 0.00001:
		return
	var axis := delta.normalized()
	var ref_axis := Vector3.UP if absf(axis.y) < .94 else Vector3.RIGHT
	var ux := axis.cross(ref_axis).normalized()
	var uz := axis.cross(ux)
	for i in sides:
		var angle0 := rotation + TAU * float(i) / sides
		var angle1 := rotation + TAU * float(i + 1) / sides
		var n0 := ux * cos(angle0) + uz * sin(angle0)
		var n1 := ux * cos(angle1) + uz * sin(angle1)
		var mid := (n0 + n1).normalized()
		quad(
			a + n0 * ra,
			b + n0 * rb,
			b + n1 * rb,
			a + n1 * ra,
			mid,
			tint,
			Vector2(delta.length(), TAU * ra / sides)
		)
		triangle(b, b + n0 * rb, b + n1 * rb, axis, tint)
		triangle(a, a + n0 * ra, a + n1 * ra, -axis, tint)


func emit(parent: Node3D, label: String, mat: Material) -> void:
	if positions.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	geometry.surface_set_material(0, mat)
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = geometry
	parent.add_child(instance)
