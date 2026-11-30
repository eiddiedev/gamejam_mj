extends SceneTree
## Following the actual field bearing must reach each hearth, including the two
## parallel turnoffs below the viaduct. The path-centre smoke test cannot catch
## a bearing that keeps switching between these two branches.
const Stage = preload("res://scenes/valley/ValleyWalk.tscn")
var game

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	game = Stage.instantiate()
	root.add_child(game)
	game.walker.input_enabled = false
	game.walker.set_physics_process(false)
	game.set_process(false)
	await physics_frame
	await physics_frame
	for start in 4:
		for target in 4:
			if start == target:
				continue
			if not await follow_bearing(start,target):
				push_error("Trail bearing stalled on camp %d to %d at %s." % [start,target,game.walker.position])
				quit(1)
				return
	game.walker.place_at(Vector2(1279,655))
	game.trail_guide.set_destination(2)
	game.trail_guide.update_position(game.walker.position,false)
	if not game.trail_guide.approach_blocked:
		push_error("The east oxbow bank should direct a lost walker toward a crossing.")
		quit(1)
		return
	print("PASS: player followed all 12 camp-to-camp bearings and received the deep oxbow bank hint.")
	quit()

func follow_bearing(start: int, target: int) -> bool:
	game.move_to_camp(start)
	game.trail_guide.set_destination(target)
	var last: Vector3 = game.walker.position
	for tick in 10000:
		await physics_frame
		if tick % 4 == 0:
			game._process(4.0/60.0)
		if game.trail_guide.arrived:
			return true
		var turn: Vector3 = game.trail_guide.next_turn - game.walker.position
		game.walker.travel = Vector2(turn.x,turn.z).normalized()
		game.walker._physics_process(1.0/60.0)
		if tick % 140 == 139:
			if last.distance_to(game.walker.position) < .22:
				return false
			last = game.walker.position
	return false
