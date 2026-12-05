extends "res://tools/valley/feedback_trial.gd"
## Same formation and seed in both the live game and the pinned, pre-arsenal build.
class HordeCampaign extends TrialCampaign:
	var benchmark_bearing := Vector2.ZERO

	func sync_aim_to_facing(prefer_travel := false) -> void:
		if benchmark_bearing.is_zero_approx():
			super(prefer_travel)
		else:
			current.aim = benchmark_bearing

const LOADOUTS := [
	["blade","ring","spark","lamp","step"],
	["blade"], ["ring"], ["spark"], ["lamp"], ["step"], ["hook"], ["bolt"], ["oil"],
	["ring","hook","step","lamp","oil"],
	["blade","bolt","lamp","step","spark"],
	["spark","oil","hook","ring","bolt"],
	["vitality"],
]
const CLASSIC_BRANCHES := {"blade":["blade_quick","blade_heavy"], "ring":["ring_spin","ring_catch"], "spark":["spark_chain","spark_burst"], "step":["step_edge","step_oil"], "lamp":["lamp_frost","lamp_brand"]}
const TITLES := ["五系齐发","断阵重斩","六环齐放","飞烬齐射","霜火灯","踏火破阵","收网","破城弩","焚路","贴身穿阵","引怪成列","绕火聚怪","护心坠"]
const MOB_TYPES := [Enemy.CRAWLER,Enemy.CRAWLER,Enemy.SHADE,Enemy.CRAWLER,Enemy.COLOSSUS,Enemy.CRAWLER,Enemy.CRAWLER,Enemy.SHADE]
var classic := "--classic" in OS.get_cmdline_user_args()
const FORMATIONS := ["四面围攻","狭路纵列","精英混编"]
const BATTLE_SEEDS := [TRIAL_SEED, 31849, 31853]
const ROUTES_PER_FRAME := 6
var preset := 0
var formation := 0
var battle_seed := TRIAL_SEED
var rotation_offset := 0.
var elite_times: Array[float] = []
var control_seconds := 0.
var damage_received := 0.
var previous_hp := 100.
var formation_chooser: OptionButton
var seed_chooser: OptionButton
var shake := true
var serial := 0
var reinforce_left := 4.
var chooser := OptionButton.new()
var fight_button := Button.new()
var shake_button := CheckButton.new()
var preview_warmup: SubViewport

func make_controls() -> void:
	process_priority = 1
	controls_layer.layer = 24
	controls_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(controls_layer)
	var box := VBoxContainer.new()
	box.position = Vector2(18,120)
	controls_layer.add_child(box)
	box.add_child(chooser)
	if classic:
		chooser.add_item("旧版 · 双环与五系满级")
	else:
		for title in TITLES: chooser.add_item(title)
	chooser.item_selected.connect(func(index: int): preset = index; start_trial.call_deferred())
	if not classic:
		formation_chooser = OptionButton.new()
		seed_chooser = OptionButton.new()
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--preset="): preset = clampi(arg.get_slice("=",1).to_int(),0,TITLES.size()-1)
			if arg.begins_with("--formation="): formation = clampi(arg.get_slice("=",1).to_int(),0,FORMATIONS.size()-1)
			if arg.begins_with("--seed=") and arg.get_slice("=",1).to_int() in BATTLE_SEEDS:
				battle_seed = arg.get_slice("=",1).to_int()
		for title in FORMATIONS: formation_chooser.add_item(title)
		for i in BATTLE_SEEDS.size(): seed_chooser.add_item("阵位 %d" % (i+1))
		formation_chooser.item_selected.connect(func(i: int): formation = i; start_trial.call_deferred())
		seed_chooser.item_selected.connect(func(i: int): battle_seed = BATTLE_SEEDS[i]; start_trial.call_deferred())
		box.add_child(formation_chooser)
		box.add_child(seed_chooser)
	box.add_child(fight_button)
	fight_button.pressed.connect(func():
		if get_tree().paused: engage()
		else: start_trial.call_deferred())
	shake_button.text = "镜头震动"
	shake_button.button_pressed = shake
	box.add_child(shake_button)
	var launcher := OS.get_environment("NIGHTWATCH_HORDE_LAUNCHER")
	if FileAccess.file_exists(launcher) and OS.get_name() == "macOS":
		var switch_build := Button.new()
		switch_build.text = "切换到新版" if classic else "对照旧版双环"
		box.add_child(switch_build)
		switch_build.pressed.connect(func():
			var args := PackedStringArray([launcher])
			if not classic: args.append("--classic")
			if OS.create_process("/bin/zsh",args) > 0: get_tree().quit())
	shake_button.toggled.connect(func(enabled: bool): shake = enabled; apply_shake())

func apply_shake() -> void:
	if is_instance_valid(world):
		var impact = world.campaign.lighting.impact
		if "shake_enabled" in impact:
			impact.shake_enabled = shake
		impact.clear_impulse()

func start_trial() -> void:
	get_tree().paused = false
	if is_instance_valid(world): world.free()
	seed(battle_seed)
	var book := Legacy.new()
	book.file_path = profile
	book.seed_value = battle_seed
	book.journal = {"oath":true,"fence":true,"fire":true,"health":true,"oil":true,"upgrade":true}
	for kind in Enemy.NAMES.size(): book.journal["foe/%d" % kind] = true
	for gear in LOADOUTS[preset]:
		book.levels[gear] = 3 if classic else 6
		if classic:
			for side in CLASSIC_BRANCHES[gear]:
				book.levels[side] = 3
	book.learned = 45 if classic else LOADOUTS[preset].size()*6
	if "finale_unlocked" in book: book.set("finale_unlocked",true)
	book.save()
	world = Stage.instantiate()
	world.campaign_script = HordeCampaign
	add_child(world)
	var c = world.campaign
	c.chapter = 7
	for i in 7: c.cleared_sites[c.Sites.CAMPS[i].id] = true
	c.select_site(7)
	var field = c.current
	world.walker.place_at(field.manifest.fire)
	if not c.begin_night():
		push_error("北墙试玩未能进入守夜")
		return
	world.walker.place_at_world(field.floor_at(Vector2(0,140),.11))
	world.focus = world.walker.position
	world.update_camera(1.)
	field.player = field.field_point(world.walker.global_position)
	field.spawner.schedule.clear()
	field.lantern_on = true
	serial = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = battle_seed
	rotation_offset = 0. if battle_seed == TRIAL_SEED else rng.randf_range(-PI,PI)
	elite_times.clear()
	damage_received = 0.
	control_seconds = 0.
	previous_hp = field.combat.player_sys.player_hp
	field.combat.enemy_felled.connect(record_elite)
	reinforce_left = 4.
	for i in 48: spawn_horde(field,145.+66.*floori(i/16.))
	c._refresh_hud()
	c.present(.001)
	chooser.select(preset)
	if not classic:
		formation_chooser.select(formation)
		seed_chooser.select(BATTLE_SEEDS.find(battle_seed))
	fight_button.text = "迎战（Enter）"
	fight_button.grab_focus()
	get_window().title = "长夜守望者 · 北墙尸潮对照"
	apply_shake()
	get_tree().paused = true
	if not classic:
		# Static colliders can settle while combat and input remain paused.
		PhysicsServer3D.set_active(true)
		c.lighting.figures.process_mode = Node.PROCESS_MODE_ALWAYS
		prepare_formation(field)
		if DisplayServer.get_name() != "headless":
			prepare_combat_view()
	restarted.emit()

func prepare_formation(field: Node2D) -> void:
	# Only query the stationary formation. Early engagement uses normal
	# pathfinding for any routes that haven't been prepared yet.
	var count: int = field.combat.enemies.size()
	var tree := get_tree()
	await tree.physics_frame
	for start in range(0, count, ROUTES_PER_FRAME):
		await tree.physics_frame
		if not is_instance_valid(field) or not field.is_inside_tree() or not tree.paused: return
		if start == 0:
			world.campaign.finish_pickup_placement()
			world.update_camera(0.)
			world.campaign.present(0.)
		for i in range(start, mini(start + ROUTES_PER_FRAME, count)):
			var foe = field.combat.enemies[i]
			field.prepare_pursuit(foe.position, foe.radius)
	PhysicsServer3D.set_active(false)

func _exit_tree() -> void:
	if not classic and get_tree().paused: PhysicsServer3D.set_active(false)
	super()

func prepare_combat_view() -> void:
	var warmup = load("res://scripts/valley/VigilPipelineWarmup.gd").new()
	warmup.world_3d = World3D.new()
	warmup.render_target_update_mode = SubViewport.UPDATE_DISABLED
	world.add_child(warmup)
	preview_warmup = warmup
	warmup.prepare_encounter(world)

func engage() -> void:
	fight_button.release_focus()
	get_tree().paused = false
	if is_instance_valid(preview_warmup): preview_warmup.queue_free()
	if not classic: world.campaign.lighting.figures.process_mode = Node.PROCESS_MODE_INHERIT
	fight_button.text = "F6  重开"

func spawn_horde(field, radius: float) -> void:
	var kind: int = MOB_TYPES[serial % MOB_TYPES.size()]
	var is_elite := formation == 2 and serial%12 == 4
	if is_elite: kind = Enemy.COLOSSUS if serial%24==4 else Enemy.BELL
	var previous_elite: bool = field.elite
	if is_elite: field.elite = true
	var foe = field.combat.spawn(kind,0)
	field.elite = previous_elite
	if not foe: return
	var outward := Vector2.RIGHT.rotated(serial * 2.39996 + rotation_offset)
	if formation == 1:
		# Keep the same radial pressure and counts; stagger the files across two lanes.
		var angle := rotation_offset + (PI if serial%2 else 0.) + .08*(serial%5-2)
		outward = Vector2.from_angle(angle)
	if is_elite: foe.set_meta("trial_elite_spawn", field.night_age)
	serial += 1
	foe.position = field.player + radius * outward
	foe.path = PackedVector2Array([foe.position, field.player, Vector2.ZERO])
	foe.waypoint = 1
	foe.facing = -outward
	foe.set_meta("vigil_xp",0)

func record_elite(foe: Node2D) -> void:
	if foe.has_meta("trial_elite_spawn"):
		elite_times.append(world.campaign.current.night_age - float(foe.get_meta("trial_elite_spawn")))

func observe(field, delta: float) -> void:
	var hp: float = field.combat.player_sys.player_hp
	damage_received += maxf(0., previous_hp-hp)
	previous_hp = hp
	for foe in field.combat.enemies:
		if not foe.removed and (foe.rooted>0. or foe.chill_left>0. or foe.frozen_left>0.):
			control_seconds += delta

func _process(_delta: float) -> void:
	if classic and not shake and is_instance_valid(world):
		world.camera.global_transform = world.guide_camera.global_transform

func _physics_process(delta: float) -> void:
	if not is_instance_valid(world) or not world.foreground: return
	var c = world.campaign
	if c.failed or c.modal_open() or not c.current.night or c.current.ended: return
	if not classic: observe(c.current, delta)
	reinforce_left -= delta
	if reinforce_left <= 0.:
		reinforce_left += 4.
		for i in mini(8,48-c.current.combat.count_enemies()): spawn_horde(c.current,310.)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F6:
		get_viewport().set_input_as_handled()
		start_trial.call_deferred()
