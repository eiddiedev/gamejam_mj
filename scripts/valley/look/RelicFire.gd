extends Node3D
## One-shot physical effects attached to a world position. No collision or input offsets.

static func plume(parent: Node3D, at: Vector3, mesh: Mesh, count: int, lifetime: float, speed: Vector2, direction: Vector3, spread: float, gravity: Vector3, colors: PackedColorArray, continuous := false) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.emitting = false
	particles.mesh = mesh
	particles.amount = count
	particles.lifetime = lifetime
	particles.one_shot = not continuous
	particles.explosiveness = 0.0 if continuous else .94
	particles.initial_velocity_min = speed.x
	particles.initial_velocity_max = speed.y
	particles.position = at
	particles.direction = direction
	particles.spread = spread
	particles.gravity = gravity
	particles.scale_amount_min = .55
	particles.scale_amount_max = 1.25
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gradient := Gradient.new()
	gradient.colors = colors
	particles.color_ramp = gradient
	parent.add_child(particles)
	if not continuous:
		particles.finished.connect(particles.queue_free)
	particles.emitting = true
	return particles

static func plume_card(size: Vector2, vapor := false) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = size
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/valley/look/relic_plume.gdshader")
	material.set_shader_parameter("vapor",vapor)
	mesh.material = material
	return mesh

static func shard() -> PrismMesh:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(.31,.44,.21)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	return mesh

static func lamplight(parent: Node3D, at: Vector3, radius: float, energy: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = Color("#ff9e4a")
	light.omni_range = radius
	light.light_energy = energy
	light.position = at
	parent.add_child(light)
	return light

static func fixture_light(parent: Node3D, at: Vector3, tint: Color, radius: float, energy: float) -> OmniLight3D:
	var light := lamplight(parent, at, radius, energy)
	light.light_color = tint
	light.light_specular = .20
	light.omni_attenuation = .92
	# The field camera follows from 35 m away, even at the closest zoom.
	light.distance_fade_enabled = true
	light.distance_fade_begin = 52.
	light.distance_fade_length = 14.
	return light

static func flame_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/valley/look/ember_fire.gdshader")
	return material

static func attach_flame(parent: Node3D, at: Vector3, size: Vector2, material: ShaderMaterial) -> MeshInstance3D:
	var card := QuadMesh.new()
	card.size = size
	card.center_offset.y = size.y * .5
	var flame := MeshInstance3D.new()
	flame.name = "Flame"
	flame.mesh = card
	flame.material_override = material
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.set_meta("occlusion_opaque", true)
	flame.position = at
	parent.add_child(flame)
	return flame

static func soup(parent: Node3D, ground: Vector3) -> Node3D:
	var stove := Node3D.new()
	parent.add_child(stove)
	stove.global_position = ground
	var fire := plume(stove, Vector3.UP*.17,plume_card(Vector2(.56,.94)),20,.53,Vector2(.5,1.2),Vector3.UP,18.,Vector3.UP*.45,
		PackedColorArray([Color("#ffd07b"), Color("#d95a21"),Color("#a0321100")]),true)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = .69
	var steam := plume(stove,Vector3.UP*2.13,plume_card(Vector2(.67,.9),true),12,1.7,Vector2(.45,.95),Vector3.UP,19.,Vector3(.19,.12,.04),
		PackedColorArray([Color("#d6cbbbb0"),Color("#e5dfd578"),Color("#edf0ed00")]),true)
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	steam.emission_sphere_radius = .31
	lamplight(stove,Vector3.UP*.33,3.5,1.35)
	return stove

static func blast(parent: Node3D, center: Vector3) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = center
	var flame := PackedColorArray([Color("#fff0a8"), Color("#ff982e"), Color("#c14517dc"), Color("#43312500")])
	plume(root,Vector3.DOWN*.4,plume_card(Vector2(2.1,3.1)),23,.55,Vector2(1.8,6.2),Vector3.UP,48.,Vector3.UP*2.,flame)
	# Each low tongue crosses part of the real 6.5-metre damage footprint.
	var tongue := plume_card(Vector2(.99,1.39))
	for i in 9:
		var bearing := Vector2.from_angle(TAU*i/9.)
		var direction := Vector3(bearing.x,.09,bearing.y).normalized()
		plume(root, direction*.66-Vector3.UP*.52,tongue,5,.48,Vector2(8.,12.),direction,12.,Vector3.UP*.9,flame)
	plume(root,Vector3.ZERO,shard(),20,.88,Vector2(4.,8.),Vector3.UP,69.,Vector3.DOWN*15.,
		PackedColorArray([Color("#e0a06a"),Color("#714132"),Color("#45362c00")]))
	var light := lamplight(root,Vector3.UP*.65,12.,8.)
	var tween := root.create_tween()
	tween.tween_property(light,"light_energy",0.,.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_interval(.8)
	tween.tween_callback(root.queue_free)

static func bone_dust(parent: Node3D, center: Vector3) -> void:
	plume(parent,parent.to_local(center)+Vector3.UP*.12,plume_card(Vector2(1.1,.72),true),36,.99,Vector2(2.,6.),Vector3.UP,78.,Vector3.DOWN*2.7,
		PackedColorArray([Color("#ceb893c4"),Color("#b9a78c81"),Color("#ab998400")]))

static func forge_sparks(parent: Node3D, at: Vector3) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at
	var spark_mesh := PrismMesh.new()
	spark_mesh.size = Vector3(0.08, 0.22, 0.08)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = true
	mat.emission = Color("#ffb845")
	mat.emission_energy_multiplier = 2.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mesh.material = mat
	plume(root, Vector3.ZERO, spark_mesh, 26, 0.62, Vector2(3.2, 7.6), Vector3.UP, 62.0, Vector3.DOWN * 13.5,
		PackedColorArray([Color("#fff4bd"), Color("#ffb53e"), Color("#d94c1a00")]))
	var flash := lamplight(root, Vector3.UP * 0.25, 7.5, 4.8)
	var tw := root.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.55)
	tw.tween_callback(root.queue_free)

static func drum_wave(parent: Node3D, ground: Vector3) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = ground + Vector3.UP * 0.25
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.08
	tm.rings = 32
	tm.ring_segments = 8
	ring.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#ffcf6ecc")
	mat.emission_enabled = true
	mat.emission = Color("#ffb642")
	mat.emission_energy_multiplier = 2.4
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	bone_dust(root, ground)
	var flash := lamplight(root, Vector3.UP * 1.4, 14.0, 5.2)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(9.5, 1.0, 9.5), 0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(flash, "light_energy", 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(root.queue_free)

static func tent_hearth(parent: Node3D, ground: Vector3) -> Node3D:
	var hearth := Node3D.new()
	parent.add_child(hearth)
	hearth.global_position = ground
	var fire := plume(hearth, Vector3.UP * 0.28, plume_card(Vector2(0.85, 1.42)), 24, 0.62, Vector2(0.7, 1.6), Vector3.UP, 20.0, Vector3.UP * 0.55,
		PackedColorArray([Color("#ffe08e"), Color("#e86c24"), Color("#a0321100")]), true)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.72
	var smoke := plume(hearth, Vector3.UP * 1.55, plume_card(Vector2(0.82, 1.1), true), 10, 1.9, Vector2(0.45, 0.95), Vector3.UP, 18.0, Vector3(0.15, 0.14, 0.05),
		PackedColorArray([Color("#cbbca890"), Color("#dcd5cb52"), Color("#edf0ed00")]), true)
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.42
	lamplight(hearth, Vector3.UP * 1.05, 8.8, 2.55)
	return hearth
