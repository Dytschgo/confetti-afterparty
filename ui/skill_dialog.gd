extends Control
## A small card over the skill pages: choose a slot, choose a skill, confirm a
## reset, or read how it works. The page behind it waits.
signal closed

const P = preload("res://ui/ui_theme.gd")
const Controls = preload("res://game/controls.gd")
const Quiet = preload("res://ui/quiet_list.gd")
const CloseButton = preload("res://ui/close_button.gd")
const Glow = preload("res://ui/afterglow.gd")

var _card := PanelContainer.new()
var _rows: VBoxContainer
var _buttons: Array[Control] = []
var _back := Callable()
var _return_to: Control
var _slot_rows: Array[Button] = []


func _init() -> void:
	name = "Dialog"
	mouse_filter = MOUSE_FILTER_STOP
	hide()
	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(P.SHADE, 0.78)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var middle := CenterContainer.new()
	middle.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(middle)
	middle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_card.name = "Card"
	_card.add_theme_stylebox_override("panel", P.A.glass("dialog_frame", [30, 26, 30, 26]))
	middle.add_child(_card)


func _gui_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press and press.pressed and press.button_index == MOUSE_BUTTON_LEFT and not _card.get_rect().has_point(press.position):
		accept_event()
		dismiss()


## Starts a card. `back` is where Back and Escape lead; none closes it.
func start(title: String, wide := 480.0, back := Callable()) -> void:
	if not visible:
		_return_to = get_viewport().gui_get_focus_owner()
	_back = back
	_buttons.clear()
	_slot_rows.clear()
	if _rows:
		_card.remove_child(_rows)
		_rows.queue_free()
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	_card.custom_minimum_size.x = wide
	_card.add_child(_rows)
	var top := HBoxContainer.new()
	_rows.add_child(top)
	var heading := Label.new()
	heading.name = "Title"
	heading.theme_type_variation = "Heading"
	heading.add_theme_font_size_override("font_size", 26)
	heading.text = title
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(heading)
	var cross := CloseButton.new()
	cross.name = "CloseDialog"
	cross.on_metal()
	cross.focus_mode = FOCUS_NONE
	cross.pressed.connect(dismiss)
	top.add_child(cross)
	accessibility_name = title
	show()
	move_to_front()


func words(text: String, style := "Muted", tint := Color.TRANSPARENT) -> Label:
	var line := Label.new()
	line.theme_type_variation = style
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = _card.custom_minimum_size.x - 60.0
	if tint.a > 0.0:
		line.add_theme_color_override("font_color", tint)
	_rows.add_child(line)
	return line


## A caption on the left and a figure on the right.
func figure(caption: String, value: String, tint := P.IVORY) -> void:
	var line := HBoxContainer.new()
	_rows.add_child(line)
	for part: Array in [[caption, "Body", 16], [value, "HudValue", 17]]:
		var label := Label.new()
		label.theme_type_variation = part[1]
		label.add_theme_font_size_override("font_size", part[2])
		label.text = part[0]
		line.add_child(label)
	(line.get_child(0) as Label).size_flags_horizontal = SIZE_EXPAND_FILL
	(line.get_child(1) as Label).add_theme_color_override("font_color", tint)
	rule()


func rule() -> void:
	var line := ColorRect.new()
	line.color = Color(P.LINE, 0.3)
	line.custom_minimum_size.y = 1
	line.mouse_filter = MOUSE_FILTER_IGNORE
	_rows.add_child(line)


## A line with a medallion, a key, a name and a word at the right.
func row(id: String, skill: String, key: String, title: String, status: String, tint: Color, go := Callable()) -> Button:
	var b := PairRow.new()
	b.name = id
	b.skill = skill
	b.key = key
	b.title = title
	b.status = status
	b.tint = tint
	b.disabled = not go.is_valid()
	b.focus_mode = FOCUS_NONE if b.disabled else FOCUS_ALL
	b.accessibility_name = ", ".join([key, title, status].filter(func(w: String) -> bool: return not w.is_empty()))
	b.custom_minimum_size = Vector2(0, 46)
	_rows.add_child(b)
	if go.is_valid():
		b.pressed.connect(go)
		_buttons.append(b)
	return b


## The actions at the foot: [id, words, callback, amber].
func actions(list: Array) -> void:
	var gap := Control.new()
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	gap.custom_minimum_size.y = 2
	_rows.add_child(gap)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	_rows.add_child(line)
	for entry: Array in list:
		var b := Button.new()
		b.name = entry[0]
		b.text = entry[1]
		b.theme_type_variation = "Button" if entry[3] else "GhostButton"
		b.add_theme_font_size_override("font_size", 17)
		b.custom_minimum_size.y = 44
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		var go: Callable = entry[2]
		b.disabled = not go.is_valid()
		b.focus_mode = FOCUS_NONE if b.disabled else FOCUS_ALL
		line.add_child(b)
		if go.is_valid():
			b.pressed.connect(go)
			_buttons.append(b)


## Closes the ring of focus inside the card and puts the focus on `first`.
func finish(first := "") -> void:
	for i in _buttons.size():
		var b := _buttons[i]
		var before := b.get_path_to(_buttons[i - 1])
		var after := b.get_path_to(_buttons[(i + 1) % _buttons.size()])
		b.focus_previous = before
		b.focus_next = after
		b.focus_neighbor_top = before
		b.focus_neighbor_left = before
		b.focus_neighbor_bottom = after
		b.focus_neighbor_right = after
	for b in _buttons:
		if b.name == first:
			Controls.focus(b)
			return
	if _buttons:
		Controls.focus(_buttons[0])


func back() -> void:
	if _back.is_valid():
		_back.call()
	else:
		dismiss()


func dismiss(focus := true) -> void:
	if not visible:
		return
	hide()
	var to := _return_to
	_return_to = null
	if focus and is_instance_valid(to) and to.is_visible_in_tree() and to.focus_mode == FOCUS_ALL:
		Controls.focus(to)
	closed.emit()


class PairRow extends Button:
	var skill := ""
	var key := ""
	var title := ""
	var status := ""
	var tint := P.STEEL
	var lifted := false:
		set(value):
			lifted = value
			modulate.a = 0.5 if value else 1.0

	func _init() -> void:
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for style in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(style, StyleBoxEmpty.new())
		for change: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
			change.connect(queue_redraw)

	func _draw() -> void:
		var lit := has_focus(true) or (is_hovered() and not disabled)
		draw_style_box(Quiet.row_box(has_focus(true), is_hovered() and not disabled), Rect2(Vector2.ZERO, size))
		var y := size.y * 0.5
		var x := 14.0
		if key:
			x = Glow.key(self, Vector2(maxf(26.0, 14.0 + key.length() * 5.0), y), key, 14, P.HINT).end.x + 12.0
		if skill:
			var r := minf(17.0, size.y * 0.5 - 4.0)
			Glow.face(self, Vector2(x + r, y), r, skill, not disabled or tint == P.TEAL_LIGHT)
			draw_arc(Vector2(x + r, y), r, 0, TAU, 40, P.BRASS if skill in Glow.Ring.PASSIVES else P.A.AQUA, 1.2, true)
			x += r * 2.0 + 12.0
		var font := P.font(600)
		var px := 17
		var base := y + (font.get_ascent(px) - font.get_descent(px)) * 0.5
		var wide := font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_string(font, Vector2(x, base).round(), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - wide - 40.0, px, P.HINT if disabled and tint != P.TEAL_LIGHT else (Color.WHITE if lit else P.IVORY))
		draw_string(font, Vector2(size.x - wide - (16.0 if disabled else 32.0), base).round(), status, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)
		if not disabled:
			draw_polyline(PackedVector2Array([Vector2(size.x - 19, y - 5), Vector2(size.x - 14, y), Vector2(size.x - 19, y + 5)]), P.TEAL_LIGHT if lit else P.STEEL, 1.6, true)
