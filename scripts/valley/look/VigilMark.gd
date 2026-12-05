extends RefCounted

# A small brass wayfinding sign remains legible on pale bones, dark wood and snow.
# Each physical prop keeps its original material. Only eligible props receive the rim.
const LAYER := 1 << 11
const Rim := preload("res://scripts/valley/look/vigil_interaction.gdshader")
static var white_rim: ShaderMaterial
static var _field_lighting := Vector4.ZERO
var outline: ShaderMaterial
static var cache_icon: Texture2D
static var site_icon: Texture2D
var glyph := Sprite3D.new()
var surfaces: Array[MeshInstance3D] = []
var highlighted := false

class PropOutline extends Node3D:
	var originals: Dictionary[MeshInstance3D, Material] = {}
	var material: ShaderMaterial

	func sync() -> void:
		for surface in originals:
			if is_instance_valid(surface):
				surface.material_overlay = material if is_visible_in_tree() else originals[surface]

static func prop_surfaces(root: Node3D) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if root is MeshInstance3D and root.mesh != null and not root.mesh is QuadMesh:
		meshes.append(root)
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and not mesh.mesh is QuadMesh:
			meshes.append(mesh)
	return meshes

static func mark_prop(target: Node3D, owner_node: Node3D) -> PropOutline:
	_prepare_materials()
	var mark := PropOutline.new()
	mark.name = "InteractableOutline"
	mark.material = white_rim
	for mesh in prop_surfaces(target):
		mark.originals[mesh] = mesh.material_overlay
	owner_node.add_child(mark)
	mark.visibility_changed.connect(mark.sync)
	mark.sync()
	return mark

static func _prepare_materials() -> void:
	if not white_rim:
		white_rim = ShaderMaterial.new()
		white_rim.shader = Rim
		white_rim.set_shader_parameter("ink",Color.WHITE)
		cache_icon = preload("res://scripts/valley/look/salvage_mark.svg")
		site_icon = preload("res://scripts/valley/look/ruin_mark.svg")

static func set_capture_hidden(hidden: bool) -> void:
	_prepare_materials()
	if white_rim:
		white_rim.set_shader_parameter("ink", Color(1.0, 1.0, 1.0, 0.0 if hidden else 1.0))

static func set_field_lighting(feet: Vector3, night: float, mist: float) -> void:
	var lighting := Vector4(feet.x, feet.z, night, mist) if night > 0.0 else Vector4.ZERO
	if lighting == _field_lighting:
		return
	_prepare_materials()
	_field_lighting = lighting
	white_rim.set_shader_parameter(&"field_lighting", lighting)

func attach(root: Node3D, height: float, supply := false) -> void:
	_prepare_materials()
	outline = white_rim
	surfaces = prop_surfaces(root)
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
