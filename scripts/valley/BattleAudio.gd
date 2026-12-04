class_name BattleAudio
extends Node

const POOL_SIZE := 6
const DRONE_RATE := 22050
const DRONE_SECONDS := 8.0
const PITCH_CYCLE := [1.0, 0.96, 1.04, 0.98, 1.03, 0.95]
const CUE_GAIN_DB := {
	"map_zoom": -17., "pickup": -12.,
	"skip_hint": -13.0,
	"map_open": -13., "map_close": -14., "map_filter": -17., "map_travel": -12.,
	"page_turn": -15., "ui_back": -17., "ui_confirm": -14.,
	"jaw_strike": -3., "jar_burst": -6., "simmer": -12.,
	"dash": -8.5,
	"charge_ready": -11.5,
	"ring_contact": -14.0,
	"skill_confirm": -8.0,
	"kill": -10.0,
	"elite_kill": -7.5,
	"level_up": -4.5,
	"hammer": -6.5,
	"bowstring": -10.0,
	"swish": -12.0,
	"shear": -10.5,
	"bone": -9.5,
	"iron": -9.5,
	"thud": -9.5,
	"rite": -13.0,
	"wood": -5.5,
	"refused": -10.0,
	"wall": -6.0,
	"fuel": -7.0,
	"hearth_hit": -5.5,
	"burn": -7.5,
	"hit": -16.0,
	"player_hurt": -5.0,
	"moth": -15.0,
	"shadow": -15.0,
	"wave": -13.0,
	"weather": -4.0,
	"dusk": -14.0,
	"dawn": -12.0,
	"lost": -12.0,
}
const PITCHED_CUES := ["map_zoom", "pickup", "wood", "wall", "fuel", "burn", "hit", "moth", "shadow", "hammer", "bowstring", "swish", "shear", "bone", "iron", "thud"]
const CUE_COOLDOWN_MS := 45
const VOICE_PRIORITY := {
	"hearth_hit": 5,
	"player_hurt": 6,
	"jaw_strike": 5, "jar_burst": 4, "map_travel": 3, "level_up": 5, "skill_confirm": 5, "elite_kill": 5,
	"kill": 4, "charge_ready": 4, "dash": 4, "swish": 3, "shear": 3,
	"iron": 3, "bone": 3, "thud": 3, "hammer": 2, "rite": 2,
}
const CROWD_REPEAT_MS := {"ring_contact": 85, "kill": 85, "elite_kill": 100, "bowstring": 75, "moth": 75}

static var vigil_drone: AudioStreamWAV
var ambience: AudioStreamPlayer
var drone: AudioStreamPlayer
var cue: AudioStreamPlayer
var cue_pool: Array[AudioStreamPlayer] = []
var stream_cache: Dictionary[String, AudioStream] = {}
var last_played_ms: Dictionary[String, int] = {}
var pool_cursor := 0
var pitch_cursor := 0
# Set only by the shield encounter in the isolated listening trial.
var dash_sample_override := ""
var target_wind_db := -24.0
var target_wind_pitch := 0.98
var target_drone_db := -34.0
var target_drone_pitch := 1.0

static func polished_feedback() -> bool:
	return not bool(Engine.get_meta("vigil_original_feedback", false))


func setup() -> void:
	name = "BattleAudio"
	ambience = AudioStreamPlayer.new()
	var wind: AudioStreamWAV = load("res://audio/wind.wav").duplicate()
	wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wind.loop_end = wind.data.size() / 2
	ambience.stream = wind
	ambience.volume_db = target_wind_db + RunState.ambience_gain_db()
	ambience.pitch_scale = target_wind_pitch
	add_child(ambience)
	ambience.play()

	drone = AudioStreamPlayer.new()
	if not vigil_drone:
		vigil_drone = build_vigil_drone()
	drone.stream = vigil_drone
	drone.volume_db = target_drone_db + RunState.ambience_gain_db()
	drone.pitch_scale = target_drone_pitch
	add_child(drone)
	drone.play()

	cue_pool.clear()
	for index in range(POOL_SIZE):
		var voice := AudioStreamPlayer.new()
		voice.volume_db = -16.0
		add_child(voice)
		cue_pool.append(voice)
	cue = cue_pool[0]
	for clip in ["charge_ready", "ring_contact", "dash", "dash_alt", "skill_confirm", "kill", "elite_kill"]:
		resolve_stream(clip)


func play_cue(cue_name: String) -> void:
	var now_ms := Time.get_ticks_msec()
	if cue_pool.is_empty() or RunState.sfx_volume <= 0.001:
		return
	var cooldown := CUE_COOLDOWN_MS if cue_name in PITCHED_CUES else 0
	if polished_feedback():
		cooldown = CROWD_REPEAT_MS.get(cue_name, cooldown)
	if now_ms - int(last_played_ms.get(cue_name, -999)) < cooldown:
		return
	var variant := cue_name
	if cue_name == "dash":
		variant = dash_sample_override if not dash_sample_override.is_empty() else ("dash" if polished_feedback() else "dash_alt")
	var stream := resolve_stream(variant)
	if stream == null:
		return
	var priority := int(VOICE_PRIORITY.get(cue_name, 1))
	var voice := acquire_voice(priority)
	if not voice:
		return
	last_played_ms[cue_name] = now_ms
	voice.set_meta("priority", priority)
	voice.stream = stream
	voice.volume_db = float(CUE_GAIN_DB.get(cue_name, -16.0)) + RunState.sfx_gain_db()
	if cue_name == "refused":
		voice.pitch_scale = .67
	elif cue_name in PITCHED_CUES:
		voice.pitch_scale = float(PITCH_CYCLE[pitch_cursor % PITCH_CYCLE.size()])
		pitch_cursor += 1
	else:
		voice.pitch_scale = 1.0
	voice.play()


func update_atmosphere(is_night: bool, harsh_weather: bool, is_boss: bool, fire_ratio: float, ducked: bool) -> void:
	var wind_db := -19.5 if is_night else -24.0
	var wind_pitch := 0.92 if is_night else 0.98
	if harsh_weather:
		wind_db += 4.5
		wind_pitch = 1.08
	var drone_db := -23.0 if is_night else -34.0
	var drone_pitch := 1.0
	if is_night and (is_boss or fire_ratio < 0.30):
		drone_db = -18.5
		drone_pitch = 0.95
	if ducked:
		wind_db -= 8.0
		drone_db -= 8.0
	target_wind_db = wind_db + RunState.ambience_gain_db()
	target_wind_pitch = wind_pitch
	target_drone_db = drone_db + RunState.ambience_gain_db()
	target_drone_pitch = drone_pitch
	if is_instance_valid(ambience):
		ambience.volume_db = lerpf(ambience.volume_db, target_wind_db, 0.14)
		ambience.pitch_scale = lerpf(ambience.pitch_scale, target_wind_pitch, 0.14)
	if is_instance_valid(drone):
		drone.volume_db = lerpf(drone.volume_db, target_drone_db, 0.12)
		drone.pitch_scale = lerpf(drone.pitch_scale, target_drone_pitch, 0.12)


func stop_all() -> void:
	for voice in cue_pool:
		if is_instance_valid(voice):
			voice.stop()
			voice.stream = null
	for bed in [ambience, drone]:
		if is_instance_valid(bed):
			bed.stop()
			bed.stream = null


func _exit_tree() -> void:
	stop_all()


func resolve_stream(cue_name: String) -> AudioStream:
	if stream_cache.has(cue_name):
		return stream_cache[cue_name]
	var path := "res://audio/%s.wav" % ("wood" if cue_name == "refused" else cue_name)
	if not ResourceLoader.exists(path):
		return null
	var loaded := load(path) as AudioStream
	if loaded != null:
		stream_cache[cue_name] = loaded
	return loaded


func acquire_voice(priority: int = 1) -> AudioStreamPlayer:
	var least := pool_cursor
	for offset in range(cue_pool.size()):
		var index := (pool_cursor + offset) % cue_pool.size()
		if not cue_pool[index].playing:
			pool_cursor = (index + 1) % cue_pool.size()
			return cue_pool[index]
		if int(cue_pool[index].get_meta("priority", 0)) < int(cue_pool[least].get_meta("priority", 0)):
			least = index
	if polished_feedback() and int(cue_pool[least].get_meta("priority", 0)) > priority:
		return null
	if not polished_feedback():
		least = pool_cursor
	var fallback := cue_pool[least]
	pool_cursor = (least + 1) % cue_pool.size()
	return fallback


func build_vigil_drone() -> AudioStreamWAV:
	var count := roundi(DRONE_RATE * DRONE_SECONDS)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = DRONE_RATE
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = count
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for sample in range(count):
		var t := float(sample) / float(DRONE_RATE)
		var breath := 0.72 + 0.28 * sin(TAU * 0.125 * t)
		var pulse := 0.85 + 0.15 * sin(TAU * 0.375 * t + 1.1)
		var root := sin(TAU * 73.5 * t) * 0.42
		var fifth := sin(TAU * 110.0 * t + 0.4) * 0.26
		var octave := sin(TAU * 147.0 * t + 0.9) * 0.14 * pulse
		var minor_third := sin(TAU * 174.5 * t + 1.7) * 0.08 * (0.5 + 0.5 * sin(TAU * 0.25 * t))
		var value := (root + fifth + octave + minor_third) * breath * 0.48
		bytes.encode_s16(sample * 2, roundi(clampf(value, -0.85, 0.85) * 32767.0))
	stream.data = bytes
	return stream
