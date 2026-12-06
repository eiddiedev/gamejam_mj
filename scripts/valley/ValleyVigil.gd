extends Node3D

signal forge_opened(panel: Control)

const BuildBudget := preload("res://scripts/valley/VigilBuildBudget.gd")
const Sites := preload("res://scripts/valley/ValleyVigilSites.gd")
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Epilogue := preload("res://scripts/valley/VigilEpilogue.gd")
const Field := preload("res://scripts/valley/ValleyVigilField.gd")
const Works := preload("res://scripts/valley/look/VigilWorks.gd")
const Look := preload("res://scripts/valley/ValleyVigilLook.gd")
const Chronicle := preload("res://scripts/valley/ValleyVigilHUD.gd")
const DialogueBubble := preload("res://scripts/valley/VigilDialogueBubble.gd")
const Atlas := preload("res://scripts/ui/AtlasUI.gd")
const Forge := preload("res://scenes/ui/OathForgeUI.tscn")
const Audio := preload("res://scripts/valley/BattleAudio.gd")
const FieldScore := preload("res://scripts/valley/VigilFieldScore.gd")
const EndingScore := preload("res://scripts/valley/VigilEndingScore.gd")
const HAND_REACH := 86.
const HEARTH_REACH := PlayerCombat.CAMP_HEAL_RADIUS
const CAMPAIGN_SPAWN_PX := Vector2(381, 820)
const FIRE_EXCLUDE_RADIUS_M := 1.05
const CAMP_STAND_OFFSET_M := 1.28
const BUILT_IN_HEARTHS := {"fallen_king":0,"sandstone":1,"root_keep":2,"obsidian_wall":3}
const Checkpoint := preload("res://scripts/valley/VigilCheckpoint.gd")
const Salvage := preload("res://scripts/valley/ValleyWildSalvage.gd")
const Specials := preload("res://scripts/valley/VigilSpecialMaterials.gd")
const GhostCompanion := preload("res://scripts/valley/look/VigilGhostCompanion.gd")
const GhostPortrait := preload("res://scripts/valley/VigilGhostPortrait.gd")
var legacy := preload("res://scripts/valley/VigilLegacy.gd").new()
var ghost_companion: Node3D = null
var respec_outline: Node3D
var side_clue_signs: Dictionary = {}
var auto_attack_head_elapsed := 0.0
var _low_fire_warn_cd := 0.0
var _wild_potion_counter := 0
var _low_oil_warn_cd := 0.0
var guide := preload("res://scripts/valley/VigilFieldGuide.gd").new(self)
var notice_left := 0.
var notice_key := ""
var notice_title := ""
var notice_body := ""
var _shown_fire_hp := -1
var _pending_third_clear_march := -1
var manual_page := ""
var codex_section := "碑文"
var bag_section := "装备"
var bestiary_seen_only := false
var training: Control
var lesson_beat_left := 0.0
var skill_debuts: Dictionary[String, String] = {}
var restoring := true
var rewarded := {}
var forge_refresh := {}
var discoveries := preload("res://scripts/valley/ValleyDiscoveries.gd").new()
var world: Node3D
var run: Node
var encounters: Array[Field] = []
var works: Array[Works] = []
var field_supplies: Array[Dictionary] = []
var wild_supplies: Array[Dictionary] = []
var current: Field
var lighting := Look.new()
var chronicle := Chronicle.new()
var audio := Audio.new()
var field_score: FieldScore
var forge: Control
var chapter := 0
var active := 0
var night_number := 1
var side_spent: Array[int] = []
var next_camp := false
var escort := preload("res://scripts/valley/ValleyEscort.gd").new()
var march_save_left := 0.0
var cleared_sites := {}
var completed_watches := {}
var hard_mode := false
var extreme_mode := false
var watch_serial := 1
var gained_oath := ""
var retreat_left := 0.0
const RETREAT_SECONDS := 2.0
var settings: Control
var _watcher_reset_requested := false
var tip_overlay: Control
var tip_overlay_id := ""
var _confirm_origin := "saves"
var failed := false
var finished := false
var ending_score: EndingScore
var walking_to_stele := false
var ending_seen := false
var ending: Epilogue
var held_attack := 0
var held_interact := 0
var aim_locked: bool:
	get: return held_attack != 0
var keyboard_build_slot := -1
const WORK_SECONDS := 2.5
const DAWN_SECONDS := 3.2
var dawn_left := 0.
var work_site := -1
var work_elapsed := 0.
var night_work_action: StringName = &""
var notification := ""
var notification_time := 0.
var next_hud_tick := 0.
var gear: Dictionary = {}
var survey := false
var visited_camps: Array[int] = []
var wood_left := 3
var wood_carried := 0
var _tracked_pickups: Array[Dictionary] = []
var _in_locked_zone := false
var _locked_tip_cd := 0.0
var build_mode := false
var first_build_session := false
var _pickup_visibility_passes := 0

func setup(valley: Node3D, budget: BuildBudget = null) -> void:
	world = valley
	run = get_node("/root/RunState")
	survey = "--walk-only" in OS.get_cmdline_user_args()
	if not survey:
		legacy.setup()
		run.start_valley_expedition(1, {})
	run.set_volume("music", legacy.music_volume)
	ending_score = EndingScore.new()
	add_child(ending_score)
	field_score = FieldScore.new()
	add_child(field_score)
	add_child(lighting)
	add_child(audio)
	if not survey and DisplayServer.get_name() != "headless":
		audio.setup()
	if budget: await budget.checkpoint()
	lighting.setup(world)
	world.hud.add_child(chronicle)
	chronicle.gain_sound_requested.connect(audio.play_cue.bind("pickup"))
	chronicle.auto_attack_toggled.connect(toggle_auto_attack)
	chronicle.potion_requested.connect(_use_potion)
	chronicle.combat_art_requested.connect(_cast_combat_art)
	if is_instance_valid(world) and is_instance_valid(world.trail_guide):
		if not world.trail_guide.teleport_requested.is_connected(_teleport_to_world_point):
			world.trail_guide.teleport_requested.connect(_teleport_to_world_point)
	if not world.walker.plunge_landed.is_connected(_on_plunge_landed):
		world.walker.plunge_landed.connect(_on_plunge_landed)
	if not world.walker.jump_landed.is_connected(_on_jump_landed):
		world.walker.jump_landed.connect(_on_jump_landed)
	var skiff := world.get_node_or_null("RiverAndCrossings/MooringRowboat") as Node3D
	if skiff:
		skiff.hide()
	_repurpose_beacon()
	await _install_land(budget)
	await select_site(0, false, budget)
	if budget: await budget.checkpoint()
	if not survey:
		discoveries.setup(self)
		_setup_side_clue_signs()
		var stele := world.scenery.get_node_or_null("Fortifications/OathStele") as Node3D
		if stele:
			respec_outline = preload("res://scripts/valley/look/VigilMark.gd").mark_prop(stele, stele)
			respec_outline.hide()
		_ensure_ghost_companion()
		restoring = false
		if legacy.checkpoint.is_empty():
			place_at_campaign_spawn()
			world.focus = world.walker.position
			world.update_camera(1.0)
			Checkpoint.write(self,"day")
		else:
			Checkpoint.restore(self)
		sync_ghost_companion(true)
		apply_active_skin()
		if not budget:
			guide.setup()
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
		field.report.connect(_on_field_report.bind(field))
		field.interaction_result.connect(_on_field_interaction.bind(field))
		field.hearth_damaged.connect(_on_hearth_damaged.bind(field))
		field.combat.player_sys.injured.connect(_on_watcher_injured.bind(field))
		field.combat.player_sys.cut_resolved.connect(_on_relic_cut.bind(field))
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
			pickup.erase("camp")
			wild_supplies.append(pickup)
			occupied[loot[0]]=true
		for scenery in works:
			if budget: await budget.checkpoint()
			var site: Dictionary = scenery.field.manifest
			if site.id=="fallen_king": continue
			for pile in range(1, int(site.get("salvage_piles",1))+1):
				var tagged := "camp-find/%d/%s/%d"%[run.cycle,site.id,pile]
				var loot := Salvage.camp_find(site.fire,occupied,legacy.stream(tagged))
				if loot.is_empty(): continue
				scenery.caches.append(scenery.make_pickup(loot))
		for scenery in works:
			for loot: Array in Sites.STARTER_STORES.get(scenery.field.manifest.id, []):
				scenery.caches.append(scenery.make_pickup(loot))
		_ensure_all_pickups_visible()
		_pickup_visibility_passes = 2

func _physics_process(_delta: float) -> void:
	if _watcher_reset_requested:
		_watcher_reset_requested = false
		_reset_watcher()
	if _pickup_visibility_passes > 1:
		_pickup_visibility_passes -= 1
	elif _pickup_visibility_passes == 1:
		finish_pickup_placement()

func finish_pickup_placement() -> void:
	if _pickup_visibility_passes == 0: return
	_pickup_visibility_passes = 0
	if not survey and is_instance_valid(world) and not works.is_empty() and _ensure_all_pickups_visible():
		_refresh_map_access()

func _pickup_spot_clear(space: PhysicsDirectSpaceState3D, base_pos: Vector3, relief: Script, water: Script) -> bool:
	var xz := Vector2(base_pos.x, base_pos.z)
	var half := Layout.MAP_SIZE * Layout.METERS_PER_PIXEL * 0.5 - Vector2(4.0, 4.0)
	if absf(xz.x) > half.x or absf(xz.y) > half.y:
		return false
	var water_h: float = water.surface_at(xz)
	if water_h > -9000.0 and base_pos.y + 0.06 < water_h + 0.14:
		return false
	var gy: float = relief.height_at(xz)
	for off: Vector2 in [Vector2(0.6, 0.0), Vector2(-0.6, 0.0), Vector2(0.0, 0.6), Vector2(0.0, -0.6)]:
		if absf(relief.height_at(xz + off) - gy) > 0.55:
			return false
	# 1. No overhanging giant bone, bridge, chain, arch, boulder, or solid structure directly above.
	var q_up := PhysicsRayQueryParameters3D.create(base_pos + Vector3.UP * 18.0, base_pos + Vector3.UP * 0.20, 1)
	if not space.intersect_ray(q_up).is_empty():
		return false
	# 2. Clear camera sightline corridor for BOTH the pickup and a standing watcher beside it.
	var cam_back: Vector3 = world.field_view_direction(xz).normalized()
	var cam_right := Vector3(cam_back.z, 0.0, -cam_back.x).normalized()
	var cam_ground_back := Vector3(cam_back.x, 0.0, cam_back.z).normalized()
	for h: float in [0.15, 0.50, 1.10, 1.65]:
		for lat: float in [-0.60, 0.0, 0.60]:
			var target: Vector3 = base_pos + Vector3.UP * h + cam_right * lat
			var q_cam := PhysicsRayQueryParameters3D.create(target + cam_back * 48.0, target + cam_back * 0.25, 1)
			var hit: Dictionary = space.intersect_ray(q_cam)
			if not hit.is_empty() and hit.collider.name != &"RiverValleyGround":
				return false
	for h: float in [0.50, 1.15]:
		var target_back: Vector3 = base_pos + Vector3.UP * h - cam_ground_back * 0.50
		var q_back := PhysicsRayQueryParameters3D.create(target_back + cam_back * 48.0, target_back + cam_back * 0.25, 1)
		var hit_back: Dictionary = space.intersect_ray(q_back)
		if not hit_back.is_empty() and hit_back.collider.name != &"RiverValleyGround":
			return false
	# 3. Horizontal clearance so the pickup is never embedded against a rock/bone/wall.
	var center := base_pos + Vector3.UP * 0.55
	for i in 8:
		var a := float(i) * (TAU / 8.0)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var hit_side: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(center, center + dir * 0.55, 1))
		if not hit_side.is_empty() and hit_side.collider.name != &"RiverValleyGround":
			return false
	return true

func _ensure_all_pickups_visible() -> bool:
	if not is_instance_valid(world) or world.get_world_3d() == null:
		return false
	var moved := false
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var relief := preload("res://scripts/valley/ValleyRelief.gd")
	var water := preload("res://scripts/valley/ValleyWater.gd")
	var items: Array[Dictionary] = []
	for ci in works.size():
		for pi in works[ci].caches.size():
			var p: Dictionary = works[ci].caches[pi]
			if is_instance_valid(p.get("node")):
				items.append({"pickup": p, "field": encounters[ci]})
	for p: Dictionary in wild_supplies:
		if is_instance_valid(p.get("node")):
			items.append({"pickup": p, "field": encounters[0]})
	var placed_xz: Array[Vector2] = []
	for entry in items:
		var pickup: Dictionary = entry.pickup
		var node: Node3D = pickup.node
		var orig: Vector3 = node.global_position
		if _pickup_spot_clear(space, orig, relief, water):
			placed_xz.append(Vector2(orig.x, orig.z))
			continue
		var cam_back: Vector3 = world.field_view_direction(Vector2(orig.x, orig.z)).normalized()
		var base_ang := atan2(cam_back.z, cam_back.x)
		var rings: Array = [1.2, 2.2, 3.4, 4.8, 6.4, 8.2, 10.2, 12.5, 15.0]
		var found := false
		for radius: float in rings:
			for step in 16:
				var offset_ang := float((step + 1) / 2) * (TAU / 16.0) * (1.0 if step % 2 == 0 else -1.0)
				var ang := base_ang + offset_ang
				var cand_xz := Vector2(orig.x + cos(ang) * radius, orig.z + sin(ang) * radius)
				var too_close := false
				for other: Vector2 in placed_xz:
					if other.distance_squared_to(cand_xz) < 1.56:
						too_close = true
						break
				if too_close:
					continue
				var gy: float = relief.height_at(cand_xz)
				var cand := Vector3(cand_xz.x, gy - 0.06, cand_xz.y)
				if _pickup_spot_clear(space, cand, relief, water):
					node.global_position = cand
					pickup.point = entry.field.field_point(node.global_position)
					placed_xz.append(cand_xz)
					moved = true
					found = true
					break
			if found:
				break
		if not found:
			placed_xz.append(Vector2(orig.x, orig.z))
	return moved

func _setup_side_clue_signs() -> void:
	if survey:
		return
	for index: int in Sites.SIDE_CLUES:
		if side_clue_signs.has(index):
			continue
		var pos: Vector3 = side_clue_target(index)
		var lbl := Label3D.new()
		lbl.text = "◆ 支线线索 · %s\n【E 调查】" % str(Sites.SIDE_CLUES[index][2])
		lbl.font = Atlas.HEADER
		lbl.font_size = 26
		lbl.pixel_size = 0.008
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.modulate = Color("#ffe38a")
		lbl.outline_modulate = Color("#241910")
		lbl.outline_size = 7
		lbl.visibility_range_end = 26.0
		lbl.position = pos + Vector3.UP * 1.95
		lbl.visible = false
		add_child(lbl)
		side_clue_signs[index] = lbl

func _sync_side_clue_signs() -> void:
	if side_clue_signs.is_empty():
		return
	var hide_all: bool = survey or failed or current.night or is_focus_mode()
	for index: int in side_clue_signs:
		var lbl: Label3D = side_clue_signs[index]
		if not is_instance_valid(lbl):
			continue
		lbl.visible = not hide_all and can_discover_side(index)

func _region_lock_info(pos: Vector3) -> Dictionary:
	if not is_instance_valid(world) or not is_instance_valid(world.trail_guide):
		return {"reg": -1, "title": "未解锁区", "reason": "先守成当前营火后开放"}
	var reg: int = world.trail_guide.region_at(Vector2(pos.x, pos.z))
	if reg < 0 or reg >= Sites.CAMPS.size():
		return {"reg": reg, "title": "未解锁区", "reason": "先守成当前营火后开放"}
	var title: String = str(Sites.CAMPS[reg].title)
	if Sites.SIDE_CLUES.has(reg):
		var src_i: int = int(Sites.SIDE_CLUES[reg][0])
		var src_name: String = str(Sites.CAMPS[src_i].title)
		return {"reg": reg, "title": title, "reason": "先守成第 %d 站「%s」后解锁此支线" % [src_i + 1, src_name]}
	if reg > 0 and reg < Sites.MAIN_COUNT:
		var prev_i: int = mini(reg - 1, maxi(chapter, 0))
		var prev_name: String = str(Sites.CAMPS[prev_i].title)
		return {"reg": reg, "title": title, "reason": "先守成第 %d 站「%s」后开放" % [prev_i + 1, prev_name]}
	return {"reg": reg, "title": title, "reason": "先守成当前营火后开放"}

func _ensure_ghost_companion() -> void:
	if survey or is_instance_valid(ghost_companion) or not is_instance_valid(world):
		return
	ghost_companion = GhostCompanion.new()
	ghost_companion.visible = false
	world.add_child(ghost_companion)

func _ghost_perch_pos() -> Vector3:
	if encounters.size() > 9 and is_instance_valid(encounters[9]):
		var outpost := encounters[9]
		return outpost.floor_at(outpost.to_field(outpost.manifest.ghost_perch), 0.62)
	return Vector3.ZERO

func _near_perched_ghost() -> bool:
	if survey or legacy.ghost_companion or current.night or not is_instance_valid(ghost_companion) or not is_instance_valid(world) or not is_instance_valid(world.walker):
		return false
	var p := _ghost_perch_pos()
	return p != Vector3.ZERO and world.walker.global_position.distance_to(p) <= 4.6

func _talk_perched_ghost() -> bool:
	if not _near_perched_ghost():
		return false
	if is_site_unlocked(9):
		var opened := show_npc_dialog("被困的烛影小灵", "一团暖融融的小鬼魂正被锁在暗铁小笼里，隔着铁栅栏朝你的提灯轻轻招手！\n\n它现在还出不来——在旁边的「旧烽火台」营火按 Enter 守过一夜，破开铁笼解救它后，它就会永远随你同行，夜晚自动发射追踪灵火助战。", ghost_companion, 2.25)
		if opened:
			world.walker.reach_for(_ghost_perch_pos())
		return opened
	if can_discover_side(9):
		if not show_npc_dialog("被困的烛影小灵", "铁笼里的小鬼魂欢快地晃着头顶火苗，隔着栅栏替你点亮了「旧烽火台」的地图标记！\n\n在旁边的旧烽火台按 Enter 守过一夜破笼解救后，它就能永远浮在你肩旁协同作战。", ghost_companion, 2.25):
			return false
		world.walker.reach_for(_ghost_perch_pos())
		_record_side_clue(9)
		return true
	var opened := show_npc_dialog("被困的烛影小灵", "一团暖融融的小鬼魂被困在暗雾铁笼里，透过铁栅栏好奇地打量着你的提灯。\n\n旧烽火台还沉睡在寒雾里——先守过第 3 站「灰炭窑场」，再回来守成此营破笼解救它，就能带它结伴同行！", ghost_companion, 2.25)
	if opened:
		world.walker.reach_for(_ghost_perch_pos())
	return opened

func sync_ghost_companion(snap := false) -> void:
	_ensure_ghost_companion()
	if not is_instance_valid(ghost_companion):
		return
	var unlocked: bool = legacy.ghost_companion
	if world.living_world.shrine_companion_ready != unlocked:
		world.living_world.shrine_companion_ready = unlocked
		_refresh_map_access()
	var was_visible: bool = ghost_companion.visible
	ghost_companion.visible = not survey
	if unlocked:
		for sk: String in Specials.GHOST_COMPANION_SKINS:
			if not legacy.special_materials.has(sk):
				legacy.grant_special_material(sk, false)
	ghost_companion.apply_skin(legacy.active_skin)
	ghost_companion.twin_bolts_unlocked = ghost_twin_bolts
	ghost_companion.frost_splash_unlocked = ghost_frost_splash
	ghost_companion.soul_siphon_unlocked = ghost_soul_siphon
	if unlocked:
		ghost_companion.set_caged(false)
		ghost_companion.set_perch_badge("")
		if (snap or not was_visible) and is_instance_valid(world) and is_instance_valid(world.walker):
			ghost_companion.snap_to_walker(world.walker)
	else:
		var badge_txt := "★ 被困的烛影小灵\n【E 交谈 · 守成此营破笼解救】" if (is_site_unlocked(9) or can_discover_side(9)) else "★ 被困的烛影小灵\n【E 交谈 · 过第3站可破笼解救】"
		ghost_companion.set_perch_badge("" if current and current.night else badge_txt)
		var perch := _ghost_perch_pos()
		ghost_companion.set_caged(true, perch, _near_perched_ghost() and not is_focus_mode())
		if perch != Vector3.ZERO and (snap or not was_visible or ghost_companion.global_position.distance_to(perch) > 2.5):
			ghost_companion.snap_to_perch(perch)

func _follow_during_travel(delta: float) -> void:
	if legacy.ghost_companion and is_instance_valid(ghost_companion):
		ghost_companion.step(delta, world.walker, null)

func apply_active_skin() -> void:
	var skin_id: String = legacy.active_skin
	for w in works:
		if is_instance_valid(w) and w.has_method("apply_skin"):
			w.apply_skin(skin_id)
	if is_instance_valid(world) and is_instance_valid(world.scenery):
		var hearths: Node = world.scenery.get_node_or_null("CampHearths")
		if hearths and hearths.has_method("apply_skin"):
			hearths.apply_skin(skin_id)
	if is_instance_valid(ghost_companion):
		ghost_companion.apply_skin(skin_id)

func unlock_ghost_upgrade(upgrade_id: String, source_title: String) -> void:
	if not legacy.ghost_companion: return
	var desc := ""
	match upgrade_id:
		"twin_bolts":
			ghost_twin_bolts = true
			desc = "烛影小灵习得【双星灵火】：夜间改为双发追踪灵火，攻速 +20%！"
		"frost_splash":
			ghost_frost_splash = true
			desc = "烛影小灵习得【霜焰爆裂】：灵火命中触发范围溅射并减速 30%！"
		"soul_siphon":
			ghost_soul_siphon = true
			desc = "烛影小灵习得【魂火护主】：灵火伤害 +45%，每击杀 4 敌为主角回 4 血 + 6 灯油！"
	sync_ghost_companion(false)
	notice("小灵强化 · %s" % source_title, desc, "dawn", 3, "ghost_upgrade")

func is_focus_mode() -> bool:
	return build_mode or work_site >= 0 or forge_poi >= 0 or pry_poi >= 0 or cooking_poi >= 0 or scan_poi >= 0

func _active_relic_poi() -> int:
	if forge_poi >= 0: return forge_poi
	if pry_poi >= 0: return pry_poi
	if cooking_poi >= 0: return cooking_poi
	if scan_poi >= 0: return scan_poi
	return -1

func _sync_focus_markers() -> void:
	var focused := is_focus_mode()
	var trail = world.trail_guide if is_instance_valid(world) else null
	if is_instance_valid(world) and world.giant_relics != null:
		world.giant_relics.set_focus_filter(focused, _active_relic_poi(), trail)
	if is_instance_valid(world) and world.living_world != null:
		world.living_world.set_focus_hidden(focused, trail, is_instance_valid(current) and not current.night)

func _apply_camp_state(index: int) -> void:
	var opened := survey or index in visited_camps
	var usable := opened and index == active and not next_camp and not survey and not failed and not finished and dawn_left == 0.
	var field := encounters[index]
	works[index].set_activity(opened,usable and not field.ended)
	if index == active:
		var focused := is_focus_mode()
		for pickup in field_supplies:
			var distance := _pickup_distance_sq(pickup)
			var wild: bool = not pickup.has("camp")
			var tracked := _is_pickup_tracked(pickup)
			var visible_here := _supply_ready(pickup) and (not wild or distance < 45. ** 2 or tracked)
			pickup.node.visible = visible_here
			pickup.mark.show_at(not focused and visible_here and (distance < 18. ** 2 or tracked),
				distance < (HAND_REACH/Field.UNITS) ** 2, not pickup.loose or distance < 6. ** 2 or tracked)
		_sync_focus_markers()
	var hearth: int = BUILT_IN_HEARTHS.get(field.manifest.id,-1)
	if hearth >= 0:
		world.scenery.get_node("CampHearths").set_fuel(hearth,field.fire_hp / 100. if opened else 0.)


func is_site_unlocked(index: int) -> bool:
	if index < 0 or index >= Sites.CAMPS.size():
		return false
	if index < Sites.MAIN_COUNT:
		return index <= chapter or (next_camp and index == active and index == chapter + 1)
	return index in side_spent or index == active

func can_discover_side(index: int) -> bool:
	if not Sites.SIDE_CLUES.has(index) or index in side_spent:
		return false
	var source_index: int = Sites.SIDE_CLUES[index][0]
	return cleared_sites.has(Sites.CAMPS[source_index].id)

func unlock_side_clue(index: int) -> bool:
	if not can_discover_side(index) or next_camp or current.night or current.ended or failed:
		return false
	var at_clue: bool = world.walker.global_position.distance_to(side_clue_target(index)) < 4.
	if current.field_point(world.walker.global_position).length() > HEARTH_REACH and not at_clue:
		return false
	_record_side_clue(index)
	return true

func ask_outpost_guide() -> bool:
	var index := Sites.index_of("wood_outpost")
	if not can_discover_side(index) or current.night or current.ended or failed:
		return false
	var feet: Vector3 = world.walker.global_position
	var speaker: Node3D = world.living_world.outpost_guide_anchor(Vector2(feet.x, feet.z))
	if not is_instance_valid(speaker):
		return false
	if not show_npc_dialog("受困守夜学徒", "「顺着驿营北边的旧路走，看见林子里的圆塔了吗？我师父守的就是那座烽火台。」学徒在你的地图上标出了旧烽火台。", speaker):
		return false
	world.walker.reach_for(speaker.global_position)
	_record_side_clue(index)
	return true

func _record_side_clue(index: int) -> void:
	# Reading a route marker is a physical interaction, whether the clue is found
	# in the landscape or recalled beside the campfire.
	var clue_target := side_clue_target(index)
	var action_target := clue_target if world.walker.global_position.distance_to(clue_target) < 4.0 else current.floor_at(Vector2.ZERO, 0.7)
	world.walker.reach_for(action_target)
	side_spent.append(index)
	mark_hint_used("side_clue")
	_refresh_map_access()
	Checkpoint.write(self, "march" if next_camp else "day")
	quest_notice("side/%d" % index, "支线线索已记录 · " + str(Sites.SIDE_CLUES[index][2]), str(Sites.SIDE_CLUES[index][3]), true)

func hard_available(index: int) -> bool:
	return is_site_unlocked(index) and legacy.challenges.has(Sites.CAMPS[index].id)

func cycle_complete() -> bool:
	return cleared_sites.has(Sites.CAMPS[Sites.MAIN_COUNT - 1].id)

func _can_choose_camp() -> bool:
	return is_instance_valid(current) and not restoring and not survey and not failed and not finished and not walking_to_stele \
			and not next_camp and not current.night and not current.ended \
			and retreat_left <= 0. and dawn_left <= 0. and not modal_open()

func safe_camp_stand(field: Field) -> Vector3:
	if field.manifest.has("safe_stand"):
		return field.floor_at(field.to_field(field.manifest.safe_stand), .11)
	var dir := Vector2(-0.74, 0.67).normalized()
	return field.floor_at(dir * (CAMP_STAND_OFFSET_M * Field.UNITS), .11)

func campaign_spawn_world() -> Vector3:
	var xz := Layout.pixels_to_world(CAMPAIGN_SPAWN_PX)
	return Vector3(xz.x, preload("res://scripts/valley/ValleyRelief.gd").height_at(xz) + .11, xz.y)

func place_at_campaign_spawn() -> void:
	world.walker.place_at(CAMPAIGN_SPAWN_PX)
	if not encounters.is_empty() and is_instance_valid(encounters[0]):
		world.walker.face_point(encounters[0].floor_at(Vector2.ZERO, .11))

func place_at_camp_spawn(index: int) -> void:
	if index == 0:
		place_at_campaign_spawn()
		return
	if index >= 0 and index < encounters.size() and is_instance_valid(encounters[index]):
		world.walker.place_at_world(safe_camp_stand(encounters[index]))
		world.walker.face_point(encounters[index].floor_at(Vector2.ZERO, .11))

func hint_for(cat: String, full_text: String, short_text: String) -> String:
	if guide.seen("used/" + cat) or ((active > 0 or chapter > 0) and cat in ["pickup", "hearth_night"]):
		return short_text
	return full_text

func mark_hint_used(cat: String) -> void:
	if cat.is_empty() or guide.campaign == null:
		return
	if not guide.seen("used/" + cat):
		guide.remember("used/" + cat)
		next_hud_tick = 0.0

func _play_teleport_fx(pos: Vector3) -> void:
	if not is_instance_valid(world):
		return
	var fx := Node3D.new()
	fx.position = pos
	world.add_child(fx)
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.55
	rm.outer_radius = 0.72
	rm.rings = 24
	rm.ring_segments = 8
	ring.mesh = rm
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color("#ffe07d", 0.92)
	ring.material_override = rmat
	ring.position.y = 0.14
	fx.add_child(ring)
	var pillar := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.42
	pm.bottom_radius = 0.62
	pm.height = 3.2
	pm.radial_segments = 16
	pillar.mesh = pm
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pmat.albedo_color = Color("#ffd56b", 0.48)
	pillar.material_override = pmat
	pillar.position.y = 1.6
	fx.add_child(pillar)
	var light := OmniLight3D.new()
	light.light_color = Color("#ffd97a")
	light.light_energy = 4.2
	light.omni_range = 8.5
	light.position.y = 1.2
	fx.add_child(light)
	var tw := fx.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(2.8, 1.0, 2.8), 0.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(rmat, "albedo_color:a", 0.0, 0.46)
	tw.tween_property(pillar, "scale", Vector3(1.55, 1.35, 1.55), 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pmat, "albedo_color:a", 0.0, 0.44)
	tw.tween_property(light, "light_energy", 0.0, 0.46)
	tw.chain().tween_callback(fx.queue_free)

func _teleport_to_world_point(xz: Vector2) -> bool:
	if not cleared_sites.has("charcoal_kilns"):
		return false
	if not _can_choose_camp() or not is_instance_valid(world) or not is_instance_valid(world.trail_guide):
		return false
	if not world.trail_guide.point_unlocked(xz):
		return false
	# Using the newly introduced free teleport is an intentional detour from
	# the automatic move to camp four.  The player can still select that camp
	# from the atlas whenever they are ready to continue.
	_pending_third_clear_march = -1
	var relief = preload("res://scripts/valley/ValleyRelief.gd")
	var dest := Vector3(xz.x, relief.height_at(xz) + 0.14, xz.y)
	world.set_atlas_open(false, false)
	world.walker.place_at_world(dest)
	world.focus = world.walker.position
	world.update_camera(1.0)
	if is_instance_valid(ghost_companion) and legacy.ghost_companion:
		ghost_companion.snap_to_walker(world.walker)
	_recognize_nearby_camp()
	_play_teleport_fx(dest)
	if is_instance_valid(current):
		current.play_cue("fuel")
	announce("✦ 已传送至指定位置")
	next_hud_tick = 0.0
	return true

func travel_to_site(index: int, hard := false) -> bool:
	if not is_site_unlocked(index) or not _can_choose_camp():
		return false
	_pending_third_clear_march = -1
	if hard and not hard_available(index):
		return false
	hard_mode = hard
	extreme_mode = hard and is_instance_valid(world) and is_instance_valid(world.trail_guide) and world.trail_guide.difficulty_tier == 2
	world.walker.place_at_world(safe_camp_stand(encounters[index]))
	world.focus = world.walker.position
	world.update_camera(1.0)
	select_site(index)
	world.set_atlas_open(false,false)
	return true

func _recognize_nearby_camp() -> void:
	if not _can_choose_camp() or world.in_overview:
		return
	var feet: Vector3 = world.walker.global_position
	if current.field_point(feet).length_squared() <= HEARTH_REACH ** 2:
		return
	for index in encounters.size():
		if index != active and is_site_unlocked(index) and encounters[index].field_point(feet).length_squared() <= HEARTH_REACH ** 2:
			hard_mode = false
			extreme_mode = false
			select_site(index)
			return

# Must stay synchronous when budget is null; live callers do not await it.
func select_site(index: int, march := false, budget: BuildBudget = null) -> void:
	if march and index == active + 1 and active == Sites.index_of("charcoal_kilns") and cleared_sites.has("charcoal_kilns") \
			and not guide.seen("tip/atlas_double_click_teleport"):
		# Unlock the next camp before the optional detour.  This keeps the
		# campaign selectable if the player uses free travel from the tutorial.
		chapter = maxi(chapter, index)
		_refresh_map_access()
		if _offer_teleport_tip():
			_pending_third_clear_march = index
			Checkpoint.write(self, "day")
			return
	cancel_pointer_charge()
	if build_mode: _set_build_mode(false, true)
	if next_camp: escort.stop(world.walker)
	world.walker.figure.pickup_left = 0.0
	var previous := active
	if previous != index:
		_clear_announcements()
		if is_instance_valid(tip_overlay) and not tip_overlay_id.is_empty():
			dismiss_tip_card()
	active = index
	current = encounters[index]
	legacy.camp_id = current.manifest.id
	current.combat.set_vitality_rank(legacy.strength("vitality"))
	next_camp = march
	night_number = 1
	current.ended = false
	current.player = current.field_point(world.walker.global_position)
	var camp_light: OmniLight3D = works[index].camp_glow
	if BUILT_IN_HEARTHS.has(current.manifest.id):
		camp_light = world.scenery.get_node("CampHearths").fires[BUILT_IN_HEARTHS[current.manifest.id]]
	await lighting.bind(current, budget, camp_light)
	world.trail_guide.set_destination(index)
	next_hud_tick = 0.
	_apply_camp_state(previous)
	_ensure_camp_baseline_supplies(index)
	if march:
		world.walker.reading_atlas = false
		world.walker.velocity = Vector3.ZERO
		var prev_center := Vector2.INF
		var prev_ring_radius := 0.0
		if previous >= 0 and previous < encounters.size():
			var prev_field: Field = encounters[previous]
			var has_ring := false
			var max_r := 0.0
			for ri in prev_field.ring_slot_indices:
				if prev_field.combat.towers[ri].level > 0 and prev_field.combat.towers[ri].health > 0.0:
					has_ring = true
					max_r = maxf(max_r, prev_field.slot_points[ri].length() / Field.UNITS)
			if has_ring:
				prev_center = prev_field.xz_origin
				prev_ring_radius = maxf(2.4, max_r + 0.35)
		escort.start(world.walker,world.trail_guide,current.floor_at(Vector2.ZERO),active,prev_center,prev_ring_radius)
		march_save_left = 4.
		_apply_camp_state(active)
		_refresh_map_access()
		Checkpoint.write(self,"march")
	else:
		_arrive()

func _finish_march_at_fire() -> void:
	world.walker.place_at_world(safe_camp_stand(current))
	world.walker.face_point(current.floor_at(Vector2.ZERO))
	sync_ghost_companion(true)
	world.focus = world.walker.global_position
	world.update_camera(1.)
	_arrive()

func _arrive() -> void:
	var marched := next_camp
	if marched:
		escort.stop(world.walker)
		next_camp = false
		if active < Sites.MAIN_COUNT: chapter = maxi(chapter,active)
		if chapter >= 4: legacy.finale_unlocked = true
		current.player = current.field_point(world.walker.global_position)
	var first_visit := active not in visited_camps
	if first_visit:
		visited_camps.append(active)
		current.lantern_on = false
		current.combat.player_hp = current.combat.player_hp_max
		current.fire_hp = 100.
		current.oil = 100.
	if not survey:
		legacy.explored[current.manifest.id] = true
		_refresh_map_access()
	_apply_camp_state(active)
	current.prepare_sign(1)
	Checkpoint.write(self,"day")
	if marched and not restoring:
		current.play_cue("burn")
		notice("营火已点亮", current.manifest.title, "", 3)
		if not guide.seen("tip/atlas_double_click_teleport"):
			show_catalog_tip("atlas_travel")
	elif not restoring and (active != 0 or not first_visit): announce("已抵达" + str(current.manifest.title))
	if not restoring and not survey: _offer_supply_run()

func _on_watcher_injured(field: Field) -> void:
	if field == current:
		world.walker.climbing.release()
		world.walker.figure.flash_injury()
		field.play_cue("player_hurt")

func cancel_pointer_charge() -> void:
	_end_cooking()
	_end_relic_holds(false)
	work_site = -1
	held_attack = 0
	held_interact = 0
	if is_instance_valid(current):
		current.combat.cancel_charge()

func step(delta: float) -> void:
	if notice_left > 0.:
		notice_left = maxf(0., notice_left - delta)
		if notice_left == 0.:
			chronicle.bulletin.hide()
	notification_time = maxf(0., notification_time - delta)
	if walking_to_stele:
		_follow_during_travel(delta)
		if escort.advance(world.walker, delta) or escort.is_stalled(world.walker.global_position, delta):
			_show_stele_ending()
		else:
			march_save_left -= delta
			if march_save_left <= 0.:
				march_save_left = 4.
				Checkpoint.write(self, "stele_walk")
		return
	if finished or is_instance_valid(ending):
		return
	if survey:
		return
	if active == 0 and not restoring and not current.night and not current.ended:
		current.navigation.warm_walkability(Field.Combat.Enemy.INFANTRY_RADIUS)
	if _pending_third_clear_march >= 0 and not world.in_overview and not modal_open():
		var destination := _pending_third_clear_march
		_pending_third_clear_march = -1
		select_site(destination, true)
		return
	_locked_tip_cd = maxf(0.0, _locked_tip_cd - delta)
	lesson_beat_left = maxf(0., lesson_beat_left - delta)
	if not current.ended and not next_camp and lesson_beat_left <= 0. and legacy.can_train() and not modal_open() and not world.in_overview and not failed and not finished:
		open_training()
	var reading: bool = world.in_overview or modal_open()
	if reading or failed or finished or current.ended or current.night or next_camp:
		_end_cooking()
		_end_relic_holds(false)
		if build_mode and not is_instance_valid(tip_overlay):
			_set_build_mode(false, true)
	world.walker.reading_atlas = reading or failed or finished or current.ended
	if retreat_left > 0.:
		if not reading:
			retreat_left = maxf(0., retreat_left - delta)
			if retreat_left == 0.:
				_finish_retreat()
	elif dawn_left > 0.:
		if not reading:
			dawn_left = maxf(0.,dawn_left-delta)
			if dawn_left == 0.:
				_reward_night(current)
				if walking_to_stele: return
	elif next_camp and not reading:
		_follow_during_travel(delta)
		current.player = current.field_point(world.walker.global_position)
		if escort.advance(world.walker,delta):
			_arrive()
		elif escort.is_stalled(world.walker.global_position, delta):
			_finish_march_at_fire()
		else:
			march_save_left -= delta
			if march_save_left <= 0.:
				march_save_left = 4.
				Checkpoint.write(self,"march")
	elif not reading and not failed and not finished:
		if not current.night and not current.ended:
			_recognize_nearby_camp()
		sync_aim_to_facing()
		if not current.night and not current.ended:
			_step_giant_lantern_pois(delta)
		var modifiers: Dictionary = OathDatabase.player_modifiers(run.oaths,current.player.length(),current.fire_hp)
		world.walker.speed_multiplier = (float(modifiers.move) * (1.0 + legacy.stat_bonus_move_speed()) * current.pace_factor(current.player)
			* current.combat.player_move_factor())
		world.walker.allow_sprint = not current.night
		world.giant_relics.step_drums(current.night, delta)
		current.tick_combat_arts(delta)
		current.step_guard(delta)
		if current.night and not current.ended:
			_step_auto_attack(delta)
			_low_fire_warn_cd = maxf(0.0, _low_fire_warn_cd - delta)
			_low_oil_warn_cd = maxf(0.0, _low_oil_warn_cd - delta)
			if _fire_warning_active() and _low_fire_warn_cd <= 0.0:
				var critical: bool = current.fire_hp <= Chronicle.CAMPFIRE_CRIT_HP
				_low_fire_warn_cd = 6.0 if critical else 10.0
				current.play_cue("alarm")
			elif current.fire_hp > Chronicle.CAMPFIRE_LOW_HP:
				_low_fire_warn_cd = 0.0
			if current.lantern_on and current.oil <= 25.0 and _low_oil_warn_cd <= 0.0:
				_low_oil_warn_cd = 16.0
				notice("提灯灯油将尽", "提灯灯油仅剩 %d/100（灯灭将无法照出影潜者），回营火旁按 O 补油。" % ceili(current.oil), "", 3, "low_oil_warn")
			elif current.oil > 38.0:
				_low_oil_warn_cd = 0.0
		if is_instance_valid(ghost_companion):
			sync_ghost_companion(false)
			if ghost_companion.visible:
				if legacy.ghost_companion:
					ghost_companion.step(delta, world.walker, current, legacy.stat_bonus_ghost_damage())
				else:
					ghost_companion.step_perch(delta, _ghost_perch_pos(), world.walker)
	if not reading and not failed and not finished and not current.ended and not next_camp:
		if world.living_world != null:
			var lw_pos: Vector3 = world.walker.global_position if _pos_unlocked(world.walker.global_position) else Vector3(99999.0, 0.0, 99999.0)
			world.living_world.step(delta, lw_pos, current.lantern_on, Input.is_key_pressed(KEY_SHIFT), current.night, self, world.walker.global_position)
			if world.living_world.consume_dirty():
				var lm: Array[Dictionary] = world.living_world.map_markers()
				world.minimap.set_living_pois(lm)
				world.trail_guide.set_living_pois(lm)
		if not current.night and not current.ended and not next_camp:
			if is_instance_valid(world.trail_guide):
				var walk_reg: int = world.trail_guide.region_at(Vector2(world.walker.global_position.x, world.walker.global_position.z))
				if walk_reg >= Sites.MAIN_COUNT and can_discover_side(walk_reg) and walk_reg not in world.trail_guide.open_ground:
					_record_side_clue(walk_reg)
			var now_locked: bool = not _pos_unlocked(world.walker.global_position)
			if now_locked and not _in_locked_zone and _locked_tip_cd <= 0.0:
				_locked_tip_cd = 4.5
				if active == 0 and chapter == 0 and not guide.seen("tip/locked_zone"):
					show_catalog_tip("locked_zone")
				else:
					var lock_info := _region_lock_info(world.walker.global_position)
					notice("未解锁区 · %s" % lock_info.title, lock_info.reason, "", 2, "locked_zone")
			_in_locked_zone = now_locked
		else:
			_in_locked_zone = false
		run_elapsed += delta
	_step_work(delta,reading)
	if not reading:
		if tracked_time > 0.:
			tracked_time = maxf(0.,tracked_time-delta)
			if tracked_time <= 0.:
				_clear_tracked_material()
	_sync_live_loot_markers()
	next_hud_tick -= delta
	if next_hud_tick <= 0.:
		next_hud_tick = .10
		_prune_tracked_materials()
		guide.update_route()
		guide.check_field()
		works[active].sync()
		_apply_camp_state(active)
		for i in range(Sites.MAIN_COUNT,works.size()):
			works[i].side_mark.show_at(false, false)
		audio.update_atmosphere(current.night,current.hazards.weather_left > 0. or current.night and current.biome == 3,
			current.elite and current.night,current.fire_hp / 100.,reading or failed or finished)
		_refresh_hud()

func present(delta: float) -> void:
	if is_instance_valid(current) and is_instance_valid(audio.ambience):
		var play_music: bool = not (world.startup_loading or world.prologue_open or failed or finished
				or walking_to_stele or is_instance_valid(ending) or is_instance_valid(ending_score.player))
		var night_music := current.night or retreat_left > 0. or is_instance_valid(forge)
		field_score.mix_field(delta, night_music, play_music, world.in_overview or modal_open())
	chronicle.visible = not survey and not world.in_overview and not modal_open()
	if not world.in_overview:
		if not modal_open() and not failed and not finished and not walking_to_stele:
			sync_aim_to_facing()
			if is_instance_valid(current) and not current.night and not current.ended and not next_camp and active >= 0 and active < works.size():
				if build_mode:
					var hover_idx := keyboard_build_slot if keyboard_build_slot >= 0 else _ring_slot_under_mouse(get_viewport().get_mouse_position())
					var can_afford: bool = true
					if hover_idx >= 0:
						can_afford = bool(current.combat.tower_sys.affordable(_work_cost(hover_idx)))
					works[active].set_build_hover(hover_idx, can_afford)
				elif work_site < 0 and _active_relic_poi() < 0 and current.player.length() <= 22.0 * Field.UNITS:
					var hover_idx := _ring_slot_under_mouse(get_viewport().get_mouse_position(), true, false)
					var can_afford: bool = true
					if hover_idx >= 0:
						can_afford = bool(current.combat.tower_sys.affordable(_work_cost(hover_idx)))
					works[active].set_build_hover(hover_idx, can_afford)
				else:
					works[active].set_build_hover(-1, true)
		var bosses: Array = []
		if current.night and not current.ended:
			for foe in current.combat.enemies:
				if not foe.removed and foe.is_boss:
					bosses.append(foe)
		var boss = bosses.front() if not bosses.is_empty() else null
		if is_instance_valid(world.minimap):
			var enemy_marks: Array[Vector2] = []
			var boss_marks: Array[Vector2] = []
			if current.night and not current.ended:
				for foe in current.combat.enemies:
					if foe.removed:
						continue
					var foe_world := current.xz_origin + foe.position / current.UNITS
					if foe.is_boss:
						boss_marks.append(foe_world)
					else:
						enemy_marks.append(foe_world)
			world.minimap.set_night_enemies(enemy_marks, current.night and not current.ended)
			world.minimap.set_boss_worlds(boss_marks)
		_sync_campfire_overhead(delta)
		chronicle.sync_world_chips(world.guide_camera, world.walker.global_position)
		chronicle.sync_work_e_badges(world.guide_camera, _collect_work_e_positions())
		var auto_night: bool = not modal_open() and current.night and not current.ended and not failed and not finished and not next_camp
		var has_foes: bool = auto_night and current.combat.count_enemies() > 0
		var choice_done: bool = _auto_attack_prompt_done()
		if auto_night and has_foes and not guide.seen("used/auto_attack_shown"):
			mark_hint_used("auto_attack_shown")
			if not choice_done and legacy.auto_attack:
				legacy.auto_attack = false
		chronicle.sync_auto_attack_follow(world.guide_camera, world.walker.global_position, auto_night, has_foes, choice_done, legacy.auto_attack, elapsed_day_number() == 1)
		lighting.step(delta)
	else:
		chronicle.sync_campfire_overhead(world.guide_camera, Vector3.ZERO, 0.0, false, false, 0.0)
		chronicle.clear_world_chips(true)
		chronicle.sync_auto_attack_follow(world.guide_camera, world.walker.global_position, false, false, true, legacy.auto_attack, false)
		world.walker.figure.present_pose(delta)
	chronicle.advance_prompt_fades(delta)

func collect(index: int) -> bool:
	if index < 0 or index >= field_supplies.size() or current.ended:
		return false
	var pickup := _supply_at(index)
	if absf(world.walker.global_position.y - pickup.node.global_position.y) > 1.8:
		return false
	if not _supply_ready(pickup) or _pickup_distance_sq(pickup)>(HAND_REACH/Field.UNITS) ** 2:
		return false
	var first_fence: bool = current.manifest.id == "fallen_king" and run.cycle == 1 and current.combat.towers[0].level == 0
	var fence_price: int = current.combat.tower_sys.cost("barricade",1,0).y if first_fence else 0
	var bone_before: int = run.bone
	world.walker.reach_for(pickup.node.global_position)
	pickup.available = false
	pickup.node.hide()
	_refresh_map_access()
	var bonus: bool = not pickup.loose and "残薪灰钵" in run.relics
	var embers: int = pickup.embers + (4 if bonus else 0)
	var bones: int = pickup.bone + (3 if bonus else 0)
	run.gain_materials(embers, bones)
	if bones == 0 and embers == 0: current.play_cue("pickup")
	var receipt := PackedStringArray()
	if not pickup.loose:
		gear[str(pickup.camp)+"/"+pickup.name] = true
	var gained_potion := false
	if not pickup.loose:
		if run.potions < RunState.MAX_POTIONS:
			run.potions += 1
			gained_potion = true
	else:
		_wild_potion_counter += 1
		if _wild_potion_counter % 2 == 0 and run.potions < RunState.MAX_POTIONS:
			run.potions += 1
			gained_potion = true
	if gained_potion:
		receipt.append("获得疗伤药")
	if first_fence and run.bone >= fence_price and (pickup.loose or bone_before < fence_price):
		receipt.append("按 T 进入建造，用方向键选择西侧围栏，Enter 放置")
	guide.update_route()
	mark_hint_used("pickup")
	notice("已拾取物资" if pickup.loose else "已拾取%s" % pickup.name, "\n".join(receipt), "", 0, "pickup")
	if gained_potion and active == 0 and chapter == 0:
		show_once_tip("first_potion_pickup", "获得疗伤药水",
			"你在补给中拾取了「疗伤药水」（最多随身携带 3 瓶）。\n夜晚守夜血量危急时，按 [Q] 键或点击右下角药水按钮，可立刻回复约 40% 最大生命（冷却 5 秒）。\n继续探索营地补给堆与野外物资可补充药水。")
	if not tracked_kind.is_empty():
		_refresh_tracked_markers()
	else:
		_prune_tracked_materials()
	_offer_supply_run()
	if next_camp: Checkpoint.write(self, "march")
	return true

func _offer_supply_run() -> void:
	if active < 2 or current.night or next_camp: return
	var needed := Vector2i.ZERO
	for i in current.slot_points.size():
		var slot = current.combat.towers[i]
		var kind: String = current.support_kind[i]
		var level: int = slot.level
		if level == 0 or slot.health <= 0.:
			needed += current.combat.tower_sys.cost(kind,1,i)
			if level == 0: level = int(run.blueprints.get(kind,1))
		for target in range(level+1,4):
			needed += current.combat.tower_sys.cost(kind,target,i)
	var shortage := (needed - Vector2i(run.embers,run.bone)).max(Vector2i.ZERO)
	if shortage == Vector2i.ZERO: return
	for pickup in works[active].caches:
		if not pickup.available or pickup.get("watch",night_number) != night_number: continue
		var pos: Vector3 = pickup.node.global_position
		if world.trail_guide.point_unlocked(Vector2(pos.x,pos.z)): return
	for pickup in wild_supplies:
		if not pickup.available: continue
		var pos: Vector3 = pickup.node.global_position
		if world.trail_guide.region_at(Vector2(pos.x,pos.z)) == active: return
	var previous: int = Sites.SIDE_CLUES[active][0] if Sites.SIDE_CLUES.has(active) else active - 1
	if not cleared_sites.has(Sites.CAMPS[previous].id): return
	notice("本地物资已收齐","重返「%s」或探索隐藏支线可收集特殊材料（换肤/永久属性/隐藏叙事）与补给。按 M 打开地图即可前往。" % [
		Sites.CAMPS[previous].title],"",3,"supply_run")

func repair_installation(index: int) -> bool:
	if current.night or next_camp or current.player.distance_to(current.slot_points[index])>HAND_REACH:
		return false
	var spec: Array = current.manifest.sites[index]
	var slot = current.combat.towers[index]
	if index in current.ring_slot_indices and (slot.level == 0 or slot.health <= 0.):
		return false
	if slot.level > 0 and slot.health <= 0.:
		var price: Vector2i = current.combat.tower_sys.cost(spec[2],1,index)
		if not current.combat.tower_sys.spend(price):
			return false
		slot.install(spec[2],slot.level,slot.max_health)
		current.play_cue("wall")
		works[active].sync()
		mark_hint_used("fixture_repair")
		interaction_feedback("%s已重新立起" % spec[3])
		return true
	if slot.level > 0:
		return _upgrade_fixture(index)
	if spec[6] != "" and not has_part(spec[6]):
		announce("缺少 " + spec[6] + " · 在营地附近的废弃物资里找")
		return false
	var made: bool = current.combat.build(index,spec[2])
	if made:
		mark_hint_used("fixture_repair")
		if pending_shield_rivet and spec[2] == "barricade":
			slot.max_health *= 1.25
			slot.health = slot.max_health
			pending_shield_rivet = false
			interaction_feedback("已由巨盾铆钉加固", "%s 耐久 +25%%" % str(spec[3]))
		works[active].sync()
		guide.repaired(index)
	return made

func has_part(part: String) -> bool:
	return gear.get(current.manifest.id+"/"+part,false)

func _near_fixture() -> int:
	var best := HAND_REACH * HAND_REACH
	var chosen := -1
	for i in current.slot_points.size():
		if i < current.manifest.sites.size() and str(current.manifest.sites[i][4]) == "ring_gate":
			var slot = current.combat.towers[i]
			if slot.level == 0 and not build_mode and not (current.night and slot.is_destroyed()):
				continue
		var d_sq: float = current.player.distance_squared_to(current.slot_points[i])
		if d_sq < best:
			best = d_sq
			chosen = i
	return chosen

func _set_build_mode(enabled: bool, silent := false) -> void:
	if enabled: _recognize_nearby_camp()
	var target: bool = enabled and _can_choose_camp() and not world.in_overview and not current.ring_slot_indices.is_empty()
	if target == build_mode:
		return
	build_mode = target
	first_build_session = build_mode and not guide.seen("used/hearth_build") and not guide.seen("tip/build_mode")
	keyboard_build_slot = -1
	if build_mode:
		mark_hint_used("hearth_build")
		var focused := get_viewport().gui_get_focus_owner()
		if focused: focused.release_focus()
		_cycle_build_slot(1)
		work_site = -1
		_end_cooking()
		_end_relic_holds(false)
	for i in works.size():
		works[i].set_build_mode(build_mode and i == active)
	if active >= 0 and active < works.size():
		_apply_camp_state(active)
	else:
		_sync_focus_markers()
	if not silent and is_instance_valid(current):
		current.play_cue("ui_confirm" if build_mode else "ui_back")
		if first_build_session:
			show_catalog_tip("build_mode")
	next_hud_tick = 0.0

func _ring_build_instruction() -> String:
	var mx: Vector2i = current.ring_maxed_count()
	if current.ring_fully_upgraded():
		return "整圈围栏已全部满级（%d/%d 段）" % [mx.x, mx.y]
	if _uses_e_construction_prompt():
		return "E"
	return "逐边建造/升级：← → 切段 · Enter 或左键操作当前段（满级 %d/%d 段）" % [mx.x, mx.y]

# The first two camps teach mouse/Enter construction. From camp three onward,
# the on-screen guidance foregrounds E while legacy alternate inputs remain available.
func _uses_e_construction_prompt() -> bool:
	return active >= 2

func _slot_can_e_work(index: int) -> bool:
	if current == null or index < 0 or index >= current.manifest.sites.size():
		return false
	var slot = current.combat.towers[index]
	var tower = current.combat.tower_sys
	if current.night:
		var w: StringName = tower.night_work(index)
		return w != &"" and tower.affordable(_work_cost(index))
	if slot.level >= tower.MAX_LEVEL and slot.health > 0.0:
		return false
	var spec: Array = current.manifest.sites[index]
	if slot.level == 0 and str(spec[6]) != "" and not has_part(str(spec[6])):
		return false
	var price := _work_cost(index)
	var avail := Vector2i(run.embers, maxi(0, run.bone - _first_watch_bone_reserve(index)))
	return price.x <= avail.x and price.y <= avail.y

func _collect_work_e_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if modal_open() or next_camp or failed or finished or walking_to_stele or work_site >= 0 or current == null:
		return pts
	if active < 0 or active >= works.size():
		return pts
	if not _uses_e_construction_prompt():
		return pts
	var site_nodes: Array = works[active].sites
	if build_mode:
		for idx: int in current.ring_slot_indices:
			if idx >= 0 and idx < site_nodes.size() and _slot_can_e_work(idx):
				pts.append(site_nodes[idx].anchor.global_position + Vector3.UP * 1.12)
		return pts
	var fixture := _near_fixture()
	if fixture >= 0 and fixture < site_nodes.size():
		var is_ring: bool = str(current.manifest.sites[fixture][4]) == "ring_gate"
		var slot = current.combat.towers[fixture]
		var skip_unbuilt_ring: bool = is_ring and not current.night and (slot.level == 0 or slot.health <= 0.0)
		if not skip_unbuilt_ring and _slot_can_e_work(fixture):
			pts.append(site_nodes[fixture].anchor.global_position + Vector3.UP * 1.15)
	return pts

func _cycle_build_slot(direction: int) -> void:
	var slots := current.ring_slot_indices
	var start := slots.find(keyboard_build_slot)
	if start < 0 and direction < 0: start = 0
	keyboard_build_slot = -1
	for step in range(1, slots.size() + 1):
		var index: int = slots[posmod(start + step * direction, slots.size())]
		var slot = current.combat.towers[index]
		if slot.level < TowerSystem.MAX_LEVEL or (slot.health <= 0.0 and slot.will_time <= 0.0):
			keyboard_build_slot = index
			break

func _ring_slot_under_mouse(screen_pos: Vector2, built_only := false, include_maxed := false) -> int:
	if not is_instance_valid(current) or not is_instance_valid(world) or not is_instance_valid(world.guide_camera):
		return -1
	var cam: Camera3D = world.guide_camera
	var ray_orig := cam.project_ray_origin(screen_pos)
	var ray_dir := cam.project_ray_normal(screen_pos)
	var ray_end := ray_orig + ray_dir * cam.far
	var best_idx := -1
	var best_sq := 1.05 ** 2
	for idx: int in current.ring_slot_indices:
		var slot = current.combat.towers[idx]
		var alive: bool = slot.level > 0 and (slot.health > 0.0 or slot.will_time > 0.0)
		if built_only and slot.level == 0:
			continue
		if not include_maxed and slot.level >= TowerSystem.MAX_LEVEL and alive:
			continue
		var site: Dictionary = works[active].sites[idx]
		var pose: Transform3D = site.anchor.global_transform
		var half_span: float = site.rail_span * .5
		var contacts := Geometry3D.get_closest_points_between_segments(ray_orig, ray_end,
			pose * Vector3(-half_span, .65, 0.), pose * Vector3(half_span, .65, 0.))
		var d_sq := contacts[0].distance_squared_to(contacts[1])
		if d_sq < best_sq:
			best_sq = d_sq
			best_idx = idx
	return best_idx

func _try_click_ring_upgrade(screen_pos: Vector2) -> bool:
	if build_mode or not _can_choose_camp() or world.in_overview or work_site >= 0 or _active_relic_poi() >= 0:
		return false
	if _standing_drum(world.walker.global_position) >= 0 or current.player.length() > 22.0 * Field.UNITS:
		return false
	var idx := _ring_slot_under_mouse(screen_pos, true, true)
	if idx < 0:
		return false
	var slot = current.combat.towers[idx]
	var seg_no: int = current.ring_segment_index(idx)
	var mx: Vector2i = current.ring_maxed_count()
	if slot.level >= TowerSystem.MAX_LEVEL and slot.health > 0.0:
		current.play_cue("refused")
		if current.ring_fully_upgraded():
			interaction_feedback("整圈围栏已全部满级 Lv.3（%d/%d 段）" % [mx.x, mx.y])
		else:
			interaction_feedback("本段围栏（第 %d/%d 段）已满级 Lv.3" % [seg_no, mx.y], "整圈满级 %d/%d 段 · 可直接点击其他未满级段升级" % [mx.x, mx.y])
		return true
	var price := _work_cost(idx)
	if not current.combat.tower_sys.affordable(price):
		current.play_cue("refused")
		var lack := maxi(1, price.y - run.bone)
		var next_lv: int = 1 if slot.health <= 0.0 else mini(TowerSystem.MAX_LEVEL, slot.level + 1)
		_track_missing_material("bone", "", price)
		interaction_feedback("建造物资", "第 %d/%d 段升至 Lv.%d 缺 骨材 ×%d" % [seg_no, mx.y, next_lv, lack])
		return true
	world.walker.reach_for(works[active].sites[idx].anchor.global_position)
	if slot.health <= 0.0:
		if not _leaves_first_repair_material(idx, price):
			return true
		if current.combat.tower_sys.spend(price):
			slot.install("barricade", slot.level, slot.max_health)
			current.play_cue("wall")
			works[active].sync()
			mark_hint_used("fixture_repair")
			interaction_feedback("第 %d/%d 段围栏已重新立起" % [seg_no, mx.y])
			next_hud_tick = 0.0
		return true
	if _upgrade_fixture(idx):
		var new_mx: Vector2i = current.ring_maxed_count()
		interaction_feedback("第 %d/%d 段围栏已升至 Lv.%d" % [seg_no, new_mx.y, slot.level], "整圈满级 %d/%d 段 · 可继续点击其他段升级" % [new_mx.x, new_mx.y])
	return true

func _try_place_ring_slot(index: int) -> bool:
	if not build_mode or not _can_choose_camp() or world.in_overview or index not in current.ring_slot_indices:
		return false
	if current.player.length() > 22.0 * Field.UNITS:
		current.play_cue("refused")
		interaction_feedback("靠近营火后可摆放围栏")
		return false
	var slot = current.combat.towers[index]
	if slot.level >= TowerSystem.MAX_LEVEL and slot.health > 0.0:
		return false
	var price := _work_cost(index)
	if not current.combat.tower_sys.affordable(price):
		current.play_cue("refused")
		var lack := maxi(1, price.y - run.bone)
		var marked := _track_missing_material("bone", "", price)
		if marked > 0:
			interaction_feedback("建造物资", "缺 骨材 ×%d · 地图已标白色「骨」菱形（%d处）" % [lack, marked])
		else:
			interaction_feedback("建造物资", "缺 骨材 ×%d · 本区骨材不足，可重打前序营火或支线收集" % lack)
		return false
	world.walker.reach_for(works[active].sites[index].anchor.global_position)
	if slot.level > 0 and slot.health > 0.0:
		return _upgrade_fixture(index)
	if not _leaves_first_repair_material(index, price):
		return false
	var built := false
	if slot.level > 0 and slot.health <= 0.0:
		if current.combat.tower_sys.spend(price):
			slot.install("barricade", slot.level, slot.max_health)
			current.play_cue("wall")
			built = true
	else:
		built = current.combat.build(index, "barricade")
		if built and pending_shield_rivet:
			slot.max_health *= 1.25
			slot.health = slot.max_health
			pending_shield_rivet = false
			interaction_feedback("已由巨盾铆钉加固", "环营围栏耐久 +25%")
	if built:
		works[active].sync()
		guide.repaired(index)
		var prog: Vector2i = current.ring_progress()
		var seg_no: int = current.ring_segment_index(index)
		var detail := "每段围栏需逐边建造与升级 · 如要拾取，请先按 T 退出建造模式。" if first_build_session else ""
		interaction_feedback("已建第 %d/%d 段围栏（全圈已建 %d/%d 段）" % [seg_no, prog.y, prog.x, prog.y], detail)
		next_hud_tick = 0.0
	return built

func _pickup_distance_sq(pickup: Dictionary) -> float:
	var offset: Vector3 = world.walker.global_position-pickup.node.global_position
	return offset.x*offset.x+offset.z*offset.z

func _supply_at(index: int) -> Dictionary:
	return field_supplies[index]

func _supply_ready(pickup: Dictionary) -> bool:
	return (not survey and not failed and not finished and not current.ended and not current.night
		and pickup.available and pickup.get("watch",night_number) == night_number
		and (pickup.has("camp") or _pos_unlocked(pickup.node.global_position)))

func _near_supply() -> int:
	if survey or failed or finished or current.ended or current.night:
		return -1
	var best := (HAND_REACH/Field.UNITS)**2
	var index := -1
	for i in field_supplies.size():
		var supply := _supply_at(i)
		if not supply.available: continue
		var range_sq := _pickup_distance_sq(supply)
		if range_sq < best and absf(world.walker.global_position.y - supply.node.global_position.y) <= 1.8 and _supply_ready(supply):
			best = range_sq
			index = i
	return index

func _pos_unlocked(pos: Vector3) -> bool:
	return survey or not is_instance_valid(world) or not is_instance_valid(world.trail_guide) or world.trail_guide.point_unlocked(Vector2(pos.x, pos.z))

func side_clue_target(index: int) -> Vector3:
	if index == 8:
		for place in world.living_world.actions:
			if place.id == "plt_reef_1": return place.top_pos
	var row: Array = Sites.SIDE_CLUES[index]
	var field := encounters[int(row[0])]
	return field.floor_at(field.to_field(row[1]), .15)

func _near_side() -> int:
	if current.night or current.ended or failed:
		return -1
	var feet: Vector3 = world.walker.global_position
	for index: int in Sites.SIDE_CLUES:
		if can_discover_side(index) and feet.distance_to(side_clue_target(index)) < 4.:
			return index
	return -1

func modal_open() -> bool:
	return is_instance_valid(guide.overlay) or is_instance_valid(training) or is_instance_valid(settings) or is_instance_valid(tip_overlay) or is_instance_valid(discoveries.overlay) or is_instance_valid(forge)

const TIP_CATALOG := [
	["day_prep", "白昼整备", "WASD 自行探索，按 B 抵达营火。移动时按住 Shift 奔跑，夜间按 Shift 冲刺闪避。\n搜集骨材与余烬，按 T 建围栏，长按 E 或右键修工事；第三关起按 E 建造、修缮和升级。回营火旁按 Enter 开始守夜。\n受伤后回到营火旁，稍候就会自动回血。\n按 F 举灯照出影潜者，弩床就能瞄准它。"],
	["build_mode", "围栏建造", "前两关可用鼠标左键，或用 ← → 选位按 Enter 摆放围栏。第三关起用 ← → 切段，按 E 建造或升级。\n拾取物资或互动前，按 T 退出建造。按 Space 翻越围栏。"],
	["night_combat", "守夜难度与战斗", "今夜难度已锁定。白天按 Esc 打开「设置」，即可调整「守夜难度」。\n难度越高，守成获得的余烬和骨材越多。\n\n按 J 或 左键 挥剑（长按蓄力横扫），按 Shift 冲刺闪避，按 F 开关提灯照出暗处敌人。\n营火火势归零即失守；每夜首次倒下若火势不低于 25，会耗火救回半血。晨光会焚尽普通敌人。有首领的夜晚，须击败首领才能破晓。"],
	["low_fire", "营火告急与补给", "火势剩余 20 点或更低时会告警。到营火旁按 I 添火，按 O 补充灯油。\n火势显示在营火正上方。鼠标移到右下角的灯油图标，可查看剩余灯油。"],
	["discovery", "河谷遗迹", "靠近发亮的遗迹残迹时，按 G 可展开调查并择一领取奖励。\n遗迹带来的加成或补给会在本轮远征中持续生效。"],
	["locked_zone", "未解锁区域与快速归营", "此处为未解锁区域，可自由游览河谷风光，但物资与互动需先守住当前营火后开放。\n随时按 B 可一键快速返回当前营火整备。"],
	["atlas_travel", "河谷大地图与多营地", "滚轮缩放、左键拖拽地图；点击已点亮的营火可快速传送，右侧可筛选图标图层。\n白天可在大地图为守过的营地选择困难挑战，赢取更多补给与独特誓言。"],
	["atlas_double_click_teleport", "自由传送已解锁", "已为你打开总图。白天双击地图上已点亮区域的任意地点，即可传送至此。之后可点击右上角小地图，随时打开总图。"],
	["supply_budget", "跨关物资分配提醒", "后续每座营火仍需骨材与余烬修建一阶围栏和核心工事。\n前期营火不必急着全部升至满级，建议优先留足骨材应对下一站，必要时可回访旧营火补给。"],
	["combat_art_1", "习得战技 · 回旋斩", "第 2 关入夜，你领悟了主动战技「回旋斩」。\n\n按 1 键或点击下方战技图标，挥剑 360° 旋身横扫周围一圈敌人，附带灼烧与击退（冷却 6 秒），被围攻时尤为有效。"],
	["combat_art_2", "习得战技 · 跃步裂地斩", "第 3 关入夜，你领悟了主动战技「跃步裂地斩」。\n\n按 2 键或点击下方战技图标，向前跃步高举重剑劈裂地面，对前方重甲敌人与首领造成高额破甲伤害并强力打断（冷却 9 秒）。"],
	["combat_art_3", "习得战技 · 提灯耀闪", "第 5 关入夜，你领悟了主动战技「提灯耀闪」。\n\n按 3 键或点击下方战技图标，高举提灯爆发大范围圣火辉光，立刻照破潜行影怪、震退周身敌群并施加灼烧与减速（冷却 11 秒）。"]
]

func show_catalog_tip(id: String, body_override := "") -> bool:
	for row: Array in TIP_CATALOG:
		if str(row[0]) == id:
			var body := body_override if not body_override.is_empty() else str(row[2])
			if id == "night_combat":
				var difficulty := "简单模式"
				if extreme_mode:
					difficulty = "困难模式"
				elif hard_mode:
					difficulty = "普通模式"
				body = "当前为%s。%s" % [difficulty, body]
			return show_once_tip(id, str(row[1]), body)
	return false

func show_once_tip(id: String, title: String, body: String) -> bool:
	if survey or id.is_empty() or guide.seen("tip/" + id):
		return false
	if is_instance_valid(tip_overlay) and not tip_overlay_id.is_empty():
		if tip_overlay_id == id: return false
		dismiss_tip_card()
	if modal_open():
		return false
	var args := OS.get_cmdline_user_args()
	if (DisplayServer.get_name() == "headless" and "--test-tips" not in args) or "--no-tips" in args:
		guide.remember("tip/" + id)
		return false
	return _open_text_card(id, title, body)

func show_npc_dialog(title: String, body: String, speaker: Node3D, head_height := .25) -> bool:
	if modal_open() or not is_instance_valid(speaker):
		return false
	cancel_pointer_charge()
	var bubble := DialogueBubble.new()
	tip_overlay = bubble
	world.hud.add_child(bubble)
	bubble.begin(world.camera, speaker, head_height, title, body,
		audio.play_cue.bind("dialogue_type"), _advance_npc_dialogue)
	return true

func _advance_npc_dialogue() -> void:
	var bubble := tip_overlay as DialogueBubble
	if is_instance_valid(bubble) and not bubble.reveal_all():
		dismiss_tip_card()

func _open_text_card(id: String, title: String, body: String) -> bool:
	_clear_announcements()
	cancel_pointer_charge()
	var curtain := ColorRect.new()
	curtain.color = Color("#0b0e0cb8")
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	tip_overlay = curtain
	tip_overlay_id = id
	world.hud.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var extent := Vector2(564, 352 if id in ["night_combat", "day_prep"] else 272)
	var panel := Atlas.panel(curtain, Rect2(Vector2.ZERO, extent), Atlas.PANEL, Atlas.EDGE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	Atlas.label(panel, title, Rect2(30, 22, extent.x - 60, 38), 24, Atlas.GOLD, true, true)
	var hint_body := chronicle.InputHints.new()
	panel.add_child(hint_body)
	hint_body.configure(16, Atlas.CREAM)
	hint_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hint_body.position = Vector2(30, 74)
	hint_body.set_hint(body, extent.x - 60)
	Atlas.label(panel, "忘键可随时点右上角「?」或按 Esc 查阅", Rect2(30, extent.y - 52, extent.x - 178, 28), 13, Atlas.MUTED)
	var ok_btn := Atlas.button(panel, "OK", Rect2(extent.x - 134, extent.y - 60, 104, 38), dismiss_tip_card, true, 16)
	ok_btn.grab_focus()
	if is_instance_valid(current):
		current.play_cue("page_turn")
	return true

func dismiss_tip_card() -> void:
	if not is_instance_valid(tip_overlay):
		return
	var done_id := tip_overlay_id
	tip_overlay_id = ""
	tip_overlay.hide()
	tip_overlay.queue_free()
	tip_overlay = null
	if not done_id.is_empty():
		guide.remember("tip/" + done_id)
	if is_instance_valid(current):
		current.play_cue("ui_confirm")
	next_hud_tick = 0.0

func _manual_sheet(id: String, title: String) -> Panel:
	cancel_pointer_charge()
	var turning := is_instance_valid(settings)
	if turning:
		settings.hide()
		settings.queue_free()
	var curtain := ColorRect.new()
	curtain.color = Color("#11130fc9")
	settings = curtain
	manual_page = id
	world.hud.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sheet := Atlas.panel(curtain,Rect2(0,0,1112,684),Atlas.PANEL,Atlas.EDGE)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	Atlas.fill(sheet,Rect2(12,12,1088,660),Color("#1c1915ed"))
	Atlas.fill(sheet,Rect2(207,25,1,634),Atlas.EDGE.darkened(.35))
	Atlas.label(sheet,"守夜手册",Rect2(32,29,160,44),25,Atlas.GOLD,true)
	var sections := [
		["preferences","设置",_open_settings], ["tips","教学回顾",_open_tips_archive],
		["bag","随身行囊",_open_loadout], ["codex","图鉴",_open_codex],
		["journal","巡夜记录",_open_journal]]
	for index in sections.size():
		var nav: Array = sections[index]
		var chosen: bool = nav[0] == id or ((id == "saves" or (id == "confirm" and _confirm_origin == "saves")) and nav[0] == "preferences")
		var button := Atlas.button(sheet,nav[1],Rect2(28,92+index*50,152,38),nav[2],chosen)
		if chosen: button.grab_focus()
	Atlas.fill(sheet,Rect2(28,468,152,1),Atlas.EDGE.darkened(.4))
	var origin := _confirm_origin if id.begins_with("confirm") else id
	if _can_reset_watcher():
		var reset_button := Atlas.button(sheet,"角色复位",Rect2(28,478,152,36),_request_watcher_reset,false,15)
		reset_button.tooltip_text = "卡在模型里时，移到能站稳的位置并继续当前进度"
	var retry_button := Atlas.button(sheet,"退出本夜" if current.night else "重开本关",Rect2(28,522,152,36),_confirm_restart_camp.bind(origin),id == "confirm_camp",15)
	retry_button.disabled = not _can_restart_camp()
	Atlas.button(sheet,"退出游戏",Rect2(28,566,152,36),_confirm_quit_game.bind(origin),id == "confirm_quit",15)
	var resume := Atlas.button(sheet,"继续游戏   Esc",Rect2(28,614,152,36),_close_settings,false,15)
	if not turning: resume.grab_focus()
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = Vector2(210,14)
	panel.size = Vector2(880,650)
	sheet.add_child(panel)
	Atlas.label(panel,title,Rect2(30,17,800,46),29,Atlas.GOLD,true,true)
	if not _returning_manual: current.play_cue("page_turn" if turning else "ui_confirm")
	_returning_manual = false
	return panel

var _returning_manual := false

func _manual_button(panel: Panel, title: String, y: float, callback: Callable, primary := false) -> Button:
	return Atlas.button(panel,title,Rect2(30,y,panel.size.x-60,42),callback,primary,17)

func _open_tips_archive() -> void:
	var panel := _manual_sheet("tips","教学回顾")
	var list := _manual_list(panel, 76.)
	var scroll := list.get_parent() as ScrollContainer
	if scroll:
		scroll.size.y = panel.size.y - 76.0 - 80.0
	for row: Array in TIP_CATALOG:
		var seen_flag := guide.seen("tip/" + str(row[0]))
		var head := "%s　[%s]" % [str(row[1]), "已学" if seen_flag else "待触发"]
		_book_line(list, head, true)
		var hints := chronicle.InputHints.new()
		hints.configure(15, Atlas.CREAM)
		hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		hints.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hints.custom_minimum_size.x = 780.0
		hints.set_hint(str(row[2]), 780.0)
		list.add_child(hints)
	_book_line(list, "营火补给与手动存档", true)
	var camp_hints := chronicle.InputHints.new()
	camp_hints.configure(15, Atlas.CREAM)
	camp_hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	camp_hints.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camp_hints.custom_minimum_size.x = 780.0
	camp_hints.set_hint("白天在营火旁可打开设置保存游戏。按 I 添火、按 O 补灯油；悬停界面图标可随时查看数值与含义。", 780.0)
	list.add_child(camp_hints)
	_book_line(list, "交互极简提示规则", true)
	var rule_hints := chronicle.InputHints.new()
	rule_hints.configure(15, Atlas.CREAM)
	rule_hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rule_hints.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule_hints.custom_minimum_size.x = 780.0
	rule_hints.set_hint("同类交互首次会在物品旁浮现完整说明，操作一次后仅保留单个键帽或鼠标图标，减少画面干扰。", 780.0)
	list.add_child(rule_hints)
	Atlas.fill(panel, Rect2(30, panel.size.y - 72, panel.size.x - 60, 1), Atlas.EDGE.darkened(.4))
	var reset_btn := Atlas.button(panel, "重新显示完整交互与教学提示", Rect2(30, panel.size.y - 58, 300, 40), func():
		var keys_to_clear: Array[String] = []
		for k: String in legacy.journal.keys():
			if k.begins_with("tip/") or k.begins_with("used/"):
				keys_to_clear.append(k)
		for k in keys_to_clear:
			legacy.journal.erase(k)
		tips_shown.clear()
		legacy.save()
		next_hud_tick = 0.0
		announce("已恢复全部教学卡与完整交互提示")
		_open_tips_archive(), false, 15)
	reset_btn.tooltip_text = "下次遇到同类交互与教学节点时将再次显示完整提示"

func can_change_difficulty() -> bool:
	return is_instance_valid(current) and not current.night and not current.ended and not failed and not finished

func request_difficulty(tier: int) -> bool:
	if not can_change_difficulty():
		return false
	world.trail_guide.set_difficulty_tier(tier)
	hard_mode = tier >= 1
	extreme_mode = tier == 2
	return true

func _open_settings() -> void:
	var panel := _manual_sheet("preferences","设置")
	# Prominent top bar: 3-tier Watch Difficulty selector (Normal / Hard / Extreme)
	var diff_bar := Atlas.panel(panel, Rect2(30, 62, 820, 62), Color("#171410e8"), Atlas.GOLD)
	Atlas.label(diff_bar, "守夜难度", Rect2(16, 8, 96, 26), 17, Atlas.GOLD, true, true)
	var cur_tier: int = world.trail_guide.difficulty_tier if is_instance_valid(world) and is_instance_valid(world.trail_guide) else 0
	var tier_specs := [
		[0, "简单", "标准敌潮与完整守夜 · 需修筑围栏与工事御敌"],
		[1, "普通", "强化精英混编 + 普通专属首领 · 高压攻势，余烬与骨材加成"],
		[2, "困难", "永夜词缀狂潮 + 全关狂化首领 · 极限挑战，解锁专属皮肤与秘录"],
	]
	var description := str(tier_specs[cur_tier][2]) if can_change_difficulty() else "当前难度已锁定，白天可调整。"
	Atlas.label(diff_bar, description, Rect2(16, 36, 788, 22), 13, Atlas.CREAM)
	for ti in tier_specs.size():
		var t_id: int = int(tier_specs[ti][0])
		var t_name: String = str(tier_specs[ti][1])
		var active_t := (t_id == cur_tier)
		var btn := Atlas.button(diff_bar, ("★ " if active_t else "") + t_name, Rect2(118 + ti * 116, 6, 106, 28), func():
			if not request_difficulty(t_id): return
			current.play_cue("ui_confirm")
			announce("守夜难度已切换为【%s】" % t_name)
			_open_settings(), active_t, 14)
		btn.disabled = not can_change_difficulty()
		if t_id == 2 and active_t:
			btn.add_theme_color_override("font_color", Color("#ff8a70"))
	var channels := [["背景音乐","music",legacy.music_volume],["环境音","ambience",run.ambience_volume],["战斗音效","sfx",run.sfx_volume]]
	for i in channels.size():
		var channel: Array = channels[i]
		var slider := Atlas.volume_slider(panel,channel[0],channel[1],channel[2],Vector2(30+i*282,136))
		if channel[1] == "music":
			slider.name = "BackgroundMusic"
			var initial := legacy.music_volume
			slider.value_changed.connect(func(percent: float): legacy.music_volume = percent / 100.0)
			slider.tree_exiting.connect(func():
				if not is_equal_approx(initial, legacy.music_volume): legacy.save())
		elif channel[1] == "sfx":
			slider.drag_ended.connect(func(changed: bool):
				if changed: current.play_cue("ui_confirm"))
	Atlas.button(panel,"营火存档",Rect2(646,190,204,38),_open_saves)
	var auto_btn := CheckButton.new()
	auto_btn.text = "夜间自动攻击（快捷键 V）"
	auto_btn.button_pressed = legacy.auto_attack
	auto_btn.position = Vector2(28, 194)
	auto_btn.add_theme_font_override("font", Atlas.BODY)
	panel.add_child(auto_btn)
	auto_btn.toggled.connect(func(on: bool):
		if legacy.auto_attack != on:
			legacy.auto_attack = on
			mark_hint_used("auto_attack_choice")
			legacy.save()
			current.play_cue("ui_confirm")
			next_hud_tick = 0.0)
	Atlas.fill(panel,Rect2(30,234,820,1),Atlas.EDGE.darkened(.4))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation",32)
	_manual_list(panel,244).add_child(columns)
	var left := _controls_column(columns)
	_key_group(left,"移动与战斗",[
		[["W","A","S","D"],"移动与转向"], [["Space"],"点按跳跃、抓墙或翻越。设施旁长按登顶，松开或新按方向键接管"],
		[["Shift"],"白天奔跑，夜间冲刺闪避"], [["J","/","左键"],"挥剑，长按重斩，空中下砸"],
		[["Q"],"饮用疗伤药水（随时回血）"], [["V"],"开关夜间自动攻击"], [["F"],"开关提灯"], [["R"],"白天长按聚光探查"]])
	_key_group(left,"地图与视角",[
		[["M"],"打开地图，Esc 返回"], [["滚轮"],"调整视角或地图缩放"]])
	var right := _controls_column(columns)
	_key_group(right,"营地与探索",[
		[["E"],"通关后在归魂碑重选流派，返还八成能力点"], [["E"],"拾取、交谈或开匣"], [["G"],"调查遗迹"], [["E","/","右键"],"使用机关；第三关起长按 E 修缮或升级"],
		[["I"],"在营火旁添火"], [["O"],"在营火旁补灯油"],
		[["Enter"],"在营火旁开始守夜"], [["T"],"环营建造"], [["B"],"白天返回营地"]])

func _controls_column(parent: HBoxContainer) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",3)
	parent.add_child(column)
	return column

func _key_group(column: VBoxContainer, title: String, bindings: Array) -> void:
	_book_line(column,title,true)
	for binding: Array in bindings:
		var row := HBoxContainer.new()
		column.add_child(row)
		var keys := HBoxContainer.new()
		keys.custom_minimum_size.x = 151
		keys.add_theme_constant_override("separation",3)
		row.add_child(keys)
		for key: String in binding[0]:
			if key in chronicle.InputHints.KEYS:
				var icon := TextureRect.new()
				icon.texture = chronicle.InputHints.cap_texture(key)
				icon.custom_minimum_size = icon.texture.get_size() * .5
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon.tooltip_text = key
				keys.add_child(icon)
			else:
				var separator := Atlas.label(keys,key,Rect2(),14,Atlas.MUTED)
				separator.autowrap_mode = TextServer.AUTOWRAP_OFF
				separator.custom_minimum_size.x = 16
				separator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				separator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_book_line(row,binding[1])

func _open_saves() -> void:
	var panel := _manual_sheet("saves","营火存档")
	var save := _manual_button(panel,"保存游戏",92,func():
		if save_at_campfire(): _open_saves())
	save.disabled = not can_manual_save()
	var msg := "白天靠近营火时可保存游戏。抵达营地、开始守夜前和守夜成功后会自动存档。"
	if legacy.fresh_start: msg = "当前试玩使用临时进度，手动存档不可用。"
	Atlas.label(panel,msg,Rect2(30,143,520,54),15,Atlas.MUTED)
	var load_btn := _manual_button(panel,"读取手动存档",208,func():
		if load_manual_save(): _close_settings())
	load_btn.disabled = not legacy.has_manual_save()
	var recent := "%s　%s" % [legacy.manual_save.get("camp_title","营火"),legacy.manual_save.get("saved_at","")]
	Atlas.label(panel,recent if legacy.has_manual_save() else "尚无手动存档。白天靠近营火时可保存游戏。",Rect2(30,262,520,50),15,Atlas.MUTED)
	Atlas.label(panel,"重新开始远征",Rect2(30,340,800,38),20,Atlas.GOLD,true)
	Atlas.label(panel,"从锈剑营火零起点重开一局，体验全新流派。局内战力（技能、物资、药水、图纸、誓言、遗物、小灵协同）全部清零；图鉴、手记、地图历史与已解锁外观永久保留。",Rect2(30,385,815,62),16,Atlas.CREAM)
	_manual_button(panel,"从第一关重新开始",462,_confirm_expedition.bind(false))
	Atlas.label(panel,"通关后可在东北归魂碑旁按 E 重选流派，返还八成能力点并保留当前进度。",Rect2(30,524,815,48),15,Atlas.MUTED)

func _confirm_expedition(_next: bool) -> void:
	_confirm_origin = "saves"
	var panel := _manual_sheet("confirm","重新开始远征？")
	Atlas.label(panel,"确认后将清空本局所有局内战力（技能、物资、图纸、誓言、遗物与小灵协同），从锈剑营火零起点重开；图鉴、手记、地图历史与已解锁外观永久保留。",Rect2(30,115,780,78),17)
	_manual_button(panel,"确认重开新局",213,restart_run,true)
	_manual_button(panel,"取消",272,_manual_back).grab_focus()

func _can_reset_watcher() -> bool:
	return not survey and not restoring and not failed and not finished and not walking_to_stele \
		and is_instance_valid(current) and not current.ended

func _request_watcher_reset() -> void:
	if _can_reset_watcher():
		_watcher_reset_requested = true

func _reset_watcher() -> void:
	if not _can_reset_watcher() or not is_instance_valid(settings):
		return
	_close_settings(false)
	var watcher = world.walker
	var prefer_camp_stand: bool = current.manifest.has("safe_stand") and current.field_point(watcher.global_position).length() <= HEARTH_REACH
	var destination: Vector3 = watcher.find_recovery_position(safe_camp_stand(current), prefer_camp_stand)
	if not destination.is_finite():
		current.play_cue("refused")
		interaction_feedback("未找到安全落脚点")
		return
	cancel_pointer_charge()
	var player_combat = current.combat.player_sys
	player_combat.cancel_action_motion()
	player_combat.dash_buffer = 0.0
	watcher.travel = Vector2.ZERO
	watcher.place_at_world(destination)
	current.player = current.field_point(destination)
	world.focus = destination
	world.update_camera(1.0)
	if is_instance_valid(ghost_companion) and legacy.ghost_companion:
		ghost_companion.snap_to_walker(watcher)
	current.play_cue("ui_confirm")
	interaction_feedback("角色已复位")

func _can_restart_camp() -> bool:
	var save := legacy.checkpoint
	return (not survey and not next_camp and not finished and save.get("active", "") == current.manifest.id
		and save.get("phase", "") in ["day", "dusk"])

func _confirm_restart_camp(origin: String) -> void:
	if not _can_restart_camp(): return
	_confirm_origin = origin
	var panel := _manual_sheet("confirm_camp", "退出本夜？" if current.night else "重开本关？")
	var text := "回到「%s」点火前的白天。本夜获得的物资和经验会撤回，入夜前建好的设施会保留。" if current.night else "回到「%s」最近一次白天存档，重新整备本关。"
	Atlas.label(panel,text % current.manifest.title,Rect2(30,115,810,70),18)
	_manual_button(panel,"返回本关白天",213,_restart_camp,true)
	_manual_button(panel,"取消",272,_manual_back).grab_focus()

func _restart_camp() -> void:
	if not _can_restart_camp(): return
	if is_instance_valid(settings): _close_settings(false)
	var was_day: bool = legacy.checkpoint.phase == "day"
	Checkpoint.restore(self, true)
	if was_day: interaction_feedback("已回到%s" % current.manifest.title, "白天可继续整备")

func _confirm_quit_game(origin := "preferences") -> void:
	_confirm_origin = origin
	var panel := _manual_sheet("confirm_quit","退出游戏？")
	var tip := "当前白昼进度会自动保存，下次打开游戏可继续行程。" if (not current.night and not failed and not legacy.fresh_start) else "当前正在守夜或试玩中，退出后下次会回到本夜点火前。"
	Atlas.label(panel,tip,Rect2(30,115,720,70),18)
	_manual_button(panel,"确认退出游戏",213,_quit_game,true)
	_manual_button(panel,"取消",272,_manual_back).grab_focus()

func _quit_game() -> void:
	if is_instance_valid(current) and not current.night and not current.ended and not failed and not finished and not next_camp and not legacy.fresh_start:
		Checkpoint.write(self,"day")
	legacy.save()
	get_tree().quit()

func _manual_back() -> void:
	if not is_instance_valid(settings): return
	current.play_cue("ui_back")
	_returning_manual = true
	if manual_page.begins_with("confirm"):
		match _confirm_origin:
			"saves": _open_saves()
			"tips": _open_tips_archive()
			"bag": _open_loadout()
			"codex": _open_codex()
			"journal": _open_journal()
			_: _open_settings()
	else: _close_settings(false)

func _active_buff_lines() -> Array[String]:
	var out: Array[String] = []
	if pending_shield_rivet:
		out.append("◆ 已持巨盾青铜铆钉：下一座新建骨围栏耐久上限提高 25%。")
	if pending_horn_dread or (current != null and current.horn_dread_left > 0.0):
		out.append("◆ 已吹响旧战号：下一夜（或本夜初段）来敌移速降低 25%。")
	if pending_wine_flame or (current != null and current.wine_flame_left > 0.0):
		out.append("◆ 已备「HOME」烈酒淬锋：下一夜前 35 秒挥剑附带火焰灼烧且伤害 +25%。")
	if pending_cauldron_regen or (current != null and current.cauldron_regen_active):
		out.append("◆ 已饮营地热汤：下一夜（或本夜全程）每秒恢复 1.5 点生命。")
	if run_millstone_stacks > 0:
		out.append("◆ 已完成巨裔石磨砺刃（%d 层）：本次远征挥剑伤害 +%d%%。" % [run_millstone_stacks, run_millstone_stacks * 12])
	if run.ally:
		out.append("◆ 已召集石堡助战民兵：下一夜将出营协助巡守迎敌。")
	if discoveries.pending_wood:
		out.append("◆ 已备补给船防潮干柴：下一次入夜时自动恢复 40 点火势。")
	return out

func _manual_list(panel: Panel, top := 84.) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(30,top)
	scroll.size = Vector2(panel.size.x-60,panel.size.y-top-20)
	scroll.focus_mode = Control.FOCUS_ALL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",9)
	scroll.add_child(list)
	return list

func _book_line(parent: Container, text: String, heading := false) -> Label:
	var lbl := Atlas.label(parent,text,Rect2(),17 if heading else 15,Atlas.GOLD if heading else Atlas.CREAM,heading)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return lbl

func _manual_tabs(panel: Panel, names: Array, selected: String, switch_tab: Callable) -> void:
	for i in names.size():
		var tab := str(names[i])
		var button := Atlas.button(panel,tab,Rect2(30+i*134,70,122,37),switch_tab.bind(tab),tab == selected)
		if tab == selected: button.grab_focus()

func _open_codex(section := "") -> void:
	if not section.is_empty(): codex_section = section
	var panel := _manual_sheet("codex","图鉴")
	_manual_tabs(panel,["碑文","怪物","遗物"],codex_section,_open_codex)
	match codex_section:
		"碑文": _show_oaths(panel)
		"怪物": _show_bestiary(panel)
		"遗物": _show_landmarks(panel)

func _show_landmarks(panel: Panel) -> void:
	var grid := _collection_grid(_manual_list(panel,163.))
	var found := 0
	for item: Dictionary in world.giant_relics.pois:
		if not item.collected and not legacy.journal.has("relic/"+str(item.id)):
			continue
		var closest := INF
		var region := ""
		for site: Dictionary in Sites.CAMPS:
			var dist: float = item.world_xz.distance_squared_to(Layout.pixels_to_world(site.fire))
			if dist < closest:
				closest = dist
				region = site.title
		var entry := _illustrated_entry(grid,_relic_plate(item.kind))
		_book_line(entry,str(item.title),true)
		_book_line(entry,str(item.lore))
		_book_line(entry,region)
		found += 1
	var total: int = world.giant_relics.pois.size()
	Atlas.label(panel,"已调查 %d / %d" % [found,total],Rect2(30,118,280,34),16,Atlas.MUTED)
	for missing in total-found:
		_book_line(_collection_entry(grid),"？？？")

func _show_oaths(panel: Panel) -> void:
	var grid := _collection_grid(_manual_list(panel,163.))
	var learned := 0
	for id: String in OathDatabase.OATHS:
		if not legacy.oath_archive.has(id) and id not in run.oaths: continue
		learned += 1
		var source := str(legacy.oath_archive.get(id,Sites.oath_source(id)))
		var oath := OathDatabase.get_oath(id)
		var base := str(oath.base)
		var entry := _illustrated_entry(grid,preload("res://assets/ui/forge/floodgate_ironstone.webp"),id[int(oath.letter)])
		_book_line(entry,oath.title,true)
		_book_line(entry,"%s（%s）→ %s（%s）" % [base,OathDatabase.meaning(base),id,OathDatabase.meaning(id)])
		_book_line(entry,OathDatabase.usage(id))
		_book_line(entry,oath.effect)
		_book_line(entry,source + ("　·　本次远征生效" if id in run.oaths else "　·　往期碑文"))
	var total := OathDatabase.OATHS.size()
	Atlas.label(panel,"已解锁 %d / %d" % [learned,total],Rect2(30,118,280,34),16,Atlas.MUTED)
	for missing in total-learned:
		_book_line(_collection_entry(grid),"？？？")

func _open_loadout(section := "") -> void:
	if not section.is_empty(): bag_section = section
	var panel := _manual_sheet("bag","随身行囊")
	_manual_tabs(panel,["装备","物资","特殊材料","效果","图纸"],bag_section,_open_loadout)
	var list := _manual_list(panel,127.)
	match bag_section:
		"特殊材料":
			_book_line(list, "幻想生物同伴", true)
			if legacy.ghost_companion:
				var ghost_dmg := roundi(18.0 + legacy.stat_bonus_ghost_damage())
				_book_line(list, "烛影小灵　[同行中]　白天常伴肩旁，夜晚自动发射灵火助战（灵火伤害 %d，随换肤变色）。" % ghost_dmg)
			else:
				_book_line(list, "烛影小灵　[未结伴]　通关第 3 站「灰炭窑场」后，前往西北角「旧烽火台」守成即可结伴（也可提前到旧烽火台见到它）。")
			_book_line(list, "烛影小灵换装图鉴（越难解锁越华丽 · 未解锁展示专属剪影 · 点击已解锁即时换装）", true)
			var skin_grid := _collection_grid(list)
			for skin_id: String in ["default", "sakura_blush", "lavender_mist", "mint_wisp", "honey_pumpkin", "azure_flame", "crimson_ember", "frost_gold", "moonlight_pearl"]:
				var item: Dictionary = Specials.SKINS[skin_id]
				var owned: bool = legacy.has_special_material(skin_id)
				var active_now: bool = legacy.active_skin == skin_id
				var tier: int = int(item.get("tier", 1))
				var tier_label: String = str(item.get("tier_label", "★ 基础"))
				var tier_col: Color = item.get("tier_color", Color("#cfc2a6"))
				var box := _collection_entry(skin_grid)
				if tier >= 3:
					var card_panel := box.get_parent() as PanelContainer
					if card_panel:
						var border_col := tier_col if owned else Color(tier_col.r, tier_col.g, tier_col.b, 0.45)
						var st := Atlas.box(Color("#2d2a23") if tier < 5 else Color("#25232e"), border_col)
						st.content_margin_top = 8.
						st.content_margin_bottom = 8.
						st.content_margin_left = 12.
						st.content_margin_right = 12.
						card_panel.add_theme_stylebox_override("panel", st)
				var top_row := HBoxContainer.new()
				top_row.add_theme_constant_override("separation", 12)
				box.add_child(top_row)
				top_row.add_child(_make_skin_portrait(skin_id, owned))
				var info_col := VBoxContainer.new()
				info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				info_col.add_theme_constant_override("separation", 4)
				top_row.add_child(info_col)
				_book_line(info_col, "%s　[%s]" % [str(item.name), "使用中" if active_now else ("已解锁" if owned else "未获得 · 剪影")], true)
				var tier_lbl := Atlas.label(info_col, tier_label, Rect2(), 13, tier_col, false, false)
				tier_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_book_line(info_col, str(item.desc) if owned else ("获取途径：" + str(item.source)))
				if owned:
					var btn := Atlas.button(box, "当前使用中" if active_now else "换上此装扮", Rect2(), func():
						if legacy.equip_skin(skin_id):
							apply_active_skin()
							announce("已切换装扮：%s" % str(item.name))
							_open_loadout("特殊材料"), active_now, 14)
					btn.custom_minimum_size = Vector2(0, 32)
					btn.disabled = active_now
			_book_line(list, "永久属性材料（获得后自动生效）", true)
			var stat_grid := _collection_grid(list)
			for stat_id: String in ["frost_marrow", "titan_rivet", "whale_wick", "ember_heart", "abyss_ember"]:
				var item: Dictionary = Specials.STATS[stat_id]
				var owned: bool = legacy.has_special_material(stat_id)
				var box := _collection_entry(stat_grid)
				_book_line(box, "%s　[%s]" % [str(item.name), "已生效" if owned else "未获得"], true)
				_book_line(box, str(item.desc) if owned else ("获取途径：" + str(item.source)))
		"装备":
			_book_line(list,"已装备　%d / %d" % [legacy.levels.size(),legacy.Lessons.SLOT_COUNT],true)
			if legacy.levels.is_empty(): _book_line(list,"守夜时获得经验，可习得装备。")
			var grid := _collection_grid(list)
			for id: String in legacy.levels:
				var rank := legacy.strength(id)
				var form: Array = legacy.Lessons.card(id,rank)
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation",12)
				_collection_entry(grid).add_child(row)
				var art := Control.new()
				art.custom_minimum_size = Vector2(64,64)
				art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				art.mouse_filter = Control.MOUSE_FILTER_IGNORE
				row.add_child(art)
				var glyph := preload("res://scripts/valley/VigilLessonGlyph.gd").new()
				glyph.equipment = id
				glyph.rank = rank
				glyph.position = art.custom_minimum_size * .5
				glyph.scale = Vector2.ONE * .40
				art.add_child(glyph)
				var entry := VBoxContainer.new()
				entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				entry.alignment = BoxContainer.ALIGNMENT_CENTER
				row.add_child(entry)
				_book_line(entry,"%s　%d 级" % [legacy.Lessons.NAMES[id],rank],true)
				_book_line(entry,"%s　%s" % [form[0],form[1]])
			if not run.relics.is_empty(): _book_line(list,"随身遗物",true)
			for id: String in run.relics:
				var data = run.get_relic_data(id)
				_book_line(list,id + "　" + (str(data.description) if data else str(run.RELICS.get(id,""))))
		"物资":
			_book_line(list,"余烬　%d" % run.embers,true)
			_book_line(list,"骨材　%d" % run.bone,true)
			_book_line(list,"干柴　%d 捆" % wood_carried,true)
			for part: String in gear:
				if gear[part]: _book_line(list,part.get_slice("/",1))
		"效果":
			var buffs := _active_buff_lines()
			if run.oaths.is_empty() and buffs.is_empty(): _book_line(list,"本次远征尚无生效中的誓言或增益。")
			for id: String in run.oaths:
				var oath := OathDatabase.get_oath(id)
				_book_line(list,str(oath.get("title",id)),true)
				_book_line(list,str(oath.get("effect","")))
			for line in buffs: _book_line(list,line)
		"图纸":
			if run.blueprints.is_empty(): _book_line(list,"尚未获得设施图纸。")
			for id: String in run.blueprints:
				_book_line(list,"%s　%d 阶" % [run.TOWERS.get(id,id),run.blueprints[id]])

func _make_skin_portrait(skin_id: String, owned: bool) -> Control:
	var p := GhostPortrait.new()
	p.setup(skin_id, owned)
	return p

func _collection_grid(list: Container) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",20)
	grid.add_theme_constant_override("v_separation",12)
	list.add_child(grid)
	return grid

func _collection_entry(grid: GridContainer) -> VBoxContainer:
	var card := PanelContainer.new()
	var style := Atlas.box(Color("#2b2821"),Color("#595144"))
	style.content_margin_top = 8.
	style.content_margin_bottom = 8.
	style.content_margin_left = 12.
	style.content_margin_right = 12.
	card.add_theme_stylebox_override("panel",style)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(card)
	var entry := VBoxContainer.new()
	entry.add_theme_constant_override("separation",6)
	card.add_child(entry)
	return entry

const RELIC_PLATE_KINDS := ["anvil","broken_spear","cart_wheel","cauldron","millstone","oar","oil_jar","shield","stone_boot","tent_frame","war_drum","war_helm","war_horn","wine_jar"]

func _relic_plate(kind: String) -> AtlasTexture:
	var slot := RELIC_PLATE_KINDS.find(kind)
	var plate := AtlasTexture.new()
	plate.atlas = preload("res://assets/ui/river_relic_plates.webp")
	plate.region = Rect2((slot%7)*192,(slot/7)*192,192,192)
	plate.filter_clip = true
	return plate

func _illustrated_entry(grid: GridContainer, texture: Texture2D, letter := "") -> VBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",14)
	_collection_entry(grid).add_child(row)
	var art := TextureRect.new()
	art.name = "Portrait"
	art.texture = texture
	art.custom_minimum_size = Vector2(89,118)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if letter.is_empty() else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(art)
	if not letter.is_empty():
		var engraving := Atlas.label(art,letter,Rect2(),38,Atlas.GOLD,true,true)
		engraving.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		engraving.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		engraving.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation",7)
	row.add_child(info)
	return info

func _show_bestiary(panel: Panel) -> void:
	var known := guide.known_pages()
	var count: int = guide.ENTRIES.size() + guide.REGIONAL_PAGES.size()
	Atlas.label(panel,"已遇 %d / %d" % [known.size(),count],Rect2(30,118,280,34),16,Atlas.MUTED)
	var filter_button := Atlas.button(panel,"仅看已遇",Rect2(690,115,150,36),func():
		bestiary_seen_only = not bestiary_seen_only
		_open_codex("怪物"),bestiary_seen_only,15)
	filter_button.toggle_mode = true
	filter_button.set_pressed_no_signal(bestiary_seen_only)
	var list := _manual_list(panel,163.)
	if bestiary_seen_only and known.is_empty():
		_book_line(list,"尚未遇见怪物。守夜时遇见后，会在这里记录它的招式与应对方法。")
	var grid := _collection_grid(list)
	for index: int in known:
		var art := preload("res://scripts/valley/VigilDossier.gd").portrait_for(index)
		var info := _illustrated_entry(grid,art)
		var boss: Dictionary = guide.REGIONAL_PAGES.get(index,{})
		_book_line(info,str(boss.title) if not boss.is_empty() else str(guide.Enemy.NAMES[index]),true)
		var words: Array = boss.text if not boss.is_empty() else guide.ENTRIES[index]
		_book_line(info,words[0])
		_book_line(info,"应对　" + str(words[1]))
	if not bestiary_seen_only:
		for missing in count-known.size():
			_book_line(_collection_entry(grid),"？？？")

func _open_journal() -> void:
	var panel := _manual_sheet("journal","巡夜记录")
	Atlas.button(panel,"重温西路接火",Rect2(630,25,210,36),_replay_story)
	if ending_seen:
		Atlas.button(panel,"重温巨人归乡",Rect2(405,25,210,36),_open_ending_cards.bind(true))
	var list := _manual_list(panel)
	var unlocked_lores: Array[Dictionary] = []
	for lore_id: String in Specials.LORES:
		if legacy.has_special_material(lore_id):
			unlocked_lores.append(Specials.LORES[lore_id])
	_book_line(list, "隐藏叙事残页（%d / %d）" % [unlocked_lores.size(), Specials.LORES.size()], true)
	if unlocked_lores.is_empty():
		_book_line(list, "探索隐藏支线（废渡口 / 旧烽火台 / 雪盆孤碑）或重返旧营火可收集隐藏叙事材料。")
	else:
		for lore: Dictionary in unlocked_lores:
			_book_line(list, "%s　·　%s" % [str(lore.name), str(lore.source)], true)
			_book_line(list, str(lore.body))
	for index: int in Sites.SIDE_CLUES:
		if not can_discover_side(index): continue
		var button := Atlas.button(list,"查阅" + str(Sites.SIDE_CLUES[index][2]) + "的线索",Rect2(),func():
			if unlock_side_clue(index): _open_journal(),false,16)
		button.custom_minimum_size.y = 37.
		button.disabled = current.night or current.field_point(world.walker.global_position).length() > HEARTH_REACH
		if button.disabled: _book_line(list,"白天回到营火旁可查阅这条线索。")
	for i in Sites.CAMPS.size():
		var id: String = Sites.CAMPS[i].id
		if not cleared_sites.has(id) and not legacy.challenges.has(id): continue
		var best: Dictionary = legacy.challenges.get(id,{})
		_book_line(list,"%s　·　本趟守成 %d 次" % [Sites.CAMPS[i].title,cleared_sites.get(id,0)],true)
		var receipt = rewarded.get("%d/%s/watch-%d" % [run.cycle,id,completed_watches.get(id,0)])
		if receipt is Dictionary:
			_book_line(list,"最近守成　" + str(receipt.summary))
			if not str(receipt.oath).is_empty(): _book_line(list,"本夜铸誓　" + str(OathDatabase.OATHS[receipt.oath].title))
		if best.has("fire"): _book_line(list,"高难最佳　火势 %d　·　达成目标 %d 次" % [ceili(best.fire),best.get("clears",0)])
	if legacy.history.is_empty() and list.get_child_count() == 0: _book_line(list,"守成后，会在这里记下营火与沿途听到的线索。")
	for item: Dictionary in legacy.history:
		_book_line(list,"%s　·　第 %d 轮　·　%s　·　击杀 %d　·　誓言 %d" % [item.get("result","远征"),item.get("cycle",1),item.get("camp","锈剑营火"),item.get("kills",0),item.get("oaths",0)])

func _replay_story() -> void:
	_close_settings(false)
	current.play_cue("page_turn")
	guide.open_story(true)

func _close_settings(sound := true) -> void:
	if is_instance_valid(settings):
		settings.hide()
		settings.queue_free()
	settings = null
	manual_page = ""
	_returning_manual = false
	if sound: current.play_cue("ui_back")

func sync_aim_to_facing(prefer_travel := false) -> void:
	if prefer_travel:
		if not world.walker.travel.is_zero_approx():
			current.aim = world.walker.travel.normalized()
		elif current.aim.is_zero_approx():
			current.aim = Vector2(sin(world.walker.heading), cos(world.walker.heading))
	else:
		current.aim = Vector2(sin(world.walker.heading), cos(world.walker.heading))


func npc_reward_cinematic_active() -> bool:
	return is_instance_valid(world) and is_instance_valid(world.living_world) and world.living_world.npc_cinematic_active()

# A press may start in the field and end over a HUD button. Finish that hold
# before GUI controls consume its release.
func _input(event: InputEvent) -> void:
	if npc_reward_cinematic_active():
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.physical_keycode == KEY_SPACE and not event.pressed:
		if world and world.walker.release_facility_climb():
			get_viewport().set_input_as_handled()
		return
	if not (held_attack or held_interact) or event.is_pressed(): return
	var source := 0
	if event is InputEventKey: source = event.physical_keycode
	elif event is InputEventMouseButton: source = event.button_index
	if source != 0 and source in [held_attack, held_interact]:
		handle(event)
		get_viewport().set_input_as_handled()

func _request_context_climb() -> void:
	var walker = world.walker
	var feet: Vector3 = walker.global_position
	if walker.is_on_floor() and walker.climbing.state == walker.Climbing.State.FREE and not walker.reading_atlas and _pos_unlocked(feet):
		var relics = world.giant_relics
		var drum: int = relics.nearest_war_drum(feet)
		var prop: Dictionary = relics.near_climb_hint(feet)
		if drum >= 0 and _standing_drum(feet) < 0:
			prop = relics.pois[drum]
		if not prop.is_empty() and _pos_unlocked(prop.position):
			walker.facility_approach.begin(prop.marker.get_parent(), prop.position)
			return
		for platform: Dictionary in world.living_world.actions:
			if platform.done or platform.kind != "platform": continue
			var top: Vector3 = platform.top_pos
			if Vector2(feet.x, feet.z).distance_to(platform.xz) <= 5.4 and feet.y < top.y - .3 and _pos_unlocked(top):
				walker.facility_approach.begin(platform.node, top)
				return
	walker.request_jump_or_climb()

func handle(event: InputEvent) -> bool:
	if npc_reward_cinematic_active():
		return true
	if is_instance_valid(ending): return true
	if walking_to_stele or finished:
		if event is InputEventKey and event.pressed and not event.echo:
			if walking_to_stele and event.physical_keycode == KEY_B:
				_show_stele_ending()
		return true
	if event is InputEventKey and event.physical_keycode == KEY_SPACE and not event.pressed:
		return world.walker.release_facility_climb()
	var interact_input := 0
	var attack_input := 0
	if event is InputEventKey:
		if event.physical_keycode == KEY_J: attack_input = KEY_J
		if event.physical_keycode == KEY_E: interact_input = KEY_E
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT: attack_input = MOUSE_BUTTON_LEFT
		if event.button_index == MOUSE_BUTTON_RIGHT: interact_input = MOUSE_BUTTON_RIGHT
	if interact_input and not event.is_pressed():
		if held_interact == interact_input:
			if work_site >= 0 and current.night and not current.ended and not modal_open() and not world.in_overview and _near_fixture() == work_site:
				# A tap still operates a device that shares the construction input.
				if not _operate_machine() and current.combat.tower_sys.service_action(work_site) != &"repair":
					if current.combat.service_slot(work_site):
						world.walker.reach_for(works[active].sites[work_site].anchor.global_position)
			held_interact = 0
			_end_cooking()
			_end_relic_holds(true)
			work_site = -1
			next_hud_tick = 0.
		return true
	if event is InputEventKey and event.physical_keycode == KEY_R and not event.pressed:
		lantern_scan_active = false
		scan_poi = -1
		scan_elapsed = 0.0
		world.walker.figure.lantern_focus = (cooking_poi >= 0)
		return false
	if is_instance_valid(guide.overlay):
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			guide.escape()
		return true
	if is_instance_valid(settings):
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_manual_back()
		return true
	if is_instance_valid(tip_overlay):
		if event is InputEventKey and event.pressed and not event.echo:
			var tcode: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			if tip_overlay is DialogueBubble and tcode in [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				_advance_npc_dialogue()
			elif tcode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
				dismiss_tip_card()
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
	if retreat_left > 0. or dawn_left > 0. or (current.night and current.combat.player_sys.recovery_left > 0.):
		return true
	if next_camp:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B:
			_finish_march_at_fire()
			return true
		if event is InputEventKey and event.pressed and event.physical_keycode in [KEY_W,KEY_A,KEY_S,KEY_D] and not escort.path.is_empty():
			escort.stop(world.walker)
		if interact_input == KEY_E and not event.is_echo():
			return collect(_near_supply()) or ask_outpost_guide()
		return false
	if failed:
		if not (event is InputEventKey and event.physical_keycode == KEY_ENTER):
			return false
	if interact_input:
		if event.is_echo() or held_interact: return true
		if build_mode:
			if _uses_e_construction_prompt() and interact_input == KEY_E:
				if event.is_pressed():
					if keyboard_build_slot < 0: _cycle_build_slot(1)
					if _try_place_ring_slot(keyboard_build_slot): _cycle_build_slot(1)
				return true
			current.play_cue("refused")
			interaction_feedback("当前处于建造模式", "如要拾取或交互，请先按 T 退出建造模式")
			return true
		if interact_input == MOUSE_BUTTON_RIGHT and not current.night and event is InputEventMouseButton:
			var clicked_ring := _ring_slot_under_mouse(event.position, true, true)
			if clicked_ring >= 0 and clicked_ring != _near_fixture():
				if _try_click_ring_upgrade(event.position):
					return true
		if interact_input == KEY_E and not is_focus_mode():
			var fixture := _near_fixture() if _uses_e_construction_prompt() else -1
			var slot = current.combat.towers[fixture] if fixture >= 0 else null
			if (slot == null or (slot.level >= TowerSystem.MAX_LEVEL and slot.health > 0.0)) and pick_up():
				return true
		if not build_mode and work_site < 0 and cooking_poi < 0 and forge_poi < 0 and pry_poi < 0:
			held_interact = interact_input
			interact()
		return true
	if attack_input == MOUSE_BUTTON_LEFT and event.is_pressed() and not event.is_echo() and not build_mode and not current.night and event is InputEventMouseButton:
		if _try_click_ring_upgrade(event.position):
			return true
	if attack_input and event.is_pressed() and not event.is_echo() and not build_mode and world.walker.request_plunge():
		current.play_cue("wave")
		return true
	if attack_input and not build_mode and (current.night or held_attack == attack_input or _standing_drum(world.walker.global_position) >= 0):
		if event.is_echo(): return true
		if event.is_pressed() and not held_attack:
			sync_aim_to_facing(true)
			held_attack = attack_input
			current.combat.start_charge()
		elif not event.is_pressed() and held_attack == attack_input:
			held_attack = 0
			sync_aim_to_facing(true)
			current.combat.release_attack()
		return true
	if build_mode:
		if event is InputEventMouseMotion:
			keyboard_build_slot = -1
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var slot_idx := _ring_slot_under_mouse(event.position)
			keyboard_build_slot = -1
			if slot_idx >= 0:
				_try_place_ring_slot(slot_idx)
			else:
				current.play_cue("refused")
				var rp: Vector2i = current.ring_progress()
				if rp.x >= rp.y:
					interaction_feedback("请选择围栏地段")
				else:
					interaction_feedback("选择围栏", "← → 选段，Enter 确认")
			return true
		elif event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_LEFT, KEY_RIGHT:
					_cycle_build_slot(-1 if event.physical_keycode == KEY_LEFT else 1)
					return true
				KEY_ENTER, KEY_KP_ENTER:
					if keyboard_build_slot < 0: _cycle_build_slot(1)
					if _try_place_ring_slot(keyboard_build_slot): _cycle_build_slot(1)
					return true
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	match event.physical_keycode:
		KEY_G:
			if not is_focus_mode():
				var disc := discoveries.nearest()
				if disc >= 0:
					mark_hint_used("discovery")
					discoveries.open(disc)
			return true
		KEY_ENTER:
			if failed:
				retry()
			elif work_site < 0 and _active_relic_poi() < 0:
				begin_night()
			return true
		KEY_B:
			if not current.night and not next_camp and not failed and not finished:
				world.walker.place_at_world(safe_camp_stand(current))
				current.player = current.field_point(world.walker.global_position)
				world.focus = world.walker.position
				world.update_camera(1.)
				Checkpoint.write(self,"day")
				current.play_cue("fuel")
				announce("已回到%s" % str(current.manifest.title))
			return true
		KEY_F:
			if current.oil>0.:
				current.lantern_on = not current.lantern_on
				current.play_cue("burn" if current.lantern_on else "fuel")
				_sync_lantern_immediately()
				interaction_feedback("提灯已点亮" if current.lantern_on else "提灯已熄灭")
			return true
		KEY_R:
			if not current.night and not next_camp and not failed and not finished and current.oil > 0.0:
				if not current.lantern_on:
					current.lantern_on = true
					current.play_cue("burn")
				lantern_scan_active = true
				world.walker.figure.relic_swing_left = 0.0
				world.walker.figure.lantern_focus = true
				next_hud_tick = 0.0
				return true
			elif current.oil <= 0.0:
				current.play_cue("refused")
				announce("灯油已耗尽，无法举灯聚光探查。")
				return true
		KEY_I, KEY_O:
			if not failed and not is_focus_mode() and current.player.length() < HEARTH_REACH:
				_tend_fire(event.physical_keycode == KEY_O)
			return true
		KEY_SPACE:
			_request_context_climb()
			return true
		KEY_T:
			if not current.night and not next_camp and not failed and not finished:
				_set_build_mode(not build_mode)
			return true
		KEY_SHIFT:
			if current.night and not next_camp and not failed and not finished:
				# Read live WASD keys immediately so walking + Shift always dashes smoothly along walk direction.
				var r_in := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
				var d_in := float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
				var walk_dir := Vector2(r_in, d_in)
				if not walk_dir.is_zero_approx():
					current.aim = walk_dir.normalized().rotated(-world.walker.camera_yaw)
				else:
					sync_aim_to_facing(true)
				current.combat.dash()
				return true
		KEY_V:
			if not failed and not finished:
				toggle_auto_attack()
			return true
		KEY_Q:
			if not failed and not finished and not next_camp:
				_use_potion()
			return true
		KEY_1, KEY_2, KEY_3:
			if not failed and not finished and not next_camp and not build_mode and not modal_open():
				var idx := 0 if event.physical_keycode == KEY_1 else (1 if event.physical_keycode == KEY_2 else 2)
				_cast_combat_art(idx)
				return true
	return false

const ART_UNLOCK_CAMP := [1, 2, 4] # 第2关夜学1技能，第3关夜学2技能，第5关夜学3技能

func is_combat_art_unlocked(index: int) -> bool:
	if index < 0 or index >= ART_UNLOCK_CAMP.size():
		return false
	if guide != null and guide.seen("tip/combat_art_%d" % (index + 1)):
		return true
	var req := int(ART_UNLOCK_CAMP[index])
	if chapter > req:
		return true
	return current != null and current.night and active >= req and active < Sites.MAIN_COUNT

func _cast_combat_art(index: int) -> bool:
	if failed or finished or next_camp or current == null or current.ended:
		return false
	if not is_combat_art_unlocked(index):
		return false
	var r_in := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var d_in := float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	var dir := Vector2(r_in, d_in)
	if not dir.is_zero_approx():
		dir = dir.normalized().rotated(-world.walker.camera_yaw)
	else:
		sync_aim_to_facing(true)
		dir = current.aim
	var ok: bool = current.cast_combat_art(index, dir)
	if ok:
		next_hud_tick = 0.0
	return ok

func _use_potion() -> bool:
	if failed or finished or next_camp or current == null or current.ended:
		return false
	if run.potions <= 0:
		if not current.night:
			return false
		current.play_cue("refused")
		announce("没有疗伤药水了 · 探索营地补给堆或野外物资可拾取")
		return false
	if current.combat.player_hp >= current.combat.player_hp_max - 0.1:
		if not current.night:
			return false
		announce("生命已满，无需饮用药水")
		return false
	if current.combat.player_sys.potion_cooldown > 0.0:
		announce("疗伤药冷却中（%.1f 秒）" % current.combat.player_sys.potion_cooldown)
		return false
	var healed: float = current.combat.player_sys.drink_potion()
	if healed <= 0.0:
		return false
	run.potions = maxi(0, run.potions - 1)
	next_hud_tick = 0.0
	announce("饮下疗伤药 · 生命 +%d（剩余 %d 瓶）" % [ceili(healed), run.potions])
	return true

func _sync_lantern_immediately() -> void:
	if not is_instance_valid(world) or not is_instance_valid(current):
		return
	var lit: bool = (current.lantern_on or world.walker.figure.lantern_focus) and current.oil > 0.0
	world.walker.figure.set_lantern_lit(lit)
	lighting._update_lantern(world.walker.figure.wick, world.walker.figure.lantern_focus)
	next_hud_tick = 0.0
	_refresh_hud()

func _auto_attack_prompt_done() -> bool:
	return guide.seen("used/auto_attack_choice")

func _auto_attack_unlocked() -> bool:
	return guide.seen("used/auto_attack_shown") or guide.seen("used/auto_attack_choice")

func toggle_auto_attack() -> void:
	if not _auto_attack_unlocked():
		return
	if not guide.seen("used/auto_attack_choice"):
		legacy.auto_attack = true
		mark_hint_used("auto_attack_choice")
	else:
		legacy.auto_attack = not legacy.auto_attack
	legacy.save()
	next_hud_tick = 0.0
	if is_instance_valid(current):
		current.play_cue("ui_confirm" if legacy.auto_attack else "ui_back")
	announce("夜间自动攻击已开启（按 V 随时切换）" if legacy.auto_attack else "夜间自动攻击已关闭")
	next_hud_tick = 0.0

func _step_auto_attack(_delta: float) -> void:
	if not legacy.auto_attack or held_attack != 0 or work_site >= 0 or modal_open():
		return
	var ps = current.combat.player_sys
	if ps.slash_left > 0.0 or ps.dash_left > 0.0 or ps.recovery_left > 0.0 or ps.charge_started:
		return
	var best = null
	var best_sq := (4.6 * Field.UNITS) ** 2
	for foe in current.combat.enemies:
		if foe.removed or foe.health <= 0.0:
			continue
		var d_sq: float = current.player.distance_squared_to(foe.position)
		if d_sq < best_sq:
			best_sq = d_sq
			best = foe
	if best == null:
		return
	var dir: Vector2 = (best.position - current.player).normalized()
	if not dir.is_zero_approx():
		current.aim = dir
		world.walker.face_point(current.floor_at(best.position, 0.0))
	current.combat.slash(false)

func _tend_fire(oil_only: bool) -> void:
	# The HUD rounds up. A fractional tick of night drain must not spend a bundle while it still reads 100.
	if oil_only and ceili(current.oil) >= 100:
		notice("灯油已满", "", "", 0, "camp_fuel")
		return
	if not oil_only and ceili(current.fire_hp) >= 100:
		var detail := "按 O 单独补油（%s）。" % _fuel_price() if ceili(current.oil) < 100 else "灯油也已满。"
		notice("营火已满", detail, "", 0, "camp_fuel")
		return
	var use_wood := wood_carried > 0
	if not use_wood and not run.spend_embers(9):
		notice("材料不足", "需要一捆干柴或 9 余烬。", "", 0, "camp_fuel")
		return
	if use_wood:
		wood_carried -= 1
		chronicle.spend_label.record(0,0,-1)
	if oil_only:
		current.oil = minf(100., current.oil + 33.)
	else:
		current.heal_fire(38. if use_wood else 28.)
		if not use_wood: current.combat.ember_spent("fuel")
	world.walker.reach_for(current.floor_at(Vector2.ZERO, 0.7))
	current.play_cue("fuel")
	mark_hint_used("hearth_fuel")
	notice("提灯已补油" if oil_only else "已添火", "灯油 %d/100" % ceili(current.oil) if oil_only else "火势 %d/100" % ceili(current.fire_hp), "", 0, "camp_fuel")
	next_hud_tick = 0.

func _fuel_price() -> String:
	return "1 捆干柴" if wood_carried > 0 else "9 余烬"

func _operate_machine() -> bool:
	if current.operate_industry() or current.ring_jaw():
		# The bellows, wheel and jaw are operated by hand at the fixture.
		world.walker.reach_for(works[active].sites[0].anchor.global_position)
		return true
	if current.biome==2 and current.manifest.has("lever"):
		var lever := current.to_field(current.manifest.lever)
		if current.player.distance_to(lever)<HEARTH_REACH and has_part("吊桥铁链"):
			if current.toggle_crossing():
				world.walker.reach_for(current.floor_at(lever))
				current.play_cue("wall")
				announce("东桥已升起 · 怪潮绕走外环" if current.detour_open else "东桥已重新放下")
				return true
	return false

func _at_respec_stele() -> bool:
	return ending_seen and not current.night and not next_camp and not build_mode and not legacy.levels.is_empty() and world.walker.global_position.distance_to(_stele_point()) <= 4.5

func _confirm_stele_respec() -> void:
	world.walker.reach_for(_stele_point())
	var panel := _manual_sheet("stele_respec","归魂碑 · 重选流派")
	Atlas.label(panel,"现有 %d 点能力。重选将卸下所有装备，返还 %d 点自由分配；零散经验也保留八成。地图和通关进度保留。" % [legacy.total_ranks(),legacy.refund_points()],Rect2(30,115,780,85),18)
	_manual_button(panel,"确认重选",220,_apply_stele_respec)
	_manual_button(panel,"保留当前流派",280,_close_settings).grab_focus()

func _apply_stele_respec() -> void:
	if manual_page != "stele_respec" or not _at_respec_stele(): return
	_close_settings(false)
	legacy.respec()
	skill_debuts.clear()
	Checkpoint.write(self,"day")
	open_training()

func pick_up() -> bool:
	if failed or (finished and not ending_seen): return false
	if _at_respec_stele():
		_confirm_stele_respec()
		return true
	var feet: Vector3 = world.walker.global_position
	var area_unlocked := _pos_unlocked(feet)
	var installation := _near_fixture() if area_unlocked else -1
	if current.night and installation >= 0 and current.manifest.sites[installation][0] == "snow_kiln" and current.combat.towers[installation].level > 0 and wood_left > 0:
		world.walker.reach_for(works[active].sites[installation].anchor.global_position)
		wood_left -= 1
		wood_carried += 1
		chronicle.gain_label.record(0,0,1)
		current.play_cue("wood")
		announce("已取出一捆干柴 · 回营火按 I 添柴")
		return true
	if area_unlocked and not current.night and collect(_near_supply()): return true
	if installation < 0 and _talk_perched_ghost(): return true
	if world.living_world and world.living_world.try_interact_e(feet, self, area_unlocked):
		mark_hint_used("living")
		return true
	if area_unlocked and _try_collect_giant_stash(true):
		return true
	if area_unlocked and not current.night and not is_focus_mode():
		var disc := discoveries.nearest()
		if disc >= 0:
			mark_hint_used("discovery")
			discoveries.open(disc)
			return true
	return false

func interact() -> void:
	if failed or finished: return
	var side := _near_side()
	if side >= 0:
		unlock_side_clue(side)
		return
	if not _pos_unlocked(world.walker.global_position): return
	var installation := _near_fixture()
	if current.night and installation >= 0 and not next_camp:
		var tower = current.combat.tower_sys
		var work: StringName = tower.night_work(installation)
		if work != &"" and tower.affordable(_work_cost(installation)):
			_start_work(installation)
			return
	if not next_camp and _operate_machine(): return
	if _try_collect_giant_stash() or next_camp: return
	if installation < 0: return
	if current.night and not current.combat.tower_sys.service_hint(installation).is_empty():
		if current.combat.service_slot(installation):
			world.walker.reach_for(works[active].sites[installation].anchor.global_position)
	else:
		_start_work(installation)

func _work_cost(index: int) -> Vector2i:
	var slot = current.combat.towers[index]
	if current.night and current.combat.tower_sys.night_work(index) == &"repair":
		return current.combat.tower_sys.repair_price(index)
	var level := 1 if slot.health <= 0. else mini(3,slot.level+1)
	return current.combat.tower_sys.cost(current.support_kind[index],level,index)

func _first_watch_bone_reserve(index: int) -> int:
	if current.night or not needs_first_watch_lesson():
		return 0
	if index in [0, 1] and current.combat.towers[index].level == 0:
		return 0
	var required := 0
	for core in 2:
		if current.combat.towers[core].level > 0: continue
		required += current.combat.tower_sys.cost(current.support_kind[core], 1, core).y
	if required <= 0:
		return 0
	var ground := 0
	var nearby := wild_supplies.duplicate()
	nearby.append_array(works[active].caches)
	for supply: Dictionary in nearby:
		if not supply.available or supply.bone <= 0: continue
		var at: Vector3 = supply.node.global_position
		if world.trail_guide.point_unlocked(Vector2(at.x,at.z)): ground += int(supply.bone)
		if ground >= required: return 0
	return maxi(0, required - ground)

func _upgrade_fixture(index: int) -> bool:
	if not _leaves_first_repair_material(index, _work_cost(index)) or not current.combat.upgrade(index):
		return false
	works[active].sync()
	mark_hint_used("fixture_repair")
	_prune_tracked_materials()
	next_hud_tick = 0.0
	return true

func _leaves_first_repair_material(index: int, price: Vector2i) -> bool:
	if current.night or price.y == 0 or not needs_first_watch_lesson():
		return true
	if index in [0, 1] and current.combat.towers[index].level == 0:
		return true
	var required := 0
	var missing_work := ""
	for core in 2:
		if current.combat.towers[core].level > 0: continue
		required += current.combat.tower_sys.cost(current.support_kind[core], 1, core).y
		missing_work = current.support_name[core]
	var recoverable: int = run.bone - price.y
	if recoverable >= required: return true
	var nearby := wild_supplies.duplicate()
	nearby.append_array(works[active].caches)
	for supply: Dictionary in nearby:
		if not supply.available or supply.bone <= 0: continue
		var at: Vector3 = supply.node.global_position
		if world.trail_guide.point_unlocked(Vector2(at.x,at.z)): recoverable += int(supply.bone)
		if recoverable >= required: return true
	interaction_feedback("建造物资", "先留 %d 骨材修%s" % [required, missing_work])
	return false

func _start_work(index: int) -> void:
	var slot = current.combat.towers[index]
	var site: Array = current.manifest.sites[index]
	var tower = current.combat.tower_sys
	var night_action: StringName = tower.night_work(index) if current.night else &""
	if current.night and night_action == &"": return
	if not current.night and index in current.ring_slot_indices and (slot.level == 0 or slot.health <= 0.):
		return
	if work_site >= 0 or (not current.night and slot.level == 3 and slot.health > 0.):
		return
	if slot.level == 0 and site[6] != "" and not has_part(site[6]):
		current.play_cue("refused")
		var part_name := str(site[6])
		var marked_parts := _track_missing_material("part", part_name, Vector2i.ZERO)
		interaction_feedback("建造物资", ("缺少 %s · 地图已标金色「件」菱形" % part_name) if marked_parts > 0 else ("缺少 %s · 请沿附近道路搜寻" % part_name))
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
		_track_missing_material(kind, "", price)
		if slot.level >= 1 and slot.health > 0.0 and night_action != &"repair" and not cleared_sites.has(current.manifest.id):
			interaction_feedback("建造物资", "%s还缺 %s" % [tower.upgrade_label(index), " / ".join(need_parts)])
			return
		var marks: Array = world.minimap.tracked_materials
		var hint := "当前区域没有剩余物资，可守夜获得补给"
		if not marks.is_empty():
			hint = "地图筛选中开启「目标」查看物资" if not world.trail_guide.is_layer_visible("tracked") else "按 M 查看%s" % icon_hint
		if kind == "bone":
			var total := 0
			for mark in marks: total += int(mark.get("bone", 0))
			hint = "当前区域可拾取 %d 骨材 · %s" % [total, hint] if total > 0 else hint
		if kind == "bone" and current.manifest.id == "fallen_king" and current.combat.towers[index].level > 0 and current.combat.towers[1].level == 0:
			hint += "。先留 %d 骨材修弩床，围栏可以稍后升级" % tower.cost("ballista",1,1).y
		_offer_supply_run()
		interaction_feedback("建造物资", "缺 %s · %s" % [" / ".join(need_parts), hint])
		return
	if not _leaves_first_repair_material(index,price): return
	if not current.night and active <= 1 and slot.level >= 1 and slot.health > 0.0 and not guide.seen("tip/supply_budget"):
		show_catalog_tip("supply_budget")
	world.walker.face_point(works[active].sites[index].anchor.global_position)
	work_site = index
	night_work_action = night_action
	work_elapsed = 0.
	next_hud_tick = 0.
	current.play_cue("hammer")

func _step_work(delta: float,reading: bool) -> void:
	if work_site < 0:
		return
	if reading or next_camp or failed or finished or current.ended or (night_work_action != &"") != current.night or _near_fixture() != work_site:
		work_site = -1
		return
	var last_beat := floori(work_elapsed/.54)
	work_elapsed += delta
	if work_elapsed >= WORK_SECONDS:
		var index := work_site
		work_site = -1
		match night_work_action:
			"repair": current.combat.tower_sys.repair(index)
			"upgrade": _upgrade_fixture(index)
			_: repair_installation(index)
	elif floori(work_elapsed/.54) > last_beat:
		current.play_cue("hammer")

func begin_night(_from_trial := false) -> bool:
	if world.in_overview or not _can_choose_camp():
		return false
	_recognize_nearby_camp()
	current.player = current.field_point(world.walker.global_position)
	if current.player.length() > HEARTH_REACH:
		return false
	if not first_night_ready():
		if current.combat.towers[0].level <= 0:
			notice("请先建造围栏", "靠近西侧缺口或按 T 修好一阶围栏，再备战守夜。", "refused", 1)
		else:
			notice("请先修好旧弩床", "备好弩机零件，靠近旧弩床修缮。", "refused", 1)
		return false
	_set_build_mode(false, true)
	if is_instance_valid(world.trail_guide) and world.trail_guide.difficulty_tier > 0:
		hard_mode = true
		extreme_mode = world.trail_guide.difficulty_tier == 2
	if is_instance_valid(world.giant_relics):
		world.giant_relics.sync_region_locks(world.trail_guide, true)
	mark_hint_used("hearth_night")
	_clear_announcements()
	gained_oath = ""
	watch_serial = int(completed_watches.get(current.manifest.id, 0)) + 1
	Checkpoint.write(self,"dusk")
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
	guide.night_started()
	if active == 1:
		show_catalog_tip("combat_art_1")
	elif active == 2:
		show_catalog_tip("combat_art_2")
	elif active == 4:
		show_catalog_tip("combat_art_3")
	return true

func _finish_night(success: bool,field: Field) -> void:
	if field != current: return
	cancel_pointer_charge()
	_clear_announcements()
	if not success:
		failed = true
		notice("营火失守", "按 Enter 回到本关点火前的营火", "lost")
		return
	_begin_retreat()

func _begin_retreat() -> void:
	retreat_left = RETREAT_SECONDS
	Checkpoint.write(self, "retreat")
	if not current.boss_slain_title.is_empty():
		notice("首领已伏诛 · 破晓守成", "【%s】已被击溃，晨光驱散残夜。" % current.boss_slain_title, "", 0, "守住了")
	else:
		notice("守住了", "父亲守过的这团火，今夜你守住了。" if active == 0 and not cleared_sites.has(current.manifest.id) else "敌潮退去，营火仍亮。", "")

func _finish_retreat() -> void:
	var reward := forced_oath()
	if not reward.is_empty() and reward not in run.oaths:
		Checkpoint.write(self, "forge")
		_open_forge(reward)
	else:
		_begin_dawn()

func _begin_dawn() -> void:
	if current.manifest.id == "obsidian_wall" and not cleared_sites.has("obsidian_wall"):
		ending_score.start_journey()
	dawn_left = DAWN_SECONDS
	Checkpoint.write(self,"dawn")
	current.play_cue("dawn")


func _difficulty_clear_bonus() -> Vector2i:
	var tier := 2 if extreme_mode else int(hard_mode)
	return Vector2i(8 * tier, 5 * tier)

func _grant_night_supplies(field: Field) -> void:
	var receipt := night_key()
	if rewarded.has(receipt): return
	rewarded[receipt] = true
	if field.herald_slain and field.manifest.id=="obsidian_wall" and "北墙誓物" not in run.relics:
		run.relics.append("北墙誓物")
		announce("已斩杀永夜先驱 · 获得北墙誓物，后续守夜耗油降低 15%")
	if field.elite and not field.optional and not cleared_sites.has(field.manifest.id):
		run.grant_next_relic()
	run.ally = false
	run.speed_bonus = 0.
	field.combat.set_watch_ally(false)
	var replay := cleared_sites.has(field.manifest.id)
	var biome_embers: int = field.biome * 3 + (10 if replay else 0)
	var biome_bones: int = field.biome * 2 + (3 if replay else 0)
	var bonus := _difficulty_clear_bonus()
	run.gain_materials(bonus.x + (16 if field.elite else 10) + biome_embers + (10 if "极北余辉" in run.relics else 0) + (18 if "空壳骨匣" in run.relics else 0), bonus.y + (8 if field.elite else 6) + biome_bones + (10 if "骨匠契印" in run.relics else 0) + (12 if "空壳骨匣" in run.relics else 0))
	if "守火铜环" in run.relics:
		field.heal_fire(12.)

func grant_main_clear_training() -> int:
	var target := 0
	for i in Sites.MAIN_COUNT:
		if cleared_sites.has(Sites.CAMPS[i].id):
			target = Sites.MAIN_CLEAR_RANKS[i]
	var relics_found := 0
	for relic: Dictionary in world.giant_relics.pois:
		if relic.collected: relics_found += 1
	var bonus_watches := 0
	for id: String in completed_watches:
		var main_first := int(Sites.index_of(id) < Sites.MAIN_COUNT and cleared_sites.has(id))
		bonus_watches += maxi(0, int(completed_watches[id]) - main_first)
	target += mini(6, floori(relics_found / 4.0)) + mini(2, bonus_watches)
	target = mini(legacy.Lessons.SLOT_COUNT * legacy.Lessons.MAX_RANK, target)
	var missing := maxi(0, target - legacy.respec_cost - legacy.total_ranks())
	legacy.pending += missing
	return missing

func _reward_night(field: Field) -> void:
	if not field.ended: return
	var id: String = field.manifest.id
	var first_clear := not cleared_sites.has(id)
	var march_on := first_clear and not field.optional and active == chapter and active + 1 < Sites.MAIN_COUNT
	var surviving_fire := field.fire_hp
	var previous_supplies := Vector2i(run.embers,run.bone)
	var previous_relics: Array = run.relics.duplicate()
	var learned_plan := first_clear and id == "wreck" and int(run.blueprints.get("barricade",1)) < 2
	var met_goal := hard_goal_met()
	_grant_night_supplies(field)
	completed_watches[id] = int(completed_watches.get(id, 0)) + 1
	if first_clear or not hard_mode:
		cleared_sites[id] = int(cleared_sites.get(id,0)) + 1
	var growth := grant_main_clear_training()
	var best: Dictionary = legacy.challenges.get(id, {})
	if hard_mode and met_goal:
		best["fire"] = maxf(float(best.get("fire", 0.)), surviving_fire)
		var wins: Dictionary = best.get("wins", {})
		var victory := "%d/%s" % [legacy.seed_value, night_key()]
		if not wins.has(victory):
			wins[victory] = true
			best["wins"] = wins
			best["clears"] = int(best.get("clears", 0)) + 1
	legacy.challenges[id] = best
	var new_specials: Array[String] = []
	var unlocked_ghost := false
	if first_clear:
		if id == "wreck": run.blueprints["barricade"] = maxi(2,run.blueprints.get("barricade",1))
		if id == "wood_outpost":
			if "巡夜油芯" not in run.relics: run.relics.append("巡夜油芯")
			if legacy.unlock_ghost_companion():
				unlocked_ghost = true
		for mat_id: String in Specials.side_camp_rewards(id):
			if legacy.grant_special_material(mat_id):
				new_specials.append(mat_id)
	if extreme_mode or not first_clear:
		if extreme_mode:
			var ext_id := Specials.next_extreme_reward(legacy.special_materials)
			if not ext_id.is_empty() and legacy.grant_special_material(ext_id):
				new_specials.append(ext_id)
		if not first_clear and new_specials.is_empty():
			var revisit_id := Specials.next_revisit_reward(legacy.special_materials)
			if not revisit_id.is_empty() and legacy.grant_special_material(revisit_id):
				new_specials.append(revisit_id)
	if hard_mode and legacy.grant_special_material("second_watch_note"):
		new_specials.append("second_watch_note")
	if is_instance_valid(ghost_companion):
		ghost_companion.clear_bolts()
	sync_ghost_companion(unlocked_ghost)

	field.ended = false
	field.heal_fire(48.)
	field.oil = minf(100.,field.oil+48.)
	field.combat.player_hp = field.combat.player_hp_max
	field.lantern_on = false
	if not march_on:
		world.walker.place_at_world(safe_camp_stand(field))
		field.player = field.field_point(world.walker.global_position)
		world.focus = world.walker.position
		world.update_camera(1.)
	_apply_camp_state(active)
	_refresh_map_access()
	var fire_grade := "★ 金火守成" if surviving_fire >= 70.0 else ("暖火守成" if surviving_fire >= 40.0 else "残火守成")
	if surviving_fire >= 70.0:
		run.gain_materials(4, 0)
	var bullets := PackedStringArray(["%s · 守成火势 %d" % [fire_grade, ceili(surviving_fire)]])
	var supplies := Vector2i(run.embers,run.bone) - previous_supplies
	if supplies != Vector2i.ZERO:
		bullets.append("余烬 +%d%s" % [supplies.x, "（含金火奖励 +4）" if surviving_fire >= 70.0 else ""])
		bullets.append("骨材 +%d" % supplies.y)
		if hard_mode:
			var bonus := _difficulty_clear_bonus()
			bullets.append("以上含难度加成：余烬 +%d、骨材 +%d" % [bonus.x, bonus.y])
	else:
		bullets.append("守成补给已领取")
	if growth > 0: bullets.append("守成补足 %d 次装备升级" % growth)
	if learned_plan: bullets.append("取得二阶围栏图纸")
	for relic: String in run.relics:
		if relic not in previous_relics: bullets.append("取得" + relic)
	if unlocked_ghost:
		bullets.append("结伴幻想生物「烛影小灵」")
	var groups := {}
	for mat_id: String in new_specials:
		var item := Specials.get_item(mat_id)
		var category := str(item.category)
		if not groups.has(category): groups[category] = PackedStringArray()
		groups[category].append(str(item.name))
	var reward_lines := PackedStringArray()
	for category: String in groups:
		var label := "皮肤" if category == "skin" else Specials.category_label(category)
		reward_lines.append("获得%s　%s" % [label, "、".join(groups[category])])
	bullets.append_array(reward_lines)
	var summary := "　·　".join(bullets) + "。"
	if hard_mode:
		if id == "ossuary_hunt":
			summary += "双巨尸 %d/2，%s。" % [mini(field.hard_giants_slain,2),"挑战达成" if met_goal else "目标未达成，可再次挑战"]
		else:
			summary += "增援敌潮挑战达成。"
		if best.has("fire"): summary += "最佳火势 %d。" % ceili(best.fire)
	rewarded[night_key()] = {"summary":summary,"oath":gained_oath}
	for index: int in Sites.SIDE_CLUES:
		if first_clear and Sites.SIDE_CLUES[index][0] == active:
			quest_notice("side/%d" % index, "支线线索 · " + str(Sites.SIDE_CLUES[index][2]), "白天靠近标记位置后按 E 调查。")
	if not march_on:
		var can_equip_skin := legacy.ghost_companion and (unlocked_ghost or groups.has("skin"))
		if learned_plan: reward_lines.append("解锁图纸　二阶围栏")
		for relic: String in run.relics:
			if relic not in previous_relics and not unlocked_ghost:
				reward_lines.append("获得遗物　" + relic)
		notice("结伴幻想生物「烛影小灵」" if unlocked_ghost else "%s守成" % field.manifest.title,
			"\n".join(reward_lines), "dawn", 2, "outfit_reward" if can_equip_skin else "camp_settlement")
	if first_clear and id == "obsidian_wall":
		_record_history("凯旋")
		_begin_stele_walk()
	elif march_on:
		select_site(active + 1, true)
	else:
		Checkpoint.write(self, "day")

func _stele_point() -> Vector3:
	var xz := Layout.pixels_to_world(Layout.STELE_PIXEL)
	return Vector3(xz.x, Field.Relief.height_at(xz), xz.y)

func _stele_stand() -> Vector3:
	var point := _stele_point() + Vector3.BACK * 3.35
	point.y = Field.Relief.height_at(Vector2(point.x, point.z)) + .08
	return point

func _begin_stele_walk() -> void:
	ending_score.start_journey()
	walking_to_stele = true
	march_save_left = 4.
	cancel_pointer_charge()
	world.walker.reading_atlas = false
	escort.start(world.walker, world.trail_guide, _stele_stand(), Sites.index_of("snow_stele"))
	_clear_announcements()
	_refresh_hud()
	Checkpoint.write(self, "stele_walk")

func _show_stele_ending() -> void:
	if is_instance_valid(ending): return
	if walking_to_stele: escort.stop(world.walker)
	walking_to_stele = false
	_in_locked_zone = false
	finished = true
	world.walker.place_at_world(_stele_stand())
	world.walker.face_point(_stele_point())
	sync_ghost_companion(true)
	world.walker.reading_atlas = true
	world.focus = world.walker.position
	world.update_camera(1.)
	current.play_cue("dawn")
	var glow := OmniLight3D.new()
	world.add_child(glow)
	glow.global_position = world.walker.global_position + Vector3.UP
	glow.light_color = Color("#ffcc83")
	glow.light_energy = 0.
	glow.omni_range = 4.
	var rise := glow.create_tween()
	rise.tween_property(glow, "light_energy", 5., .4)
	rise.tween_property(glow, "global_position", _stele_point() + Vector3(0., 1.2, .75), .75)
	rise.tween_property(glow, "global_position", _stele_point() + Vector3(0., 3.8, .75), 1.3)
	rise.tween_property(glow, "light_energy", 0., 1.4)
	rise.tween_callback(glow.queue_free)
	_refresh_hud()
	_open_ending_cards(false)
	Checkpoint.write(self, "stele_ending")

func _open_ending_cards(replay: bool) -> void:
	if is_instance_valid(ending): return
	ending = Epilogue.new()
	ending.layer = world.hud.layer + 1
	world.add_child(ending)
	world.hud.hide()
	ending.dismissed.connect(close_stele_ending, CONNECT_ONE_SHOT)
	ending.saves_requested.connect(func():
		close_stele_ending()
		_open_saves(), CONNECT_ONE_SHOT)
	ending.page_started.connect(ending_score.score_page)
	ending.readings_finished.connect(ending_score.finish)
	ending.open(replay)

func close_stele_ending() -> void:
	ending_score.finish()
	if is_instance_valid(ending):
		ending.hide()
		ending.queue_free()
		ending = null
		world.hud.show()
	if not finished: return
	finished = false
	ending_seen = true
	world.walker.reading_atlas = false
	next_hud_tick = 0.
	_refresh_hud()
	Checkpoint.write(self, "day")

func _open_forge(forced: String) -> void:
	forge = Forge.instantiate()
	mount_forge(forge)
	forge.chosen.connect(_receive_oath,CONNECT_ONE_SHOT)
	forge.configure(run,forced,legacy.credits>0,self,night_key())

func mount_forge(panel: Control) -> void:
	var overlay := CanvasLayer.new()
	overlay.layer = world.hud.layer + 1
	# Keep the real camp in the back buffer, including the fire and moving light.
	# The minimap and location labels belong to ordinary gameplay.
	world.add_child(overlay)
	world.hud.hide()
	overlay.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.tree_exiting.connect(func():
		if is_instance_valid(world.hud):
			world.hud.show()
		overlay.queue_free(), CONNECT_ONE_SHOT)
	forge_opened.emit(panel)

func _receive_oath(id: String) -> void:
	if not is_instance_valid(forge) or id != forced_oath():
		return
	gained_oath = id
	record_oath(id, str(current.manifest.title) + (" · " + Sites.challenge_title(active) if hard_mode and cleared_sites.has(current.manifest.id) else " · 首次守成"))
	forge.queue_free()
	forge = null
	_begin_dawn()

func record_oath(id: String, source: String) -> void:
	if not OathDatabase.OATHS.has(id): return
	run.add_oath(id)
	legacy.oath_archive[id] = source

func night_key() -> String:
	return "%d/%s/watch-%d"%[run.cycle,current.manifest.id,watch_serial]

func hard_goal_met() -> bool:
	return current.manifest.id != "ossuary_hunt" or current.hard_giants_slain >= 2

func forced_oath() -> String:
	if not cleared_sites.has(current.manifest.id):
		return Sites.oath_for(active)
	if hard_mode and not hard_goal_met(): return ""
	return Sites.oath_for(active, hard_mode)

func open_training() -> void:
	if current.night and current.night_age < current.next_training_at: return
	if is_instance_valid(training) or current.ended or next_camp or not legacy.can_train(): return
	cancel_pointer_charge()
	training = preload("res://scripts/valley/VigilTraining.gd").new()
	world.hud.add_child(training)
	training.open(self)

func retry() -> void:
	if failed: _restart_camp()

func restart_run() -> void:
	_new_expedition(false)

func continue_cycle() -> void:
	if cycle_complete():
		_new_expedition(true)

func _new_expedition(_next_cycle: bool) -> void:
	if is_instance_valid(settings): _close_settings()
	if is_instance_valid(tip_overlay): dismiss_tip_card()
	if is_instance_valid(training):
		training.queue_free()
		training = null
	if is_instance_valid(forge):
		forge.queue_free()
		forge = null
	if is_instance_valid(discoveries.overlay): discoveries.close()
	if not cycle_complete(): _record_history("重开")
	run.start_valley_expedition(1, {})
	legacy.start_expedition()
	reset_land()
	world.trail_guide.set_difficulty_tier(0)
	sync_ghost_companion(true)
	announce("全新流派远征已从锈剑营火出发（图鉴、手记与小灵外观已保留）。")

func reset_land() -> void:
	ending_score.finish()
	if walking_to_stele: escort.stop(world.walker)
	walking_to_stele = false
	ending_seen = false
	if next_camp: escort.stop(world.walker)
	build_mode = false
	_end_cooking()
	_end_relic_holds(false)
	_sync_focus_markers()
	_clear_announcements()
	retreat_left = 0.
	dawn_left = 0.
	work_site = -1
	watch_serial = 1
	gained_oath = ""
	hard_mode = false
	extreme_mode = false
	cleared_sites.clear()
	completed_watches.clear()
	_clear_tracked_material()
	lesson_beat_left = 0.0
	skill_debuts.clear()
	rewarded.clear()
	pending_shield_rivet = false
	pending_horn_dread = false
	pending_wine_flame = false
	pending_cauldron_regen = false
	run_millstone_stacks = 0
	ghost_twin_bolts = false
	ghost_frost_splash = false
	ghost_soul_siphon = false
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
	forge_refresh.clear()
	for item in encounters:
		item.queue_free()
	for item in works:
		# Navigation samples the new camp before queued nodes are freed.
		item.get_parent().remove_child(item)
		item.queue_free()
	current = null
	encounters.clear()
	works.clear()
	wild_supplies.clear()
	field_supplies.clear()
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
	baseline_granted.clear()
	visited_camps.clear()
	place_at_campaign_spawn()
	world.focus = world.walker.position
	world.update_camera(1.0)
	_install_land()
	select_site(0)

func _clear_announcements() -> void:
	if is_instance_valid(chronicle) and is_instance_valid(chronicle.bulletin):
		chronicle.bulletin.hide()
	notice_left = 0.
	notice_key = ""
	notice_title = ""
	notice_body = ""
	notification = ""
	notification_time = 0.

func _on_hearth_damaged(remaining_fire: float, field: Field) -> void:
	if field != current:
		return
	if is_instance_valid(chronicle):
		chronicle.flash_campfire_hit()
	if remaining_fire > Chronicle.CAMPFIRE_LOW_HP:
		notice("篝火受击", "剩余火势 %d/100" % ceili(remaining_fire), "", 0, "hearth_hit")

func notice(title: String, body: String, cue: String, priority := 2, category := "") -> void:
	var key := category if not category.is_empty() else title
	if is_instance_valid(tip_overlay) and not tip_overlay_id.is_empty():
		dismiss_tip_card()
	notice_key = key
	notice_title = title
	notice_body = body
	notice_left = 2.0 if priority <= 2 else 2.5
	_render_bulletin()
	if current and not cue.is_empty():
		current.play_cue(cue)

func quest_notice(id: String, title: String, body: String, complete := false) -> void:
	notice(title, body, "", 0 if complete else 1, "quest/" + id)

func show_commission_complete() -> void:
	notice("委托完成", "", "", 0, "commission_complete")
	notice_left = 1.6

func _fire_warning_active() -> bool:
	return current != null and current.night and not current.ended and current.fire_hp > 0. and current.fire_hp <= Chronicle.CAMPFIRE_LOW_HP

func interaction_feedback(title: String, body := "") -> void:
	notice(title, body, "", 0)
	next_hud_tick = 0.0

func _notice_shows_live_fire() -> bool:
	return notice_key in ["hearth_hit", "fire_revive"] or (notice_key == "camp_fuel" and notice_title == "已添火")

func _render_bulletin() -> void:
	var title := notice_title
	var body := notice_body
	if notice_left > 0. and _notice_shows_live_fire():
		_shown_fire_hp = ceili(current.fire_hp)
		if notice_key == "fire_revive":
			body = "消耗 25 点火势拉回一命（本夜仅限 1 次，剩余火势 %d/100）" % _shown_fire_hp
		elif notice_key == "camp_fuel":
			body = "火势 %d/100" % _shown_fire_hp
		else:
			body = "剩余火势 %d/100" % _shown_fire_hp
	chronicle.bulletin.visible = notice_left > 0.
	chronicle.set_notice(title, body, notice_key == "commission_complete", notice_key == "outfit_reward")

func _on_field_interaction(title: String, body: String, field: Field) -> void:
	if field == current:
		interaction_feedback(title, body)

func _on_field_report(message: String, field: Field) -> void:
	if field == current:
		announce(message)

func announce(message: String) -> void:
	notification = message
	notification_time = 3.
	var bits := message.split(" · ",false,1)
	if bits.is_empty(): return
	var title := str(bits[0]).strip_edges()
	var body := str(bits[1]).strip_edges() if bits.size() > 1 else ""
	var priority := 1
	var category := title
	var cue := ""
	if "危急" in title or "火势偏低" in title or "挽回了你" in title:
		priority = 4
		category = "fire"
		cue = "wave" if "偏低" in title else ""
	elif "雾" in title or "沙暴" in title or "裂隙脉冲" in title:
		priority = 2
		category = "weather"
		cue = "weather"
	elif "首领" in title or "来敌" in title or "有暗影" in title:
		priority = 2
		category = "enemy"
		cue = "wave"
	elif "震鸣" in title or "洪流" in message or "桥升起" in title or "回拖" in title or "热浪" in title:
		priority = 2
		category = "machine"
		cue = "ui_confirm"
	elif title.begins_with("拾取"):
		priority = 0
		category = "pickup"
	if title.length() > 23:
		body = message
		title = "巡夜记录"
	notice(title,body,cue,priority,category)

func needs_first_watch_lesson() -> bool:
	return not survey and active == 0 and run.cycle == 1 and legacy.history.is_empty() and not legacy.journal.has("fire") and not cleared_sites.has(Sites.CAMPS[0].id)

func first_night_ready() -> bool:
	return not needs_first_watch_lesson() or (current.combat.towers[0].level > 0 and current.combat.towers[1].level > 0)

func nearest_open_bones() -> Vector3:
	var nearest := Vector3.INF
	var best := INF
	var pool := wild_supplies.duplicate()
	pool.append_array(works[active].caches)
	for pickup: Dictionary in pool:
		if not pickup.available or pickup.bone <= 0: continue
		var point: Vector3 = pickup.node.global_position
		if not world.trail_guide.point_unlocked(Vector2(point.x,point.z)): continue
		var dist := point.distance_squared_to(world.walker.global_position)
		if dist < best:
			best = dist
			nearest = point
	return nearest

var baseline_granted: Dictionary = {}

func _ensure_camp_baseline_supplies(index: int) -> void:
	if survey or index <= 0 or index >= encounters.size():
		return
	var field: Field = encounters[index]
	var cid := str(field.manifest.id)
	if cleared_sites.has(cid) or baseline_granted.has(cid):
		return
	var need_bone := 0
	var need_embers := 14
	for s_i in field.manifest.sites.size():
		var slot = field.combat.towers[s_i]
		if slot.level >= 1 and slot.health > 0.0:
			continue
		var p: Vector2i = field.combat.tower_sys.cost(field.support_kind[s_i], 1, s_i)
		need_bone += p.y
		need_embers += p.x
	var local_bone: int = run.bone
	var local_embers: int = run.embers
	var camp_origin := field.xz_origin
	for c: Dictionary in works[index].caches:
		if c.get("available", false):
			local_bone += int(c.get("bone", 0))
			local_embers += int(c.get("embers", 0))
	for w: Dictionary in wild_supplies:
		if not w.get("available", false):
			continue
		var wp: Vector3 = w.node.global_position
		if Vector2(wp.x, wp.z).distance_to(camp_origin) <= 55.0:
			local_bone += int(w.get("bone", 0))
			local_embers += int(w.get("embers", 0))
	var add_bone := maxi(0, need_bone - local_bone)
	var add_embers := maxi(0, need_embers - local_embers)
	if add_bone > 0 or add_embers > 0:
		baseline_granted[cid] = true
		run.gain_materials(add_embers, add_bone)
		notice("应急补给已启封", "可修建本关的一阶围栏与基础工事。", "", 1)

func _refresh_map_access() -> void:
	if survey or not world or works.size() != Sites.CAMPS.size(): return
	var open: Array[int] = []
	var history: Array[int] = []
	var hard: Array[int] = []
	var cleared: Array[int] = []
	for i in Sites.CAMPS.size():
		if cleared_sites.has(Sites.CAMPS[i].id): cleared.append(i)
		if is_site_unlocked(i): open.append(i)
		if legacy.explored.has(Sites.CAMPS[i].id): history.append(i)
		if hard_available(i): hard.append(i)
	var trail = world.trail_guide
	trail.cleared = cleared
	trail.challenge_button.disabled = not can_change_difficulty()
	trail.travel_available = not next_camp and not current.night and not current.ended and not failed
	var open_ground: Array[int] = []
	if cleared_sites.has("sandstone"): open_ground.append(Sites.index_of("wood_outpost"))
	if cycle_complete(): open_ground.append(Sites.index_of("snow_stele"))
	var tp_ready: bool = cleared_sites.has("charcoal_kilns")
	trail.set_teleport_unlocked(tp_ready)
	trail.set_camp_access(open, history, hard, open_ground, not restoring)
	trail.update_camp_preview(active)
	trail.apply_map_access(world.minimap.illustration)
	world.minimap.set_teleport_unlocked(tp_ready)
	world.minimap.set_open_camps(open)
	if is_instance_valid(world.living_world):
		world.living_world.outpost_clue_available = can_discover_side(Sites.index_of("wood_outpost"))
		world.living_world.sync_region_locks(trail, not current.night)
	if is_instance_valid(world.giant_relics):
		world.giant_relics.sync_region_locks(trail, current.night)
		world.giant_relics.step_drums(current.night)
	# Preserve local and wild pickup indices used by interactions, then add other open main camps.
	for pickup in field_supplies: pickup.node.hide()
	field_supplies.assign(works[active].caches)
	field_supplies.append_array(wild_supplies)
	var marks: Array[Dictionary] = []
	for i in open:
		for s_idx in works[i].sites.size():
			var fixture: Dictionary = works[i].sites[s_idx]
			if fixture.get("ring", false): continue
			var pos: Vector3 = fixture.anchor.global_position
			var slot = encounters[i].combat.towers[s_idx] if s_idx < encounters[i].combat.towers.size() else null
			if i != active and i in cleared and slot != null and float(slot.health) >= float(slot.max_health) - 0.05:
				continue
			marks.append({"layer":"fixtures","world":Vector2(pos.x,pos.z),"_slot":slot})
		if i != active:
			if i >= Sites.MAIN_COUNT: continue
			field_supplies.append_array(works[i].caches)
		for pickup: Dictionary in works[i].caches:
			if not pickup.available or pickup.get("watch", night_number) != night_number: continue
			if not is_instance_valid(pickup.node): continue
			var pos: Vector3 = pickup.node.global_position
			var part := false
			for spec: Array in encounters[i].manifest.sites:
				if spec[6] == pickup.name:
					part = true
					break
			if not part and int(pickup.get("bone", 0)) <= 0 and int(pickup.get("embers", 0)) <= 0:
				continue
			marks.append({"layer":"parts" if part else "supplies","world":Vector2(pos.x,pos.z),"_pickup":pickup})
	for pickup: Dictionary in wild_supplies:
		if not pickup.available or not is_instance_valid(pickup.node): continue
		if int(pickup.get("bone", 0)) <= 0 and int(pickup.get("embers", 0)) <= 0: continue
		var pos: Vector3 = pickup.node.global_position
		var xz := Vector2(pos.x,pos.z)
		if trail.point_unlocked(xz): marks.append({"layer":"supplies","world":xz,"_pickup":pickup})
	for side_i: int in Sites.SIDE_CLUES:
		if can_discover_side(side_i):
			var cp: Vector3 = side_clue_target(side_i)
			marks.append({"layer":"side_clue","world":Vector2(cp.x, cp.z),"label":"支线线索 · " + str(Sites.SIDE_CLUES[side_i][2]),"_side_idx":side_i})
	_sync_side_clue_signs()
	_apply_camp_state(active)
	trail.local_markers = marks
	trail._redraw_maps()
	if is_instance_valid(world.minimap):
		world.minimap.queue_redraw()

func elapsed_day_number() -> int:
	var nights := 0
	for count in completed_watches.values():
		nights += maxi(0, int(count))
	return nights + 1

func _refresh_hud() -> void:
	chronicle.bulletin.visible = notice_left > 0.
	chronicle.clear_world_chips()
	var action := PackedStringArray()
	var detail := ""
	var canonical_prompt := ""
	var canonical_detail := ""
	var day_no: int = elapsed_day_number()
	var phase := ("第 %d 天 · 白天" % day_no) if active < Sites.MAIN_COUNT else ("第 %d 天 · 支线" % day_no)
	var clock_region := ""
	var area_unlocked := _pos_unlocked(world.walker.global_position)
	_sync_side_clue_signs()
	var side := _near_side() if area_unlocked else -1
	var discovery := discoveries.nearest()
	var progress := _active_hud_progress()
	if is_instance_valid(respec_outline):
		respec_outline.visible = _at_respec_stele() and not failed and not is_focus_mode()
	if failed:
		phase = "失守"
		action.append("Enter  回到点火前重试")
	elif retreat_left > 0.:
		phase = "守夜结束"
	elif dawn_left > 0.:
		phase = "破晓"
	elif finished:
		phase = "主线通关"
	elif walking_to_stele:
		phase = "终章 · 归魂"
		action.append("前往东北方的雪盆孤碑　·　B 直接抵达")
	elif next_camp:
		phase = "第 %d 天 · 行军" % day_no
		action.append("B  抵达")
		var nearby := _near_supply()
		if nearby >= 0:
			var pickup := _supply_at(nearby)
			canonical_prompt = "E  拾取 " + str(pickup.name)
			chronicle.set_world_chip("object", pickup.node.global_position + Vector3.UP * .85, canonical_prompt, "", -1., Vector2(22,-26))
		elif world.living_world.near_outpost_guide(Vector2(world.walker.position.x, world.walker.position.z)):
			canonical_prompt = "E  问路"
			chronicle.set_world_chip("object", world.walker.global_position + Vector3.UP * 1.9, canonical_prompt)
	else:
		if current.night:
			var left := ceili(maxf(0.,current.watch_length-current.night_age))
			phase = "距天亮 %d:%02d" % [floori(left/60.),left%60]
		elif not area_unlocked:
			var lock_info := _region_lock_info(world.walker.global_position)
			phase = "未解锁区"
			clock_region = str(lock_info.title)
			detail = "%s · 按 B 归营" % lock_info.reason
		var fixture := _near_fixture() if area_unlocked else -1
		if fixture >= 0 and fixture < current.manifest.sites.size() and str(current.manifest.sites[fixture][4]) == "ring_gate":
			if current.player.length() < 1.85 * Field.UNITS and not (current.night and current.combat.towers[fixture].is_destroyed()):
				fixture = -1
		var supply := -1 if (current.night or not area_unlocked) else _near_supply()
		var tower = current.combat.tower_sys
		var has_world_target := false
		if _at_respec_stele():
			has_world_target = true
			canonical_prompt = "E  重选流派"
			chronicle.set_world_chip("object",_stele_point() + Vector3.UP * 2.2,canonical_prompt)
		elif work_site >= 0:
			has_world_target = true
			var wpos: Vector3 = works[active].sites[work_site].anchor.global_position + Vector3.UP * 1.15
			var working = tower.towers[work_site]
			var upgrading: bool = night_work_action == &"upgrade" or (not current.night and working.level > 0 and working.health > 0.0)
			var task: String = tower.upgrade_label(work_site) if upgrading else "修缮中"
			var title_str := str(current.support_name[work_site])
			var txt := "%s · %s" % [title_str, task]
			canonical_prompt = txt
			chronicle.set_world_chip("object", wpos, txt, "松开取消", progress, Vector2(0, -34))
		elif build_mode:
			has_world_target = true
			if _uses_e_construction_prompt():
				canonical_prompt = "E"
			elif first_build_session:
				var rp: Vector2i = current.ring_progress()
				action.append(_ring_build_instruction())
				action.append("T  退出建造（已建 %d/%d · 如要拾取请退出建造模式）" % [rp.x, rp.y])
			var b_hover := keyboard_build_slot if keyboard_build_slot >= 0 else _ring_slot_under_mouse(get_viewport().get_mouse_position())
			var b_slot_idx := b_hover if b_hover >= 0 else fixture
			if b_slot_idx >= 0 and b_slot_idx < current.manifest.sites.size():
				var b_slot = tower.towers[b_slot_idx]
				if b_slot.level >= tower.MAX_LEVEL and b_slot.health > 0.0:
					var b_pos: Vector3 = works[active].sites[b_slot_idx].anchor.global_position + Vector3.UP * 1.15
					var b_row: Array = current.manifest.sites[b_slot_idx]
					var b_txt := ""
					if str(b_row[4]) == "ring_gate":
						var mx: Vector2i = current.ring_maxed_count()
						b_txt = "整圈围栏已全部满级 Lv.3（%d/%d 段）" % [mx.x, mx.y] if current.ring_fully_upgraded() else "本段围栏已满级 Lv.3（整圈满级 %d/%d 段）" % [mx.x, mx.y]
					else:
						b_txt = "%s · 已满级 Lv.%d" % [b_row[3], tower.MAX_LEVEL]
					chronicle.set_world_chip("object", b_pos, b_txt, "", -1.0, Vector2(0, -30))
			elif supply >= 0:
				var sup_b := _supply_at(supply)
				chronicle.set_world_chip("object", sup_b.node.global_position + Vector3.UP * 0.85, "如要拾取，请先按 T 退出建造模式", "", -1.0, Vector2(22, -26))
			elif world.giant_relics != null and area_unlocked:
				var b_poi := _near_action_poi(fixture)
				if b_poi >= 0:
					var gp_b: Dictionary = world.giant_relics.pois[b_poi]
					chronicle.set_world_chip("object", gp_b.position + Vector3.UP * 1.35, "如要拾取或交互，请先按 T 退出建造模式", "", -1.0, Vector2(0, -34))
		elif _active_relic_poi() >= 0 and world.giant_relics != null:
			has_world_target = true
			var active_poi := _active_relic_poi()
			var gp: Dictionary = world.giant_relics.pois[active_poi]
			var title_short := str(gp.title).split("·")[0]
			var rpos: Vector3 = gp.position + Vector3.UP * 1.45
			var txt := ""
			if forge_poi == active_poi:
				var sweet := forge_charge >= 0.60 and forge_charge <= 0.92
				txt = "★ 金区！立刻松手 ★" if sweet else "蓄力锻锤（%d%%）" % roundi(forge_charge * 100.0)
			elif pry_poi == active_poi:
				txt = "撬拆矛箍（%d%%）" % roundi(pry_elapsed / PRY_SECONDS * 100.0)
			elif cooking_poi == active_poi:
				txt = "点燃野火（%d%%）" % mini(100, roundi(float(gp.heat) / 1.4 * 100.0)) if str(gp.get("verb", "")) == "hearth" else "引火中"
			elif scan_poi == active_poi:
				txt = "聚光探影（%d%%）" % mini(100, roundi(scan_elapsed / SCAN_SECONDS * 100.0))
			canonical_prompt = txt
			chronicle.set_world_chip("object", rpos, txt, "", progress, Vector2(0, -36))
		elif side >= 0:
			has_world_target = true
			var full := "E 或右键  调查" + str(Sites.SIDE_CLUES[side][2])
			canonical_prompt = full
			chronicle.set_world_chip("object", side_clue_target(side) + Vector3.UP * 1.15, hint_for("side_clue", full, "E  调查"), "", -1.0, Vector2(0, -32))
		elif supply >= 0:
			has_world_target = true
			var sup := _supply_at(supply)
			var full := "E  拾取 " + str(sup.name)
			canonical_prompt = full
			var spos: Vector3 = sup.node.global_position + Vector3.UP * 0.85
			chronicle.set_world_chip("object", spos, hint_for("pickup", full, "E  拾取"), "", -1.0, Vector2(22, -26))
		elif fixture >= 0:
			var row: Array = current.manifest.sites[fixture]
			var slot = current.combat.towers[fixture]
			var fpos: Vector3 = works[active].sites[fixture].anchor.global_position + Vector3.UP * 1.15
			var f_full := ""
			var f_short := ""
			var f_sub := ""
			var f_sub_full := ""
			var f_cat := "fixture_repair"
			var f_missing := false
			var construction_hold := "E" if _uses_e_construction_prompt() else "长按 E 或右键"
			if current.night:
				var work: StringName = tower.night_work(fixture)
				var night_parts := PackedStringArray()
				var machine_ready: bool = fixture == 0 and current.near_machine()
				if row[0]=="snow_kiln" and slot.level>0 and wood_left>0:
					night_parts.append("E  取柴（剩 %d）" % wood_left)
				if work != &"":
					if work == &"upgrade":
						var n_price := _work_cost(fixture)
						var n_next: int = slot.level + 1
						if tower.affordable(n_price):
							f_full = "%s  %s%s" % [construction_hold, row[3], tower.upgrade_label(fixture)]
							f_sub_full = tower.price_text(n_price) + " · " + tower.upgrade_effect(fixture)
							night_parts.append(f_full)
						else:
							var n_short := (n_price - Vector2i(run.embers, run.bone)).max(Vector2i.ZERO)
							var n_miss := PackedStringArray()
							if n_short.x > 0: n_miss.append("余烬 ×%d" % n_short.x)
							if n_short.y > 0: n_miss.append("骨材 ×%d" % n_short.y)
							if not machine_ready and night_parts.is_empty() and tower.service_hint(fixture).is_empty():
								f_missing = true
								f_short = "缺 %s（升至 Lv.%d）" % [" / ".join(n_miss), n_next]
								var n_kind := "both" if (n_short.x > 0 and n_short.y > 0) else ("embers" if n_short.x > 0 else "bone")
								if tracked_kind != n_kind or tracked_price != n_price:
									_track_missing_material(n_kind, "", n_price)
					else:
						var n_price := _work_cost(fixture)
						var hint_s: String = tower.slot_hint(fixture,true)
						f_full = construction_hold + hint_s.substr(1)
						if not tower.affordable(n_price):
							var n_miss := PackedStringArray()
							if n_price.x > run.embers: n_miss.append("余烬 ×%d" % (n_price.x - run.embers))
							if n_price.y > run.bone: n_miss.append("骨材 ×%d" % (n_price.y - run.bone))
							if not machine_ready and night_parts.is_empty() and tower.service_hint(fixture).is_empty():
								f_missing = true
								f_short = "缺 " + " / ".join(n_miss)
								var n_kind := "both" if (n_price.x > run.embers and n_price.y > run.bone) else ("embers" if n_price.x > run.embers else "bone")
								if tracked_kind != n_kind or tracked_price != n_price:
									_track_missing_material(n_kind, "", n_price)
						else:
							night_parts.append(f_full)
				var service: String = "" if machine_ready else tower.service_hint(fixture)
				if machine_ready:
					night_parts.append(current.machine_hint())
				if not service.is_empty():
					night_parts.append(("短按 " if work != &"" and not f_missing else "") + "E 或右键" + service.substr(1))
				if not f_missing and not night_parts.is_empty():
					f_full = "  ·  ".join(night_parts)
					var short_parts := PackedStringArray()
					if row[0] == "snow_kiln" and wood_left > 0 and slot.level > 0:
						short_parts.append("E  取柴")
					if work != &"" and f_full.contains("长按"):
						short_parts.append("长按 E  " + ("升级" if work == &"upgrade" else "修缮"))
					if machine_ready:
						short_parts.append(current.machine_hint())
					if not service.is_empty():
						var verb: String = {"sluice": "开闸", "relight": "点火", "ignite": "引燃"}[tower.service_action(fixture)]
						short_parts.append("E  " + verb)
					f_short = "  ·  ".join(short_parts)
					f_cat = "fixture_repair" if work != &"" else "fixture_use"
					if work == &"upgrade" and not guide.seen("used/fixture_repair"):
						f_sub = f_sub_full
			elif slot.level < 3 or slot.health <= 0.:
				var is_ring: bool = str(row[4]) == "ring_gate"
				var is_ring_unbuilt: bool = is_ring and (slot.level == 0 or slot.health <= 0.0)
				if is_ring_unbuilt:
					f_full = "T  建造围栏"
					f_short = "T  建造"
					f_cat = "hearth_build"
				elif slot.level > 0 and slot.health > 0.0:
					var next_lv: int = slot.level + 1
					var d_price := _work_cost(fixture)
					var available := Vector2i(run.embers, maxi(0, run.bone - _first_watch_bone_reserve(fixture)))
					var short := (d_price - available).max(Vector2i.ZERO)
					var seg_no: int = current.ring_segment_index(fixture) if is_ring else 0
					var seg_total: int = current.ring_slot_indices.size()
					var seg_name := ("本段围栏（第 %d/%d 段）" % [seg_no, seg_total]) if is_ring else str(row[3])
					if short == Vector2i.ZERO:
						f_full = "%s  %s%s" % [construction_hold, seg_name, tower.upgrade_label(fixture)]
						f_short = ("长按 E  升级本段（Lv.%d→%d）" % [slot.level, next_lv]) if is_ring else "长按 E  升级"
						f_sub_full = tower.upgrade_effect(fixture) + " · " + tower.price_text(d_price)
						if not guide.seen("used/fixture_repair"):
							f_sub = f_sub_full
					else:
						f_missing = true
						var d_miss := PackedStringArray()
						if short.x > 0: d_miss.append("余烬 ×%d" % short.x)
						if short.y > 0: d_miss.append("骨材 ×%d" % short.y)
						f_short = ("缺 %s（本段升至 Lv.%d）" if is_ring else "缺 %s（升至 Lv.%d）") % [" / ".join(d_miss), next_lv]
						f_sub_full = "升至 Lv.%d 还差 %s" % [next_lv, " / ".join(d_miss)]
						var d_kind := "both" if (short.x > 0 and short.y > 0) else ("embers" if short.x > 0 else "bone")
						if tracked_kind != d_kind or tracked_price != d_price:
							_track_missing_material(d_kind, "", d_price)
				else:
					var text: String = "修复" + str(row[3])
					f_full = construction_hold + "  " + text
					f_short = "长按 E  修缮"
					var d_price := _work_cost(fixture)
					var price_str := tower.price_text(d_price)
					if slot.level == 0 and row[6] != "" and not has_part(row[6]):
						f_missing = true
						f_short = "缺 " + str(row[6])
						f_sub_full = price_str + " · 缺" + str(row[6])
						if tracked_kind != "part" or tracked_name != str(row[6]):
							_track_missing_material("part", str(row[6]), Vector2i.ZERO)
					elif not tower.affordable(d_price):
						f_missing = true
						var d_miss := PackedStringArray()
						if d_price.x > run.embers: d_miss.append("余烬 ×%d" % (d_price.x - run.embers))
						if d_price.y > run.bone: d_miss.append("骨材 ×%d" % (d_price.y - run.bone))
						f_short = "缺 " + " / ".join(d_miss)
						f_sub_full = current.fixture_purpose(fixture) + " · " + price_str
						var d_kind := "both" if (d_price.x > run.embers and d_price.y > run.bone) else ("embers" if d_price.x > run.embers else "bone")
						if tracked_kind != d_kind or tracked_price != d_price:
							_track_missing_material(d_kind, "", d_price)
					else:
						f_sub_full = current.fixture_purpose(fixture) + " · " + price_str
						if not guide.seen("used/fixture_repair"):
							f_sub = f_sub_full
			# Global UI Silence Rule: when a fixture/barricade is maxed Lv.3 & undamaged with no active action,
			# show NO world UI chip at all (only show actionable repair/upgrade/mechanism prompts).
			if not f_full.is_empty() or f_missing:
				has_world_target = true
				canonical_prompt = f_full if not f_full.is_empty() else f_short
				canonical_detail = f_sub_full if not f_sub_full.is_empty() else f_sub
				var chip_txt := f_short if f_missing else hint_for(f_cat, f_full, f_short)
				var use_compact_e := _uses_e_construction_prompt() and f_cat == "fixture_repair" and not f_missing and not f_full.contains("  ·  ")
				if use_compact_e:
					chip_txt = "E"
					f_sub = ""
					canonical_prompt = "E"
					canonical_detail = ""
				if f_cat != "hearth_build" and not use_compact_e:
					chronicle.set_world_chip("object", fpos, chip_txt, "" if f_missing else f_sub, -1.0, Vector2(28, -28))
		elif discovery >= 0:
			has_world_target = true
			var full := "G  调查" + str(discoveries.PLACES[discovery][0])
			canonical_prompt = full
			var dpos: Vector3 = discoveries.signs[discovery].global_position + Vector3.UP * 0.4
			chronicle.set_world_chip("object", dpos, hint_for("discovery", full, "G  调查"), "", -1.0, Vector2(0, -28))
		elif area_unlocked and current.near_machine():
			has_world_target = true
			var full := str(current.machine_hint())
			canonical_prompt = full
			chronicle.set_world_chip("object", current.floor_at(current.combat.towers[0].position, 1.35), full, "", -1.0, Vector2(28, -24), "fixture")
		elif area_unlocked and current.can_ring_jaw():
			has_world_target = true
			var full := "E 或右键  拉响颌骨" if current.echo_cooldown <= 0. else "鸣索冷却 %d 秒" % ceili(current.echo_cooldown)
			canonical_prompt = full
			var jpos: Vector3 = works[active].sites[0].anchor.global_position + Vector3.UP * 1.35
			chronicle.set_world_chip("object", jpos, hint_for("fixture_use", full, "E  鸣索") if current.echo_cooldown <= 0. else full, "", -1.0, Vector2(26, -26))
		elif area_unlocked and current.manifest.has("lever") and has_part("吊桥铁链") and current.hazards.bridge_cooldown <= 0. and current.player.distance_to(current.to_field(current.manifest.lever)) < HEARTH_REACH:
			has_world_target = true
			var full := "E 或右键  吊桥绞盘"
			canonical_prompt = full
			var lpos: Vector3 = current.floor_at(current.to_field(current.manifest.lever), 1.2)
			chronicle.set_world_chip("object", lpos, hint_for("fixture_use", full, "E  放桥"), "", -1.0, Vector2(26, -26))
		elif world.giant_relics != null and area_unlocked:
			var poi_idx := _near_action_poi(fixture)
			var nearby_drum: int = world.giant_relics.nearest_war_drum(world.walker.global_position)
			if poi_idx < 0 and nearby_drum >= 0 and (current.night or not world.giant_relics.pois[nearby_drum].collected):
				poi_idx = nearby_drum
			if poi_idx >= 0:
				var gp: Dictionary = world.giant_relics.pois[poi_idx]
				var verb := str(gp.get("verb", "search"))
				var title_short := str(gp.title).split("·")[0]
				var rpos: Vector3 = gp.position + Vector3.UP * 1.35
				var g_full := ""
				var g_short := ""
				var g_cat := "relic_" + verb
				if verb in ["salvage", "lantern", "forge", "pry", "hearth", "scan"] and current.night:
					pass
				elif verb == "forge":
					g_full = "长按 E 或右键  重锤%s（已锤 %d/%d 次）" % [title_short, int(gp.hits), int(gp.hits_need)]
					g_short = "长按 E  锻锤（%d/%d）" % [int(gp.hits), int(gp.hits_need)]
				elif verb == "drum":
					var on_drum := _standing_drum(world.walker.global_position) == poi_idx
					if on_drum:
						mark_hint_used("relic_drum_climb")
					if gp.cooldown > 0.0:
						g_full = "战鼓冷却　%d 秒" % ceili(gp.cooldown)
						g_short = g_full
					elif current.night or on_drum:
						g_full = "J 或左键  在鼓旁挥剑，震退敌人" if current.night else "按 Space 跳起落在鼓面（俯冲落地也可），或 J / 左键击鼓（%d/%d）" % [int(gp.hits), int(gp.hits_need)]
						g_short = "Space 跳击 / J 击鼓" if not current.night else "J 或左键  击鼓"
					else:
						g_cat = "relic_drum_climb"
						g_full = "长按 Space  登上鼓面"
						g_short = "长按 Space  攀爬"
				elif verb == "pry":
					g_full = "长按 E 或右键  撬拆%s" % title_short
					g_short = "长按 E  撬拆"
				elif verb == "hearth":
					g_full = "长按 E 或右键  点燃%s" % title_short
					g_short = "长按 E  生火"
				elif verb == "scan":
					g_full = "长按 R  探查%s" % title_short
					g_short = "长按 R  探查"
				elif gp.kind == "cauldron":
					g_full = "举灯长按 E 或右键  生火熬汤"
					g_short = "长按 E  熬汤"
				elif verb == "lantern" and not current.lantern_on:
					g_full = "F  开启提灯炙热"
					g_short = "F  举灯"
				elif verb == "salvage" and int(gp.hits_need) > 1:
					g_full = "%s（%d/%d）" % [str(gp.action), int(gp.hits), int(gp.hits_need)]
					g_short = "E  采集（%d/%d）" % [int(gp.hits), int(gp.hits_need)]
				else:
					g_full = str(gp.action)
					g_short = "E  " + str({"climb":"开匣", "salvage":"采集", "search":"搜寻"}.get(verb, "探查"))
				if not g_full.is_empty():
					has_world_target = true
					canonical_prompt = g_full
					chronicle.set_world_chip("object", rpos, hint_for(g_cat, g_full, g_short), "", -1.0, Vector2(0, -34))
			elif current.night:
				var jar_idx: int = world.giant_relics.nearest_cracked_jar(world.walker.global_position)
				if jar_idx >= 0:
					has_world_target = true
					var jar: Dictionary = world.giant_relics.cracked_jars[jar_idx]
					var full := "J 或左键  击破油罐（%d/4）" % int(jar.hits)
					canonical_prompt = full
					chronicle.set_world_chip("object", jar.position + Vector3.UP * 1.15, hint_for("relic_jar", full, "J 或左键  击破（%d/4）" % int(jar.hits)), "", -1.0, Vector2(24, -24))
			else:
				var climb_hint: Dictionary = world.giant_relics.near_climb_hint(world.walker.global_position)
				if not climb_hint.is_empty():
					has_world_target = true
					var is_wheel := str(climb_hint.get("kind", "")) == "cart_wheel"
					var full := "长按 Space  攀爬巨轮（登顶按 E 开匣）" if is_wheel else "长按 Space  攀爬（登顶按 E 拾取）"
					canonical_prompt = full
					chronicle.set_world_chip("object", world.walker.global_position + Vector3.UP * 1.8, hint_for("relic_climb", full, "长按 Space  攀爬"), "", -1.0, Vector2(28, -22), "climb")
		if not has_world_target and _near_perched_ghost():
			has_world_target = true
			var full := "E  与烛影小灵交谈"
			canonical_prompt = full
			chronicle.set_world_chip("object", _ghost_perch_pos() + Vector3.UP * 0.85, hint_for("ghost_perch", full, "E  交谈"), "", -1.0, Vector2(0, -28))
		if not has_world_target and world.living_world != null:
			var l_prompt: Dictionary = world.living_world.get_prompt(world.walker.global_position, current.lantern_on, current.night, area_unlocked)
			if not l_prompt.is_empty():
				has_world_target = true
				var full := str(l_prompt.action)
				var l_cat := str(l_prompt.get("cat", "living"))
				var l_short := str(l_prompt.get("short", full))
				canonical_prompt = full
				chronicle.set_world_chip("object", l_prompt.point + Vector3.UP * 1.15, hint_for(l_cat, full, l_short), "", -1.0, Vector2(28, -22), l_cat)
		if not has_world_target and not area_unlocked and not current.night and not is_focus_mode():
			var lock_info2 := _region_lock_info(world.walker.global_position)
			var lock_reg: int = int(lock_info2.reg)
			if lock_reg >= 0 and lock_reg < encounters.size() and is_instance_valid(encounters[lock_reg]):
				var camp_hearth: Vector3 = encounters[lock_reg].floor_at(Vector2.ZERO, 1.35)
				if world.walker.global_position.distance_to(camp_hearth) <= 6.8:
					has_world_target = true
					chronicle.set_world_chip("object", camp_hearth + Vector3.UP * 0.9, "「%s」尚未解锁" % lock_info2.title, lock_info2.reason, -1.0, Vector2(0, -28))
			if not has_world_target:
				var locked_disc := discoveries.nearest_locked()
				if locked_disc >= 0:
					has_world_target = true
					var h_idx: int = Sites.index_of(discoveries.HOME[locked_disc])
					var h_name: String = str(Sites.CAMPS[h_idx].title) if h_idx >= 0 else lock_info2.title
					chronicle.set_world_chip("object", discoveries.signs[locked_disc].global_position + Vector3.UP * 0.4, "「%s」暂未开放" % str(discoveries.PLACES[locked_disc][0]), "先解锁「%s」" % h_name, -1.0, Vector2(0, -28))

		# Tier 1 Campfire Canopy (higher UI layer, persistent directly above campfire whenever within hearth reach, auto-hides when leaving).
		if area_unlocked and not current.night and not is_focus_mode() and current.player.length() < HEARTH_REACH:
			var canopy_anchor: Vector3 = current.floor_at(Vector2.ZERO, .11) + Vector3(0.0, 2.85, 0.0)
			if first_night_ready():
				var n_full := "Enter  开始困难守夜（永夜）" if extreme_mode else ("Enter  开始普通守夜" if hard_mode else "Enter  开始守夜")
				var n_sub := ""
				if hard_mode:
					var reward := Sites.oath_for(active, true)
					n_sub = Sites.challenge_title(active) + (" · " + str(OathDatabase.get_oath(reward).title) if not reward.is_empty() else "")
				chronicle.set_world_chip("hearth_night", canopy_anchor, hint_for("hearth_night", n_full, "Enter  守夜"), n_sub, -1.0, Vector2.ZERO)

		if area_unlocked and _can_choose_camp() and not world.in_overview and not is_focus_mode() and not current.ring_slot_indices.is_empty() and not current.ring_fully_upgraded():
			var rp: Vector2i = current.ring_progress()
			var build_text := hint_for("hearth_build", "T  建造围栏（%d/%d）" % [rp.x, rp.y], "T  建造")
			if rp.x == rp.y: build_text = "T  升级围栏"
			chronicle.show_corner_hint("hearth_build", build_text, world.location_name, world.trail_guide.bearing)

		if current.night and area_unlocked and not is_focus_mode() and current.player.length() < HEARTH_REACH:
			var fire_world: Vector3 = current.floor_at(Vector2.ZERO, .11)
			var can_fuel: bool = wood_carried > 0 or int(run.embers) >= 9
			var fuel_title := "I   O"
			var fuel_sub := ""
			if not can_fuel and (ceili(current.fire_hp) < 100 or ceili(current.oil) < 100):
				if active < 2:
					fuel_title = "I 添火 · O 补油（缺 余烬 ×%d）" % (9 - run.embers)
				if tracked_kind != "embers" or tracked_price != Vector2i(9, 0):
					_track_missing_material("embers", "", Vector2i(9, 0))
			elif active < 2:
				fuel_title = "I  添火   O  补油"
				fuel_sub = _fuel_price() if not guide.seen("used/hearth_fuel") else ""
			chronicle.set_world_chip("hearth_fuel", fire_world + Vector3(0.0, 0.30, 1.75), fuel_title, fuel_sub, -1.0, Vector2(0, 16))
	_check_first_tips(discovery)
	var loot_prog := _unlocked_loot_progress()
	chronicle.set_loot_progress(loot_prog.x, loot_prog.y)
	chronicle.refresh(current,phase,detail,"    ".join(action),night_number,next_camp,active in visited_camps,"",progress,_onboarding_step(),clock_region)
	if action.is_empty() and not canonical_prompt.is_empty():
		chronicle.prompt.source = canonical_prompt
		if not canonical_detail.is_empty():
			chronicle.brief.source = canonical_detail
	var target_chip: Dictionary = chronicle.world_chips.object
	var near_site := current.closest_slot(2.5 * Field.UNITS)
	var sight_point := Vector3.INF
	if not next_camp and target_chip.active:
		sight_point = target_chip.world_pos - Vector3.UP * .35
	elif not next_camp and near_site >= 0:
		sight_point = works[active].sites[near_site].anchor.global_position + Vector3.UP * .65
	world.occlusion_view.fixture_point = sight_point
	_sync_campfire_overhead(0.0)
	chronicle.sync_world_chips(world.guide_camera, world.walker.global_position)
	chronicle.sync_work_e_badges(world.guide_camera, _collect_work_e_positions())
	var auto_night: bool = not modal_open() and current.night and not current.ended and not failed and not finished and not next_camp
	var has_foes: bool = auto_night and current.combat.count_enemies() > 0
	chronicle.sync_auto_attack_follow(world.guide_camera, world.walker.global_position, auto_night, has_foes, _auto_attack_prompt_done(), legacy.auto_attack, elapsed_day_number() == 1)

func _sync_campfire_overhead(delta := 0.0) -> void:
	if not is_instance_valid(chronicle) or not is_instance_valid(world):
		return
	if not is_instance_valid(current):
		chronicle.sync_campfire_overhead(world.guide_camera, Vector3.ZERO, 0.0, false, false, delta)
		return
	if notice_left > 0. and _notice_shows_live_fire():
		if notice_key == "hearth_hit" and _fire_warning_active():
			notice_left = 0.
			_render_bulletin()
		elif _shown_fire_hp != ceili(current.fire_hp):
			_render_bulletin()
	var opened: bool = active in visited_camps
	var in_field: bool = opened and not survey and not world.in_overview and not modal_open() \
		and not failed and not finished and not walking_to_stele and not next_camp and not current.ended
	var show_bar: bool = in_field and current.night
	var fire_world: Vector3 = current.floor_at(Vector2.ZERO, 0.11) + Vector3(0.0, 2.05, 0.0)
	chronicle.sync_campfire_overhead(world.guide_camera, fire_world, current.fire_hp, show_bar, current.night, delta, current.get_instance_id(), world.walker.global_position)

func _unlocked_loot_progress() -> Vector2i:
	if survey or not is_instance_valid(world) or not is_instance_valid(world.trail_guide):
		return Vector2i.ZERO
	var total := 0
	var got := 0
	for pickup in field_supplies:
		if pickup.get("watch", night_number) != night_number: continue
		if not pickup.has("camp") and not _pos_unlocked(pickup.node.global_position): continue
		total += 1
		if not pickup.available: got += 1
	if is_instance_valid(world.giant_relics):
		for relic: Dictionary in world.giant_relics.pois:
			if int(relic.get("bone", 0)) <= 0 and int(relic.get("embers", 0)) <= 0:
				continue
			if not world.trail_guide.point_unlocked(relic.get("world_xz", Vector2.ZERO)):
				continue
			total += 1
			if bool(relic.get("collected", false)):
				got += 1
	return Vector2i(got, total)

var tips_shown: Dictionary = {}
var run_elapsed := 0.0
var pending_shield_rivet := false
var pending_horn_dread := false
var pending_wine_flame := false
var pending_cauldron_regen := false
var run_millstone_stacks := 0
var ghost_twin_bolts := false
var ghost_frost_splash := false
var ghost_soul_siphon := false
var cooking_poi := -1
var forge_poi := -1
var forge_charge := 0.0
var pry_poi := -1
var pry_elapsed := 0.0
var lantern_scan_active := false
var scan_poi := -1
var scan_elapsed := 0.0
const PRY_SECONDS := 1.6
const SCAN_SECONDS := 1.2
const FORGE_CHARGE_SECONDS := 1.15

func active_hammer_time() -> float:
	if work_site >= 0:
		return work_elapsed
	if pry_poi >= 0:
		return pry_elapsed
	return -1.0

func _active_hud_progress() -> float:
	if work_site >= 0:
		return work_elapsed / WORK_SECONDS
	if pry_poi >= 0:
		return clampf(pry_elapsed / PRY_SECONDS, 0.0, 1.0)
	if forge_poi >= 0:
		return clampf(forge_charge, 0.0, 1.0)
	if scan_poi >= 0:
		return clampf(scan_elapsed / SCAN_SECONDS, 0.0, 1.0)
	if cooking_poi >= 0 and is_instance_valid(world.giant_relics):
		var gp: Dictionary = world.giant_relics.pois[cooking_poi]
		var need: float = 1.4 if gp.kind == "tent_frame" else maxf(0.5, float(gp.get("heat_need", 1.5)))
		return clampf(float(gp.get("heat", 0.0)) / need, 0.0, 1.0)
	return -1.0

func _end_cooking() -> void:
	if cooking_poi >= 0 and is_instance_valid(world.giant_relics):
		world.giant_relics.pois[cooking_poi].heat = 0.
	cooking_poi = -1
	if is_instance_valid(world) and is_instance_valid(world.walker):
		world.walker.figure.lantern_focus = lantern_scan_active

func _end_relic_holds(release_forge := false) -> void:
	if forge_poi >= 0:
		var f_idx := forge_poi
		var f_chg := forge_charge
		forge_poi = -1
		forge_charge = 0.0
		if is_instance_valid(world) and is_instance_valid(world.walker):
			world.walker.figure.relic_charge = -1.0
		if release_forge and f_chg >= 0.16 and is_instance_valid(world.giant_relics):
			_release_anvil_forge(f_idx, f_chg)
	pry_poi = -1
	pry_elapsed = 0.0
	if not release_forge:
		lantern_scan_active = false
		scan_poi = -1
		scan_elapsed = 0.0
		if is_instance_valid(world) and is_instance_valid(world.walker):
			world.walker.figure.lantern_focus = false

func _release_anvil_forge(idx: int, charge_ratio: float) -> void:
	if idx < 0 or idx >= world.giant_relics.pois.size():
		return
	var gp: Dictionary = world.giant_relics.pois[idx]
	if gp.collected or gp.verb != "forge":
		return
	var target_pt := Vector3(gp.world_xz.x, world.walker.global_position.y, gp.world_xz.y)
	world.walker.face_point(target_pt)
	world.walker.figure.trigger_relic_swing(&"hammer", 0.54)
	var sweet := charge_ratio >= 0.60 and charge_ratio <= 0.92
	var step_hits := 2 if sweet else 1
	gp.hits = int(gp.get("hits", 0)) + step_hits
	world.giant_relics.Fire.forge_sparks(world.giant_relics, Vector3(gp.world_xz.x, world.walker.global_position.y + 1.65, gp.world_xz.y))
	if sweet:
		world.giant_relics.Fire.forge_sparks(world.giant_relics, Vector3(gp.world_xz.x, world.walker.global_position.y + 1.95, gp.world_xz.y))
		run.gain_materials(3, 0)
	if is_instance_valid(lighting.impact):
		lighting.impact.kick_on_kill(Vector2(sin(world.walker.heading), cos(world.walker.heading)), 3.2 if sweet else 1.8)
	var remaining := int(gp.hits_need) - int(gp.hits)
	if remaining <= 0:
		_resolve_giant_poi(idx)
		return
	current.play_cue("hammer")
	var title := str(gp.title).split("·")[0]
	if is_instance_valid(gp.get("badge")):
		(gp.badge as Label3D).text = "%s\n【长按蓄力松手 · 还差 %d 锤】" % [title, remaining]
	interaction_feedback("完美锻锤" if sweet else title + "重锤锻打",
		"还差 %d 锤" % remaining if sweet else "还差 %d 锤（60%%–92%% 松手出完美锻锤）" % remaining)

func _on_plunge_landed(world_pos: Vector3) -> void:
	if survey or not is_instance_valid(world) or not is_instance_valid(current):
		return
	if world.giant_relics != null:
		world.giant_relics.Fire.bone_dust(world.giant_relics, world_pos)
	if is_instance_valid(lighting.impact):
		lighting.impact.kick_on_kill(Vector2(sin(world.walker.heading), cos(world.walker.heading)), 2.8)
	var drum_idx := _standing_drum(world_pos)
	if drum_idx >= 0:
		_strike_drum(drum_idx,true)
		return
	if current.night:
		var center_2d: Vector2 = current.field_point(world_pos)
		var r_u: float = 3.6 * current.UNITS
		current.combat.add_ring(center_2d, r_u, Color("#ffe09c"), 0.32)
		for foe in current.combat.enemies:
			if foe.removed:
				continue
			if foe.position.distance_to(center_2d) <= r_u + foe.radius:
				foe.stagger = maxf(foe.stagger, 1.2)
				current.combat.damage_enemy(foe, 14.0, false)
	current.play_cue("hammer")

func _on_jump_landed(world_pos: Vector3) -> void:
	if survey or not is_instance_valid(world) or not is_instance_valid(current):
		return
	var drum_idx := _standing_drum(world_pos)
	if drum_idx >= 0:
		_strike_drum(drum_idx, false)

func _step_giant_lantern_pois(delta: float) -> void:
	# Lit Giant Nomad Tents act as warm wilderness sanctuaries that refill lantern oil on approach
	if world.giant_relics != null and world.giant_relics.in_lit_tent(world.walker.global_position):
		current.oil = minf(100.0, current.oil + 20.0 * delta)
	if world.giant_relics == null or not _pos_unlocked(world.walker.global_position):
		_end_cooking()
		_end_relic_holds(false)
		return
	var idx: int = world.giant_relics.nearest_poi(world.walker.global_position, world.walker)
	# 1. Step Anvil hold-to-charge hammer forging
	if forge_poi >= 0:
		if idx != forge_poi or current.night:
			_end_relic_holds(false)
		else:
			forge_charge = minf(1.0, forge_charge + delta / FORGE_CHARGE_SECONDS)
			world.walker.figure.relic_charge = forge_charge
			next_hud_tick = minf(next_hud_tick, 0.04)
	# 2. Step Broken Spear hold-to-pry hammer loop
	if pry_poi >= 0:
		if idx != pry_poi or current.night:
			pry_poi = -1
			pry_elapsed = 0.0
		else:
			var prev_beat := floori(pry_elapsed / 0.45)
			pry_elapsed += delta
			next_hud_tick = minf(next_hud_tick, 0.05)
			var gp_p: Dictionary = world.giant_relics.pois[pry_poi]
			if floori(pry_elapsed / 0.45) > prev_beat:
				current.play_cue("hammer")
				world.giant_relics.Fire.forge_sparks(world.giant_relics, Vector3(gp_p.world_xz.x, world.walker.global_position.y + 1.45, gp_p.world_xz.y))
			if pry_elapsed >= PRY_SECONDS:
				var done_idx := pry_poi
				pry_poi = -1
				pry_elapsed = 0.0
				_resolve_giant_poi(done_idx)
				return
	# 3. Step High-Raise Lantern Focus Scan (Hold R) for Giant Iron Boot / shadow exploration
	if lantern_scan_active:
		if current.oil <= 0.0 or current.night:
			lantern_scan_active = false
			scan_poi = -1
			scan_elapsed = 0.0
			world.walker.figure.lantern_focus = false
		else:
			world.walker.figure.lantern_focus = true
			if idx >= 0 and str(world.giant_relics.pois[idx].get("verb", "")) == "scan":
				var gp_s: Dictionary = world.giant_relics.pois[idx]
				world.walker.face_point(Vector3(gp_s.world_xz.x, world.walker.global_position.y, gp_s.world_xz.y))
				scan_poi = idx
				scan_elapsed += delta
				next_hud_tick = minf(next_hud_tick, 0.05)
				if scan_elapsed >= SCAN_SECONDS:
					var s_done := scan_poi
					scan_poi = -1
					scan_elapsed = 0.0
					lantern_scan_active = false
					world.walker.figure.lantern_focus = false
					world.walker.figure.pickup_left = 0.44
					_resolve_giant_poi(s_done)
					return
			else:
				scan_poi = -1
				scan_elapsed = 0.0
	if not current.lantern_on or current.oil <= 0.0:
		_end_cooking()
		return
	if idx != cooking_poi:
		_end_cooking()
	if idx < 0:
		return
	var gp: Dictionary = world.giant_relics.pois[idx]
	if gp.kind in ["cauldron", "tent_frame"] and cooking_poi != idx:
		return
	if str(gp.get("verb", "")) not in ["lantern", "hearth"]:
		return
	if gp.kind == "tent_frame":
		world.walker.figure.lantern_focus = true
	gp.heat = float(gp.get("heat", 0.0)) + delta
	var need: float = 1.4 if gp.kind == "tent_frame" else maxf(0.5, float(gp.get("heat_need", 1.5)))
	var pct := mini(100, roundi(float(gp.heat) / need * 100.0))
	next_hud_tick = minf(next_hud_tick, 0.05)
	if gp.kind != "cauldron" and gp.has("badge") and is_instance_valid(gp.badge):
		(gp.badge as Label3D).text = "%s\n【提灯引燃 %d%%】" % [str(gp.title).split("·")[0], pct]
	if float(gp.heat) >= need:
		_end_cooking()
		_resolve_giant_poi(idx)

# A large relic can be in reach while the player is standing at a camp workbench.
func _near_action_poi(fixture: int) -> int:
	var pos: Vector3 = world.walker.global_position
	var idx: int = world.giant_relics.nearest_poi(pos, world.walker)
	if fixture < 0 or idx < 0:
		return idx
	var relic: Dictionary = world.giant_relics.pois[idx]
	if relic.verb == "climb": # This uses the separate pickup binding.
		return idx
	var fixture_distance: float = current.player.distance_to(current.slot_points[fixture]) / current.UNITS
	if fixture_distance <= Vector2(pos.x, pos.z).distance_to(relic.world_xz):
		return -1
	return idx

func _try_collect_giant_stash(pickup := false) -> bool:
	if world.giant_relics == null or not _pos_unlocked(world.walker.global_position):
		return false
	var idx := _near_action_poi(_near_fixture())
	if idx < 0:
		return false
	var gp: Dictionary = world.giant_relics.pois[idx]
	var verb := str(gp.get("verb", "search"))
	if pickup != (verb == "climb"): return false
	var target_pt := Vector3(gp.world_xz.x, world.walker.global_position.y, gp.world_xz.y)
	if verb == "climb":
		world.walker.face_point(target_pt)
		world.walker.figure.pickup_left = 0.44
		return _resolve_giant_poi(idx)
	if verb == "forge":
		if current.night:
			return false
		world.walker.face_point(target_pt)
		forge_poi = idx
		forge_charge = 0.0
		world.walker.figure.relic_charge = 0.0
		current.play_cue("pickup")
		return true
	if verb == "pry":
		if current.night:
			return false
		world.walker.face_point(target_pt)
		pry_poi = idx
		pry_elapsed = 0.0
		current.play_cue("hammer")
		world.giant_relics.Fire.forge_sparks(world.giant_relics, Vector3(gp.world_xz.x, world.walker.global_position.y + 1.45, gp.world_xz.y))
		return true
	if verb == "drum": return false
	if verb == "scan":
		if current.night:
			return false
		if current.oil <= 0.0:
			current.play_cue("refused")
			announce("灯油已耗尽，请先回营补油。")
			return true
		if not current.lantern_on:
			current.lantern_on = true
			current.play_cue("burn")
		lantern_scan_active = true
		scan_poi = idx
		scan_elapsed = 0.0
		world.walker.face_point(target_pt)
		world.walker.figure.lantern_focus = true
		return true
	if verb == "hearth":
		if current.night or not current.lantern_on or current.oil <= 0.0:
			announce("步入巨帐中央，按 F 开提灯后长按 E 或右键 1.4 秒点燃常驻野火。")
		else:
			world.walker.face_point(target_pt)
			cooking_poi = idx
			world.walker.figure.lantern_focus = true
		return true
	if verb == "salvage":
		if current.night:
			return false
		world.walker.face_point(target_pt)
		world.walker.figure.trigger_relic_swing(&"hammer", 0.46)
		gp.hits = int(gp.get("hits", 0)) + 1
		var remaining := int(gp.hits_need) - int(gp.hits)
		if remaining <= 0:
			return _resolve_giant_poi(idx)
		current.play_cue("hammer" if str(gp.kind) in ["shield", "millstone"] else "wood")
		var title := str(gp.title).split("·")[0]
		if is_instance_valid(gp.get("badge")):
			(gp.badge as Label3D).text = "%s\n【E 或右键  再敲 %d 下】" % [title, remaining]
		interaction_feedback(title, "再敲 %d 下" % remaining)
		return true
	if gp.kind == "cauldron":
		if current.night or not current.lantern_on or current.oil <= 0.0:
			announce("白天举起提灯，再长按 E 或右键 生火。")
		else:
			world.walker.face_point(target_pt)
			cooking_poi = idx
		return true
	if verb == "lantern":
		current.play_cue("refused")
		announce("%s需按 F 开启提灯并贴近 1.5 秒炙热！" % str(gp.title).split("·")[0])
		return true
	world.walker.face_point(target_pt)
	world.walker.figure.pickup_left = 0.44
	return _resolve_giant_poi(idx)

func _resolve_giant_poi(idx: int) -> bool:
	var gp: Dictionary = world.giant_relics.consume_poi(idx)
	if gp.is_empty():
		return false
	grant_main_clear_training()
	var kind := str(gp.kind)
	var title := str(gp.title)
	mark_hint_used("relic_" + str(gp.get("verb", kind)))
	legacy.journal["relic/"+str(gp.id)] = true
	var practice_xp: int = {"cauldron":24, "millstone":32, "cart_wheel":32, "stone_boot":24}.get(kind, 0)
	if practice_xp > 0: legacy.award("giant_practice/" + str(gp.id), practice_xp, false)
	legacy.save()
	match kind:
		"oil_jar":
			run.gain_materials(int(gp.embers), int(gp.bone))
			current.play_cue("fuel")
			interaction_feedback("已登上%s" % title)
		"shield":
			run.gain_materials(0, int(gp.bone))
			pending_shield_rivet = true
			current.play_cue("wall")
			interaction_feedback("已撬下%s青铜铆钉" % title, "下座围栏耐久 +25%。")
		"war_horn":
			pending_horn_dread = true
			_reveal_nearby_supplies_from_horn(gp.world_xz)
			current.play_cue("wave")
			interaction_feedback("已提灯炙响%s" % title, "附近隐秘补给已标图，下夜初段敌速 -25%")
		"war_helm":
			var xp_amt := 16 if str(gp.id) == "wall_helm" else 12
			legacy.award("giant_helm/" + str(gp.id) + "/" + str(run.cycle), xp_amt)
			current.play_cue("fuel")
			interaction_feedback("已探查%s" % title, current.sign_text())
		"cauldron":
			run.gain_materials(int(gp.embers), 0)
			wood_carried += 1
			chronicle.gain_label.record(0, 0, 1)
			current.play_cue("simmer")
			interaction_feedback("已备好守夜补给", "干柴已收好，入夜可回营火使用。")
			Checkpoint.write(self, "day")
		"wine_jar":
			run.gain_materials(int(gp.embers), 0)
			pending_wine_flame = true
			current.play_cue("burn")
			interaction_feedback("已启封%s「HOME」烈酒" % title, "下夜前 35 秒剑锋附带淬火灼烧。")
		"oar":
			wood_carried += 1
			chronicle.gain_label.record(0,0,1)
			current.play_cue("wood")
			interaction_feedback("已拆取%s防水柏木" % title, "干柴已收好，营火旁按 I 添火。")
		"millstone":
			run_millstone_stacks = mini(2, run_millstone_stacks + 1)
			current.millstone_stacks = run_millstone_stacks
			current.play_cue("hammer")
			interaction_feedback("已借%s砺剑生花" % title, "本轮剑伤提升 %d%%。" % (run_millstone_stacks * 12))
		"broken_spear":
			run.gain_materials(int(gp.embers), int(gp.bone))
			pending_shield_rivet = true
			_reveal_nearby_supplies_from_horn(gp.world_xz)
			world.giant_relics.Fire.forge_sparks(world.giant_relics, Vector3(gp.world_xz.x, world.walker.global_position.y + 1.5, gp.world_xz.y))
			current.play_cue("hammer")
			interaction_feedback("已撬下%s青铜矛箍" % title, "下座围栏耐久 +25%，周边补给已标出。")
		"war_drum":
			run.gain_materials(int(gp.embers), int(gp.bone))
			pending_horn_dread = true
			_reveal_nearby_supplies_from_horn(gp.world_xz)
			world.giant_relics.Fire.drum_wave(world.giant_relics, Vector3(gp.world_xz.x, world.walker.global_position.y, gp.world_xz.y))
			current.play_cue("wave")
			interaction_feedback("已擂响%s" % title, "震出周边补给，下夜初段敌速 -25%（入夜挥剑可反复震退群怪）")
		"cart_wheel":
			run.gain_materials(int(gp.embers), int(gp.bone))
			wood_carried += 1
			chronicle.gain_label.record(0,0,1)
			current.play_cue("fuel")
			interaction_feedback("已登上%s顶端" % title, "干柴已收好，视野开阔。")
		"stone_boot":
			run.gain_materials(int(gp.embers), int(gp.bone))
			run.speed_bonus = maxf(run.speed_bonus, 0.15)
			current.play_cue("fuel")
			interaction_feedback("已提灯探明%s" % title, "本轮移速提升 15%。")
		"tent_frame":
			run.gain_materials(int(gp.embers), int(gp.bone))
			current.combat.player_hp = current.combat.player_hp_max
			current.oil = 100.0
			current.play_cue("simmer")
			interaction_feedback("已点燃%s常驻野火" % title, "满血满油，日后步入帐下皆可免费补充灯油")
		"anvil":
			run.gain_materials(int(gp.embers), int(gp.bone))
			run_millstone_stacks = mini(2, run_millstone_stacks + 1)
			current.millstone_stacks = run_millstone_stacks
			pending_wine_flame = true
			world.giant_relics.Fire.forge_sparks(world.giant_relics, Vector3(gp.world_xz.x, world.walker.global_position.y + 1.65, gp.world_xz.y))
			current.play_cue("hammer")
			interaction_feedback("已三锤淬刃完成", "本轮剑伤 +%d%%，下夜前 35 秒长剑附带烈焰灼烧" % (run_millstone_stacks * 12))
	var markers: Array[Dictionary] = world.giant_relics.poi_markers()
	world.minimap.set_giant_pois(markers)
	world.trail_guide.set_giant_pois(markers)
	if not tracked_kind.is_empty():
		_refresh_tracked_markers()
	else:
		_prune_tracked_materials()
	_sync_live_loot_markers()
	return true

func _is_pickup_tracked(pickup: Dictionary) -> bool:
	for entry in _tracked_pickups:
		if entry.get("pickup") == pickup:
			return true
	return false

func _sync_live_loot_markers() -> void:
	if not is_instance_valid(world) or not is_instance_valid(world.trail_guide):
		return
	var trail = world.trail_guide
	var minimap = world.minimap
	var dirty_local := false
	for i in range(trail.local_markers.size() - 1, -1, -1):
		var item: Dictionary = trail.local_markers[i]
		if item.has("_slot"):
			var alive: bool = trail.loot_marker_alive(item)
			if item.get("_shown") != alive:
				item._shown = alive
				dirty_local = true
		elif (item.has("_side_idx") and not can_discover_side(int(item._side_idx))) or (item.has("_pickup")
				and (not trail.loot_marker_alive(item) or item._pickup.get("watch", night_number) != night_number)):
			trail.local_markers.remove_at(i)
			dirty_local = true
	if dirty_local:
		trail._redraw_maps()
		if is_instance_valid(minimap):
			minimap.queue_redraw()
	if is_instance_valid(world.giant_relics) and is_instance_valid(minimap):
		var live_giants: Array[Dictionary] = world.giant_relics.poi_markers()
		if not is_same(live_giants, minimap.giant_pois):
			minimap.set_giant_pois(live_giants)
			trail.set_giant_pois(live_giants)
	if is_instance_valid(world.living_world) and world.living_world.consume_dirty() and is_instance_valid(minimap):
		var live_living: Array[Dictionary] = world.living_world.map_markers()
		minimap.set_living_pois(live_living)
		trail.set_living_pois(live_living)
	if is_instance_valid(minimap) and not minimap.tracked_materials.is_empty():
		var dirty_tracked := false
		for item: Dictionary in minimap.tracked_materials:
			if item.has("_pickup") or item.has("_relic"):
				if not trail.loot_marker_alive(item):
					dirty_tracked = true
					break
				if item.has("_pickup") and item._pickup.get("watch", night_number) != night_number:
					dirty_tracked = true
					break
		if dirty_tracked:
			if not tracked_kind.is_empty():
				_refresh_tracked_markers()
			else:
				_prune_tracked_materials()
			var kept_t: Array[Dictionary] = []
			for item: Dictionary in minimap.tracked_materials:
				if trail.loot_marker_alive(item):
					kept_t.append(item)
			if kept_t.size() != minimap.tracked_materials.size():
				minimap.set_tracked_materials(kept_t)
				trail.set_tracked_materials(kept_t)
			trail._redraw_maps()
			minimap.queue_redraw()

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
		marks.append({"world": entry.world, "label": entry.label, "kind": entry.get("kind", "guide"), "_pickup": pickup})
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
		if p2.distance_to(origin_xz) <= 75.0 and world.trail_guide.point_unlocked(p2):
			var r_kind := "embers" if item.embers > 0 else "bone"
			marks.append({"world": p2, "label": str(item.name), "kind": r_kind, "_pickup": item})
			_tracked_pickups.append({"pickup": item, "world": p2, "label": str(item.name), "kind": r_kind})
		if marks.size() >= 6:
			break
	if not marks.is_empty():
		tracked_time = 24.0
		world.minimap.set_tracked_materials(marks)
		world.trail_guide.set_tracked_materials(marks)

func _on_relic_cut(field: Node2D) -> void:
	if field != current or world.giant_relics == null: return
	var drum_idx := _standing_drum(world.walker.global_position)
	if drum_idx >= 0:
		_strike_drum(drum_idx,false)
		return
	if not current.night: return
	var sword = current.combat.player_sys
	var reach: float = sword.sword_reach(sword.strike_heavy,sword.combo)
	var cone: float = sword.sword_cone(sword.strike_heavy,sword.combo)
	var feet: Vector3 = world.walker.global_position
	drum_idx = world.giant_relics.drum_in_swing(feet, current.combat.strike_facing, reach / current.UNITS, cone, world.walker)
	if drum_idx >= 0 and _pos_unlocked(feet) and _pos_unlocked(world.giant_relics.pois[drum_idx].position):
		_strike_drum(drum_idx, false)
		return
	var idx: int = world.giant_relics.nearest_cracked_jar(current.floor_at(current.player), reach / current.UNITS + 1.24)
	if idx < 0:
		return
	var center: Vector2 = current.field_point(world.giant_relics.cracked_jars[idx].position)
	var offset: Vector2 = center - current.player
	var direction := offset.normalized()
	if direction.dot(current.combat.strike_facing) < cone and offset.length() > current.UNITS:
		return
	var surface := center - direction * minf(1.28 * current.UNITS, offset.length())
	if not current.light_manager.is_blocked(current.player,surface):
		var hit: int = world.giant_relics.strike_jar(idx)
		if hit == 4:
			_detonate_jar_index(idx)
		elif hit > 0:
			current.play_cue("jar_hit_%d" % hit)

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
			foe.provoke()
			current.combat.damage_enemy(foe, 48.0, true)
			hits += 1
	legacy.award("cracked_jar/" + str(jar.id), 18)
	current.play_cue("jar_burst")
	if is_instance_valid(lighting.impact):
		lighting.impact.kick_on_kill(blast_2d.direction_to(current.player),4.5)
	announce("裂纹油罐已炸开，%d 名敌人着火。" % hits if hits > 0 else "裂纹油罐已炸开。")

func _standing_drum(feet: Vector3) -> int:
	if not is_instance_valid(world.giant_relics): return -1
	var idx: int = world.giant_relics.nearest_war_drum(feet,2.2)
	if idx >= 0 and _pos_unlocked(feet) and world.giant_relics.on_drum_head(idx,feet,world.walker):
		return idx
	return -1

func _strike_drum(index: int, plunge: bool) -> void:
	var drum: Dictionary = world.giant_relics.pois[index]
	if not world.giant_relics.drum_ready(drum, current.night): return
	drum.cooldown = 2.0
	drum.outline.hide()
	next_hud_tick = 0.
	mark_hint_used("relic_drum")
	if current.night:
		_trigger_night_drum_shockwave(index,14. if plunge else 10.,28. if plunge else 20.)
		return
	drum.hits += 1
	if drum.hits >= drum.hits_need:
		if plunge: run.gain_materials(4,0)
		_resolve_giant_poi(index)
		return
	interaction_feedback(str(drum.title), "鼓声渐歇，鼓腹里还有东西在轻轻碰响。")
	world.giant_relics.Fire.drum_wave(world.giant_relics,world.walker.global_position)
	current.play_cue("wave")

func _trigger_night_drum_shockwave(drum_idx: int, radius_m := 10.0, dmg := 20.0) -> void:
	var drum: Dictionary = world.giant_relics.pois[drum_idx]
	var ground := Vector3(drum.world_xz.x, world.walker.global_position.y, drum.world_xz.y)
	world.giant_relics.Fire.drum_wave(world.giant_relics, ground)
	var center_2d: Vector2 = current.field_point(ground)
	var radius_units: float = radius_m * current.UNITS
	current.combat.add_ring(center_2d, radius_units, Color("#ffd470"), 0.55)
	current.combat.add_ring(center_2d, radius_units * 0.52, Color("#fff0b5"), 0.32)
	var stunned := 0
	for foe in current.combat.enemies:
		if foe.removed:
			continue
		var dist: float = foe.position.distance_to(center_2d)
		if dist <= radius_units + foe.radius:
			var push_dir: Vector2 = center_2d.direction_to(foe.position) if dist > 1.0 else Vector2.RIGHT
			foe.knock += push_dir * (3.6 * current.UNITS)
			foe.stagger = maxf(foe.stagger, 2.8)
			foe.provoke()
			current.combat.damage_enemy(foe, dmg, false)
			stunned += 1
	current.play_cue("wave")
	if is_instance_valid(lighting.impact):
		lighting.impact.kick_on_kill(center_2d.direction_to(current.player), 4.4 if radius_m > 11.0 else 3.4)
	announce("已擂响%s！%d 米金色声波震退 %d 名夜魇" % [str(drum.title), roundi(radius_m), stunned] if stunned > 0 else "已擂响%s！金色声波回荡河谷" % str(drum.title))

func can_manual_save() -> bool:
	return not legacy.fresh_start and not survey and not failed and not finished and not walking_to_stele and not next_camp and current != null and not current.night and not current.ended and current.field_point(world.walker.global_position).length() <= HEARTH_REACH

func save_at_campfire() -> bool:
	_recognize_nearby_camp()
	if not can_manual_save():
		return false
	var snap := Checkpoint.write_manual(self)
	if snap.is_empty():
		return false
	current.play_cue("fuel")
	announce("游戏已保存 · %s。可在设置中读档。" % str(current.manifest.title))
	return true

func load_manual_save() -> bool:
	if not legacy.has_manual_save():
		return false
	failed = false
	finished = false
	if Checkpoint.restore_manual(self):
		skill_debuts.clear()
		lesson_beat_left = 0.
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
var tracked_kind := ""
var tracked_name := ""
var tracked_price := Vector2i.ZERO
var tracked_time := 0.0

func _track_missing_material(kind: String, part_name: String, price: Vector2i) -> int:
	tracked_kind = kind
	tracked_name = part_name
	tracked_price = price
	tracked_time = 90.0
	var count := _refresh_tracked_markers()
	if count > 0 and is_instance_valid(world) and is_instance_valid(world.trail_guide):
		if not world.trail_guide.is_layer_visible("tracked"):
			world.trail_guide.toggle_filter("tracked")
	return count

func _clear_tracked_material() -> void:
	# The action marker can resume as soon as the temporary shortage clears.
	guide.route_kind = ""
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

func _refresh_tracked_markers() -> int:
	if tracked_kind.is_empty():
		return 0
	if tracked_kind == "part" and has_part(tracked_name):
		_clear_tracked_material()
		return 0
	if tracked_kind != "part" and current.combat.tower_sys.affordable(tracked_price):
		_clear_tracked_material()
		return 0
	var markers: Array[Dictionary] = []
	for pickup in field_supplies:
		if not pickup.available or pickup.get("watch", night_number) != night_number:
			continue
		var matched := false
		var tag := ""
		var item_kind := "guide"
		if tracked_kind == "part":
			matched = pickup.get("camp","") == current.manifest.id and str(pickup.name) == tracked_name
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
			if world.trail_guide.point_unlocked(Vector2(p.x,p.z)):
				markers.append({"world": Vector2(p.x, p.z), "label": tag, "kind": item_kind, "bone":pickup.bone, "_pickup": pickup})
	if tracked_kind != "part" and not markers.is_empty():
		var anchor_p := Vector2(world.walker.global_position.x, world.walker.global_position.z)
		var hearth_v3: Vector3 = current.floor_at(Vector2.ZERO, 0.0) if is_instance_valid(current) else world.walker.global_position
		var anchor_h := Vector2(hearth_v3.x, hearth_v3.z)
		var scored: Array[Dictionary] = []
		for m: Dictionary in markers:
			var wp: Vector2 = m.get("world", Vector2.ZERO)
			var same_region: bool = world.trail_guide.region_at(wp) == active
			var d := minf(wp.distance_to(anchor_p), wp.distance_to(anchor_h))
			if same_region and d <= 55.0:
				scored.append({"dist": d, "item": m})
		scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.dist) < float(b.dist))
		var near_marks: Array[Dictionary] = []
		for row: Dictionary in scored:
			near_marks.append(row.item)
			if near_marks.size() >= 4:
				break
		markers = near_marks
	if is_instance_valid(world) and is_instance_valid(world.minimap):
		world.minimap.set_tracked_materials(markers)
		if is_instance_valid(world.minimap.guide):
			world.minimap.guide.set_tracked_materials(markers)
	return markers.size()

func _sync_onboarding_beacon(target_px: Vector2, label: String) -> void:
	if not tracked_kind.is_empty() or tracked_time > 0.0:
		return
	if not is_instance_valid(world) or not is_instance_valid(world.minimap):
		return
	var marks: Array[Dictionary] = []
	if is_finite(target_px.x):
		marks.append({"world": Layout.pixels_to_world(target_px), "label": label, "kind": "guide"})
	world.minimap.set_tracked_materials(marks)
	if is_instance_valid(world.minimap.guide):
		world.minimap.guide.set_tracked_materials(marks)

func _onboarding_step() -> String:
	if guide.campaign == null or walking_to_stele or finished: return ""
	if build_mode and is_instance_valid(current) and not current.night:
		if _uses_e_construction_prompt():
			return ""
		if not first_build_session: return ""
		var rp: Vector2i = current.ring_progress()
		var mx: Vector2i = current.ring_maxed_count()
		if current.ring_fully_upgraded():
			return "整圈围栏已全部满级（%d/%d 段）· 如要拾取请按 T 退出" % [mx.x, mx.y]
		return "逐段建造（已建 %d/%d · 满级 %d/%d）· ← → 切边 · Enter 或左键建造/升级 · 如要拾取请按 T 退出" % [rp.x, rp.y, mx.x, mx.y]
	if _in_locked_zone and is_instance_valid(current) and not current.night and not current.ended and not next_camp and not failed and not finished:
		return "B  归营"
	guide.update_route()
	if not world.trail_guide.lesson_title.is_empty() and guide.route_kind in ["bone", "fence", "part", "bow_bone", "bow", "ring"]:
		return world.trail_guide.lesson_title
	return ""

func _offer_teleport_tip() -> bool:
	if not cleared_sites.has("charcoal_kilns") or guide.seen("tip/atlas_double_click_teleport") or not _can_choose_camp():
		return false
	var args := OS.get_cmdline_user_args()
	if (DisplayServer.get_name() == "headless" and "--test-tips" not in args) or "--no-tips" in args:
		# Match show_once_tip's noninteractive behavior without opening the
		# map and halting a headless march.
		return show_catalog_tip("atlas_double_click_teleport")
	# The first opportunity comes immediately after the third watch.  Keep the
	# atlas behind the tutorial card so closing it lands the player in the map
	# with the double-click interaction ready to try.
	world.set_atlas_open(true)
	return show_catalog_tip("atlas_double_click_teleport")

func _check_first_tips(discovery: int) -> void:
	if survey or failed or finished or walking_to_stele or modal_open():
		return
	if _offer_teleport_tip(): return
	if discovery >= 0 and _can_choose_camp() and not tips_shown.has("discovery"):
		tips_shown["discovery"] = true
		show_catalog_tip("discovery")
