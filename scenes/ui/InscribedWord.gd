extends SubViewportContainer
## Blender-cut letters, shared by the selection stones and the automatic first oath.
const KIT := preload("res://assets/ui/forge/oath_stone.glb")
const LIMESTONE := preload("res://assets/ui/forge/inscribed_stone.gdshader")
const FLOODGATE_STONE := preload("res://assets/ui/forge/floodgate_ironstone.webp")
const EMBER := preload("res://assets/ui/forge/forge_ember.gdshader")
const Crust := preload("res://scenes/ui/OathStoneCrust.gd")
const IMPACT := 3.20
const FRACTURE_SECONDS := 1.10
const FINISH := 5.0
const STRESS_CRACKS := [.79,1.72,2.685] # Transients in forge_pressure.wav.
const ADVANCE := 1.02
static var meshes: Dictionary[String, Mesh] = {}
var viewport := SubViewport.new()
var tablet := Node3D.new()
var lens := Camera3D.new()
var stone := ShaderMaterial.new()
var cut := ShaderMaterial.new()
var old_cut: ShaderMaterial
var gilding := ShaderMaterial.new()
var letters: Array[MeshInstance3D] = []
var intact_letter: MeshInstance3D
var insert: MeshInstance3D
var crust: Crust
var large := false
var camera_span := 1.0

func set_word(word: String, ceremony: bool, at := -1, incoming := "") -> void:
	if meshes.is_empty():
		var kit := KIT.instantiate()
		for part: MeshInstance3D in kit.find_children("*","MeshInstance3D",true,false):
			meshes[String(part.name)] = part.mesh
		kit.free()
	large = ceremony
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	viewport.world_3d = World3D.new()
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if large else SubViewport.UPDATE_ONCE
	add_child(viewport)
	viewport.add_child(tablet)
	viewport.add_child(lens)
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.environment = Environment.new()
	lens.environment.background_mode = Environment.BG_COLOR
	lens.environment.background_color = Color.BLACK
	if large:
		var environment := lens.environment
		environment.glow_enabled = true
		environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		environment.glow_hdr_threshold = .75
		environment.glow_hdr_scale = 1.6
		environment.glow_intensity = 0.
		environment.glow_bloom = 0.
		for i in 7:
			environment.set_glow_level(i, [.84,.64,.34,.12,0.,0.,0.][i])
	lens.position = Vector3(0,8.0,1.82)
	lens.look_at(Vector3.ZERO,Vector3.UP)
	stone.shader = LIMESTONE
	cut.shader = LIMESTONE
	stone.set_shader_parameter("mural_stone", FLOODGATE_STONE)
	cut.set_shader_parameter("mural_stone", FLOODGATE_STONE)
	cut.set_shader_parameter("incision",true)
	var body := part("Stele",stone)
	body.scale.x = maxf(.64,(word.length()*ADVANCE+1.05)/7.22)
	# Keep the same fracture pattern when the chosen stone opens for engraving.
	var variant := 0 if word == "SWORD" else posmod(word.hash(),3)
	if variant == 1:
		body.rotation.y = PI
	elif variant == 2:
		body.scale.x *= -1.
	stone.set_shader_parameter("quarry_variant",float(variant))
	cut.set_shader_parameter("quarry_variant",float(variant))
	for i in word.length():
		var glyph := part("Rune"+word[i],cut)
		glyph.position.x = (i - (word.length()-1)*.5)*ADVANCE
		letters.append(glyph)
	camera_span = word.length()*ADVANCE+(2.92 if large else 1.80)
	resized.connect(fit_camera)
	fit_camera()
	if at >= 0:
		intact_letter = letters[at]
		crust = Crust.new()
		tablet.add_child(crust)
		crust.position = intact_letter.position
		old_cut = cut.duplicate() as ShaderMaterial
		gilding.shader = EMBER
		gilding.set_shader_parameter("source_x",intact_letter.position.x)
		old_cut.next_pass = gilding
		intact_letter.material_override = old_cut
		crust.build(intact_letter.mesh, stone, old_cut)
		insert = part("Rune"+incoming, cut)
		insert.position = intact_letter.position
		set_time(0.)

func mark_choice(index: int) -> void:
	var copper := cut.duplicate() as ShaderMaterial
	copper.set_shader_parameter("highlighted", true)
	letters[index].material_override = copper

func fit_camera() -> void:
	var aspect := size.x / maxf(size.y, 1.)
	lens.size = maxf(3.0,camera_span/aspect)
	if not large:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func part(id: String, material: ShaderMaterial) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = meshes[id]
	piece.material_override = material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tablet.add_child(piece)
	return piece

func set_time(t: float) -> void:
	var charge := smoothstep(.10,IMPACT-.10,t)
	var elapsed := maxf(0.,t-IMPACT)
	var fracture := clampf(elapsed/FRACTURE_SECONDS,0.,1.)
	# The whole tablet strains slowly first. Shorter, harder beats take over
	# as the old carving fills with light, followed by one kick at release.
	var amplitude := (.003+.040*charge*charge)*smoothstep(0.,.24,t)
	amplitude *= 1.-smoothstep(IMPACT-.01,IMPACT+.075,t)
	var phase := 19.*t+4.4*t*t
	tablet.position = Vector3(sin(phase)+.28*sin(phase*1.67),0.,.65*sin(phase*.83))*amplitude
	for mark: float in STRESS_CRACKS:
		var since := t-mark
		if since > 0. and since < .13:
			tablet.position.z += (.019+.023*charge)*sin(57.*since)*exp(-25.*since)
	var kick := sin(31.*elapsed)*exp(-21.*elapsed)*(1.-smoothstep(.15,.26,elapsed))
	tablet.position += Vector3(-.018,0.,.084)*kick
	stone.set_shader_parameter("tablet_offset", tablet.position)
	cut.set_shader_parameter("tablet_offset", tablet.position)
	old_cut.set_shader_parameter("tablet_offset",tablet.position)
	# Until the strike the inscription sits directly on the continuous stele.
	# The cut sides and contact shadows of the loose rock belong to the break.
	intact_letter.visible = fracture == 0.
	insert.visible = fracture > 0.
	crust.visible = fracture > 0.
	if crust.visible:
		crust.pose(charge, fracture,t)

	# Only the intaglio carried on the old fragments receives this pass. The
	# underlying rune uses the ordinary inscription material throughout.
	var pulse := .94 + .06*sin(t*9.4)
	var heat := (.30*smoothstep(.03,.46,t)+.70*smoothstep(.34,IMPACT-.23,t))*pulse
	heat = lerpf(heat,1.,smoothstep(IMPACT-.1,IMPACT,t))
	heat *= 1.-smoothstep(.06,.48,elapsed)
	gilding.set_shader_parameter("heat",heat)
	lens.environment.glow_intensity = heat*.92
	var light := lerpf(.74,1.,smoothstep(.0,.32,t))
	stone.set_shader_parameter("reveal",light)
	cut.set_shader_parameter("reveal",light)
	old_cut.set_shader_parameter("reveal",light)
