extends RefCounted

# A direct scene or a live reset does not pass a budget. The loader alone
# yields, between complete jobs, while its staging branch is disabled.
const WORK_USEC := 12_000
var tree: SceneTree
var deadline: int

func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree
	_begin_frame()
	tree.process_frame.connect(_begin_frame)

func _begin_frame() -> void:
	deadline = Time.get_ticks_usec() + WORK_USEC

# Awaiting null continues synchronously. A signal resumes on the next frame.
func checkpoint() -> Variant:
	if Time.get_ticks_usec() >= deadline:
		return tree.process_frame
	return null
