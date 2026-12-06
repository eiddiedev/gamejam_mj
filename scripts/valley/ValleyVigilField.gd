extends Node2D

signal report(message: String)
signal interaction_result(title: String, body: String)
signal hearth_damaged(remaining_fire: float)
signal blade_wave_impact(direction: Vector2, terminal: bool)
signal weapon_impact(direction: Vector2, strength: float)
signal missile_contact(at: Vector2, direction: Vector2, ember: bool, heavy: bool)
signal element_fracture(at: Vector2, newly_ignited: int)
signal ring_debut(which: int)
signal ring_contact(at: Vector2, tangent: Vector2, target: Vector2, snared: bool)
signal vigil_finished(won: bool)
const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const River := preload("res://scripts/valley/ValleyWater.gd")
const NativeLight := preload("res://scripts/valley/ValleyVigilLight.gd")
const UNITS := 40.0
const SWORD_STEP_LIMIT := 0.5 * UNITS
const RAIL_RENDER_LAYER := 1 << 10
const SWORD_THROUGH_RAIL := &"sword_through_rail"
const WATCH_LENGTH := {"fallen_king":90., "ossuary_hunt":90., "charcoal_kilns":120., "watermill":120., "sandstone":120., "root_keep":120.,
	"high_bridge":150., "obsidian_wall":180., "wreck":120., "wood_outpost":125., "snow_stele":140.}
# Fixed by camp so extra exploration and stronger equipment keep their advantage.
# Non-boss unit compensation balanced in lockstep with lifted wave density (keeps fights brisk & thrilling).
const SLIM_GRUNT_HP := {"ossuary_hunt":1.20, "charcoal_kilns":1.14, "sandstone":1.14, "watermill":1.14, "root_keep":1.12, "high_bridge":1.10, "obsidian_wall":1.10}
const SLIM_GRUNT_POWER := {"ossuary_hunt":1.06, "charcoal_kilns":1.05, "sandstone":1.05, "watermill":1.05, "root_keep":1.04, "high_bridge":1.04, "obsidian_wall":1.04}
const LATE_HEALTH := {"charcoal_kilns":1.24, "sandstone":1.56, "watermill":1.84, "root_keep":3.25, "high_bridge":3.90, "obsidian_wall":4.55, "wreck":1.36, "wood_outpost":1.58, "snow_stele":3.40}
# Progressive damage pressure from Camp 1 (welcoming) through Camp 8 (climactic flow challenge).
const CAMP_DAMAGE_SCALE := {"fallen_king":1.00, "ossuary_hunt":1.12, "charcoal_kilns":1.20, "sandstone":1.28, "watermill":1.36, "root_keep":1.45, "high_bridge":1.54, "obsidian_wall":1.65, "wreck":1.22, "wood_outpost":1.30, "snow_stele":1.48}
const CAMP_FIRE_BURN := {"fallen_king":0.85, "ossuary_hunt":1.02, "charcoal_kilns":1.05, "sandstone":1.12, "watermill":1.14, "root_keep":1.20, "high_bridge":1.24, "obsidian_wall":1.30, "wreck":1.08, "wood_outpost":1.12, "snow_stele":1.22}
# These named bosses have their own base health before the normal biome and cycle scaling.
const LATE_BOSS_BASE_HEALTH := {"root_keep":13500., "obsidian_wall":36000.}
const BOW_READY := 2.
const CampWaves := preload("res://scripts/valley/VigilWaves.gd")
const Combat := preload("res://scripts/entities/Combat.gd")
const Hazards := preload("res://scripts/valley/BiomeHazardSystem.gd")
const Audio := preload("res://scripts/valley/BattleAudio.gd")

var run: Node
var combat: Combat
var audio_sys: Audio
var light_manager: NativeLight
var hazards := Hazards.new()
var spawner := CampWaves.new()

var biome := 0
var elite := false
var paths: Array[PackedVector2Array] = []
var mill_channel := PackedVector2Array()
var high_bridge: Curve2D
var bridge_ramp: Curve2D
var bridge_heights := Vector2.ZERO
var bridge_bounds := Rect2()
var mill_west := Vector2.ZERO
var mill_span := Vector2.ZERO
var mill_deck_heights := Vector2.ZERO
var detours: Array[PackedVector2Array] = []
var slot_points: Array[Vector2] = []
var support_kind: Array[String] = []
var support_name: Array[String] = []
var high_slots: Array[int] = []
var outer_slots: Array[int] = []
var crystals: Array[Dictionary] = []

var player := Vector2.ZERO
var aim := Vector2.RIGHT
var still := 0.0
var fire_point := Vector2.ZERO
var fire_hp := 100.0
var oil := 100.0
var lantern_on := false
var night := false
const TRAINING_INTERVAL := 22.0
var next_training_at := 0.0
var night_age := 0.0
var clock := 0.0
var ended := false

var watch_xp := PackedInt32Array()
var watch_defeats := 0
var wave_warned := false
var wave_phases: Array[Dictionary] = []
var has_tangent_corridor := false
var corridor_turn := Vector2.ZERO
var corridor_paths: Array[PackedVector2Array] = []
var _force_boss_spawn := false
var _taunt_wait := 0.0
var _last_spawn_age := 0.0
var _quiet_spawn_timer := 0.0
var _floor_spawn_serial := 0
const CLIMAX_MIN_ATTACKERS := 8
const MAX_ACTIVE_ENEMIES := 22
const MAX_ACTIVE_ENEMIES_HARD := 26
const MAX_ACTIVE_ENEMIES_EXTREME := 32
const OUTER_RING_RADIUS := 165.0
var bone_drops: Array[Dictionary] = []
var hard_giants_slain := 0
var rescued := false
var herald_slain := false
var stage_boss_spawned := false
var boss_slain_title := ""
var main_lane := 0
var threat := 0
const PrimaryArms := preload("res://scripts/valley/VigilPrimaryArms.gd")
const Lessons := preload("res://scripts/valley/VigilLessons.gd")
var primary := PrimaryArms.new(self)
const ART_IDS: Array[StringName] = [&"whirlwind", &"leap_slam", &"lantern_nova"]
const ART_NAMES: Array[String] = ["回旋斩", "裂地斩", "提灯耀闪"]
const ART_COOLDOWNS: Array[float] = [6.0, 9.0, 11.0]
var art_cooldowns: Array[float] = [0.0, 0.0, 0.0]
var _art_pending: Array[Dictionary] = []
var ring_origin := Vector2.INF
var spark_wait := 0.0
var chase_phase := 0 # 1 pursues, 2 returns to the outer orbit.
var chase_target: Node2D
var chase_tip := Vector2.ZERO
var chase_since := 0.
var chase_next := 0.
const Arsenal := preload("res://scripts/valley/VigilArsenal.gd")
var arsenal := Arsenal.new(self)
var dash_hits := {}
const BELLOWS_INTERVAL := 11.0
var next_bellows_lane := 0
var machine_phase := 0.
var machine_wait := 0.
var machine_active := 0.
var bridge_alert_lane := -1
var bridge_alert_at := -20.
var channel := 0
var work_pulse := 0.
var watch_length := 100.
var horn_dread_left := 0.0
var wine_flame_left := 0.0
var cauldron_regen_active := false
var next_hearth_hit_sound := 0.0
var dawn_warned := false
var millstone_stacks := 0

const ECHO_REACH := 16.
const ECHO_DURATION := 1.6
var echo_age := -1.
var echo_cooldown := 0.
var echo_center := Vector2.ZERO
var echo_hits := {}

var stage: Node3D
var manifest: Dictionary
var xz_origin := Vector2.ZERO
var previous_player := Vector2.ZERO
var detour_open := false
var optional := false
var decks := PackedVector3Array()
var ring_slot_indices: Array[int] = []
var navigation := preload("res://scripts/valley/VigilNavigation.gd").new()
var sight_ray := PhysicsRayQueryParameters3D.new()
var sight_excludes: Array[RID] = []
var staged_pursuits := {}
const SPAWN_MARGIN := 72.0
var spawn_retry_at := 0.0
const ASSAULT_APPROACH_END_M := 4.45


func configure(valley: Node3D, site: Dictionary) -> void:
	stage = valley
	manifest = site.duplicate(true)
	biome = site.biome
	optional = site.get("optional",false)
	elite = optional or site.get("elite",false)
	xz_origin = Layout.pixels_to_world(site.fire)
	if site.has("echo_origin"):
		echo_center = to_field(site.echo_origin)
	_append_ring_barricade_slots()

func _append_ring_barricade_slots() -> void:
	var raw_sites: Array = manifest.sites
	ring_slot_indices.clear()
	var uses: Dictionary = manifest.get("uses", {})
	var fixed_slots := {}
	for i in raw_sites.size():
		fixed_slots[raw_sites[i][0]] = i
	var posts := preload("res://scripts/valley/ValleyVigilSites.gd").flag_posts(manifest)
	for n in posts.size():
		var start := posts[n]
		var end := posts[(n + 1) % posts.size()]
		var edge := end - start
		var id := "flag_rail_%d" % (n + 1)
		var center := Layout.world_to_pixels(xz_origin + (start + end) * 0.5)
		var row := [id, center, "barricade", "环营围栏", "ring_gate", -edge.angle(), "", 0., edge.length()]
		var index: int = fixed_slots.get(id, raw_sites.size())
		if index == raw_sites.size():
			raw_sites.append(row)
		else:
			raw_sites[index] = row
		ring_slot_indices.append(index)
		uses[id] = "拦住撞上这段围栏的地面敌人。"
	manifest["uses"] = uses

func ring_progress() -> Vector2i:
	var built := 0
	for idx: int in ring_slot_indices:
		if idx < combat.towers.size() and combat.towers[idx].level > 0 and combat.towers[idx].health > 0.0:
			built += 1
	return Vector2i(built, ring_slot_indices.size())

func ring_fully_upgraded() -> bool:
	for i in ring_slot_indices:
		var slot = combat.towers[i]
		if slot.level < TowerSystem.MAX_LEVEL or slot.health <= 0.0:
			return false
	return not ring_slot_indices.is_empty()

func ring_maxed_count() -> Vector2i:
	var maxed := 0
	for i in ring_slot_indices:
		if i < combat.towers.size():
			var slot = combat.towers[i]
			if slot.level >= TowerSystem.MAX_LEVEL and slot.health > 0.0:
				maxed += 1
	return Vector2i(maxed, ring_slot_indices.size())

func ring_segment_index(slot_index: int) -> int:
	var pos := ring_slot_indices.find(slot_index)
	return pos + 1 if pos >= 0 else 0

func barricade_hp_scale() -> float:
	var s := 1.30 if run.relics.has("重铸铁砧") else 1.0
	if stage and stage.campaign and stage.campaign.legacy and stage.campaign.legacy.has_method("stat_bonus_barricade_scale"):
		s *= float(stage.campaign.legacy.stat_bonus_barricade_scale())
	return s

func ring_segment_cost() -> int:
	if manifest.id == "fallen_king":
		return 1
	if manifest.id == "ossuary_hunt":
		return 2
	return 7

func _ready() -> void:
	hide()
	run = get_node("/root/RunState")
	sight_excludes.append(stage.walker.get_rid())
	sight_ray.exclude = sight_excludes
	sight_ray.collision_mask = 1
	sight_ray.hit_from_inside = true
	for fixture: Array in manifest.sites:
		slot_points.append(to_field(fixture[1]))
		support_kind.append(fixture[2])
		support_name.append(fixture[3])
		if fixture[7] > 2.:
			high_slots.append(slot_points.size()-1)
		if fixture[0] == "wind_bowl":
			outer_slots.append(slot_points.size()-1)
	for crystal: Vector2 in manifest.get("crystals",[]):
		crystals.append({"position":to_field(crystal),"hp":90.})
	player = field_point(stage.walker.global_position)
	hazards.setup(self)
	light_manager = NativeLight.new()
	light_manager.field = self
	add_child(light_manager)
	combat = Combat.new()
	add_child(combat)
	combat.setup(self)
	stage.campaign.legacy.vitality_changed.connect(combat.set_vitality_rank)
	combat.set_vitality_rank(skill("vitality"))
	combat.enemy_sys.get_def(combat.Enemy.CRAWLER).base_health = 76. if manifest.id == "fallen_king" else 88.
	combat.blade_cuts.connect(_blade_debut)

func field_point(world_point: Vector3) -> Vector2:
	return (Vector2(world_point.x,world_point.z)-xz_origin)*UNITS

func to_field(pixel: Vector2) -> Vector2:
	return (Layout.pixels_to_world(pixel)-xz_origin)*UNITS

func floor_at(at: Vector2, height := 0.0) -> Vector3:
	var xz := xz_origin+at/UNITS
	var bed := Relief.height_at(xz)
	if high_bridge and bridge_bounds.has_point(xz):
		var station := high_bridge.get_closest_offset(xz)
		var lateral := xz.distance_to(high_bridge.sample_baked(station))
		var ratio := station / high_bridge.get_baked_length()
		var deck := lerpf(bridge_heights.x, bridge_heights.y, ratio) + sin(PI * ratio) * Layout.HIGH_BRIDGE_CAMBER
		if lateral <= Layout.HIGH_BRIDGE_WALK_HALF:
			return Vector3(xz.x, maxf(bed, deck) + height, xz.y)
		if xz.distance_to(bridge_ramp.get_closest_point(xz)) <= 1.24:
			var blend := 1. - smoothstep(2.8, 7.8, lateral)
			return Vector3(xz.x, lerpf(bed, maxf(bed, deck + .025), blend) + .02 + height, xz.y)
	if not mill_span.is_zero_approx():
		var along := (xz - mill_west).dot(mill_span) / mill_span.length_squared()
		if along >= 0.0 and along <= 1.0 and xz.distance_squared_to(mill_west + mill_span * along) <= Layout.MILL_BRIDGE_HALF_WIDTH ** 2:
			var deck_y := lerpf(mill_deck_heights.x, mill_deck_heights.y, along) + sin(PI * along) * Layout.MILL_BRIDGE_CAMBER
			return Vector3(xz.x, maxf(bed, deck_y) + height, xz.y)
	var nearest := .80**2
	var deck_height := bed
	for tread in decks:
		var range_sq := xz.distance_squared_to(Vector2(tread.x,tread.z))
		if range_sq < nearest:
			nearest = range_sq
			deck_height = tread.y
	return Vector3(xz.x,maxf(bed,deck_height)+height,xz.y)

func installation_price(index: int,level: int,base: Vector2i) -> Vector2i:
	var site: Array = manifest.sites[index]
	if site[4] == "ring_gate":
		var seg := ring_segment_cost()
		if level <= 1:
			return Vector2i(0, seg)
		return Vector2i(0, maxi(seg + 4, int(round(float(base.y) * (0.75 if level == 2 else 1.0)))))
	if site[0] == "watch_bow" and (level > 1 or base.y == 14):
		return Vector2i(0, [6, 12, 20][level - 1])
	# Major reinforcement is optional. Basic construction still uses local supplies.
	if level == 3 and manifest.id not in ["fallen_king","ossuary_hunt"]:
		base *= 5 if site[0] == "kiln_bellows" else 2
	if level >= 3 and site[0] in ["sluice","bridge_chain","wall_bow"]:
		return base
	if site[0] == "snow_kiln" or site[4] in ["gate","battery","capstan","alarm","sluice"]:
		return Vector2i(0,base.y)
	return Vector2i(base.x,0)

func closest_slot(reach: float) -> int:
	var index := -1
	var best := reach ** 2
	for candidate in range(slot_points.size()):
		var distance := player.distance_squared_to(slot_points[candidate])
		if distance < best:
			index = candidate
			best = distance
	return index

func fixture_purpose(index: int) -> String:
	var spec: Array = manifest.sites[index]
	var uses: Dictionary = manifest.get("uses", {})
	if uses.has(spec[0]): return uses[spec[0]]
	match spec[4]:
		"kiln": return "守夜时保持炉火点燃，可持续产出余烬。"
		"alarm": return "敌人靠近时自动响铃，提示来袭方向。"
		"capstan": return "自动拉住最近的地面敌人，让它暂时无法移动。"
		"sluice": return "开闸冲退附近的地面敌人，让影潜者显形。"
	match spec[2]:
		"barricade": return "挡住撞上这段防线的地面敌人。"
		"ballista": return "自动向射程内被照亮的敌人放箭。"
		"oil": return "引燃油槽，灼烧经过的地面敌人。"
	return "照亮附近的敌人，让弩床能瞄准它们。"

func support_trait(index: int) -> String:
	return manifest.sites[index][4]


func install_lanes() -> void:
	var graph: AStar3D = stage.trail_guide.network
	if manifest.id == "high_bridge":
		high_bridge = Layout.crossing_curve(Layout.HIGH_BRIDGE)
		var south := high_bridge.get_point_position(0)
		var north := high_bridge.get_point_position(high_bridge.point_count - 1)
		bridge_heights = Vector2(Relief.height_at(south), Relief.height_at(north)) + Vector2.ONE * .035
		bridge_ramp = Curve2D.new()
		bridge_bounds = Rect2(south, Vector2.ZERO)
		for point in high_bridge.get_baked_points():
			bridge_bounds = bridge_bounds.expand(point)
		for pixel: Vector2 in Layout.HIGH_BRIDGE_SOUTH_RAMP:
			var point := Layout.pixels_to_world(pixel)
			bridge_ramp.add_point(point)
			bridge_bounds = bridge_bounds.expand(point)
		bridge_bounds = bridge_bounds.grow(Layout.HIGH_BRIDGE_WALK_HALF)
	if manifest.has("mill_intake"):
		mill_west = Layout.pixels_to_world(Layout.MILL_BRIDGE.front())
		var east := Layout.pixels_to_world(Layout.MILL_BRIDGE.back())
		mill_span = east - mill_west
		mill_deck_heights = Vector2(Relief.height_at(mill_west), Relief.height_at(east)) + Vector2.ONE * 0.035
	var hearth := floor_at(Vector2.ZERO)
	var end := graph.get_closest_point(hearth)
	for index in manifest.entries.size():
		var entrance: Vector2 = manifest.entries[index]
		var lane := PackedVector2Array()
		if high_bridge:
			var station := high_bridge.get_closest_offset(Layout.pixels_to_world(entrance))
			var intervals := ceili(station / .75)
			for i in range(intervals + 1):
				var xz := high_bridge.sample_baked(station * (1. - float(i) / intervals))
				lane.append((xz - xz_origin) * UNITS)
			for i in range(bridge_ramp.point_count - 2, -1, -1):
				lane.append((bridge_ramp.get_point_position(i) - xz_origin) * UNITS)
			lane.append(fire_point)
			paths.append(lane)
			continue
		var beads: Array = manifest.get("approaches", {}).get(index, [])
		if manifest.has("mill_intake"):
			beads = [entrance] + Layout.MILL_BRIDGE + [manifest.fire]
		if not beads.is_empty():
			lane.append(to_field(beads[0]))
			for point in range(1,beads.size()):
				var a := to_field(beads[point-1])
				var b := to_field(beads[point])
				var steps := maxi(1,ceili(a.distance_to(b)/(UNITS*.46)))
				for i in range(1,steps+1):
					lane.append(a.lerp(b,float(i)/steps))
			paths.append(lane)
			continue
		var a := floor_at(to_field(entrance))
		var start := graph.get_closest_point(a)
		var road := graph.get_point_path(start,end)
		for step in road:
			if lane.is_empty() or lane[-1].distance_squared_to(field_point(step)) > 36.:
				lane.append(field_point(step))
				if step.y > Relief.height_at(Vector2(step.x,step.z))+.21:
					decks.append(step)
		if lane.size() < 2:
			lane.append(to_field(entrance))
		lane.append(Vector2.ZERO)
		paths.append(lane)
	# The postern route is closed at the bridge gate. Attackers that have not
	# crossed take the west tread, while the foot route through the ward remains.
	if manifest.has("lever"):
		detours.assign([paths[0],paths[0],paths[0]])
	if manifest.has("mill_intake"):
		var intake := to_field(manifest.mill_intake)
		var nearest := 0
		for i in paths[0].size():
			if paths[0][i].distance_squared_to(intake) < paths[0][nearest].distance_squared_to(intake):
				nearest = i
		mill_channel = paths[0].slice(nearest)
	navigation.setup(self)
	_build_tangent_corridor()

func _corridor_sample_points(pts_a: PackedVector2Array, pts_b: PackedVector2Array) -> PackedVector2Array:
	var samples := PackedVector2Array()
	for road: PackedVector2Array in [pts_a, pts_b]:
		for i in range(0, road.size() - 1):
			samples.append(road[i])
		if road.size() >= 2:
			var back_dir := (road[0] - road[1]).normalized()
			if not back_dir.is_zero_approx():
				for ext in range(1, 7):
					var p := road[0] + back_dir * (float(ext) * 2.0 * UNITS)
					if navigation.region.has_point(navigation.cell_at(p)):
						samples.append(p)
	return samples

func _corridor_camera_blocked(pts_a: PackedVector2Array, pts_b: PackedVector2Array) -> int:
	if not is_instance_valid(stage) or not stage.is_inside_tree():
		return 0
	var space := stage.get_world_3d().direct_space_state
	if space == null:
		return 0
	var exclude: Array[RID] = []
	if is_instance_valid(stage.walker):
		exclude.append(stage.walker.get_rid())
	var blocked := 0
	var samples := _corridor_sample_points(pts_a, pts_b)
	for pt: Vector2 in samples:
		for h: float in [0.95, 1.65]:
			var pos: Vector3 = floor_at(pt, h)
			var eye: Vector3 = stage.field_view_direction(Vector2(pos.x, pos.z)).normalized()
			var q := PhysicsRayQueryParameters3D.create(pos + eye * 36.0, pos + eye * 0.45)
			q.collision_mask = 0xFFFFFFFF
			q.exclude = exclude
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and hit.position.distance_to(pos) > 1.0:
				blocked += 1
				break
	return blocked

func _corridor_visual_blocked(pts_a: PackedVector2Array, pts_b: PackedVector2Array) -> int:
	if not is_instance_valid(stage) or not stage.is_inside_tree():
		return 0
	if not is_instance_valid(stage.occlusion_view) or stage.occlusion_view.picker == null:
		return 0
	if not is_instance_valid(stage.camera):
		return 0
	var picker = stage.occlusion_view.picker
	var saved_xf: Transform3D = stage.camera.global_transform
	var penalty := 0
	var samples := _corridor_sample_points(pts_a, pts_b)
	for i in range(0, samples.size(), 2):
		var feet: Vector3 = floor_at(samples[i], 0.0)
		var eye: Vector3 = stage.field_view_direction(Vector2(feet.x, feet.z)).normalized()
		stage.camera.look_at_from_position(feet + eye * 26.0, feet + Vector3.UP * 0.9, Vector3.UP)
		var picked: Dictionary = picker.pick(stage, stage.camera, feet, stage.walker, 0)
		if not picked.is_empty():
			var solid := false
			for k in picked:
				var nm := str(k.name) if (k is Node and is_instance_valid(k)) else str(k)
				if not nm.begins_with("Foliage_") and not nm.begins_with("Branch_"):
					solid = true
					break
			penalty += 10 if solid else 2
	stage.camera.global_transform = saved_xf
	return penalty

func _build_tangent_corridor() -> void:
	has_tangent_corridor = false
	corridor_paths.clear()
	corridor_turn = Vector2.ZERO
	if high_bridge or manifest.has("mill_intake") or manifest.id in ["fallen_king", "wood_outpost"] or paths.size() < 2:
		return
	var candidates: Array[Dictionary] = []
	# Require corridor line to stay well clear of the campfire (>= 8 player widths ~8.0m+ preferred)
	# AND strictly prefer 0 camera-occluded waypoints across ALL physics layers + outer 12m spawn entry + rendered triangles!
	for turn_m: float in [8.8, 8.2, 7.6, 6.8]:
		var turn_dist := turn_m * UNITS
		for step_ang in 12:
			var angle := float(step_ang) * (PI / 12.0)
			var axis := Vector2(cos(angle), sin(angle))
			for side_sign: float in [-1.0, 1.0]:
				var heading := step_ang * 15 + (180 if side_sign < 0.0 else 0)
				var prefer_heading := manifest.has("corridor_heading") and heading == int(manifest.corridor_heading)
				var normal := axis.orthogonal() * side_sign
				var turn := fire_point + normal * turn_dist
				if not navigation.region.has_point(navigation.cell_at(turn)) or not navigation.walkable(turn, 15.0):
					continue
				var leg_in := navigation.path(turn, fire_point, 15.0, true)
				if leg_in.is_empty():
					continue
				var pts_a := PackedVector2Array()
				var pts_b := PackedVector2Array()
				for dir_sign: float in [-1.0, 1.0]:
					var far := turn
					var prev := turn
					var valid_steps := 0
					for s in range(1, 16):
						var cand := turn + axis * (dir_sign * float(s) * UNITS)
						if not navigation.region.has_point(navigation.cell_at(cand)):
							break
						if not navigation.walkable(cand, 15.0) or not navigation.clear_segment(prev, cand, 15.0):
							break
						far = cand
						prev = cand
						valid_steps = s
					if valid_steps < 5:
						break
					# Ensure this arm can still extend past max-zoom camera onto walkable ground.
					var has_outer_spawn := false
					for ext in range(0, 18):
						var spawn_cand := far + axis * (dir_sign * float(ext) * 1.5 * UNITS)
						if not navigation.region.has_point(navigation.cell_at(spawn_cand)):
							break
						if spawn_cand.distance_squared_to(fire_point) >= (24.0 * UNITS) ** 2 and navigation.walkable(spawn_cand, 15.0):
							has_outer_spawn = true
							break
					if not has_outer_spawn:
						break
					var leg_out := navigation.path(far, turn, 15.0, true)
					if leg_out.is_empty():
						break
					var built := PackedVector2Array()
					var seg_steps := maxi(3, valid_steps)
					for k in range(seg_steps + 1):
						built.append(far.lerp(turn, float(k) / float(seg_steps)))
					built.append(fire_point)
					if dir_sign < 0.0:
						pts_a = built
					else:
						pts_b = built
				if pts_a.size() >= 3 and pts_b.size() >= 3:
					var blk := _corridor_camera_blocked(pts_a, pts_b)
					var span := pts_a[0].distance_to(turn) + pts_b[0].distance_to(turn)
					var balance := minf(pts_a[0].distance_to(turn), pts_b[0].distance_to(turn))
					# Prefer open camera-facing right/bottom-right ground (+X, +Z in world space)
					var open_side_bias := normal.dot(Vector2(0.75, 0.66)) * 180.0
					if manifest.id == "ossuary_hunt":
						open_side_bias = normal.dot(Vector2(0.80, 0.60)) * 600.0
					elif manifest.id == "obsidian_wall":
						# Keep North Wall corridors strictly on the open South/Southwest courtyard, never behind the Great Wall or East Gatehouse!
						open_side_bias = normal.dot(Vector2(-0.20, 0.98)) * 750.0
					var score := span + balance * 0.6 + open_side_bias + (220.0 if prefer_heading else 0.0) + turn_m * 15.0
					candidates.append({
						"phys_blk": blk,
						"score": score,
						"a": pts_a,
						"b": pts_b,
						"turn": turn,
					})
	if candidates.is_empty():
		return
	candidates.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if int(x.phys_blk) != int(y.phys_blk):
			return int(x.phys_blk) < int(y.phys_blk)
		return float(x.score) > float(y.score)
	)
	var best: Dictionary = candidates[0]
	var best_total := 999999
	var top_k := mini(10, candidates.size())
	for ci in top_k:
		var cand: Dictionary = candidates[ci]
		var vis_pen := _corridor_visual_blocked(cand.a, cand.b)
		var total_pen := int(cand.phys_blk) * 10 + vis_pen
		if total_pen < best_total or (total_pen == best_total and float(cand.score) > float(best.score)):
			best_total = total_pen
			best = cand
	has_tangent_corridor = true
	corridor_turn = best.turn
	corridor_paths = [best.a, best.b]

func machine_channel(lane: int) -> PackedVector2Array:
	return paths[lane] if mill_channel.is_empty() else mill_channel

func enemy_path(lane: int) -> PackedVector2Array:
	if has_tangent_corridor and not (detour_open and lane > 0):
		return corridor_paths[posmod(lane, corridor_paths.size())]
	var index := posmod(lane, paths.size())
	return detours[index] if detour_open and index > 0 else paths[index]


func outside_spawn_view(at: Vector2) -> bool:
	var feet := floor_at(at)
	for camera: Camera3D in [stage.guide_camera, stage.camera]:
		var head := feet + Vector3.UP * 2.8
		if camera.is_position_behind(feet) and camera.is_position_behind(head):
			continue
		var bottom := camera.unproject_position(feet)
		var top := camera.unproject_position(head)
		var silhouette := Rect2(bottom, Vector2.ONE).expand(top)
		if camera.get_viewport().get_visible_rect().grow(SPAWN_MARGIN).intersects(silhouette, true):
			return false
	return true
func assault_path(start: Vector2, lane: int, radius: float, siege := false) -> PackedVector2Array:
	# Rejoin the assigned approach from the current position after an interruption.
	# Near the camp the weighted grid chooses the gap or the rail to breach.
	var road := enemy_path(lane)
	var nearest := 0
	for i in range(1, road.size()):
		if start.distance_squared_to(road[i]) < start.distance_squared_to(road[nearest]):
			nearest = i
	var result := PackedVector2Array()
	var at := start
	if has_tangent_corridor and not (detour_open and lane > 0) and road.size() >= 3:
		# Strictly follow the straight tangent corridor to the turn point BEFORE turning 90 deg into the campfire.
		var turn_idx := road.size() - 2
		var turn_pt: Vector2 = road[turn_idx]
		var turn_r := turn_pt.distance_to(fire_point)
		var before_turn := nearest < turn_idx and start.distance_to(turn_pt) > 1.3 * UNITS and start.distance_to(fire_point) > turn_r - 1.3 * UNITS
		if before_turn:
			for i in range(nearest, turn_idx + 1):
				if i < turn_idx and at.distance_to(road[i]) < 2.2 * UNITS:
					continue
				var leg := navigation.path(at, road[i], minf(radius, 15.0), siege)
				if not leg.is_empty():
					result.append_array(leg)
					at = road[i]
			if at.distance_to(turn_pt) > 1.0 * UNITS:
				var leg_turn := navigation.path(at, turn_pt, minf(radius, 15.0), siege)
				if not leg_turn.is_empty():
					result.append_array(leg_turn)
					at = turn_pt
	else:
		for i in range(nearest, road.size() - 1):
			if road[i].distance_to(fire_point) < ASSAULT_APPROACH_END_M * UNITS or at.distance_to(road[i]) < 3.0 * UNITS:
				continue
			if road[i].distance_squared_to(fire_point) >= at.distance_squared_to(fire_point):
				continue
			var leg := navigation.path(at, road[i], radius, siege)
			if leg.is_empty():
				continue
			# Roads guide the approach. A road marker behind a wall is not an
			# objective: let the final route find the open gate or the blocking rail.
			if navigation.wall_mask != 0 and not is_finite(navigation.pursuit_distance(at, leg, radius)):
				break
			result.append_array(leg)
			at = road[i]
	var finish := navigation.path(at, fire_point, radius, siege)
	if finish.is_empty() and radius > 15.0:
		finish = navigation.path(at, fire_point, 15.0, true)
	if finish.is_empty():
		return []
	result.append_array(finish)
	return result

func spawn_route_at(at: Vector2, lane: int, radius: float, airborne: bool, siege: bool) -> PackedVector2Array:
	if not navigation.region.has_point(navigation.cell_at(at)):
		return []
	if not _force_boss_spawn and (not outside_spawn_view(at) or light_manager.strength_at(at) > 0.0):
		return []
	var check_r := minf(radius, 15.0) if _force_boss_spawn else radius
	if not navigation.walkable(at, check_r) or (not _force_boss_spawn and navigation.wall_on_segment(at, at, check_r) >= 0):
		return []
	var route := PackedVector2Array([fire_point]) if airborne else assault_path(at, lane, check_r, siege)
	if not route.is_empty():
		route.insert(0, at)
	return route

func spawn_route(lane: int, radius: float, airborne: bool, siege := false, lateral := 0.0) -> PackedVector2Array:
	navigation.sync_walls()
	var road := enemy_path(lane)
	var entry := road[0]
	# Extend the mouth of this road when the watcher is looking at the entry.
	# A wave without a dark, reachable entrance keeps its scheduled receipt.
	var outward := road[1].direction_to(entry)
	if outward.is_zero_approx():
		outward = fire_point.direction_to(entry)
	var shoulder := outward.orthogonal()
	var offsets := PackedFloat32Array([lateral])
	for offset: float in [0., -0.55 * UNITS, 0.55 * UNITS]:
		if not offsets.has(offset):
			offsets.append(offset)
	var bridge_entry := high_bridge.get_closest_offset(xz_origin + entry / UNITS) if high_bridge else 0.
	for step in 25:
		var center := entry + outward * (step * 1.5 * UNITS)
		if high_bridge:
			var station := minf(bridge_entry + step * 1.5, high_bridge.get_baked_length())
			var point := high_bridge.sample_baked(station)
			center = (point - xz_origin) * UNITS
			shoulder = high_bridge.sample_baked(station - .25).direction_to(point).orthogonal()
		for offset in offsets:
			var route := spawn_route_at(center + shoulder * offset, lane, radius, airborne, siege)
			if not route.is_empty():
				return route
	# Fallback to authored road entry if a corridor mouth runs into water/cliffs at max zoom.
	if has_tangent_corridor and not paths.is_empty():
		var fallback := paths[posmod(lane, paths.size())]
		var fb_entry := fallback[0]
		var fb_out := fallback[1].direction_to(fb_entry)
		if fb_out.is_zero_approx():
			fb_out = fire_point.direction_to(fb_entry)
		var fb_shoulder := fb_out.orthogonal()
		for step in 25:
			var center := fb_entry + fb_out * (step * 1.5 * UNITS)
			for offset in offsets:
				var route := spawn_route_at(center + fb_shoulder * offset, lane, radius, airborne, siege)
				if not route.is_empty():
					return route
	return []

func motion_against_world(start: Vector2, motion: Vector2, radius: float, airborne := false) -> Vector2:
	var finish := start + motion
	if airborne or motion.is_zero_approx():
		return finish
	if navigation.wall_on_segment(start, finish, radius) >= 0 or not navigation.clear_segment(start, finish, radius):
		return start
	return finish

# The camera is fixed: select a direction once per swing, including buffered combo hits.
# Offset to the nearest reachable contact point. The herald can be hit at its rim.
func sword_lock_offset(facing: Vector2, reach: float) -> Vector2:
	var best_distance := INF
	var best_alignment := -2.
	var result := Vector2.ZERO
	for foe in combat.enemies:
		if foe.removed or foe.health <= 0. or (foe.kind == combat.Enemy.SHADE and not foe.lit):
			continue
		var delta: Vector2 = foe.position - player
		var distance := delta.length()
		if distance < .01: continue
		var bearing := delta / distance
		var contact_distance := maxf(0., distance - foe.radius) if foe.kind == combat.Enemy.HERALD else distance
		if contact_distance > reach + SWORD_STEP_LIMIT and not is_equal_approx(contact_distance, reach + SWORD_STEP_LIMIT): continue
		var alignment := bearing.dot(facing)
		if is_finite(best_distance) and is_equal_approx(contact_distance,best_distance):
			if alignment <= best_alignment: continue
		elif contact_distance > best_distance:
			continue
		if sword_reaches(player, player + bearing * minf(distance, maxf(reach, contact_distance))):
			result = bearing * maxf(.01, contact_distance)
			best_distance = contact_distance
			best_alignment = alignment
	return result

func sword_reaches(origin: Vector2, target: Vector2) -> bool:
	if origin.is_equal_approx(target):
		return true
	var end := floor_at(target)
	if River.depth_at(end) > River.WADE_LIMIT:
		return false
	return not rail_transparent_ray_blocked(floor_at(origin,.37),end + Vector3.UP*.37)
func rail_transparent_ray_blocked(start: Vector3, end: Vector3) -> bool:
	sight_ray.from = start
	sight_ray.to = end
	var space := stage.get_world_3d().direct_space_state
	var hit := space.intersect_ray(sight_ray)
	while not hit.is_empty():
		var obstacle := hit.collider as Node
		if not obstacle or not obstacle.is_in_group(SWORD_THROUGH_RAIL):
			break
		# Cast the full segment again so solid cover immediately beyond the rail still counts.
		sight_excludes.append(hit.rid)
		sight_ray.exclude = sight_excludes
		hit = space.intersect_ray(sight_ray)
	if sight_excludes.size() > 1:
		sight_excludes.resize(1)
		sight_ray.exclude = sight_excludes
	return not hit.is_empty()

func preview_watcher_motion(start: Vector2, motion: Vector2, _radius: float) -> Vector2:
	var walker = stage.walker
	var step := Vector3(motion.x, 0.0, motion.y) / UNITS
	var target: Vector3 = walker.global_position + step
	if not walker.can_wade_to(Vector2(target.x, target.z)):
		return start
	var hit: KinematicCollision3D = walker.move_and_collide(walker.ground_combat_motion(step), true)
	return field_point(walker.global_position + hit.get_travel()) if hit else start + motion


func move_watcher_in_world(start: Vector2,motion: Vector2,_radius: float) -> Vector2:
	if start.distance_squared_to(field_point(stage.walker.global_position)) > 200.:
		return start
	return field_point(stage.walker.apply_combat_motion(Vector3(motion.x,0,motion.y)/UNITS))


func prepare_pursuit(from: Vector2, radius: float) -> void:
	var path := navigation.path(from, player, radius)
	# Reuse only the exact opening query. A dash or a changed barricade
	# takes the ordinary path, and the first combat tick discards the batch.
	staged_pursuits[[from, player, radius, navigation.revision]] = path

func find_motion_path(from: Vector2, to: Vector2, radius: float, airborne := false) -> PackedVector2Array:
	if airborne: return PackedVector2Array([to])
	if not staged_pursuits.is_empty():
		navigation.sync_walls()
		var key := [from, to, radius, navigation.revision]
		if staged_pursuits.has(key):
			return staged_pursuits[key]
	return navigation.path(from, to, radius)

func pace_factor(at: Vector2) -> float:
	for patch: Array in manifest.get("mud",[]):
		var center := to_field(patch[0])
		var span: Vector2 = patch[1]*UNITS*Layout.METERS_PER_PIXEL
		if ((at-center)/span).length_squared() < 1.:
			return .75
	return 1.

func night_fraction() -> float:
	return clampf(night_age/watch_length,0.,1.)

func toggle_crossing() -> bool:
	if biome != 2 or hazards.bridge_cooldown > 0.:
		return false
	detour_open = not detour_open
	hazards.bridge_cooldown = 15.
	combat.reroute()
	return true
func announce(words: String) -> void:
	report.emit(words)

func play_cue(cue_name: String, pitch_override := -1.0) -> void:
	if is_instance_valid(audio_sys):
		audio_sys.play_cue(cue_name, pitch_override)


func begin_guard(number: int) -> void:
	rescued = false
	herald_slain = false
	stage_boss_spawned = false
	boss_slain_title = ""
	next_hearth_hit_sound = 0.0
	dawn_warned = false
	primary = PrimaryArms.new(self)
	art_cooldowns = [0.0, 0.0, 0.0]
	_art_pending.clear()
	ring_origin = Vector2.INF
	spark_wait = 0.
	chase_phase = 0
	chase_next = 0.
	chase_target = null
	dash_hits.clear()
	arsenal = Arsenal.new(self)
	next_bellows_lane = 0
	machine_wait = BELLOWS_INTERVAL if manifest.get("industry", "") == "bellows" else 0.
	machine_active = 0.
	bridge_alert_lane = -1
	bridge_alert_at = -20.
	_build_tangent_corridor()
	prepare_sign(number)
	_clear_echo()
	hazards.reset_weather()
	combat.set_vitality_rank(skill("vitality"))
	combat.reset_night()
	night_age = 0.
	next_training_at = 0.
	night = true
	lantern_on = oil > 0.0
	ended = false
	watch_length = float(WATCH_LENGTH[manifest.id])
	wave_warned = false
	bone_drops.clear()
	hard_giants_slain = 0
	var rng: RandomNumberGenerator = stage.campaign.legacy.stream("packs/"+stage.campaign.night_key())
	var hard: bool = stage.campaign.get("hard_mode") == true
	spawner.schedule = CampWaves.arrange(self, rng, hard)
	watch_xp = CampWaves.xp_shares(self, spawner.schedule)
	watch_defeats = 0
	spawner.cursor = 0
	spawn_retry_at = 0.0
	_last_spawn_age = 0.0
	_quiet_spawn_timer = 0.0
	_floor_spawn_serial = 0
	if teaching_watch():
		combat.towers[1].cooldown = BOW_READY
	play_cue("wave")

func camp_damage_scale() -> float:
	var base := float(CAMP_DAMAGE_SCALE.get(manifest.id, 1.0))
	if is_instance_valid(stage):
		if stage.campaign.extreme_mode:
			return base * 1.25
		if stage.campaign.hard_mode:
			return base * 1.05
	return base * 0.85

func teaching_watch() -> bool:
	return manifest.id == "fallen_king" and run.cycle == 1

func forgiveness_tier() -> int:
	# Early camps give wider dodge/hit windows so players learn combat rhythm smoothly before late-game precision.
	if manifest.id in ["fallen_king", "ossuary_hunt", "wreck"]:
		return 2
	if manifest.id in ["charcoal_kilns", "sandstone", "watermill", "wood_outpost"]:
		return 1
	return 0

func mist_strength() -> float:
	if biome != 0:
		return 0.
	return smoothstep(0.,2.5,8.-hazards.weather_left)*smoothstep(0.,2.5,hazards.weather_left)

func light_radius_scale() -> float:
	return 1.-.30*mist_strength()

func active_boss():
	for foe in combat.enemies:
		if not foe.removed and not foe.boss_title.is_empty():
			return foe
	return null

func boss_still_expected() -> bool:
	if active_boss() != null:
		return true
	for i in range(spawner.cursor, spawner.schedule.size()):
		if spawner.schedule[i][3]:
			return true
	return false
func _release_remaining_bosses() -> void:
	while spawner.remaining() > 0:
		var row: Array = spawner.schedule[spawner.cursor]
		if row[3]:
			if night_age < spawn_retry_at:
				return
			var arrived := false
			for offset in paths.size():
				if scheduled_spawn(row[1], (int(row[2]) + offset) % paths.size()):
					arrived = true
					break
			if not arrived:
				spawn_retry_at = night_age + 1.0
				return
		spawner.cursor += 1

func tick_combat_arts(delta: float) -> void:
	for i in art_cooldowns.size():
		if art_cooldowns[i] > 0.0:
			art_cooldowns[i] = maxf(0.0, art_cooldowns[i] - delta)
	if _art_pending.is_empty():
		return
	var remain: Array[Dictionary] = []
	for p: Dictionary in _art_pending:
		p.left = float(p.left) - delta
		if float(p.left) <= 0.0:
			_resolve_combat_art_impact(int(p.index), Vector2(p.dir))
		else:
			remain.append(p)
	_art_pending = remain

func cast_combat_art(index: int, dir := Vector2.ZERO) -> bool:
	if index < 0 or index >= ART_IDS.size():
		return false
	if art_cooldowns[index] > 0.05:
		return false
	if is_instance_valid(stage) and is_instance_valid(stage.walker) and stage.walker.climbing.state != stage.walker.Climbing.State.FREE:
		return false
	var art_id: StringName = ART_IDS[index]
	var facing := dir.normalized() if not dir.is_zero_approx() else (aim.normalized() if not aim.is_zero_approx() else Vector2.DOWN)
	aim = facing
	art_cooldowns[index] = float(ART_COOLDOWNS[index]) if night else 1.2
	var durs := [0.56, 0.62, 0.58]
	var dur: float = float(durs[index])
	if is_instance_valid(stage) and is_instance_valid(stage.walker):
		var yaw := atan2(facing.x, facing.y)
		stage.walker.heading = yaw
		stage.walker.figure.trigger_combat_art(art_id, dur)
	match index:
		0: # [1] 回旋斩 — immediate 360-degree spin slash!
			play_cue("art_whirlwind")
			_resolve_combat_art_impact(0, facing)
		1: # [2] 跃步裂地斩 — short forward lunge + heavy slam at 0.28s!
			play_cue("shear")
			if is_instance_valid(stage) and is_instance_valid(stage.walker):
				var lunge_m := 2.0
				var target_2d := motion_against_world(player, facing * (lunge_m * UNITS), 15.0, false)
				var delta_2d := target_2d - player
				stage.walker.apply_combat_motion(Vector3(delta_2d.x / UNITS, 0.0, delta_2d.y / UNITS))
				player = field_point(stage.walker.global_position)
			_art_pending.append({"index": 1, "left": 0.28, "dir": facing})
		2: # [3] 提灯耀闪 — overhead lantern flash at 0.16s!
			play_cue("burn")
			_art_pending.append({"index": 2, "left": 0.16, "dir": facing})
	return true

func _resolve_combat_art_impact(index: int, facing: Vector2) -> void:
	var walker_pos: Vector3 = stage.walker.global_position if (is_instance_valid(stage) and is_instance_valid(stage.walker)) else floor_at(player, 0.0)
	var yaw := atan2(facing.x, facing.y)
	var base_dmg := 22.0 + float(skill("blade")) * 5.0
	if is_instance_valid(stage) and stage.campaign != null:
		base_dmg += float(stage.campaign.legacy.stat_bonus_blade_damage()) * 0.85
	match index:
		0: # [1] 回旋斩: 360° 周围横扫
			var center_2d := player
			if is_instance_valid(stage) and is_instance_valid(stage.walker):
				stage.walker.figure.spawn_art_vfx(&"whirlwind", walker_pos, yaw)
			if not night or ended or combat == null:
				return
			var rad := 3.15 * UNITS
			var dmg := maxf(34.0, base_dmg * 1.32)
			var hits := 0
			for foe in combat.enemies:
				if foe.removed or foe.health <= 0.0:
					continue
				if foe.position.distance_squared_to(center_2d) <= (rad + foe.radius) ** 2:
					var is_b: bool = (not foe.boss_title.is_empty()) or foe.kind == combat.Enemy.HERALD
					combat.damage_enemy(foe, dmg * (0.80 if is_b else 1.0), false, false, false)
					foe.burned = maxf(foe.burned, 2.2)
					foe.hit_hold = maxf(foe.hit_hold, 0.05)
					var push_dir: Vector2 = (foe.position - center_2d).normalized()
					if push_dir.is_zero_approx(): push_dir = facing
					foe.velocity_hit = push_dir
					if not is_b:
						foe.stagger = maxf(foe.stagger, 0.30)
						foe.knock += push_dir * 42.0
					hits += 1
			weapon_impact.emit(facing, 5.2)
			if hits > 0:
				play_cue("iron" if hits >= 2 else "bone")
		1: # [2] 跃步裂地斩: 前方重击破甲 + 打断
			var impact_2d := player + facing * (1.25 * UNITS)
			var impact_world := floor_at(impact_2d, 0.0)
			if is_instance_valid(stage) and is_instance_valid(stage.walker):
				stage.walker.figure.spawn_art_vfx(&"leap_slam", impact_world, yaw)
			play_cue("art_leap_slam")
			if not night or ended or combat == null:
				return
			var rad := 3.45 * UNITS
			var dmg := maxf(54.0, base_dmg * 1.95)
			for foe in combat.enemies:
				if foe.removed or foe.health <= 0.0:
					continue
				if foe.position.distance_squared_to(impact_2d) <= (rad + foe.radius) ** 2:
					var is_b: bool = (not foe.boss_title.is_empty()) or foe.kind == combat.Enemy.HERALD
					var armored: bool = (not foe.boss_title.is_empty()) or foe.kind in [combat.Enemy.COLOSSUS, combat.Enemy.BELL, combat.Enemy.HERALD]
					combat.damage_enemy(foe, dmg * (1.28 if armored else 1.0) * (0.80 if is_b else 1.0), false, true, false)
					foe.stagger = maxf(foe.stagger, 0.25 if is_b else 0.75)
					foe.hit_hold = maxf(foe.hit_hold, 0.09)
					chill(foe, 0.30, 2.8)
					var push_dir: Vector2 = (foe.position - impact_2d).normalized()
					if push_dir.is_zero_approx(): push_dir = facing
					foe.velocity_hit = push_dir
					if not is_b:
						foe.tell = 0.0
						foe.attack_pose = 0.0
						foe.knock += push_dir * 54.0
			weapon_impact.emit(facing, 9.2)
		2: # [3] 提灯耀闪: 大范围破隐 + 震退控场 + 灼烧
			var center_2d := player
			if is_instance_valid(stage) and is_instance_valid(stage.walker):
				stage.walker.figure.spawn_art_vfx(&"lantern_nova", walker_pos, yaw)
			play_cue("art_lantern_nova")
			if not night or ended or combat == null:
				return
			var reveal_rad := 7.0 * UNITS
			var rad := 5.4 * UNITS
			var dmg := maxf(24.0, base_dmg * 0.90)
			for foe in combat.enemies:
				if foe.removed or foe.health <= 0.0:
					continue
				var d_sq: float = foe.position.distance_squared_to(center_2d)
				if d_sq <= (reveal_rad + foe.radius) ** 2:
					foe.lit = true
					foe.revealed_left = maxf(foe.revealed_left, 5.2)
				if d_sq <= (rad + foe.radius) ** 2:
					var is_b: bool = (not foe.boss_title.is_empty()) or foe.kind == combat.Enemy.HERALD
					var bonus := 1.70 if foe.kind in [combat.Enemy.SHADE, combat.Enemy.MOTH] else 1.0
					combat.damage_enemy(foe, dmg * bonus * (0.75 if is_b else 1.0), true, false, false)
					foe.burned = maxf(foe.burned, 2.5)
					foe.hit_hold = maxf(foe.hit_hold, 0.07)
					chill(foe, 0.35, 3.0)
					var push_dir: Vector2 = (foe.position - center_2d).normalized()
					if push_dir.is_zero_approx(): push_dir = facing
					foe.velocity_hit = push_dir
					if not is_b:
						foe.stagger = maxf(foe.stagger, 0.85)
						foe.tell = 0.0
						foe.attack_pose = 0.0
						foe.knock += push_dir * 78.0
			weapon_impact.emit(facing, 6.2)

func step_guard(delta: float) -> void:
	if ended:
		return
	clock += delta
	if manifest.has("industry") and combat.towers[0].level>0:
		machine_phase = fmod(machine_phase+delta*(2.1 if machine_active>0. else .32),TAU)
	player = field_point(stage.walker.global_position)
	still = still+delta if player.distance_squared_to(previous_player)<.16 else 0.
	previous_player = player
	if night:
		var prior_age := night_age
		if night_age < watch_length:
			delta = minf(delta, watch_length - night_age)
		night_age += delta
		hazards.tick(delta)
		if night_age >= watch_length:
			if not combat.enemy_sys.dawn_light:
				combat.enemy_sys.dawn_light = true
				for foe in combat.enemies:
					foe.ignite_at_dawn()
			_release_remaining_bosses()
		else:
			var warning: Array = CampWaves.WARNINGS[manifest.id]
			if not wave_warned and night_age >= float(warning[0]) * watch_length:
				wave_warned = true
				if spawner.remaining() > 0:
					stage.campaign.notice("敌潮将近", warning[1], "wave", 2, "wave")
			if night_age >= spawn_retry_at and spawner.remaining() > 0 and night_age >= float(spawner.schedule[spawner.cursor][0]):
				var next_row: Array = spawner.schedule[spawner.cursor]
				var next_is_boss: bool = next_row.size() > 3 and next_row[3] == true
				var active_cap := MAX_ACTIVE_ENEMIES
				if is_instance_valid(stage) and stage.campaign != null:
					if stage.campaign.extreme_mode:
						active_cap = MAX_ACTIVE_ENEMIES_EXTREME
					elif stage.campaign.hard_mode:
						active_cap = MAX_ACTIVE_ENEMIES_HARD
				if next_is_boss or combat.count_enemies() < active_cap:
					refresh_lights()
					if not spawner.release(night_age, scheduled_spawn):
						spawn_retry_at = night_age + 1.0
			_step_floor_spawner(delta)
		step_bone_drops(delta)
		if horn_dread_left > 0.0:
			horn_dread_left = maxf(0.0, horn_dread_left - delta)
			for foe in combat.enemies:
				if not foe.removed:
					chill(foe, 0.25, 0.35)
		if wine_flame_left > 0.0:
			wine_flame_left = maxf(0.0, wine_flame_left - delta)
		if cauldron_regen_active and combat.player_hp > 0.0 and combat.player_hp < combat.player_hp_max:
			combat.player_hp = minf(combat.player_hp_max, combat.player_hp + 1.5 * delta)
		var dawn_mark := watch_length - 15.0
		if not dawn_warned and dawn_mark > 10.0 and prior_age < dawn_mark and night_age >= dawn_mark:
			dawn_warned = true
			announce("东方泛白 · 晨光将焚尽群敌，首领仍须击败。" if boss_still_expected() else "东方河谷泛起微白 · 再守十五秒即是破晓！")
		_advance_skills(delta)
		arsenal.advance(delta)
		_step_machine(delta)
		if teaching_watch():
			if prior_age < BOW_READY and night_age >= BOW_READY:
				announce("西路爬尸正在围栏前聚集，旧弩床已上弦。")
			var lamp_hint := CampWaves.FIRST_SHADE - 2.
			if prior_age < lamp_hint and night_age >= lamp_hint:
				announce("桥口有阴影靠近 · 把影潜者引到灯盆前，让它显形。" if combat.towers[2].lit else "桥口有阴影靠近 · 按 F 举灯，让影潜者显形。")
		if manifest.has("echo_origin"):
			_step_echo(delta)
		if lantern_on:
			oil = maxf(0.,oil-1.25*delta*(1.55 if skill("lamp")>=3 else 1.)*(.85 if "北墙誓物" in run.relics else 1.)*(.70 if "灯油石瓶" in run.relics else 1.)*(1.35 if "焦油灯罩" in run.relics else 1.))
			lantern_on = oil > 0.
			if lantern_on:
				_taunt_wait -= delta
				if _taunt_wait <= 0.0:
					_taunt_wait = 0.12
					_step_lantern_taunt()
		var boss_overtime: bool = active_boss() != null and night_age > watch_length + 1.5
		if fire_hp > 0.0 and not ended and (not combat.enemy_sys.dawn_light or boss_overtime):
			var burn_scale := 1.15 if stage.campaign.extreme_mode else (1.04 if stage.campaign.hard_mode else 1.0)
			var burn_rate := float(CAMP_FIRE_BURN.get(manifest.id, 1.10)) * burn_scale
			if boss_overtime:
				burn_rate *= 0.40
			fire_hp = maxf(0.0, fire_hp - burn_rate * delta)
			if fire_hp <= 0.0:
				finish_guard(false)
				return
	refresh_lights()
	combat.tick(delta)
	if night and not ended:
		_step_wave_phase_notices()
	if not staged_pursuits.is_empty():
		staged_pursuits.clear()
	if night and not ended and fire_hp <= 0.0:
		finish_guard(false)
		return
	if night and combat.enemy_sys.dawn_light and spawner.remaining() == 0 and combat.count_enemies() == 0:
		finish_guard(true)
		return
	if player.distance_squared_to(field_point(stage.walker.global_position)) > 12. ** 2:
		var point := floor_at(player)
		stage.walker.place_at(Layout.world_to_pixels(Vector2(point.x,point.z)))

func can_ring_jaw() -> bool:
	if not night or not manifest.has("echo_origin"):
		return false
	var winch = combat.towers[0]
	return winch.level > 0 and winch.health > 0. and player.distance_to(winch.position) <= stage.campaign.HAND_REACH

func ring_jaw() -> bool:
	if not can_ring_jaw() or echo_cooldown > 0.:
		return false
	echo_hits.clear()
	echo_age = 0.
	echo_cooldown = 16.
	announce("颌骨震鸣 · 趁地面敌人失衡出剑")
	return true
func _clear_echo() -> void:
	echo_age = -1.
	echo_cooldown = 0.
	echo_hits.clear()

const ECHO_IMPACT := .115

func echo_fraction(age: float) -> float:
	return clampf((age-ECHO_IMPACT)/(ECHO_DURATION-ECHO_IMPACT),0.,1.)

func _step_echo(delta: float) -> void:
	echo_cooldown = maxf(0.,echo_cooldown-delta)
	if echo_age < 0.:
		return
	var prior := echo_age
	echo_age = minf(ECHO_DURATION,echo_age+delta)
	if echo_age < ECHO_IMPACT: return
	if prior < ECHO_IMPACT:
		play_cue("jaw_strike")
		stage.campaign.lighting.strike_jaw()
	var inner := echo_fraction(prior)*ECHO_REACH*UNITS
	var outer := echo_fraction(echo_age)*ECHO_REACH*UNITS
	for foe in combat.enemies:
		if foe.removed or foe.kind == combat.Enemy.MOTH or echo_hits.has(foe.get_instance_id()):
			continue
		var distance: float = foe.position.distance_to(echo_center)
		if distance >= inner-foe.radius and distance <= outer+foe.radius:
			echo_hits[foe.get_instance_id()] = true
			foe.tell = 0.
			foe.attack_target = combat.Enemy.TARGET_NONE
			foe.stagger = maxf(foe.stagger,1.45+.25*combat.towers[0].level)
			if foe.is_ossuary_champion():
				foe.sundered = maxf(foe.sundered, foe.stagger)
			combat.add_ring(foe.position,19.,Color("#dcc48c"),.32)
	if echo_age >= ECHO_DURATION:
		echo_age = -1.

func special_blade_damage_bonus() -> float:
	if stage and stage.campaign and stage.campaign.legacy and stage.campaign.legacy.has_method("stat_bonus_blade_damage"):
		return float(stage.campaign.legacy.stat_bonus_blade_damage())
	return 0.0

func special_camp_heal_scale() -> float:
	if stage and stage.campaign and stage.campaign.legacy and stage.campaign.legacy.has_method("stat_bonus_camp_heal"):
		return 1.0 + float(stage.campaign.legacy.stat_bonus_camp_heal())
	return 1.0

func heal_fire(amount: float) -> void:
	if not ended:
		var scale := 1.0
		if stage and stage.campaign and stage.campaign.legacy and stage.campaign.legacy.has_method("stat_bonus_fuel_bonus"):
			scale += float(stage.campaign.legacy.stat_bonus_fuel_bonus())
		fire_hp = minf(100.0, fire_hp + amount * scale)

func hurt_fire(amount: float, enemy_hit := false) -> void:
	if not night or ended or amount <= 0.0 or fire_hp <= 0.0:
		return
	if enemy_hit and "嗜血断刃" in run.relics:
		amount *= 1.25
	if enemy_hit and stage and stage.campaign and stage.campaign.legacy and stage.campaign.legacy.has_method("stat_bonus_fire_mitigation"):
		amount *= (1.0 - float(stage.campaign.legacy.stat_bonus_fire_mitigation()))
	fire_hp = maxf(0., fire_hp - amount)
	if enemy_hit:
		if night_age >= next_hearth_hit_sound:
			play_cue("hearth_hit")
			next_hearth_hit_sound = night_age + 0.45
		hearth_damaged.emit(fire_hp)
	if fire_hp <= 0.:
		finish_guard(false)

func finish_guard(won: bool) -> void:
	if ended:
		return
	ended = true
	night = false
	lantern_on = false
	primary = PrimaryArms.new(self)
	arsenal = Arsenal.new(self)
	dash_hits.clear()
	if won:
		step_bone_drops(2.)
	bone_drops.clear()
	cauldron_regen_active = false
	_clear_echo()
	if won:
		combat.clear_enemies()
		if boss_slain_title.is_empty() and not combat.enemy_sys.dawn_light:
			combat.effects_layer.effects.clear()
		combat.effects_layer.spirits.clear()
	else:
		play_cue("lost")
	vigil_finished.emit(won)

func refresh_lights() -> void:
	var radius_scale := light_radius_scale()
	var sources: Array[Dictionary] = []
	if fire_hp > 0.:
		sources.append({"position":fire_point,"radius":lerpf(62.,219.,fire_hp/100.)*radius_scale,"energy":1.33,"height":1.15})
	if lantern_on and oil > 0.:
		sources.append({"position":player,"radius":lamp_reach(),"energy":.70,"height":1.15,"through_rails":true})
	for source in combat.light_sources():
		var copy: Dictionary = source.duplicate()
		copy.radius *= radius_scale
		sources.append(copy)
	combat.refresh_links()
	light_manager.set_sources(sources,combat.light_links())

# These accents describe the first action taken with a new lesson. They are visual only.
func consume_skill_debut(family: String) -> bool:
	if not stage.campaign.skill_debuts.erase(family):
		return false
	return not Engine.get_meta("vigil_original_feedback", false)

func _blade_debut(at: Vector2, facing: Vector2, heavy: bool) -> void:
	var id: String = stage.campaign.skill_debuts.get("blade", "")
	if id.is_empty() or skill("blade") in [4,6] and not heavy:
		return
	if consume_skill_debut("blade"):
		var radius: float = combat.player_sys.sword_reach(heavy,combat.combo)
		var arc := acos(combat.player_sys.sword_cone(heavy,combat.combo))
		for i in 9:
			var start := facing.rotated(lerpf(-arc, arc, i/9.)) * radius
			var end := facing.rotated(lerpf(-arc, arc, (i+1)/9.)) * radius
			combat.add_shot(at + start, at + end, Color("#d7ecff"), .18)

func skill(id: String) -> int:
	return stage.campaign.legacy.strength(id)

func damage_from_weapon(foe, amount: float, flame := false, weapon_tag := "", rank := 0) -> void:
	if weapon_tag in ["", "blade", "hook", "quake"]:
		foe.provoke(3.0)
	var final_dmg := amount
	var ignore_armor := false
	if not weapon_tag.is_empty() and is_instance_valid(foe):
		var Enemy = combat.Enemy
		var is_heavy: bool = foe.kind in [Enemy.COLOSSUS, Enemy.BELL, Enemy.HERALD] or not str(foe.boss_title).is_empty()
		var is_air_or_shadow: bool = foe.kind in [Enemy.MOTH, Enemy.SHADE, Enemy.HEXER]
		var is_swarm: bool = foe.kind in [Enemy.CRAWLER, Enemy.SHADE]
		if weapon_tag in ["blade", "bolt", "hook", "quake"]:
			if is_heavy:
				final_dmg *= 1.22 if weapon_tag == "quake" else 1.16
				if rank >= 7 or (weapon_tag == "quake" and rank >= 4):
					ignore_armor = true
				if weapon_tag == "quake" and rank >= 4:
					foe.sundered = maxf(foe.sundered, 3.5)
			elif foe.kind == Enemy.MOTH:
				final_dmg *= 0.80
		elif weapon_tag in ["ring", "oil", "step"]:
			if is_swarm and rank >= 7:
				final_dmg *= 1.16
			elif foe.kind in [Enemy.COLOSSUS, Enemy.MOTH]:
				final_dmg *= 0.68
		elif weapon_tag in ["spark", "lamp", "frost"]:
			if is_air_or_shadow:
				final_dmg *= 1.24 if weapon_tag == "frost" else 1.18
			elif foe.kind == Enemy.COLOSSUS:
				final_dmg *= 0.70
		elif weapon_tag == "reaper":
			if foe.kind in [Enemy.HEXER, Enemy.BELL]:
				final_dmg *= 1.22
			elif foe.kind == Enemy.CRAWLER:
				final_dmg *= 0.80
			if rank >= 4 and foe.health < foe.max_health * 0.40:
				final_dmg *= 1.18
		if not str(foe.boss_title).is_empty() or foe.kind == Enemy.HERALD:
			if weapon_tag in ["ring", "spark", "bolt", "hook", "oil", "step", "quake", "frost", "reaper"]:
				final_dmg *= 0.62
			elif weapon_tag == "blade":
				final_dmg *= 0.78
	combat.damage_enemy(foe, final_dmg, flame, ignore_armor)

func record_defeat(foe, amount: int) -> void:
	if ended or not night: return
	arsenal.shatter(foe)
	if foe.kind == combat.Enemy.COLOSSUS and manifest.id == "ossuary_hunt":
		hard_giants_slain += 1
	if foe.kind == combat.Enemy.HERALD:
		herald_slain = true
		boss_slain_title = foe.boss_title if not foe.boss_title.is_empty() else "永夜先驱"
		combat.add_ring(foe.position, 92.0, Color("#ffd479"), 0.75)
		announce("永夜先驱随晨风消散：「北山……终于不再冷了……」")
	elif not foe.boss_title.is_empty():
		boss_slain_title = foe.boss_title
		combat.add_ring(foe.position, 92.0, Color("#ffd479"), 0.75)
		var is_ext: bool = is_instance_valid(stage) and stage.campaign.extreme_mode
		var is_hrd: bool = is_instance_valid(stage) and stage.campaign.get("hard_mode") == true
		var b_emb := 18 if is_ext else (12 if is_hrd else 7)
		var b_bon := 12 if is_ext else (8 if is_hrd else 5)
		run.gain_materials(b_emb, b_bon)
		play_cue("dawn")
		var echo := "击败%s" % foe.boss_title
		if "断剑骸将" in foe.boss_title:
			echo = "断剑骸将轰然跪倒 · 「重链已断……族人快退回北谷……」"
		elif "鸣钟沙主" in foe.boss_title:
			echo = "鸣钟沙主铜钟碎裂 · 「雾散了……听见归乡的钟声了吗……」"
		elif "渡潮影魁" in foe.boss_title:
			echo = "渡潮影魁沉归河底 · 「水门开了……别再困在黑水里了……」"
		announce(echo)
	if foe.receipt != "":
		var legacy = stage.campaign.legacy
		var receipt: String = stage.campaign.night_key()+"/"+foe.receipt
		var before: int = legacy.pending
		var earned: int = foe.get_meta("vigil_xp", amount)
		if manifest.id == "fallen_king" and foe.has_meta("vigil_xp") and not legacy.claims.has(receipt) and watch_defeats < watch_xp.size():
			earned = watch_xp[watch_defeats]
			watch_defeats += 1
		elif foe.position.distance_to(fire_point) >= OUTER_RING_RADIUS and player.distance_to(fire_point) >= 115.0:
			earned = roundi(float(earned) * 1.20)
			oil = minf(100.0, oil + 4.5)
			combat.add_ring(foe.position, 18.0, Color("#7de2d1"), 0.28)
		legacy.award(receipt,earned,false)
		if before == 0 and legacy.pending > 0 and not Engine.get_meta("vigil_original_feedback", false):
			stage.campaign.lesson_beat_left = .12

func drop_bones(at: Vector2, amount: int) -> void:
	if amount > 0:
		bone_drops.append({"at":at,"age":0.,"amount":amount})

func step_bone_drops(delta: float) -> void:
	for i in range(bone_drops.size()-1,-1,-1):
		var drop := bone_drops[i]
		drop.age += delta
		if drop.age >= .96:
			run.gain_materials(0, int(drop.amount))
			bone_drops.remove_at(i)

func watcher_fell() -> void:
	if rescued or fire_hp <= 25.:
		finish_guard(false)
		return
	rescued = true
	stage.campaign.cancel_pointer_charge()
	combat.player_sys.begin_recovery()
	fire_hp -= 25.
	combat.player_hp = .5*combat.player_hp_max
	stage.walker.place_at(manifest.fire)
	player = field_point(stage.walker.global_position)
	combat.player_sys.safety_grace = 2.
	combat.add_ring(player,69.,Color("#ffc17c"),.6)
	play_cue("rite")
	stage.campaign.notice("营火渡魂救起！", "消耗 25 点火势拉回一命（本夜仅限 1 次，剩余火势 %d/100）" % ceili(fire_hp), "alarm", 4, "fire_revive")

func prepare_sign(number: int) -> void:
	if manifest.id == "ossuary_hunt":
		main_lane = 1
		threat = 2
		return
	if manifest.id == "watermill":
		main_lane = 2
		threat = 1
		return
	var signs: Array[Vector2i] = []
	for beat: Array in CampWaves.BEATS[manifest.id]:
		var lane: int = beat[1]
		if lane >= 3: continue
		for kind: int in beat[2]:
			if kind in [CampWaves.S,CampWaves.M,CampWaves.G,CampWaves.B,CampWaves.KING]:
				signs.append(Vector2i(lane,2 if kind == CampWaves.S else 1 if kind == CampWaves.M else 0))
				break
	var rng: RandomNumberGenerator = stage.campaign.legacy.stream("threat/%d/%s/%d"%[run.cycle,manifest.id,number])
	var print_on_trail: Vector2i = signs[rng.randi_range(0,signs.size()-1)]
	main_lane = print_on_trail.x
	threat = print_on_trail.y

func lane_bearing(lane: int) -> String:
	var road := enemy_path(lane)
	if road.is_empty():
		return "前"
	var offset: Vector2 = road[0]
	return ("东" if offset.x > 0.0 else "西") if absf(offset.x) > absf(offset.y) else ("南" if offset.y > 0.0 else "北")

func _step_wave_phase_notices() -> void:
	if wave_phases.is_empty() or stage.campaign.current != self:
		return
	var final_phase: Dictionary = wave_phases.back()
	if int(final_phase.lane) < 0 and night_age >= float(final_phase.at):
		var shown: bool = stage.campaign.notice_key == "phase_climax" and stage.campaign.notice_left > 0.
		if not final_phase.warned or shown:
			var attackers := 0
			var lanes := {}
			if not combat.enemy_sys.dawn_light:
				for foe in combat.enemies:
					if foe.removed or foe.health <= 0. or not foe.receipt.is_valid_int(): continue
					var index := int(foe.receipt)
					if index < 0 or index >= spawner.schedule.size() or float(spawner.schedule[index][0]) < float(final_phase.at): continue
					attackers += 1
					lanes[foe.lane] = true
			if attackers >= CLIMAX_MIN_ATTACKERS and lanes.size() >= 2:
				if not final_phase.warned:
					final_phase.warned = true
					stage.campaign.notice("敌群合围", "敌人正从多路逼近营火。", "wave", 3, "phase_climax")
			elif shown:
				stage.campaign._clear_announcements()
		return
	if combat.enemy_sys.dawn_light or spawner.remaining() == 0:
		return
	for i in wave_phases.size():
		var phase: Dictionary = wave_phases[i]
		if int(phase.lane) < 0 or phase.get("warned", false):
			continue
		var lead := 0.2 if i == 0 else 4.0
		if night_age >= maxf(0.0, float(phase.at) - lead):
			phase["warned"] = true
			var ln: int = int(phase.lane)
			var bearing := lane_bearing(ln)
			var road := enemy_path(ln)
			if not road.is_empty():
				var marker := corridor_turn if has_tangent_corridor else road[mini(road.size() - 1, maxi(0, road.size() / 3))]
				combat.add_ring(marker, 46.0, Color("#ff6b4a"), 1.2)
			if i == 0:
				announce("第一波主攻来自【%s侧】· 可沿走廊迎前举灯引怪。" % bearing)
			else:
				stage.campaign.notice("敌潮转向 · %s端来袭" % bearing, "下一波主攻将从走廊【%s侧】压境，先经营火外侧拐入。" % bearing, "wave", 3, "phase_%d" % i)

func _step_lantern_taunt() -> void:
	var reach := lamp_reach() * 0.68
	var player_out := player.distance_to(fire_point) >= 135.0
	var turn_r := corridor_turn.distance_to(fire_point) if has_tangent_corridor else 0.0
	var provoked_count := 0
	for existing in combat.enemies:
		if not existing.removed and not existing.is_boss and existing.kind != combat.Enemy.HERALD and existing.aggro_player > 0.0:
			provoked_count += 1
	if provoked_count >= 4:
		return
	for foe in combat.enemies:
		if foe.removed or foe.is_boss or foe.kind == combat.Enemy.MOTH:
			continue
		if has_tangent_corridor and not player_out and foe.position.distance_to(fire_point) > turn_r - 36.0:
			continue
		if lamp_reaches(foe.position, reach):
			var fresh: bool = foe.aggro_player <= 0.2
			foe.provoke(3.0)
			if fresh:
				combat.add_ring(foe.position, 22.0, Color("#ffd166"), 0.30)
				provoked_count += 1
				if provoked_count >= 4:
					break

func sign_text() -> String:
	var bearing := lane_bearing(main_lane)
	return ["地面敌人将从%s侧进攻。","噬火蛾将从%s侧飞向营火。","影潜者将从%s侧进攻，举灯可让它们显形。"][threat] % bearing

func scheduled_spawn(kind: int,lane: int) -> bool:
	var row: Array = spawner.schedule[spawner.cursor] if spawner.cursor < spawner.schedule.size() else []
	var is_boss_row: bool = row.size() > 3 and row[3] == true
	var foe = combat.spawn(kind, lane, row[4] if row.size() > 4 else 0.0)
	var lane_count := maxi(1, corridor_paths.size() if has_tangent_corridor else paths.size())
	if not foe and is_boss_row:
		# Never let a Boss fail to enter due to camera angle or brazier light at the entrance.
		_force_boss_spawn = true
		for off in lane_count:
			foe = combat.spawn(kind, (lane + off) % lane_count, 0.0)
			if foe:
				break
		_force_boss_spawn = false
	elif not foe and not teaching_watch() and (not is_instance_valid(stage) or not stage.in_overview):
		for off in range(1, lane_count):
			foe = combat.spawn(kind, (lane + off) % lane_count, 0.0)
			if foe:
				break
	if not foe:
		return false
	_last_spawn_age = night_age
	_quiet_spawn_timer = 0.0
	foe.receipt = str(spawner.cursor)
	# Distribute ordinary salvage over a group. Bosses keep their own spoils.
	if kind in [combat.Enemy.CRAWLER,combat.Enemy.SHADE,combat.Enemy.MOTH]:
		foe.reward = CampWaves.patrol_salvage(spawner.cursor)
	var boss_entry := false
	if not row.is_empty():
		boss_entry = row.size() > 3 and row[3] == true
		if row.size() > 5:
			foe.reward = row[5]
		if spawner.cursor < watch_xp.size():
			foe.set_meta("vigil_xp", watch_xp[spawner.cursor])
	_apply_spawn_scaling(foe, kind, boss_entry, spawner.cursor)
	var is_ext_boss: bool = stage.campaign.extreme_mode
	var is_hard_boss: bool = stage.campaign.get("hard_mode") == true
	if kind == combat.Enemy.HERALD:
		foe.boss_title = "困难终局 · 永夜狂化先驱" if is_ext_boss else ("普通终局 · 永夜先驱" if is_hard_boss else "终局首领 · 永夜先驱")
		if is_ext_boss:
			foe.max_health *= 1.45
			foe.health = foe.max_health
			foe.power *= 1.32
		elif is_hard_boss:
			foe.max_health *= 1.25
			foe.health = foe.max_health
			foe.power *= 1.20
		stage_boss_spawned = true
		combat.enemy_sys.choose_camp_target(foe)
		announce("%s降临北墙 · 它盯上了你，引它离开营火！" % foe.boss_title)
	elif not stage_boss_spawned and boss_entry:
		if manifest.id == "ossuary_hunt" and kind == combat.Enemy.COLOSSUS:
			stage_boss_spawned = true
			foe.boss_title = "困难首领 · 狂化断剑骸将" if is_ext_boss else ("普通首领 · 断剑骸将" if is_hard_boss else "第一境首领 · 断剑骸将")
			foe.max_health *= (8.8 if is_ext_boss else (7.2 if is_hard_boss else 5.8))
			foe.health = foe.max_health
			foe.power *= (1.60 if is_ext_boss else (1.40 if is_hard_boss else 1.25))
			foe.elite = true
			announce("首领「%s」现身 · 他举剑时绕到背后，或拉响颌骨鸣索震开残盾。" % foe.boss_title)
		elif manifest.id == "sandstone" and kind == combat.Enemy.BELL:
			stage_boss_spawned = true
			foe.boss_title = "困难首领 · 狂化鸣钟沙主" if is_ext_boss else ("普通首领 · 鸣钟沙主" if is_hard_boss else "第二境首领 · 鸣钟沙主")
			foe.max_health *= (6.6 if is_ext_boss else (5.2 if is_hard_boss else 4.2))
			foe.health = foe.max_health
			foe.power *= (1.60 if is_ext_boss else (1.40 if is_hard_boss else 1.28))
			foe.elite = true
			announce("首领「%s」现身沙暴 · 留意钟声催动的兵群" % foe.boss_title)
		elif manifest.id == "root_keep" and kind == combat.Enemy.SHADE:
			stage_boss_spawned = true
			foe.boss_title = "困难首领 · 狂化渡潮影魁" if is_ext_boss else ("普通首领 · 渡潮影魁" if is_hard_boss else "第三境首领 · 渡潮影魁")
			if is_ext_boss:
				foe.max_health *= 1.45
				foe.health = foe.max_health
			elif is_hard_boss:
				foe.max_health *= 1.25
				foe.health = foe.max_health
			foe.armor = 0.28 if is_ext_boss else (0.22 if is_hard_boss else 0.16)
			foe.power *= (1.65 if is_ext_boss else (1.45 if is_hard_boss else 1.30))
			foe.elite = true
			announce("首领「%s」潜入水门 · 点亮火盆或开闸泄水逼出真身" % foe.boss_title)
		elif is_hard_boss:
			stage_boss_spawned = true
			var hard_titles := {
				"fallen_king": "锈甲巡夜将",
				"charcoal_kilns": "焦油炭炉魔",
				"watermill": "断桨河魁",
				"high_bridge": "双像铁卫",
				"wreck": "沉船骸督",
				"wood_outpost": "林下焚咒首",
				"snow_stele": "雪碑影主",
			}
			var base_name: String = str(hard_titles.get(manifest.id, "永夜镇守者"))
			foe.boss_title = ("困难首领 · 狂化" if is_ext_boss else "普通首领 · ") + base_name
			var hp_mult := 5.6 if kind == combat.Enemy.COLOSSUS else 6.8
			if is_ext_boss:
				hp_mult *= 1.30
			foe.max_health *= hp_mult
			foe.health = foe.max_health
			foe.power *= (1.55 if is_ext_boss else 1.35)
			foe.armor = maxf(foe.armor, 0.24 if is_ext_boss else 0.16)
			foe.elite = true
			announce("【%s】压阵登场！击溃首领方可迎来破晓！" % foe.boss_title)

	return true

func _apply_spawn_scaling(foe, kind: int, boss_entry: bool, cursor_idx: int) -> void:
	if biome > 0:
		var health_scale := float(LATE_HEALTH.get(manifest.id, 1.))
		if boss_entry and LATE_BOSS_BASE_HEALTH.has(manifest.id):
			health_scale = float(LATE_BOSS_BASE_HEALTH[manifest.id]) / combat.enemy_sys.get_def(kind).base_health
		foe.max_health *= (1.0 + float(biome) * 0.17) * health_scale
		foe.health = foe.max_health
	if not boss_entry and SLIM_GRUNT_HP.has(manifest.id):
		foe.max_health *= float(SLIM_GRUNT_HP[manifest.id])
		foe.health = foe.max_health
		foe.power *= float(SLIM_GRUNT_POWER.get(manifest.id, 1.0))
	if stage.campaign.extreme_mode:
		foe.max_health *= 1.45
		foe.health = foe.max_health
		foe.speed *= 1.10
		foe.power *= 1.28
		foe.armor = minf(0.62, foe.armor + 0.08)
		if foe.affliction == 0 and (boss_entry or cursor_idx % 2 == 0):
			foe.affliction = 1 + (cursor_idx % 3)
			if foe.affliction == 2:
				foe.armor = minf(0.72, foe.armor + 0.16)
			elif foe.affliction == 3:
				foe.power *= 1.22
	elif stage.campaign.hard_mode:
		foe.max_health *= 1.15
		foe.health = foe.max_health
		foe.speed *= 1.02
		foe.power *= 1.12
		foe.armor = minf(0.48, foe.armor + 0.03)

func _step_floor_spawner(delta: float) -> void:
	if teaching_watch() or spawner.schedule.is_empty() or night_age >= watch_length - 4.0:
		return
	if is_instance_valid(stage) and stage.in_overview:
		return
	var live := combat.count_enemies()
	_quiet_spawn_timer = (_quiet_spawn_timer + delta) if live == 0 else 0.0
	var is_ext: bool = is_instance_valid(stage) and stage.campaign.extreme_mode
	var is_hard: bool = is_instance_valid(stage) and stage.campaign.hard_mode
	var low_cap := 8 if is_ext else (6 if is_hard else 4)
	if not ((live == 0 and _quiet_spawn_timer >= 2.5) or (night_age - _last_spawn_age >= 9.0 and live < low_cap)):
		return
	var lane_count := maxi(1, corridor_paths.size() if has_tangent_corridor else paths.size())
	var lane := _floor_spawn_serial % lane_count
	if not wave_phases.is_empty():
		var active_lane := int(wave_phases[0].lane)
		for ph: Dictionary in wave_phases:
			if night_age >= float(ph.at):
				active_lane = int(ph.lane)
		if active_lane >= 0:
			lane = posmod(active_lane, lane_count)
	var count := 4 if is_ext else (3 if is_hard else 2)
	var kinds: Array[int] = [combat.Enemy.CRAWLER, combat.Enemy.SHADE]
	if is_ext or is_hard:
		kinds.append(combat.Enemy.HEXER)
	var split_flank: bool = lane_count >= 2 and (is_hard or is_ext or night_age >= watch_length * 0.34) and not (manifest.id == "wood_outpost" and night_age <= 22.0)
	var spawned := 0
	for i in count:
		var k: int = kinds[(i + _floor_spawn_serial) % kinds.size()]
		var base_lane := (lane + (i % 2)) % lane_count if split_flank else lane
		var foe = null
		for off in lane_count:
			foe = combat.spawn(k, (base_lane + off) % lane_count, float(i - 1) * 20.0)
			if foe:
				break
		if not foe:
			_force_boss_spawn = true
			var best_lane := lane
			var best_dist := -1.0
			for cand in lane_count:
				var p: PackedVector2Array = enemy_path(cand)
				if not p.is_empty():
					var d := p[0].distance_squared_to(player)
					if d > best_dist:
						best_dist = d
						best_lane = cand
			foe = combat.spawn(k, best_lane, float(i - 1) * 20.0)
			_force_boss_spawn = false
		if foe:
			foe.reward = Vector2i.ZERO
			foe.receipt = ""
			_apply_spawn_scaling(foe, k, false, _floor_spawn_serial + i)
			spawned += 1
	_floor_spawn_serial += 1
	if spawned > 0:
		_last_spawn_age = night_age
		_quiet_spawn_timer = 0.0

func lamp_reach() -> float:
	var rank_scale := 1.0 + 0.15 * mini(skill("lamp"), 3)
	var oath := OathDatabase.lantern_modifiers(run.oaths, still)
	var relic_scale := 1.35 if "焦油灯罩" in run.relics else 1.0
	return 152.0 * rank_scale * light_radius_scale() * float(oath.radius) * relic_scale

func lamp_reaches(point: Vector2, radius: float) -> bool:
	return player.distance_squared_to(point) <= radius * radius and not light_manager.light_blocked(player, point, 1.15)

func release_blade_wave(at: Vector2, dir: Vector2, combo_index: int, heavy: bool, connected: bool, damage: float) -> void:
	primary.blade_cut(at,dir,skill("blade"),combo_index,heavy,connected,damage)

func ring_count() -> int:
	return Lessons.ring_count(skill("ring"))

const RING_LAP := TAU/2.75
const RING_BURST := .72

func spoke_phase(time: float) -> float:
	if skill("ring")<6: return -1.
	return (fposmod(time,RING_LAP+RING_BURST)-RING_LAP)/RING_BURST

func ring_tip(which: int,time: float) -> Vector2:
	if which == 0 and chase_phase != 0 and spoke_phase(time)<0.:
		return chase_tip
	return outer_tip(which,time)

func outer_tip(which: int, time: float) -> Vector2:
	var rank := skill("ring")
	var count := ring_count()
	var inner := count>=4 and which%2==0
	var radius := 62. if inner else 113. if count>=4 else 80.
	var phase := spoke_phase(time)
	var orbit_time := minf(fposmod(time,RING_LAP+RING_BURST),RING_LAP) if rank>=6 else time
	var angle := TAU*which/maxi(count,1) + orbit_time*2.75*(-1. if inner and rank>=5 else 1.)
	if phase>=0.:
		radius += 156.*sin(PI*phase)
		angle += .13*sin(TAU*phase)*(-1. if inner else 1.)
	return player + Vector2.from_angle(angle)*radius

func _advance_skills(delta: float) -> void:
	if delta<=0.: return
	primary.step_waves(delta)
	var count := ring_count()
	var phase := spoke_phase(night_age)
	var burst := phase >= 0.
	if burst:
		var token := floori(night_age/(RING_LAP+RING_BURST))*2+int(phase>=.5)
		if token != primary.spoke_pass:
			primary.spoke_hits.clear()
			primary.spoke_pass = token
	if count > 0 and consume_skill_debut("ring"):
		ring_debut.emit(count - 1)
	for i in count:
		var movement := ring_origin-player if ring_origin!=Vector2.INF else Vector2.ZERO
		var before := chase_tip if i == 0 and chase_phase != 0 else outer_tip(i,night_age-delta) + movement
		var returning := i == 0 and chase_phase == 2
		if burst and i == 0:
			# Finish an active pursuit before the next radial release.
			chase_phase = 0
			chase_target = null
		elif i == 0 and skill("ring") >= 4:
			advance_pursuit(before,delta)
		var tip := ring_tip(i,night_age)
		if returning or before.distance_squared_to(tip) < .00001:
			continue
		for foe in combat.enemies:
			if foe.removed or (foe.kind==combat.Enemy.SHADE and not foe.lit): continue
			var closest := Geometry2D.get_closest_point_to_segment(foe.position,before,tip)
			if closest.distance_squared_to(foe.position)>(17.+foe.radius)**2: continue
			if burst and primary.spoke_hits.has(foe) or not burst and night_age < foe.ring_ready[i]: continue
			if light_manager.is_blocked(player,foe.position): continue
			if i == 0 and chase_phase == 1 and (foe != chase_target or light_manager.is_blocked(before,foe.position)):
				continue
			foe.ring_ready[i] = night_age+.65
			if burst: primary.spoke_hits[foe] = true
			var r_rank := skill("ring")
			damage_from_weapon(foe, (22. + 2.4 * r_rank) * Lessons.rank_power_scale(r_rank) * (1.35 if burst else 1.), true, "ring", r_rank)
			if Engine.get_meta("vigil_original_feedback", false):
				combat.add_shot(before,foe.position,Color("#f1aa53"),.17)
				play_cue("shear")
			else:
				var tangent := before.direction_to(tip)
				ring_contact.emit(closest, tangent, foe.position, i == 0 and chase_phase == 1)
				play_cue("ring_contact")
			if i == 0 and chase_phase == 1:
				return_ring()
				break
	ring_origin = player
	if skill("spark") > 0:
		advance_spark(delta)
	var lamp_rank := skill("lamp")
	var frost := 40. if lamp_rank >= 4 else 0.
	var tar_hood: bool = "焦油灯罩" in run.relics
	var brand := maxf(20. if lamp_rank >= 5 else 0., 6. if tar_hood else 0.)
	var lamp_debut: String = stage.campaign.skill_debuts.get("lamp", "")
	if not lamp_debut.is_empty() and lamp_rank < 4 and lantern_on and oil > 0.:
		if consume_skill_debut("lamp"):
			combat.add_ring(player, lamp_reach(), Color("#ffd58e"), .24)
	if (frost == 0. and brand == 0.) or not lantern_on or oil <= 0.: return
	var radius := lamp_reach()
	for foe in combat.enemies:
		if foe.removed or not lamp_reaches(foe.position, radius): continue
		if not lamp_debut.is_empty() and lamp_rank >= 4 and consume_skill_debut("lamp"):
			var light_ink := Color("#bfe2dd") if lamp_rank in [4,6] else Color("#f9ab73")
			combat.add_ring(foe.position, foe.radius + 13., light_ink, .32)
		if frost > 0.:
			foe.lamp_frost_left = .7
			chill(foe, frost * .01, .7)
			if lamp_rank >= 6 and foe.frost_immunity <= 0. and foe.frozen_left <= 0.:
				foe.frost_exposure = minf(1.2, foe.frost_exposure + delta)
				foe.frost_lit_at = night_age
				if foe.frost_exposure >= 1.19:
					foe.frozen_left = .42 if not foe.boss_title.is_empty() or foe.kind == combat.Enemy.HERALD else 1.55
					foe.frost_immunity = foe.frozen_left + 2.
					foe.frost_exposure = 0.
		if brand > 0.:
			foe.lamp_brand_left = maxf(foe.lamp_brand_left, 4. if lamp_rank >= 5 else 1.5)
			foe.lamp_brand_dps = maxf(foe.lamp_brand_dps, brand)

func chill(foe, fraction: float, duration: float) -> void:
	if foe.chill_left <= 0. or fraction >= foe.chill_fraction:
		foe.chill_fraction = fraction
		foe.chill_left = duration

func reachable_target(foe, origin: Vector2) -> bool:
	return not foe.removed and (foe.kind != combat.Enemy.SHADE or foe.lit) and not light_manager.is_blocked(origin, foe.position)

func return_ring() -> void:
	chase_phase = 2
	chase_since = night_age
	chase_target = null

func advance_pursuit(before: Vector2, delta: float) -> void:
	if chase_phase == 0:
		if night_age < chase_next or skill("ring")>=6 and fposmod(night_age,RING_LAP+RING_BURST)>RING_LAP-1.1: return
		chase_next = night_age + .19
		var best := 68. * 68.
		for foe in combat.enemies:
			var gap: float = player.distance_squared_to(foe.position)
			if gap < best and night_age >= foe.ring_ready[0] and reachable_target(foe,player) and not light_manager.is_blocked(before,foe.position):
				best = gap
				chase_target = foe
		if not is_instance_valid(chase_target): return
		chase_phase = 1
		chase_since = night_age
		chase_tip = before
	if chase_phase == 1:
		if not is_instance_valid(chase_target) or not reachable_target(chase_target,player) or light_manager.is_blocked(chase_tip,chase_target.position) or night_age-chase_since > .55:
			return_ring()
		else:
			chase_tip = chase_tip.move_toward(chase_target.position, 490.*delta)
			return
	var orbit := outer_tip(0,night_age)
	var difference := orbit - chase_tip
	var bend := difference.orthogonal().normalized() * minf(28., difference.length()*.4)
	var proposed := chase_tip.move_toward(orbit + bend, 590.*delta)
	if not light_manager.is_blocked(chase_tip,proposed):
		chase_tip = proposed
	# If the player dodged around a wall, reform at the shoulder instead of cutting through it.
	if chase_tip.distance_squared_to(orbit) < 10.**2 or night_age-chase_since > .8:
		chase_phase = 0
		chase_next = night_age + 1.25
		if chase_tip.distance_squared_to(orbit) >= 10.**2:
			ring_debut.emit(0)

func shoot_spark() -> bool:
	return primary.prime()

func advance_spark(delta: float) -> void:
	primary.advance_spark(delta)

func dash_sweep(start: Vector2, end: Vector2) -> void:
	var rank := skill("step")
	if rank < 3 or start.is_equal_approx(end):
		return
	if rank >= 5: arsenal.mark_step(start,end)
	for foe in combat.enemies:
		var contact := Geometry2D.get_closest_point_to_segment(foe.position, start, end)
		if dash_hits.has(foe) or contact.distance_squared_to(foe.position) > (20.+foe.radius)**2 or not reachable_target(foe, contact):
			continue
		if dash_hits.is_empty() and rank >= 4:
			oil = minf(100., oil + 4.)
		dash_hits[foe] = true
		foe.provoke()
		if rank >= 6 and dash_hits.size() == 3: arsenal.ignite_dash()
		combat.add_shot(start, foe.position, Color("#bbd9c9"), .20)
		damage_from_weapon(foe, (48. if rank >= 4 else 18.)*(1.40 if "嗜血断刃" in run.relics else 1.))


func near_machine() -> bool:
	if not night or (not manifest.has("industry") and manifest.id != "high_bridge"): return false
	var slot = combat.towers[0]
	return slot.level>0 and slot.health>0 and player.distance_to(slot.position)<stage.campaign.HAND_REACH

func machine_lane() -> int:
	if manifest.get("industry","")=="clutch": return 0
	var dir0 := player.direction_to(paths[0][0])
	var dir1 := player.direction_to(paths[1][0])
	return int(aim.dot(dir1)>aim.dot(dir0))

func sound_bridge_alarm(lane: int) -> void:
	if lane < 0 or lane >= 3: return
	if manifest.id != "high_bridge" or lane == bridge_alert_lane and night_age-bridge_alert_at < 28.: return
	if night_age-bridge_alert_at < 9.: return
	bridge_alert_lane = lane
	bridge_alert_at = night_age
	stage.campaign.notice("桥头警钟",["西北桥头出现敌影","东北桥头出现敌影","西南桥脚出现敌影"][lane],"bridge_bell",2,"bridge_bell")

func machine_hint() -> String:
	if manifest.get("industry", "") == "bellows":
		return "风箱鼓风中" if machine_active > 0. else "E 或右键  鼓风 · 3 余烬（%d 秒后自动鼓风）" % ceili(machine_wait)
	if machine_wait>0.: return "%d 秒后可再次启动"%ceili(machine_wait)
	if manifest.id == "high_bridge": return "E 或右键  落下西北桥头链闸"
	return "E 或右键  启动水轮，把桥头敌人拖向对岸"

func operate_industry() -> bool:
	if not near_machine(): return false
	if manifest.get("industry", "") == "bellows":
		if machine_active > 0.: return true
		if run.spend_embers(3):
			_blow_bellows(machine_lane())
			announce("风箱已喷火，灼烧窑道上的敌人")
		else:
			announce("手动鼓风需要 3 余烬")
		return true
	if machine_wait>0.: return true
	if manifest.id == "high_bridge":
		machine_active = 6.
		machine_wait = 17.
		work_pulse = 0.
		stage.campaign.notice("西北链闸落下","链闸拦住地面来敌六秒，可转守另一端。","wall",2,"machine")
		return true
	machine_active = 2.8
	machine_wait = 11.
	channel = machine_lane()
	work_pulse = 0.
	play_cue("wall")
	announce("水轮已启动，向后拖拽栈道上的敌人")
	return true
func _blow_bellows(lane: int) -> void:
	channel = lane
	next_bellows_lane = 1 - lane
	machine_active = 2.8
	machine_wait = BELLOWS_INTERVAL
	work_pulse = 0.
	play_cue("burn")

func _step_machine(delta: float) -> void:
	machine_wait = maxf(0.,machine_wait-delta)
	if manifest.get("industry", "") == "bellows":
		var bellows = combat.towers[0]
		if bellows.level == 0 or bellows.health <= 0.:
			machine_wait = BELLOWS_INTERVAL
			machine_active = 0.
			return
		if machine_wait <= 0.:
			_blow_bellows(next_bellows_lane)
	if machine_active<=0.: return
	machine_active -= delta
	work_pulse -= delta
	if work_pulse>0.: return
	work_pulse = .2
	if manifest.id == "high_bridge":
		var gate: Vector2 = slot_points[0]
		var across := gate.direction_to(Vector2.ZERO).orthogonal()*34.
		combat.add_shot(gate-across,gate+across,Color("#c0aa82"),.22)
		for foe in combat.enemies:
			if not foe.removed and foe.kind != combat.Enemy.MOTH and foe.lane == 0 and foe.position.distance_squared_to(gate) < 112.**2:
				foe.rooted = maxf(foe.rooted,.26)
		return
	var route := machine_channel(channel)
	var hot: bool = manifest.industry=="bellows"
	var tint := Color("#f29a47" if hot else "#89bcbb")
	for i in range(0,route.size()-1,8):
		combat.add_shot(route[mini(i+8,route.size()-1)],route[i],tint,.23)
	for foe in combat.enemies:
		if foe.removed or (not hot and foe.kind==combat.Enemy.MOTH): continue
		var nearest_distance := INF
		var upstream := Vector2.ZERO
		for i in range(route.size()-1):
			var nearest := Geometry2D.get_closest_point_to_segment(foe.position,route[i],route[i+1])
			var distance := nearest.distance_squared_to(foe.position)
			if distance<nearest_distance:
				nearest_distance=distance
				upstream=route[i+1].direction_to(route[i])
		if nearest_distance>72.**2: continue
		if hot:
			foe.burned=maxf(foe.burned,2.)
			combat.damage_enemy(foe,9.,true)
		else:
			foe.position = combat.move_in_world(foe.position,upstream*17.,foe.radius)
			foe.rooted = .36
