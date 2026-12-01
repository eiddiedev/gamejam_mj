extends Node3D

## +Z faces the direction of travel. The origin is the ground under the boot soles.
const Watcher := preload("res://scripts/valley/watcher/field_watcher.glb")

var _model: Node3D
var _player: AnimationPlayer
var skeleton: Skeleton3D
var sword: Node3D
var wick: OmniLight3D
var in_combat := false
var arm: int
var forearm: int
var hand: int
var _clip: StringName = &"Idle"
var _speed := 0.0


func _ready() -> void:
	var model := Watcher.instantiate() as Node3D
	model.name = "FieldWatcher"
	_model = model
	add_child(model)
	_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not _player:
		push_error("The field watcher requires its imported walk cycles.")
		return
	for clip in [&"Idle", &"Walk", &"Run"]:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_player.play(_clip)
	skeleton = model.find_child("*Skeleton*", true, false) as Skeleton3D
	if skeleton and skeleton.find_bone("Lamp") >= 0:
		var socket := BoneAttachment3D.new()
		socket.name = "MovingLampLight"
		skeleton.add_child(socket)
		socket.bone_name = "Lamp"
		wick = OmniLight3D.new()
		wick.name = "Wick"
		wick.light_color = Color("#ffb46a")
		wick.light_energy = .49
		wick.omni_range = 2.15
		wick.position.y = .124
		socket.add_child(wick)


func animate_walk(distance_m: float, delta: float) -> void:
	if not _player or delta <= 0.0:
		return
	_speed = lerpf(_speed, absf(distance_m) / delta, 1.0 - exp(-13.0 * delta))
	var next := _clip
	if _speed < .10:
		next = &"Idle"
	elif _speed > 4.3:
		next = &"Run"
	elif _speed < 3.9 or _clip != &"Run":
		next = &"Walk"
	if next != _clip:
		var stride_phase := 0.0
		if _clip != &"Idle" and next != &"Idle":
			stride_phase = _player.current_animation_position / _player.current_animation_length
		_player.play(next, .16)
		if stride_phase > 0.0:
			_player.seek(stride_phase * _player.get_animation(next).length, true)
		_clip = next
	if _clip == &"Idle":
		_player.speed_scale = 1.0
	elif _clip == &"Run":
		_player.speed_scale = clampf(_speed * .31, .98, 1.63)
	else:
		_player.speed_scale = clampf(_speed * .51, .67, 1.62)

func equip_sword(puppets: Node3D) -> void:
	if sword:
		return
	arm = skeleton.find_bone("Arm.R")
	forearm = skeleton.find_bone("Fore.R")
	hand = skeleton.find_bone("Hand.R")
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = .74
	sword = puppets.add_weapon(skeleton,paint,"sword")
	sword.hide()

func set_battle_pose(night: bool,fight: Node2D,delta: float) -> void:
	if in_combat != night:
		in_combat = night
		sword.visible = night
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if night else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		if not night:
			for bone in [arm,forearm]:
				skeleton.reset_bone_pose(bone)
			_player.advance(0.)
			rotation.x = 0.
			rotation.z = 0.
	wick.visible = not night or fight.battle.lantern_on
	var watcher = fight.watcher
	var lunge := clampf(watcher.dash / 0.20, 0.0, 1.0)
	if _model:
		_model.position.y = -0.14 * lunge
	if not night:
		rotation.x = 0.34 * lunge
		if lunge > 0.0 and not fight.player_sys.dash_direction.is_zero_approx():
			rotation.y = atan2(fight.player_sys.dash_direction.x, fight.player_sys.dash_direction.y)
		return
	_player.advance(delta)
	var striking: bool = fight.strike_clock >= 0.
	var facing: Vector2 = fight.strike_facing if striking else fight.battle.aim
	if not facing.is_zero_approx():
		rotation.y = atan2(facing.x,facing.y)
	var wind := clampf(watcher.charge/.42,0.,1.)
	var sweep := 0.
	var recovery := 0.
	if striking:
		var timing: Vector3 = fight.strike_timing
		var age: float = fight.strike_clock
		wind = smoothstep(0.,timing.x,age)
		sweep = smoothstep(timing.x,timing.x+timing.y,age)
		recovery = smoothstep(timing.x+timing.y,fight.strike_total,age)
	var side := -1. if fight.combo % 2 == 0 else 1.
	var angle := lerpf(-.55,side*lerpf(-1.72,1.52,sweep),wind*(1.-recovery))
	var radial := Vector3(sin(angle),0.,cos(angle))
	var lift := wind*(1.-sweep)*(1.-recovery)
	rotation.x = .34 * lunge - .12*clampf((watcher.injury-1.65)/.2,0.,1.)
	_aim_joint(arm,(radial*.55 + Vector3(-.27,-.72+lift*.80,.05)).normalized())
	_aim_joint(forearm,(radial*.82 + Vector3.UP*(.05+lift*.53)).normalized())
	var blade := (radial + Vector3.UP*(.52+lift*.82-sin(PI*sweep)*.30)).normalized()
	var right := Vector3.UP.cross(blade).normalized()
	sword.transform = Transform3D(Basis(right,blade,right.cross(blade)),skeleton.get_bone_global_pose(hand).origin)

func _aim_joint(index: int,axis: Vector3) -> void:
	var rest := skeleton.get_bone_global_rest(index).basis.orthonormalized()
	var aimed := Basis(Quaternion(rest.y,axis))*rest
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(index)).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(index,(parent.inverse()*aimed).get_rotation_quaternion())
