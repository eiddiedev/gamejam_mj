extends RefCounted

# A small brass wayfinding sign remains legible on pale bones, dark wood and snow.
# Each physical prop keeps its original material. Only eligible props receive the rim.
const LAYER := 1 << 11
const Rim := preload("res://scripts/valley/look/vigil_interaction.gdshader")
static var rim: ShaderMaterial
static var white_rim: ShaderMaterial
var outline: ShaderMaterial
static var cache_icon: Texture2D
static var site_icon: Texture2D
var glyph := Sprite3D.new()
var surfaces: Array[MeshInstance3D] = []
var highlighted := false

static func make_beam(tint: Color, height: float, base_radius: float) -> MeshInstance3D:
	var column := CylinderMesh.new()
	column.top_radius = base_radius * 0.19
	column.bottom_radius = base_radius
	column.height = height
	column.radial_segments = 10
	column.cap_top = false
	column.cap_bottom = false

	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(tint, 0.14)
	glow.emission_enabled = true
	glow.emission = tint
	glow.emission_energy_multiplier = 1.15
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED

	var beam := MeshInstance3D.new()
	beam.name = "ItemLightColumn"
	beam.mesh = column
	beam.material_override = glow
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position.y = height * 0.5
	return beam

func attach(root: Node3D, height: float, supply := false) -> void:
	if not rim:
		rim = ShaderMaterial.new()
		rim.shader = Rim
		white_rim = rim.duplicate()
		white_rim.set_shader_parameter("ink",Color.WHITE)
		cache_icon = preload("res://scripts/valley/look/salvage_mark.svg")
		site_icon = preload("res://scripts/valley/look/ruin_mark.svg")
	outline = white_rim if supply else rim
	for surface: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if not surface.mesh is QuadMesh:
			surfaces.append(surface)
	glyph.name = "SalvageMark" if supply else "RuinMark"
	glyph.texture = cache_icon if supply else site_icon
	glyph.pixel_size = .013
	glyph.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	glyph.shaded = false
	glyph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glyph.position.y = height
	glyph.layers = LAYER
	glyph.hide()
	root.add_child(glyph)

func show_at(enabled: bool, in_reach: bool, show_sign := true) -> void:
	glyph.visible = enabled and show_sign
	if enabled:
		glyph.scale = Vector3.ONE * (1.22 if in_reach else 1.)
	if highlighted == enabled:
		return
	highlighted = enabled
	for surface in surfaces:
		surface.material_overlay = outline if enabled else null
