class_name BattleAudio
extends Node

const POOL_SIZE := 6
const PITCH_CYCLE := [1.0, 0.96, 1.04, 0.98, 1.03, 0.95]
const CUE_GAIN_DB := {
	"map_zoom": -12.5, "pickup": -12.,
	"skip_hint": -13.0,
	"map_open": -13., "map_close": -14., "map_filter": -17., "map_travel": -12., "map_reveal": -9.0,
	"page_turn": -15., "ui_back": -17., "ui_confirm": -14.,
	"dialogue_type": -16.,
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
	"art_whirlwind": -6.5,
	"art_leap_slam": -4.5,
	"art_lantern_nova": -5.5,
	"player_hurt": -5.0,
	"moth": -15.0,
	"shadow": -15.0,
	"wave": -13.0,
	"weather": -4.0,
	"dusk": -14.0,
	"dawn": -12.0,
	"lost": -12.0,
}
const PITCHED_CUES := ["map_zoom", "pickup", "wood", "wall", "fuel", "burn", "hit", "art_whirlwind", "art_leap_slam", "art_lantern_nova", "moth", "shadow", "hammer", "bowstring", "swish", "shear", "bone", "iron", "thud"]
const CUE_COOLDOWN_MS := 45
const VOICE_PRIORITY := {
	"hearth_hit": 5,
	"player_hurt": 6,
	"art_whirlwind": 5, "art_leap_slam": 5, "art_lantern_nova": 5,
	"jaw_strike": 5, "jar_burst": 4, "map_reveal": 4, "map_travel": 3, "level_up": 5, "skill_confirm": 5, "elite_kill": 5,
	"kill": 4, "charge_ready": 4, "dash": 4, "swish": 3, "shear": 3,
	"iron": 3, "bone": 3, "thud": 3, "hammer": 2, "rite": 2,
}
const CROWD_REPEAT_MS := {"ring_contact": 85, "kill": 85, "elite_kill": 100, "bowstring": 75, "moth": 75, "map_zoom": 36, "map_reveal": 250}

var ambience: AudioStreamPlayer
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

	cue_pool.clear()
	for index in range(POOL_SIZE):
		var voice := AudioStreamPlayer.new()
		voice.volume_db = -16.0
		add_child(voice)
		cue_pool.append(voice)
	cue = cue_pool[0]
	for art_cue in ["art_whirlwind", "art_leap_slam", "art_lantern_nova"]:
		stream_cache[art_cue] = _synth_art_sound(art_cue)
	for clip in ["charge_ready", "ring_contact", "dash", "dash_alt", "skill_confirm", "kill", "elite_kill", "map_reveal",
			"hit", "burn", "hearth_hit", "player_hurt", "wave", "fuel", "wood", "wall", "moth", "shadow", "bowstring", "hammer",
			"pickup", "level_up", "jaw_strike", "jar_burst", "dusk", "dawn", "lost"]:
		resolve_stream(clip)


func play_cue(cue_name: String, pitch_override := -1.0) -> void:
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
	if pitch_override > 0.0:
		voice.pitch_scale = pitch_override
	elif cue_name == "refused":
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
	if is_night and (is_boss or fire_ratio < 0.30):
		wind_db += 1.5
	if ducked:
		wind_db -= 8.0
	target_wind_db = wind_db + RunState.ambience_gain_db()
	target_wind_pitch = wind_pitch
	if is_instance_valid(ambience):
		ambience.volume_db = lerpf(ambience.volume_db, target_wind_db, 0.14)
		ambience.pitch_scale = lerpf(ambience.pitch_scale, target_wind_pitch, 0.14)


func stop_all() -> void:
	for voice in cue_pool:
		if is_instance_valid(voice):
			voice.stop()
			voice.stream = null
	if is_instance_valid(ambience):
		ambience.stop()
		ambience.stream = null


func _exit_tree() -> void:
	stop_all()


func resolve_stream(cue_name: String) -> AudioStream:
	if stream_cache.has(cue_name):
		return stream_cache[cue_name]
	if cue_name in ["art_whirlwind", "art_leap_slam", "art_lantern_nova"]:
		var synth := _synth_art_sound(cue_name)
		stream_cache[cue_name] = synth
		return synth
	var path := "res://audio/%s.wav" % ("wood" if cue_name == "refused" else cue_name)
	if not ResourceLoader.exists(path):
		return null
	var loaded := load(path) as AudioStream
	if loaded != null:
		stream_cache[cue_name] = loaded
	return loaded


static func _synth_art_sound(title: String) -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	var duration := 0.42 if title == "art_whirlwind" else (0.52 if title == "art_leap_slam" else 0.56)
	var count := roundi(duration * SAMPLE_RATE)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91831 + title.hash()
	var low := 0.0
	var mid := 0.0
	var phase := 0.0
	var phase_sub := 0.0
	for s in range(count):
		var t := float(s) / SAMPLE_RATE
		var frac := float(s) / float(count)
		var raw := rng.randf_range(-1.0, 1.0)
		low += (raw - low) * 0.14
		mid += (raw - mid) * 0.34
		var band := mid - low
		var out := 0.0
		if title == "art_whirlwind":
			var sweep := sin(PI * frac) ** 1.15
			var spin_mod := 0.72 + 0.28 * sin(TAU * 7.5 * t)
			var wind := (low * 1.45 + band * 1.15) * sweep * spin_mod * 0.65
			var steel := (sin(TAU * 1180.0 * t) * 0.18 + sin(TAU * 1740.0 * t) * 0.11) * exp(-t * 11.0) * sin(PI * clampf(t / 0.26, 0.0, 1.0))
			var crackle := (raw - mid) * exp(-maxf(0.0, t - 0.10) * 14.0) * 0.22
			out = wind + steel + crackle
		elif title == "art_leap_slam":
			var bass_freq := lerpf(145.0, 36.0, clampf(t / 0.18, 0.0, 1.0))
			phase += TAU * bass_freq / SAMPLE_RATE
			var impact_env := smoothstep(0.0, 0.008, t) * exp(-t * 8.5)
			var sub := sin(phase) * impact_env * 0.78
			var stone := (low * 1.4 + band * 0.9 + (raw - mid) * 0.55) * exp(-t * 16.0) * 0.65
			var ring := (sin(TAU * 540.0 * t) * 0.22 + sin(TAU * 820.0 * t) * 0.14) * exp(-t * 13.0)
			var rumble := low * exp(-t * 4.8) * 0.42
			out = sub + stone + ring + rumble
		else:
			var bloom := smoothstep(0.0, 0.04, t) * exp(-t * 5.2)
			phase += TAU * 587.33 / SAMPLE_RATE
			phase_sub += TAU * 880.0 / SAMPLE_RATE
			var bell := (sin(phase) * 0.36 + sin(phase_sub) * 0.26 + sin(TAU * 1174.66 * t) * 0.16) * bloom
			var flame := (low * 1.2 + band * 0.85) * smoothstep(0.0, 0.05, t) * exp(-t * 6.8) * 0.55
			var sparkle := (raw - mid) * exp(-t * 12.0) * (0.28 + 0.16 * sin(TAU * 28.0 * t))
			out = bell + flame + sparkle
		var fade := minf(1.0, t * 400.0) * (1.0 - smoothstep(0.84, 1.0, frac))
		bytes.encode_s16(s * 2, roundi(clampf(out * fade, -0.92, 0.92) * 32767.0))
	stream.data = bytes
	return stream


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
