extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var profile := OS.get_cache_dir().path_join("atlas-teleport-%d.save" % OS.get_process_id())
	OS.set_environment("NIGHTWATCH_PROFILE", profile)
	var world = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(world)
	if not world.startup_ready:
		await world.startup_prepared
	var campaign = world.campaign
	if campaign.guide.overlay:
		campaign.guide.close_entry()
	campaign.restoring = false
	var kiln_index: int = campaign.Sites.index_of("charcoal_kilns")
	campaign.select_site(kiln_index)
	await process_frame
	campaign.chapter = kiln_index
	campaign.cleared_sites.erase("charcoal_kilns")
	campaign.current.night = false
	campaign.current.ended = true
	campaign._reward_night(campaign.current)
	var interactive_tips: bool = "--test-tips" in OS.get_cmdline_user_args()
	if not interactive_tips:
		await process_frame
		check(not world.in_overview and campaign.next_camp and campaign.active == kiln_index + 1,
			"Headless or disabled tips continue the third-clear march without opening the atlas")
	else:
		check(campaign._pending_third_clear_march == kiln_index + 1,
			"The third-clear reward defers the march for the atlas tutorial")
		check(world.in_overview and campaign.tip_overlay_id == "atlas_double_click_teleport",
			"Third clear opens the atlas before the teleport tutorial")
		campaign.dismiss_tip_card()
		check(world.in_overview and not campaign.modal_open(),
			"Closing the tutorial leaves the atlas ready for a destination")
		var trail = world.trail_guide
		var target: Vector3 = campaign.current.floor_at(Vector2.ZERO, 0.14)
		var click := InputEventMouseButton.new()
		click.position = trail.project_atlas(target) - trail.atlas_rect().position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.double_click = true
		trail._atlas_input(click)
		await process_frame
		check(not world.in_overview and campaign._pending_third_clear_march < 0,
			"A real double-click closes the atlas and cancels the deferred auto-march")
		check(Vector2(world.walker.global_position.x, world.walker.global_position.z).distance_to(Vector2(target.x, target.z)) < 0.2,
			"The double-click lands the watcher on the selected unlocked point")
	world.queue_free()
	await process_frame
	if FileAccess.file_exists(profile):
		DirAccess.remove_absolute(profile)
	print("Atlas teleport tutorial failures: ", failures)
	quit(1 if failures else 0)
