extends RefCounted
## Bake forest-floor and wetland bedding from placed vegetation. One continuous
## map grounds plants in shared patches without per-plant decals or draw calls.

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const SIZE := Vector2i(1448, 1086)
const TEXEL := Layout.METERS_PER_PIXEL
var density := PackedByteArray()


func bake(ecology: Node3D) -> Texture2D:
	density.resize(SIZE.x * SIZE.y)
	for patch: MultiMeshInstance3D in ecology.find_children("*", "MultiMeshInstance3D", true, false):
		var label := String(patch.name).get_slice("_", 0)
		var canopy := label == "Trunk"
		var rushes := label == "Rushes"
		var herb := label.begins_with("Fern") or label.begins_with("Sedge") or label.begins_with("Cover")
		if not (canopy or herb or rushes) or String(patch.name).ends_with("_Distant"):
			continue
		var batch := patch.multimesh
		var bounds := batch.mesh.get_aabb().size
		for i in batch.instance_count:
			var xf := patch.global_transform * batch.get_instance_transform(i)
			var scale_xz := maxf(xf.basis.x.length(), xf.basis.z.length())
			var width_m := clampf(maxf(bounds.x,bounds.z)*scale_xz*.67+.22,.45,1.75)
			if canopy:
				width_m = 5.8*scale_xz
			_stamp(Layout.world_to_pixels(Vector2(xf.origin.x,xf.origin.z)),width_m/TEXEL,.68 if herb else .85)
	var patch_map := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_R8, density)
	patch_map.generate_mipmaps()
	return ImageTexture.create_from_image(patch_map)


func _stamp(pixel: Vector2, radius: float, strength: float) -> void:
	var distance_scale := 1.0/(radius*radius)
	for y in range(maxi(0,floori(pixel.y-radius)),mini(SIZE.y,ceili(pixel.y+radius)+1)):
		var dy := y+.5-pixel.y
		for x in range(maxi(0,floori(pixel.x-radius)),mini(SIZE.x,ceili(pixel.x+radius)+1)):
			var dx := x+.5-pixel.x
			var cover := 1.0 - (dx*dx+dy*dy)*distance_scale
			if cover <= 0.0:
				continue
			var i := y*SIZE.x+x
			# Overlapping root systems form one continuous deposit. Their bed
			# fades into undisturbed soil over the fringes of the colony.
			density[i] += roundi((255-density[i])*cover*cover*strength)
