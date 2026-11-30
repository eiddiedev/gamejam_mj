extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/valley_step_smoke.gd

const Walker = preload("res://scripts/valley/ValleyWalker.gd")
const Stage = preload("res://scenes/valley/ValleyWalk.tscn")
const Layout = preload("res://scripts/valley/ValleyLayout.gd")
const Relief = preload("res://scripts/valley/ValleyRelief.gd")
const GRADE := 34.0
const TICK := 1.0/60.0
var fixture := Node3D.new()
var body: CharacterBody3D
var peak := 0.0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.add_child(fixture)
	body = Walker.new()
	fixture.add_child(body)
	body.input_enabled = false
	body.set_physics_process(false)
	block(Vector3(32,1,36),Vector3(0,GRADE-.5,0))
	var heights := PackedFloat32Array([.12,.22,.32,.38,.44,.85,.24,.24])
	for i in heights.size():
		var h := heights[i]
		var z := 2.5*i-9.0
		block(Vector3(1.60,h,2.1),Vector3(0,GRADE+h*.5,z))
		if i >= 6:
			var clearance := 1.88 if i==6 else 2.04
			block(Vector3(1.6,.20,2.1),Vector3(0,GRADE+clearance+.1,z))
		for sign_x: float in [-1.0,1.0]:
			await settle(Vector3(-sign_x*2.0,GRADE+.04,z))
			var should_cross := i<4 or i==7
			var reached := await cross(Vector2(sign_x*2.0,z))
			if reached != should_cross:
				push_error("Curb %.2fm case %d direction %.0f ended at %s." % [h,i,sign_x,body.position])
				quit(1)
				return
			if reached and (peak<GRADE+h-.012 or peak>GRADE+h+.025 or absf(body.position.y-GRADE)>.02):
				push_error("Curb height or descent failed for %.2fm at %s." % [h,body.position])
				quit(1)
				return

	for i in 9:
		var stair_height := .16*(1+mini(i,8-i))
		block(Vector3(.36,stair_height,1.6),Vector3((i-4)*.36,GRADE+stair_height*.5,-13))
	for sign_x: float in [-1.0,1.0]:
		await settle(Vector3(-sign_x*2.45,GRADE+.04,-13))
		if not await cross(Vector2(sign_x*2.45,-13)) or absf(peak-GRADE-.80)>.025 or absf(body.position.y-GRADE)>.02:
			push_error("The walker failed to ascend and descend the stair flight.")
			quit(1)
			return

	# A glancing hit against a tall side wall must retain tangential travel.
	block(Vector3(.8,1.1,6),Vector3(0,GRADE+.55,14))
	await settle(Vector3(-1.2,GRADE+.04,12.1))
	body.travel = Vector2(1.0,.55).normalized()
	for tick in 60:
		await physics_frame
		body._physics_process(TICK)
	if body.position.x > -.67 or body.position.z < 13.1 or body.position.y>GRADE+.025:
		push_error("The walker did not slide along the tall side wall.")
		quit(1)
		return
	fixture.free()

	# This is a shoulder of the real keep approach. The buried seat has a
	# steep face that catches a rounded capsule outside the road centerline.
	var game := Stage.instantiate()
	root.add_child(game)
	game.set_process(false)
	body = game.walker
	body.input_enabled = false
	body.set_physics_process(false)
	var shoulder := [Vector2(1190,601),Vector2(1195,613)]
	for i in 2:
		var at := Layout.pixels_to_world(shoulder[i])
		await settle(Vector3(at.x,Relief.height_at(at)+.04,at.y))
		if not await cross(Layout.pixels_to_world(shoulder[1-i])):
			push_error("Blocked by the keep's roadside stone in direction %d." % i)
			quit(1)
			return
	print("PASS: 0.12–0.38m curbs and descent both directions; 0.44/0.85m walls, low/clear lintels, wall slide, and both traversals of the keep shoulder.")
	quit()

func settle(position_3d: Vector3) -> void:
	body.global_position = position_3d
	body.velocity = Vector3.ZERO
	body.travel = Vector2.ZERO
	for tick in 12:
		await physics_frame
		body._physics_process(TICK)

func cross(target: Vector2) -> bool:
	peak = body.position.y
	for tick in 160:
		await physics_frame
		var direction := target - Vector2(body.position.x,body.position.z)
		if direction.length()<.15:
			return true
		body.travel = direction.normalized()
		body._physics_process(TICK)
		peak = maxf(peak,body.position.y)
	return false

func block(size: Vector3, center: Vector3) -> void:
	var solid := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	solid.add_child(shape)
	solid.position = center
	fixture.add_child(solid)
