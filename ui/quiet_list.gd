extends RefCounted
## The quiet list shared by the shop and every menu: faint rows on dark metal,
## one ivory row for the selection, and small dark chips.
const P := preload("ui_theme.gd")
const EDGE := 6


static func row_box(on: bool, hover := false, down := false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = P.IVORY if on else Color(1, 1, 1, 0.12 if hover else 0.05)
	if down:
		box.bg_color = Color("cfc4b3")
	box.border_color = P.TEAL
	box.border_width_left = EDGE if on or down else 0
	box.set_corner_radius_all(5)
	box.anti_aliasing = true
	box.content_margin_left = 22
	box.content_margin_right = 18
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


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
				and not button.disabled and not button.has_focus():
			button.grab_focus())
	button.focus_entered.connect(button.add_theme_color_override.bind("font_hover_color", P.INK))
	button.focus_exited.connect(button.remove_theme_color_override.bind("font_hover_color"))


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
	# The frame's own left edge runs off the screen, so the card reads as
	# part of it.
	panel.add_theme_stylebox_override("panel", P.A.plate("dialog_frame", [0.045, 0.135, 0.045, 0.06],
			[40, 64, 44, 34], Color.WHITE, [-24.0, 0.0, 0.0, 0.0]))
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_right = width
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	panel.add_child(body)
	return body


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


## Labels inside a row turn dark while the row is ivory.
static func ink_with_focus(button: Button, labels: Array[Label]) -> void:
	var light: Array[Color] = []
	for label in labels:
		light.append(label.get_theme_color("font_color"))
	button.focus_entered.connect(func() -> void:
		for label in labels:
			label.add_theme_color_override("font_color", P.INK)
			label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT))
	button.focus_exited.connect(func() -> void:
		for i in labels.size():
			labels[i].add_theme_color_override("font_color", light[i])
			labels[i].remove_theme_color_override("font_shadow_color"))
