extends Control

signal chosen(id: String)

const Atlas = preload("res://scripts/campaign/AtlasUI.gd")
const FONT = preload("res://typeface.tres")
const HEADING = preload("res://heading.tres")
const DISPLAY = preload("res://display.tres")
const Inscription := preload("res://scenes/ui/InscribedWord.gd")
const CAMP_FOCUS := preload("res://assets/ui/forge/camp_focus.gdshader")
const SILVER := Color("#c9d0c8")
const AMBER := Color("#e1ac68")
const SUN := Color("#ffcc76")
const PAPER := Color("#f3e7d2")
const SOFT := Color("#b5b9ac")
const REROLL_COST := 30
const CHISEL := preload("res://audio/forge_chisel.wav")
const PRESSURE := preload("res://audio/forge_pressure.wav")
const RUPTURE := preload("res://audio/forge_rupture.wav")

const STANDING_STONES := [
	Rect2(521, 220, 238, 322),
	Rect2(227, 272, 224, 267),
	Rect2(826, 259, 224, 280),
]

var run
var forced := ""
var offers: Array[String] = []
var selected := -1
var reroll_available := false
var forging := false
var frame: Control
var offer_layer: Control
var tool_layer: Control
var message: Label
var instructions: Label
var slabs: Array[Control] = []
var stone_buttons: Array[Button] = []
var runes: Array[Button] = []
var ceremony: Control
var reading_id := ""
var ceremony_time := 0.0
var ceremony_id := ""
var ceremony_tween: Tween
var forge_sound: AudioStreamPlayer
var camp_focus := ShaderMaterial.new()

func _ready() -> void:
	var backdrop := ColorRect.new()
	camp_focus.shader = CAMP_FOCUS
	camp_focus.set_shader_parameter("focus_shift", 0.0)
	backdrop.material = camp_focus
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	create_tween().tween_method(set_camp_focus, 0.0, 1.0, 0.28)
	frame = Control.new()
	frame.size = Vector2(1280,800)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	resized.connect(fit_page)
	fit_page()
	put_text(frame, "改字铸誓", Rect2(310, 82, 660, 88), 64, PAPER, true, true, true)
	instructions = put_text(frame, "选择石碑，重刻发光的字母 · Tab 切换 · Enter 确认",
		Rect2(293, 177, 694, 25), 17, SOFT, true)
	offer_layer = Control.new()
	offer_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(offer_layer)
	tool_layer = Control.new()
	tool_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(tool_layer)
	forge_sound = AudioStreamPlayer.new()
	add_child(forge_sound)

func fit_page() -> void:
	var factor := minf(size.x/frame.size.x, size.y/frame.size.y)
	frame.scale = Vector2.ONE*factor
	frame.position = (size-frame.size*factor)*.5

func set_camp_focus(amount: float) -> void:
	camp_focus.set_shader_parameter("focus_shift", amount)

var campaign: Node
var draft_key := ""

func configure(state, force_id: String = "", can_reroll: bool = false, expedition: Node = null, tag := "") -> void:
	run = state
	campaign = expedition
	draft_key = tag
	forced = force_id if OathDatabase.OATHS.has(force_id) and force_id not in run.oaths else ""
	reroll_available = can_reroll
	forging = false
	if campaign and not forced.is_empty():
		offers.assign([forced])
		reroll_available = false
	elif campaign and campaign.forge_refresh.has(tag):
		offers.assign(campaign.forge_refresh[tag])
		reroll_available = false
	else:
		offers = campaign.legacy.offers(run.oaths,forced,tag) if campaign else OathDatabase.draw_oaths(run.oaths, forced)
	if not offers.is_empty() and (forced == "SWORE" or offers.size() == 1):
		selected = offers.find(forced) if not forced.is_empty() else 0
		if selected >= 0:
			forging = true
			begin_inscription(offers[selected])
			return
	if BattleAudio.polished_feedback():
		instructions.text = "选一块石碑，改写铜色字母"
	show_offers()

func show_offers() -> void:
	selected = -1
	slabs.clear()
	stone_buttons.clear()
	runes.clear()
	clear_layer(offer_layer)
	clear_layer(tool_layer)
	instructions.visible = not offers.is_empty()
	if offers.is_empty():
		put_text(offer_layer, "铭文已全部铸成", Rect2(305, 355, 670, 58), 32, PAPER, true, true)
		make_button(tool_layer, "继续守望", Rect2(546, 630, 188, 51), func(): chosen.emit("")).grab_focus()
		return
	for index in offers.size():
		var bounds: Rect2 = STANDING_STONES[index]
		if BattleAudio.polished_feedback():
			var column := (index+1)%3 if offers.size() == 3 else index
			var x := 640.0 + (column - (offers.size()-1)*.5)*368.0
			bounds = Rect2(x-171., 263., 342., 244.)
		build_stone(index, bounds)
	update_tools()

func build_stone(index: int, bounds: Rect2) -> void:
	var id := offers[index]
	var oath := OathDatabase.get_oath(id)
	var tint := rarity_color(oath["rarity"])
	var locked := not forced.is_empty() and id != forced
	var stone := Control.new()
	stone.position = bounds.position
	stone.size = bounds.size
	stone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stone.modulate = Color(0.79, 0.83, 0.84) if locked else Color.WHITE
	offer_layer.add_child(stone)
	slabs.append(stone)

	var opener := Button.new()
	opener.size = stone.size
	opener.flat = true
	opener.disabled = locked
	opener.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	opener.tooltip_text = "%s · %s\n%s" % [oath["base"], oath["title"], oath["effect"]]
	opener.pressed.connect(select_stone.bind(index))
	opener.mouse_entered.connect(stone.queue_redraw)
	opener.mouse_exited.connect(stone.queue_redraw)
	opener.focus_entered.connect(stone.queue_redraw)
	opener.focus_exited.connect(stone.queue_redraw)
	for phase in ["normal", "hover", "pressed", "focus", "disabled"]:
		opener.add_theme_stylebox_override(phase, StyleBoxEmpty.new())
	stone.add_child(opener)
	stone_buttons.append(opener)
	if BattleAudio.polished_feedback():
		var preview := Inscription.new()
		stone.add_child(preview)
		preview.position = Vector2(0,40)
		preview.size = Vector2(stone.size.x,150)
		preview.set_word(str(oath.base), false)
		preview.mark_choice(int(oath.letter))
		stone.draw.connect(func():
			if index == selected or opener.has_focus() or opener.is_hovered():
				stone.draw_line(Vector2(111,235),Vector2(stone.size.x-111,235),tint,1.5,true))
		put_text(stone, rarity_name(oath.rarity), Rect2(0,8,stone.size.x,26),15,tint,true)
		put_text(stone, oath.title,Rect2(0,190,stone.size.x,38),22,PAPER,true,true)
		return

	stone.draw.connect(paint_stone.bind(stone, index, tint, opener))
	put_text(stone, rarity_name(oath["rarity"]), Rect2(6, stone.size.y*.35, stone.size.x-12, 26),
		14, tint, true)
	var base: String = oath["base"]
	var left := (stone.size.x - base.length() * 37.0) * 0.5 - 7.0
	for letter in base.length():
		var well := Rect2(left + letter * 37.0, stone.size.y * 0.49, 37, 50)
		if letter == oath["letter"]:
			var plate := Control.new()
			plate.position = well.position
			plate.size = well.size
			plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
			plate.draw.connect(draw_rune_well.bind(plate, tint, index))
			stone.add_child(plate)
			var rune := make_button(plate, base[letter], Rect2(Vector2.ZERO, well.size),
				select_stone.bind(index), tint, true)
			rune.mouse_entered.connect(plate.queue_redraw)
			rune.mouse_exited.connect(plate.queue_redraw)
			stone.draw.connect(plate.queue_redraw)
			rune.tooltip_text = "可替换的字母"
			rune.disabled = locked
			rune.focus_mode = Control.FOCUS_NONE
			runes.append(rune)
		else:
			put_text(stone, base[letter], well, 32, Color("#d1ccaf"), true, true)
	put_text(stone, oath["title"], Rect2(12, stone.size.y * 0.74, stone.size.x - 37.0, 30),
		19, SOFT, true, true)

func select_stone(index: int) -> void:
	if forging or (not forced.is_empty() and offers[index] != forced):
		return
	selected = index
	for stone in slabs:
		stone.queue_redraw()
	frame.queue_redraw()
	update_tools()

func update_tools() -> void:
	clear_layer(tool_layer)
	message = put_text(tool_layer, "", Rect2(291, 661, 698, 30), 15, SOFT, true)
	var choices: Array[Button] = []
	for stone_button in stone_buttons:
		if not stone_button.disabled:
			choices.append(stone_button)
	choices.sort_custom(func(left: Button, right: Button): return left.global_position.x < right.global_position.x)
	var preferred := stone_buttons[0]
	if selected < 0 and not forced.is_empty():
		put_text(tool_layer, "选中 %s 石碑，铸成本次誓言。" % OathDatabase.get_oath(forced)["base"],
			Rect2(291, 617, 698, 42), 19, PAPER, true, true)
	elif selected < 0:
		put_text(tool_layer, "选择石碑以查看誓言", Rect2(291, 617, 698, 42), 19, SOFT, true)
	if selected >= 0:
		var oath := OathDatabase.get_oath(offers[selected])
		var required: String = offers[selected][oath["letter"]]
		var detail := put_text(tool_layer, oath["effect"], Rect2(265, 600, 750, 53), 18, PAPER, true)
		detail.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		message.text = "按 %s 或点击石印，将 %s 重铸为 %s。" % [required, oath["base"], offers[selected]]
		var commit := make_button(tool_layer, "刻入  %s" % required, Rect2(548, 703, 184, 48),
			apply_letter.bind(required), rarity_color(oath["rarity"]))
		commit.tooltip_text = "%s → %s" % [oath["base"], offers[selected]]
		choices.append(commit)
		preferred = commit
	if reroll_available:
		var reroll := make_button(tool_layer, ("刷新候选 · 传承赠礼" if campaign and campaign.legacy.credits>0 else "刷新候选 · 30 余烬"), Rect2(1024, 703, 206, 48), reroll_oaths, SOFT)
		reroll.disabled = (run.embers < REROLL_COST and not (campaign and campaign.legacy.credits>0)) or run.oaths.size() >= OathDatabase.OATHS.size() - 3
		reroll.tooltip_text = "余烬 %d" % run.embers
		if not reroll.disabled:
			choices.append(reroll)
	for index in choices.size():
		var button := choices[index]
		button.focus_next = button.get_path_to(choices[(index + 1) % choices.size()])
		button.focus_previous = button.get_path_to(choices[posmod(index - 1, choices.size())])
	preferred.grab_focus()

func reroll_oaths() -> void:
	if forging or not reroll_available or run.oaths.size() >= OathDatabase.OATHS.size() - 3:
		return
	if campaign and campaign.legacy.credits>0:
		campaign.legacy.credits-=1
	elif not run.spend_embers(REROLL_COST):
		return
	var previous := offers.duplicate()
	offers = campaign.legacy.offers(run.oaths,forced,draft_key,previous) if campaign else OathDatabase.draw_oaths(run.oaths, forced, previous)
	if campaign:
		campaign.forge_refresh[draft_key] = offers.duplicate()
		campaign.Checkpoint.write(campaign,"forge" if self==campaign.forge else "discovery/"+draft_key.get_slice("/",2))
	reroll_available = false
	show_offers()

func _input(event: InputEvent) -> void:
	if visible and not reading_id.is_empty():
		var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
		var accept: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_SPACE]
		if click or accept:
			get_viewport().set_input_as_handled()
			var id := reading_id
			reading_id = ""
			chosen.emit(id)
		return
	if visible and not ceremony_id.is_empty() and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ENTER:
		get_viewport().set_input_as_handled()
		finish_inscription()
		return
	if not visible or forging or selected < 0:
		return
	if event is InputEventKey and event.pressed and not event.echo and not event.ctrl_pressed and not event.meta_pressed:
		var letter: String = String.chr(event.unicode).to_upper() if event.unicode > 0 else ""
		if letter.length() == 1 and "ABCDEFGHIJKLMNOPQRSTUVWXYZ".contains(letter):
			apply_letter(letter)
			get_viewport().set_input_as_handled()

func apply_letter(letter: String) -> void:
	if forging or selected < 0:
		return
	var id := offers[selected]
	var oath := OathDatabase.get_oath(id)
	var source: String = oath["base"]
	var index: int = oath["letter"]
	var result := source.substr(0, index) + letter + source.substr(index + 1)
	if result != id:
		message.text = "碑上的字未成誓。请刻入 %s。" % id[index]
		message.modulate = Color("#ffbb90")
		if not Engine.get_meta("vigil_original_feedback", false):
			play_forge_note(CHISEL, -20.0)
		return
	forging = true
	for stone_button in stone_buttons:
		stone_button.focus_mode = Control.FOCUS_NONE
	clear_layer(tool_layer)
	for i in slabs.size():
		if i != selected:
			create_tween().tween_property(slabs[i], "modulate", Color(0.51, 0.57, 0.56), 0.25)
	if BattleAudio.polished_feedback():
		begin_inscription(id)
		return
	var rune := runes[selected]
	put_text(tool_layer, "誓言已成  /  %s" % result, Rect2(265, 623, 750, 57), 34,
		rarity_color(oath["rarity"]), true, true, true)
	rune.text = letter
	rune.add_theme_color_override("font_disabled_color", rarity_color(oath["rarity"]).lightened(0.26))
	rune.disabled = true
	rune.pivot_offset = rune.size * 0.5
	var stamp := create_tween()
	stamp.tween_property(rune, "scale", Vector2(1.22, 1.22), 0.12)
	stamp.tween_property(rune, "scale", Vector2.ONE, 0.33).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	cast_sparks(rune.global_position + rune.size * 0.50, rarity_color(oath["rarity"]))
	if RunState.sfx_volume > 0.001:
		forge_sound.stream = cast_chime()
		forge_sound.volume_db = -10.0 + RunState.sfx_gain_db()
		forge_sound.play()
	await get_tree().create_timer(0.90).timeout
	chosen.emit(id)

func play_forge_note(stream: AudioStream, db: float) -> void:
	if RunState.sfx_volume <= .001:
		return
	forge_sound.stop()
	forge_sound.stream = stream
	forge_sound.volume_db = db + RunState.sfx_gain_db()
	forge_sound.play()

func _exit_tree() -> void:
	if is_instance_valid(forge_sound):
		forge_sound.stop()
		forge_sound.stream = null

func begin_inscription(id: String) -> void:
	frame.hide()
	var oath := OathDatabase.get_oath(id)
	var letter_index := int(oath.letter)
	ceremony = Control.new()
	ceremony.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ceremony)
	var inscription := Inscription.new()
	ceremony.add_child(inscription)
	inscription.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inscription.set_word(str(oath.base),true,letter_index,id[letter_index])
	var caption := Label.new()
	caption.name = "InscriptionCaption"
	ceremony.add_child(caption)
	caption.anchor_left = .12
	caption.anchor_right = .88
	caption.anchor_top = .70
	caption.anchor_bottom = .91
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_override("font", HEADING)
	caption.add_theme_font_size_override("font_size", 23)
	caption.add_theme_color_override("font_color", PAPER)
	caption.add_theme_color_override("font_outline_color", Color("#100f0c"))
	caption.add_theme_constant_override("outline_size", 4)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skip := caption.duplicate() as Label
	skip.name = "SkipInscription"
	skip.text = "Enter 跳过"
	skip.anchor_left = .75
	skip.anchor_right = .97
	skip.anchor_top = .92
	skip.anchor_bottom = .98
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip.add_theme_font_size_override("font_size", 14)
	skip.add_theme_color_override("font_color", SOFT)
	ceremony.add_child(skip)
	var first := id == "SWORE"
	caption.text = "守夜人接下烽火，会用灯火改写碑上的一个字母，立下自己的誓言。" if first else "你举起提灯，照亮了碑上的旧铭文。"
	if not first and is_instance_valid(campaign):
		if draft_key.begins_with("discovery/"):
			var place := int(draft_key.get_slice("/",2))
			caption.text = "在%s，你用灯火照出了旧誓。" % str(campaign.discoveries.PLACES[place][0])
		elif campaign.hard_mode:
			caption.text = "你在%s完成了挑战，碑上显出一道旧誓。" % str(campaign.current.manifest.title)
		elif id == "BOND":
			caption.text = "巨骨旁的营火守住了。你举起灯，颌骨下的碑上刻着一个“骨”字。"
		else:
			caption.text = "%s的火守住了。碑上的旧字在灯下渐渐清晰。" % str(campaign.current.manifest.title)
	inscription.hide()
	ceremony_time = 0.
	ceremony_id = id
	ceremony_tween = create_tween()
	var reveal := ceremony_tween
	reveal.tween_interval(3.4 if first else 2.2)
	reveal.tween_callback(func():
		caption.text = OathDatabase.meaning(oath.base)
		inscription.show()
		play_forge_note(PRESSURE, -2.))
	reveal.tween_method(func(t: float):
		if ceremony_time < Inscription.IMPACT and t >= Inscription.IMPACT:
			play_forge_note(RUPTURE,-1.)
			caption.text = OathDatabase.meaning(id)
		ceremony_time = t
		inscription.set_time(t)
		inscription.modulate.a = smoothstep(0.0, 0.16, t), 0., Inscription.FINISH, Inscription.FINISH)
	if first:
		reveal.tween_callback(func(): caption.text = "我以此剑，守住下一盏火。")
		reveal.tween_interval(1.8)
	reveal.tween_method(func(t: float):
		inscription.modulate.a = 1.0 - t
		caption.modulate.a = 1.0 - t, 0., 1., .36)
	reveal.tween_callback(finish_inscription)

func finish_inscription() -> void:
	if ceremony_id.is_empty():
		return
	var id := ceremony_id
	ceremony_id = ""
	if ceremony_tween:
		ceremony_tween.kill()
	forge_sound.stop()
	ceremony.hide()
	set_camp_focus(1.)
	reading_id = id
	for child in frame.get_children(): child.hide()
	frame.show()
	var oath := OathDatabase.get_oath(id)
	put_text(frame, oath.title, Rect2(100,195,1080,72), 42, SUN, true, true)
	put_text(frame, "%s（%s） → %s（%s）" % [oath.base,OathDatabase.meaning(oath.base),id,OathDatabase.meaning(id)],
		Rect2(100,270,1080,54), 24, PAPER, true)
	put_text(frame, OathDatabase.VOWS[id], Rect2(130,335,1020,60), 24, PAPER, true,true)
	var effect := put_text(frame, oath.effect, Rect2(235,405,810,110), 22, PAPER, true)
	effect.language = "zh_CN"
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	put_text(frame, "本次远征生效　·　点击继续", Rect2(240,610,800,40), 16, SOFT, true)

func cast_sparks(point: Vector2, tint: Color) -> void:
	var sparks := CPUParticles2D.new()
	sparks.one_shot = true
	sparks.emitting = false
	sparks.amount = 44
	sparks.lifetime = 0.71
	sparks.explosiveness = 0.96
	sparks.direction = Vector2.UP
	sparks.spread = 91.0
	sparks.gravity = Vector2(0, 164)
	sparks.initial_velocity_min = 35.0
	sparks.initial_velocity_max = 163.0
	sparks.scale_amount_min = 1.3
	sparks.scale_amount_max = 3.6
	var colors := Gradient.new()
	colors.colors = PackedColorArray([tint.lightened(0.52), Color(tint.darkened(0.78), 0.0)])
	sparks.color_ramp = colors
	add_child(sparks)
	sparks.global_position = point
	sparks.finished.connect(sparks.queue_free)
	sparks.restart()

func cast_chime() -> AudioStreamWAV:
	var rate := 22050
	var samples := PackedByteArray()
	samples.resize(rate * 2 * 7 / 10)
	for i in samples.size() / 2:
		var t := float(i) / rate
		var metal := sin(TAU * 462.0 * t) * 0.31 + sin(TAU * 695.0 * t) * 0.19 + sin(TAU * 1087.0 * t) * 0.11
		var strike := sin(TAU * 1780.0 * t) * 0.16 * exp(-60.0 * t)
		var sound := (metal * exp(-6.8 * t) + strike) * minf(1.0, t * 770.0)
		samples.encode_s16(i * 2, roundi(sound * 32767.0))
	var audio := AudioStreamWAV.new()
	audio.mix_rate = rate
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.data = samples
	return audio

func paint_stone(stone: Control, index: int, tint: Color, opener: Button) -> void:
	var active := index == selected
	var focused := opener.has_focus()
	var hover := stone.get_rect().has_point(offer_layer.get_local_mouse_position())
	var outline := tint if active or focused else tint.darkened(0.26 if hover else 0.64)
	var summit: Vector2 = [Vector2(0.46, 0.024), Vector2(0.36, 0.04), Vector2(0.57, 0.080)][index]
	var face := stone_points(stone, [Vector2(0.04, 0.83), Vector2(0.08, 0.41), Vector2(0.08, 0.28),
		Vector2(0.16, 0.20), Vector2(0.19, 0.13), summit,
		Vector2(0.71, 0.100 + index * 0.011), Vector2(0.82, 0.18), Vector2(0.85, 0.37),
		Vector2(0.90, 0.45), Vector2(0.90, 0.79), Vector2(0.86, 0.89), Vector2(0.064, 0.91)])
	var bottom := Vector2(stone.size.x * 0.46, stone.size.y * 0.95)
	stone.draw_set_transform(bottom, 0.0, Vector2(1.0, 0.16))
	stone.draw_circle(Vector2.ZERO, stone.size.x * 0.59, Color("#070d10ab"), true, -1, true)
	stone.draw_set_transform(Vector2.ZERO)
	var steps := stone_points(stone, [Vector2(-0.015, 0.88), Vector2(0.17, 0.83),
		Vector2(0.96, 0.85), Vector2(1.036, 0.91), Vector2(0.921, 0.974),
		Vector2(0.06, 0.98), Vector2(-0.04, 0.927)])
	draw_cut(stone, steps, Color("#263638"), Color("#101d22"), 1.9)
	draw_cut(stone, stone_points(stone, [Vector2(0.04, 0.905), Vector2(0.90, 0.902),
		Vector2(0.988, 0.884), Vector2(0.94, 0.94), Vector2(0.011, 0.943)]),
		Color("#344345"), Color("#17282d"), 1.4)
	var facet := PackedVector2Array([face[5], face[6], face[7], face[8], face[9], face[10], face[11]])
	facet.append_array(stone_points(stone, [Vector2(0.957, 0.847), Vector2(0.983, 0.694),
		Vector2(0.969, 0.448), Vector2(0.913, 0.189), Vector2(0.797, 0.078), summit + Vector2(0.10, -0.012)]))
	draw_cut(stone, facet, Color("#2e464e") if active else Color("#20343d"), Color("#101e24"), 1.4)
	draw_cut(stone, face, Color("#455653") if active else Color("#344649"), Color("#121e23"), 2.1)
	if focused:
		var border := face.duplicate()
		border.append(face[0])
		stone.draw_polyline(border, Color(tint.lightened(0.31), 0.86), 2.2, true)
	var planes := stone_points(stone, [Vector2(0.07, 0.85), Vector2(0.13, 0.67), Vector2(0.18, 0.39),
		Vector2(0.20, 0.22), summit + Vector2(0.017, 0.021), Vector2(0.61, 0.122),
		Vector2(0.57, 0.31), Vector2(0.52, 0.53), Vector2(0.43, 0.65), Vector2(0.54, 0.90)])
	stone.draw_colored_polygon(planes, Color("#56675c76") if active else Color("#58707162"))
	stone.draw_polyline(PackedVector2Array([face[0], face[1], face[2], face[3], face[4], face[5], face[6]]),
		Color("#85938a78"), 1.3, true)
	stone.draw_polyline(PackedVector2Array([face[11] + Vector2(0, -3), face[10] + Vector2(-5, -3),
		face[9] + Vector2(-8, 4)]), outline, 1.6, true)
	for line in 48:
		var p := Vector2(0.14 + fposmod(line * 11.19, 0.70), 0.24 + fposmod(line * 6.38, 0.62))
		var a := p * stone.size
		stone.draw_line(a, a + Vector2(1.0 + line % 7, sin(line * 3.1) * 2.4), Color("#bbbd9d26"), 1.0, true)
	var edge_ink := Color("#162629")
	stone.draw_polyline(stone_points(stone, [Vector2(0.08, 0.37), Vector2(0.182, 0.40),
		Vector2(0.207, 0.43), Vector2(0.203, 0.466), Vector2(0.264, 0.487)]), edge_ink, 1.25, true)
	stone.draw_polyline(stone_points(stone, [Vector2(0.898, 0.657), Vector2(0.81, 0.681), Vector2(0.786, 0.709),
		Vector2(0.80, 0.744), Vector2(0.757, 0.80), Vector2(0.777, 0.885)]), edge_ink, 1.45, true)
	stone.draw_polyline(stone_points(stone, [Vector2(0.80, 0.744), Vector2(0.819, 0.802),
		Vector2(0.855, 0.818)]), Color(outline, 0.73 if active else 0.24), 1.15, true)
	stone.draw_polyline(stone_points(stone, [Vector2(0.075, 0.852), Vector2(0.162, 0.84),
		Vector2(0.23, 0.802), Vector2(0.23, 0.758), Vector2(0.275, 0.743)]),
		Color(outline, 0.81 if active else 0.32), 1.3, true)
	var word_y := stone.size.y * 0.477
	var engraving := PackedVector2Array([Vector2(13, word_y), Vector2(stone.size.x - 24.0, word_y),
		Vector2(stone.size.x - 22.0, word_y + 56), Vector2(11, word_y + 54)])
	draw_cut(stone, engraving, Color("#13252576"), Color("#253738"), 1.1)
	stone.draw_line(engraving[3], engraving[2], Color(outline, 0.64), 1.1, true)
	draw_oath_etching(stone, stone.size * Vector2(0.461, 0.252), outline, offers[index])

func stone_points(stone: Control, normalized: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point: Vector2 in normalized:
		points.append(point * stone.size)
	return points

func draw_cut(stone: Control, shape: PackedVector2Array, fill: Color, ink: Color, weight: float) -> void:
	stone.draw_colored_polygon(shape, fill)
	var edge := shape.duplicate()
	edge.append(shape[0])
	stone.draw_polyline(edge, ink, weight, true)

func draw_oath_etching(stone: Control, center: Vector2, tint: Color, id: String) -> void:
	stone.draw_circle(center, 17, Color("#22363c"), true, -1, true)
	stone.draw_arc(center, 19, -0.2, TAU - 0.44, 39, Color(tint, 0.8), 1.0, true)
	stone.draw_arc(center + Vector2(0, 1.4), 15.5, 0.26, PI - 0.23, 16, Color("#8c88735f"), 0.9, true)
	if id in ["SWORE", "STOP", "NEAR", "POWER"]:
		stone.draw_polyline(PackedVector2Array([center + Vector2(-8, 8), center + Vector2(6, -9),
			center + Vector2(8, -10), center + Vector2(7, -5), center + Vector2(-5, 7)]), tint, 1.15, true)
		stone.draw_line(center + Vector2(-10, 1), center + Vector2(-2, 9), tint, 1.5, true)
	elif id in ["CAMP", "MIGHT", "FIGHT", "SHARK", "GOLD"]:
		stone.draw_polyline(PackedVector2Array([center + Vector2(-7, 5), center + Vector2(-6, -2),
			center + Vector2(-2, 0), center + Vector2(-1, -10), center + Vector2(5, -4),
			center + Vector2(4, -1), center + Vector2(9, -3), center + Vector2(7, 6),
			center + Vector2(0, 9), center + Vector2(-7, 5)]), tint, 1.35, true)
	else:
		var cut := PackedVector2Array([center + Vector2(0, -10), center + Vector2(8, 0),
			center + Vector2(0, 10), center + Vector2(-8, 0), center + Vector2(0, -10)])
		stone.draw_polyline(cut, tint, 1.35, true)
		stone.draw_line(center + Vector2(-8, 0), center + Vector2(8, 0), tint, 1.0, true)

func draw_rune_well(plate: Control, tint: Color, index: int) -> void:
	var active := index == selected
	var hover := Rect2(Vector2.ZERO, plate.size).has_point(plate.get_local_mouse_position())
	var shape := PackedVector2Array([Vector2(2, 0), Vector2(26, 0), Vector2(35, 8),
		Vector2(34, 45), Vector2(25, 50), Vector2(6, 49), Vector2(1, 42)])
	draw_cut(plate, shape, Color("#372b22") if active else Color("#262b2b"),
		tint if active or hover else tint.darkened(0.49), 1.1)
	plate.draw_line(Vector2(7, 44), Vector2(29, 43), Color(tint, 0.65 if active else 0.33), 1.0, true)
	if active:
		plate.draw_line(Vector2(3, 16), Vector2(3, 32), tint.lightened(0.16), 1.2, true)
		plate.draw_circle(Vector2(30, 5), 1.6, tint, true, -1, true)

func rarity_color(rarity: String) -> Color:
	match rarity:
		OathDatabase.EPIC:
			return SUN
		OathDatabase.RARE:
			return AMBER
		_:
			return SILVER

func rarity_name(rarity: String) -> String:
	match rarity:
		OathDatabase.EPIC:
			return "史诗 · 烈阳铭文"
		OathDatabase.RARE:
			return "稀有 · 琥珀铭文"
		_:
			return "普通 · 白银铭文"

func put_text(parent: Control, words: String, rect: Rect2, pixels: int, ink: Color,
		centered := false, heading := false, display := false) -> Label:
	var line := Label.new()
	line.position = rect.position
	line.size = rect.size
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.text = words
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_theme_font_override("font", DISPLAY if display else (HEADING if heading else FONT))
	line.add_theme_font_size_override("font_size", pixels)
	line.add_theme_color_override("font_color", ink)
	if heading or display:
		line.add_theme_color_override("font_shadow_color", Color("#060b0cc8"))
		line.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(line)
	return line

func make_button(parent: Control, words: String, rect: Rect2, action: Callable, tint := AMBER,
		rune := false) -> Button:
	var control := Button.new()
	control.position = rect.position
	control.size = rect.size
	control.text = words
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.add_theme_font_override("font", HEADING)
	control.add_theme_font_size_override("font_size", 35 if rune else 19)
	if rune:
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			var plate := StyleBoxFlat.new()
			plate.bg_color = Color.TRANSPARENT
			plate.border_color = tint if state in ["hover", "focus", "pressed"] else tint.darkened(0.37)
			plate.set_border_width_all(0 if state != "focus" else 1)
			plate.set_corner_radius_all(2)
			control.add_theme_stylebox_override(state, plate)
		for role in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			control.add_theme_color_override(role, tint)
		control.add_theme_color_override("font_disabled_color", tint.darkened(0.32))
	else:
		Atlas.dress(control, tint != SOFT, 19)
	control.pressed.connect(action)
	parent.add_child(control)
	return control

func clear_layer(layer: Control) -> void:
	for child in layer.get_children():
		layer.remove_child(child)
		child.queue_free()
