extends "res://scripts/campaign/Main.gd"

const Terrain = preload("res://scripts/campaign/MarchTerrain.gd")
const RoadRig = preload("res://scripts/campaign/RoadWatcher.gd")
const Checkpoint = preload("res://scripts/campaign/MarchCheckpoint.gd")
const Fields = preload("res://scripts/battle/BattleMaps.gd")
const FieldScene = preload("res://scenes/levels/BaseBattleLevel.tscn")
const ForgeScene = preload("res://scenes/ui/OathForgeUI.tscn")
const CAMPS := ["锈剑营火", "风口驿营", "水门营火", "北墙烽台"]
const STATIONS := ["驿路行营", "刻誓道碑", "逃兵的窝棚"]
const DAY_SECONDS := [85.0, 110.0, 110.0, 115.0]
const CAMP_REACH := 120.0
var world: Node2D
var terrain: Terrain
var traveler: RoadRig
var camera: Camera2D
var daylight: CanvasModulate
var regions: Array = []
var camps := PackedVector2Array()
var position_world := Vector2.ZERO
var owner_index := 0
var stage := 0
var defending := false
var day_left := 85.0
var guidance_left := 0.0
var waypoint := Vector2.ZERO
var locked := false
var checkpoint := Checkpoint.new()
var checkpoint_position := Vector2.ZERO
var checkpoint_owner := 0
var forge_layer: CanvasLayer
var forge: Control
var visiting_station := -1
var visited_stations: Array[int] = []
var rendered_tiles: Array[bool] = []

func _ready() -> void:
	if RunState.nodes.is_empty():
		RunState.start_new()
	start_march()

func start_march() -> void:
	world = Node2D.new()
	world.name = "大陆"
	set_screen(world)
	terrain = Terrain.new()
	world.add_child(terrain)
	regions.clear()
	camps.clear()
	rendered_tiles.clear()
	owner_index = 0
	stage = 0
	day_left = DAY_SECONDS[0]
	defending = false
	locked = false
	visited_stations.clear()
	visiting_station = -1
	for i in CAMPS.size():
		var region = FieldScene.instantiate()
		region.name = Fields.NAMES[i]
		region.biome = i
		region.march_mode = true
		region.position = terrain.region_origin(i)
		region.march_motion = resolve_local.bind(i)
		regions.append(region)
		world.add_child(region)
		# A single clock drives all zones, including an unattended night camp.
		region.set_physics_process(false)
		region.march_present = i == owner_index
		region.hud.visible = region.march_present
		region.march_advance_requested.connect(start_early)
		region.march_resolved.connect(resolve_night.bind(i), CONNECT_DEFERRED)
		region.return_requested.connect(confirm_restart)
		camps.append(region.position + region.fire_point)
		rendered_tiles.append(true)
	position_world = regions[0].position + regions[0].player
	daylight = CanvasModulate.new()
	daylight.color = Color("#ececdb")
	world.add_child(daylight)
	camera = Camera2D.new()
	camera.zoom = Vector2.ONE * 1.20
	world.add_child(camera)
	camera.make_current()
	traveler = RoadRig.new()
	world.add_child(traveler)
	traveler.setup(regions[0])
	locate_watcher(position_world)
	waypoint = camps[0]
	guidance_left = 0.0
	update_camera(0.0, true)
	refresh_navigation()
	regions[0].announce("第一夜守锈剑营火。白天可沿古道探索四境，按 M 查看营地。")

func resolve_local(from: Vector2, motion: Vector2, radius: float, index: int) -> Vector2:
	var origin: Vector2 = regions[index].position
	return terrain.resolve_motion(from + origin, motion, radius, regions) - origin

func locate_watcher(at: Vector2) -> void:
	position_world = at
	var next: int = terrain.region_at(at)
	if next >= 0 and next != owner_index:
		var prior = regions[owner_index]
		var destination = regions[next]
		destination.player = at - destination.position
		prior.march_transfer_watcher(destination)
		prior.march_present = false
		owner_index = next
		destination.march_present = true
		destination.hud.show()
		guidance_left = 0.0
	for tile in regions:
		tile.player = at - tile.position
	var local = regions[owner_index]
	local.aim = position_world.direction_to(world.get_global_mouse_position())
	if local.aim.is_zero_approx():
		local.aim = Vector2.RIGHT

func _physics_process(delta: float) -> void:
	if locked or regions.is_empty():
		return
	var local = regions[owner_index]
	if local.paused or local.hud.is_march_map_open():
		return
	locate_watcher(local.position + local.player)
	local.move_watcher(delta)
	locate_watcher(local.position + local.player)
	local = regions[owner_index]
	# Player knockback, lunges and dashes may cross a boundary in this step.
	local._physics_process(delta)
	locate_watcher(local.position + local.player)
	if defending and owner_index != stage and regions[stage] != local:
		regions[stage]._physics_process(delta)
	if not defending:
		day_left = maxf(0.0, day_left - delta)
		if day_left <= 0.0:
			begin_defense()
	var active = regions[owner_index]
	traveler.follow(active, position_world, terrain.region_at(position_world) < 0, delta)
	update_camera(delta)
	guidance_left -= delta
	if guidance_left <= 0.0:
		waypoint = terrain.guidance(position_world, stage, regions)
		guidance_left = 0.30
	refresh_navigation()

func update_camera(delta: float, snap := false) -> void:
	var wanted := position_world
	var index: int = terrain.region_at(position_world)
	if index >= 0:
		var origin: Vector2 = regions[index].position
		var relative := position_world - origin
		var edge := minf(minf(relative.x, Fields.SIZE.x - relative.x), minf(relative.y, Fields.SIZE.y - relative.y))
		var inside := Vector2(clampf(relative.x, 490, Fields.SIZE.x - 490), clampf(relative.y, 312, Fields.SIZE.y - 312))
		wanted = wanted.lerp(origin + inside, smoothstep(22.0, 210.0, edge))
	camera.position = wanted if snap else camera.position.lerp(wanted, 1.0 - exp(-delta * 8.0))
	var active = regions[owner_index]
	camera.offset = active.scenery.impact.camera_offset() if active.march_present else Vector2.ZERO
	var visible_area := get_viewport().get_visible_rect().size / camera.zoom
	var view := Rect2(camera.position - visible_area * 0.5, visible_area).grow(80.0)
	for i in regions.size():
		var show_tile := view.intersects(Rect2(regions[i].position, Fields.SIZE))
		if show_tile != rendered_tiles[i]:
			regions[i].scenery.visible = show_tile
			regions[i].scenery.set_process(show_tile)
			rendered_tiles[i] = show_tile
		if show_tile and i != owner_index and not regions[i].march_defending:
			regions[i].scenery.model.relight(defending, regions[i].fire_hp / 100.0, active.clock)

func refresh_navigation() -> void:
	var active = regions[owner_index]
	var target = regions[stage]
	var place: String = "烽火古道" if terrain.region_at(position_world) < 0 else Fields.NAMES[owner_index]
	var near := position_world.distance_to(camps[stage]) <= CAMP_REACH
	active.hud.set_march_status(stage, place, CAMPS[stage], defending,
		target.phases.left if defending else day_left, near, position_world, waypoint, camps)
	var state = active.build_view_state()
	state.fire_hp = target.fire_hp
	state.phase_progress = target.phases.progress() if defending else day_left / DAY_SECONDS[stage]
	var stop := nearest_station()
	if stop >= 0:
		state.action_hint = "E  " + STATIONS[stop]
	active.hud.apply_state(state)

func start_early() -> void:
	if not locked and not defending and position_world.distance_to(camps[stage]) <= CAMP_REACH:
		begin_defense()

func begin_defense() -> void:
	if defending or locked:
		return
	checkpoint.capture(regions, owner_index, RunState)
	checkpoint_owner = owner_index
	checkpoint_position = position_world
	defending = true
	for region in regions:
		if region.open_slot >= 0:
			region.close_build()
		region.march_world_night = true
	daylight.color = Color("#a3b3c9")
	var target = regions[stage]
	target.march_begin_night(0 if stage == 0 else 1, stage == 3, stage == 2)
	regions[owner_index].announce("第%d夜 · %s遭到袭击" % [stage + 1, CAMPS[stage]])
	refresh_navigation()

func resolve_night(won: bool, camp: int) -> void:
	if not defending or camp != stage or locked:
		return
	defending = false
	set_world_locked(true)
	if not won:
		var panel := make_modal("第%d夜 · %s" % [stage+1, CAMPS[stage]], "营火熄灭", "可以回到这一夜开始前，再次整备和布防。")
		Atlas.button(panel, "重试本夜", Rect2(72,246,405,46), retry_night, true)
		Atlas.button(panel, "重开行程", Rect2(72,310,405,44), confirm_restart)
		return
	if RunState.oaths.size() == OathDatabase.OATHS.size():
		dawn()
	else:
		open_forge("SWORE" if stage == 0 and RunState.cycle == 1 else "", false, dawn)

func open_forge(force_id: String, reroll: bool, after: Callable) -> void:
	close_modal(false)
	set_world_locked(true)
	forge_layer = CanvasLayer.new()
	forge_layer.layer = 32
	add_child(forge_layer)
	forge = ForgeScene.instantiate()
	forge_layer.add_child(forge)
	forge.chosen.connect(finish_forge.bind(after), CONNECT_ONE_SHOT)
	forge.configure(RunState, force_id, reroll)

func finish_forge(id: String, after: Callable) -> void:
	RunState.add_oath(id)
	remove_child(forge_layer)
	forge_layer.queue_free()
	forge = null
	after.call_deferred()

func dawn() -> void:
	regions[stage].play_cue("dawn")
	var sunlight := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sunlight.tween_property(daylight, "color", Color("#ececdb"), 3.2)
	sunlight.tween_callback(_finish_dawn)

func _finish_dawn() -> void:
	for region in regions:
		region.march_end_night()
	var earned := RunState.settle_battle(regions[stage].fire_hp, stage == 2)
	if not earned.is_empty():
		var panel := make_modal(CAMPS[stage], earned, RunState.RELICS[earned])
		Atlas.button(panel, "收下遗物", Rect2(72,259,405,47), _advance_march, true)
	else:
		_advance_march()

func _advance_march() -> void:
	close_modal(false)
	if stage == 3:
		var panel := make_modal("黑曜长墙", "四境烽火已连", "永夜先驱倒下了。可带着誓言、蓝图、遗物和余下的材料，开始下一轮巡夜。")
		Atlas.button(panel, "进入永夜轮回 %d" % (RunState.cycle+1), Rect2(72,250,405,47), next_cycle, true)
		Atlas.button(panel, "重新开始", Rect2(72,310,405,44), restart)
		return
	stage += 1
	day_left = DAY_SECONDS[stage]
	regions[stage].fire_hp = RunState.fire_start
	for region in regions:
		region.combat.refresh_links()
	# Rations from a successful vigil accompany the same traveler.
	var local = regions[owner_index]
	local.oil = minf(100.0, local.oil + 30.0)
	waypoint = camps[stage]
	guidance_left = 0.0
	set_world_locked(false)
	refresh_navigation()
	local.announce("天亮了。沿古道前往%s，第%d夜在那里守火。" % [CAMPS[stage], stage + 1])

func retry_night() -> void:
	close_modal(false)
	for region in regions:
		region.march_end_night()
	# The checkpoint may be on a connecting trail or in a different region.
	for i in regions.size():
		regions[i].march_present = i == checkpoint_owner
		regions[i].hud.visible = i == checkpoint_owner
	owner_index = checkpoint_owner
	locate_watcher(checkpoint_position)
	checkpoint.restore(regions, owner_index, RunState)
	daylight.color = Color("#ececdb")
	day_left = DAY_SECONDS[stage]
	guidance_left = 0.0
	set_world_locked(false)
	update_camera(0.0, true)
	refresh_navigation()

func nearest_station() -> int:
	if defending:
		return -1
	for i in STATIONS.size():
		if i not in visited_stations and position_world.distance_squared_to(terrain.waystation_position(i)) < 68.0 ** 2:
			return i
	return -1

func visit_station(index: int) -> void:
	visiting_station = index
	set_world_locked(true)
	match index:
		0:
			var panel := make_modal("驿路行营", "巡路匠的工作棚", "可以派人给今夜的营地送柴，或在残图上学习一种修缮工艺。", leave_station)
			Atlas.button(panel, "给今晚营地添火 · 火势 +40", Rect2(72,232,405,42), rest_at_camp, true)
			Atlas.button(panel, "挑选修缮图样", Rect2(72,289,405,42), show_blueprints)
			Atlas.button(panel, "继续赶路", Rect2(72,344,405,38), leave_station)
		1: open_forge("", true, finish_node)
		2: show_encounter(0)

func rest_at_camp() -> void:
	regions[stage].fire_hp = minf(100.0, regions[stage].fire_hp + 40.0)
	finish_node()

func show_camp() -> void:
	visit_station(0)

func shelter_deserter() -> void:
	var target = regions[stage].combat
	regions[owner_index].oil *= 0.70
	if target.ally == null:
		target.ally = target.WATCHER_SCENE.instantiate()
		target.ally.draw_body = false
		target.ally.lantern_on = false
		target.ally.position = regions[stage].fire_point + Vector2(32,22)
		target.add_child(target.ally)
		target.player_sys.ally = target.ally
	finish_node()

func finish_node() -> void:
	if visiting_station >= 0:
		visited_stations.append(visiting_station)
	leave_station()

func leave_station() -> void:
	visiting_station = -1
	close_modal(false)
	set_world_locked(false)

func set_world_locked(value: bool) -> void:
	locked = value
	world.process_mode = Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT
	if value:
		regions[owner_index].cancel_pointer_attack()
		if regions[owner_index].open_slot >= 0:
			regions[owner_index].close_build()

func confirm_restart() -> void:
	var was_loss: bool = locked and not defending and regions[stage].fire_hp <= 0.0
	if regions[owner_index].paused and not regions[owner_index].perk_open:
		regions[owner_index].toggle_pause()
	set_world_locked(true)
	var resume := show_retry_prompt if was_loss else leave_station
	var panel := make_modal("烽火古道", "重新开始行程？", "从陨王遗谷重新出发，本轮的据点、物资和誓言将重置。", resume)
	Atlas.button(panel, "重新开始", Rect2(72,249,405,47), restart, true)
	Atlas.button(panel, "返回", Rect2(72,313,405,43), resume)

func show_retry_prompt() -> void:
	locked = false
	defending = true
	resolve_night(false, stage)

func restart() -> void:
	RunState.start_new()
	start_march()

func next_cycle() -> void:
	RunState.start_next_cycle()
	start_march()

func _input(event: InputEvent) -> void:
	if locked:
		super._input(event)
		return
	if regions.is_empty() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var active = regions[owner_index]
	if active.paused or active.open_slot >= 0:
		return
	if event.keycode == KEY_M or (event.keycode == KEY_ESCAPE and active.hud.is_march_map_open()):
		active.cancel_pointer_attack()
		active.hud.toggle_march_map()
		get_viewport().set_input_as_handled()
	elif active.hud.is_march_map_open():
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_E:
		var index := nearest_station()
		if index >= 0:
			get_viewport().set_input_as_handled()
			visit_station(index)
