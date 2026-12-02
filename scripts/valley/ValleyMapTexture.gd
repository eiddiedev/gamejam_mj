extends RefCounted

const FILTER_PATH := "res://scripts/valley/look/valley_map_mip.gdshader"
static var filter: Shader

# Odd-sized GL mipmaps normally rescale the entire previous level. Match
# Image.generate_mipmaps() by averaging aligned 2x2 texels, dropping the tail.
static func snapshot(source: Texture2D, extent: Vector2i) -> DrawableTexture2D:
	var page := DrawableTexture2D.new()
	page.setup(extent.x,extent.y,DrawableTexture2D.DRAWABLE_FORMAT_RGBA8,Color.BLACK,true)
	var rect := Rect2i(Vector2i.ZERO,extent)
	var copy := ShaderMaterial.new()
	if not filter:
		filter = load(FILTER_PATH)
	copy.shader = filter
	page.blit_rect(rect,source,Color.WHITE,0,copy)
	var reduce := copy.duplicate() as ShaderMaterial
	reduce.set_shader_parameter("downsample",true)
	var input: Texture2D = page
	var level_size := extent
	var level := 0
	while level_size != Vector2i.ONE:
		level += 1
		level_size = (level_size / 2).max(Vector2i.ONE)
		var smaller := DrawableTexture2D.new()
		smaller.setup(level_size.x,level_size.y,DrawableTexture2D.DRAWABLE_FORMAT_RGBA8)
		smaller.blit_rect(Rect2i(Vector2i.ZERO,level_size),input,Color.WHITE,0,reduce)
		page.blit_rect(rect,smaller,Color.WHITE,level,copy)
		input = smaller
	return page
