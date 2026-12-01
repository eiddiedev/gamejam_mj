extends SubViewport

## Render the same patch of landscape with only the actual sightline blockers
## omitted. Unselected props, other instances in a batch and the actor still draw.
const PRIMARY_ONLY := 1 << 16
const REAR_LAYERS := [1 << 17, 1 << 15]
const PLATE_LAYERS := [1 << 18, 1 << 14]
const PAPER_LAYER := 1 << 19
const CAPTURE_LAYERS := (1 << 17) | (1 << 15) | (1 << 18) | (1 << 14)
const SPAN := 7.4
const REAR_FAR := 62.0
const PICK_PERIOD := 1.0/30.0
const MISS_GRACE := .12
const FADE_IN := .14
const FADE_OUT := .19

var picker := preload("res://scripts/valley/ValleyBlockerPicker.gd").new()
var composite: ShaderMaterial
var stage: Node3D
var field: Camera3D
var actor: Node3D
var fixture_point := Vector3.INF
var focus_feet := Vector3.ZERO
var watching := false
var pick_elapsed := 0.
var clock := 0.
var last_hits := {}
var wanted := {}
var saved_layers := {}

# The second plate runs only during a change between two blocked views.
# Each retains its own blocker set while both cameras follow the live frame.
var views: Array[SubViewport] = []
var cameras: Array[Camera3D] = []
var selections: Array[Dictionary] = [{}, {}]
var copies: Array[Dictionary] = [{}, {}]
var current := 0
var transitioning := false
var progress := 0.

func setup(level: Node3D, field_camera: Camera3D, figure: Node3D, material: ShaderMaterial) -> void:
	name = "WalkerOcclusionView"
	stage = level
	field = field_camera
	actor = figure
	composite = material
	picker.prepare(stage)
	field.cull_mask &= ~CAPTURE_LAYERS
	var lighting: Environment = stage.get_world_3d().environment.duplicate()
	lighting.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	lighting.tonemap_exposure = 1.
	views.assign([self,SubViewport.new()])
	add_child(views[1])
	for slot in views.size():
		_setup_plate(slot,lighting)
	composite.set_shader_parameter("reveal_span",SPAN)
	composite.set_shader_parameter("reveal_eye_depth",Vector2(REAR_FAR,REAR_FAR-field.near))

func _setup_plate(slot: int, lighting: Environment) -> void:
	var viewport := views[slot]
	viewport.size = Vector2i(512,256)
	viewport.world_3d = stage.get_world_3d()
	viewport.use_hdr_2d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.handle_input_locally = false
	viewport.gui_disable_input = true
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = SPAN
	camera.near = field.near
	camera.far = REAR_FAR
	camera.cull_mask = (field.cull_mask & ~(PRIMARY_ONLY | PAPER_LAYER)) | REAR_LAYERS[slot] | PLATE_LAYERS[slot]
	camera.environment = lighting
	viewport.add_child(camera)
	camera.make_current()
	cameras.append(camera)

	var packing := ShaderMaterial.new()
	packing.shader = preload("res://scripts/valley/look/occlusion_plate.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2(2,2)
	quad.material = packing
	var plate := MeshInstance3D.new()
	plate.mesh = quad
	plate.layers = PLATE_LAYERS[slot]
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plate.ignore_occlusion_culling = true
	plate.position.z = -2.0
	camera.add_child(plate)

func follow(camera: Camera3D, feet: Vector3, enabled: bool, _delta: float) -> void:
	if not composite:
		return
	var jumped := focus_feet.distance_squared_to(feet) > 4.
	focus_feet = feet
	if (not enabled and watching) or jumped:
		_reset()
	if not enabled:
		watching = false
		return
	var started := not watching or jumped
	watching = true
	if started:
		_pick()
	if not selections[current].is_empty() or transitioning:
		_align(camera)

func _process(delta: float) -> void:
	if not watching:
		return
	clock += delta
	pick_elapsed += delta
	if pick_elapsed >= PICK_PERIOD:
		_pick()
	if transitioning:
		var next := 1-current
		if wanted == selections[current]:
			# Retracing a step resumes the same blend in reverse without a jump.
			current = next
			next = 1-current
			progress = 1.-progress
			_bind_transition(current,next)
		var duration := FADE_OUT if selections[next].is_empty() else FADE_IN
		progress = minf(1.,progress+delta/duration)
		composite.set_shader_parameter("reveal_blend",smoothstep(0.,1.,progress))
		if progress >= 1.:
			_set_selection(current,{})
			current = next
			transitioning = false
			_bind_transition(current,current)
			if selections[current].is_empty():
				composite.set_shader_parameter("reveal_rect",Vector4.ZERO)
	_try_transition()

func _pick() -> void:
	pick_elapsed = 0.
	var hits := picker.pick(stage,field,focus_feet,actor,CAPTURE_LAYERS | PAPER_LAYER,fixture_point)
	for geometry: GeometryInstance3D in hits:
		var id := geometry.get_instance_id()
		var pieces: Dictionary = last_hits.get(id,{})
		for piece: int in hits[geometry]:
			pieces[piece] = clock+MISS_GRACE
		last_hits[id] = pieces
	wanted = {}
	for id: int in last_hits.keys():
		var geometry := instance_from_id(id) as GeometryInstance3D if is_instance_id_valid(id) else null
		if not geometry or not geometry.is_visible_in_tree():
			last_hits.erase(id)
			continue
		var pieces: Dictionary = last_hits[id]
		for piece: int in pieces.keys():
			if pieces[piece] <= clock:
				pieces.erase(piece)
		if pieces.is_empty():
			last_hits.erase(id)
		else:
			var indices := pieces.keys()
			indices.sort()
			wanted[id] = indices

func _try_transition() -> void:
	if transitioning or wanted == selections[current]:
		return
	var next := 1-current
	_set_selection(next,wanted)
	_bind_transition(current,next)
	_align(field)
	transitioning = true
	progress = 0.

func _bind_transition(from: int, to: int) -> void:
	composite.set_shader_parameter("prior_occlusion_plate",views[from].get_texture())
	composite.set_shader_parameter("occlusion_plate",views[to].get_texture())
	composite.set_shader_parameter("prior_has_blockers",not selections[from].is_empty())
	composite.set_shader_parameter("next_has_blockers",not selections[to].is_empty())
	composite.set_shader_parameter("reveal_blend",1. if from == to else 0.)

func _reset() -> void:
	last_hits.clear()
	wanted = {}
	transitioning = false
	_set_selection(0,{})
	_set_selection(1,{})
	composite.set_shader_parameter("reveal_rect",Vector4.ZERO)

func _align(camera: Camera3D) -> void:
	var center := focus_feet + Vector3.UP*.96
	var axis := camera.global_basis
	var distance := (camera.global_position-center).dot(axis.z)
	for capture_camera in cameras:
		capture_camera.global_transform = Transform3D(axis,center + axis.z*distance)
	var corner := (axis.x - axis.y) * (SPAN * .5)
	var extent := camera.get_viewport().get_visible_rect().size
	var first := camera.unproject_position(center-corner) / extent
	var last := camera.unproject_position(center+corner) / extent
	composite.set_shader_parameter("reveal_rect",Vector4(first.x,first.y,last.x-first.x,last.y-first.y))
	composite.set_shader_parameter("reveal_feet",focus_feet)
	var local_focus := Vector3.ZERO
	if fixture_point.is_finite():
		var offset := fixture_point-center
		var reach := Vector2(offset.x,offset.z).length()
		local_focus = Vector3(offset.dot(axis.x),-offset.dot(axis.y),1.-smoothstep(1.65,2.5,reach))
	composite.set_shader_parameter("reveal_fixture",local_focus)

func _set_selection(slot: int, wanted_in_view: Dictionary) -> void:
	var changed := selections[slot].keys()
	for id: int in copies[slot]:
		for copy_id: int in copies[slot][id]:
			if is_instance_id_valid(copy_id):
				var helper := instance_from_id(copy_id) as GeometryInstance3D
				helper.hide()
				helper.queue_free()
	copies[slot].clear()
	selections[slot] = wanted_in_view
	for id: int in wanted_in_view:
		var source := instance_from_id(id) as GeometryInstance3D if is_instance_id_valid(id) else null
		if not source:
			continue
		if not saved_layers.has(id):
			saved_layers[id] = source.layers
		var helpers: Array[int] = []
		if source.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			var shadow := _rear_copy(source,REAR_LAYERS[slot])
			shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			helpers.append(shadow.get_instance_id())
		if source is MultiMeshInstance3D:
			var remaining := _unselected_instances(source.multimesh,wanted_in_view[id])
			if remaining:
				var neighbours := _rear_copy(source,REAR_LAYERS[slot]) as MultiMeshInstance3D
				neighbours.multimesh = remaining
				neighbours.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				helpers.append(neighbours.get_instance_id())
		copies[slot][id] = helpers
		if id not in changed:
			changed.append(id)
	for id: int in changed:
		_sync_layers(id)
	views[slot].render_target_update_mode = SubViewport.UPDATE_DISABLED if wanted_in_view.is_empty() else SubViewport.UPDATE_ALWAYS

func _sync_layers(id: int) -> void:
	var source := instance_from_id(id) as GeometryInstance3D if is_instance_id_valid(id) else null
	if not source:
		saved_layers.erase(id)
	elif not selections[0].has(id) and not selections[1].has(id):
		source.layers = saved_layers[id]
		saved_layers.erase(id)
	else:
		var layers := PRIMARY_ONLY
		for slot in selections.size():
			if not selections[slot].has(id):
				layers |= REAR_LAYERS[slot]
		source.layers = layers

func _rear_copy(source: GeometryInstance3D, layer: int) -> GeometryInstance3D:
	var copy: GeometryInstance3D
	if source is MultiMeshInstance3D:
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = source.multimesh
		copy = batch
	else:
		var surface := MeshInstance3D.new()
		surface.mesh = source.mesh
		for i in source.get_surface_override_material_count():
			surface.set_surface_override_material(i,source.get_surface_override_material(i))
		copy = surface
	copy.material_override = source.material_override
	copy.layers = layer
	copy.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	copy.set_meta("valley_occlusion_helper",true)
	source.add_child(copy)
	return copy

func _unselected_instances(batch: MultiMesh, removed: Array) -> MultiMesh:
	var count := batch.instance_count if batch.visible_instance_count < 0 else batch.visible_instance_count
	if count == removed.size():
		return null
	var keep := MultiMesh.new()
	keep.transform_format = batch.transform_format
	keep.use_colors = batch.use_colors
	keep.use_custom_data = batch.use_custom_data
	keep.mesh = batch.mesh
	keep.instance_count = count-removed.size()
	var dst := 0
	for i in count:
		if i in removed:
			continue
		keep.set_instance_transform(dst,batch.get_instance_transform(i))
		if batch.use_colors:
			keep.set_instance_color(dst,batch.get_instance_color(i))
		if batch.use_custom_data:
			keep.set_instance_custom_data(dst,batch.get_instance_custom_data(i))
		dst += 1
	return keep
