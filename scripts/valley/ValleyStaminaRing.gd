extends Control

const RADIUS := 10.0
const LOW := .22
var fraction := 1.0
var _pulse := 0.0
var fill_color := Color("#acd486")

func _ready() -> void:
	name = "ClimbingStamina"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	hide()

func follow(camera: Camera3D, feet: Vector3, value: float, delta: float, in_field: bool) -> void:
	fraction = clampf(value, 0, 1)
	modulate.a = move_toward(modulate.a, 1.0 if fraction < .9999 else 0.0, delta * 4)
	var at := feet + Vector3.UP * 1.24
	visible = in_field and modulate.a > 0.0 and not camera.is_position_behind(at)
	if visible:
		position = camera.unproject_position(at + camera.global_basis.x * .40) + Vector2.RIGHT * (RADIUS + 4)
		_pulse = fmod(_pulse + delta * 12, TAU)
		fill_color = Color("#acd486")
		if fraction <= LOW:
			fill_color = Color("#d65847").lerp(Color("#ffab77"), .5 + .5 * sin(_pulse))
		queue_redraw()

func _draw() -> void:
	var ink := Color("#263733")
	var rim := Color("#ceb68b")
	if fraction <= LOW:
		rim = fill_color
	draw_arc(Vector2.ZERO, RADIUS, 0, TAU, 56, rim, 5.5, true)
	draw_arc(Vector2.ZERO, RADIUS, 0, TAU, 56, ink, 4.0, true)
	if fraction > 0.0:
		draw_arc(Vector2.ZERO, RADIUS, -PI/2, -PI/2 + TAU * fraction, 56, fill_color, 2.8, true)
