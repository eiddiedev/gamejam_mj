extends RefCounted

## Select scenery whose actual rendered triangles cross the watcher's view rays.
## MultiMesh selections are individual planted instances, not whole map cells.
const BuildBudget := preload("res://scripts/valley/VigilBuildBudget.gd")
const SPRAYS := preload("res://scripts/valley/look/field/crown_sprays.gdshader")
const TRIANGLE_DATA := &"vigil_blocker_triangles"
const FAR_TREES := preload("res://scripts/valley/look/distant_canopy.gdshader")
# A 1.73 m standing capsule needs a little clearance below solid scenery.
const STANDING_HEADROOM := 1.80
# Horizontal offsets and heights across hood, shoulders, coat and boots, in metres.
const BODY_SAMPLES := [
	Vector2(0,1.78), Vector2(-.10,1.64), Vector2(.10,1.64),
	Vector2(-.23,1.37), Vector2(0,1.37), Vector2(.23,1.37),
	Vector2(-.18,1.03), Vector2(0,1.03), Vector2(.18,1.03),
	Vector2(-.17,.72), Vector2(0,.72), Vector2(.17,.72),
	Vector2(-.12,.40), Vector2(.12,.40), Vector2(-.13,.18), Vector2(.13,.18),
]

class TriangleData:
	var mesh_id: int
	var triangles: TriangleMesh
	var alpha_coords: Array = []

var _alpha_images: Dictionary = {}
# Only the baked scenery batches are immutable. Runtime/edited batches keep the
# live transform path. Godot does not signal individual 3D instance writes.
class StaticBatch:
	const CELL := 6.0
	# Small batches go straight through the same per-instance bounds/triangle tests.
	const MIN_INSTANCES := 16
	var resource: MultiMesh
	var mesh: Mesh
	var valid := true
	var placement: Transform3D
	var lod_center: Vector3
	var transforms: Array[Transform3D] = []
	var buffer: PackedFloat32Array
	var cells := {}

	func _init(geom: MultiMeshInstance3D) -> void:
		resource = geom.multimesh
		resource.changed.connect(invalidate,CONNECT_ONE_SHOT)
		mesh = resource.mesh
		mesh.changed.connect(invalidate,CONNECT_ONE_SHOT)
		placement = geom.global_transform
		lod_center = geom.get_aabb().get_center()
		var mesh_box := mesh.get_aabb()
		for i in resource.instance_count:
			var xf := placement * resource.get_instance_transform(i)
			transforms.append(xf)
			var box := xf * mesh_box
			var lo := Vector2i(floori(box.position.x / CELL), floori(box.position.z / CELL))
			var hi := Vector2i(floori(box.end.x / CELL), floori(box.end.z / CELL))
			for z in range(lo.y, hi.y + 1):
				for x in range(lo.x, hi.x + 1):
					var cell := Vector2i(x,z)
					if not cells.has(cell): cells[cell] = []
					cells[cell].append(i)
		# Reading instance transforms above has already populated the renderer's
		# CPU cache. Bulk comparison also catches unsignalled per-instance edits.
		buffer = resource.buffer

	func invalidate() -> void:
		valid = false

	func candidates(bounds: AABB) -> Array:
		var found := {}
		for z in range(floori(bounds.position.z / CELL), floori(bounds.end.z / CELL) + 1):
			for x in range(floori(bounds.position.x / CELL), floori(bounds.end.x / CELL) + 1):
				for i: int in cells.get(Vector2i(x,z), []):
					found[i] = true
		return found.keys()

var _static_batches: Dictionary[int, StaticBatch] = {}
var _landmarks: Node
var _crossings: Node
var _terrain: Node

func pick(stage: Node3D, camera: Camera3D, feet: Vector3, excluded_root: Node, ignored_layer_mask: int, fixture := Vector3.INF) -> Dictionary:
	var selected := {}
	if not is_instance_valid(_terrain):
		_terrain = stage.get_node_or_null("RiverValleyTerrain")
		_landmarks = stage.get_node_or_null("ValleyLandmarks")
		_crossings = stage.get_node_or_null("RiverAndCrossings")
	var eye := camera.global_basis.z
	var right := camera.global_basis.x
	var camera_center := camera.global_position
	var ends := PackedVector3Array()
	var starts := PackedVector3Array()
	for sample: Vector2 in BODY_SAMPLES:
		# Cast up to the camera-facing half of the body. Floor and nearby scenery
		# on the watcher's far side are valid scenery to keep in the revealed view.
		var target := feet + Vector3.UP*sample.y + right*sample.x + eye*.12
		var start := target + eye*((camera_center-target).dot(eye)-camera.near)
		ends.append(target)
		starts.append(start)
	var body_count := ends.size()
	if fixture.is_finite():
		for offset: float in [-.33,0.,.33]:
			var target := fixture + right*offset
			ends.append(target)
			starts.append(target + eye*((camera_center-target).dot(eye)-camera.near))
	# All sightlines are parallel and start on the near plane. Cull the narrow
	# bundle in camera space before inspecting individual surfaces and batches.
	var camera_to_world := camera.global_transform
	var world_to_camera := camera_to_world.affine_inverse()
	var bundle := AABB(world_to_camera * starts[0], Vector3.ZERO)
	for target in ends:
		bundle = bundle.expand(world_to_camera * target)
	bundle = bundle.grow(.025)
	var planes: Array[Plane] = []
	for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		planes.append(camera_to_world * Plane(axis, axis.dot(bundle.end)))
		planes.append(camera_to_world * Plane(-axis, -axis.dot(bundle.position)))
	var bounds := camera_to_world * bundle
	var center_ray_start := (starts[0]+starts[body_count-1])*.5
	var center_ray_end := (ends[0]+ends[body_count-1])*.5
	for id in RenderingServer.instances_cull_convex(planes, stage.get_world_3d().scenario):
		var geom := instance_from_id(id) as GeometryInstance3D
		if not geom or not (geom is MeshInstance3D or geom is MultiMeshInstance3D):
			continue
		if (geom.layers & camera.cull_mask & ~ignored_layer_mask) == 0 or not geom.is_visible_in_tree():
			continue
		if geom.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or geom.has_meta("valley_occlusion_helper"):
			continue
		if geom == excluded_root or excluded_root.is_ancestor_of(geom) or camera.is_ancestor_of(geom):
			continue
		if (_terrain and _terrain.is_ancestor_of(geom)) or geom.name == &"River":
			continue
		if _keeps_occlusion_opaque(geom):
			continue
		var world_xf := geom.global_transform
		var index: StaticBatch = _static_batches.get(id)
		if index and (not index.valid or geom.multimesh != index.resource or index.resource.mesh != index.mesh or
				index.resource.instance_count != index.transforms.size() or world_xf != index.placement or index.resource.buffer != index.buffer):
			_static_batches.erase(id)
			index = null
		if geom.visibility_range_begin > 0. or geom.visibility_range_end > 0.:
			var center: Vector3
			if geom.custom_aabb.has_volume(): center = geom.custom_aabb.get_center()
			elif index: center = index.lod_center
			else: center = geom.get_aabb().get_center()
			var lod_distance := camera_center.distance_to(world_xf * center)
			if lod_distance < geom.visibility_range_begin or (geom.visibility_range_end > 0. and lod_distance > geom.visibility_range_end):
				continue
		var mesh: Mesh
		var batch: MultiMesh
		if geom is MultiMeshInstance3D:
			batch = geom.multimesh
			if not batch: continue
			mesh = batch.mesh
		else:
			mesh = geom.mesh
		if not mesh:
			continue
		var material := geom.material_override
		if not material and mesh.get_surface_count() == 1:
			material = geom.get_active_material(0) if geom is MeshInstance3D else mesh.surface_get_material(0)
		if material is ShaderMaterial and material.shader == FAR_TREES:
			continue # Atlas impostors collapse in the walker's near field.
		var leaf_texture: Texture2D
		var alpha_cut := .38
		if material is ShaderMaterial and material.shader == SPRAYS:
			leaf_texture = material.get_shader_parameter("leaf_map")
			var cut: Variant = material.get_shader_parameter("cut")
			if cut != null: alpha_cut = cut
		elif material is BaseMaterial3D:
			if material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
				continue
			if material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				leaf_texture = material.albedo_texture
				alpha_cut = material.alpha_scissor_threshold/maxf(.001,material.albedo_color.a)
				if alpha_cut > 1.:
					continue
		var instance_count := 1
		if batch:
			instance_count = batch.instance_count if batch.visible_instance_count < 0 else batch.visible_instance_count
		var hits: Array[int] = []
		var mesh_box := mesh.get_aabb()
		var nearby := index.candidates(bounds.grow(.91)) if index else range(instance_count)
		var check_fixture := fixture.is_finite() and (geom.has_meta("foliage_crown") or leaf_texture != null
				or (_landmarks and _landmarks.is_ancestor_of(geom)) or (_crossings and _crossings.is_ancestor_of(geom)))
		for i: int in nearby:
			if i >= instance_count: continue
			var xf := world_xf
			if index: xf = index.transforms[i]
			elif batch: xf *= batch.get_instance_transform(i)
			var box := (xf*mesh_box).grow(.01)
			if not box.grow(.88).intersects_segment(center_ray_start,center_ray_end) and not (check_fixture and box.grow(.4).intersects_segment(starts[-2],ends[-2])):
				continue
			# Hidden transforms and collapsed MultiMesh entries have no triangles.
			if absf(xf.basis.determinant()) < .000001:
				continue
			var inv := xf.affine_inverse()
			if geom.has_meta("reveal_only_from_below") and not _can_stand_under(mesh,box,xf,inv,feet):
				continue
			for j in (starts.size() if check_fixture else body_count):
				if box.intersects_segment(starts[j],ends[j]) and _hits_mesh(mesh,inv*starts[j],inv*ends[j],leaf_texture,alpha_cut):
					hits.append(i if batch else -1)
					break
		if not hits.is_empty():
			if index: hits.sort()
			selected[geom] = hits
	return selected

func _keeps_occlusion_opaque(visual: GeometryInstance3D) -> bool:
	# An entire enemy rig, including attachments added later, stays in the rear plate.
	var node: Node = visual
	while node is Node3D:
		if node.has_meta(&"occlusion_opaque"):
			return true
		node = node.get_parent()
	return false

func _can_stand_under(mesh: Mesh, bounds: AABB, xf: Transform3D, inv: Transform3D, feet: Vector3) -> bool:
	var from := feet+Vector3.UP*.06
	var to := Vector3(feet.x,bounds.end.y+.02,feet.z)
	if to.y < feet.y+STANDING_HEADROOM or not bounds.intersects_segment(from,to):
		return false
	var triangles := triangles_for(mesh)
	if not triangles:
		return false
	var hit := triangles.intersect_segment(inv*from,inv*to)
	return not hit.is_empty() and (xf*hit.position).y >= feet.y+STANDING_HEADROOM

# Prepare the baked blocker meshes, including understory rocks and planted
# ground cover, and the generated relics already attached before camera setup.
func prepare(stage: Node3D, budget: BuildBudget = null) -> void:
	for region in ["RiverAndCrossings", "ValleyLandmarks/RootKeep", "ValleyLandmarks/ValleyEcology", "ValleyLandmarks/GiantRelics", "ValleyLandmarks/CampHearths"]:
		var root := stage.get_node_or_null(region)
		if not root: continue
		for geom: GeometryInstance3D in root.find_children("*","GeometryInstance3D",true,false):
			# Several large meshes can each exhaust the startup frame budget.
			if budget: await budget.checkpoint()
			if _keeps_occlusion_opaque(geom) or geom.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				continue
			var mesh: Mesh
			if geom is MeshInstance3D: mesh = geom.mesh
			elif geom is MultiMeshInstance3D and geom.multimesh: mesh = geom.multimesh.mesh
			if not mesh: continue
			var material := geom.material_override
			if not material and mesh.get_surface_count() == 1:
				material = geom.get_active_material(0) if geom is MeshInstance3D else mesh.surface_get_material(0)
			if material is ShaderMaterial and material.shader == FAR_TREES: continue
			if material is BaseMaterial3D and material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA: continue
			if geom is MultiMeshInstance3D and geom.multimesh.instance_count >= StaticBatch.MIN_INSTANCES and geom.multimesh.resource_path.begins_with("res://scenes/valley/groundwork/"):
				var id := geom.get_instance_id()
				_static_batches[id] = StaticBatch.new(geom)
			var triangles := triangles_for(mesh)
			var texture: Texture2D
			if material is ShaderMaterial and material.shader == SPRAYS:
				texture = material.get_shader_parameter("leaf_map")
			elif material is BaseMaterial3D and material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				texture = material.albedo_texture
			if triangles and texture:
				_alpha_coords(mesh,triangles)
				_alpha_image(texture)

# Combat parts are unindexed triangle lists. Use the very same vertices the
# builder uploads, while they are still on the CPU.
func prepare_faces(mesh: Mesh, faces: PackedVector3Array) -> void:
	if _triangle_data(mesh):
		return
	var triangles := TriangleMesh.new()
	if triangles.create_from_faces(faces):
		_cache_triangles(mesh, triangles)

func triangles_for(mesh: Mesh) -> TriangleMesh:
	var data := _triangle_data(mesh)
	if not data:
		data = _cache_triangles(mesh, mesh.generate_triangle_mesh())
	return data.triangles

func _triangle_data(mesh: Mesh) -> TriangleData:
	if mesh.has_meta(TRIANGLE_DATA):
		var data: TriangleData = mesh.get_meta(TRIANGLE_DATA)
		if data.mesh_id == mesh.get_instance_id():
			return data
	return null

func _cache_triangles(mesh: Mesh, triangles: TriangleMesh) -> TriangleData:
	# Rebuilt fortifications and abandoned camps can release their old meshes.
	var data := TriangleData.new()
	data.mesh_id = mesh.get_instance_id()
	data.triangles = triangles
	mesh.set_meta(TRIANGLE_DATA, data)
	mesh.changed.connect(mesh.remove_meta.bind(TRIANGLE_DATA), CONNECT_ONE_SHOT)
	return data

func _alpha_coords(mesh: Mesh, tri: TriangleMesh) -> Array:
	var data: TriangleData = mesh.get_meta(TRIANGLE_DATA)
	if data.alpha_coords.is_empty():
		# Match TriangleMesh's face order, including indexed leaf cards.
		var face_uv := PackedVector2Array()
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_TEX_UV] == null: break
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			if arrays[Mesh.ARRAY_INDEX] == null or arrays[Mesh.ARRAY_INDEX].is_empty():
				face_uv.append_array(uv)
			else:
				for vertex: int in arrays[Mesh.ARRAY_INDEX]:
					face_uv.append(uv[vertex])
		data.alpha_coords = [tri.get_faces(),face_uv]
	return data.alpha_coords

func _alpha_image(texture: Texture2D) -> Image:
	if not _alpha_images.has(texture):
		var image := texture.get_image()
		if image and image.is_compressed(): image.decompress()
		_alpha_images[texture] = image
	return _alpha_images[texture]

func _hits_mesh(mesh: Mesh, start: Vector3, end: Vector3, mask: Texture2D, threshold: float) -> bool:
	var tri := triangles_for(mesh)
	if not tri:
		return false
	var hit := tri.intersect_segment(start,end)
	if hit.is_empty() or not mask:
		return not hit.is_empty()
	var data := _alpha_coords(mesh,tri)
	var faces: PackedVector3Array = data[0]
	var coords: PackedVector2Array = data[1]
	var image := _alpha_image(mask)
	if faces.size() != coords.size() or not image or image.is_empty():
		return true
	var dir := (end-start).normalized()
	# Continue through holes in each card to the leaves behind it. Limit the
	# traversal for pathological stacks of entirely clear coincident panels.
	for card in 96:
		if hit.is_empty(): return false
		var at: Vector3 = hit.position
		var face := int(hit.face_index)*3
		var weights := Geometry3D.get_triangle_barycentric_coords(at,faces[face],faces[face+1],faces[face+2])
		var uv := coords[face]*weights.x + coords[face+1]*weights.y + coords[face+2]*weights.z
		var x := floori(fposmod(uv.x,1.)*image.get_width())
		var y := floori(fposmod(uv.y,1.)*image.get_height())
		if image.get_pixel(x,y).a >= threshold:
			return true
		start = at+dir*.0006
		if (end-start).dot(dir) <= 0.: break
		hit = tri.intersect_segment(start,end)
	return false
