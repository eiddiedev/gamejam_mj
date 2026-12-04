extends SceneTree
## Renders the ink prototype for a few frames and saves a PNG.
## Usage (not headless, needs a GPU):
##   Godot --path . --resolution 1280x800 --script res://tests/capture_ink_campfire.gd -- out.png

var frames := 0
var out_path := "user://ink_campfire.png"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_path = args[0]
	var scene: Node = load("res://scenes/prototypes/InkCampfire.tscn").instantiate()
	if args.size() > 3:
		scene.cam_target = Vector3(float(args[1]), 0.0, float(args[2]))
		scene.cam_distance = float(args[3])
	root.add_child(scene)

func _process(_delta: float) -> bool:
	frames += 1
	if frames == 45:
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(out_path)
		print("saved ", out_path, " ", img.get_size())
		return true
	return false
