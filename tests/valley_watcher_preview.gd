extends SceneTree
## Scrubbing and editing must change the rendered bones while time is frozen.
const Preview := preload("res://scenes/valley/WatcherMotionPreview.tscn")
const Settings := preload("res://scripts/valley/watcher/LanternMotionSettings.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func socket(rig: Skeleton3D, bone: StringName) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	rig.add_child(attachment)
	attachment.bone_name = bone
	return attachment


func run() -> void:
	var scene := Preview.instantiate()
	# Exercise saving on an isolated resource, even when running inside the editor.
	var path := "user://watcher-preview-%d.tres" % OS.get_process_id()
	var initial := Settings.new()
	check(ResourceSaver.save(initial, path) == OK, "Create test settings")
	var shared := ResourceLoader.load(path) as Settings
	scene.settings_path = path
	root.add_child(scene)
	var wrist := socket(scene.guard.skeleton, &"L_Hand")
	var head := socket(scene.guard.skeleton, &"Head_2")
	var foot := socket(scene.guard.skeleton, &"L_Foot")
	var timeline := scene.get_node("%Timeline") as HSlider
	var cape_tip := socket(scene.guard.skeleton, &"CapeC04")
	scene._select_mode(2)
	await process_frame
	var hanging := cape_tip.position.z
	for i in 60:
		scene._process(1.0 / 60.0)
	check(cape_tip.position.z < hanging - .20, "In-place sprint playback lifts the cape behind the turntable guard")
	var walk_pose := Vector3.ZERO
	for mode in 3:
		scene.get_node("%Modes").get_child(mode).pressed.emit()
		timeline.value = .20
		check(scene.guard._player.current_animation == scene.GAITS[mode], "Select each distinct playable gait")
		var first := foot.position
		timeline.value = .70
		check(foot.position.distance_to(first) > .20, "Scrubbing moves the skinned boot")
		if mode == 0:
			walk_pose = foot.position
		if mode == 2:
			check(walk_pose.distance_to(foot.position) > .07, "Running has a distinct pose")
	var start := head.position
	var lean = scene._dials[3]
	lean.slider.value = 18.0
	check(head.position.distance_to(start) > .06, "The gait lean deforms the paused model")
	scene.get_node("%Revert").pressed.emit()
	check(head.position.distance_to(start) < .002, "Reverting returns to the same frame")
	scene.get_node("%Modes").get_child(3).pressed.emit()
	var cuts := scene.get_node("%Cut") as OptionButton
	for i in 4:
		cuts.select(i)
		cuts.item_selected.emit(i)
		timeline.value = .36
		var expected: StringName = &"HeavyAttack" if i == 3 else scene.guard.CUTS[i]
		check(scene.guard.sword.visible and scene.guard.layer.action == expected, "Preview the selected sword cut")
	var before := wrist.position
	var hand_height = scene._dials[0]
	hand_height.slider.value += 7.0
	check(wrist.position.y > before.y + .02, "Lamp height changes the rendered wrist immediately")
	check(is_equal_approx(shared.lantern_offset.y, -.34), "Editing leaves the shared settings intact")
	var phase: float = scene._phase
	scene._process(.09)
	check(scene._phase == phase, "Adjustments while paused hold the exact phase")
	var on_disk := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Settings
	on_disk.step_distance = 1.62
	ResourceSaver.save(on_disk, path)
	scene.get_node("%Save").pressed.emit()
	on_disk = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Settings
	check(is_equal_approx(on_disk.lantern_offset.y, -.27) and is_equal_approx(on_disk.step_distance, 1.62), "Save pose edits and preserve unrelated settings")
	check(is_equal_approx(shared.lantern_offset.y, -.27), "New guards in the running project receive the saved settings")
	scene.get_node("%Playback").pressed.emit()
	scene._process(.05)
	check(scene._phase != phase, "Playback resumes from the scrubbed position")
	scene.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Watcher motion preview: %d failures" % failures)
	quit(1 if failures else 0)
