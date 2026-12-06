extends SubViewport

# One small offscreen view, rendered only on request. The coin and the real
# camera never see the samples. Use the field's attachment formats and shaders.
const MapTexture := preload("res://scripts/valley/ValleyMapTexture.gd")
const CombatArtVFX := preload("res://scripts/valley/look/VigilCombatArtVFX.gd")
const SUBMIT_USEC := 1500
var filter_requested := false
var lens := Camera3D.new()
var seen := {}
var batch_limit := 2

func begin_renderer_setup() -> void:
	# Discover render features before attaching thousands of real surfaces:
	# Forward+ rebuilds every registered surface when a new attachment appears.
	_setup_lens()
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	msaa_3d = Viewport.MSAA_DISABLED if forward else get_window().msaa_3d
	use_taa = forward
	await _draw_batch()
	# The startup script resolves campaign scripts while the renderer prepares the filter.
	filter_requested = ResourceLoader.load_threaded_request(MapTexture.FILTER_PATH,"Shader") == OK

func _setup_lens() -> void:
	size = Vector2i(96,64)
	gui_disable_input = true
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.size = 4.
	lens.position.z = 4.
	add_child(lens)
	lens.make_current()

func finish_renderer_setup() -> void:
	var path := MapTexture.FILTER_PATH
	if filter_requested:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			MapTexture.filter = ResourceLoader.load_threaded_get(path)
	var patch := ImageTexture.create_from_image(Image.create_empty(2,2,false,Image.FORMAT_RGBA8))
	MapTexture.snapshot(patch,Vector2i(2,2))

func prepare_encounter(stage: Node3D) -> void:
	_setup_lens()
	await prepare(stage, true)
	queue_free()

func prepare(stage: Node3D, combat_only := false) -> void:
	await RenderingServer.frame_post_draw
	var main: Viewport = stage.get_viewport()
	# FSR2 writes a fixed mip of its luminance pyramid. Even at the field's
	# lowest render scale (0.5), give the private view enough source texels.
	if main.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2:
		size = Vector2i(512,320)
	msaa_3d = main.msaa_3d
	use_taa = main.use_taa
	scaling_3d_mode = main.scaling_3d_mode
	scaling_3d_scale = main.scaling_3d_scale
	var field: Camera3D = stage.camera
	lens.global_transform = field.global_transform
	lens.size = field.size
	lens.near = field.near
	lens.far = field.far
	world_3d.environment = stage.get_world_3d().environment
	var look = stage.campaign.lighting
	# Duplicate only light nodes. Their real visibility, camp clock, AI and
	# effect emitters stay under the normal gameplay owner.
	var night_lights: Array[Light3D] = []
	for original: Light3D in [look.primary,look.fill,look.lantern,look.hearth]:
		var lamp := original.duplicate(0) as Light3D
		add_child(lamp)
		lamp.global_basis = original.global_basis
		lamp.visible = lamp is DirectionalLight3D
		if not lamp.visible:
			night_lights.append(lamp)
			lamp.global_position = stage.walker.global_position + Vector3.UP * 2.
	# Activate the same screen/normal attachments as the field before adding
	# scenery in batches. Keep a separate packing pass for the rear HDR view.
	var post: MeshInstance3D = field.get_node("IllustratedLandscape")
	var sheet := _sample(post.mesh,post.material_override)
	sheet.cast_shadow = post.cast_shadow
	sheet.global_position = lens.global_position - lens.global_basis.z * 2.
	sheet.ignore_occlusion_culling = true
	if combat_only:
		for light in night_lights: light.show()
		await _combat_samples(stage,look)
		return
	var ids := RenderingServer.instances_cull_convex(field.get_frustum(),stage.get_world_3d().scenario)
	var batch_size := 0
	var start := Time.get_ticks_usec()
	for id in ids:
		var source := instance_from_id(id) as GeometryInstance3D
		if source and (source.layers & field.cull_mask) != 0 and source.is_visible_in_tree() and source != post:
			if _include_source(source):
				batch_size += 1
		if batch_size >= batch_limit or Time.get_ticks_usec()-start >= SUBMIT_USEC:
			await _draw_batch()
			batch_size = 0
			start = Time.get_ticks_usec()
	await _draw_batch()
	for light in night_lights:
		light.show()
		await _draw_batch()
	await _combat_samples(stage,look)
	sheet.hide()
	# The rear camera packs depth and colour into a non-temporal HDR target.
	use_hdr_2d = stage.occlusion_view.use_hdr_2d
	msaa_3d = stage.occlusion_view.msaa_3d
	use_taa = false
	scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	scaling_3d_scale = 1.
	var rear: Camera3D = stage.occlusion_view.cameras[0]
	lens.environment = rear.environment
	var original_plate: MeshInstance3D = rear.get_child(0)
	var plate := _sample(original_plate.mesh,original_plate.material_override)
	plate.cast_shadow = original_plate.cast_shadow
	plate.transform = sheet.transform
	plate.ignore_occlusion_culling = true
	await _draw_batch()

func _include_source(source: GeometryInstance3D) -> bool:
	var mesh: Mesh
	var instanced := source is MultiMeshInstance3D
	if instanced and source.multimesh: mesh = source.multimesh.mesh
	elif source is MeshInstance3D: mesh = source.mesh
	if not mesh or mesh.get_surface_count() == 0: return false
	var key := [instanced,source.cast_shadow,source.material_overlay,source is MeshInstance3D and source.skin != null]
	if instanced:
		key.append_array([source.multimesh.use_colors,source.multimesh.use_custom_data])
	for i in mesh.get_surface_count():
		var material: Material = source.get_active_material(i) if source is MeshInstance3D else source.material_override
		if not material: material = mesh.surface_get_material(i)
		key.append(material.shader if material is ShaderMaterial else material)
		if mesh is ArrayMesh:
			key.append_array([mesh.surface_get_format(i),mesh.surface_get_primitive_type(i)])
		else:
			key.append(mesh.get_class())
	if seen.has(key): return false
	seen[key] = true
	var sample: GeometryInstance3D
	if instanced:
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = source.multimesh
		sample = batch
	else:
		var part := MeshInstance3D.new()
		part.mesh = mesh
		for i in mesh.get_surface_count():
			part.set_surface_override_material(i,source.get_surface_override_material(i))
		sample = part
	sample.material_override = source.material_override
	sample.material_overlay = source.material_overlay
	sample.cast_shadow = source.cast_shadow
	add_child(sample)
	sample.global_transform = source.global_transform
	return true

func _combat_samples(stage: Node3D, look: Node3D) -> void:
	var at: Vector3 = stage.walker.global_position + Vector3.UP
	for source: MultiMesh in [look.marks.elements.flames,look.marks.elements.plates]:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = source.mesh
		batch.instance_count = 1
		batch.set_instance_transform(0,Transform3D.IDENTITY)
		batch.set_instance_custom_data(0,Color(.5,.75,.5,.75))
		var sample := MultiMeshInstance3D.new()
		sample.multimesh = batch
		sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sample)
		sample.global_position = at
	var figures = look.figures
	for kind in 4:
		figures.prepare_enemy_kind(kind)
		var rig: Dictionary = figures.enemy_templates[kind]
		var part: MeshInstance3D = rig.root.find_children("*","MeshInstance3D",true,false)[0]
		var paint: Material = part.material_override
		if kind == figures.Enemy.SHADE:
			paint = paint.duplicate()
			paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			if figures.enemy_edge != null:
				paint.next_pass = figures.enemy_edge
		var figure := _sample(part.mesh,paint)
		figure.global_position = stage.walker.global_position + Vector3.UP
		await _draw_batch()
	var frost_rig: Dictionary = figures.enemy_templates[0]
	var frost_part: MeshInstance3D = frost_rig.root.find_children("*","MeshInstance3D",true,false)[0]
	var frost_paint: Material = frost_part.material_override.duplicate()
	frost_paint.albedo_texture = figures.FROST_VEINS
	_sample(frost_part.mesh, frost_paint).global_position = at
	var impact = look.impact
	for paint: Material in [impact.warm_materials[0],impact.chalk_materials[0],impact.curse_pigment,impact.remains_materials[0]]:
		var chip := _sample(impact.fragments[0].body.mesh,paint)
		chip.global_position = stage.walker.global_position + Vector3.UP
	await _draw_batch()
	var crescent := ImmediateMesh.new()
	crescent.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for vi in 4:
		crescent.surface_set_color(Color.WHITE)
		crescent.surface_set_uv(Vector2(float(vi / 2), float(vi % 2)))
		crescent.surface_add_vertex(Vector3(float(vi / 2) * 0.4, 0.0, float(vi % 2) * 0.4))
	crescent.surface_end()
	var crescent_sample := _sample(crescent, look.marks.blade_material)
	crescent_sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crescent_sample.global_position = at
	var rune_batch := MultiMesh.new()
	rune_batch.transform_format = MultiMesh.TRANSFORM_3D
	rune_batch.use_custom_data = true
	rune_batch.mesh = look.orbit.ink.mesh
	rune_batch.instance_count = 1
	rune_batch.set_instance_transform(0, Transform3D.IDENTITY)
	rune_batch.set_instance_custom_data(0, Color(0.5, 0.5, 0.5, 1.0))
	var rune_view := MultiMeshInstance3D.new()
	rune_view.multimesh = rune_batch
	rune_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rune_view)
	rune_view.global_position = at
	if not look.orbit.rings.is_empty():
		var ring_sample := _sample(look.orbit.rings[0].mesh, null)
		ring_sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_sample.global_position = at
	if not look.marks.flints.is_empty():
		for child in look.marks.flints[0].find_children("*", "MeshInstance3D", true, false):
			var fm := child as MeshInstance3D
			if fm and fm.mesh:
				var f_mat := fm.material_override if fm.material_override else fm.get_active_material(0)
				var f_sample := _sample(fm.mesh, f_mat)
				f_sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				f_sample.global_position = at
	await _draw_batch()
	CombatArtVFX._ensure_shared_meshes()
	var art_samples: Array[Array] = [
		[CombatArtVFX._build_conical_slash_mesh(1.8, 0.5, PI, 0.25, 0.08, 8), CombatArtVFX._make_slash_mat(Vector3(1.0, 0.8, 0.4), Vector3(0.9, 0.5, 0.2), Vector3(0.5, 0.2, 0.1), Vector3(1.0, 0.9, 0.7))],
		[CombatArtVFX._ground_quad, CombatArtVFX._make_sigil_mat(0, Vector3.ONE, Vector3.ONE, Vector3.ONE, Vector3.ONE)],
		[CombatArtVFX._ground_quad, CombatArtVFX._make_flame_mat(Vector3.ONE, Vector3.ONE, Vector3.ONE, Vector3.ONE)],
		[CombatArtVFX._needle_mesh, CombatArtVFX._make_glow_mat(Color.WHITE, 2.0, 0.9, true)],
		[CombatArtVFX._needle_mesh, CombatArtVFX._make_glow_mat(Color.WHITE, 2.0, 0.9, false)],
	]
	var spire_vcol_mat := StandardMaterial3D.new()
	spire_vcol_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spire_vcol_mat.vertex_color_use_as_albedo = true
	spire_vcol_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spire_vcol_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	art_samples.append([CombatArtVFX._spire_magma_mesh, spire_vcol_mat])
	for pair: Array in art_samples:
		var art_s := _sample(pair[0], pair[1])
		art_s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		art_s.global_position = at
	await _draw_batch()
	for style: Array in [[Mesh.PRIMITIVE_TRIANGLES,look.traces],[Mesh.PRIMITIVE_TRIANGLE_STRIP,impact.ribbon_view.material_override]]:
		var stroke := ImmediateMesh.new()
		stroke.surface_begin(style[0],look.traces if style[0] == Mesh.PRIMITIVE_TRIANGLES else null)
		for point in [Vector3.LEFT,Vector3.UP,Vector3.RIGHT]:
			stroke.surface_set_color(Color.WHITE)
			stroke.surface_add_vertex(point)
		stroke.surface_end()
		var trail := _sample(stroke,style[1])
		trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trail.global_position = stage.walker.global_position + Vector3.UP
	await _draw_batch()

func _sample(mesh: Mesh, paint: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	add_child(node)
	return node

func _draw_batch() -> void:
	var start := Time.get_ticks_usec()
	render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	# Bound script work as well as the number of new combinations submitted
	# per draw. A single driver compilation cannot be preempted by GDScript.
	if Time.get_ticks_usec()-start > 25_000: batch_limit = maxi(1,batch_limit / 2)
	else: batch_limit = mini(16,batch_limit+1)
