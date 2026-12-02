extends Node3D

const BuildBudget := preload("res://scripts/valley/VigilBuildBudget.gd")
const Sites := preload("res://scripts/valley/ValleyVigilSites.gd")
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Field := preload("res://scripts/valley/ValleyVigilField.gd")
const Works := preload("res://scripts/valley/look/VigilWorks.gd")
const Look := preload("res://scripts/valley/ValleyVigilLook.gd")
const Chronicle := preload("res://scripts/valley/ValleyVigilHUD.gd")
const Atlas := preload("res://scripts/campaign/AtlasUI.gd")
const Forge := preload("res://scenes/ui/OathForgeUI.tscn")
const Audio := preload("res://scripts/battle/BattleAudio.gd")
const DAY_BUDGET := 120.0
const CAMP_DAY_BUDGETS := [300.0, 315.0, 330.0, 345.0, 360.0, 375.0, 390.0, 420.0]
const Escort := preload("res://scripts/valley/ValleyEscort.gd")
const HAND_REACH := 86.
const HEARTH_REACH := 145.
const CAMPAIGN_SPAWN_PX := Vector2(338, 806)
const BUILT_IN_HEARTHS := {"fallen_king":0,"sandstone":1,"root_keep":2,"obsidian_wall":3}
const Checkpoint := preload("res://scripts/valley/VigilCheckpoint.gd")
const Salvage := preload("res://scripts/valley/ValleyWildSalvage.gd")
var legacy := preload("res://scripts/valley/VigilLegacy.gd").new()
var guide := preload("res://scripts/valley/VigilFieldGuide.gd").new()
var notice_left := 0.
var training: Control
var restoring := true
var rewarded := {}
var forge_refresh := {}
var discoveries := preload("res://scripts/valley/ValleyDiscoveries.gd").new()
var world: Node3D
var run: Node
var encounters: Array[Field] = []
var works: Array[Works] = []
var wild_supplies: Array[Dictionary] = []
var current: Field
var lighting := Look.new()
var chronicle := Chronicle.new()
var audio := Audio.new()
var forge: Control
var chapter := 0
var active := 0
var night_number := 1
var side_spent: Array[int] = []
var resumed_night := 1
var next_camp := false
var escort := Escort.new()
var resume_preparation := DAY_BUDGET
var settings: Control
var failed := false
var finished := false
var aim_locked := false
const WORK_SECONDS := 2.5
const DAWN_SECONDS := 3.2
var dawn_left := 0.
var work_site := -1
var work_elapsed := 0.
var working_at_night := false
var preparation := DAY_BUDGET
var notification := ""
var notification_time := 0.
var next_hud_tick := 0.
var gear: Dictionary = {}
var survey := false
var visited_camps: Array[int] = []
var wood_left := 3
var wood_carried := 0
var prologue_left := 0.0
var _day_swing_cd := 0.0
var _soft_mist_warned_biome := -1
var _dusk_warned := false
var _tracked_pickups: Array[Dictionary] = []
var _onboarding_had_marks := false

func day_budget_for(index: int) -> float:
	if index >= 0 and index < CAMP_DAY_BUDGETS.size():
		return CAMP_DAY_BUDGETS[index]
	var b: int = int(Sites.CAMPS[clampi(index, 0, Sites.CAMPS.size() - 1)].biome)
	return 300.0 + float(b) * 25.0

func setup(valley: Node3D, budget: BuildBudget = null) -> void:
	world = valley
	run = get_node("/root/RunState")
	survey = "--walk-only" in OS.get_cmdline_user_args()
	if not survey:
		legacy.setup()
		run.start_new()
		run.cycle = legacy.checkpoint.get("state",{}).get("cycle",1)
		run.bone = 7
		run.embers = 9
	add_child(lighting)
	add_child(audio)
	if not survey and DisplayServer.get_name() != "headless":
		audio.setup()
	if budget: await budget.checkpoint()
	lighting.setup(world)
	world.hud.add_child(chronicle)
	var skiff := world.get_node_or_null("RiverAndCrossings/MooringRowboat") as Node3D
	if skiff:
		skiff.hide()
	_repurpose_beacon()
	await _install_land(budget)
	select_site(0)
	if not survey:
		discoveries.setup(self)
		restoring = false
		if legacy.checkpoint.is_empty():
			world.walker.place_at(CAMPAIGN_SPAWN_PX)
			world.focus = world.walker.position
			world.update_camera(1.0)
			prologue_left = 9.5 if legacy.journal.has("oath") else 0.0
			Checkpoint.write(self,"day")
		else:
			Checkpoint.restore(self)
		if not budget:
			guide.setup(self)
	if survey:
		world.update_hints()

func _repurpose_beacon() -> void:
	var ruins: Node3D = world.scenery.get_node("Fortifications")
	for object: Node3D in ruins.get_children():
		if object.name in ["BeaconFireBasket","BeaconFuel","OldHillBeaconEmbers"]:
			object.hide()
		elif object is MeshInstance3D and object.mesh is QuadMesh and object.position.x < -95.:
			object.hide()

func _install_land(budget: BuildBudget = null) -> void:
	for site: Dictionary in Sites.CAMPS:
		var field := Field.new()
		field.configure(world,site)
		field.audio_sys = audio
		add_child(field)
		field.install_lanes()
		field.report.connect(announce)
		field.vigil_finished.connect(_finish_night.bind(field))
		if budget: await budget.checkpoint()
		var scenery := Works.new()
		scenery.name = site.id
		scenery.field = field
		world.scenery.get_node("PlacedScenery").add_child(scenery)
		await scenery.populate(budget)
		works.append(scenery)
		encounters.append(field)
		_apply_camp_state(encounters.size()-1)
		if budget: await budget.checkpoint()

	if not survey:
		var occupied := {}
		for loot: Array in Salvage.roll(legacy.stream("salvage/%d"%run.cycle)):
			if budget: await budget.checkpoint()
			var pickup := works[0].make_pickup(loot)
			pickup.node.hide()
			wild_supplies.append(pickup)
			occupied[loot[0]]=true
		for scenery in works:
			if budget: await budget.checkpoint()
			var site: Dictionary = scenery.field.manifest
			if site.id=="fallen_king": continue
			for watch in range(1,site.nights+1):
				var tagged := "camp-find/%d/%s/%d"%[run.cycle,site.id,watch]
				var loot := Salvage.camp_find(site.fire,occupied,legacy.stream(tagged))
				if loot.is_empty(): continue
				var pickup := scenery.make_pickup(loot)
				pickup.watch=watch
				pickup.node.hide()
				scenery.caches.append(pickup)

func _apply_camp_state(index: int) -> void:
	var opened := survey or index in visited_camps
	var usable := opened and index == active and not next_camp and not survey and not failed and not finished and dawn_left == 0.
	var field := encounters[index]
	works[index].set_activity(opened,usable and not field.ended)
	if index == active:
		for pickup in wild_supplies:
			var distance := _pickup_distance_sq(pickup)
			var tracked_here := _is_pickup_tracked(pickup)
			var visible_here: bool = usable and not field.night and not field.ended and pickup.available and (distance < 45. ** 2 or tracked_here)
			pickup.node.visible = visible_here
			pickup.mark.show_at(visible_here and (distance < 15. ** 2 or tracked_here),distance < (HAND_REACH/Field.UNITS) ** 2,distance < 6. ** 2 or tracked_here)
	var hearth: int = BUILT_IN_HEARTHS.get(field.manifest.id,-1)
	if hearth >= 0:
		world.scenery.get_node("CampHearths").set_fuel(hearth,field.fire_hp / 100. if opened else 0.)


func select_site(index: int, march := false) -> void:
	cancel_pointer_charge()
	world.walker.figure.pickup_left = 0.0
	var previous := active
	active = index
	current = encounters[index]
	next_camp = march
	current.ended = false
	current.player = current.field_point(world.walker.global_position)
	lighting.bind(current)
	world.trail_guide.set_destination(index)
	next_hud_tick = 0.
	_apply_camp_state(previous)
	if march:
		escort.start(world.walker,world.trail_guide,current.floor_at(Vector2.ZERO),active)
		_apply_camp_state(active)
		Checkpoint.write(self,"march")
		announce("自动行军 · 前往" + current.manifest.title)
	else:
		_arrive()

func _arrive() -> void:
	var was_marching := next_camp
	if was_marching:
		escort.stop(world.walker)
	next_camp = false
	var first_visit := active not in visited_camps
	if first_visit:
		visited_camps.append(active)
		current.lantern_on = true
		current.combat.player_hp = current.combat.player_hp_max
		current.fire_hp = 100.
		current.oil = 100.
	var day_limit := day_budget_for(active)
	preparation = resume_preparation if was_marching and not first_visit else day_limit
	_dusk_warned = false
	_soft_mist_warned_biome = -1
	_apply_camp_state(active)
	if not survey:
		world.minimap.set_open_camps(visited_camps)
	if not survey and (was_marching or current.optional):
		current.play_cue("burn" if first_visit else "wood")
	current.prepare_sign(night_number)
	Checkpoint.write(self,"day")
	announce(("抵达，营火已燃。 " if was_marching and first_visit else "") + current.manifest.story)

func cancel_pointer_charge() -> void:
	work_site = -1
	aim_locked = false
	if is_instance_valid(current):
		current.combat.cancel_charge()

func step(delta: float) -> void:
	if survey:
		return
	if current.night and legacy.pending>0 and not modal_open() and not world.in_overview and not failed and not finished:
		open_training()
	var reading: bool = world.in_overview or modal_open()
	world.walker.reading_atlas = reading or failed or finished
	if dawn_left > 0.:
		if not reading:
			dawn_left = maxf(0.,dawn_left-delta)
			if dawn_left == 0.:
				_reward_night(current)
	elif not reading and not failed and not finished:
		var pointer: Vector2 = world.get_viewport().get_mouse_position()
		var from: Vector3 = world.camera.project_ray_origin(pointer)
		var toward: Vector3 = world.camera.project_ray_normal(pointer)
		var foot: Vector3 = world.walker.global_position
		var depth := (foot.y+.60-from.y)/toward.y if absf(toward.y)>.001 else 0.
		var direction := from+toward*depth-foot
		var aimed := Vector2(direction.x,direction.z)
		if aimed.length()>.20:
			current.aim = aimed.normalized()
		if next_camp:
			current.player = current.field_point(foot)
			if escort.advance(world.walker,delta):
				_arrive()
		else:
			if not current.night and not current.ended:
				var prev_prep := preparation
				preparation = maxf(0.,preparation-delta)
				if not _dusk_warned and prev_prep > 30.0 and preparation <= 30.0:
					_dusk_warned = true
					current.play_cue("wave")
					announce("夜幕将至（余 30 秒）· 按 B 可随时疾驰归火备战")
				if preparation < .00001:
					begin_night(true)
				else:
					var cur_biome: int = clampi(world.nearest, 0, 3)
					if cur_biome > current.biome and _soft_mist_warned_biome != cur_biome:
						_soft_mist_warned_biome = cur_biome
						announce("前方寒雾未散 · 建议先守住「%s」再深入北境（按 B 可随时归火）" % str(current.manifest.title))
					_step_giant_lantern_pois(delta)
			var modifiers: Dictionary = OathDatabase.player_modifiers(run.oaths,current.player.length(),current.fire_hp)
			world.walker.speed_multiplier = (float(modifiers.move) * current.pace_factor(current.player)
				* (1.+.07*current.perks.step) * current.combat.player_move_factor())
			world.walker.allow_sprint = not current.night
			current.step_guard(delta)
	if not reading and not failed and not finished:
		_day_swing_cd = maxf(0.0, _day_swing_cd - delta)
		if world.living_world != null:
			world.living_world.step(delta, world.walker.global_position, current.lantern_on, Input.is_key_pressed(KEY_SHIFT), current.night, self)
			if world.living_world.consume_dirty():
				var lm: Array[Dictionary] = world.living_world.map_markers()
				world.minimap.set_living_pois(lm)
				world.trail_guide.set_living_pois(lm)
		run_elapsed += delta
		if prologue_left > 0.0:
			prologue_left = maxf(0.0, prologue_left - delta)
			var spawn_w := Layout.pixels_to_world(CAMPAIGN_SPAWN_PX)
			if Vector2(world.walker.global_position.x, world.walker.global_position.z).distance_to(spawn_w) > 16.0:
				prologue_left = minf(prologue_left, 1.2)
	_step_work(delta,reading)
	if not reading:
		notice_left = maxf(0.,notice_left-delta)
		notification_time = maxf(0.,notification_time-delta)
		callout_time = maxf(0.,callout_time-delta)
		if tracked_time > 0.:
			tracked_time = maxf(0.,tracked_time-delta)
			if tracked_time <= 0.:
				_clear_tracked_material()
	_update_local_callout()
	next_hud_tick -= delta
	if next_hud_tick <= 0.:
		next_hud_tick = .10
		_prune_tracked_materials()
		guide.update_route()
		guide.check_field()
		var near_site := current.closest(current.slot_points,2.5*Field.UNITS)
		world.occlusion_view.fixture_point = (works[active].sites[near_site].anchor.global_position+Vector3.UP*.65
			if near_site >= 0 and not next_camp else Vector3.INF)
		works[active].sync(not world.power_saver)
		_apply_camp_state(active)
		for i in range(Sites.MAIN_COUNT,works.size()):
			var can_accept := not next_camp and not current.optional and not current.night and not failed and not finished and i not in side_spent
			var distance := encounters[i].field_point(world.walker.global_position).length()
			works[i].side_mark.show_at(can_accept and distance < 13. * Field.UNITS,distance < HEARTH_REACH)
		audio.update_atmosphere(current.night,current.weather_left > 0. or current.night and current.biome == 3,
			current.elite and current.night,current.fire_hp / 100.,reading or failed or finished)
		_refresh_hud()

func present(delta: float) -> void:
	chronicle.visible = not survey and not world.in_overview and not modal_open()
	if not world.in_overview:
		lighting.step(delta)
	else:
		world.walker.figure.present_pose(delta)

func collect(index: int) -> bool:
	if index < 0 or index >= works[active].caches.size()+wild_supplies.size() or current.ended:
		return false
	var pickup := _supply_at(index)
	if absf(world.walker.global_position.y - pickup.node.global_position.y) > 1.8:
		return false
	if not pickup.available or pickup.get("watch",night_number)!=night_number or not works[active].usable or current.night or next_camp or _pickup_distance_sq(pickup)>(HAND_REACH/Field.UNITS) ** 2:
		return false
	var first_fence: bool = current.manifest.id == "fallen_king" and run.cycle == 1 and current.combat.towers[0].level == 0
	var fence_price: int = current.combat.tower_sys.cost("barricade",1,0).y if first_fence else 0
	var bone_before: int = run.bone
	world.walker.face_point(pickup.node.global_position)
	world.walker.figure.pickup_left = .44
	pickup.available = false
	pickup.node.hide()
	var bonus: bool = not pickup.loose and "残薪灰钵" in run.relics
	var embers: int = pickup.embers + (4 if bonus else 0)
	var bones: int = pickup.bone + (3 if bonus else 0)
	run.embers += embers
	run.bone += bones
	current.play_cue("fuel" if bones == 0 and embers > 0 else "wood")
	var receipt := PackedStringArray()
	if not pickup.loose:
		gear[current.manifest.id+"/"+pickup.name] = true
		receipt.append(pickup.name)
	if bones > 0:
		receipt.append("骨材 +%d" % bones)
	if embers > 0:
		receipt.append("余烬 +%d" % embers)
	if first_fence and bone_before < fence_price and run.bone >= fence_price:
		preparation = minf(day_budget_for(active) + 60.0, preparation + 25.)
		receipt.append("够修断剑骨围栏了 · 靠近金色骨桩长按 E 修围栏（备战 +25秒）")
	elif current.teaching_watch() and not pickup.loose and str(pickup.name) == "弩机零件":
		preparation = minf(day_budget_for(active) + 60.0, preparation + 30.)
		receipt.append("备战 +30秒")
	guide.update_route()
	announce("拾取  " + "  ·  ".join(receipt))
	callout_time = 0.0
	callout_text = ""
	if not tracked_kind.is_empty():
		_refresh_tracked_markers()
	else:
		_prune_tracked_materials()
	return true

func repair_installation(index: int) -> bool:
	if current.night or next_camp or current.player.distance_to(current.slot_points[index])>HAND_REACH:
		return false
	var spec: Array = current.manifest.sites[index]
	var slot = current.combat.towers[index]
	if slot.level > 0 and slot.health <= 0.:
		var price: Vector2i = current.combat.tower_sys.cost(spec[2],1,index)
		if not current.combat.tower_sys.spend(price):
			return false
		slot.install(spec[2],slot.level,slot.max_health)
		current.play_cue("wall")
		works[active].sync()
		announce("%s重新立起" % spec[3])
		return true
	if slot.level > 0:
		return current.combat.upgrade(index)
	if spec[6] != "" and not has_part(spec[6]):
		announce("缺少 " + spec[6] + " · 在营地附近的废弃物资里找")
		return false
	var made: bool = current.combat.build(index,spec[2])
	if made:
		if current.teaching_watch() and index == 0:
			preparation = minf(day_budget_for(active) + 60.0, preparation + 45.)
		if pending_shield_rivet and spec[2] == "barricade":
			slot.max_health *= 1.25
			slot.health = slot.max_health
			pending_shield_rivet = false
			announce("巨盾铆钉加固完成 · %s 耐久 +25%%" % str(spec[3]))
		works[active].sync()
		guide.repaired(index)
	return made

func has_part(part: String) -> bool:
	return gear.get(current.manifest.id+"/"+part,false)

func _near_fixture() -> int:
	return current.closest(current.slot_points,HAND_REACH)

func _pickup_distance_sq(pickup: Dictionary) -> float:
	var offset: Vector3 = world.walker.global_position-pickup.node.global_position
	return offset.x*offset.x+offset.z*offset.z

func _supply_at(index: int) -> Dictionary:
	var local := works[active].caches
	return local[index] if index < local.size() else wild_supplies[index-local.size()]

func _near_supply() -> int:
	var best := (HAND_REACH/Field.UNITS)**2
	var index := -1
	for i in works[active].caches.size()+wild_supplies.size():
		var supply := _supply_at(i)
		var range_sq := _pickup_distance_sq(supply)
		if supply.available and supply.get("watch",night_number)==night_number and range_sq<best and absf(world.walker.global_position.y - supply.node.global_position.y) <= 1.8:
			best = range_sq
			index = i
	return index

func _near_side() -> int:
	if current.optional or current.night or next_camp or failed or finished:
		return -1
	var feet: Vector3 = world.walker.global_position
	for i in range(Sites.MAIN_COUNT,encounters.size()):
		if not i in side_spent and encounters[i].field_point(feet).length()<HEARTH_REACH:
			return i
	return -1

func modal_open() -> bool:
	return is_instance_valid(guide.overlay) or is_instance_valid(training) or is_instance_valid(settings) or is_instance_valid(discoveries.overlay) or is_instance_valid(forge) or (current != null and current.perk_open)

func _open_settings() -> void:
	cancel_pointer_charge()
	var curtain := ColorRect.new()
	curtain.color = Color("#1a140f69")
	settings = curtain
	world.hud.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Atlas.panel(curtain,Rect2(0,0,640,608),Atlas.PANEL,Atlas.EDGE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	Atlas.label(panel,"守夜手册",Rect2(30,16,550,46),30,Atlas.GOLD,true,true)
	Atlas.volume_slider(panel,"总音量","master",run.master_volume,76.)
	Atlas.volume_slider(panel,"环境音效","ambience",run.ambience_volume,114.)
	var effects := Atlas.volume_slider(panel,"战斗音效","sfx",run.sfx_volume,152.)
	effects.drag_ended.connect(func(changed: bool):
		if changed: current.play_cue("wood"))
	var controls := "左键 / J  白昼破晶撬盾 · 夜间挥剑     E  拾取/修缮/捞钟     F  提灯(炙号/安抚白鹿)\nB  白天疾驰归火     G  调查遗迹     Q  添火"
	if not legacy.fresh_start:
		controls += "     H  营火存档"
	controls += "     Space / C  跳爬     M  地图"
	Atlas.label(panel,controls,Rect2(30,196,580,54),14)
	var rules := "每夜可耗 25 火势救人一次。"
	if not legacy.fresh_start:
		rules += "抵达与黎明自动存档，白天在营火旁按 H 可刻录手动存档。"
	Atlas.label(panel,rules,Rect2(30,256,580,42),14,Atlas.MUTED)
	var can_save := can_manual_save()
	var save_btn := Atlas.button(panel,"刻录营火存档",Rect2(30,310,282,40),func():
		if save_at_campfire():
			_close_settings(),false,15)
	save_btn.disabled = not can_save
	if not legacy.fresh_start:
		save_btn.tooltip_text = "在当前营火刻录手动存档" if can_save else "白天站回营火旁即可刻录手动存档"
	var load_btn := Atlas.button(panel,"读取手动存档",Rect2(328,310,282,40),func():
		if load_manual_save():
			_close_settings(),false,15)
	load_btn.disabled = not legacy.has_manual_save()
	if legacy.has_manual_save():
		load_btn.tooltip_text = "%s · %s" % [str(legacy.manual_save.get("camp_title","营火")), str(legacy.manual_save.get("saved_at",""))]
	var bag_total: int = int(run.oaths.size()) + int(run.relics.size()) + _active_buff_lines().size()
	Atlas.button(panel,"随身行囊 · 誓言 / 遗物 / 增益（%d）" % bag_total,Rect2(30,360,580,42),_open_loadout,true,15)
	Atlas.button(panel,"巡夜志（远征历史）",Rect2(30,412,282,40),_open_history,false,15)
	Atlas.button(panel,"怪物志（来历与弱点）",Rect2(328,412,282,40),_open_bestiary,false,15)
	var save_hint := "暂无手动营火存档（抵达与黎明仍会自动存档）"
	if legacy.fresh_start:
		save_hint = "本次试玩已关闭存档，下次将从开局开始。"
	elif legacy.has_manual_save():
		save_hint = "最近手动存档：%s  ·  %s" % [str(legacy.manual_save.get("camp_title","")), str(legacy.manual_save.get("saved_at",""))]
	Atlas.label(panel,save_hint,Rect2(30,464,580,26),13,Atlas.GOLD)
	Atlas.button(panel,"重温誓言",Rect2(30,492,282,32),_replay_story,false,15)
	Atlas.button(panel,"异闻图鉴 · 已遇之敌",Rect2(328,492,282,32),_open_book,false,15)
	var restart_btn := Atlas.button(panel,"退出本局重新开始",Rect2(30,534,282,46),restart_run,false,16)
	restart_btn.tooltip_text = "放弃本局进度并从锈剑营火重新开始（永久本领保留）"
	Atlas.button(panel,"继续行程",Rect2(328,534,282,46),_close_settings,true,16).grab_focus()
	current.play_cue("fuel")

func _active_buff_lines() -> Array[String]:
	var out: Array[String] = []
	if pending_shield_rivet:
		out.append("◆ 巨盾青铜铆钉：下一座新建骨围栏耐久上限提高 25%。")
	if pending_horn_dread or (current != null and current.horn_dread_left > 0.0):
		out.append("◆ 巨裔战号余威：下一夜（或本夜初段）来敌移速降低 25%。")
	if pending_wine_flame or (current != null and current.wine_flame_left > 0.0):
		out.append("◆ 「HOME」烈酒淬锋：下一夜前 35 秒挥剑附带火焰灼烧且伤害 +25%。")
	if pending_cauldron_regen or (current != null and current.cauldron_regen_active):
		out.append("◆ 行军铁釜热汤回春：下一夜（或本夜全程）每秒恢复 1.5 点生命。")
	if run_millstone_stacks > 0:
		out.append("◆ 巨裔石磨砺刃（%d 层）：本轮远征挥剑伤害永久 +%d%%。" % [run_millstone_stacks, run_millstone_stacks * 12])
	if wood_carried > 0:
		out.append("◆ 随身防水柏木柴 ×%d：在营火旁按 Q 可免费恢复 38 火势与 33 灯油。" % wood_carried)
	if run.ally:
		out.append("◆ 石堡助战民兵：下一夜将出营协助巡守迎敌。")
	if discoveries.pending_wood:
		out.append("◆ 补给船防潮干柴：下一次入夜时自动恢复 40 点火势。")
	for kind_key in run.blueprints.keys():
		var lv := int(run.blueprints[kind_key])
		if lv > 1 and run.TOWERS.has(kind_key):
			out.append("◆ %s蓝图（%d 阶）：建造即享高阶城防图纸。" % [str(run.TOWERS[kind_key]), lv])
	return out

func _open_loadout() -> void:
	if is_instance_valid(settings):
		settings.hide()
		settings.queue_free()
	var curtain := ColorRect.new()
	curtain.color = Color("#08120fc9")
	settings = curtain
	world.hud.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Atlas.panel(curtain,Rect2(0,0,680,548),Atlas.PANEL,Atlas.EDGE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	Atlas.label(panel,"随身行囊 · 誓言、遗物与增益",Rect2(30,16,620,44),28,Atlas.GOLD,true,true)
	Atlas.label(panel,"第 %d 轮巡守  ·  驻地：%s  ·  已铸誓言 %d  ·  随身遗物 %d  ·  永久本领 %d 项" % [
		int(run.cycle), str(current.manifest.title), run.oaths.size(), run.relics.size(), int(legacy.learned)
	],Rect2(30,64,620,24),14,Atlas.MUTED)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(30,98)
	scroll.size = Vector2(620,370)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",10)
	scroll.add_child(list)
	var sec1 := Atlas.label(list,"【一、巨裔器物与战前增益】",Rect2(0,0,592,0),16,Atlas.GOLD,true)
	sec1.custom_minimum_size = Vector2(592, 0)
	var buffs := _active_buff_lines()
	if buffs.is_empty():
		var none_b := Atlas.label(list,"暂无生效中的临时增益（沿路探索巨裔遗物或调查遗迹即可获取）。",Rect2(0,0,592,0),14,Atlas.MUTED)
		none_b.custom_minimum_size = Vector2(592, 0)
	else:
		for line in buffs:
			var bl := Atlas.label(list,line,Rect2(0,0,592,0),14,Color("#dff0c8"))
			bl.custom_minimum_size = Vector2(592, 0)
	var sec2 := Atlas.label(list,"【二、已铸誓言铭文（改字铸誓）】",Rect2(0,0,592,0),16,Atlas.GOLD,true)
	sec2.custom_minimum_size = Vector2(592, 0)
	if run.oaths.is_empty():
		var none_o := Atlas.label(list,"尚未铸立誓言（守住营地破晓结算或调查誓石即可改字铸誓）。",Rect2(0,0,592,0),14,Atlas.MUTED)
		none_o.custom_minimum_size = Vector2(592, 0)
	else:
		for oath_id in run.oaths:
			var od: Dictionary = OathDatabase.get_oath(oath_id)
			var head := "%s → %s  ·  %s" % [str(od.get("base", oath_id)), str(oath_id), str(od.get("title", "守夜誓约"))]
			var oh := Atlas.label(list,head,Rect2(0,0,592,0),15,Color("#a8dfd0"),true)
			oh.custom_minimum_size = Vector2(592, 0)
			var ob := Atlas.label(list,str(od.get("effect","")),Rect2(0,0,592,0),14,Atlas.CREAM)
			ob.custom_minimum_size = Vector2(592, 0)
	var sec3 := Atlas.label(list,"【三、随身守夜遗物】",Rect2(0,0,592,0),16,Atlas.GOLD,true)
	sec3.custom_minimum_size = Vector2(592, 0)
	if run.relics.is_empty():
		var none_r := Atlas.label(list,"尚未持有守夜遗物（完成精英营地、支线营地或拜访水门守灯人可获赠）。",Rect2(0,0,592,0),14,Atlas.MUTED)
		none_r.custom_minimum_size = Vector2(592, 0)
	else:
		for relic_id in run.relics:
			var r_def = run.get_relic_data(relic_id)
			var r_desc: String = r_def.description if r_def != null else str(run.RELICS.get(relic_id, ""))
			var is_curse: bool = relic_id in run.DOUBLE_EDGED_RELICS
			var rh := Atlas.label(list,("❖ 双刃遗物 · " if is_curse else "◆ 守夜遗物 · ") + str(relic_id),Rect2(0,0,592,0),15,Color("#f09a78") if is_curse else Color("#edc27d"),true)
			rh.custom_minimum_size = Vector2(592, 0)
			var rb := Atlas.label(list,r_desc,Rect2(0,0,592,0),14,Atlas.CREAM)
			rb.custom_minimum_size = Vector2(592, 0)
	Atlas.button(panel,"返回守夜手册",Rect2(162,482,356,44),func():
		_close_settings()
		_open_settings(),true).grab_focus()

const BESTIARY_ROWS := [
	["夜行爬尸 · 流亡残兵", "三百年前随北方巨王南下却冻饿而死的流亡兵卒残骸，死后仍本能扑向温暖营火。\n【破法】先修西路骨围栏聚怪，再以长剑横扫或巡火环清理。"],
	["影潜者 · 溺亡斥候", "沉入护城河与运河浓雾的斥候残影，在暗处免疫弩矢与剑锋。\n【破法】点亮桥口火盆或举提灯照出真身，配「破暗印记」瞬杀。"],
	["噬火蛾 · 焦油黑蛾", "吸食巨王腐烂焦油与炭窑黑烟异化的夜蛾，越过围栏直扑火盆与提灯。\n【破法】绕到侧翼举灯引偏其扑击路线，俯冲前挥剑斩落。"],
	["掘骨巨尸 · 亲卫重盾", "巨王亲卫残甲重盾兵，正面护甲极厚、拆路障极快。\n【破法】当年守军用铁链绊倒后重创其背——绕背出剑可穿甲并增伤 35%。"],
	["灰烬咒术师 · 冻原萨满", "北方巨族随军萨满残魂，停步施法以寒咒冻结堡垒弩床使其停射。\n【破法】见其停步施法立即冲刺切入打断，莫让弩床哑火。"],
	["第一境首领 · 断剑骸将", "巨骨猎场第 2 夜登场。最先被河谷重链绊倒的巨王先锋重甲副将。\n【破法】拉响改装后的颌骨鸣索（R）震晕，或绕背穿甲集火。"],
	["第二境首领 · 鸣钟沙主", "风口驿营第 2 夜登场。摇响青铜战钟催动流亡残兵冲锋的号令官残魂。\n【破法】切入近战打断其举钟动作，斩杀额外夺回 16 余烬、10 骨材。"],
	["第三境首领 · 渡潮影魁", "水门营火第 2 夜登场。凿穿护城河水门时被守军开闸溺毙的潜袭统领怨灵。\n【破法】点亮水门火盆或提灯破隐，配合庭院泄水口冲退。"],
	["终局首领 · 永夜先驱", "北墙烽台第 2 夜降临。巨王未能归乡的寒潮执念化身，周期熄灯召怪。\n【破法】护住营火至黎明或斩杀夺「北墙誓物」，送亡者安息、迎河谷破晓。"]
]

func _open_bestiary() -> void:
	if is_instance_valid(settings):
		settings.hide()
		settings.queue_free()
	var curtain := ColorRect.new()
	curtain.color = Color("#08120fc9")
	settings = curtain
	world.hud.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Atlas.panel(curtain,Rect2(0,0,680,540),Atlas.PANEL,Atlas.EDGE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	Atlas.label(panel,"怪物志 · 永夜残怨录",Rect2(30,16,620,44),28,Atlas.GOLD,true,true)
	Atlas.label(panel,"三百年前原初陨王陨落南谷，追随其南迁的十五米巨裔部族化作未能归乡的寒潮残怨。",Rect2(30,64,620,24),13,Atlas.MUTED)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(30,98)
	scroll.size = Vector2(620,362)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",12)
	scroll.add_child(list)
	for i in BESTIARY_ROWS.size():
		var row: Array = BESTIARY_ROWS[i]
		var is_boss := i >= 5
		var title_lbl := Atlas.label(list,str(row[0]),Rect2(0,0,592,0),16,Atlas.GOLD if is_boss else Color("#a8dfd0"),true)
		title_lbl.custom_minimum_size = Vector2(592, 0)
		var body_lbl := Atlas.label(list,str(row[1]),Rect2(0,0,592,0),14,Atlas.CREAM)
		body_lbl.custom_minimum_size = Vector2(592, 0)
	Atlas.button(panel,"返回守夜手册",Rect2(162,476,356,44),func():
		_close_settings()
		_open_settings(),true).grab_focus()

func _open_history() -> void:
	if is_instance_valid(settings):
		settings.hide()
		settings.queue_free()
	var curtain := ColorRect.new()
	curtain.color = Color("#08120fc9")
	settings = curtain
	world.hud.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Atlas.panel(curtain,Rect2(0,0,660,516),Atlas.PANEL,Atlas.EDGE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	Atlas.label(panel,"巡夜志 · 游玩历史记录",Rect2(30,18,600,46),28,Atlas.GOLD,true,true)
	Atlas.label(panel,"共记录 %d 次远征  ·  当前已习得永久本领 %d 项" % [legacy.history.size(), legacy.learned],Rect2(30,68,600,24),14,Atlas.MUTED)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(30,104)
	scroll.size = Vector2(600,326)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",10)
	scroll.add_child(list)
	if legacy.history.is_empty():
		var empty := Atlas.label(list,"尚未留下远征记录。完成一轮通关或阵亡重开后将自动记入巡夜志。",Rect2(0,0,580,44),16,Atlas.MUTED)
		empty.custom_minimum_size = Vector2(580,44)
	else:
		for item in legacy.history:
			var mins := int(item.get("duration_sec",0)) / 60
			var secs := int(item.get("duration_sec",0)) % 60
			var line := "%s  ｜  第%d轮  ·  抵达 %s  ·  击杀 %d  ·  誓言 %d  ·  遗物 %d  ·  %d分%02d秒\n%s" % [
				str(item.get("result","远征")), int(item.get("cycle",1)), str(item.get("camp","锈剑营火")),
				int(item.get("kills",0)), int(item.get("oaths",0)), int(item.get("relics",0)), mins, secs,
				str(item.get("time",""))]
			var entry := Atlas.label(list,line,Rect2(0,0,576,0),15,Atlas.GOLD if str(item.get("result",""))=="凯旋" else Atlas.CREAM)
			entry.custom_minimum_size = Vector2(576, 0)
	Atlas.button(panel,"返回守夜手册",Rect2(152,448,356,44),func():
		_close_settings()
		_open_settings(),true).grab_focus()

func _replay_story() -> void:
	_close_settings()
	guide.open_story(true)

func _open_book() -> void:
	_close_settings()
	guide.open_book()

func _close_settings() -> void:
	settings.hide()
	settings.queue_free()
	settings = null
	current.play_cue("wood")

func handle(event: InputEvent) -> bool:
	if event is InputEventKey and event.physical_keycode == KEY_E and not event.pressed:
		work_site = -1
		next_hud_tick = 0.
		return false
	if is_instance_valid(guide.overlay):
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			guide.escape()
		return true
	if is_instance_valid(settings):
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_close_settings()
		return true
	if modal_open():
		if discoveries.overlay is ColorRect and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			discoveries.close()
		return true
	if world.in_overview:
		return false
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		_open_settings()
		return true
	if dawn_left > 0. or (current.night and current.combat.player_sys.recovery_left > 0.):
		return true
	if next_camp or failed or finished:
		if next_camp or not (event is InputEventKey and event.physical_keycode == KEY_ENTER):
			return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not current.night:
			if event.pressed:
				_daytime_sword_swing()
				return true
			return false
		if event.pressed:
			aim_locked = true
			current.combat.start_charge()
		elif aim_locked:
			aim_locked = false
			current.combat.release_attack()
		return true
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	match event.physical_keycode:
		KEY_V:
			if current.skill("lamp")==3:
				current.four_way = not current.four_way
				current.play_cue("fuel")
				announce("提灯四照" if current.four_way else "提灯聚光")
			return true
		KEY_G:
			discoveries.open(discoveries.nearest())
			return true
		KEY_H:
			save_at_campfire()
			return true
		KEY_ENTER:
			if finished:
				continue_cycle()
			elif failed:
				retry()
			else:
				begin_night()
			return true
		KEY_E:
			interact()
			return true
		KEY_B:
			if not current.night and not next_camp and not failed and not finished:
				world.walker.place_at(current.manifest.fire)
				current.player = current.field_point(world.walker.global_position)
				world.focus = world.walker.position
				current.play_cue("fuel")
				announce("疾驰归火 · 已回到%s" % str(current.manifest.title))
			return true
		KEY_F:
			if current.oil>0.:
				current.lantern_on = not current.lantern_on
				current.play_cue("burn" if current.lantern_on else "fuel")
				if not current.night:
					announce("提灯已点亮（可炙热战号/石灶、吸引灯蛾）" if current.lantern_on else "提灯已熄灭（慢步靠近可安抚白鹿）")
			return true
		KEY_Q:
			if not failed and current.player.length()<HEARTH_REACH and (current.run.embers >= 9 or wood_carried>0):
				if current.fire_hp<100. or current.oil<100.:
					if wood_carried>0:
						wood_carried -= 1
						current.heal_fire(38.)
					else:
						run.embers -= 9
						current.heal_fire(28.)
						current.combat.ember_spent("fuel")
					current.oil = minf(100.,current.oil+33.)
					current.play_cue("fuel")
					announce("添火 · 补充提灯油")
			return true
		KEY_R:
			if current.operate_industry() or current.ring_jaw():
				return true
			if current.biome==2 and current.manifest.has("lever"):
				var lever := current.to_field(current.manifest.lever)
				if current.player.distance_to(lever)<HEARTH_REACH and has_part("吊桥铁链"):
					if current.toggle_crossing():
						current.play_cue("wall")
						announce("东桥升起 · 怪潮绕走外环" if current.detour_open else "东桥重新放下")
			return true
		KEY_SPACE:
			if current.night:
				current.combat.slash()
				_try_detonate_jar_by_slash()
			else:
				world.walker.request_jump()
			return true
		KEY_J:
			if current.night:
				current.combat.slash()
				_try_detonate_jar_by_slash()
			else:
				_daytime_sword_swing()
			return true
		KEY_C:
			world.walker.request_jump()
			return true
		KEY_SHIFT:
			if current.night and not next_camp and not failed and not finished:
				if not world.walker.travel.is_zero_approx():
					current.aim = world.walker.travel.normalized()
				elif current.aim.is_zero_approx():
					current.aim = Vector2(sin(world.walker.heading), cos(world.walker.heading))
				current.combat.dash()
				return true
	return false

func interact() -> void:
	if failed or finished:
		return
	var side := _near_side()
	if side>=0:
		side_spent.append(side)
		resumed_night = night_number
		resume_preparation = preparation
		night_number = 1
		next_camp = false
		select_site(side)
		return
	if next_camp:
		if world.living_world != null and world.living_world.try_interact_e(world.walker.global_position, self):
			return
		if _try_collect_giant_stash():
			return
		return
	if world.living_world != null and world.living_world.try_interact_e(world.walker.global_position, self):
		return
	if _try_collect_giant_stash():
		return
	if current.night and _try_detonate_giant_jar():
		return
	var supply := _near_supply()
	if not current.night and supply >= 0:
		collect(supply)
		return
	var installation := _near_fixture()
	if installation>=0:
		if current.night:
			var spec: Array = current.manifest.sites[installation]
			if spec[0]=="snow_kiln" and current.combat.towers[installation].level>0 and wood_left>0:
				wood_left -= 1
				wood_carried += 1
				current.play_cue("wood")
				announce("从柴仓取出一捆柴 · 回烽火按 Q 添柴")
			elif current.combat.tower_sys.service_action(installation) == &"repair":
				_start_work(installation)
			else:
				current.combat.service_slot(installation)
		else:
			_start_work(installation)

func _work_cost(index: int) -> Vector2i:
	var slot = current.combat.towers[index]
	if current.night:
		return current.combat.tower_sys.repair_price(index)
	var level := 1 if slot.health <= 0. else mini(3,slot.level+1)
	return current.combat.tower_sys.cost(current.support_kind[index],level,index)

func _start_work(index: int) -> void:
	var slot = current.combat.towers[index]
	var site: Array = current.manifest.sites[index]
	if work_site >= 0 or (not current.night and slot.level == 3 and slot.health > 0.):
		return
	if slot.level == 0 and site[6] != "" and not has_part(site[6]):
		current.play_cue("refused")
		var part_name := str(site[6])
		_show_missing_callout(index, "缺少 %s · 地图标金色「件」菱形" % part_name)
		_track_missing_material("part", part_name, Vector2i.ZERO)
		return
	var price := _work_cost(index)
	if not current.combat.tower_sys.affordable(price):
		current.play_cue("refused")
		var need_parts := PackedStringArray()
		if price.x > run.embers:
			need_parts.append("余烬 ×%d" % (price.x - run.embers))
		if price.y > run.bone:
			need_parts.append("骨材 ×%d" % (price.y - run.bone))
		var kind := "both" if (price.x > run.embers and price.y > run.bone) else ("embers" if price.x > run.embers else "bone")
		var icon_hint := "橙「焰」/白「骨」" if kind == "both" else ("橙色「焰」菱形" if kind == "embers" else "白色「骨」菱形")
		_show_missing_callout(index, "缺 %s · 地图已标%s" % [" / ".join(need_parts), icon_hint])
		_track_missing_material(kind, "", price)
		return
	world.walker.face_point(works[active].sites[index].anchor.global_position)
	work_site = index
	callout_time = 0.0
	callout_text = ""
	working_at_night = current.night
	work_elapsed = 0.
	next_hud_tick = 0.
	current.play_cue("hammer")

func _step_work(delta: float,reading: bool) -> void:
	if work_site < 0:
		return
	if reading or next_camp or failed or finished or working_at_night != current.night or _near_fixture() != work_site:
		work_site = -1
		return
	var last_beat := floori(work_elapsed/.54)
	work_elapsed += delta
	if work_elapsed >= WORK_SECONDS:
		var index := work_site
		work_site = -1
		if current.night:
			current.combat.tower_sys.repair(index)
		else:
			repair_installation(index)
	elif floori(work_elapsed/.54) > last_beat:
		current.play_cue("hammer")

func begin_night(automatic := false) -> bool:
	if modal_open() or current.night or next_camp or failed or finished or current.ended:
		return false
	if not automatic and current.player.length()>HEARTH_REACH:
		return false
	Checkpoint.write(self,"dusk")
	prologue_left = 0.0
	var pulled_back := false
	if automatic and current.player.length() > 35.0 * Field.UNITS:
		world.walker.place_at(current.manifest.fire)
		current.player = current.field_point(world.walker.global_position)
		world.focus = world.walker.position
		pulled_back = true
	world.set_atlas_open(false)
	if discoveries.pending_wood:
		current.heal_fire(40.)
		discoveries.pending_wood = false
	if "巡夜油芯" in run.relics:
		current.oil = minf(100.,current.oil+16.)
	current.combat.set_watch_ally(run.ally)
	current.combat.apply_watch_relics()
	if "长夜断笛" in run.relics:
		legacy.award(night_key()+"/flute",6)
	current.millstone_stacks = run_millstone_stacks
	if pending_horn_dread:
		current.horn_dread_left = 20.0
		pending_horn_dread = false
	if pending_wine_flame:
		current.wine_flame_left = 35.0
		pending_wine_flame = false
	if pending_cauldron_regen:
		current.cauldron_regen_active = true
		pending_cauldron_regen = false
	current.begin_guard(night_number)
	_apply_camp_state(active)
	if pulled_back:
		announce("夜幕降临 · 闻警驰援，已疾驰赶回%s迎敌！" % str(current.manifest.title))
	guide.night_started()
	return true

func _finish_night(success: bool,field: Field) -> void:
	if field!=current:
		return
	if not success:
		failed = true
		_record_history("失守")
		legacy.checkpoint.clear()
		legacy.new_seed()
		legacy.save()
		announce("营火暂熄 · 后继守夜人已拾起提灯与本领，按 Enter 再度启程")
		return
	cancel_pointer_charge()
	dawn_left = DAWN_SECONDS
	announce("天边泛白，守住了")

func _reward_night(field: Field) -> void:
	var receipt := night_key()
	if rewarded.has(receipt): return
	rewarded[receipt] = true
	if field.herald_slain and field.manifest.id=="obsidian_wall" and "北墙誓物" not in run.relics:
		run.relics.append("北墙誓物")
		announce("斩杀永夜先驱 · 获得北墙誓物，后续守夜耗油降低 15%")
	if field.elite and night_number == field.manifest.nights and field.manifest.id != "snow_stele":
		run.grant_next_relic()
	run.ally = false
	run.speed_bonus = 0.
	field.combat.set_watch_ally(false)
	var biome_embers: int = field.biome * 5
	var biome_bones: int = field.biome * 4
	run.embers += (28 if field.elite else 16) + biome_embers + (10 if "极北余辉" in run.relics else 0) + (18 if "空壳骨匣" in run.relics else 0)
	run.bone += (13 if field.elite else 9) + biome_bones + (10 if "骨匠契印" in run.relics else 0) + (12 if "空壳骨匣" in run.relics else 0)
	if "守火铜环" in run.relics:
		field.heal_fire(12.)
	if field.optional:
		if field.manifest.id=="wreck":
			run.blueprints["barricade"] = maxi(2,run.blueprints.get("barricade",1))
		elif field.manifest.id=="snow_stele":
			Checkpoint.write(self,"forge")
			_open_forge.call_deferred("")
			return
		elif not "巡夜油芯" in run.relics:
			run.relics.append("巡夜油芯")
		night_number = resumed_night
		select_site(chapter,true)
		return
	if night_number<field.manifest.nights:
		night_number += 1
		field.ended = false
		field.heal_fire(58.)
		field.oil = minf(100.,field.oil+50.)
		preparation = day_budget_for(active)
		_dusk_warned = false
		field.prepare_sign(night_number)
		Checkpoint.write(self,"day")
		announce("黎明 · 工事保留，下一夜会有敌人从侧路来")
		return
	Checkpoint.write(self,"forge")
	_open_forge.call_deferred(forced_oath())

func _open_forge(forced: String) -> void:
	forge = Forge.instantiate()
	world.hud.add_child(forge)
	forge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	forge.chosen.connect(_receive_oath,CONNECT_ONE_SHOT)
	forge.configure(run,forced,legacy.credits>0,self,night_key())

func _receive_oath(id: String) -> void:
	if id!="":
		run.add_oath(id)
	forge.queue_free()
	forge = null
	if current.optional:
		night_number = resumed_night
		select_site(chapter,true)
		return
	if chapter==Sites.MAIN_COUNT-1:
		finished = true
		_record_history("凯旋")
		Checkpoint.write(self,"finished")
		announce("北墙主烽火重燃，已向西路亮灯回应 · 按 Enter 开启下一轮永夜巡守")
		return
	chapter += 1
	night_number = 1
	select_site(chapter,true)

func night_key() -> String:
	return "%d/%s/%d"%[run.cycle,current.manifest.id,night_number]

func forced_oath() -> String:
	return "SWORE" if current.manifest.id=="fallen_king" and run.cycle==1 else ""

func open_training() -> void:
	if is_instance_valid(training) or not current.night or legacy.pending <= 0: return
	cancel_pointer_charge()
	training = preload("res://scripts/valley/VigilTraining.gd").new()
	world.hud.add_child(training)
	training.open(self)

func retry() -> void:
	if not failed: return
	run.start_new()
	run.bone = 7
	run.embers = 9
	reset_land()

func restart_run() -> void:
	if is_instance_valid(settings):
		_close_settings()
	if is_instance_valid(training):
		training.queue_free()
		training = null
	if is_instance_valid(forge):
		forge.queue_free()
		forge = null
	if is_instance_valid(discoveries.overlay):
		discoveries.close()
	dawn_left = 0.0
	work_site = -1
	_clear_tracked_material()
	if next_camp:
		escort.stop(world.walker)
	if not failed and not finished:
		_record_history("重开")
	run.start_new()
	run.bone = 7
	run.embers = 9
	reset_land()
	announce("已重新开始本局 · 从锈剑营火出发（永久本领保留）")

func continue_cycle() -> void:
	dawn_left = 0.
	if next_camp:
		escort.stop(world.walker)
	run.start_next_cycle()
	reset_land()

func reset_land() -> void:
	rewarded.clear()
	pending_shield_rivet = false
	pending_horn_dread = false
	pending_wine_flame = false
	pending_cauldron_regen = false
	run_millstone_stacks = 0
	prologue_left = 9.5 if run.cycle == 1 else 0.0
	if world.giant_relics:
		world.giant_relics.reset_all_pois()
		var markers: Array[Dictionary] = world.giant_relics.poi_markers()
		if is_instance_valid(world.minimap):
			world.minimap.set_giant_pois(markers)
		if is_instance_valid(world.trail_guide):
			world.trail_guide.set_giant_pois(markers)
	if world.living_world:
		world.living_world.reset_all()
		var l_markers: Array[Dictionary] = world.living_world.map_markers()
		if is_instance_valid(world.minimap):
			world.minimap.set_living_pois(l_markers)
		if is_instance_valid(world.trail_guide):
			world.trail_guide.set_living_pois(l_markers)
	_tracked_pickups.clear()
	_soft_mist_warned_biome = -1
	_dusk_warned = false
	_onboarding_had_marks = false
	forge_refresh.clear()
	for item in encounters:
		item.queue_free()
	for item in works:
		item.hide()
		item.queue_free()
	current = null
	encounters.clear()
	works.clear()
	wild_supplies.clear()
	chapter = 0
	night_number = 1
	active = 0
	failed = false
	finished = false
	next_camp = false
	run_elapsed = 0.0
	side_spent.clear()
	discoveries.spent.clear()
	discoveries.pending_wood = false
	wood_left = 3
	wood_carried = 0
	gear.clear()
	visited_camps.clear()
	world.walker.place_at(CAMPAIGN_SPAWN_PX)
	world.focus = world.walker.position
	world.update_camera(1.0)
	_install_land()
	select_site(0)

func notice(title: String,body: String,cue: String) -> void:
	chronicle.set_notice(title,body)
	notice_left = 6.
	if not cue.is_empty(): current.play_cue(cue)

func announce(message: String) -> void:
	if message.begins_with("苔沼迷雾") or message.begins_with("沙暴抵达") or message.begins_with("裂隙脉冲"):
		var parts := message.split(" · ",true,1)
		notice(parts[0],parts[1] if parts.size()>1 else "", "weather")
	notification = message
	notification_time = 3.

func _refresh_hud() -> void:
	chronicle.bulletin.visible = notice_left > 0.
	var action := PackedStringArray()
	var detail := ""
	var seconds := ceili(preparation)
	var phase := "距入夜 %d:%02d" % [floori(seconds / 60.),seconds % 60]
	var side := _near_side()
	var discovery := discoveries.nearest()
	if failed:
		phase = "失守"
		action.append("Enter  后继者接灯重发 · 永久本领保留")
	elif dawn_left > 0.:
		phase = "破晓"
	elif finished:
		phase = "黎明"
		action.append("Enter  开启下一轮永夜巡守")
	elif next_camp:
		phase = "白天 · 行军"
		if world.giant_relics != null:
			var poi_idx2: int = world.giant_relics.nearest_poi(world.walker.global_position)
			if poi_idx2 >= 0:
				var gp2: Dictionary = world.giant_relics.pois[poi_idx2]
				action.append(str(gp2.action))
				detail = str(gp2.lore)
			else:
				var climb2: Dictionary = world.giant_relics.near_climb_hint(world.walker.global_position)
				if not climb2.is_empty():
					action.append("Space / C  跳跃攀爬巨盾与焦油瓮（登顶按 E 开遗匣）")
					detail = "按空格或 C 跳上巨盾与逐级升高的油瓮，开启最高瓮顶的发光遗匣"
	else:
		if current.night:
			var left := ceili(maxf(0.,current.watch_length-current.night_age))
			phase = "距天亮 %d:%02d" % [floori(left/60.),left%60]
		var fixture := _near_fixture()
		var supply := -1 if current.night else _near_supply()
		if work_site >= 0:
			action.append("修缮中 · "+str(current.support_name[work_site]))
			detail = "松开 E 取消"
		elif side >= 0:
			action.append("E  接受精英守夜 · "+str(encounters[side].manifest.title))
		elif supply >= 0:
			action.append("E  拾取 "+str(_supply_at(supply).name))
			if active == 0 and supply == 1 and run.cycle == 1 and current.combat.towers[0].level == 0:
				detail = "用这根骨材修好旁边的围栏，拦住西路来敌"
		elif fixture >= 0:
			var row: Array = current.manifest.sites[fixture]
			var slot = current.combat.towers[fixture]
			if current.night:
				var hint: String = current.combat.slot_hint(fixture,true)
				if row[0]=="snow_kiln" and slot.level>0 and wood_left>0:
					action.append("E  从柴仓取柴 · 还剩 %d 捆" % wood_left)
				elif hint.begins_with("E"):
					action.append(("长按 "+hint) if current.combat.tower_sys.service_action(fixture) == &"repair" else hint)
			elif slot.level < 3 or slot.health <= 0.:
				var verb := "加固" if slot.level > 0 and slot.health > 0. else "修复"
				action.append("长按 E  " + verb + str(row[3]))
				detail = current.combat.tower_sys.price_text(_work_cost(fixture))
				if current.manifest.has("uses"):
					detail = str(current.manifest.uses[row[0]]) + "  ·  " + detail
				if slot.level == 0 and row[6] != "" and not has_part(row[6]):
					detail += "  ·  缺少"+str(row[6])
		if work_site < 0:
			if current.player.length() < HEARTH_REACH:
				if not current.night:
					action.append("Enter  提前入夜")
					if not legacy.fresh_start:
						action.append("H  营火存档")
					if not current.teaching_watch(): detail = current.sign_text()
				if (current.fire_hp < 100. or current.oil < 100.) and (wood_carried > 0 or run.embers >= 9):
					action.append("Q  添柴补油" if wood_carried > 0 else "Q  添火补油（9 余烬）")
			if current.near_machine():
				action.append(current.machine_hint())
			if current.can_ring_jaw():
				action.append("R  拉响颌骨" if current.echo_cooldown <= 0. else "骨鸣回息  %d 秒" % ceili(current.echo_cooldown))
			if current.manifest.has("lever") and has_part("吊桥铁链") and current.hazards.bridge_cooldown <= 0. and current.player.distance_to(current.to_field(current.manifest.lever)) < HEARTH_REACH:
				action.append("R  吊桥绞盘")
			if discovery >= 0:
				action.append("G  调查" + str(discoveries.PLACES[discovery][0]))
			if world.giant_relics != null:
				var poi_idx: int = world.giant_relics.nearest_poi(world.walker.global_position)
				if poi_idx >= 0:
					var gp: Dictionary = world.giant_relics.pois[poi_idx]
					var verb := str(gp.get("verb", "search"))
					if verb == "slash" and int(gp.get("hits", 0)) > 0:
						action.append("左键挥剑继续敲击%s（%d/%d）" % [str(gp.title).split("·")[0], int(gp.hits), int(gp.hits_need)])
					elif verb == "lantern" and not current.lantern_on:
						action.append("按 F 开启提灯 · 贴近%s炙热 1.5 秒" % str(gp.title).split("·")[0])
					else:
						action.append(str(gp.action))
					if detail.is_empty():
						detail = str(gp.lore)
				elif current.night:
					var jar_idx: int = world.giant_relics.nearest_cracked_jar(world.walker.global_position)
					if jar_idx >= 0:
						action.append("E / 挥剑  引爆裂纹青铜油瓮（范围灼烧）")
				else:
					var climb_hint: Dictionary = world.giant_relics.near_climb_hint(world.walker.global_position)
					if not climb_hint.is_empty():
						action.append("Space / C  跳跃攀爬巨盾与焦油瓮（登顶按 E 开遗匣）")
						if detail.is_empty():
							detail = "按空格或 C 跳上巨盾与逐级升高的油瓮，开启最高瓮顶的发光遗匣"
			if world.living_world != null:
				var l_prompt: Dictionary = world.living_world.get_prompt(world.walker.global_position, current.lantern_on, current.night)
				if not l_prompt.is_empty():
					action.append(str(l_prompt.action))
					if detail.is_empty():
						detail = str(l_prompt.detail)
			if not current.night and action.is_empty() and current.player.length() > 30.0 * Field.UNITS:
				action.append("B  疾驰返回当前营火")
				if detail.is_empty():
					detail = "探索走远时可随时按 B 回到「%s」，或等待夜幕自动驰援" % str(current.manifest.title)
	var progress := work_elapsed / WORK_SECONDS if work_site >= 0 else -1.
	_check_first_tips(discovery)
	var p_alpha := clampf(prologue_left / 1.5, 0.0, 1.0)
	chronicle.refresh(current,phase,detail,"    ".join(action),night_number,next_camp,active in visited_camps,notification if notification_time > 0. else "",progress,_onboarding_step(),p_alpha)

var tips_shown: Dictionary = {}
var run_elapsed := 0.0
var pending_shield_rivet := false
var pending_horn_dread := false
var pending_wine_flame := false
var pending_cauldron_regen := false
var run_millstone_stacks := 0

func _daytime_sword_swing() -> void:
	if _day_swing_cd > 0.0 or current.night or next_camp or failed or finished or modal_open():
		return
	_day_swing_cd = 0.28
	world.walker.figure.day_swing_left = 0.36
	world.walker.figure.day_swing_combo += 1
	if not current.aim.is_zero_approx():
		world.walker.heading = atan2(current.aim.x, current.aim.y)
		world.walker.figure.rotation.y = world.walker.heading
	current.play_cue("shear")
	if world.living_world != null and world.living_world.try_sword_slash(world.walker.global_position, self):
		return
	if world.giant_relics == null:
		return
	var idx: int = world.giant_relics.nearest_poi(world.walker.global_position)
	if idx < 0:
		return
	var gp: Dictionary = world.giant_relics.pois[idx]
	if str(gp.get("verb", "")) != "slash":
		return
	gp.hits = int(gp.get("hits", 0)) + 1
	var need: int = maxi(1, int(gp.get("hits_need", 1)))
	current.play_cue("hammer" if str(gp.kind) in ["shield", "millstone"] else "wood")
	if int(gp.hits) >= need:
		_resolve_giant_poi(idx)
	else:
		var short_name := str(gp.title).split("·")[0]
		if gp.has("badge") and is_instance_valid(gp.badge):
			(gp.badge as Label3D).text = "%s\n【再挥剑 %d 下】" % [short_name, need - int(gp.hits)]
		announce("剑锋击中%s（%d/%d）· 再劈 %d 下！" % [short_name, int(gp.hits), need, need - int(gp.hits)])

func _step_giant_lantern_pois(delta: float) -> void:
	if world.giant_relics == null or not current.lantern_on or current.oil <= 0.0:
		return
	var idx: int = world.giant_relics.nearest_poi(world.walker.global_position)
	if idx < 0:
		return
	var gp: Dictionary = world.giant_relics.pois[idx]
	if str(gp.get("verb", "")) != "lantern":
		return
	gp.heat = float(gp.get("heat", 0.0)) + delta
	var need: float = maxf(0.5, float(gp.get("heat_need", 1.5)))
	var pct := mini(100, roundi(float(gp.heat) / need * 100.0))
	if gp.has("badge") and is_instance_valid(gp.badge):
		(gp.badge as Label3D).text = "%s\n【提灯炙热 %d%%】" % [str(gp.title).split("·")[0], pct]
	if float(gp.heat) >= need:
		_resolve_giant_poi(idx)

func _try_collect_giant_stash() -> bool:
	if world.giant_relics == null:
		return false
	var idx: int = world.giant_relics.nearest_poi(world.walker.global_position)
	if idx < 0:
		return false
	var gp: Dictionary = world.giant_relics.pois[idx]
	var verb := str(gp.get("verb", "search"))
	if verb == "slash":
		current.play_cue("refused")
		announce("%s需用鼠标左键挥剑敲开（按左键或 J 挥剑）" % str(gp.title).split("·")[0])
		return true
	if verb == "lantern":
		current.play_cue("refused")
		announce("%s需按 F 开启提灯并贴近 1.5 秒炙热！" % str(gp.title).split("·")[0])
		return true
	return _resolve_giant_poi(idx)

func _resolve_giant_poi(idx: int) -> bool:
	var gp: Dictionary = world.giant_relics.consume_poi(idx)
	if gp.is_empty():
		return false
	var kind := str(gp.kind)
	var title := str(gp.title)
	match kind:
		"oil_jar":
			run.embers += int(gp.embers)
			run.bone += int(gp.bone)
			current.play_cue("fuel")
			announce("登上%s · 余烬 +%d、骨材 +%d" % [title, int(gp.embers), int(gp.bone)])
		"shield":
			run.bone += int(gp.bone)
			pending_shield_rivet = true
			current.play_cue("wall")
			announce("挥剑撬下%s青铜铆钉 · 骨材 +%d，下座围栏耐久 +25%%" % [title, int(gp.bone)])
		"war_horn":
			pending_horn_dread = true
			_reveal_nearby_supplies_from_horn(gp.world_xz)
			current.play_cue("wave")
			announce("提灯炙响%s · 附近隐秘补给已标图，下夜初段敌速 -25%%" % title)
		"war_helm":
			var xp_amt := 16 if str(gp.id) == "wall_helm" else 12
			legacy.award("giant_helm/" + str(gp.id) + "/" + str(run.cycle), xp_amt)
			current.play_cue("fuel")
			announce("探查%s · 传承经验 +%d · %s" % [title, xp_amt, current.sign_text()])
		"cauldron":
			var spent: bool = run.spend_embers(4)
			current.combat.player_hp = current.combat.player_hp_max
			current.oil = 100.0
			pending_cauldron_regen = true
			current.play_cue("fuel")
			announce("提灯复燃%s%s · 生命与灯油全满，下夜获「热汤回春」（每秒恢复 1.5 生命）" % [title, "（消耗 4 余烬）" if spent else "（借余温熬汤）"])
		"wine_jar":
			run.embers += int(gp.embers)
			pending_wine_flame = true
			current.play_cue("burn")
			announce("挥剑斩封%s「HOME」烈酒 · 余烬 +%d，下夜前 35 秒剑锋淬火灼烧" % [title, int(gp.embers)])
		"oar":
			wood_carried += 1
			current.play_cue("wood")
			announce("挥剑劈取%s防水柏木 · 获得 1 捆干柴（营火按 Q 免费添柴）" % title)
		"millstone":
			run_millstone_stacks = mini(2, run_millstone_stacks + 1)
			current.millstone_stacks = run_millstone_stacks
			current.oil = 100.0
			current.play_cue("hammer")
			announce("借%s砺剑生花 · 本轮剑伤 +%d%%，灯油回满" % [title, run_millstone_stacks * 12])
	var markers: Array[Dictionary] = world.giant_relics.poi_markers()
	world.minimap.set_giant_pois(markers)
	world.trail_guide.set_giant_pois(markers)
	return true

func _is_pickup_tracked(pickup: Dictionary) -> bool:
	for entry in _tracked_pickups:
		if entry.get("pickup") == pickup:
			return true
	return false

func _prune_tracked_materials() -> void:
	if _tracked_pickups.is_empty():
		return
	var kept: Array[Dictionary] = []
	var marks: Array[Dictionary] = []
	var changed := false
	for entry in _tracked_pickups:
		var pickup: Dictionary = entry.get("pickup", {})
		if pickup.is_empty() or not bool(pickup.get("available", false)) or not is_instance_valid(pickup.get("node")):
			changed = true
			continue
		kept.append(entry)
		marks.append({"world": entry.world, "label": entry.label, "kind": entry.get("kind", "guide")})
	if changed:
		_tracked_pickups = kept
		if is_instance_valid(world) and is_instance_valid(world.minimap):
			world.minimap.set_tracked_materials(marks)
			if is_instance_valid(world.minimap.guide):
				world.minimap.guide.set_tracked_materials(marks)
		if _tracked_pickups.is_empty() and tracked_kind.is_empty():
			tracked_time = 0.0

func _reveal_nearby_supplies_from_horn(origin_xz: Vector2) -> void:
	var marks: Array[Dictionary] = []
	_tracked_pickups.clear()
	for item in wild_supplies:
		if not item.available or not is_instance_valid(item.node):
			continue
		var p3: Vector3 = item.node.global_position
		var p2 := Vector2(p3.x, p3.z)
		if p2.distance_to(origin_xz) <= 75.0:
			var r_kind := "embers" if item.embers > 0 else "bone"
			marks.append({"world": p2, "label": str(item.name), "kind": r_kind})
			_tracked_pickups.append({"pickup": item, "world": p2, "label": str(item.name), "kind": r_kind})
		if marks.size() >= 6:
			break
	if not marks.is_empty():
		tracked_time = 24.0
		world.minimap.set_tracked_materials(marks)
		world.trail_guide.set_tracked_materials(marks)

func _try_detonate_jar_by_slash() -> void:
	if world.giant_relics == null or not current.night:
		return
	var idx: int = world.giant_relics.nearest_cracked_jar(world.walker.global_position, 3.6)
	if idx >= 0:
		_detonate_jar_index(idx)

func _try_detonate_giant_jar() -> bool:
	if world.giant_relics == null or not current.night:
		return false
	var idx: int = world.giant_relics.nearest_cracked_jar(world.walker.global_position, 4.4)
	if idx < 0:
		return false
	_detonate_jar_index(idx)
	return true

func _detonate_jar_index(idx: int) -> void:
	var jar: Dictionary = world.giant_relics.detonate_jar(idx)
	if jar.is_empty():
		return
	var blast_2d: Vector2 = current.field_point(jar.position)
	var radius_units: float = 6.5 * current.UNITS
	current.combat.add_ring(blast_2d, radius_units, Color("#ff8a2b"), 0.55)
	current.combat.add_ring(blast_2d, radius_units * 0.58, Color("#ffd17a"), 0.35)
	var hits := 0
	for foe in current.combat.enemies:
		if foe.removed:
			continue
		if foe.position.distance_to(blast_2d) <= radius_units + foe.radius:
			foe.burned = maxf(foe.burned, 4.5)
			current.combat.damage_enemy(foe, 48.0, true)
			hits += 1
	current.oil = minf(100.0, current.oil + 14.0)
	current.play_cue("burn")
	announce("巨型青铜油瓮炸裂 · 焦油火海灼烧 %d 名来敌，灯油 +14" % hits if hits > 0 else "巨型青铜油瓮炸裂 · 焦油火海封路，灯油 +14")

func can_manual_save() -> bool:
	return not legacy.fresh_start and not survey and not failed and not finished and not next_camp and current != null and not current.night and current.player.length() < HEARTH_REACH

func save_at_campfire() -> bool:
	if not can_manual_save():
		return false
	var snap := Checkpoint.write_manual(self)
	if snap.is_empty():
		return false
	current.play_cue("fuel")
	announce("营火存档已刻录 · %s（Esc 手册可随时读取）" % str(current.manifest.title))
	return true

func load_manual_save() -> bool:
	if not legacy.has_manual_save():
		return false
	failed = false
	finished = false
	next_camp = false
	if Checkpoint.restore_manual(self):
		current.play_cue("fuel")
		announce("已读取手动存档 · %s" % str(legacy.manual_save.get("camp_title","营火")))
		return true
	return false

func _record_history(result_label: String) -> void:
	if survey or current == null:
		return
	var total_kills := 0
	for field in encounters:
		if is_instance_valid(field) and field.combat != null:
			total_kills += int(field.combat.kills)
	legacy.record_run({
		"time": Time.get_datetime_string_from_system(false, true),
		"result": result_label,
		"cycle": int(run.cycle),
		"camp": str(current.manifest.title),
		"kills": total_kills,
		"oaths": run.oaths.size(),
		"relics": run.relics.size(),
		"duration_sec": roundi(run_elapsed),
	})
var callout_world := Vector3.INF
var callout_text := ""
var callout_time := 0.0
var tracked_kind := ""
var tracked_name := ""
var tracked_price := Vector2i.ZERO
var tracked_time := 0.0

func _show_missing_callout(fixture_index: int, text: String) -> void:
	if active < works.size() and fixture_index >= 0 and fixture_index < works[active].sites.size():
		callout_world = works[active].sites[fixture_index].anchor.global_position + Vector3(0.0, 1.35, 0.0)
	else:
		callout_world = world.walker.global_position + Vector3(0.0, 1.5, 0.0)
	callout_text = text
	callout_time = 3.8
	_update_local_callout()

func _update_local_callout() -> void:
	if not is_instance_valid(chronicle) or not is_instance_valid(world) or not is_instance_valid(world.camera):
		return
	if survey or world.in_overview or modal_open() or next_camp or failed or finished or work_site >= 0:
		chronicle.update_local_callout(Vector2.ZERO, "", false)
		return
	if not current.night and _near_supply() >= 0:
		chronicle.update_local_callout(Vector2.ZERO, "", false)
		return
	var show_pos := callout_world
	var show_text := callout_text if callout_time > 0.0 else ""
	if show_text.is_empty() or show_pos == Vector3.INF or world.camera.is_position_behind(show_pos):
		chronicle.update_local_callout(Vector2.ZERO, "", false)
		return
	chronicle.update_local_callout(world.camera.unproject_position(show_pos), show_text, true)

func _track_missing_material(kind: String, part_name: String, price: Vector2i) -> void:
	tracked_kind = kind
	tracked_name = part_name
	tracked_price = price
	tracked_time = 18.0
	_refresh_tracked_markers()

func _clear_tracked_material() -> void:
	tracked_kind = ""
	tracked_name = ""
	tracked_price = Vector2i.ZERO
	tracked_time = 0.0
	_tracked_pickups.clear()
	var empty: Array[Dictionary] = []
	if is_instance_valid(world) and is_instance_valid(world.minimap):
		world.minimap.set_tracked_materials(empty)
		if is_instance_valid(world.minimap.guide):
			world.minimap.guide.set_tracked_materials(empty)

func _refresh_tracked_markers() -> void:
	if tracked_kind.is_empty():
		return
	if tracked_kind == "part" and has_part(tracked_name):
		_clear_tracked_material()
		return
	if tracked_kind != "part" and current.combat.tower_sys.affordable(tracked_price):
		_clear_tracked_material()
		return
	var markers: Array[Dictionary] = []
	var pools: Array = []
	if active < works.size():
		pools.append_array(works[active].caches)
	pools.append_array(wild_supplies)
	for pickup in pools:
		if not pickup.available or pickup.get("watch", night_number) != night_number:
			continue
		var matched := false
		var tag := ""
		var item_kind := "guide"
		if tracked_kind == "part":
			matched = not pickup.loose and str(pickup.name) == tracked_name
			tag = tracked_name
			item_kind = "part"
		elif tracked_kind == "bone":
			matched = pickup.bone > 0
			tag = "骨材"
			item_kind = "bone"
		elif tracked_kind == "embers":
			matched = pickup.embers > 0
			tag = "余烬"
			item_kind = "embers"
		elif tracked_kind == "both":
			matched = pickup.bone > 0 or pickup.embers > 0
			item_kind = "embers" if pickup.embers > 0 else "bone"
			tag = "余烬" if item_kind == "embers" else "骨材"
		if matched and is_instance_valid(pickup.node):
			var p: Vector3 = pickup.node.global_position
			markers.append({"world": Vector2(p.x, p.z), "label": tag, "kind": item_kind})
	if is_instance_valid(world) and is_instance_valid(world.minimap):
		world.minimap.set_tracked_materials(markers)
		if is_instance_valid(world.minimap.guide):
			world.minimap.guide.set_tracked_materials(markers)

func _bearing_hint(target_px: Vector2) -> String:
	var target_w := Layout.pixels_to_world(target_px)
	var here := Vector2(world.walker.global_position.x, world.walker.global_position.z)
	var delta := target_w - here
	var dist := roundi(delta.length())
	if dist <= 3:
		return "就在脚边"
	var ang := rad_to_deg(atan2(delta.y, delta.x))
	var dirs := ["东", "东南", "南", "西南", "西", "西北", "北", "东北"]
	var idx := posmod(roundi(ang / 45.0), 8)
	return "向%s %d 米" % [dirs[idx], dist]

func _sync_onboarding_beacon(target_px: Vector2, label: String) -> void:
	if not tracked_kind.is_empty() or tracked_time > 0.0:
		return
	if not is_instance_valid(world) or not is_instance_valid(world.minimap):
		return
	var marks: Array[Dictionary] = []
	if is_finite(target_px.x):
		marks.append({"world": Layout.pixels_to_world(target_px), "label": label, "kind": "guide"})
	_onboarding_had_marks = not marks.is_empty()
	world.minimap.set_tracked_materials(marks)
	if is_instance_valid(world.minimap.guide):
		world.minimap.guide.set_tracked_materials(marks)

func _sync_onboarding_wild_bones() -> Vector2:
	if not tracked_kind.is_empty() or tracked_time > 0.0:
		return Vector2(INF, INF)
	var here := Vector2(world.walker.global_position.x, world.walker.global_position.z)
	var marks: Array[Dictionary] = []
	var best_px := Vector2(INF, INF)
	var best_d := INF
	for pickup in wild_supplies:
		if not pickup.available or pickup.bone <= 0 or not is_instance_valid(pickup.node):
			continue
		var p3: Vector3 = pickup.node.global_position
		var p2 := Vector2(p3.x, p3.z)
		var d := here.distance_to(p2)
		if d < best_d:
			best_d = d
			best_px = Layout.world_to_pixels(p2)
		if d <= 90.0 and marks.size() < 5:
			marks.append({"world": p2, "label": "骨材", "kind": "bone"})
	if is_instance_valid(world) and is_instance_valid(world.minimap):
		world.minimap.set_tracked_materials(marks)
		if is_instance_valid(world.minimap.guide):
			world.minimap.guide.set_tracked_materials(marks)
	return best_px

func _onboarding_step() -> String:
	if survey or failed or finished or next_camp or active != 0 or run.cycle != 1 or night_number != 1:
		if _onboarding_had_marks and tracked_kind.is_empty() and tracked_time <= 0.0:
			_sync_onboarding_beacon(Vector2(INF, INF), "")
		return ""
	if current.night:
		_sync_onboarding_beacon(Vector2(INF, INF), "")
		return "首夜指引 · 按 F 举灯照出暗影 · 左键挥剑 · 击杀 3 只爬尸解锁首个本领" if legacy.learned == 0 else ""
	if current.combat.towers[0].level == 0:
		if run.bone < 8:
			var bone_px: Vector2 = current.manifest.cache[1][0]
			_sync_onboarding_beacon(bone_px, "散骨")
			return "新手引导（0/3）· %s按 E 拾取白标散骨（小地图青色菱形已标出）" % _bearing_hint(bone_px)
		var fence_px: Vector2 = current.manifest.sites[0][1]
		_sync_onboarding_beacon(fence_px, "骨围栏")
		return "新手引导（1/3）· %s在金标断桩长按 E（2.5 秒）修好骨围栏" % _bearing_hint(fence_px)
	if current.combat.towers[1].level == 0:
		if not has_part("弩机零件"):
			var part_px: Vector2 = current.manifest.cache[0][0]
			_sync_onboarding_beacon(part_px, "弩机零件")
			return "新手引导（2/3）· %s拾取「弩机零件」修旧弩床，或回营火按 Enter 入夜" % _bearing_hint(part_px)
		var bow_need: int = current.combat.tower_sys.cost("ballista", 1, 1).y
		if run.bone < bow_need:
			var near_bone_px := _sync_onboarding_wild_bones()
			var hint := (_bearing_hint(near_bone_px) + "拾取野外骨材") if is_finite(near_bone_px.x) else "沿青色菱形拾取野外骨材"
			return "新手引导（2/3）· 已得零件，还差 %d 骨材（%s，或回营火按 Enter 入夜）" % [bow_need - run.bone, hint]
		var bow_px: Vector2 = current.manifest.sites[1][1]
		_sync_onboarding_beacon(bow_px, "旧弩床")
		return "新手引导（2/3）· 零件与骨材齐备！%s长按 E 修好旧弩床" % _bearing_hint(bow_px)
	var fire_px: Vector2 = current.manifest.fire
	_sync_onboarding_beacon(fire_px, "锈剑营火")
	return "新手引导（3/3 完成）· %s回营火按 Enter 开启首夜守卫（Shift 奔跑 · Space 跳爬巨瓮）" % _bearing_hint(fire_px)

func _check_first_tips(discovery: int) -> void:
	if survey or failed or finished:
		return
	if discovery >= 0 and not current.night and not tips_shown.has("discovery"):
		tips_shown["discovery"] = true
		announce("发现可调查遗迹 · 按 G 与其交互并做出取舍")
	elif current.night and current.fire_hp < 40. and not tips_shown.has("low_fire"):
		tips_shown["low_fire"] = true
		announce("营火火势偏低 · 回到营火旁按 Q 添火补油")
	elif current.night and not tips_shown.has("shade"):
		for foe in current.combat.enemies:
			if not foe.removed and foe.kind == current.combat.Enemy.SHADE and not foe.lit:
				tips_shown["shade"] = true
				announce("影潜者藏在暗处 · 按 F 举灯照出它才能攻击")
				break
