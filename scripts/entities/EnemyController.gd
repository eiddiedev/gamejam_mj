extends Node2D

const NAMES := ["夜行爬尸", "影潜者", "噬火蛾", "掘骨巨尸", "灰烬咒术师", "永夜先驱","负钟者"]
const CRAWLER := 0
const SHADE := 1
const MOTH := 2
const COLOSSUS := 3
const HEXER := 4
const HERALD := 5
const BELL := 6
const HERALD_BODY_SCALE := 2.0
const INFANTRY_RADIUS := 10.0
const DAWN_BURN_SECONDS := 1.0
var receipt := ""
var boss_title := ""
var is_boss: bool:
	get: return not boss_title.is_empty()
var summons := 0
var rallied := 0.
var ring_ready := PackedFloat32Array([0.,0.,0.,0.,0.,0.,0.,0.])
const TARGET_NONE := 0
const TARGET_PLAYER := 1
const TARGET_FIRE := 2
const TARGET_WALL := 3
const AFFLICTIONS := ["", "溃走", "坚骨", "噬火"]

var kind := CRAWLER
var lane := 0
var path := PackedVector2Array()
var waypoint := 1
var health := 1.0
var max_health := 1.0
var armor := 0.0
var speed := 0.0
var power := 0.0
var reward := Vector2i.ZERO
var elite := false
var affliction := 0
var lit := false
var revealed_left := 0.
var facing := Vector2.DOWN
var age := 0.0
var cooldown := 0.0
var special := 0.0
var rooted := 0.0
var wrapped := 0.0
var marked := 0.0
var dawn_burn_left := 0.0
var burned := 0.0
var chill_left := 0.0
var chill_fraction := 0.0
var lamp_brand_left := 0.0
var lamp_brand_dps := 0.0
var lamp_frost_left := 0.
var frost_exposure := 0.
var frost_lit_at := -10.
var frozen_left := 0.
var frost_immunity := 0.
var thaw_left := 0.
var sundered := 0.0
var charge := 0.0
var hit := 0.0
var knock := Vector2.ZERO
var removed := false
var acting := false
var tell := 0.0
var tell_span := 0.34
var attack_pose := 0.0
var attack_recovery := 0.0
var attack_target := TARGET_NONE
var attack_slot := -1
var hit_hold := 0.0
var lane_stall := 0.0
var stagger := 0.0
var aggro_player := 0.0
var objective := TARGET_FIRE
var target_lock := 0.0
var light_check_left := 0.0
var cached_light := 0.0
var decision_left := 0.0
var pursued_anger := false
var route_revision := -1
var velocity_hit := Vector2.ZERO
var siege: bool:
	get:
		return kind in [COLOSSUS, BELL, HERALD]
var radius: float:
	get:
		if kind == MOTH:
			return 8.0
		if kind == HERALD:
			return 15.0 * HERALD_BODY_SCALE
		return 15.0 if kind == COLOSSUS else INFANTRY_RADIUS

func ignite_at_dawn() -> void:
	if removed or is_boss or dawn_burn_left > 0.0:
		return
	dawn_burn_left = DAWN_BURN_SECONDS
	burned = DAWN_BURN_SECONDS
	lit = true
	acting = false
	tell = 0.0
	charge = 0.0
	attack_pose = 0.0
	attack_target = TARGET_NONE
	frozen_left = 0.0

func is_ossuary_champion() -> bool:
	return kind == COLOSSUS and is_boss

func provoke(duration := 3.5) -> void:
	if aggro_player <= 0.0:
		decision_left = 0.0
	aggro_player = maxf(aggro_player, duration)
