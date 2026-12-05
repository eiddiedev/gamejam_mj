extends RefCounted

const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Roads := preload("res://scripts/valley/look/RoadSurvey.gd")
const Wayside := preload("res://scripts/valley/look/Wayside.gd")
const Herbarium := preload("res://scripts/valley/look/Herbarium.gd")
const SURVEYS := preload("res://scripts/valley/look/field/riverbank_surveys.glb")
const SURFACE_MAPS := {
	"Erratic": [preload("res://scripts/valley/look/field/erratic_color.jpg"), preload("res://scripts/valley/look/field/erratic_normal.jpg")],
	"Shale": [preload("res://scripts/valley/look/field/shale_color.jpg"), preload("res://scripts/valley/look/field/shale_normal.jpg")]
}
const CELL := 40.0
const PATCH_STEP := 3.65


static func populate(parent: Node3D, relief: Node3D) -> void:
	if not is_instance_valid(relief):
		return
	var cover := Node3D.new()
	cover.name = "RiverbankVegetationAndShingle"
	parent.add_child(cover)
	var library: Dictionary = catalog()
	var rng := RandomNumberGenerator.new()
	rng.seed = 187924
	var ecology := FastNoiseLite.new()
	ecology.seed = 1777
	ecology.frequency = .043
	ecology.fractal_octaves = 2
	var groups := {}
	var min_p := Layout.pixels_to_world(Vector2(20, 16))
	var max_p := Layout.pixels_to_world(Layout.MAP_SIZE - Vector2(20, 16))
	var row := min_p.y
	while row < max_p.y:
		var col := min_p.x
		while col < max_p.x:
			var patch := Vector2(col+rng.randf_range(-1.55,1.55), row+rng.randf_range(-1.55,1.55))
			_place_patch(patch, ecology, rng, groups)
			col += PATCH_STEP
		row += PATCH_STEP
	Wayside.new().populate(groups,CELL)
	_add_chunks(cover, library, groups)


static func populate_roadside_grass(parent: Node3D) -> ShaderMaterial:
	# Add the interactive verge over the baked ground dressing.
	var cover := Node3D.new()
	cover.name = "TallRoadsideGrass"
	parent.add_child(cover)
	var library := Herbarium.catalog()
	var groups := {}
	Wayside.new().populate(groups, CELL, true)
	_add_chunks(cover, library, groups, .85)
	return library[9].material


static func _add_chunks(cover: Node3D, library: Dictionary, groups: Dictionary, cull_margin := 0.0) -> void:
	for key: Vector3i in groups:
		var entry: Dictionary = library[key.z]
		var transforms: Array = groups[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = entry.mesh
		batch.instance_count = transforms.size()
		var cell_center := Vector2(key.x+.5, key.y+.5) * CELL
		var anchor := Vector3(cell_center.x, Relief.height_at(cell_center), cell_center.y)
		for i in transforms.size():
			var local: Transform3D = transforms[i]
			local.origin -= anchor
			batch.set_instance_transform(i, local)
		var chunk := MultiMeshInstance3D.new()
		chunk.name = "%s_%d_%d" % [entry.mesh_name, key.x, key.y]
		chunk.position = anchor
		chunk.multimesh = batch
		chunk.material_override = entry.material
		chunk.extra_cull_margin = cull_margin
		chunk.visibility_range_end = (64.0 if key.z < 9 else 49.0) if entry.foliage else 82.0
		chunk.visibility_range_end_margin = 7.0
		if entry.foliage or key.z < 3:
			chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cover.add_child(chunk)


static func catalog() -> Dictionary:
	var entries := stone_catalog()
	entries.merge(Herbarium.catalog())
	entries.merge(Wayside.seedheads())
	return entries


static func stone_catalog() -> Dictionary:
	var library := SURVEYS.instantiate()
	var entries := {}
	for species: String in SURFACE_MAPS:
		var material := StandardMaterial3D.new()
		material.albedo_texture = SURFACE_MAPS[species][0]
		material.normal_enabled = true
		material.normal_texture = SURFACE_MAPS[species][1]
		material.normal_scale = .7
		material.roughness = .79
		material.metallic_specular = .26
		if species == "Shale":
			material.albedo_color = Color("#aba89c")
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var offset := 0 if species == "Erratic" else 3
		for i in 3:
			var key := species + str(i+1)
			var instance := library.find_child(key, true, false) as MeshInstance3D
			entries[offset+i] = {"mesh":instance.mesh, "material":material, "mesh_name":key, "foliage":false}
	library.free()
	return entries


static func _place_patch(p: Vector2, ecology: FastNoiseLite, rng: RandomNumberGenerator, groups: Dictionary) -> void:
	var w := Relief.surface_weights_at(p)
	var bank := Relief.shore_rock_at(p)
	if Roads.verge_distance(p) < -1.35 or Relief.height_at(p) < Relief.water_height_at(p) + .10:
		return
	var habitat := ecology.get_noise_2dv(p)
	var choice := rng.randf()
	var species: int
	var quantity: int
	var size: Vector2
	var radius: float
	if w.b > .45 or bank.y > .62 or (choice < .18 and habitat < .12):
		if choice > .48 or (habitat < -.24 and bank.y < .4):
			return
		species = 0 if w.r < .44 and w.b < .45 else 3
		size = Vector2(.18,.52) if species == 0 else Vector2(1.0,3.35)
		quantity = rng.randi_range(2,6)
		radius = 1.55
	elif w.r > .63 and bank.x < .30:
		if choice > .36:
			return
		species = 3
		quantity = rng.randi_range(2,5)
		size = Vector2(.75,2.15)
		radius = 1.8
	elif habitat > -.13 and w.r < .48 and bank.x < .78 and choice < .40:
		species = 6
		quantity = rng.randi_range(4,9)
		size = Vector2(1.03,1.98)
		radius = 1.6
	else:
		if choice > clampf(.60 + habitat*.72 + w.g*.19 + bank.x*.48, .18, .98):
			return
		species = 9
		quantity = rng.randi_range(7,18)
		size = Vector2(1.65,3.6) * (1.0+w.g*.35)
		radius = 1.95 + w.g*.97
	var rotation := rng.randf_range(0.0, TAU)
	for i in quantity:
		var offset := Vector2(rng.randfn(0,radius*.55),rng.randfn(0,radius*.26)).rotated(rotation)
		var at := p + offset
		var height := Relief.height_at(at)
		if height < Relief.water_height_at(at) + .065:
			continue
		var n := Relief.normal_at(at)
		if n.y < .56:
			continue
		var axis := Vector3.UP.lerp(n, .52 if species < 6 else .20).normalized()
		var side := axis.cross(Vector3.FORWARD).normalized()
		var front := side.cross(axis).normalized()
		var basis := Basis(side,axis,front).rotated(axis,rng.randf_range(0,TAU))
		var scale_factor := rng.randf_range(size.x,size.y)
		# The shader and every planter share a signed distance to the actual edge of the tread.
		var footprint := (.48 if species == 6 else (.14 if species == 9 else .18))*scale_factor
		if Roads.verge_distance(at) < footprint:
			continue
		basis = basis.scaled_local(Vector3(scale_factor,scale_factor*rng.randf_range(.85,1.08),scale_factor))
		var bury := .032 if species == 0 else .012
		var transform := Transform3D(basis, Vector3(at.x,height-bury,at.y))
		var cx := floori(at.x/CELL)
		var cz := floori(at.y/CELL)
		var variant := posmod(cx*11+cz*5+species,3) if species >= 6 else rng.randi_range(0,2)
		var key := Vector3i(cx,cz,species+variant)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(transform)
