extends Node3D

const EnemyKind := preload("res://scripts/entities/EnemyController.gd")
const SPARKS := 48
const SPARK_COLORS := [Color("#ffe2a3"), Color("#ffc271"), Color("#df703e")]
const SHARD_COLORS := [Color("#d7c1a1"), Color("#987959"), Color("#545854")]
# Dark broken faces contrast with the short luminous strike on the living actor.
const REMAINS_INK := [Color("#d3c1a4"),Color("#7471aa"),Color("#ae533a"),
	Color("#94645a"),Color("#ba6ab9"),Color("#aa445d"),Color("#bc9252")]
const STREAK_TIME := 0.13
const CONTACT_EDGE_TIME := 0.086
const WAVE_TIME := 0.20
const JOLT_LIMIT := 4.6
const SAMPLE_RATE := 22050

class Fragment:
	var body: MeshInstance3D
	var velocity := Vector3.ZERO
	var tumble := Vector3.ZERO
	var size := Vector3.ONE
	var life := 0.0
	var duration := 1.0
	var spark := false
	var floor_y := 0.042

class BladeMark:
	var center: Vector3
	var rim: Vector3
	var life := STREAK_TIME
	var brightness := 1.0

var landscape: Node3D
var combat: Node2D
var fragments: Array[Fragment] = []
var warm_materials: Array[StandardMaterial3D] = []
var chalk_materials: Array[StandardMaterial3D] = []
var remains_materials: Array[StandardMaterial3D] = []
var steel_chip := StandardMaterial3D.new()
var cinder_chip := StandardMaterial3D.new()
var curse_pigment: StandardMaterial3D
var random := RandomNumberGenerator.new()
var glint: OmniLight3D
var ribbon := ImmediateMesh.new()
var ribbon_view: MeshInstance3D
var blade_marks: Array[BladeMark] = []
var light_contacts := PackedVector3Array()
var contact_edge_start := Vector3.ZERO
var contact_edge_end := Vector3.ZERO
var contact_edge_left := 0.0
var wave := ImmediateMesh.new()
var wave_view: MeshInstance3D
var wave_origin := Vector2.ZERO
var wave_direction := 0.0
var wave_reach := 132.
var wave_angles := Vector2(-1.03,1.12)
var quick_echo := 0.
var wave_left := 0.0
var flare_left := 0.0
var cursor := 0
var camera_displacement := Vector2.ZERO
var camera_velocity := Vector2.ZERO
var shake_enabled := true
var kill_kick := Vector2.ZERO
var kill_left := 0.0
var weapon_rest := 0.
var fracture_window := 0.
var fractures := 0
const KILL_KICK_TIME := .17
var feedback_left := 0.0
var resolving_cut := false
var cut_weight := 0.0
var cut_armored := false
var cut_kills := 0
var cut_elite := false
var cut_boss := false
var air: AudioStreamPlayer
var contact: AudioStreamPlayer
var rite_voice: AudioStreamPlayer
var sounds: Dictionary = {}
var mixer: BattleAudio

func setup(model: Node3D, fight: Node2D, shared_audio: BattleAudio = null) -> void:
	mixer = shared_audio
	landscape = model
	combat = fight
	var wedge := PrismMesh.new()
	wedge.size = Vector3.ONE
	steel_chip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	steel_chip.albedo_color = Color("#bcdae7")
	cinder_chip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cinder_chip.albedo_color = Color("#ea5935")
	curse_pigment = StandardMaterial3D.new()
	curse_pigment.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	curse_pigment.albedo_color = Color("#d887ba")
	for pigment: Color in REMAINS_INK:
		var surface := StandardMaterial3D.new()
		surface.albedo_color = pigment
		surface.roughness = .72
		surface.emission_enabled = true
		surface.emission = pigment
		surface.emission_energy_multiplier = .32
		remains_materials.append(surface)
	for index in range(SPARK_COLORS.size()):
		var amber := StandardMaterial3D.new()
		amber.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		amber.albedo_color = SPARK_COLORS[index]
		warm_materials.append(amber)
		var chalk := StandardMaterial3D.new()
		chalk.albedo_color = SHARD_COLORS[index]
		chalk.roughness = 0.85
		chalk_materials.append(chalk)
	for index in range(SPARKS):
		var fragment := Fragment.new()
		fragment.body = MeshInstance3D.new()
		fragment.body.mesh = wedge
		# Bind all contact variants to the actual pooled mesh before the first
		# strike. Lighting and visibility still start on the combat signal.
		fragment.body.material_override = (warm_materials if index < SPARKS / 2 else chalk_materials)[index % SPARK_COLORS.size()]
		fragment.body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fragment.body.hide()
		add_child(fragment.body)
		fragments.append(fragment)
	glint = OmniLight3D.new()
	glint.light_color = Color("#ffb471")
	glint.omni_range = 2.1
	glint.light_specular = 0.2
	glint.hide()
	add_child(glint)
	ribbon_view = MeshInstance3D.new()
	ribbon_view.name = "Sword trail"
	ribbon_view.mesh = ribbon
	ribbon_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gleam := StandardMaterial3D.new()
	gleam.cull_mode = BaseMaterial3D.CULL_DISABLED
	gleam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gleam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gleam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gleam.vertex_color_use_as_albedo = true
	gleam.render_priority = 91
	ribbon_view.material_override = gleam
	ribbon_view.hide()
	add_child(ribbon_view)
	wave_view = MeshInstance3D.new()
	wave_view.name = "Charged cutting wave"
	wave_view.mesh = wave
	wave_view.material_override = gleam
	wave_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wave_view.hide()
	add_child(wave_view)
	combat.enemy_struck.connect(strike)
	combat.enemy_slain.connect(shatter)
	combat.enemy_felled.connect(felled)
	combat.player_sys.cut_resolving.connect(begin_cut)
	combat.player_sys.cut_resolved.connect(finish_cut)
	combat.charged_cut.connect(cut)
	combat.blade_cuts.connect(shear)
	combat.melee_contact.connect(melee_touch)
	combat.enemy_contact.connect(enemy_touch)
	combat.herald_cast.connect(herald_cast)
	combat.moth_contact.connect(moth_contact)
	air = AudioStreamPlayer.new()
	air.volume_db = -14.0
	add_child(air)
	contact = AudioStreamPlayer.new()
	contact.volume_db = -9.5
	add_child(contact)
	rite_voice = AudioStreamPlayer.new()
	rite_voice.volume_db = -13.0
	add_child(rite_voice)
	for voice in ["swish","shear","bone","iron","thud","rite","moth"]:
		if mixer:
			if voice == "moth":
				mixer.resolve_stream(voice)
			elif not mixer.stream_cache.has(voice):
				mixer.stream_cache[voice] = texture_of_sound(voice)
		else:
			sounds[voice] = texture_of_sound(voice)
	if not mixer:
		sounds["kill"] = preload("res://audio/kill.wav")
		sounds["elite_kill"] = preload("res://audio/elite_kill.wav")

func camera_offset() -> Vector2:
	if not shake_enabled: return Vector2.ZERO
	if kill_left > 0.:
		var age := KILL_KICK_TIME - kill_left
		var decay := 1. - smoothstep(.032, KILL_KICK_TIME, age)
		return kill_kick * decay * cos(maxf(0.,age-.032)*43.)
	return camera_displacement

func kick_on_kill(direction: Vector2, strength: float) -> void:
	# Several kills on one simulation tick share the strongest camera beat.
	if kill_left > 0.0 and strength <= kill_kick.length() + .01:
		return
	var along := direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	kill_kick = -along * strength
	kill_left = KILL_KICK_TIME

func clear_night_effects() -> void:
	clear_impulse()
	resolving_cut = false
	feedback_left = 0.0
	quick_echo = 0.
	flare_left = 0.0
	wave_left = 0.0
	contact_edge_left = 0.0
	glint.hide()
	wave_view.hide()
	ribbon_view.hide()
	blade_marks.clear()
	light_contacts.clear()
	for fragment in fragments:
		fragment.life = 0.0
		fragment.body.hide()
	air.stop()
	contact.stop()
	rite_voice.stop()

func clear_impulse() -> void:
	weapon_rest = 0.
	fracture_window = 0.
	fractures = 0
	camera_displacement = Vector2.ZERO
	camera_velocity = Vector2.ZERO
	kill_left = 0.
	kill_kick = Vector2.ZERO

func kick(direction: Vector2, force: float) -> void:
	camera_displacement = (camera_displacement - direction * force).limit_length(JOLT_LIMIT)
	camera_velocity += direction * force * 15.0

func shear(_where: Vector2, _direction: Vector2, heavy: bool) -> void:
	var wide: bool = combat.battle.has_method("skill") and combat.battle.skill("blade")>=2
	play_voice(air,"shear" if heavy or wide else "swish")

func melee_touch(where: Vector2, direction: Vector2, weight: float, armored: bool, heavy: bool) -> void:
	var origin: Vector3 = landscape.screen_floor(where, 0.55 if armored else 0.42)
	var axis := Vector3(direction.x,0.0,direction.y).normalized()
	var count := 10 if heavy else 8 if armored else 5
	for index in range(count):
		emit_fragment(origin,index, true, axis * (1.9 if heavy else 0.95))
	if not heavy and combat.battle.has_method("skill") and combat.battle.skill("blade") >= 3:
		quick_echo = .22 if combat.combo > 1 else .11
	if resolving_cut:
		cut_armored = cut_armored or armored
		cut_weight = maxf(cut_weight, weight)
	elif feedback_left <= 0.0:
		kick(direction, (3.8 if heavy else 2.45) * weight)
		play_voice(contact,"thud" if heavy else "iron" if armored else "bone")
		feedback_left = 0.054
	glint.light_color = Color("#ddeeff")
	glint.position = origin + Vector3.UP * 0.11
	if not heavy:
		light_contacts.append(glint.position)
	glint.show()
	flare_left = maxf(flare_left, 0.082 if heavy else 0.057)

func begin_cut() -> void:
	resolving_cut = BattleAudio.polished_feedback()
	cut_weight = 0.0
	cut_armored = false
	cut_kills = 0
	cut_elite = false
	cut_boss = false

func weapon_touch(direction: Vector2, strength: float) -> void:
	if not shake_enabled or not BattleAudio.polished_feedback(): return
	if weapon_rest > 0.:
		# A stronger simultaneous contact can take over the same beat without
		# starting its envelope again as the rest of a volley lands.
		if kill_left > 0. and strength > kill_kick.length():
			var axis := direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
			kill_kick = -axis * strength
		return
	kick_on_kill(direction, strength)
	weapon_rest = .38

func fracture_touch(at: Vector2, newly_ignited: int) -> void:
	if fracture_window <= 0.:
		fractures = 0
		fracture_window = .14
	fractures += 1
	if newly_ignited >= 3 or fractures == 3:
		weapon_touch(combat.watcher.position.direction_to(at), 9.4)

func blade_wave_touch(dir: Vector2, terminal: bool) -> void:
	weapon_touch(dir,8.8 if terminal else 5.8)
	play_voice(rite_voice,"thud")

func finish_cut() -> void:
	if not resolving_cut:
		return
	resolving_cut = false
	if cut_weight <= 0.0:
		return
	var heavy: bool = combat.strike_heavy or combat.combo == 3
	play_voice(contact, "iron" if cut_armored else "bone")
	if cut_kills > 0:
		play_voice(rite_voice, "elite_kill" if cut_elite else "kill")
	elif heavy:
		play_voice(rite_voice, "thud")
	# Resolve one camera accent after the whole sweep, including the strongest victim.
	if cut_elite or heavy or cut_kills >= 2:
		var force := 12. if cut_boss else 9.5 if cut_elite else 7.4 if heavy else 5.5
		weapon_touch(combat.strike_facing, force)
	feedback_left = 0.055

func enemy_touch(where: Vector2, direction: Vector2, heavy: bool) -> void:
	var origin: Vector3 = landscape.screen_floor(where,0.2)
	for index in range(5 if heavy else 3):
		emit_fragment(origin,index,false,Vector3(direction.x,0.0,direction.y)*0.52)
	if feedback_left <= 0.0:
		kick(direction,2.7 if heavy else 0.92)
		play_voice(contact,"thud" if heavy else "bone")
		feedback_left = 0.052

func herald_cast(where: Vector2, doused: PackedVector2Array) -> void:
	var origin: Vector3 = landscape.screen_floor(where,0.31)
	for index in range(12):
		emit_fragment(origin,index,true,Vector3.UP*0.57,curse_pigment)
	for site in doused:
		var bowl: Vector3 = landscape.screen_floor(site,0.80)
		for index in range(7):
			var tip := Vector3.UP * (0.60 + 0.14 * index)
			emit_fragment(bowl,index,true,tip,curse_pigment if index % 3 == 0 else null)
	var player: Vector2 = combat.watcher.position
	var force := 1.0 - smoothstep(160.0, 410.0, player.distance_to(where))
	if force > 0.0:
		kick(where.direction_to(player),1.33*force)
	rite_voice.volume_db = lerpf(-24.0,-13.0,force)
	play_voice(rite_voice,"rite")

func moth_contact(where: Vector2, direction: Vector2, destination: int, _moth: Node2D) -> void:
	var point := moth_impact_origin(where, destination)
	var incoming := Vector3(direction.x,0.0,direction.y).normalized()
	for index in range(11):
		emit_fragment(point,index,true,incoming * 1.1 + Vector3.UP * 0.56)
	for index in range(3):
		emit_fragment(point,index,false,incoming * 0.46)
	glint.position = point
	glint.show()
	flare_left = maxf(flare_left,0.078)
	var player: Vector2 = combat.watcher.position
	var intensity := 1.0 - smoothstep(82.0, 320.0, player.distance_to(where))
	if intensity > 0.0 and feedback_left <= 0.0:
		kick(direction,1.52*intensity)
		feedback_left = 0.052
	play_voice(contact,"moth")

func moth_impact_origin(where: Vector2, destination: int) -> Vector3:
	var field = combat.battle
	if field.scenery == null:
		return landscape.screen_floor(where,0.85)
	if destination == combat.MothDestination.LANTERN:
		var lamp: Node3D = field.scenery.puppets.lantern_mount
		if is_instance_valid(lamp):
			return to_local(lamp.to_global(Vector3(0.0,-0.14,0.0)))
	elif destination == combat.MothDestination.BRAZIER:
		var index: int = field.slot_points.find(where)
		if index >= 0:
			var bowl: Node3D = field.scenery.reliquary.cradles[index]
			return to_local(bowl.to_global(Vector3.UP*0.49))
	return landscape.screen_floor(where,0.43)

func play_voice(player: AudioStreamPlayer, title: String) -> void:
	if mixer:
		mixer.play_cue(title)
		return
	player.stream = sounds[title]
	player.pitch_scale = random.randf_range(0.95,1.09)
	player.play()

func texture_of_sound(title: String) -> AudioStreamWAV:
	var swoosh := title in ["swish","shear"]
	var hollow := title in ["bone","thud"]
	var duration := 0.14 if title == "swish" else 0.23 if title == "shear" else 0.26 if title == "thud" else 0.34 if title == "rite" else 0.18
	var count := roundi(duration * SAMPLE_RATE)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	var bytes := PackedByteArray()
	bytes.resize(count*2)
	var source := RandomNumberGenerator.new()
	source.seed = 31429 + title.hash()
	var low := 0.0
	var phase := 0.0
	for sample in range(count):
		var t := float(sample)/SAMPLE_RATE
		var fraction := float(sample)/count
		var raw := source.randf_range(-1.0,1.0)
		low += (raw-low) * (0.12 if swoosh else 0.28)
		var output := 0.0
		if swoosh:
			var swell := sin(PI*fraction) ** 1.45
			var crisp := 0.39 if title == "swish" else 0.27
			output = (low*1.85 + (raw-low)*crisp)*swell*0.68
		elif hollow:
			var drift := (130.0 if title == "bone" else 105.0) * (0.59+0.41*exp(-t*24.0))
			phase += TAU*drift/SAMPLE_RATE
			var skin := sin(phase)*exp(-t*(43.0 if title == "bone" else 30.0))
			var crack := (raw*0.29 + low*1.05)*exp(-t*112.0)
			output = (skin*0.51 + crack + sin(TAU*485.0*t)*exp(-t*80.0)*0.14)*0.86
		elif title == "rite":
			var note := sin(TAU * (102.0*t - 62.0*t*t)) * 0.61 + sin(TAU * 137.0*t) * 0.23
			output = note * smoothstep(0.0,0.032,t) * exp(-t*12.0) + low * exp(-t*26.0) * 0.19
		elif title == "moth":
			var thump := sin(TAU * (155.0*t - 220.0*t*t)) * exp(-t*34.0)
			var sizzle := (raw-low) * exp(-t*59.0) * (0.43 + 0.26*sin(t*570.0))
			output = thump*0.44 + sizzle + low * exp(-t*19.0)*0.18
		else:
			var clang := (sin(TAU*1368.0*t)*0.26 + sin(TAU*1893.0*t)*0.16 + sin(TAU*2461.0*t)*0.14)*exp(-t*39.0)
			output = (clang + raw*exp(-t*156.0)*0.32 + sin(TAU*212.0*t)*exp(-t*93.0)*0.23)*0.87
		var onset := minf(1.0,t*1000.0)*(1.0-smoothstep(0.82,1.0,fraction))
		bytes.encode_s16(sample*2,roundi(clampf(output*onset,-0.90,0.90)*32767.0))
	stream.data = bytes
	return stream

func cut(where: Vector2, direction: Vector2) -> void:
	wave_origin = where
	wave_direction = direction.angle()
	wave_reach = combat.player_sys.sword_reach(true,combat.combo)
	if combat.battle.has_method("skill"):
		var arc := acos(combat.player_sys.sword_cone(true,combat.combo))
		wave_angles = Vector2(-arc,arc)
	wave_left = WAVE_TIME

func step_wave(delta: float) -> void:
	if wave_left <= 0.0:
		wave_view.hide()
		return
	var lifetime := wave_left / WAVE_TIME
	wave_left -= delta
	var progress := 1.0 - lifetime
	var reach := wave_reach*lerpf(.394,1.,1.-lifetime*lifetime)
	wave.clear_surfaces()
	wave.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for sample in range(23):
		var blend := float(sample) / 22.0
		var angle := wave_direction + lerpf(wave_angles.x,wave_angles.y,blend)
		var point := wave_origin + Vector2.from_angle(angle) * reach
		var broad := sin(PI * blend)
		var lift := 0.36 + broad * (0.26 - progress * 0.2)
		wave.surface_set_color(Color(0.17, 0.43, 0.85, lifetime * broad * 0.07))
		wave.surface_add_vertex(landscape.screen_floor(point.lerp(wave_origin, broad * 0.24), lift - 0.16))
		wave.surface_set_color(Color(0.77, 0.91, 1.0, lifetime * broad * 0.74))
		wave.surface_add_vertex(landscape.screen_floor(point, lift))
	wave.surface_end()
	wave_view.show()

func trace_blade(delta: float, grip: Node3D, swinging: bool, heavy: bool) -> void:
	swinging = swinging and combat.blade_is_released()
	quick_echo = maxf(0.,quick_echo-delta)
	var charge_fraction := clampf(float(combat.player_sys.charge_seconds)/.42,0.,1.)
	var charged: bool = combat.player_sys.charge_started and charge_fraction > .12 and combat.battle.has_method("skill") and combat.battle.skill("blade") >= 4
	contact_edge_left = maxf(0.0, contact_edge_left - delta)
	for index in range(blade_marks.size() - 1, -1, -1):
		blade_marks[index].life -= delta
		if blade_marks[index].life <= 0.0:
			blade_marks.remove_at(index)
	if swinging:
		var root := to_local(grip.to_global(Vector3(0.0, 0.33, 0.0)))
		var edge := to_local(grip.to_global(Vector3(0.0, 0.73, 0.0)))
		if not light_contacts.is_empty() and not heavy:
			capture_contact_edge(edge)
		var rim := edge + (edge - root) * (0.30 if heavy else 0.12)
		rim.y = maxf(0.06, rim.y)
		if blade_marks.is_empty() or rim.distance_squared_to(blade_marks[-1].rim) > 0.002:
			var mark := BladeMark.new()
			mark.center = root
			mark.rim = rim
			if BattleAudio.polished_feedback():
				var timing: Vector3 = combat.strike_timing
				var phase := clampf((float(combat.strike_clock) - timing.x) / maxf(timing.y, 0.001), 0.0, 1.0)
				mark.brightness = 0.14 + 0.91 * sin(PI * phase)
				if heavy:
					mark.center = root.lerp(rim, -0.22)
			blade_marks.append(mark)
			if blade_marks.size() > 9:
				blade_marks.pop_front()
	light_contacts.clear()
	if blade_marks.size() < 2 and contact_edge_left <= 0.0 and not charged:
		ribbon_view.hide()
		return
	ribbon.clear_surfaces()
	if blade_marks.size() >= 2:
		ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for mark in blade_marks:
			var alpha := pow(mark.life / STREAK_TIME, 1.35) * mark.brightness
			ribbon.surface_set_color(Color(0.21, 0.45, 0.81, alpha * 0.03))
			ribbon.surface_add_vertex(mark.center)
			ribbon.surface_set_color(Color(0.79, 0.94, 1.0, alpha * 0.75))
			ribbon.surface_add_vertex(mark.rim)
		ribbon.surface_end()
		if quick_echo > 0.:
			ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for mark in blade_marks:
				var strength := clampf(mark.life/STREAK_TIME,0.,1.) * quick_echo/.22
				ribbon.surface_set_color(Color(0.40,.72,1.,.40*strength))
				ribbon.surface_add_vertex(mark.center.lerp(mark.rim,.64)+Vector3.UP*.055)
				ribbon.surface_set_color(Color(.86,.95,1.,.78*strength))
				ribbon.surface_add_vertex(mark.center.lerp(mark.rim,.70)+Vector3.UP*.055)
			ribbon.surface_end()
	if charged:
		var hilt := to_local(grip.to_global(Vector3(0,.17,0)))
		var tip := hilt.lerp(to_local(grip.to_global(Vector3(0,.82,0))),charge_fraction)
		var spine := (tip-hilt).cross(Vector3.FORWARD).normalized()*.036
		ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		ribbon.surface_set_color(Color(.41+.50*charge_fraction,.81,1.,.32+.61*charge_fraction))
		for p in [hilt, hilt.lerp(tip,.65)-spine, hilt.lerp(tip,.65)+spine, tip]:
			ribbon.surface_add_vertex(p)
		ribbon.surface_end()
	if contact_edge_left > 0.0:
		draw_contact_edge()
	ribbon_view.show()

func capture_contact_edge(tip: Vector3) -> void:
	var camera: Camera3D = landscape.camera
	var tip_on_screen := camera.unproject_position(to_global(tip))
	var player: Vector2 = combat.watcher.position
	var furthest := 75.0 ** 2
	for target in light_contacts:
		var ground := camera.unproject_position(to_global(Vector3(target.x, 0.0, target.z)))
		var distance := player.distance_squared_to(ground)
		var gap := tip_on_screen.distance_to(camera.unproject_position(to_global(target)))
		if distance <= furthest or gap < 14.0 or gap > 56.0:
			continue
		furthest = distance
		contact_edge_start = tip.move_toward(target, -0.04)
		contact_edge_end = target
		contact_edge_left = CONTACT_EDGE_TIME

func draw_contact_edge() -> void:
	var camera: Camera3D = landscape.camera
	var tangent := contact_edge_end - contact_edge_start
	var across := tangent.cross(camera.global_basis.z).normalized()
	if across.y < 0.0:
		across = -across
	var alpha := pow(contact_edge_left / CONTACT_EDGE_TIME, 1.7)
	ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in range(7):
		var along := float(index) / 6.0
		var point := contact_edge_start.lerp(contact_edge_end, along) + across * sin(PI * along) * 0.08
		var width := lerpf(0.060, 0.006, along)
		ribbon.surface_set_color(Color(0.21, 0.45, 0.81, alpha * 0.12))
		ribbon.surface_add_vertex(point - across * width)
		ribbon.surface_set_color(Color(0.79, 0.94, 1.0, alpha * lerpf(0.67, 0.37, along)))
		ribbon.surface_add_vertex(point)
	ribbon.surface_end()

func strike(where: Vector2, species: int, flame: bool) -> void:
	var origin: Vector3 = landscape.screen_floor(where, 0.47 if species == 1 else 0.31)
	if flare_left <= 0.045:
		glint.light_color = Color("#fd774a") if flame else Color("#c7e1f1")
		glint.position = origin + Vector3.UP * 0.15
		flare_left = 0.11 if flame else 0.085
		glint.show()
		glint.light_energy = 0.85
	for index in 3:
		emit_fragment(origin, index, true, Vector3.ZERO, cinder_chip if flame else steel_chip)

func shatter(_species: int, _xp: int, where: Vector2) -> void:
	if BattleAudio.polished_feedback():
		return
	var origin: Vector3 = landscape.screen_floor(where, 0.32)
	for index in range(7):
		emit_fragment(origin, index, index < 2)

func felled(foe: Node2D) -> void:
	if not BattleAudio.polished_feedback():
		return
	var boss: bool = not foe.boss_title.is_empty()
	# On hunt/side maps the whole wave receives elite stats. Reserve the
	# death accent there for identifiable heavy enemies and named bosses.
	var elite: bool = boss or (foe.elite and (not combat.battle.elite or foe.kind in [
		combat.Enemy.COLOSSUS, combat.Enemy.BELL, combat.Enemy.HERALD]))
	var direction: Vector2 = combat.strike_facing if resolving_cut else combat.watcher.position.direction_to(foe.position)
	var axis := Vector3(direction.x, 0.0, direction.y)
	var origin: Vector3 = landscape.screen_floor(foe.position, 0.65 if elite else 0.42)
	for i in range(13 if boss else 10 if elite else 6):
		var fragment := emit_fragment(origin, i, i < 2, axis * (2.8 if elite else 1.9))
		if i >= 2 and combat.battle.has_method("field_point"):
			sculpt_remains(fragment,foe.kind)
	if resolving_cut:
		cut_kills += 1
		cut_elite = cut_elite or elite
		cut_boss = cut_boss or boss
	elif elite or feedback_left <= 0.0:
		var proximity := 1.0 - smoothstep(100.0, 480.0, combat.watcher.position.distance_to(foe.position))
		if elite and proximity > 0.05:
			kick_on_kill(direction, proximity * (11.0 if boss else 9.0))
		play_voice(rite_voice, "elite_kill" if elite else "kill")
		feedback_left = 0.08

func sculpt_remains(piece: Fragment, kind: int) -> void:
	piece.body.material_override = remains_materials[kind]
	match kind:
		EnemyKind.CRAWLER:
			piece.size *= Vector3(.70,.80,2.6)
		EnemyKind.SHADE,EnemyKind.HEXER:
			piece.size *= Vector3(.58,.86,2.8)
			piece.velocity.y *= 1.22
		EnemyKind.MOTH:
			piece.size *= Vector3(2.1,.25,1.42)
			piece.tumble *= 1.65
			piece.velocity.y *= 1.35
		EnemyKind.COLOSSUS,EnemyKind.HERALD:
			piece.size *= Vector3(1.68,1.42,2.05)
		EnemyKind.BELL:
			piece.size *= Vector3(1.92,.38,2.11)
	var landing := piece.body.position + piece.velocity*piece.duration*.78
	piece.floor_y = combat.battle.floor_at(combat.battle.field_point(landing),.026).y

func emit_fragment(origin: Vector3, index: int, spark: bool, directional := Vector3.ZERO,
		pigment: StandardMaterial3D = null) -> Fragment:
	var fragment := fragments[cursor]
	cursor = (cursor + 1) % fragments.size()
	var angle := float(index) * 2.399 + random.randf_range(-0.37, 0.37)
	var spread := random.randf_range(1.7, 3.5) if spark else random.randf_range(0.6, 1.9)
	fragment.velocity = Vector3(cos(angle) * spread, random.randf_range(1.1, 2.9), sin(angle) * spread) + directional
	fragment.tumble = Vector3(random.randf_range(-8.0, 8.0), 1.4, random.randf_range(-9.0, 9.0))
	fragment.spark = spark
	fragment.floor_y = .042
	fragment.duration = random.randf_range(0.12, 0.25) if spark else random.randf_range(0.36, 0.66)
	fragment.life = fragment.duration
	var width := random.randf_range(0.022, 0.041) if spark else random.randf_range(0.043, 0.102)
	fragment.size = Vector3(width, width * 0.9, width * (3.5 if spark else 1.2))
	fragment.body.position = origin + Vector3(cos(angle), 0.0, sin(angle)) * 0.08
	fragment.body.look_at(fragment.body.global_position + fragment.velocity)
	fragment.body.scale = fragment.size
	fragment.body.material_override = pigment if pigment != null else (warm_materials if spark else chalk_materials)[index % SPARK_COLORS.size()]
	fragment.body.show()
	return fragment

func step(delta: float) -> void:
	weapon_rest = maxf(0.,weapon_rest-delta)
	fracture_window = maxf(0.,fracture_window-delta)
	kill_left = maxf(0.,kill_left-delta)
	feedback_left = maxf(0.0,feedback_left - delta)
	camera_velocity += -camera_displacement*490.0*delta
	camera_velocity *= exp(-delta*25.0)
	camera_displacement = (camera_displacement + camera_velocity*delta).limit_length(JOLT_LIMIT)
	if camera_velocity.length_squared() + camera_displacement.length_squared() < 0.004:
		camera_displacement = Vector2.ZERO
		camera_velocity = Vector2.ZERO
	step_wave(delta)
	if flare_left > 0.0:
		flare_left = maxf(0.0, flare_left - delta)
		glint.light_energy = flare_left * 8.0
		glint.visible = flare_left > 0.0
	for fragment in fragments:
		if fragment.life <= 0.0:
			continue
		fragment.life -= delta
		if fragment.life <= 0.0:
			fragment.body.hide()
			continue
		fragment.velocity.y -= delta * (4.2 if fragment.spark else 11.0)
		fragment.body.position += fragment.velocity * delta
		if not fragment.spark:
			if fragment.body.position.y < fragment.floor_y:
				fragment.body.position.y = fragment.floor_y
				fragment.velocity = Vector3(fragment.velocity.x * 0.39, 0.0, fragment.velocity.z * 0.39)
			else:
				fragment.body.rotation += fragment.tumble * delta
		fragment.body.scale = fragment.size * clampf(fragment.life / fragment.duration * 3.6, 0.02, 1.0)
