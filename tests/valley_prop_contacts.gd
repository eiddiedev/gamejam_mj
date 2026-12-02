extends SceneTree
## Run with --headless --fixed-fps 60 --script res://tests/valley_prop_contacts.gd -- --fresh-start.
const Relief := preload("res://scripts/valley/ValleyRelief.gd")
const Walker := preload("res://scripts/valley/ValleyWalker.gd")
const TICK := 1.0 / 60
var stage
var walker: Walker
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	stage = load("res://scenes/valley/ValleyVigil.tscn").instantiate()
	root.add_child(stage)
	stage.set_process(false)
	stage.set_physics_process(false)
	walker = stage.walker
	walker.input_enabled = false
	walker.set_physics_process(false)
	await physics_frame
	await physics_frame
	var passes := 0
	for arch in stage.guidance.get_children():
		if not arch.find_child("StonePassage", true, false):
			continue
		for side: float in [-1, 1]:
			var offset: Vector3 = arch.basis.z * side * 2.2
			await start_on_ground(arch.position + offset)
			check(await walk_to(arch.position - offset, false), "%s blocked from side %d" % [arch.name, side])
			passes += 1
	check(passes == 18, "Expected both directions through nine quarry arches")

	var landings := 0
	var living = stage.living_world
	for action in living.actions:
		if action.kind != "platform":
			continue
		var base: Vector3 = action.node.position
		await start_on_ground(base + Vector3(-3.9, 0, 0))
		for step: Vector3 in [Vector3(-1.65, 0.64, 0), Vector3(0, 1.25, -0.13), Vector3(1.72, 1.86, 0)]:
			var top := base + step * 1.15
			check(await walk_to(top, true), "%s step at %s is unreachable" % [action.id, top])
			await stand_still()
			check(walker.is_on_floor() and absf(walker.position.y - top.y) < 0.02,
				"%s capsule feet missed the visible tread" % action.id)
			living.step(TICK, walker.position, false, false, false, stage.campaign)
			var on_summit := step.x > 1.0
			check(action.done == on_summit and action.visual.visible != on_summit,
				"%s chest must be visible until the summit landing" % action.id)
			landings += 1
	check(landings == 12, "Expected twelve playable reef landings")
	living.reset_all()
	for action in living.actions:
		if action.kind == "platform":
			check(action.visual.visible and not action.done, "Reset must restore the summit cache")

	# The short and tall jars share geometry but have different rendered scales.
	var space := walker.get_world_3d().direct_space_state
	for stash in stage.giant_relics.stashes:
		var top: Vector3 = stash.position
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top + Vector3.UP, top - Vector3.UP))
		check(not hit.is_empty() and absf(hit.position.y - top.y) < 0.14, "%s lid has no foothold" % stash.id)
	print("Prop contacts: %d arch traversals, %d landings, %d failures." % [passes, landings, failures])
	stage.free()
	quit(1 if failures else 0)

func start_on_ground(at: Vector3) -> void:
	at.y = Relief.height_at(Vector2(at.x, at.z)) + 0.06
	walker.position = at
	walker.safe_position = at
	walker.velocity = Vector3.ZERO
	await stand_still()

func stand_still() -> void:
	walker.travel = Vector2.ZERO
	for tick in 48:
		await physics_frame
		walker._physics_process(TICK)

func walk_to(target: Vector3, jump: bool) -> bool:
	for tick in 145:
		var dir := Vector2(target.x - walker.position.x, target.z - walker.position.z)
		if dir.length() < 0.11:
			return true
		walker.travel = dir.normalized()
		if jump and tick % 32 == 0:
			walker.request_jump()
		await physics_frame
		walker._physics_process(TICK)
	return false

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
