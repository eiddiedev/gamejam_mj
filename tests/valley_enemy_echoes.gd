extends SceneTree

const STAGE := "res://scenes/valley/ValleyVigil.tscn"
const Enemy := preload("res://scripts/entities/EnemyController.gd")
const Echoes := preload("res://scripts/model/EnemyEchoes.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var stage = load(STAGE).instantiate()
	root.add_child(stage)
	await physics_frame
	stage.set_physics_process(false)
	stage.set_process(false)
	stage.walker.set_physics_process(false)
	var c = stage.campaign
	var field = c.current
	field.begin_guard(1)
	field.combat.clear_enemies()
	var figures = c.lighting.figures
	var echoes: Echoes = figures.echoes
	var foes: Array = []
	for kind in Enemy.NAMES.size():
		var foe = field.combat.spawn(kind,0)
		foe.position = field.player+Vector2.from_angle(kind*.85)*72.
		foe.lit = kind != Enemy.SHADE
		foes.append(foe)
	figures.sync(.01)
	for foe in foes:
		var body: StandardMaterial3D = figures.actors[foe].material
		check(body.next_pass == (null if foe.kind == Enemy.SHADE else figures.enemy_edge),
			"Living enemies share the occluded outline and hidden shades have none")
	for foe in foes: field.combat.damage_enemy(foe,5.,true)
	figures.sync(.05)
	check(echoes.events.size()==6,"Only six visible enemies have a wound")
	check(not (echoes.events.any(func(trace): return trace.kind == Enemy.SHADE)),"Shadow remains hidden behind the contact")
	var shade = foes[Enemy.SHADE]
	var shade_body: StandardMaterial3D = figures.actors[shade].material
	shade.lit = true
	figures.sync(.28)
	check(shade_body.next_pass == figures.enemy_edge,"The lantern reveals the shade's outline")
	shade.lit = false
	figures.sync(.01)
	check(shade_body.next_pass == null,"Losing the lantern immediately removes the outline during fade-out")
	shade.lit = true
	figures.sync(.10)
	for foe in foes:
		field.combat.damage_enemy(foe,10000.,true,true)
	figures.sync(.04)
	var broken := {}
	for trace in echoes.events:
		if trace.phase == Echoes.BREAK: broken[trace.kind] = true
	check(broken.size()==7,"All seven slain enemy families emit a species-specific death mark")
	for frame in 58: figures.sync(1./60.)
	check(echoes.stamps.visible_instance_count==0 and echoes.events.is_empty(),"Every death mark expires")
	field.combat.clear_enemies()
	var boss = field.combat.spawn(Enemy.COLOSSUS,0)
	boss.boss_title = "断剑骸将"
	boss.position = field.player+Vector2.LEFT*48.
	figures.sync(.02)
	field.combat.enemy_sys.prepare_enemy_attack(boss,Enemy.TARGET_PLAYER,field.player)
	figures.sync(.02)
	check(echoes.fault.visible and not echoes.fault_discharged,"A committed champion slam paints a warning")
	var verts: PackedVector3Array = echoes.fault.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for point in verts:
		var pos: Vector2 = field.field_point(point)
		check(absf(point.y-field.floor_at(pos,.042).y)<.004,"Warning vertices follow the battlefield surface")
		if pos.distance_to(boss.position)>1.:
			check(boss.facing.dot(boss.position.direction_to(pos))>.129,"Back of the champion is outside warning")
	boss.tell = 0.
	boss.attack_target = Enemy.TARGET_NONE
	figures.sync(.02)
	check(not echoes.fault.visible,"Interrupted windup never emits a false slam")
	field.combat.enemy_sys.prepare_enemy_attack(boss,Enemy.TARGET_PLAYER,field.player)
	figures.sync(.02)
	boss.tell = .005
	field.combat.enemy_sys.update_enemy_attack(boss,.02)
	figures.sync(.02)
	check(echoes.fault.visible and echoes.fault_discharged,"The actual release ignites the fault")
	check(echoes.slabs.visible_instance_count == Echoes.SLAB_COUNT,"Real impact lifts the fractured ground slabs")
	for frame in 38: figures.sync(1./60.)
	check(echoes.slabs.visible_instance_count == 0,"The arena floor clears again after impact")
	# Overlap mixed hits with an elite kill, then leave night in the same frame.
	for i in 56: echoes.start_echo(boss,figures.actors[boss],Echoes.HURT)
	figures.sync(.016)
	check(echoes.events.size() == Echoes.IMPACT_LIMIT and echoes.stamp_count <= Echoes.IMPACT_LIMIT+Echoes.TELL_LIMIT,"Crowd bursts stay inside the shared instance budget")
	figures.clear_night_actors()
	check(echoes.events.is_empty() and echoes.stamps.visible_instance_count == 0 and not echoes.fault.visible,"Night exit clears both layered effects")
	stage.free()
	print("Enemy echoes: %d failures" % failures)
	quit(int(failures > 0))
