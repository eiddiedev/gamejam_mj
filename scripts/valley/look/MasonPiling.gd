extends Node3D
const MODEL := preload("res://assets/maps/valley/living/mason_piling.glb")
var shaft: Node3D
var pin: Node3D
var settling: Tween
var loose_tilt: float

func build(index: int) -> void:
	loose_tilt = [-.32, .36, -.40][index]
	rotation.y = [.27, -.22, .12][index]
	var model := MODEL.instantiate()
	add_child(model)
	shaft = model.get_node("PilingShaft")
	pin = shaft.get_node("DriveKey")
	set_seated(false)

func set_seated(seated: bool, animate := false) -> void:
	if settling:
		settling.kill()
	var y := -.19 if seated else .16
	var tilt := 0. if seated else loose_tilt
	var pin_y := .91 if seated else 1.15
	if animate:
		settling = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		settling.tween_property(pin, "position:y", pin_y, .09)
		settling.tween_property(shaft, "rotation:z", tilt, .23)
		settling.tween_property(shaft, "position:y", y, .18)
	else:
		pin.position.y = pin_y
		shaft.rotation.z = tilt
		shaft.position.y = y
