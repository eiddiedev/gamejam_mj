extends Node3D
## Fire and ice share instanced draws. Each stationary scorch caches its terrain mesh.
var flames := MultiMesh.new()
var plates := MultiMesh.new()
var flame_count := 0
var plate_count := 0
var fire_paint := ShaderMaterial.new()
var scorch_views: Array[MeshInstance3D] = []
var scorch_count := 0
var scorch_paint := ShaderMaterial.new()

func setup() -> void:
	scorch_paint.shader = preload("res://scripts/valley/look/oil_scorch.gdshader")
	var flame := BoxMesh.new()
	fire_paint.shader = preload("res://scripts/valley/look/affliction_flame.gdshader")
	fire_paint.render_priority = 2
	flame.material = fire_paint
	prepare_batch(flames,flame,512)
	var ice := crystal_mesh()
	var glaze := ShaderMaterial.new()
	glaze.shader = preload("res://scripts/valley/look/affliction_ice.gdshader")
	ice.surface_set_material(0,glaze)
	prepare_batch(plates,ice,512)

func prepare_batch(batch: MultiMesh, mesh: Mesh, capacity: int) -> void:
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = capacity
	batch.visible_instance_count = 0
	var view := MultiMeshInstance3D.new()
	view.multimesh = batch
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)

func begin_frame(clock: float) -> void:
	if flame_count: flames.visible_instance_count = 0
	if plate_count: plates.visible_instance_count = 0
	flame_count = 0
	plate_count = 0
	for i in scorch_count: scorch_views[i].hide()
	scorch_count = 0
	fire_paint.set_shader_parameter("watch_time",clock)

func finish_frame() -> void:
	flames.visible_instance_count = flame_count
	plates.visible_instance_count = plate_count

func scorch(mesh: ArrayMesh, point: Vector3, phase: float, hot: bool, fade: float) -> void:
	if scorch_count == scorch_views.size():
		var view := MeshInstance3D.new()
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.material_override = scorch_paint
		add_child(view)
		scorch_views.append(view)
	var view := scorch_views[scorch_count]
	if view.mesh != mesh:
		view.mesh = mesh
		view.position = point
		view.set_instance_shader_parameter("seed",phase)
	view.set_instance_shader_parameter("heat",float(hot))
	view.set_instance_shader_parameter("opacity",fade)
	view.show()
	scorch_count += 1

func flame(point: Vector3, width: float, height: float, phase: float, strength: float, drift := Vector2.ZERO, slope := Vector2.ZERO) -> void:
	if flame_count >= flames.instance_count: return
	var frame := Basis(Vector3(width,width*slope.x,0.),Vector3.UP*height,Vector3(0.,slope.y*width,width))
	flames.set_instance_transform(flame_count,Transform3D(frame,point))
	flames.set_instance_custom_data(flame_count,Color(phase,strength,drift.x,drift.y))
	flame_count += 1

func plate(point: Vector3, basis: Basis, size: Vector3, frost: float, opacity: float, crack: float, phase: float) -> void:
	if plate_count >= plates.instance_count: return
	plates.set_instance_transform(plate_count,Transform3D(basis.scaled_local(size),point))
	plates.set_instance_custom_data(plate_count,Color(frost,opacity,crack,phase))
	plate_count += 1

func crystal_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strips: Array[PackedVector3Array] = []
	for row: Vector3 in [Vector3(.03,-.54,.15),Vector3(.90,-.36,.28),Vector3(1.,.18,0.),Vector3(.55,.46,.22),Vector3(.025,.62,.20)]:
		var ring := PackedVector3Array()
		for i in 7:
			var angle := TAU*i/7.+row.z
			var radius := row.x*(.88+.12*cos(i*3.2))
			ring.append(Vector3(cos(angle)*radius+.07*row.y,row.y,sin(angle)*radius))
		strips.append(ring)
	for r in range(1,strips.size()):
		for i in 7:
			var j := (i+1)%7
			facet(surface,strips[r-1][i],strips[r][j],strips[r][i])
			facet(surface,strips[r-1][i],strips[r-1][j],strips[r][j])
	return surface.commit()

func facet(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (a-c).cross(b-c).normalized()
	surface.set_normal(normal)
	surface.set_uv(Vector2.ZERO)
	surface.add_vertex(a)
	surface.set_uv(Vector2.RIGHT)
	surface.add_vertex(b)
	surface.set_uv(Vector2.DOWN)
	surface.add_vertex(c)

func draw_actor(look, foe, rig: Dictionary) -> void:
	if rig.is_empty() or not rig.root.visible or (foe.kind == foe.SHADE and not foe.lit): return
	var root: Node3D = rig.root
	var basis := root.global_basis.orthonormalized()
	var size := root.global_basis.get_scale().y
	var chest := root.global_position
	if rig.has("chest"): chest = rig.chest.to_global(Vector3(0.,.23,0.))
	var reveal := float(rig.get("reveal",1.))
	var heat := clampf(maxf(foe.lamp_brand_left,foe.burned)*5.,0.,1.)
	var phase := float(foe.get_instance_id()%257)*.37
	if heat > 0.:
		var velocity: Vector3 = rig.get("velocity",Vector3.ZERO)
		var trail := -Vector2(velocity.x,velocity.z).limit_length(3.)/3.
		# A frozen victim holds its fire low enough that the ice stays visible.
		var height := size*(.66 if foe.frozen_left>0. else .98)
		if foe.dawn_burn_left > 0.:
			height *= lerpf(1., 1.8, 1. - foe.dawn_burn_left / foe.DAWN_BURN_SECONDS)
		flame(chest-basis.y*.18*size,.66*size,height,phase,heat*reveal,trail)
		if rig.has("arms"):
			var arm: Node3D = rig.arms[0]
			flame(arm.global_position,.38*size,height*.69,phase+2.4,heat*reveal,trail)
		if not look.valley.power_saver and rig.has("knees"):
			flame(rig.knees[1].global_position,.39*size,height*.74,phase+4.2,heat*reveal,trail)
	var thaw: float = 1.-clampf(foe.thaw_left/.28,0.,1.) if foe.thaw_left>0. else 0.
	var frost: float = 1. if foe.frozen_left>0. or foe.thaw_left>0. else clampf(.22+foe.frost_exposure*.59,0.,.92) if foe.lamp_frost_left>0. else 0.
	if frost<=0.: return
	var coat := reveal*(1.-thaw)
	var right := basis.x
	var foot := chest - basis.y*.38*size
	if rig.has("knees"): foot = rig.knees[0].global_position
	var crack := thaw if thaw>0. else 1.-clampf(foe.frozen_left/.28,0.,1.) if foe.frozen_left>0. else 0.
	if rig.has("chest"): basis = rig.chest.global_basis.orthonormalized()
	plate(chest+basis.y*(.08+thaw*.18)*size,basis,Vector3(.35,.78,.25)*size,frost,coat,crack,phase)
	plate(chest+right*(.22+.32*thaw)*size,basis.rotated(right,.42),Vector3(.13,.52,.16)*size,frost,coat,crack,phase)
	plate(foot-right*thaw*.35*size,basis,Vector3(.16,.57,.15)*size,frost,coat,crack,phase+1.)
	if frost>.6 and rig.has("head"):
		plate(rig.head.to_global(Vector3(.0,.09,.0))+basis.y*.22*thaw*size,basis,Vector3(.19,.42,.19)*size,frost,coat,crack,phase)

func draw_shatter(look, mark: Dictionary) -> void:
	var t := clampf(1.-float(mark.left)/mark.duration,0.,1.)
	var start: Vector3 = look.screen_floor(mark.a,.77)
	for i in (7 if look.valley.power_saver else 12):
		var angle: float = i*2.4+mark.a.x*.013
		var ray := Vector3(cos(angle),0.,sin(angle))
		var velocity := (.72+.25*(i%4))*t
		var at := start+ray*velocity+Vector3.UP*(t*(1.6+.5*(i%3))-4.*t*t)
		var spin := Basis(ray.cross(Vector3.UP),angle+t*6.)
		plate(at,spin,Vector3(.07,.25,.065)*(1.1-.65*t),1.,1.-t,1.,angle)
		if i%3==0:
			var side := ray.cross(Vector3.UP)*(.06-.04*t)
			look.effect_triangle(at-side,at+side,at-ray*.36,Color("#ac82ff",1.-t))

func draw_transfer(look, mark: Dictionary) -> void:
	var t := clampf(1.-float(mark.left)/mark.duration,0.,1.)
	var start: Vector3 = look.screen_floor(mark.a,.80)
	var end: Vector3 = look.screen_floor(mark.b,.65)
	var head := start.lerp(end,t)+Vector3.UP*sin(t*PI)*.32
	var tail_t := maxf(0.,t-.24)
	var tail := start.lerp(end,tail_t)+Vector3.UP*sin(tail_t*PI)*.32
	look.stroke(tail,head,.056,Color("#f86335",1.-.5*t))
	flame(head,.22,.28,t*4.,1.-.45*t)
