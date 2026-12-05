extends RefCounted

const Atlas := preload("res://scripts/ui/AtlasUI.gd")
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Forge := preload("res://scenes/ui/OathForgeUI.tscn")
const Mark := preload("res://scripts/valley/look/VigilMark.gd")
# Each point reuses an existing landmark or cache on the walking map.
const PLACES := [
	["巨骨低语", Vector2(406,806), "原初陨王钉入南谷的百米断剑旁，旧弩机刻着初代守夜骑士的誓文。触碰剑痕可立下「孤身赴暗」，但血气会令下一夜来敌移速提高 15%。"],
	["余烬营地", Vector2(453,899), "搁浅的河城补给驳船里封着防潮干柴与石匠图谱。取走干柴续火，或在船板上重绘一张城防工事蓝图。"],
	["铸誓祭坛", Vector2(399,134), "旧石塔下的守夜铭碑仍有余温。用灯火改写 ASH，在祭坛前立下「余烬祈愿」。"],
	["冻僵的逃兵", Vector2(986,238), "北墙烽台东侧的空地上蜷着一名掉队的石堡民兵。分他三十点灯油暖身，他愿替你巡守下一夜；随身包里另留着一份干粮。"],
	["断路铁匠铺", Vector2(420,445), "堡垒铁匠炉里留着当年锻造绊巨铁链的淬火骨钉。花 30 余烬重燃锻炉升级蓝图，或拆走炉架上的骨材。"],
	["盲眼守灯人", Vector2(1184,617), "水门老守灯人世世代代替归岸驳船点灯，怀里护着守夜遗物与几件刻满代价的双刃古物。他想借一簇暖火，也愿与你共守片刻。"],
	["无名篝火冢", Vector2(1117,112), "雪碑后的灰堆葬着前代北上的守夜骑士。倾出灯油引燃旧冢可立下「残影信标」，也可收起他们留给后来者的封蜡灯油。"],
	["极北商旅残车", Vector2(925,228), "翻覆在长墙外的补给雪橇压着整箱城防军械。撬开箱盖的动静会惊动暗影追兵，也可只轻手取走柴薪骨材。"]
]
# Discovery supplies and inhabitants become available when their camp is opened.
const HOME := ["fallen_king","wreck","wood_outpost","obsidian_wall","sandstone","root_keep","snow_stele","obsidian_wall"]

var campaign: Node3D
var spent: Dictionary = {}
var signs: Array[Label3D] = []
var deserter := preload("res://scripts/valley/SurveyWatcher.gd").new()
var overlay: Control
var pending_wood := false
var prop_outlines: Dictionary = {}

func setup(owner: Node3D) -> void:
	campaign = owner
	for place: Array in PLACES:
		var xz := Layout.pixels_to_world(place[1])
		var sign := Label3D.new()
		sign.text = "◇"
		sign.font = Atlas.HEADER
		sign.outline_modulate = Color("#33271c")
		sign.outline_size = 6
		sign.layers = preload("res://scripts/valley/look/VigilMark.gd").LAYER
		sign.position = Vector3(xz.x,Relief.height_at(xz)+1.85,xz.y)
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.modulate = Atlas.GOLD
		sign.font_size = 28
		sign.pixel_size = .008
		sign.visibility_range_end = 24
		sign.hide()
		campaign.add_child(sign)
		signs.append(sign)
	var wagon := Layout.pixels_to_world(PLACES[3][1]) + Vector2(.75,.35)
	deserter.model_scene = preload("res://scripts/valley/watcher/field_watcher.glb")
	deserter.position = Vector3(wagon.x,Relief.height_at(wagon),wagon.y)
	deserter.rotation.y = -.64
	deserter.hide()
	deserter.process_mode = Node.PROCESS_MODE_DISABLED
	campaign.add_child(deserter)
	prop_outlines[3] = Mark.mark_prop(deserter, deserter)
	prop_outlines[3].hide()
	_build_discovery_props()

func _build_discovery_props() -> void:
	# Place grounded 3D landmarks for discovery spots that sit on open ground (e.g. 余烬营地, 无名篝火冢).
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#6c4b2c")
	wood_mat.roughness = 0.90
	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_color = Color("#4d3520")
	bark_mat.roughness = 0.94
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#34393e")
	iron_mat.metallic = 0.55
	iron_mat.roughness = 0.52
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color("#ffd57a")
	glow_mat.emission_enabled = true
	glow_mat.emission = Color("#ffaa44")
	glow_mat.emission_energy_multiplier = 2.0
	# PLACES[1]: 余烬营地 — weathered timber crate + stacked dry firewood logs + warm brass lantern
	var ember_xz := Layout.pixels_to_world(PLACES[1][1])
	var ember_root := Node3D.new()
	ember_root.name = "EmberCampStash"
	ember_root.position = Vector3(ember_xz.x, Relief.height_at(ember_xz), ember_xz.y)
	campaign.add_child(ember_root)
	var crate := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.15, 0.72, 0.85)
	crate.mesh = cm; crate.material_override = wood_mat
	crate.position = Vector3(-0.25, 0.36, -0.10); crate.rotation.y = 0.25
	ember_root.add_child(crate)
	var strap := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.18, 0.10, 0.88)
	strap.mesh = sm; strap.material_override = iron_mat
	strap.position = Vector3(-0.25, 0.42, -0.10); strap.rotation.y = 0.25
	ember_root.add_child(strap)
	for row_cfg in [[Vector3(0.45, 0.14, 0.12), 0.1], [Vector3(0.45, 0.14, -0.14), -0.05], [Vector3(0.45, 0.32, -0.02), 0.04]]:
		var log_m := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.11; lm.bottom_radius = 0.12; lm.height = 1.05; lm.radial_segments = 10
		log_m.mesh = lm; log_m.material_override = bark_mat
		log_m.position = row_cfg[0]
		log_m.rotation = Vector3(0.0, float(row_cfg[1]), PI * 0.5)
		ember_root.add_child(log_m)
	var lan := MeshInstance3D.new()
	var lmesh := CylinderMesh.new()
	lmesh.top_radius = 0.10; lmesh.bottom_radius = 0.12; lmesh.height = 0.28
	lan.mesh = lmesh; lan.material_override = glow_mat
	lan.position = Vector3(-0.22, 0.86, -0.08)
	ember_root.add_child(lan)
	var lan_light := OmniLight3D.new()
	lan_light.light_color = Color("#ffba66"); lan_light.light_energy = 1.3; lan_light.omni_range = 4.5
	lan_light.position = Vector3(-0.22, 1.05, -0.08)
	ember_root.add_child(lan_light)
	prop_outlines[1] = Mark.mark_prop(ember_root, ember_root)
	prop_outlines[1].hide()
	# PLACES[6]: 无名篝火冢 — charred memorial cairn + warm ember core
	var cairn_xz := Layout.pixels_to_world(PLACES[6][1])
	var cairn_root := Node3D.new()
	cairn_root.name = "NamelessHearthCairn"
	cairn_root.position = Vector3(cairn_xz.x, Relief.height_at(cairn_xz), cairn_xz.y)
	campaign.add_child(cairn_root)
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color("#5a6063"); stone_mat.roughness = 0.92
	for si in 6:
		var ang := float(si) * TAU / 6.0
		var st := MeshInstance3D.new()
		var stm := SphereMesh.new()
		stm.radius = 0.30; stm.height = 0.38
		st.mesh = stm; st.material_override = stone_mat
		st.position = Vector3(cos(ang) * 0.52, 0.16, sin(ang) * 0.52)
		cairn_root.add_child(st)
	var core := MeshInstance3D.new()
	var cmesh := SphereMesh.new()
	cmesh.radius = 0.20; cmesh.height = 0.24
	core.mesh = cmesh; core.material_override = glow_mat
	core.position = Vector3(0.0, 0.22, 0.0)
	cairn_root.add_child(core)
	prop_outlines[6] = Mark.mark_prop(cairn_root, cairn_root)
	prop_outlines[6].hide()

func _home_unlocked(i: int) -> bool:
	var idx: int = campaign.Sites.index_of(HOME[i])
	return idx in campaign.visited_camps or campaign.is_site_unlocked(idx)

func nearest_locked() -> int:
	var feet: Vector3 = campaign.world.walker.global_position
	var here := Vector2(feet.x, feet.z)
	var suppressed: bool = campaign.is_focus_mode() or campaign.next_camp or campaign.current.night or campaign.failed
	if suppressed:
		return -1
	var best := -1
	var best_d := 4.8
	for i in PLACES.size():
		if spent.has(i) or _home_unlocked(i):
			continue
		var d := here.distance_to(Layout.pixels_to_world(PLACES[i][1]))
		if d < best_d:
			best_d = d
			best = i
	return best

func nearest() -> int:
	var feet: Vector3 = campaign.world.walker.global_position
	var here := Vector2(feet.x,feet.z)
	var result := -1
	var nearest_range := 3.4
	var suppressed: bool = campaign.is_focus_mode()
	for i in PLACES.size():
		var distance := here.distance_to(Layout.pixels_to_world(PLACES[i][1]))
		var unlocked_here: bool = _home_unlocked(i)
		var base_ok: bool = not suppressed and not campaign.next_camp and not spent.has(i) and not campaign.current.night and not campaign.failed and (not campaign.finished or campaign.ending_seen)
		var visible_here: bool = base_ok and unlocked_here and distance < 22.
		var locked_hint_here: bool = base_ok and not unlocked_here and distance < 8.5
		signs[i].visible = visible_here or locked_hint_here
		if prop_outlines.has(i):
			var outline: Node3D = prop_outlines[i]
			outline.visible = visible_here and distance < 8.0
		if visible_here:
			signs[i].modulate = Atlas.GOLD
			signs[i].text = ("◇  " + str(PLACES[i][0]) + "\n【G / E 调查】") if distance < 8.0 else "◇  " + str(PLACES[i][0])
		elif locked_hint_here:
			var h_idx: int = campaign.Sites.index_of(HOME[i])
			var h_name: String = str(campaign.Sites.CAMPS[h_idx].title) if h_idx >= 0 else "附近营火"
			signs[i].modulate = Color("#a8a296")
			signs[i].text = "◇  %s\n【解锁「%s」后可调查】" % [str(PLACES[i][0]), h_name]
		if visible_here and distance < nearest_range:
			nearest_range = distance
			result = i
	if deserter.visible != signs[3].visible:
		deserter.visible = signs[3].visible
		deserter.process_mode = Node.PROCESS_MODE_INHERIT if deserter.visible else Node.PROCESS_MODE_DISABLED
	if prop_outlines.has(3):
		prop_outlines[3].sync()
	return result

func close(play_sound := true) -> void:
	if is_instance_valid(overlay):
		overlay.hide()
		overlay.queue_free()
		overlay = null
		if play_sound: campaign.current.play_cue("ui_back")

func open(i: int, blueprints := false) -> void:
	if i < 0 or i != nearest():
		return
	close(false)
	campaign.quest_notice("discovery/%d" % i, "调查遗迹 · " + str(PLACES[i][0]), "在遗迹前选择一项行动。")
	campaign.cancel_pointer_charge()
	campaign.current.play_cue("page_turn")
	var shade := ColorRect.new()
	shade.color = Color("#08120fba")
	overlay = shade
	campaign.world.hud.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Atlas.panel(shade,Rect2(0,0,564,436),Atlas.PANEL,Atlas.EDGE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	Atlas.label(panel,PLACES[i][0],Rect2(28,18,508,46),28,Atlas.GOLD,true)
	Atlas.label(panel,PLACES[i][2],Rect2(28,74,508,92),16)
	var actions: Array
	match i:
		0: actions = [["触碰剑痕",forge_here.bind(i),campaign.Sites.DISCOVERY_OATHS[0] in campaign.run.oaths]]
		1,4:
			if blueprints:
				for kind: String in campaign.run.TOWERS:
					actions.append(["重铸"+campaign.run.TOWERS[kind],upgrade.bind(i,kind),campaign.run.blueprints.get(kind,1)>=3])
			elif i == 4:
				actions = [["重燃锻炉 · 30 余烬换蓝图",open.bind(i,true),campaign.run.embers < 30 or not campaign.run.has_upgradeable_blueprint()],["拆取骨材 · 骨材 +32",accept.bind(i,"smith"),false]]
			else:
				actions = [["带走干柴 · 下一夜火势恢复 40",accept.bind(i,"wood"),false],["选择工事蓝图",open.bind(i,true),false]]
		2: actions = [["在誓石前铸誓",forge_here.bind(i),campaign.Sites.DISCOVERY_OATHS[i] in campaign.run.oaths]]
		3: actions = [["分出灯油 · 下夜助战",accept.bind(i,"ally"),campaign.current.oil<30.],["取走干粮 · 余烬 +60",accept.bind(i,"rations"),false]]
		5:
			var tradeoff: String = campaign.run.pick_double_edged_relic(campaign.legacy.seed_value + campaign.run.cycle)
			actions = [
				["分出 20 火势 · 换取守夜遗物",accept.bind(i,"relic"),campaign.current.fire_hp <= 40. or not campaign.run.has_unowned_relic()],
				["一同守灯 · 火势 +20、余烬 +25",accept.bind(i,"keep"),false],
				["检视双刃遗物 · 可选收下或换 15 余烬",open_relic_choice.bind(i,tradeoff),tradeoff.is_empty()]
			]
		6: actions = [["引燃旧冢 · 40 灯油换一次铸誓",forge_here.bind(i),campaign.current.oil < 40. or campaign.Sites.DISCOVERY_OATHS[i] in campaign.run.oaths],["收起封蜡灯油 · 灯油全满、余烬 +35",accept.bind(i,"oil"),false]]
		7: actions = [["搬空军械箱 · 余烬 +55、骨材 +40，下夜敌速 +15%",accept.bind(i,"raid"),false],["取柴薪 · 火势 +25、骨材 +15",accept.bind(i,"skim"),false]]
	actions.append(["离开",close,false])
	var focused := false
	for j in actions.size():
		var row: Array = actions[j]
		var button := Atlas.button(panel,row[0],Rect2(28,176+49*j,508,40),row[1],j==0,16)
		button.disabled = row[2]
		if not focused and not button.disabled:
			button.grab_focus()
			focused = true

func open_relic_choice(i: int, relic_id: String) -> void:
	if spent.has(i) or relic_id.is_empty() or not campaign.run.RELICS.has(relic_id):
		return
	close(false)
	var shade := ColorRect.new()
	shade.color = Color("#08120fba")
	overlay = shade
	campaign.world.hud.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Atlas.panel(shade,Rect2(0,0,564,404),Atlas.PANEL,Atlas.EDGE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	Atlas.label(panel,"双刃遗物 · " + relic_id,Rect2(28,20,508,44),26,Atlas.GOLD,true)
	var parts: PackedStringArray = str(campaign.run.RELICS[relic_id]).split("；")
	Atlas.label(panel,parts[0],Rect2(28,76,508,54),16,Color("#dff0c8"),true)
	if parts.size() > 1:
		Atlas.label(panel,parts[1],Rect2(28,136,508,54),16,Color("#f09a78"),true)
	var take := Atlas.button(panel,"收下 " + relic_id,Rect2(28,214,508,44),func():
		if not campaign.run.relics.has(relic_id):
			campaign.run.relics.append(relic_id)
		finish(i,"已收下双刃遗物 · " + relic_id),true)
	Atlas.button(panel,"拒绝 · 换取 15 余烬",Rect2(28,270,508,42),func():
		campaign.run.gain_materials(15, 0)
		finish(i,"拒绝双刃遗物 · 余烬 +15"),false)
	Atlas.button(panel,"返回",Rect2(28,326,508,38),open.bind(i,false),false)
	take.grab_focus()

func upgrade(i: int, kind: String) -> void:
	if spent.has(i) or (i == 4 and campaign.run.embers < 30):
		return
	if campaign.run.upgrade_blueprint(kind):
		if i == 4: campaign.run.spend_embers(30)
		finish(i,"已重铸"+campaign.run.TOWERS[kind]+"蓝图")

func accept(i: int, reward: String) -> void:
	if spent.has(i):
		return
	var words: String
	match reward:
		"wood":
			pending_wood = true
			words = "带上干柴，下一次入夜时添火"
		"ally":
			if campaign.current.oil < 30.: return
			campaign.current.oil -= 30.
			campaign.run.ally = true
			words = "逃兵将在下一夜出营巡守"
		"rations":
			campaign.run.gain_materials(60, 0)
			words = "获得 60 余烬"
		"smith":
			campaign.run.gain_materials(0, 32)
			words = "拆取炉架 · 骨材 +32"
		"relic":
			if campaign.current.fire_hp <= 40.: return
			var relic: String = campaign.run.grant_next_relic()
			if relic.is_empty(): return
			campaign.current.fire_hp -= 20.
			words = "获得%s · %s" % [relic,campaign.run.RELICS[relic]]
		"keep":
			campaign.current.heal_fire(20.)
			campaign.run.gain_materials(25, 0)
			words = "守灯小憩 · 火势 +20、余烬 +25"
		"oil":
			campaign.current.oil = 100.
			campaign.run.gain_materials(35, 0)
			words = "灯油已满 · 余烬 +35"
		"raid":
			campaign.run.gain_materials(55, 40)
			campaign.run.speed_bonus = maxf(campaign.run.speed_bonus,.15)
			words = "搬走军械 · 下一夜敌人加快 15%"
		"skim":
			campaign.current.heal_fire(25.)
			campaign.run.gain_materials(0, 15)
			words = "带回柴薪 · 火势 +25、骨材 +15"
		_: return
	finish(i,words)

func forge_here(i: int, already_paid := false) -> void:
	if spent.has(i):
		return
	var forced := str(campaign.Sites.DISCOVERY_OATHS.get(i, ""))
	if forced.is_empty() or forced in campaign.run.oaths:
		if already_paid: finish(i,"誓石已读")
		return
	if i == 6 and not already_paid:
		if campaign.current.oil < 40.: return
		campaign.current.oil -= 40.
	campaign.Checkpoint.write(campaign,"discovery/%d"%i)
	close(false)
	campaign.current.play_cue("burn")
	var forge := Forge.instantiate()
	overlay = forge
	campaign.mount_forge(forge)
	forge.chosen.connect(receive_oath.bind(i),CONNECT_ONE_SHOT)
	forge.configure(campaign.run,forced,false,campaign,"discovery/%d/%d"%[campaign.run.cycle,i])

func receive_oath(id: String,i: int) -> void:
	if id != campaign.Sites.DISCOVERY_OATHS.get(i, ""): return
	campaign.record_oath(id, str(PLACES[i][0]))
	if i==0 and not id.is_empty():
		campaign.run.speed_bonus = .15
	finish(i, "%s · %s 誓言在本次远征持续生效。" % [OathDatabase.OATHS[id].title,OathDatabase.usage(id)])

func finish(i: int, words: String) -> void:
	spent[i] = true
	# Every discovery resolves at a tangible landmark; let the watcher acknowledge it
	# before the choice panel closes and the reward receipt replaces the interaction.
	var xz := Layout.pixels_to_world(PLACES[i][1])
	campaign.world.walker.reach_for(Vector3(xz.x, Relief.height_at(xz) + 0.72, xz.y))
	signs[i].hide()
	if prop_outlines.has(i):
		prop_outlines[i].hide()
	close(false)
	campaign.current.play_cue("fuel")
	campaign.Checkpoint.write(campaign,"day")
	campaign.quest_notice("discovery/%d" % i, "遗迹已完成 · " + str(PLACES[i][0]), words, true)
