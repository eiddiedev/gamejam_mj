extends SubViewport

## Render the same patch of landscape with only the actual sightline blockers
## omitted. Unselected props, other instances in a batch and the actor still draw.
const BuildBudget := preload("res://scripts/valley/VigilBuildBudget.gd")
const PRIMARY_ONLY := 1 << 16
const REAR_LAYERS := [1 << 17, 1 << 15]
const PLATE_LAYERS := [1 << 18, 1 << 14]
const PAPER_LAYER := 1 << 19
const CAPTURE_LAYERS := (1 << 17) | (1 << 15) | (1 << 18) | (1 << 14)
const SPAN := 7.4
# Keep the existing 256 / 7.4 texels per metre. The shader only samples a
# 2.7 m ground disk, a 1.34 m body disk and (optionally) a 1.05 m fixture.
const FULL_PIXELS := 256
const WALK_PIXELS := 192
const WALK_SPAN := SPAN * WALK_PIXELS / FULL_PIXELS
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
var terrain_paints: Array[ShaderMaterial] = []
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
var shadow_helpers := {}
var selected_buffers: Array[Dictionary] = [{},{}]
var plate_dirty := [true, true]
var pose_dirty := false
var time_shaders: Dictionary[Shader,bool] = {}
var uniform_names := {}
var previous_content: Array = []
var aligned_inputs: Array = []
var sun_lights: Array[Node] = []
var current := 0
var transitioning := false
var progress := 0.

func setup(level: Node3D, field_camera: Camera3D, figure: Node3D, material: ShaderMaterial, budget: BuildBudget = null) -> void:
	name = "WalkerOcclusionView"
	stage = level
	field = field_camera
	actor = figure
	composite = material
	# The baked terrain tiles usually share one paint, including its plant-bed map.
	for tile: MeshInstance3D in stage.get_node("RiverValleyTerrain").find_children("*","MeshInstance3D",true,false):
		var paint := tile.material_override as ShaderMaterial
		if paint and paint.shader == preload("res://scripts/valley/look/valley_ground.gdshader") and not terrain_paints.has(paint):
			terrain_paints.append(paint)
	await picker.prepare(stage,budget)
	sun_lights = stage.find_children("*","DirectionalLight3D",true,false)
	var skeleton := actor.find_child("*Skeleton*",true,false) as Skeleton3D
	if skeleton:
		skeleton.skeleton_updated.connect(_on_pose_updated)
	RenderingServer.frame_pre_draw.connect(_submit_plates)
	field.cull_mask &= ~CAPTURE_LAYERS
	var lighting: Environment = stage.get_world_3d().environment.duplicate()
	lighting.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	lighting.tonemap_exposure = 1.
	views.assign([self,SubViewport.new()])
	add_child(views[1])
	for slot in views.size():
		_setup_plate(slot,lighting)
	composite.set_shader_parameter("reveal_span",WALK_SPAN)
	composite.set_shader_parameter("reveal_eye_depth",Vector2(REAR_FAR,REAR_FAR-field.near))

func _on_pose_updated() -> void:
	pose_dirty = true

# A fade is a main-camera uniform. Reuse both textures between input changes,
# including during a fade, and never submit a plate at zero blend weight.
func _submit_plates() -> void:
	if not watching or (selections[0].is_empty() and selections[1].is_empty()):
		return
	if stage.get_viewport().disable_3d:
		plate_dirty.assign([true,true])
		return
	_refresh_selected_sources()
	var changed := pose_dirty
	pose_dirty = false
	if changed:
		previous_content.clear()
	else:
		# No skeleton update (e.g. paused pose). Props, materials and lighting
		# can still move independently of the walker.
		var content := _capture_content()
		changed = content != previous_content
		previous_content = content
	for slot in views.size():
		if changed: plate_dirty[slot] = true
		if selections[slot].is_empty() or (transitioning and slot != current and progress == 0.):
			continue
		if plate_dirty[slot]:
			views[slot].render_target_update_mode = SubViewport.UPDATE_ONCE
			plate_dirty[slot] = false

func _capture_content() -> Array:
	var camera := cameras[0]
	var half := camera.size * .5
	var bounds := camera.global_transform * AABB(Vector3(-half*2.,-half,-camera.far),Vector3(half*4.,half*2.,camera.far))
	var state: Array = []
	var seen_materials := {}
	_watch_resource(camera.environment)
	# A directional caster outside the camera can still shade this patch.
	for light: DirectionalLight3D in sun_lights:
		if light.is_visible_in_tree() and light.shadow_enabled:
			var upstream := bounds
			upstream.position += light.global_basis.z * light.directional_shadow_max_distance
			bounds = bounds.merge(upstream)
	var ids := RenderingServer.instances_cull_aabb(bounds,stage.get_world_3d().scenario)
	ids.sort()
	for id in ids:
		var visual := instance_from_id(id) as VisualInstance3D
		if not visual or not visual.is_visible_in_tree(): continue
		if (visual.layers & (PAPER_LAYER | PLATE_LAYERS[0] | PLATE_LAYERS[1])) != 0: continue
		if visual is Light3D:
			_append_light(state,visual)
		elif visual is GeometryInstance3D:
			state.append_array([id,visual.global_transform,visual.layers,visual.cast_shadow,visual.transparency])
			if visual is MeshInstance3D and visual.mesh:
				var mesh: Mesh = visual.mesh
				state.append(mesh.get_rid())
				_watch_resource(mesh)
				if mesh is ImmediateMesh and mesh.get_surface_count() > 0 and visual.can_process():
					state.append(Engine.get_process_frames())
				for i in mesh.get_surface_count():
					_append_material(state,seen_materials,visual,visual.get_active_material(i))
			elif visual is MultiMeshInstance3D and visual.multimesh:
				var batch: MultiMesh = visual.multimesh
				state.append_array([batch.get_rid(),batch.visible_instance_count])
				_watch_resource(batch)
				if batch.mesh:
					for i in batch.mesh.get_surface_count():
						_append_material(state,seen_materials,visual,visual.material_override if visual.material_override else batch.mesh.surface_get_material(i))
				if batch.resource_path.is_empty() and not visual.has_meta("valley_occlusion_helper"):
					# Instance transforms, colours and custom data bypass Resource.changed.
					state.append(batch.buffer)
			elif (visual is GPUParticles3D or visual is CPUParticles3D) and visual.can_process():
				state.append(Engine.get_process_frames())
	for light in sun_lights:
		if is_instance_valid(light) and light.is_visible_in_tree():
			_append_light(state,light)
	return state

func _watch_resource(resource: Resource) -> void:
	if not resource.changed.is_connected(_on_pose_updated):
		resource.changed.connect(_on_pose_updated,CONNECT_ONE_SHOT)

func _append_material(state: Array, seen: Dictionary, visual: GeometryInstance3D, material: Material) -> void:
	if not material: return
	state.append(material.get_rid())
	if material is ShaderMaterial and material.shader == preload("res://scripts/valley/relics/lithified_bone.gdshader"):
		state.append(visual.get_instance_shader_parameter("bone_echo"))
	if seen.has(material): return
	seen[material] = true
	_watch_resource(material)
	if material is BaseMaterial3D:
		state.append_array([material.albedo_color,material.emission,material.emission_energy_multiplier,material.transparency])
	elif material is ShaderMaterial and material.shader:
		var shader: Shader = material.shader
		if not uniform_names.has(shader):
			var names: Array[StringName] = []
			for uniform in shader.get_shader_uniform_list():
				if not (int(uniform.usage) & PROPERTY_USAGE_GROUP): names.append(uniform.name)
			uniform_names[shader] = names
		for parameter: StringName in uniform_names[shader]:
			state.append(material.get_shader_parameter(parameter))
		if not time_shaders.has(shader):
			# The plate reads the opaque screen copy. The river and fire run in
			# the transparent pass after that copy. Both have animated TIME.
			time_shaders[shader] = shader.code.contains("TIME") and shader not in [
				preload("res://scripts/valley/crossings/river.gdshader"),preload("res://scripts/valley/look/ember_fire.gdshader")]
		if time_shaders[shader]: state.append(Engine.get_process_frames())

func _append_light(state: Array, light: Light3D) -> void:
	state.append_array([light.get_instance_id(),light.global_transform,light.light_color,light.light_energy,
		light.shadow_enabled,light.light_cull_mask,light.shadow_opacity,light.shadow_bias,light.light_specular])
	if light is SpotLight3D:
		state.append_array([light.spot_range,light.spot_angle,light.spot_attenuation])
	elif light is OmniLight3D:
		state.append_array([light.omni_range,light.omni_attenuation])

func _setup_plate(slot: int, lighting: Environment) -> void:
	var viewport := views[slot]
	viewport.size = Vector2i(2*WALK_PIXELS,WALK_PIXELS)
	# The largest reveal is only 256 pixels across. Each live plate owns its
	# own local-light shadows, including both plates during a crossfade.
	viewport.positional_shadow_atlas_size = 2 * FULL_PIXELS
	viewport.world_3d = stage.get_world_3d()
	viewport.use_hdr_2d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.handle_input_locally = false
	viewport.gui_disable_input = true
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = WALK_SPAN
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
	if enabled or watching:
		var body := Vector4(feet.x, feet.y + .92, feet.z, float(enabled))
		var poi := Vector4.ZERO
		if enabled and fixture_point.is_finite():
			poi = Vector4(fixture_point.x, fixture_point.y, fixture_point.z, 1.)
		for paint in terrain_paints:
			paint.set_shader_parameter("sight_body", body)
			paint.set_shader_parameter("sight_object", poi)
			paint.set_shader_parameter("sight_eye", camera.global_basis.z)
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
				aligned_inputs.clear()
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
	aligned_inputs.clear()
	previous_content.clear()
	last_hits.clear()
	wanted = {}
	transitioning = false
	_set_selection(0,{})
	_set_selection(1,{})
	composite.set_shader_parameter("reveal_rect",Vector4.ZERO)

func _align(camera: Camera3D) -> void:
	var extent := camera.get_viewport().get_visible_rect().size
	var inputs := [camera.global_transform,camera.size,extent,focus_feet,fixture_point]
	if inputs == aligned_inputs: return
	aligned_inputs = inputs
	var center := focus_feet + Vector3.UP*.96
	var axis := camera.global_basis
	var distance := (camera.global_position-center).dot(axis.z)
	var placement := Transform3D(axis,center + axis.z*distance)
	if cameras[0].global_transform != placement:
		for capture_camera in cameras:
			capture_camera.global_transform = placement
		plate_dirty.assign([true,true])
	# Project the ground disk onto both camera axes, including its offset
	# below the centre of the capture. Leave the shader edge guard intact.
	var reach_x := .96*absf(axis.x.y) + 2.7*Vector2(axis.x.x,axis.x.z).length()
	var reach_y := .96*absf(axis.y.y) + 2.7*Vector2(axis.y.x,axis.y.z).length()
	var local_focus := Vector3.ZERO
	if fixture_point.is_finite():
		var offset := fixture_point-center
		var reach := Vector2(offset.x,offset.z).length()
		local_focus = Vector3(offset.dot(axis.x),-offset.dot(axis.y),1.-smoothstep(6.0,7.5,reach))
		if local_focus.z > 0.:
			reach_x = maxf(reach_x,absf(local_focus.x)+1.05)
			reach_y = maxf(reach_y,absf(local_focus.y)+1.05)
	var reach_needed := maxf(reach_x,reach_y)
	var pixels := WALK_PIXELS if reach_needed < WALK_SPAN*.49 else FULL_PIXELS
	if reach_needed > SPAN*.49:
		pixels = mini(640, ceili(reach_needed / (.49 * SPAN) * FULL_PIXELS / 32.) * 32)
	var span := SPAN * pixels / FULL_PIXELS
	if cameras[0].size != span:
		for slot in views.size():
			cameras[slot].size = span
			views[slot].size = Vector2i(2*pixels,pixels)
		composite.set_shader_parameter("reveal_span",span)
		plate_dirty.assign([true,true])
	var corner := (axis.x - axis.y) * (span * .5)
	var first := camera.unproject_position(center-corner) / extent
	var last := camera.unproject_position(center+corner) / extent
	composite.set_shader_parameter("reveal_rect",Vector4(first.x,first.y,last.x-first.x,last.y-first.y))
	composite.set_shader_parameter("reveal_feet",focus_feet)
	composite.set_shader_parameter("reveal_fixture",local_focus)

func _set_selection(slot: int, wanted_in_view: Dictionary) -> void:
	var previous := selections[slot]
	if previous == wanted_in_view: return
	selections[slot] = wanted_in_view
	plate_dirty[slot] = true
	if wanted_in_view.is_empty():
		views[slot].render_target_update_mode = SubViewport.UPDATE_DISABLED
	var changed := previous.keys()
	for id: int in wanted_in_view:
		if not previous.has(id): changed.append(id)
	for id: int in changed:
		if previous.get(id) == wanted_in_view.get(id): continue
		selected_buffers[slot].erase(id)
		if copies[slot].has(id):
			_discard_helper(copies[slot][id])
			copies[slot].erase(id)
		var source := instance_from_id(id) as GeometryInstance3D if is_instance_id_valid(id) else null
		if not source:
			saved_layers.erase(id)
			shadow_helpers.erase(id)
			continue
		if not saved_layers.has(id): saved_layers[id] = source.layers
		if source is MultiMeshInstance3D and source.multimesh and wanted_in_view.has(id):
			_make_neighbours(source,slot)
		_sync_layers(source,id)

func _make_neighbours(source: MultiMeshInstance3D, slot: int) -> void:
	var id := source.get_instance_id()
	var batch := source.multimesh
	selected_buffers[slot][id] = [batch,batch.mesh,batch.visible_instance_count,batch.buffer]
	var remaining := _unselected_instances(batch,selections[slot][id])
	if remaining:
		var neighbours := _rear_copy(source,REAR_LAYERS[slot]) as MultiMeshInstance3D
		neighbours.multimesh = remaining
		neighbours.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copies[slot][id] = neighbours.get_instance_id()

func _refresh_selected_sources() -> void:
	for id: int in saved_layers:
		if not is_instance_id_valid(id): continue
		var source := instance_from_id(id) as GeometryInstance3D
		var casts := source.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if casts != shadow_helpers.has(id):
			_sync_layers(source,id)
			plate_dirty.assign([true,true])
		if source is MultiMeshInstance3D:
			var batch: MultiMesh = source.multimesh
			var state := [batch,batch.mesh,batch.visible_instance_count,batch.buffer] if batch else []
			for slot in selections.size():
				if not selections[slot].has(id) or state == selected_buffers[slot].get(id): continue
				if shadow_helpers.has(id): instance_from_id(shadow_helpers[id]).multimesh = batch
				if copies[slot].has(id):
					_discard_helper(copies[slot][id])
					copies[slot].erase(id)
				if batch: _make_neighbours(source,slot)
				else: selected_buffers[slot][id] = []
				plate_dirty[slot] = true

func _discard_helper(id: int) -> void:
	if is_instance_id_valid(id):
		var helper := instance_from_id(id) as GeometryInstance3D
		helper.hide()
		helper.queue_free()

func _sync_layers(source: GeometryInstance3D, id: int) -> void:
	var hidden_layers := 0
	for slot in selections.size():
		if selections[slot].has(id): hidden_layers |= REAR_LAYERS[slot]
	if hidden_layers == 0:
		source.layers = saved_layers[id]
		saved_layers.erase(id)
	else:
		source.layers = PRIMARY_ONLY | ((REAR_LAYERS[0] | REAR_LAYERS[1]) & ~hidden_layers)
	# One caster covers exactly the cameras in which the original is hidden.
	if hidden_layers and source.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		if shadow_helpers.has(id):
			instance_from_id(shadow_helpers[id]).layers = hidden_layers
		else:
			var shadow := _rear_copy(source,hidden_layers)
			shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			shadow_helpers[id] = shadow.get_instance_id()
	elif shadow_helpers.has(id):
		_discard_helper(shadow_helpers[id])
		shadow_helpers.erase(id)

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
	var removed_count := removed.bsearch(count) # Sorted indices can outlive a visible-count change during the fade.
	if count == removed_count:
		return null
	var keep := MultiMesh.new()
	keep.transform_format = batch.transform_format
	keep.use_colors = batch.use_colors
	keep.use_custom_data = batch.use_custom_data
	keep.mesh = batch.mesh
	keep.instance_count = count-removed_count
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
