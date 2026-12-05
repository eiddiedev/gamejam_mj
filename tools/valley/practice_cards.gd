extends "res://scripts/valley/VigilTraining.gd"

class FreeBook extends "res://scripts/valley/VigilLegacy.gd":
	var page := 0

	func lesson_offers() -> Array[String]:
		var pool := eligible()
		page %= maxi(1,ceili(pool.size()/3.0))
		var start := page * 3
		return pool.slice(start,mini(start+3,pool.size()))

func refresh(first := false) -> void:
	super(first)
	var pages := ceili(campaign.legacy.eligible().size()/3.0)
	if pages > 1:
		var next := Atlas.button(panel,"换一组  %d / %d" % [campaign.legacy.page+1,pages],Rect2(505,429,176,36),cycle_page)
		next.tooltip_text = "查看下一组三选一（Tab）"
	Atlas.button(panel,"返回试招", Rect2(22,429,146,36),dismiss)

# Free training keeps the loadout open between picks, even during the practice watch.
func finish_choice() -> void:
	if campaign.training == self and campaign.legacy.can_train():
		refresh()
	else:
		super()

func cycle_page() -> void:
	if presenting or locked: return
	var pages := ceili(campaign.legacy.eligible().size()/3.0)
	campaign.legacy.page = (campaign.legacy.page + 1) % maxi(1,pages)
	refresh()

func dismiss() -> void:
	if campaign.training != self: return
	campaign.legacy.pending = 0
	campaign.training = null
	hide()
	queue_free()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_TAB:
				cycle_page()
				get_viewport().set_input_as_handled()
				return
			KEY_ESCAPE, KEY_U:
				dismiss()
				get_viewport().set_input_as_handled()
				return
	super(event)
