extends RefCounted

const Brush := preload("res://scripts/model/MeshBuilder.gd")
const Devices := preload("res://scripts/model/SiteStructures.gd")
const OAK := Color("#705138")
const IRON := Color("#494842")
var moving: Node3D
var linkage: Node3D
var mill := false
var clues: Array[MeshInstance3D] = []
var displayed := -1
var displayed_lane := -1

func place(w) -> void:
	var f = w.field
	var site: Dictionary = f.manifest
	mill = site.industry=="clutch"
	var house = w._anchor("磨房" if mill else "双窑",f.to_field(site.building),0.)
	var extent := Vector3(5.7,4.1,4.) if mill else Vector3(5.7,3.,3.7)
	w._import_model(house,w.ROOT+str(site.id)+".glb",extent)
	w._blocker(house,Vector3(extent.x*.82,2.1,extent.z*.8),Vector3.UP*1.05)
	dress_workyard(w,house)
	var brush := Brush.new()
	moving = Node3D.new()
	if mill:
		house.add_child(moving)
		moving.position = Vector3(2.9,1.57,.0)
		for i in 16:
			var a := Vector3(0,cos(i*TAU/16.),sin(i*TAU/16.))*1.37
			var b := Vector3(0,cos((i+1)*TAU/16.),sin((i+1)*TAU/16.))*1.37
			for x in [-.31,.31]:
				Devices.beam(brush,a+Vector3.RIGHT*x,b+Vector3.RIGHT*x,.14,OAK)
			if i%2==0: Devices.beam(brush,Vector3.ZERO,a,.13,OAK)
			Devices.beam(brush,a-Vector3.RIGHT*.42,a+Vector3.RIGHT*.42,.22,OAK.lightened(.08))
		Devices.beam(brush,Vector3.LEFT*.65,Vector3.RIGHT*.64,.29,IRON)
	else:
		w.sites[0].anchor.add_child(moving)
		moving.position.y = .32
		var folds := PackedVector3Array([Vector3.ZERO,Vector3.UP*.15,Vector3.UP*.28,Vector3.UP*.43])
		brush.tube(folds,PackedFloat32Array([.26,.41,.35,.23]),Color("#955d42"),10,.13,false)
		Devices.beam(brush,Vector3(-.58,.44,0),Vector3(.74,.44,0),.13,OAK)
	w._mesh(moving,brush,w.paint)
	linkage = Node3D.new()
	w.sites[0].anchor.add_child(linkage)
	var lever := Brush.new()
	Devices.beam(lever,Vector3(0,.17,0),Vector3(.36,.97,.08),.10,IRON)
	Devices.beam(lever,Vector3(.29,.97,-.14),Vector3(.42,.97,.22),.10,OAK)
	w._mesh(linkage,lever,w.paint)
	for lane in (1 if mill else 2):
		var line := Brush.new()
		var route: PackedVector2Array = f.machine_channel(lane)
		var end: Vector3 = f.floor_at(route[-1])
		for i in range(3,route.size()-6,3):
			var here: Vector3 = f.floor_at(route[i],.015)
			var next: Vector3 = f.floor_at(route[i+3],.015)
			var side := (next-here).cross(Vector3.UP).normalized()
			for sign_value: float in [-1.,1.]:
				var offset := side*sign_value*.56
				Devices.beam(line,here+offset-end,next+offset-end,.085,IRON if mill else Color("#514037"))
		var bed = w._anchor("引水槽" if mill else "排烟沟",Vector2.ZERO,0.)
		bed.position = end
		w._mesh(bed,line,w.paint)

func dress_workyard(w,house: Node3D) -> void:
	var f = w.field
	var timber := Brush.new()
	if mill:
		# Follow the visible shaft from the wheel to the player's clutch.
		var axle := Vector3(2.98,1.52,0.)
		var foot: Vector3 = house.to_local(w.sites[0].anchor.global_position)+Vector3.UP*.57
		Devices.beam(timber,axle,foot,.18,IRON)
		for i in 5:
			var link := axle.lerp(foot,(i+.5)/5.)
			timber.block(link,.29,.23,.26,.2,OAK,.035,.05,false)
	else:
		# The buried air duct crosses underneath the camp fence.
		var mouth := Vector3(2.2,.46,.45)
		var elbow := mouth + Vector3.RIGHT*.42
		Devices.beam(timber,mouth,elbow,.32,IRON)
		Devices.beam(timber,elbow,elbow-Vector3.UP*.56,.32,IRON)
		var intake := Brush.new()
		Devices.beam(intake,Vector3(0,.24,0),Vector3(-.52,.24,0),.29,IRON)
		Devices.beam(intake,Vector3(-.52,.24,0),Vector3(-.52,-.12,0),.29,IRON)
		w._mesh(w.sites[0].anchor,intake,w.paint)
		var cart=w._anchor("翻倒的炭车",f.to_field(f.manifest.cache[1][0])+Vector2(48.,18.),-.45)
		var wagon:=Brush.new()
		for i in 5:
			wagon.block(Vector3(0,.27,-.47+i*.23),1.08,.10,.21,0.,OAK,.018,.06,false)
		for side: float in [-1.,1.]:
			Devices.beam(wagon,Vector3(side*.54,.28,-.58),Vector3(side*.61,.63,-.58),.09,OAK)
			Devices.beam(wagon,Vector3(side*.54,.28,.55),Vector3(side*.61,.63,.55),.09,OAK)
			Devices.beam(wagon,Vector3(side*.62,.6,-.66),Vector3(side*.62,.6,.64),.14,OAK)
			for i in 10:
				var a:=Vector3(side*.65,cos(i*TAU/10.)*.38+.24,sin(i*TAU/10.)*.38)
				var b:=Vector3(side*.65,cos((i+1)*TAU/10.)*.38+.24,sin((i+1)*TAU/10.)*.38)
				Devices.beam(wagon,a,b,.075,IRON)
				if i%2==0: Devices.beam(wagon,a,Vector3(side*.65,.24,0),.055,OAK)
		w._mesh(cart,wagon,w.paint).rotation.z=-.37
		for i in 12:
			timber.block(Vector3(2.+.52*sin(i*3.),.04+(i%3)*.07,1.2+.65*cos(i*2.1)),.27,.23,.29,i*.8,Color("#373533"),.045,.18,false)
	w._mesh(house,timber,w.paint)

func update(f) -> void:
	if not moving: return
	var repaired: bool = f.combat.towers[0].level>0 and f.combat.towers[0].health>0
	linkage.rotation.z = -.48 if f.machine_active>0. else .32
	if mill:
		if repaired: moving.rotation.x = f.machine_phase
	else:
		moving.scale.y = 1.+.31*sin(f.clock*12.) if f.machine_active>0. else (1. if repaired else .55)

func build_signs(w) -> void:
	for kind in 3:
		var b := Brush.new()
		for i in 7:
			var pos := Vector3((i%2-.5)*.37,.05,i*.24)
			match kind:
				0: b.block(pos,.24,.045,.34,.29,Color("#513f31"),.05,.04,false)
				1:
					b.triangle(pos,pos+Vector3(-.14,.095,.10),pos+Vector3(.01,.03,.17),Color("#dfcbaa"))
					b.triangle(pos,pos+Vector3(.10,.08,-.06),pos+Vector3(.01,.03,.17),Color("#c9b175"))
				2: b.block(pos,.09,.04,.29,.34,Color("#483f44"),.03,.05,false)
		var sign_mesh = w._mesh(w,b,w.paint)
		sign_mesh.hide()
		clues.append(sign_mesh)

func show_sign(w,visible_here: bool) -> void:
	var f = w.field
	var target: int = f.threat if visible_here and not f.teaching_watch() else -1
	if displayed==target and displayed_lane==f.main_lane: return
	if displayed>=0 and displayed!=target: clues[displayed].hide()
	if target>=0:
		var path: PackedVector2Array = f.paths[f.main_lane]
		var at: Vector2 = path[floori(path.size()*.67)]
		clues[target].position = f.floor_at(at,.03)
		clues[target].show()
	displayed = target
	displayed_lane = f.main_lane
