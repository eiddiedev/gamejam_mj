extends ColorRect

const Atlas := preload("res://scripts/campaign/AtlasUI.gd")
const Enemy := preload("res://scripts/entities/EnemyController.gd")
const PLATES := preload("res://assets/ui/river_bestiary.webp")
const REGIONAL_PLATES := preload("res://assets/ui/river_boss_bestiary.webp")
var guide
var page: Panel
var folio: HBoxContainer
var portrait: TextureRect
var text_scroll: ScrollContainer
var bar: HBoxContainer

static func portrait_for(index: int) -> AtlasTexture:
	var regional := index >= Enemy.NAMES.size()
	var grid := Vector2i(3,1) if regional else Vector2i(4,2)
	var slot := index - Enemy.NAMES.size() if regional else (7 if index < 0 else index)
	var tile := AtlasTexture.new()
	tile.atlas = REGIONAL_PLATES if regional else PLATES
	var cell := tile.atlas.get_size() / Vector2(grid)
	tile.region = Rect2(Vector2(slot % grid.x, floori(float(slot) / grid.x)) * cell, cell)
	tile.filter_clip = true
	return tile

func open(book, index: int, review: bool) -> void:
	guide = book
	color = Color("#140f0c65")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page = Atlas.panel(self,Rect2(),Atlas.PANEL,Atlas.EDGE)
	page.clip_contents = true
	folio = HBoxContainer.new()
	page.add_child(folio)
	folio.add_theme_constant_override("separation",31)
	portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.texture = portrait_for(index)
	folio.add_child(portrait)
	text_scroll = ScrollContainer.new()
	text_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	text_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	folio.add_child(text_scroll)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation",13)
	text_scroll.add_child(text)
	line(text,"守夜手册   /   河谷异闻",15,Atlas.GOLD)
	var regional: Dictionary = guide.REGIONAL_PAGES.get(index,{})
	var title := "异闻手记尚空"
	if index >= 0:
		title = regional.title if not regional.is_empty() else Enemy.NAMES[index]
	line(text,title,36,Atlas.CREAM,true)
	var rule := HSeparator.new()
	var stroke := StyleBoxLine.new()
	stroke.color = Color("#be9d6c70")
	rule.add_theme_stylebox_override("separator",stroke)
	text.add_child(rule)
	if index < 0:
		line(text,"第一次在夜里遇见的敌人，会从这里开始留下记录。",19,Atlas.CREAM)
	else:
		var description: Array = regional.text if not regional.is_empty() else guide.ENTRIES[index]
		line(text,description[0],20,Atlas.CREAM)
		line(text,"应对",17,Atlas.GOLD,true)
		line(text,description[1],19,Atlas.CREAM)
	bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation",10)
	page.add_child(bar)
	if review and index >= 0:
		var known: Array[int] = guide.browsable_pages()
		if known.size()>1:
			command("上一篇",guide.turn.bind(known[posmod(known.find(index)-1,known.size())]),false)
			command("下一篇",guide.turn.bind(known[(known.find(index)+1)%known.size()]),false)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var close_text := "返回手册" if review else "记下，继续守夜"
	command("返回怪物志" if guide.reading_archive else close_text,guide.close_entry,true).grab_focus()
	resized.connect(layout)
	layout()

func line(parent: Control, words: String, points: int, ink: Color, heading := false) -> void:
	var label := Atlas.label(parent,words,Rect2(),points,ink,heading,heading)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_constant_override("line_spacing",5)

func command(words: String, callback: Callable, primary: bool) -> Button:
	var width := 176 if primary else 95
	var b := Atlas.button(bar,words,Rect2(0,0,width,43),callback,primary)
	b.custom_minimum_size = Vector2(width,43)
	return b

func layout() -> void:
	var extent := Vector2(minf(916,size.x-36),minf(508,size.y-48))
	page.size = extent
	page.position = ((size-extent)*.5).floor()
	portrait.custom_minimum_size.x = clampf(extent.x*.31,76.,278.)
	folio.position = Vector2(22,24)
	folio.size = extent-Vector2(48,108)
	bar.position = Vector2(25,extent.y-64)
	bar.size = Vector2(extent.x-50,42)
