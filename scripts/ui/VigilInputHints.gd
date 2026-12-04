extends RichTextLabel

const Atlas := preload("res://scripts/ui/AtlasUI.gd")
const CAPS := preload("res://assets/ui/vigil_keycaps.png")
const KEYS := ["J","E","F","G","H","I","O","R","T","B","M","W","A","S","D","Space","Enter","Shift","Esc","Tab","←","→","左键","右键","滚轮"]
static var _textures := {}
static var _pattern := RegEx.new()
var source := ""

static func cap_texture(key: String) -> AtlasTexture:
	if key == "空格": key = "Space"
	if not _textures.has(key):
		var tex := AtlasTexture.new()
		tex.atlas = CAPS
		var width := 46 if key.length() > 2 else 26
		tex.region = Rect2(KEYS.find(key)*108,0,width*2,50)
		tex.filter_clip = true
		_textures[key] = tex
	return _textures[key]

func configure(points: int, color: Color) -> void:
	fit_content = true
	scroll_active = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_theme_font_override("normal_font",Atlas.HEADER if points >= 16 else Atlas.BODY)
	add_theme_font_size_override("normal_font_size",points)
	add_theme_color_override("default_color",color)
	add_theme_constant_override("line_separation",3)
	if _pattern.get_pattern().is_empty():
		_pattern.compile("左键|右键|滚轮|空格|←|→|(?<![A-Za-z])(?:Space|Enter|Shift|Esc|Tab|[JEFGHIORTBMWASD])(?![A-Za-z])")

func set_hint(words: String, width: float) -> void:
	size.x = width
	if source != words:
		source = words
		clear()
		var offset := 0
		for token in _pattern.search_all(words):
			add_text(words.substr(offset,token.get_start()-offset))
			var key := token.get_string()
			var tex := cap_texture(key)
			add_image(tex,roundi(tex.region.size.x*.5),25,Color.WHITE,INLINE_ALIGNMENT_CENTER,Rect2(),key)
			offset = token.get_end()
		add_text(words.substr(offset))
	size.y = get_content_height()
