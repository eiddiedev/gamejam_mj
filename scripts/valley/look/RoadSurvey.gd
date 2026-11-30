extends RefCounted
## Signed metres from the worn tread edge: negative on the trail, zero at the
## verge, positive into its shoulder. Beyond the six-metre envelope return INF.
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const SURVEY := preload("res://scripts/valley/look/ground/trail_survey.png")
static var _surface: Image


static func verge_distance(world_xz: Vector2) -> float:
	if _surface == null:
		_surface = SURVEY.get_image()
		if _surface.is_compressed():
			_surface.decompress()
		_surface.clear_mipmaps()
	var size := _surface.get_size()
	var uv := Layout.world_to_pixels(world_xz) / Layout.MAP_SIZE
	if uv.x < 0.0 or uv.y < 0.0 or uv.x >= 1.0 or uv.y >= 1.0:
		return INF
	var p := uv*Vector2(size)-Vector2(.5,.5)
	var base := Vector2i(p.floor()).clamp(Vector2i.ZERO,size-Vector2i.ONE)
	var f := p-p.floor()
	var x1 := mini(base.x+1,size.x-1)
	var y1 := mini(base.y+1,size.y-1)
	var r0 := lerpf(_surface.get_pixel(base.x,base.y).r,_surface.get_pixel(x1,base.y).r,f.x)
	var r1 := lerpf(_surface.get_pixel(base.x,y1).r,_surface.get_pixel(x1,y1).r,f.x)
	var distance := lerpf(r0,r1,f.y)*10.-4.
	return INF if distance>=5.95 else distance
