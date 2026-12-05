extends SceneTree

const Layout := preload("res://scripts/valley/ValleyLayout.gd")
const Water := preload("res://scripts/valley/ValleyWater.gd")
var errors := 0
var contacts := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		errors += 1

func run() -> void:
	var profile := OS.get_cache_dir().path_join("valley-field-audio-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	world.set_foreground(true)
	world.set_process(false)
	world.set_physics_process(false)
	var walker = world.walker
	walker.set_physics_process(false)
	await physics_frame
	await physics_frame
	var sites := {
		"stone": Vector2(1022,346), "wood": Vector2(712,583.4),
		"snow": Vector2(1060,130), "sand": Vector2(200,480),
		"grass": Vector2(397,808), "water": Vector2(711,603),
		"earth": Vector2(371,816.5)
	}
	for surface: String in sites:
		var xz := Layout.pixels_to_world(sites[surface])
		var from := Vector3(xz.x, 100., xz.y)
		var query := PhysicsRayQueryParameters3D.create(from, from+Vector3.DOWN*160.,
				walker.collision_mask, [walker.get_rid()])
		var hit := world.get_world_3d().direct_space_state.intersect_ray(query) as Dictionary
		check(not hit.is_empty(), "Missing support at " + surface)
		if hit.is_empty(): continue
		walker.place_at_world(hit.position)
		var depth := Water.depth_at(hit.position)
		var detected: StringName = walker.footsteps.surface_at(walker, depth)
		check(detected == StringName(surface), "Expected %s at %s, got %s on %s" % [surface, sites[surface], detected, hit.collider.name])
		walker.footsteps.play_contact(walker, depth, 4.25)
		var voices: Array = walker.footsteps.voices
		var voice: AudioStreamPlayer = voices[(walker.footsteps.next_voice + voices.size() - 1) % voices.size()]
		check(voice.playing and voice.stream.resource_path.contains(surface + "_"), "Wrong footstep clip for " + surface)
		check(voice.volume_db < -18., "Walking contact stays behind foreground sounds")

	walker.footsteps.play_swim(2.8, false)
	var swim_voices: Array = walker.footsteps.voices
	var swim_voice: AudioStreamPlayer = swim_voices[(walker.footsteps.next_voice + swim_voices.size() - 1) % swim_voices.size()]
	check(swim_voice.playing and swim_voice.stream.resource_path.contains("swim_") and swim_voice.bus != &"Music" and swim_voice.volume_db < -17.0,
		"Swimming plays a dedicated swim clip on SFX bus at balanced level")

	walker.figure.boot_planted.connect(func(_speed): contacts += 1)
	var counts := []
	for speed: float in [0., 1.25, 4.25, 6.7]:
		walker.figure.reset_motion()
		contacts = 0
		for i in 180:
			walker.animate(Vector2.DOWN * speed / 60., 1./60.)
			walker.figure.present_pose(1./60.)
		counts.append(contacts)
	check(counts[0] == 0 and counts[1] > 0 and counts[2] > counts[1] and counts[3] > counts[2], "Idle / step / jog / sprint contacts over three seconds: " + str(counts))

	var campaign = world.campaign
	if not campaign.audio.ambience:
		campaign.audio.setup()
	var score = campaign.field_score
	campaign.present(2.)
	var beat: float = 60. / score.DAY.bpm
	check(score.DAY.loop and score.NIGHT.loop and score.NIGHT.bpm == score.DAY.bpm and is_equal_approx(score.DAY.get_length(), score.NIGHT.get_length()), "Both looping recordings share tempo and length")
	check(is_equal_approx(score.DAY.get_length(), 64. * beat), "The printed beat grid matches the recording")
	check(score.player.playing and score.player.stream == score.arrangements and score.blend == 0., "Both arrangements share one playback clock")
	campaign.current.night = true
	campaign.present(beat)
	check(is_equal_approx(score.blend, .5) and score.arrangements.get_sync_stream_volume(1) > -20., "Battle music is audible on the first beat")
	campaign.current.night = false
	campaign.present(beat * .5)
	check(is_equal_approx(score.blend, .25), "Reversing a transition continues from its current position")
	campaign.current.night = true
	campaign.present(2. * beat)
	check(score.blend == 1. and score.arrangements.get_sync_stream_volume(0) < -80., "Battle takes over in two beats")
	campaign.current.night = false
	campaign.retreat_left = 1.
	campaign.present(.5)
	check(score.blend == 1., "The night score holds during the enemy retreat")
	campaign.retreat_left = 0.
	campaign._begin_dawn()
	campaign.present(beat)
	check(is_equal_approx(score.blend, .5), "Dawn starts blending immediately")
	campaign.present(beat)
	check(score.blend == 0., "Day fully returns on the second beat")

	campaign._open_settings()
	var music := campaign.settings.find_child("BackgroundMusic", true, false) as HSlider
	var music_bus := AudioServer.get_bus_index(&"Music")
	check(music != null and music.value == 100. and music_bus > 0, "Music starts at its authored mix level")
	if music:
		var full_gain := AudioServer.get_bus_volume_db(music_bus)
		var master_gain := AudioServer.get_bus_volume_db(0)
		music.value = 0.
		check(AudioServer.is_bus_mute(music_bus) and not AudioServer.is_bus_mute(0), "Zero silences just the score")
		music.value = 35.
		check(not AudioServer.is_bus_mute(music_bus) and is_equal_approx(AudioServer.get_bus_volume_db(music_bus), full_gain + linear_to_db(.35)), "Intermediate slider levels scale music immediately")
		check(AudioServer.get_bus_volume_db(0) == master_gain and score.player.bus == &"Music" and walker.footsteps.voices[0].bus != &"Music", "Other sounds retain their mix")
	campaign._close_settings()
	await process_frame
	await process_frame
	var saved = campaign.legacy.get_script().new()
	saved.setup()
	check(is_equal_approx(saved.music_volume, .35), "Music level survives profile reload")
	campaign.ending_score.start_journey()
	check(campaign.ending_score.player.bus == &"Music", "Ending music follows the same slider")
	campaign.present(1.)
	check(not score.player.playing, "Cinematics take over the soundtrack")
	campaign.ending_score.finish()
	campaign._open_settings()
	music = campaign.settings.find_child("BackgroundMusic", true, false) as HSlider
	check(music != null and music.value == 35., "Reopening settings shows the chosen percentage")
	campaign._close_settings()
	campaign.present(2.)
	check(score.player.playing and score.blend == 0., "Exploration music returns after the ending")
	print("Boot contacts over three seconds (idle/step/jog/sprint): ", counts)
	world.queue_free()
	await process_frame
	# Let the audio mixer release the queued clip tails before shutting down.
	var settle := Time.get_ticks_msec() + 150
	while Time.get_ticks_msec() < settle:
		await process_frame
	saved.music_volume = 0.
	saved.save()
	var muted = saved.get_script().new()
	muted.setup()
	check(muted.music_volume == 0., "A muted profile stays silent after reload")
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	quit(1 if errors else 0)
