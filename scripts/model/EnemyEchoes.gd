extends Node3D
## Wounds, death silhouettes and attack tells share one camera-facing draw.
## Simulation owns all damage and timing; this layer only reads the actual actor.
const Enemy := preload("res://scripts/entities/EnemyController.gd")
const EnemySystem := preload("res://scripts/entities/EnemySystem.gd")
const ECHO_SHADER := preload("res://scripts/model/enemy_echo.gdshader")
const FAULT_SHADER := preload("res://scripts/model/ossuary_fault.gdshader")
const IMPACT_LIMIT := 20
const TELL_LIMIT := 12
const VISIBLE_RANGE := 525.
const FAULT_SECTORS := 16
const FAULT_RINGS := 3
const SLAB_COUNT := 12
const HURT := 0
const BREAK := 1
const TELL := 2

class Echo:
	var center: Vector3
	var span: float
	var kind: int
	var phase: int
	var seed_value: float
	var age := 0.
	var duration: float
	var priority: int

var field: Node2D
var stamps := MultiMesh.new()
var events: Array[Echo] = []
var stamp_count := 0
var clock := 0.
var fault: MeshInstance3D
var fault_material := ShaderMaterial.new()
var fault_source := 0
var fault_seen := false
var fault_discharged := false
var fault_origin := Vector2.INF
var fault_direction := Vector2.ZERO
var slabs := MultiMesh.new()
var slab_roots := PackedVector3Array()
var slab_directions := PackedVector3Array()
var slab_time := 1.

func setup(owner_field: Node2D) -> void:
	field = owner_field
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	var ink := ShaderMaterial.new()
	ink.shader = ECHO_SHADER
	card.material = ink
	stamps.transform_format = MultiMesh.TRANSFORM_3D
	stamps.use_custom_data = true
	stamps.mesh = card
	stamps.instance_count = IMPACT_LIMIT + TELL_LIMIT
	stamps.visible_instance_count = 0
	var sheet := MultiMeshInstance3D.new()
	sheet.name = "Bone, wing and soul traces"
	sheet.multimesh = stamps
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.set_meta("occlusion_opaque",true)
	add_child(sheet)
	fault_material.shader = FAULT_SHADER
	fault = MeshInstance3D.new()
	fault.name = "Ossuary slam footprint"
	fault.material_override = fault_material
	fault.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fault.set_meta("occlusion_opaque",true)
	add_child(fault)
	fault.hide()
	slabs.transform_format = MultiMesh.TRANSFORM_3D
	slabs.mesh = make_slab()
	slabs.instance_count = SLAB_COUNT
	slabs.visible_instance_count = 0
	var rubble := MultiMeshInstance3D.new()
	rubble.name = "Fractured red stone"
	rubble.multimesh = slabs
	rubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rubble.set_meta("occlusion_opaque",true)
	add_child(rubble)

func clear() -> void:
	events.clear()
	stamps.visible_instance_count = 0
	fault_source = 0
	fault.hide()
	slab_time = 1.
	slabs.visible_instance_count = 0

func begin_frame(delta: float) -> void:
	clock += delta
	stamp_count = 0
	fault_seen = false
	advance_slabs(delta)
	for i in range(events.size()-1,-1,-1):
		var echo := events[i]
		echo.age += delta
		if echo.age >= echo.duration: events.remove_at(i)

func can_show(foe: Enemy) -> bool:
	return (foe.kind != Enemy.SHADE or foe.lit) and foe.position.distance_squared_to(field.player) < VISIBLE_RANGE**2

func observe(foe: Enemy, rig: Dictionary) -> void:
	var previous_health: float = rig.get("echo_hp",foe.max_health)
	rig.echo_hp = foe.health
	if not can_show(foe) or not rig.root.visible: return
	if not foe.is_boss and foe.health < previous_health-1. and foe.hit > 0. and clock >= float(rig.get("echo_cooldown",0.)):
		start_echo(foe,rig,HURT)
		rig.echo_cooldown = clock + .18
	if foe.is_ossuary_champion(): show_fault(foe)
	if foe.frozen_left > 0. or stamp_count >= TELL_LIMIT: return
	var amount := 0.
	if foe.tell > 0.:
		amount = 1.-foe.tell/foe.tell_span
	if foe.kind == Enemy.MOTH:
		amount = foe.get_meta(&"moth_dive",0.)
	elif foe.kind == Enemy.BELL:
		amount = maxf(amount,foe.charge/1.35)
	elif foe.kind == Enemy.HEXER:
		amount = maxf(amount,foe.charge)
	elif foe.kind == Enemy.HERALD:
		amount = maxf(amount,1.-foe.special/field.combat.HERALD_WARNING)
	if amount <= .04: return
	var root: Node3D = rig.root
	var origin: Vector3 = root.position
	if rig.has("palms"):
		var palm: Node3D = rig.palms[0 if foe.kind == Enemy.HERALD else 1]
		origin = to_local(palm.global_position)
	# Heavier signs remain legible above the weapon; ordinary claws are brief and small.
	var span := root.scale.y * (1.13 if foe.kind in [Enemy.BELL,Enemy.HEXER,Enemy.HERALD] else .78)
	write_stamp(origin,span,foe.kind,TELL,clampf(amount,0.,1.),seed_for(foe))

func start_echo(foe: Enemy, rig: Dictionary, phase: int) -> void:
	if not can_show(foe): return
	var rank := int(phase == BREAK)+int(foe.elite)+2*int(not foe.boss_title.is_empty())
	if events.size() >= IMPACT_LIMIT:
		var eviction := -1
		for i in events.size():
			if events[i].priority <= rank:
				eviction = i
				break
		if eviction < 0: return
		events.remove_at(eviction)
	var echo := Echo.new()
	var figure: Node3D = rig.root
	var lift := 0. if foe.kind == Enemy.MOTH else .58*figure.scale.y
	echo.center = figure.position + Vector3.UP*lift
	echo.span = figure.scale.y * (2.13 if phase == BREAK else 1.26)
	echo.kind = foe.kind
	echo.phase = phase
	echo.duration = .52 if phase == BREAK else .24
	if not foe.boss_title.is_empty() and phase == BREAK:
		echo.span *= 1.28
		echo.duration = .72
	echo.seed_value = seed_for(foe)
	echo.priority = rank
	events.append(echo)

func seed_for(foe: Enemy) -> float:
	return float(foe.get_instance_id()%997)/997.

func finish_frame() -> void:
	for echo in events:
		var t := echo.age/echo.duration
		var lift := Vector3.UP*.14*t if echo.phase == BREAK else Vector3.ZERO
		write_stamp(echo.center+lift,echo.span,echo.kind,echo.phase,t,echo.seed_value)
	stamps.visible_instance_count = stamp_count
	if not fault_seen and fault_source != 0:
		fault_source = 0
		fault.hide()

func write_stamp(origin: Vector3, span: float, kind: int, phase: int, progress: float, seed_value: float) -> void:
	stamps.set_instance_transform(stamp_count,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*span),origin))
	stamps.set_instance_custom_data(stamp_count,Color(float(kind),progress,float(phase),seed_value))
	stamp_count += 1

func show_fault(foe: Enemy) -> void:
	var preparing := foe.tell > 0. and foe.attack_target == Enemy.TARGET_PLAYER
	if not preparing and (foe.attack_pose <= 0. or fault_source != foe.get_instance_id()): return
	if preparing:
		var fresh := not fault.visible or fault_source != foe.get_instance_id() or fault_discharged
		if fresh or foe.position.distance_squared_to(fault_origin) > 1.**2 or foe.facing.dot(fault_direction)<.999:
			rebuild_fault(foe.position,foe.facing)
		fault_source = foe.get_instance_id()
	elif not fault_discharged:
		break_ground(foe)
	fault_seen = true
	fault_discharged = not preparing
	fault_material.set_shader_parameter("released",fault_discharged)
	var progress := 1.-foe.tell/foe.tell_span if preparing else 1.-foe.attack_pose/foe.attack_recovery
	fault_material.set_shader_parameter("progress",clampf(progress,0.,1.))
	fault.show()

func rebuild_fault(origin: Vector2, direction: Vector2) -> void:
	fault_origin = origin
	fault_direction = direction
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	# Match the real heavy strike cone, including terrain and bridge elevation.
	var half_angle := acos(.13)
	for ring in range(FAULT_RINGS+1):
		var fraction := float(ring)/FAULT_RINGS
		for section in range(FAULT_SECTORS+1):
			var angle := lerpf(-half_angle,half_angle,float(section)/FAULT_SECTORS)
			var sample := origin+direction.rotated(angle)*EnemySystem.OSSUARY_SLAM_REACH*fraction
			points.append(field.floor_at(sample,.042))
			uvs.append(Vector2(.5,.5)+Vector2(sin(angle),cos(angle))*.5*fraction)
			if ring > 0 and section > 0:
				var tip := points.size()-1
				var foot := tip-FAULT_SECTORS-1
				indices.append_array(PackedInt32Array([foot-1,foot,tip,foot-1,tip,tip-1]))
	var surfaces := []
	surfaces.resize(Mesh.ARRAY_MAX)
	surfaces[Mesh.ARRAY_VERTEX] = points
	surfaces[Mesh.ARRAY_TEX_UV] = uvs
	surfaces[Mesh.ARRAY_INDEX] = indices
	var ground := ArrayMesh.new()
	ground.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surfaces)
	fault.mesh = ground

func break_ground(foe: Enemy) -> void:
	slab_time = 0.
	slab_roots.clear()
	slab_directions.clear()
	for i in SLAB_COUNT:
		var radius := (0.44 if i < 5 else .83) + .09*sin(i*11.7)
		var arc_fraction := float(i)/4. if i < 5 else float(i-5)/6.
		var axis := foe.facing.rotated(lerpf(-1.34,1.34,arc_fraction))
		slab_directions.append(Vector3(axis.x,0.,axis.y))
		slab_roots.append(field.floor_at(foe.position+axis*EnemySystem.OSSUARY_SLAM_REACH*radius,.04))
	advance_slabs(0.)

func advance_slabs(delta: float) -> void:
	if slab_time >= 1.: return
	slab_time = minf(1.,slab_time+delta/.59)
	if slab_time >= 1.:
		slabs.visible_instance_count = 0
		return
	for i in SLAB_COUNT:
		var axis := slab_directions[i]
		var t := clampf((slab_time-(.08 if i >= 5 else 0.))/.92,0.,1.)
		var height := (.54+.33*cos(i*8.1))*(1.-smoothstep(.26,.92,t))*smoothstep(0.,.13,t)
		var width := .5-.25*t
		var side := Vector3.UP.cross(axis)
		var lean := Basis(side,.12+.65*t)
		var shape := (lean*Basis(side,Vector3.UP,axis)).scaled_local(Vector3(width,maxf(.004,height),width))
		var root := slab_roots[i]+axis*t*.38+Vector3.UP*(sin(PI*t)*.32-.24*t)
		var spread := smoothstep(0.,.10,t)*(1.-smoothstep(.58,.92,t))
		shape = shape.scaled_local(Vector3(maxf(.01,spread),1.,maxf(.01,spread)))
		slabs.set_instance_transform(i,Transform3D(shape,root))
	slabs.visible_instance_count = SLAB_COUNT

func make_slab() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := StandardMaterial3D.new()
	stone.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stone.vertex_color_use_as_albedo = true
	stone.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(stone)
	var base := PackedVector3Array([Vector3(-.34,0.,-.42),Vector3(.48,0.,-.18),Vector3(.24,0.,.46),Vector3(-.45,0.,.29)])
	var tip := Vector3(.09,1.,.21)
	for i in base.size():
		var next := (i+1)%base.size()
		surface.set_color(Color("#381627") if i%2 == 0 else Color("#792732"))
		surface.add_vertex(base[i])
		surface.set_color(Color("#ff8059"))
		surface.add_vertex(tip)
		surface.set_color(Color("#ca4148") if i%2 == 0 else Color("#53222a"))
		surface.add_vertex(base[next])
	return surface.commit()
