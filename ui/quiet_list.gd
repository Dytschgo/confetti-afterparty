extends RefCounted
## The quiet list shared by the shop and every menu: faint rows on dark glass,
## one lit row for the selection, and small dark chips.
const P := preload("ui_theme.gd")
const EDGE := 4


static func row_box(on: bool, hover := false, down := false) -> StyleBox:
	var box: P.A.Glass = P.A.glass("shop_row_selected" if on or down else "shop_row", [22, 8, 18, 8])
	if down:
		box.modulate = Color(0.8, 0.86, 0.88)
	elif hover and not on:
		box.top = Color("124c57C0")
		box.bottom = Color("0a323bC0")
		box.line_top = Color("649b97D0")
	elif not on:
		box.line_top = Color("649b9726")
		box.line_bottom = Color("649b9714")
	return box


## A tab is plain words over a line; the open one is lit.
static func tab_look(tab: Button, on: bool) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(P.TEAL_LIGHT, 0.09 if state == "focus" else 0.05 if state == "hover" else 0.0)
		box.border_color = P.TEAL_LIGHT if on else Color(P.LINE, 0.55 if state == "hover" else 0.0)
		box.border_width_bottom = 2
		box.content_margin_left = 3
		box.content_margin_right = 3
		box.content_margin_top = 4
		box.content_margin_bottom = 7
		if state == "focus":
			box.set_border_width_all(2)
			box.border_color = P.TEAL_LIGHT
			box.set_corner_radius_all(5)
		tab.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_focus_color"]:
		tab.add_theme_color_override(state, P.IVORY if on else P.STEEL)
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		tab.add_theme_color_override(state, P.TEAL_LIGHT)


static func chip_box(fill: Color, line: Color, width := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = line
	box.set_border_width_all(width)
	box.set_corner_radius_all(5)
	box.anti_aliasing = true
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 5
	return box


## A menu row takes the focus when the pointer moves over it, so only one row is
## lit. A pointer that merely rests where a menu opens changes nothing.
static func follow_pointer(button: Button) -> void:
	button.gui_input.connect(func(event: InputEvent) -> void:
		var motion := event as InputEventMouseMotion
		if motion and motion.relative != Vector2.ZERO and button.focus_mode == Control.FOCUS_ALL \
				and not button.disabled and not button.has_focus(true):
			button.grab_focus())


## Pause menus stand on the left edge at full height. The game stays in view
## beside them, darkened, and darkest behind the menu.
static func dock(parent: Control, width: float) -> VBoxContainer:
	var dim := TextureRect.new()
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.set_color(0, Color(P.SHADE, 0.8))
	fade.gradient.set_color(1, Color(P.SHADE, 0.45))
	fade.width = 64
	fade.height = 1
	dim.name = "Shade"
	dim.texture = fade
	dim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.name = "CampaignCard"
	# Three of its edges run off the screen, so the card reads as part of it.
	var glass: P.A.Glass = P.A.glass("dock", [40, 46, 44, 34])
	glass.inset = [-4.0, -4.0, 0.0, -4.0]
	panel.add_theme_stylebox_override("panel", glass)
	panel.draw.connect(_dock_light.bind(panel))
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_right = width
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	panel.add_child(body)
	return body


## The way out for the pointer, in the corner of a docked menu.
static func cross(parent: Control, width: float, leave: Callable) -> Button:
	var button: Button = load("res://ui/close_button.gd").new()
	button.name = "CloseMenu"
	button.on_metal()
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(leave)
	parent.add_child(button)
	button.position = Vector2(width - 54, 22)
	return button


## The light down the free edge.
static func _dock_light(panel: Control) -> void:
	var x := panel.size.x - 0.5
	panel.draw_polyline_colors(PackedVector2Array([Vector2(x, 0), Vector2(x, panel.size.y * 0.3), Vector2(x, panel.size.y * 0.85)]),
			PackedColorArray([Color(P.TEAL_LIGHT, 0.0), Color(P.TEAL_LIGHT, 0.8), Color(P.TEAL_LIGHT, 0.0)]), 1.5, true)


## Two slanted strokes, the sign of the cleaning company on every page.
static func slashes(on: CanvasItem, at: Vector2, height: float) -> void:
	var lean := height * 0.62
	for stroke: Array in [[0.0, height * 0.72, Color("4af9e0"), Color("0a9c93")], [height * 0.96, height * 0.26, Color("12a59b"), Color("075e62")]]:
		var x: float = at.x + stroke[0]
		var wide: float = stroke[1]
		on.draw_polygon(PackedVector2Array([Vector2(x + lean, at.y), Vector2(x + lean + wide, at.y), Vector2(x + wide, at.y + height), Vector2(x, at.y + height)]),
				PackedColorArray([stroke[2], stroke[2], stroke[3], stroke[3]]))


## One choice in a menu list.
static func row(id: String, text: String) -> Button:
	var button := Button.new()
	button.name = id
	button.theme_type_variation = "QuietRow"
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 50
	follow_pointer(button)
	return button


## Labels inside a row turn white while the row is lit.
static func ink_with_focus(button: Button, labels: Array[Label]) -> void:
	var light: Array[Color] = []
	for label in labels:
		light.append(label.get_theme_color("font_color"))
	button.focus_entered.connect(func() -> void:
		for label in labels:
			label.add_theme_color_override("font_color", Color.WHITE))
	button.focus_exited.connect(func() -> void:
		for i in labels.size():
			labels[i].add_theme_color_override("font_color", light[i]))
