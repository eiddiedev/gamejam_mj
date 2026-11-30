extends ColorRect
const Atlas := preload("res://scripts/campaign/AtlasUI.gd")
var campaign
var panel: Panel
var training := false
var order: Array = []

func open(owner_campaign, study: bool) -> void:
	campaign = owner_campaign
	training = study
	color = Color("#091513c9")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()

func refresh() -> void:
	if panel:
		remove_child(panel)
		panel.queue_free()
	panel = Atlas.panel(self,Rect2(0,0,610,404),Atlas.PANEL,Atlas.EDGE)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	var book = campaign.legacy
	Atlas.label(panel,"守夜传承" if training else "营火整备",Rect2(26,14,558,48),28,Atlas.GOLD,true,true)
	Atlas.label(panel,"选择一项永久本领" if training else "选主技与副技，点击已装备的另一项可对调",Rect2(26,63,558,35),17,Atlas.MUTED,true)
	order = [book.primary,book.secondary]
	for id in book.SKILLS:
		if id not in order: order.append(id)
	for i in order.size():
		var id: String = order[i]
		var level: int = book.levels[id]
		var y := 102+i*72
		Atlas.label(panel,"%s  %d/3"%[book.SKILLS[id],level],Rect2(28,y,154,40),19)
		Atlas.label(panel,book.STYLE[id],Rect2(28,y+39,548,25),15,Atlas.MUTED)
		if training:
			var label: String = book.LESSONS[id][level] if level<3 else "已精通"
			var btn := Atlas.button(panel,"[%d]  %s"%[i+1,label],Rect2(186,y,390,40),choose.bind(id))
			btn.disabled = level>=3
			if i==0 and not btn.disabled: btn.grab_focus()
		else:
			Atlas.button(panel,"主技" if book.primary==id else "装为主技",Rect2(191,y,181,40),equip.bind(id,true),book.primary==id)
			Atlas.button(panel,"副技" if book.secondary==id else "装为副技",Rect2(386,y,190,40),equip.bind(id,false),book.secondary==id)
	if not training: Atlas.button(panel,"整备完成",Rect2(173,332,260,43),close,true).grab_focus()

func choose(id: String) -> void:
	if campaign.legacy.learn(id):
		campaign.current.play_cue("rite")
		campaign.announce("已永久习得 · "+campaign.legacy.SKILLS[id])
		if campaign.legacy.pending==0: close()
		else: refresh()

func equip(id: String,main: bool) -> void:
	var b = campaign.legacy
	if main:
		if id==b.secondary: b.secondary=b.primary
		b.primary=id
	else:
		if id==b.primary: b.primary=b.secondary
		b.secondary=id
	b.save()
	refresh()

func close() -> void:
	campaign.training = null
	queue_free()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	if training and event.physical_keycode>=KEY_1 and event.physical_keycode<=KEY_3:
		get_viewport().set_input_as_handled()
		choose(order[event.physical_keycode-KEY_1])
	elif not training and event.physical_keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
