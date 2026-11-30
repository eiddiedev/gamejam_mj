extends RefCounted

const RUN_FIELDS := [&"embers", &"bone", &"fire_start", &"oil_start"]
const TILE_FIELDS := [
	&"fire_hp", &"oil", &"lantern_on", &"clock", &"aim", &"still", &"show_routes",
	&"supplies", &"crystals", &"bridge_closed", &"bridge_cooldown", &"crystal_pulse",
	&"crystal_power", &"weather_age", &"weather_left", &"perks", &"night_rank",
	&"rank_previous", &"rank_target", &"march_departed_xp", &"march_departed_kills",
]
const TOWER_FIELDS := [
	&"kind", &"level", &"max_health", &"health", &"lit", &"spent", &"burn", &"disabled",
	&"will_time", &"will_used", &"sworn", &"cooldown", &"idle", &"flash", &"look", &"signal_glow",
]
const ENEMY_LEDGER := [&"xp", &"kills", &"first_seen"]
const FIELD_EFFECTS := [&"effects", &"spirits"]

var saved_owner := -1
var saved_run: Dictionary = {}
var saved_regions: Array[Dictionary] = []


func capture(regions: Array, owner: int, run_state: Node) -> void:
	saved_owner = owner
	saved_run = capture_fields(run_state, RUN_FIELDS)
	saved_regions.clear()
	for battle: Node2D in regions:
		var fight = battle.combat
		var fixtures: Array[Dictionary] = []
		for tower: Node2D in fight.towers:
			fixtures.append(capture_fields(tower, TOWER_FIELDS))
		saved_regions.append({
			"tile": capture_fields(battle, TILE_FIELDS),
			"enemy_ledger": capture_fields(fight.enemy_sys, ENEMY_LEDGER),
			"effects": capture_fields(fight.effects_layer, FIELD_EFFECTS),
			"watcher": fight.player_sys.capture_action_state(),
			"ally_attack": fight.player_sys.ally_attack,
			"ally_position": fight.ally.position if fight.ally != null else Vector2.ZERO,
			"crit_gauge": fight.tower_sys.crit_gauge,
			"fixtures": fixtures,
		})


func restore(regions: Array, owner: int, run_state: Node) -> bool:
	if owner < 0 or owner != saved_owner or regions.size() != saved_regions.size():
		return false
	restore_fields(run_state, saved_run)
	for index in regions.size():
		var battle: Node2D = regions[index]
		var saved := saved_regions[index]
		var fight = battle.combat
		restore_fields(battle, saved.tile)
		if not battle.bridges.is_empty():
			var routes: Array[PackedVector2Array] = []
			for lane in battle.paths.size():
				routes.append(battle.enemy_path(lane))
			battle.collision.set_bridge(battle.bridge_closed, routes)
		restore_fields(fight.enemy_sys, saved.enemy_ledger)
		restore_fields(fight.effects_layer, saved.effects)
		fight.player_sys.restore_action_state(saved.watcher)
		# The retry panel has consumed the press that began the failed night.
		battle.cancel_pointer_attack()
		fight.player_sys.cancel_charge()
		fight.player_sys.ally_attack = saved.ally_attack
		if fight.ally != null:
			fight.ally.position = saved.ally_position
		fight.tower_sys.crit_gauge = saved.crit_gauge
		for slot in fight.towers.size():
			restore_fields(fight.towers[slot], saved.fixtures[slot])
		fight.refresh_links()
		fight.refresh_art(0.0)
		battle.refresh_lights()
		battle.refresh_view()
		battle.scenery.reliquary.sync(battle.clock)
	return true


func capture_fields(source: Object, fields: Array) -> Dictionary:
	var values := {}
	for field: StringName in fields:
		values[field] = copy_value(source.get(field))
	return values


func restore_fields(destination: Object, values: Dictionary) -> void:
	for field: StringName in values:
		destination.set(field, copy_value(values[field]))


func copy_value(value: Variant) -> Variant:
	return value.duplicate(true) if value is Dictionary or value is Array else value
