extends Node3D

const Camps := preload("res://scripts/valley/ValleyCamps.gd")

const BuildBudget := preload("res://scripts/valley/VigilBuildBudget.gd")
const Mark := preload("res://scripts/valley/look/VigilMark.gd")
const Brush := preload("res://scripts/model/MeshBuilder.gd")
const Landmarks := preload("res://scripts/model/WatchLandmarks.gd")
const Fittings := preload("res://scripts/model/RelicWorks.gd")
const Devices := preload("res://scripts/model/SiteStructures.gd")
const Fire := preload("res://scripts/valley/look/RelicFire.gd")
const CutStone := preload("res://scripts/valley/crossings/cut_stone.gdshader")
const HewnStone := preload("res://scripts/valley/look/hewn_stone.tres")
const AgedWood := preload("res://scripts/valley/look/aged_wood.tres")
const ROAD := preload("res://scripts/valley/look/RoadSurvey.gd")
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const River := preload("res://scripts/valley/ValleyWater.gd")
const ROOT := "res://assets/maps/valley/vigil/"
const LIMESTONE := Color("#7d7a62")
const TIMBER := Color("#63513d")
const BONE := Color("#c2af8f")
const HEMP := Color("#806752")
const LABEL_FONT: Font = preload("res://heading.tres")
const CAMP_TINT := [Color("#707867"),Color("#ae7e51"),Color("#788878"),Color("#929da5")]
var industry := preload("res://scripts/valley/look/VigilIndustry.gd").new()
var field: Node2D
var sites: Array[Dictionary] = []
var caches: Array[Dictionary] = []
var crystal_meshes: Array[Node3D] = []
var lever: Node3D
var crossing_door: StaticBody3D
var fire: Node3D
var mandible: MeshInstance3D
var jaw_line: MeshInstance3D
var camp_flame: MeshInstance3D
var camp_glow: OmniLight3D
var camp_rune_mat: StandardMaterial3D
var camp_banner_mat: ShaderMaterial
var camp_lit_nodes: Array[Node3D] = []
var opened := false
var usable := false
var build_mode := false
var build_hover_index := -1
var build_hover_affordable := true
var ghost_mat := StandardMaterial3D.new()
var ghost_hover_ok := StandardMaterial3D.new()
var ghost_hover_no := StandardMaterial3D.new()
var winch_mark: Mark
var side_mark: Mark
var paint := StandardMaterial3D.new()
var light_paint := StandardMaterial3D.new()
static var woodland_meshes := {}

func _ready() -> void:
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = .96
	paint.metallic_specular = .14
	# Fine surface wear on mixed hardware; keep the authored iron, brass and bone colours.
	paint.normal_enabled = true
	paint.normal_texture = preload("res://scripts/valley/crossings/rock_face_03_nor_gl.jpg")
	paint.normal_scale = .24
	paint.uv1_triplanar = true
	paint.uv1_scale = Vector3.ONE * 2.4
	light_paint.emission_enabled = true
	light_paint.emission = Color("#77caba")
	light_paint.albedo_color = Color("#497b76")
	light_paint.emission_energy_multiplier = .60
	for pair in [
		[ghost_mat, Color(0.92, 0.72, 0.36, 0.36), Color("#e5b55e"), 0.95],
		[ghost_hover_ok, Color(0.55, 0.92, 0.72, 0.56), Color("#8de5b5"), 1.55],
		[ghost_hover_no, Color(0.92, 0.42, 0.34, 0.50), Color("#e56b5b"), 1.35],
	]:
		var m: StandardMaterial3D = pair[0]
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = pair[1]
		m.emission_enabled = true
		m.emission = pair[2]
		m.emission_energy_multiplier = float(pair[3])

func populate(budget: BuildBudget = null) -> void:
	var bowl_flame := Fire.flame_material()
	for i in field.manifest.sites.size():
		if budget: await budget.checkpoint()
		var spec: Array = field.manifest.sites[i]
		var station := _anchor(spec[0],field.slot_points[i],spec[5])
		var is_ring: bool = spec[4] == "ring_gate"
		var rail_size := Vector3.ZERO
		if is_ring or spec[4] == "gate":
			rail_size = field.navigation.rail_dimensions(i)
		if is_ring:
			var axis: Vector2 = Vector2(station.basis.x.x, station.basis.x.z) * (rail_size.x * 0.5 * field.UNITS)
			var left: Vector3 = field.floor_at(field.slot_points[i] - axis)
			var right: Vector3 = field.floor_at(field.slot_points[i] + axis)
			station.rotate_object_local(Vector3.BACK, atan2(right.y - left.y, rail_size.x))
			station.position.y = (left.y + right.y) * 0.5 - 0.06
			rail_size.x = left.distance_to(right)
		var height: float = spec[7]
		var stone := _stone(CAMP_TINT[field.biome])
		var scores := Brush.new()
		match spec[2]:
			"ballista":
				if spec[0] in ["round_tower","cut_bow"]:
					var skin := _tower_skin(spec[0])
					if not skin.is_empty() and ResourceLoader.exists(skin):
						var shape := Vector3(3.3,height+.62,3.25) if spec[0]=="round_tower" else Vector3(3.95,height+.42,1.94)
						_import_model(station,skin,shape)
					else:
						_round_tower(scores,height,spec[0])
						_mesh(station,scores,stone)
					_blocker(station,Vector3(2.30,height+.28,2.30),Vector3.UP*((height+.28)*.5))
				elif spec[0] in ["court_bow","wall_bow","parapet_bow"]:
					# Mountings on the existing curtain, bridge parapet and west wall.
					for bracket in [-.36,.36]:
						scores.block(Vector3(bracket,height-.40,.07),.18,.35,.54,.0,TIMBER,.024,.04,false)
					scores.block(Vector3(0,height-.10,0),.97,.13,.77,0,TIMBER,.044,.03,false)
					_mesh(station,scores,AgedWood)
				else:
					for leg in [-.36,.36]:
						Devices.beam(scores,Vector3(leg,.06,.33),Vector3(leg*.85,height,-.17),.14,TIMBER)
						Devices.beam(scores,Vector3(leg,.06,-.33),Vector3(leg*.85,height,.17),.14,TIMBER)
					scores.block(Vector3(0,height-.11,0),.96,.15,.77,.06,TIMBER,.053,.07,false)
					_mesh(station,scores,AgedWood)
			"barricade":
				if spec[4]=="capstan":
					Devices.build_ruin(scores,"capstan",field.biome,i)
					_mesh(station,scores,paint)
				elif spec[4]=="ring_gate":
					scores.block(Vector3(-rail_size.x * .5,0,0),.28,.16,.28,.0,LIMESTONE.darkened(.08),.03,.04,false)
					_mesh(station,scores,stone)
				else:
					for x in [-1.55,1.55]:
						scores.block(Vector3(x,0,0),.52,.44,.58,.08,LIMESTONE,.07,.08,false)
						scores.block(Vector3(x,.28,0),.20,.78,.22,-.06,TIMBER,.03,.08,false)
					scores.block(Vector3(0,.05,.04),3.0,.14,.22,.02,TIMBER.darkened(.18),.03,.04,false)
					_mesh(station,scores,paint)
			"oil":
				for x in [-.46,.46]:
					scores.block(Vector3(x,-.045,0),.26,.16,2.05,.015,LIMESTONE,.048,.025,false)
				_mesh(station,scores,stone)
			_:
				if spec[0]=="snow_kiln":
					_wood_store(station)
				elif spec[4] in ["alarm","kiln"]:
					Devices.build_ruin(scores,spec[4],field.biome,i)
					_mesh(station,scores,paint)
				else:
					scores.block(Vector3.ZERO,.84,.43,.82,.11,LIMESTONE,.13,.07,false)
					_mesh(station,scores,stone)
		var equipment := MeshInstance3D.new()
		equipment.position.y = height+.04
		if spec[4] == "beacon":
			equipment.position.y = height + .43 # Stone plinth top.
			# The thin metal rim otherwise projects a hollow polygon around the fire.
			equipment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		equipment.material_override = paint
		equipment.set_meta("occlusion_opaque",true)
		station.add_child(equipment)
		var ghost: MeshInstance3D = null
		var ghost_tag: Label3D = null
		if is_ring:
			var gb := Brush.new()
			_rail(gb, 1, rail_size.x, true)
			gb.block(Vector3(0.0, 0.04, 0.0), rail_size.x + .16, 0.06, 0.56, 0.0, BONE, 0.0, 0.0, false)
			ghost = MeshInstance3D.new()
			ghost.mesh = gb.build(true)
			ghost.material_override = ghost_mat
			ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ghost_tag = Label3D.new()
			ghost_tag.font = LABEL_FONT
			ghost_tag.font_size = 24
			ghost_tag.pixel_size = 0.009
			ghost_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			ghost_tag.no_depth_test = true
			ghost_tag.modulate = Color("#fff3bd")
			ghost_tag.outline_modulate = Color("#18120a")
			ghost_tag.outline_size = 8
			ghost_tag.position = Vector3(0.0, 1.92, 0.0)
			ghost_tag.hide()
			station.add_child(ghost_tag)
			ghost.hide()
			station.add_child(ghost)
		var collider := _blocker(station,rail_size,Vector3.UP*.66) if rail_size.x > 0.0 else null
		if collider:
			# Fence geometry casts no shadow in the watcher’s lantern beam.
			station.get_child(0).layers = field.RAIL_RENDER_LAYER
			equipment.layers = field.RAIL_RENDER_LAYER
			collider.add_to_group(field.SWORD_THROUGH_RAIL)
			collider.add_to_group(&"vaultable_rail")
			field.navigation.exclude_rail(collider)
			collider.collision_layer = 0
		var fire_base := equipment.position + Vector3.UP * .37
		if spec[4] == "kiln":
			fire_base = equipment.position + Vector3(0., .21, .36)
		elif spec[2] == "oil":
			fire_base = equipment.position + Vector3.UP * .08
		var light := Fire.fixture_light(station, fire_base + Vector3.UP * .32, Color("#ffac62"), 4.5, 3.1)
		light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		light.shadow_opacity = .66
		light.light_size = .14
		light.hide()
		var flame := Fire.attach_flame(station, fire_base, Vector2(1.14,.96), bowl_flame)
		flame.hide()
		var mark := Mark.new()
		mark.attach(station, maxf(1.45, fire_base.y + .68) if spec[4] == "beacon" else maxf(.9, height + .74))
		sites.append({"mark":mark,"anchor":station,"equipment":equipment,"collider":collider,"lamp":light,"flame":flame,"model":0,"ghost":ghost,"ghost_tag":ghost_tag,"ring":is_ring,"rail_span":rail_size.x if is_ring else 3.12})
	if budget: await budget.checkpoint()
	for loot: Array in field.manifest.cache:
		caches.append(make_pickup(loot))
	for cluster: Dictionary in field.crystals:
		var at: Vector2 = cluster.position
		var mound := _anchor("Rift crystals",at,0.)
		var splinters := Brush.new()
		for j in 5:
			var foot := Vector3(cos(j*2.4)*.38,.023,sin(j*2.4)*.38)
			var high := Vector3(foot.x*.65,.47+.19*(j%4),foot.z*.52)
			splinters.tube(PackedVector3Array([foot,high*.83+foot*.17,high]),
				PackedFloat32Array([.17,.126,.008]),Color.WHITE,5,.72,false)
		_mesh(mound,splinters,light_paint)
		crystal_meshes.append(mound)
	if field.manifest.has("lever"):
		lever = _anchor("East water gate winch",field.to_field(field.manifest.lever),1.27)
		var gears := Brush.new()
		var barrel := Brush.new()
		barrel.tube(PackedVector3Array([Vector3(-.58,.58,0), Vector3(.58,.58,0)]),
			PackedFloat32Array([.18,.18]),TIMBER,9,.30,false)
		for x in [-.52,.52]:
			gears.block(Vector3(x,0,0),.15,.79,.52,0,TIMBER,.023,.1,false)
		_mesh(lever,gears,AgedWood)
		_mesh(lever,barrel,AgedWood)
		winch_mark = Mark.new()
		winch_mark.attach(lever,1.38)
		var bridgehead := _anchor("Old drawbridge gate",field.to_field(Vector2(1207,596.6)),.68)
		var planks := Brush.new()
		for i in 7:
			planks.block(Vector3(-.93+float(i)*.31,.03,0),.27,1.67,.19,.0,TIMBER.lightened(.038*(i%3)),.025,.037,false)
		for h in [.24,1.18]:
			planks.block(Vector3(0,h,-.13),2.42,.13,.13,0,HEMP,.018,.0,false)
		_mesh(bridgehead,planks,AgedWood)
		crossing_door = _blocker(bridgehead,Vector3(2.50,1.65,.32),Vector3.UP*.825)
		crossing_door.collision_layer = 0
		bridgehead.hide()
	if field.optional or field.manifest.has("industry") or field.manifest.id in ["ossuary_hunt","high_bridge"]:
		fire = _anchor("Night camp",Vector2.ZERO,0.)
		_build_grand_camp_shrine(fire)
		if field.optional:
			side_mark = Mark.new()
			side_mark.attach(fire,1.45)
		if field.manifest.id == "wreck":
			_ship()
	if budget: await budget.checkpoint()
	industry.build_signs(self)
	if field.manifest.has("industry"): industry.place(self)
	if field.manifest.has("echo_origin"):
		_rig_jaw_line()
	if budget: await budget.checkpoint()
	_set_dressing()
	if budget: await budget.checkpoint()
	_plant_landmarks()
	if budget: await budget.checkpoint()
	_place_watch_relics()
	if field.manifest.id=="high_bridge":
		_bridge_guardians()

# Paint the teammate's original landmark meshes at surveyed points on this terrain.
func make_pickup(loot: Array) -> Dictionary:
	var where: Vector2 = field.to_field(loot[0])
	var pocket := _anchor("Salvage",where,where.angle())
	pocket.hide()
	if loot.size() > 4 and loot[4] == "upper_deck":
		var road: AStar3D = field.stage.trail_guide.network
		for id in road.get_point_ids():
			var tread := road.get_point_position(id)
			if Vector2(tread.x,tread.z).distance_squared_to(Vector2(pocket.position.x,pocket.position.z)) < 1.:
				pocket.position.y = maxf(pocket.position.y,tread.y+.015)
	var brush := Brush.new()
	var form := str(loot[4]) if loot.size() > 4 else ""
	var loose := form in ["loose_bone","loose_ember"]
	if loose:
		_loose_salvage(brush,form,maxi(loot[2],loot[3]))
	elif form == "bow_part":
		_crate(brush,Vector3.ZERO)
		Devices.beam(brush,Vector3(-.42,.33,.13),Vector3(.34,.36,-.19),.085,Color("#737d77"))
		brush.block(Vector3(.08,.31,.10),.17,.10,.35,-.42,Color("#b3a277"),.025,.0,false)
	elif loot[1] == "木齿":
		for i in 9:
			var radial := Vector3(cos(i*TAU/9.),0,sin(i*TAU/9.))
			brush.block(radial*.23+Vector3.UP*.09,.15,.16,.14,-i*TAU/9.,TIMBER,.025,.02,false)
		brush.tube(PackedVector3Array([Vector3.ZERO,Vector3.UP*.14]),PackedFloat32Array([.22,.22]),TIMBER.lightened(.12),12,.07,false)
	elif loot[1] == "风箱皮":
		_crate(brush,Vector3.ZERO)
		brush.tube(PackedVector3Array([Vector3(-.27,.38,0),Vector3(.22,.38,0)]),PackedFloat32Array([.15,.16]),Color("#a7704e"),9,.1,false)
	elif "骨" in loot[1]:
		for j in 5:
			var root := Vector3(sin(j*4.1)*.22,.065,cos(j*6.1)*.19)
			var tip := root+Vector3(cos(j*2.2)*.29,.09,sin(j*2.2)*.33)
			brush.smooth_tube(PackedVector3Array([root,root.lerp(tip,.3),tip]),
				PackedFloat32Array([.043,.032,.054]),BONE.darkened(.085*j),7,.15,false)
	else:
		_crate(brush,Vector3.ZERO)
		brush.block(Vector3(.26,.20,.09),.29,.073,.63,.36,TIMBER.lightened(.21),.06,.14,false)
	_mesh(pocket,brush,paint)
	var mark := Mark.new()
	mark.attach(pocket,.51 if loose else .78,true)
	return {"camp":field.manifest.id,"mark":mark,"node":pocket,"name":loot[1],"bone":loot[2],"embers":loot[3],"available":true,"point":where,"loose":loose}

func _place_watch_relics() -> void:
	if field.manifest.id not in ["sandstone","root_keep","obsidian_wall"]:
		return
	var model := Landmarks.new()
	match field.manifest.id:
		"sandstone":
			model.sun_obelisk(Vector2.ZERO,0.,2.35,.24,Vector2(-.18,.14))
			model.desert_banner(Vector2(-16,7),0.,1.32,.18)
			_mount_relic(model,"驿道断日碑",Vector2(432,480),.32)
			model.colossus_crest(Vector2.ZERO)
			_mount_relic(model,"砂岩古冠",Vector2(390,493),-.38)
		"root_keep":
			model.marsh_cairn(Vector2.ZERO,.35)
			_mount_relic(model,"水门界石",Vector2(1184,617),-.26)
			model.stone(0,0,12,12,2.4,LIMESTONE)
			model.stone(7,0,23,8,.16,TIMBER,0.,2.32)
			var lens := model.hanging_lantern(Vector2(13,0),2.32,.50)
			var frame := _mount_relic(model,"泊道悬灯",Vector2(1180,611),.72)
			var glow := Fire.fixture_light(frame, lens, Color("#ffbd74"), 4.6, 1.9)
			var glass := StandardMaterial3D.new()
			glass.albedo_color = glow.light_color
			glass.emission_enabled = true
			glass.emission = glow.light_color
			glass.emission_energy_multiplier = 1.5
			var globe := SphereMesh.new()
			globe.radius = .14
			globe.height = .32
			globe.radial_segments = 8
			globe.rings = 4
			var lens_mesh := MeshInstance3D.new()
			lens_mesh.mesh = globe
			lens_mesh.material_override = glass
			glow.add_child(lens_mesh)
		"obsidian_wall":
			model.frost_monolith(Vector2.ZERO,2.15,.28)
			_mount_relic(model,"北墙冰碑",Vector2(922,218),.32)
			model.siege_banner(Vector2.ZERO,0.,1.72,.45)
			model.siege_banner(Vector2(22,-9),0.,1.38,.30)
			_mount_relic(model,"撤军霜旗",Vector2(925,228),-.40,paint)

func _mount_relic(model: Landmarks,title: String,point: Vector2,yaw: float, material: Material = HewnStone) -> MeshInstance3D:
	var anchor := _anchor(title,field.to_field(point),yaw)
	var surface := _mesh(anchor,model.mesh,material)
	surface.position = -model.at(0.,0.)
	model.mesh = Brush.new()
	return surface

func _bridge_guardians() -> void:
	var carved_stone := _stone(Color("#647267"))
	var recessed_stone := _stone(Color("#343e3d"))
	var statues := preload("res://scripts/valley/ruins/vigil_effigy.glb")
	for point: Vector2 in [Vector2(1123,408),Vector2(1117,442)]:
		var bank := _anchor("Ancient guardian at the bridge",field.to_field(point),.73)
		var plinth := Brush.new()
		plinth.block(Vector3(0,-.18,0),1.8,.42,1.72,.0,LIMESTONE,.18,.09,false)
		_mesh(bank,plinth,_stone(Color("#727b71")))
		var guardian := statues.instantiate() as Node3D
		guardian.position.y = .28
		guardian.scale = Vector3.ONE*.66
		bank.add_child(guardian)
		for item: MeshInstance3D in guardian.find_children("*","MeshInstance3D",true,false):
			item.set_surface_override_material(0, carved_stone)
			item.set_surface_override_material(1, recessed_stone)
			item.set_meta("occlusion_opaque",true)
		_blocker(bank,Vector3(1.45,2.5,1.39),Vector3.UP*1.25)

func _wood_store(station: Node3D) -> void:
	var foundation := ROOT+"north_bastion.glb"
	if ResourceLoader.exists(foundation):
		var remains := _import_model(station,foundation,Vector3(4.2,1.91,1.34))
		remains.position.z -= .93
	var lumber := Brush.new()
	for x in [-1.70,1.70]:
		for z in [-1.,1.]:
			Devices.beam(lumber,Vector3(x,-.10,z),Vector3(x,2.35 if z>0. else 1.86,z),.16,TIMBER)
		Devices.beam(lumber,Vector3(x,1.46,-1.05),Vector3(x,2.19,1.0),.15,TIMBER)
	for panel in 13:
		var x := -1.79+.284*panel
		if panel in [2,3,4]:
			continue
		lumber.block(Vector3(x,1.8,.06),.27,.073,2.67,.011*sin(panel),
			Color("#686d69").lightened(.18+.05*sin(panel*4.3)),.025,0,false)
	for stack in 24:
		var x := -1.57+.14*float(stack%8)
		var y := .13+.15*floorf(float(stack)/8.)
		lumber.tube(PackedVector3Array([Vector3(x,y,.02),Vector3(x+.057,y,-.69)]),
			PackedFloat32Array([.072,.061]),TIMBER.lightened(.05+float(stack%4)*.10),7,.17,false)
	_crate(lumber,Vector3(1.05,.01,-.26))
	_mesh(station,lumber,AgedWood)
	_blocker(station,Vector3(3.7,1.6,.44),Vector3(0,.76,-1.05))

# Pin the repaired rope to a vertex on the actual tilted skull scan.
func _rig_jaw_line() -> void:
	var post: Node3D = sites[0].anchor
	var skull: Node3D = field.stage.find_child("TripoCrownedCranium",true,false)
	var fairlead := Vector3(0,.73,0)
	var target := post.to_global(fairlead+Vector3.UP*1.5)
	var closest := INF
	var pin := Vector3.ZERO
	for surface: MeshInstance3D in skull.find_children("*","MeshInstance3D",true,false):
		for i in surface.mesh.get_surface_count():
			var points: PackedVector3Array = surface.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			for j in range(0,points.size(),4):
				var point := surface.to_global(points[j])
				if point.y < post.global_position.y+.95:
					continue
				var distance := point.distance_squared_to(target)
				if distance < closest:
					closest = distance
					pin = post.to_local(point)
	if not is_finite(closest):
		return
	var gear := Brush.new()
	for side: float in [-.10,.10]:
		var offset := Vector3(side,0,side*.44)
		var mid := fairlead.lerp(pin,.47)+Vector3.DOWN*.20
		gear.smooth_tube(PackedVector3Array([fairlead+offset,mid+offset,pin+offset]),
			PackedFloat32Array([.035,.032,.035]),HEMP.lightened(.22),7,.25)
	var clapper := pin+Vector3.DOWN*.62
	Devices.beam(gear,pin,clapper,.05,HEMP)
	gear.smooth_tube(PackedVector3Array([clapper+Vector3.LEFT*.27,clapper,clapper+Vector3.RIGHT*.27]),
		PackedFloat32Array([.14,.10,.13]),BONE,9,.2)
	jaw_line = _mesh(post,gear,paint)
	jaw_line.name = "颌骨鸣索与骨槌"
	jaw_line.hide()

	# The scanned skull ends at its upper jaw. Seat a separate hinged jaw at the rope pin.
	var bone := Brush.new()
	for side: float in [-1.,1.]:
		var points := PackedVector3Array([Vector3(side*.88,.10,-.18),Vector3(side*.91,-.20,.44),
			Vector3(side*.81,-.38,1.18),Vector3(side*.58,-.42,1.67),Vector3(0.,-.37,1.86)])
		bone.smooth_tube(points,PackedFloat32Array([.24,.19,.17,.21,.18]),BONE.darkened(.13),9,.18)
		for tooth in 4:
			var t := tooth/4.
			var base := Vector3(side*lerpf(.81,.49,t),-.29,lerpf(.73,1.70,t))
			bone.tube(PackedVector3Array([base,base+Vector3.UP*(.25-.06*t)]),
				PackedFloat32Array([.105,.046]),BONE.lightened(.12),6)
	mandible = _mesh(post,bone,paint)
	mandible.name = "HingedLowerJaw"
	mandible.position = pin - Vector3.UP * .46
	mandible.rotation.y = atan2(-pin.x,-pin.z)

func _set_dressing() -> void:
	var bone_camp: bool = field.manifest.id == "fallen_king"
	var waypoints: Array = [
		Vector2(-6.6,-8.2),Vector2(6.3,5.1),Vector2(8.4,-4.7),Vector2(-8.8,3.9)
	]
	for i in waypoints.size():
		var target: Vector2 = waypoints[i]*field.UNITS
		var floor: Vector3 = field.floor_at(target)
		if ROAD.verge_distance(Vector2(floor.x,floor.z)) < 1.05:
			continue
		var spot := _anchor("Abandoned sentry camp",target,i*1.28)
		var salvage := Brush.new()
		if i%2 == 0:
			salvage.block(Vector3(-.34,.02,.12),.81,.07,.14,.69,TIMBER.darkened(.23),.03,.12,false)
			salvage.block(Vector3(-.18,-.01,-.19),.52,.08,.12,-.28,TIMBER.darkened(.35),.025,.03,false)
			salvage.block(Vector3(.53,-.05,.08),.33,.45,.68,.76,TIMBER,.06,.18,false)
			salvage.tube(PackedVector3Array([Vector3(.42,.10,-.34),Vector3(.38,1.77,-.44)]),
				PackedFloat32Array([.066,.038]),TIMBER,7,.53,false)
			var sail := Color("#796438") if bone_camp else Color("#734b43")
			salvage.quad(Vector3(.40,1.75,-.43),Vector3(.82,1.59,-.47),Vector3(.73,1.23,-.50),
				Vector3(.41,1.32,-.44),sail)
			salvage.quad(Vector3(.41,1.32,-.44),Vector3(.73,1.23,-.50),Vector3(.82,1.59,-.47),Vector3(.40,1.75,-.43),sail.darkened(.2))
			_mesh(spot,salvage,paint)
		else:
			for j in 7:
				var dx := float(j)*.52-1.48
				salvage.block(Vector3(dx,-.09,sin(j*.46)*.47),.58,.27+.24*float(j%4),.72,i*.15,LIMESTONE,.10,sin(j)*.13,false)
			_mesh(spot,salvage,_stone(CAMP_TINT[field.biome]))

func _ship() -> void:
	var keel := _anchor("Wreck of the watchers supply boat",field.to_field(Vector2(491,895)),.72)
	var ship_path := ROOT+"supply_wreck.glb"
	if ResourceLoader.exists(ship_path):
		var hull := _import_model(keel,ship_path,Vector3(8.4,3.15,3.7))
		hull.rotation.y = PI*.5
		hull.rotation.z = .12
		hull.position.y -= .29
		for strake in [-1.36,1.36]:
			_blocker(keel,Vector3(.34,1.02,5.),Vector3(strake,.47,0))
		return
	var ribs := Brush.new()
	for i in 12:
		var z := (float(i)-5.5)*.72
		var belly := 1.7*pow(maxf(.1,1.-absf(z)/4.8),.58)
		for sign_value in [-1.,1.]:
			var rib := PackedVector3Array([Vector3(0,-.32,z),Vector3(sign_value*belly*.64,.02,z),
				Vector3(sign_value*belly*.93,.32,z),Vector3(sign_value*belly,1.11,z)])
			ribs.smooth_tube(rib,PackedFloat32Array([.085,.084,.074,.052]),TIMBER.lightened(.19),6,.53,false)
			if (i >= 3 and i <= 6 and sign_value == 1.) or i == 0:
				continue
			for board in 4:
				var next := minf(1.6,belly+.15)
				var lift := .04+.254*board
				ribs.block(Vector3(sign_value*(next-.35*(1.-lift)),lift,z),.22,.255,.77,
					-sign_value*.088*z,TIMBER.lightened(.02+.05*sin(i*7.9+board)),.038,.09,false)
	ribs.tube(PackedVector3Array([Vector3(0,.05,-1.),Vector3(-.7,1.35,.24),Vector3(-2.5,1.82,2.6)]),
		PackedFloat32Array([.16,.139,.072]),TIMBER,9,.1,false)
	_mesh(keel,ribs,AgedWood)

func _plant_landmarks() -> void:
	var borders: Dictionary = {
		"watermill":[Vector2(795,568),Vector2(800,612)],
		"charcoal_kilns":[Vector2(268,622),Vector2(330,669)],
		"fallen_king": [Vector2(348,845),Vector2(437,801),Vector2(368,763),Vector2(326,748)],
		"sandstone": [Vector2(414,512),Vector2(474,488),Vector2(390,501)],
		"root_keep": [Vector2(1152,686),Vector2(1136,652),Vector2(1196,658)],
		"obsidian_wall": [Vector2(870,236),Vector2(968,210),Vector2(936,185),Vector2(944,258)],
		"wreck": [Vector2(481,927),Vector2(438,932),Vector2(434,884)],
		"wood_outpost": [Vector2(352,109),Vector2(426,138),Vector2(416,155)],
		"ossuary_hunt": [Vector2(344,780),Vector2(350,827),Vector2(305,798)],
		"high_bridge": [Vector2(1140,459),Vector2(1146,414),Vector2(1132,384)],
		"snow_stele": [Vector2(1103,103),Vector2(1095,154),Vector2(1158,128)]
	}
	var snow: bool = field.biome==3
	var file := ROOT+("snow_spruce.glb" if snow else "road_oak.glb")
	if not ResourceLoader.exists(file):
		return
	var marks: Array = borders[field.manifest.id]
	for index in marks.size():
		if Layout.in_wreck_clearing(marks[index]):
			continue
		var at: Vector2 = field.to_field(marks[index])
		var surface: Vector3 = field.floor_at(at)
		if ROAD.verge_distance(Vector2(surface.x,surface.z)) < 1.35 or River.depth_at(surface)>.10:
			continue
		var tree := _anchor("Roadside tree %d" % (index+1),at,float(index)*1.79-.64)
		var factor := .74+.10*index
		var crown: Vector3 = Vector3(3.1,6.8,3.5) if snow else Vector3(6.4,7.25,6.5)
		_import_model(tree,file,crown*factor,true)
		var stump := CylinderShape3D.new()
		stump.radius = .35*factor
		stump.height = 2.2*factor
		var trunk := StaticBody3D.new()
		tree.add_child(trunk)
		var fixture := CollisionShape3D.new()
		fixture.position.y = stump.height*.5
		fixture.shape = stump
		trunk.add_child(fixture)

func set_activity(is_open: bool,can_interact: bool) -> void:
	opened = is_open
	usable = can_interact
	var focus_active: bool = field.stage.campaign.is_focus_mode()
	var active_work: int = field.stage.campaign.work_site
	industry.show_sign(self,usable and not field.night and not focus_active)
	if camp_flame:
		var full_energy := 5.4 if field.manifest.id == "ossuary_hunt" else 4.6
		camp_glow.light_energy = full_energy * field.fire_hp / 100. * (1. + .045 * sin(field.clock * 5.3))
		var lit_now: bool = opened and field.fire_hp > 0.
		camp_flame.visible = lit_now
		for n: Node3D in camp_lit_nodes:
			if is_instance_valid(n):
				n.visible = lit_now
	var teach_fence: bool = field.manifest.id == "fallen_king" and field.run.cycle == 1 and not field.night and field.combat.towers[0].level == 0
	for i in sites.size():
		var slot = field.combat.towers[i]
		var is_ring: bool = bool(sites[i].get("ring", false))
		var machine_ready := false
		if field.night and i == 0 and slot.level > 0 and slot.health > 0.:
			if jaw_line != null:
				machine_ready = field.echo_cooldown <= 0.
			elif field.manifest.get("industry", "") == "bellows":
				machine_ready = field.machine_active <= 0. and field.run.embers >= 3
			elif field.manifest.has("industry") or field.manifest.id == "high_bridge":
				machine_ready = field.machine_wait <= 0.
		var serviceable: bool = (machine_ready or not field.night and (slot.level < 3 or slot.health <= 0.)
			or field.night and (field.combat.slot_hint(i,true).begins_with("E") or
			(field.manifest.sites[i][0] == "snow_kiln" and slot.level > 0 and field.stage.campaign.wood_left > 0)))
		if is_ring and slot.level == 0 and not build_mode and not (field.night and slot.is_destroyed()):
			serviceable = false
		var focus_show_site: bool = (not focus_active) or (active_work == i)
		var distance: float = field.player.distance_squared_to(slot.position)
		sites[i].mark.show_at(focus_show_site and usable and serviceable and distance < (field.UNITS * 13.) ** 2,
			distance < 86. ** 2,distance < (field.UNITS * 7.) ** 2 and (not teach_fence or i == 0 or distance < 86. ** 2))
	if winch_mark:
		var distance: float = field.player.distance_squared_to(field.to_field(field.manifest.lever))
		winch_mark.show_at(not focus_active and usable and field.hazards.bridge_cooldown <= 0. and field.stage.campaign.has_part("吊桥铁链") and distance < (field.UNITS * 13.) ** 2,distance < 145. ** 2)

func set_build_mode(enabled: bool) -> void:
	build_mode = enabled
	if not enabled:
		build_hover_index = -1
	_refresh_ring_ghosts()

func set_build_hover(slot_index: int, affordable: bool) -> void:
	if build_hover_index == slot_index and build_hover_affordable == affordable:
		return
	build_hover_index = slot_index
	build_hover_affordable = affordable
	_refresh_ring_ghosts()

func _refresh_ring_ghosts() -> void:
	for i in field.ring_slot_indices:
		var site: Dictionary = sites[i]
		var slot = field.combat.towers[i]
		var working: bool = slot.level > 0 and (slot.health > 0 or slot.will_time > 0)
		var can_hover_here: bool = (build_mode and (not working or slot.level < TowerSystem.MAX_LEVEL)) or (not build_mode and working and slot.level < TowerSystem.MAX_LEVEL)
		var selected: bool = not field.night and i == build_hover_index and can_hover_here
		var ghost: MeshInstance3D = site.ghost
		ghost.visible = build_mode and not field.night and not working
		if ghost.visible:
			ghost.material_override = ghost_mat
			if selected:
				ghost.material_override = ghost_hover_ok if build_hover_affordable else ghost_hover_no
		var tag: Label3D = site.ghost_tag
		tag.visible = selected
		if selected:
			var level: int = slot.level + 1 if working else 1
			var action := ("点击升至 Lv.%d" if not build_mode else "升至 Lv.%d") % level if working else ("重建" if slot.level > 0 else "建造")
			var price: Vector2i = field.combat.tower_sys.cost("barricade", level, i)
			var seg_no: int = field.ring_segment_index(i)
			var seg_total: int = field.ring_slot_indices.size()
			var seg_prefix := ("第 %d/%d 段 · " % [seg_no, seg_total]) if seg_no > 0 else ""
			tag.text = "%s%s · %s" % [seg_prefix, action, field.combat.tower_sys.price_text(price)]
			tag.modulate = Color("#fff3bd") if build_hover_affordable else Color("#ff9d82")

func sync() -> void:
	industry.update(field)
	for i in sites.size():
		var placement: Dictionary = sites[i]
		var slot = field.combat.towers[i]
		var working: bool = slot.level > 0 and (slot.health > 0 or slot.will_time > 0)
		var rank: int = slot.level if working else 0
		if i == 0 and jaw_line:
			jaw_line.visible = working
			var echo: float = field.echo_age
			var tremor := sin(echo * 42.) * exp(-echo * 8.) if echo >= 0. else 0.
			jaw_line.rotation.x = tremor * .065
			jaw_line.position.y = tremor * .28
			if mandible:
				var lift := smoothstep(0.,.075,echo) * (1.-smoothstep(.075,.13,echo)) if echo >= 0. else 0.
				mandible.rotation.x = -.28*lift + .045*tremor
		if placement.model != rank:
			placement.model = rank
			var mesh := Brush.new()
			var stock := Brush.new()
			if rank > 0:
				if slot.site_trait in ["clutch","bellows"]:
					mesh.block(Vector3.ZERO,.74,.12,.53,0.,TIMBER,.03,.01,false)
				elif slot.site_trait in ["capstan","kiln","alarm","sluice"]:
					Devices.build_machine(mesh,slot.site_trait,rank,field.biome)
				else:
					match slot.kind:
						"ballista": Fittings.bow(mesh,stock,rank)
						"brazier": Fittings.brazier(mesh,rank)
						"barricade": _rail(mesh,rank,placement.rail_span,placement.ring)
						"oil": Fittings.oil_bed(mesh,rank)
			var assembled := mesh.build(true)
			if not stock.vertices.is_empty():
				assembled.surface_set_material(0, paint)
				assembled.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stock.build(true).surface_get_arrays(0))
				assembled.surface_set_material(1, AgedWood)
				placement.equipment.material_override = null
			placement.equipment.mesh = assembled
			if placement.collider:
				placement.collider.collision_layer = 1 if working else 0
		var lit: bool = working and ((slot.kind=="brazier" and slot.lit and slot.site_trait!="alarm") or slot.burn>0. or slot.signal_glow>0.)
		placement.lamp.visible = lit
		placement.flame.visible = lit
		if lit:
			placement.lamp.omni_range = field.combat.tower_sys.brazier_radius(slot.level) / field.UNITS
			placement.lamp.light_energy = 3.1 + .14*sin(field.clock*7.1+i) + .06*sin(field.clock*11.3+i)
			placement.lamp.shadow_enabled = field.night and field.player.distance_squared_to(slot.position) < 438. ** 2
		if working and slot.kind=="ballista":
			var angle: float = atan2(slot.look.x,slot.look.y)-placement.anchor.rotation.y
			placement.equipment.rotation.y = lerp_angle(placement.equipment.rotation.y,angle,.21)
			placement.equipment.position.y = float(field.manifest.sites[i][7])+.04-minf(.08,slot.flash*.39)
	for index in crystal_meshes.size():
		crystal_meshes[index].visible = field.crystals[index].hp > 0.
	if lever:
		lever.get_child(1).rotation.x = -.8 if field.detour_open else .25
		crossing_door.get_parent().visible = field.detour_open
		if crossing_door.collision_layer != int(field.detour_open):
			crossing_door.collision_layer = int(field.detour_open)
			field.navigation.invalidate_terrain()
	_refresh_ring_ghosts()

func _rail(brush: RefCounted,rank: int,span: float,between_flags: bool) -> void:
	var main := BONE if field.biome==0 else TIMBER.lightened(.18)
	var iron := Color("#3d4245")
	var brass := Color("#c69d52")
	# Flanking heavy timber/stone anchor gateposts
	var bays := maxi(1, roundi(span / 3.12))
	for post in range(1 if between_flags else 0, bays if between_flags else bays + 1):
		var side := span * (float(post) / bays - 0.5)
		brush.block(Vector3(side, 0.0, 0.0), 0.46, 0.36, 0.50, 0.0, LIMESTONE, 0.05, 0.06, false)
		var post_h := 1.38 + float(rank) * 0.14
		brush.block(Vector3(side, 0.16, 0.0), 0.26, post_h, 0.26, 0.0, TIMBER.darkened(0.08), 0.03, 0.04, false)
		brush.block(Vector3(side, 0.52, 0.0), 0.30, 0.10, 0.30, 0.0, iron, 0.015, 0.0, false)
		brush.block(Vector3(side, 1.02, 0.0), 0.30, 0.10, 0.30, 0.0, iron, 0.015, 0.0, false)
		if rank >= 3:
			brush.block(Vector3(side, post_h + 0.18, 0.0), 0.28, 0.22, 0.28, 0.0, brass, 0.02, 0.0, false)
	# Maintain the spacing and thickness of the stakes on longer faces.
	var stakes := maxi(2, roundi(span / (.23 if rank >= 3 else .28)))
	for j in stakes:
		var x := ((j + .5) / stakes - .5) * span
		var top := 1.18 + float(rank) * 0.18 + 0.14 * sin(j * 3.7)
		if rank >= 3 and j % 2 == 0:
			top += .34
		brush.smooth_tube(PackedVector3Array([Vector3(x, .04, 0.0), Vector3(x, top * 0.56, .02 * sin(j)), Vector3(x + .06 * sin(j), top - .24, -.10), Vector3(x + .08 * sin(j), top, -.15)]),
			PackedFloat32Array([.095, .086, .064, .004]), main.darkened(.035 * (j % 4)), 7, .35, false)
	# Heavy twin full-width cross-beams + iron straps
	for level in range(2):
		brush.block(Vector3(0.0, 0.42 + 0.46 * level, 0.09), span + .20, 0.15, 0.16, 0.0, TIMBER, 0.03, 0.02, false)
		brush.block(Vector3(0.0, 0.42 + 0.46 * level, -0.09), span + .12, 0.13, 0.12, 0.0, HEMP, 0.025, 0.0, false)
	# 3 rear diagonal timber buttresses braced into the earth
	var braces := maxi(2, roundi(span / 1.16))
	for brace in braces:
		var edge := (float(brace) / (braces - 1) - .5) * (span - .6)
		brush.tube(PackedVector3Array([Vector3(edge, .06, .88), Vector3(edge, .96, .08)]),
			PackedFloat32Array([.085, .072]), TIMBER.darkened(.12), 6, .10, false)
	# Lv2+: Forward-angled anti-charge chevaux-de-frise bone/iron pikes
	if rank >= 2:
		var pikes := maxi(2, roundi(span / .52))
		for k in pikes:
			var px := ((k + .5) / pikes - .5) * span
			brush.tube(PackedVector3Array([Vector3(px, .46, .02), Vector3(px, 1.05, -.74)]),
				PackedFloat32Array([.072, .016]), iron if k % 2 == 0 else main, 6, .08, false)

func _build_grand_camp_shrine(parent: Node3D) -> void:
	# Tier-S (Boss camp: ossuary_hunt) > Tier-A (Main camps) > Tier-A- (Father's side camps)
	var is_boss: bool = field.manifest.id == "ossuary_hunt"
	var is_side: bool = field.optional
	var plinth_r := 2.45 if is_boss else (1.98 if not is_side else 1.72)
	var pillar_h := 3.15 if is_boss else (2.55 if not is_side else 2.10)
	var flame_w := 3.15 if is_boss else (2.55 if not is_side else 2.15)
	var flame_h := 3.85 if is_boss else (3.10 if not is_side else 2.55)
	var rune_col := Color("#ffd070") if is_boss else (Color("#f5b96a") if not is_side else Color("#7ce0cc"))
	var banner_col := Color("#8a2f2a") if is_boss else (Color("#274954") if not is_side else Color("#3c6e78"))

	var stone_mat := _stone(CAMP_TINT[field.biome])
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#34393c")
	iron_mat.metallic = 0.52
	iron_mat.roughness = 0.56
	camp_banner_mat = Camps.pennant_material(banner_col)
	var gold_emit := StandardMaterial3D.new()
	gold_emit.albedo_color = rune_col
	gold_emit.emission_enabled = true
	gold_emit.emission = rune_col
	gold_emit.emission_energy_multiplier = 2.0 if is_boss else 1.65
	camp_rune_mat = gold_emit

	# 1. Stepped octagonal stone altar plinth (visual only, open center sky!)
	var plinth := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = plinth_r
	pm.bottom_radius = plinth_r + 0.24
	pm.height = 0.16
	pm.radial_segments = 8
	plinth.mesh = pm
	plinth.material_override = stone_mat
	plinth.position.y = 0.03
	parent.add_child(plinth)

	# 2. Heavy stone hearth curb ring + forged wrought-iron fire-basket cradling the flame
	var hearth := Brush.new()
	var ring_r := 1.12 if is_boss else (0.94 if not is_side else 0.82)
	for i in 12:
		var angle := i * TAU / 12.0
		hearth.block(Vector3(cos(angle) * ring_r, 0.08, sin(angle) * ring_r), .44, .34, .36, angle, LIMESTONE, .06, .08, false)
	_mesh(parent, hearth, stone_mat)

	var basket := MeshInstance3D.new()
	var bm := TorusMesh.new()
	bm.inner_radius = ring_r * 0.72
	bm.outer_radius = ring_r * 0.96
	bm.rings = 16
	bm.ring_segments = 8
	basket.mesh = bm
	basket.material_override = iron_mat
	basket.position.y = 0.34
	parent.add_child(basket)

	# 3. Glowing inlaid floor oath-rune ring(s) (visible only when lit!)
	var r1 := MeshInstance3D.new()
	var tm1 := TorusMesh.new()
	tm1.inner_radius = plinth_r - 0.36
	tm1.outer_radius = plinth_r - 0.24
	tm1.rings = 32
	tm1.ring_segments = 8
	r1.mesh = tm1
	r1.material_override = gold_emit
	r1.position.y = 0.12
	parent.add_child(r1)
	camp_lit_nodes.append(r1)
	if is_boss:
		var r2 := MeshInstance3D.new()
		var tm2 := TorusMesh.new()
		tm2.inner_radius = plinth_r + 0.18
		tm2.outer_radius = plinth_r + 0.30
		tm2.rings = 32
		tm2.ring_segments = 8
		r2.mesh = tm2
		r2.material_override = gold_emit
		r2.position.y = 0.08
		parent.add_child(r2)
		camp_lit_nodes.append(r2)

	# 4. Perimeter tall wrought-iron Watchman lantern standards & pennants (strictly outer rim!)
	var flame_paint := Fire.flame_material()
	var flags := preload("res://scripts/valley/ValleyVigilSites.gd").flag_posts(field.manifest)
	for k in flags.size():
		var offset := flags[k]
		var post := Node3D.new()
		post.name = "CampFlag%d" % (k + 1)
		var foot: Vector3 = field.floor_at(offset * field.UNITS)
		post.position = Vector3(offset.x, foot.y - parent.global_position.y, offset.y)
		post.rotation.y = -offset.angle()
		parent.add_child(post)
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.055
		cm.bottom_radius = 0.085
		cm.height = pillar_h
		cm.radial_segments = 8
		pole.mesh = cm
		pole.material_override = iron_mat
		pole.position.y = pillar_h * 0.5
		post.add_child(pole)
		# Ornate pennant banner hanging from top arm
		Camps.attach_pennant(post, pillar_h, is_boss, camp_banner_mat)
		camp_lit_nodes.append(Camps.attach_post_fire(post, pillar_h, is_boss, iron_mat, flame_paint, rune_col))

	camp_flame = Fire.attach_flame(parent, Vector3.UP * .22, Vector2(flame_w, flame_h), flame_paint)
	var glow := Fire.fixture_light(parent, Vector3.UP * 1.35, rune_col, 16.5 if is_boss else 13.0, 5.4 if is_boss else 4.6)
	camp_glow = glow
	camp_lit_nodes.append(glow)
	if field and field.stage and field.stage.campaign and field.stage.campaign.legacy:
		apply_skin(field.stage.campaign.legacy.active_skin)

func apply_skin(skin_id: String) -> void:
	var skin: Dictionary = preload("res://scripts/valley/VigilSpecialMaterials.gd").skin_data(skin_id)
	if is_instance_valid(camp_flame) and camp_flame.material_override is ShaderMaterial:
		var mat := camp_flame.material_override as ShaderMaterial
		mat.set_shader_parameter("flame_outer", skin.flame_outer)
		mat.set_shader_parameter("flame_mid", skin.flame_mid)
		mat.set_shader_parameter("flame_core", skin.flame_core)
		mat.set_shader_parameter("spark_color", skin.spark)
	for node in camp_lit_nodes:
		if node is Light3D:
			node.light_color = skin.light
	if camp_rune_mat:
		camp_rune_mat.albedo_color = skin.rune
		camp_rune_mat.emission = skin.rune
	if camp_banner_mat:
		camp_banner_mat.set_shader_parameter("cloth_color", skin.banner)

func _round_tower(mesh: RefCounted,height: float,id: String) -> void:
	var layers := ceili(height/.35)
	var leave := [5,6] if id!="wall_bow" else [2,3]
	for layer in layers+2:
		var radius := lerpf(1.49,1.40,float(layer)/float(layers+1))
		var crown := layer >= layers
		for i in 14:
			if crown and (i%4==1 or i in leave):
				continue
			if i in leave and layer<5:
				continue
			var a := (i+float(layer%2)*.48)*TAU/14.
			if layer in [6,7] and i in [1,8,11]:
				continue
			var h := height/float(layers)
			var pos := Vector3(cos(a)*radius,layer*h,sin(a)*radius)
			mesh.block(pos,TAU*radius/14.-.026,h*(.82 if crown else 1.05),
				.44 if layer>0 else .57,PI*.5-a,LIMESTONE.lightened(sin(i*21.+layer)*.09),.087,.06*sin(i+layer),false)
	mesh.block(Vector3(0,height-.16,0),2.66,.18,2.13,.0,LIMESTONE,.17,.013,false)
	for i in 3:
		mesh.block(Vector3(-1.38+.17*i,i*.17,1.44+.28*(2-i)),.81,.18,.39,.0,LIMESTONE,.065,.02,false)

func _tower_skin(id: String) -> String:
	match id:
		"round_tower": return ROOT+"watch_tower.glb"
		"cut_bow": return ROOT+"sandstone_gate.glb"
	return ""

func _import_model(parent: Node3D,file: String,extent: Vector3,is_tree := false) -> Node3D:
	var prop := (load(file) as PackedScene).instantiate() as Node3D
	parent.add_child(prop)
	var bounds := AABB()
	for source: MeshInstance3D in prop.find_children("*","MeshInstance3D",true,false):
		bounds = bounds.merge(prop.global_transform.affine_inverse()*source.global_transform*source.get_aabb())
		source.set_meta("occlusion_opaque",true)
		if is_tree and source.mesh.get_surface_count() == 1:
			if not woodland_meshes.has(file):
				woodland_meshes[file] = _separate_crown(source.mesh)
			var slices: Array = woodland_meshes[file]
			var canopy := MeshInstance3D.new()
			canopy.name = "Overhanging crown"
			canopy.mesh = slices[1]
			field.stage.occlusion_view.picker.triangles_for(canopy.mesh)
			canopy.transform = source.transform
			canopy.set_meta("foliage_crown",true)
			source.mesh = slices[0]
			source.get_parent().add_child(canopy)
	if bounds.has_volume():
		prop.scale = extent/bounds.size
		prop.position = Vector3(-bounds.get_center().x,-bounds.position.y,-bounds.get_center().z)*prop.scale
	return prop

func _separate_crown(original: Mesh) -> Array[ArrayMesh]:
	var arrays := original.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var lower := PackedInt32Array()
	var crown := PackedInt32Array()
	var cut := original.get_aabb().position.y + original.get_aabb().size.y*.26
	for i in range(0,indices.size(),3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		if minf(points[a].y,minf(points[b].y,points[c].y)) > cut:
			crown.append_array(PackedInt32Array([a,b,c]))
		else:
			lower.append_array(PackedInt32Array([a,b,c]))
	var paint_layer := original.surface_get_material(0)
	var pieces: Array[ArrayMesh] = []
	for slice: PackedInt32Array in [lower,crown]:
		var piece := ArrayMesh.new()
		arrays[Mesh.ARRAY_INDEX] = slice
		piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		piece.surface_set_material(0,paint_layer)
		pieces.append(piece)
	return pieces

func _anchor(id: String,at: Vector2,yaw: float) -> Node3D:
	var node := Node3D.new()
	node.name = id
	node.position = field.floor_at(at)-Vector3.UP*.06
	node.rotation.y = yaw
	add_child(node)
	return node

func _loose_salvage(brush: RefCounted, form: String, count: int) -> void:
	for i in count:
		var offset := Vector3(.02,.0,.0) if count == 1 else Vector3(-.11+.14*i,.0,.15*(i%2))
		if form == "loose_bone":
			var axis := Vector3(cos(.55+i*1.3),.0,sin(.55+i*1.3))
			var mid := offset+Vector3.UP*(.15+.036*i)
			var points := PackedVector3Array([mid-axis*.29,mid-axis*.23,mid-axis*.12,mid+axis*.12,mid+axis*.24,mid+axis*.29])
			points[2].y += .029
			points[3].y += .019
			brush.smooth_tube(points,PackedFloat32Array([.055,.099,.055,.052,.092,.053]),BONE.lightened(.12),8,.08,false)
		else:
			var yaw := .6+i*1.4
			brush.block(offset+Vector3(0,.09,0),.26,.15,.19,yaw,Color("#594841"),.04,.07,false)
			brush.block(offset+Vector3(0,.215,0),.19,.034,.075,yaw,Color("#f1a24b"),.02,.04,false)

func _crate(brush: RefCounted,at: Vector3) -> void:
	for i in 3:
		brush.block(at+Vector3(-.19+.19*i,.06,0),.173,.262,.45,0,TIMBER.darkened(.061*i),.035,.033,false)
	for x in [-.24,.22]:
		brush.block(at+Vector3(x,.286,0),.046,.075,.51,.08,HEMP,.016,.034,false)

func _mesh(parent: Node3D,brush: RefCounted,material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = brush.build(true)
	mesh.material_override = material
	mesh.set_meta("occlusion_opaque",true)
	parent.add_child(mesh)
	return mesh

func _stone(tint: Color) -> ShaderMaterial:
	var pigment := ShaderMaterial.new()
	pigment.shader = CutStone
	pigment.set_shader_parameter("dry_stone",tint)
	pigment.set_shader_parameter("wet_stone",tint.darkened(.35))
	pigment.set_shader_parameter("moss",tint.lerp(Color("#62784b"),.53))
	pigment.set_shader_parameter("mineral_map",preload("res://scripts/valley/crossings/rock_face_03_diff.jpg"))
	pigment.set_shader_parameter("mineral_normal",preload("res://scripts/valley/crossings/rock_face_03_nor_gl.jpg"))
	return pigment

func _blocker(parent: Node3D,dimensions: Vector3,at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	parent.add_child(body)
	var collision_shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = dimensions
	collision_shape.shape = form
	collision_shape.position = at
	body.add_child(collision_shape)
	return body
