extends RefCounted
## Late Checkout palette, fonts and Theme for the Confetti Afterparty interface.
## Everything is generated in code so the UI never depends on imported files.

# Warm ivory paper, desaturated petrol teal, brass, coral and a hint of disco cyan.
const IVORY := Color("f3ebdd")
const IVORY_DEEP := Color("e6dac4")
const CARD := Color("fbf6ec")
const PAPER_EDGE := Color("cdbd9f")
const INK := Color("15262b")
const INK_MUTED := Color("4f5853")
const PETROL := Color("23535b")
const PETROL_LIGHT := Color("2f6b74")
const PETROL_DEEP := Color("143840")
const PETROL_INK := Color("0b2228")
const BRASS := Color("c49a4a")
const BRASS_LIGHT := Color("e4c47f")
const BRASS_DEEP := Color("8a6526")
const CORAL := Color("e0563f")
const CORAL_DEEP := Color("b23f2c")
const CYAN := Color("4fe8e2")
const SUNRISE := Color("eea27f")

const FOCUS_LIGHT := CORAL_DEEP
const FOCUS_DARK := CYAN

const FONT_FAMILIES := ["Bahnschrift", "DIN Alternate", "Segoe UI", "Helvetica Neue", "Arial", "Liberation Sans", "sans-serif"]


static func font(weight := 400, tabular := false, spacing := 0) -> Font:
	var system := SystemFont.new()
	system.font_names = PackedStringArray(FONT_FAMILIES)
	system.font_weight = weight
	system.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	system.hinting = TextServer.HINTING_LIGHT
	system.fallbacks = [ThemeDB.fallback_font]
	var variation := FontVariation.new()
	variation.base_font = system
	# Bahnschrift is a variable font: ask for the weight explicitly.
	var ts := TextServerManager.get_primary_interface()
	variation.variation_opentype = {ts.name_to_tag("wght"): weight}
	if tabular:
		variation.opentype_features = {ts.name_to_tag("tnum"): 1}
	if spacing != 0:
		variation.spacing_glyph = spacing
	return variation


static func build() -> Theme:
	var t := Theme.new()
	var body := font(400)
	var semibold := font(600)
	var bold := font(700)
	var numbers := font(650, true)
	var caps := font(650, false, 2)
	t.default_font = body
	t.default_font_size = 18

	# Labels ----------------------------------------------------------------
	t.set_color("font_color", "Label", INK)
	_label(t, "Eyebrow", caps, 14, CORAL_DEEP)
	_label(t, "EyebrowDark", caps, 14, BRASS_LIGHT)
	_label(t, "Display", bold, 52, INK)
	_label(t, "DisplayDark", bold, 68, IVORY)
	_label(t, "Heading", semibold, 30, INK)
	_label(t, "HeadingDark", semibold, 30, IVORY)
	_label(t, "Body", body, 18, INK)
	_label(t, "BodyDark", body, 20, Color(IVORY, 0.92))
	_label(t, "Muted", body, 16, INK_MUTED)
	_label(t, "MutedDark", body, 16, Color(IVORY, 0.78))
	_label(t, "Stat", numbers, 38, INK)
	_label(t, "CardTitle", semibold, 20, INK)
	_label(t, "CardCost", numbers, 21, INK)
	_label(t, "HudLabel", caps, 13, BRASS_LIGHT)
	_label(t, "HudTitle", semibold, 24, IVORY)
	_label(t, "HudNumber", numbers, 34, IVORY)
	_label(t, "HudValue", numbers, 20, IVORY)
	_label(t, "HudBody", body, 17, Color(IVORY, 0.9))
	_label(t, "HudCaption", body, 15, Color(IVORY, 0.78))
	_label(t, "PaperBody", semibold, 18, INK)
	_label(t, "Delta", numbers, 22, BRASS_LIGHT)
	for v in ["HudNumber", "HudValue", "HudTitle", "Delta", "DisplayDark"]:
		t.set_color("font_shadow_color", v, Color(PETROL_INK, 0.55))
		t.set_constant("shadow_offset_y", v, 2)
		t.set_constant("shadow_offset_x", v, 0)

	# Panels ----------------------------------------------------------------
	var paper := _box(IVORY, 4)
	paper.border_color = PAPER_EDGE
	paper.set_border_width_all(1)
	paper.border_width_top = 5
	paper.border_color = PAPER_EDGE
	paper.shadow_color = Color(0, 0, 0, 0.38)
	paper.shadow_size = 22
	paper.shadow_offset = Vector2(0, 10)
	_margins(paper, 36, 30, 36, 30)
	_panel(t, "PaperPanel", paper)

	var hud := _box(Color(PETROL_INK, 0.84), 4)
	hud.border_color = Color(PETROL_LIGHT, 0.9)
	hud.set_border_width_all(1)
	_margins(hud, 16, 11, 16, 12)
	_panel(t, "HudPanel", hud)

	var hud_paper := _box(Color(IVORY, 0.95), 3)
	hud_paper.border_color = BRASS
	hud_paper.border_width_left = 5
	_margins(hud_paper, 16, 10, 16, 11)
	_panel(t, "HudPaper", hud_paper)

	var notice := hud_paper.duplicate()
	notice.border_color = CORAL
	notice.shadow_color = Color(0, 0, 0, 0.3)
	notice.shadow_size = 10
	_panel(t, "NoticePanel", notice)

	var prompt := _box(Color(IVORY, 0.96), 22)
	prompt.border_color = Color(PETROL_INK, 0.35)
	prompt.set_border_width_all(1)
	prompt.shadow_color = Color(0, 0, 0, 0.3)
	prompt.shadow_size = 8
	_margins(prompt, 22, 9, 22, 10)
	_panel(t, "PromptPanel", prompt)

	var print_frame := _box(Color("fbf7ef"), 2)
	print_frame.shadow_color = Color(0, 0, 0, 0.45)
	print_frame.shadow_size = 18
	print_frame.shadow_offset = Vector2(0, 8)
	_margins(print_frame, 14, 14, 14, 12)
	_panel(t, "PrintFrame", print_frame)

	var stat := _box(Color(IVORY_DEEP, 0.7), 3)
	stat.border_color = BRASS
	stat.border_width_top = 3
	_margins(stat, 16, 12, 16, 12)
	_panel(t, "StatPanel", stat)

	var slot := _box(Color(PETROL_DEEP, 0.9), 3)
	slot.border_color = Color(PETROL_LIGHT, 0.8)
	slot.set_border_width_all(1)
	_margins(slot, 4, 4, 4, 4)
	_panel(t, "SlotEmpty", slot)
	var slot_on := slot.duplicate()
	slot_on.bg_color = Color("2a4d4f")
	slot_on.border_color = BRASS_LIGHT
	slot_on.set_border_width_all(2)
	_panel(t, "SlotOwned", slot_on)

	# Buttons ---------------------------------------------------------------
	# Light surfaces (paper cards).
	_button(t, "Button", semibold, 19,
		_box(PETROL, 3), _box(PETROL_LIGHT, 3), _box(PETROL_INK, 3), _box(IVORY_DEEP, 3),
		IVORY, IVORY, IVORY, Color(INK_MUTED, 0.8), FOCUS_LIGHT)
	var ghost := _outline(Color(0, 0, 0, 0), PETROL, 2)
	var ghost_hover := _outline(IVORY_DEEP, PETROL, 2)
	var ghost_pressed := _outline(Color(PETROL, 0.18), PETROL_INK, 2)
	var ghost_disabled := _outline(Color(0, 0, 0, 0), Color(INK_MUTED, 0.4), 2)
	_button(t, "GhostButton", semibold, 19, ghost, ghost_hover, ghost_pressed, ghost_disabled,
		PETROL_DEEP, PETROL_INK, PETROL_INK, Color(INK_MUTED, 0.7), FOCUS_LIGHT)
	# Dark surfaces (title, photos).
	_button(t, "DarkPrimaryButton", semibold, 20,
		_box(IVORY, 3), _box(BRASS_LIGHT, 3), _box(BRASS, 3), _box(Color(IVORY, 0.3), 3),
		PETROL_INK, PETROL_INK, PETROL_INK, Color(IVORY, 0.6), FOCUS_DARK)
	_button(t, "DarkGhostButton", semibold, 20,
		_outline(Color(0, 0, 0, 0), Color(IVORY, 0.7), 2), _outline(Color(IVORY, 0.12), IVORY, 2),
		_outline(Color(IVORY, 0.2), BRASS_LIGHT, 2), _outline(Color(0, 0, 0, 0), Color(IVORY, 0.25), 2),
		IVORY, IVORY, BRASS_LIGHT, Color(IVORY, 0.45), FOCUS_DARK)
	# Upgrade cards.
	var card := _outline(CARD, PAPER_EDGE, 1)
	card.border_width_bottom = 3
	var card_hover := _outline(Color("fffbf3"), PETROL, 1)
	card_hover.border_width_bottom = 3
	card_hover.shadow_color = Color(0, 0, 0, 0.16)
	card_hover.shadow_size = 8
	card_hover.shadow_offset = Vector2(0, 3)
	var card_pressed := _outline(Color("e9f0ec"), PETROL_INK, 2)
	var card_disabled := _outline(Color(IVORY_DEEP, 0.55), Color(PAPER_EDGE, 0.7), 1)
	_button(t, "UpgradeCard", semibold, 18, card, card_hover, card_pressed, card_disabled,
		INK, INK, INK, INK_MUTED, FOCUS_LIGHT)

	# Sliders and toggles ------------------------------------------------------
	var track := _box(Color(PETROL, 0.2), 3)
	_margins(track, 0, 4, 0, 4)
	var filled := _box(PETROL, 3)
	_margins(filled, 0, 4, 0, 4)
	var filled_hi := _box(PETROL_LIGHT, 3)
	_margins(filled_hi, 0, 4, 0, 4)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled_hi)
	t.set_stylebox("focus", "HSlider", focus_box(FOCUS_LIGHT, 8))
	t.set_icon("grabber", "HSlider", _circle(26, BRASS, PETROL_INK, 2.5))
	t.set_icon("grabber_highlight", "HSlider", _circle(26, BRASS_LIGHT, PETROL_INK, 2.5))
	t.set_icon("grabber_disabled", "HSlider", _circle(26, IVORY_DEEP, INK_MUTED, 2.0))
	t.set_constant("center_grabber", "HSlider", 1)

	var flat := StyleBoxEmpty.new()
	_margins(flat, 6, 4, 6, 4)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(state, "CheckButton", flat)
	t.set_stylebox("focus", "CheckButton", focus_box(FOCUS_LIGHT, 6))
	t.set_icon("checked", "CheckButton", _toggle(true, PETROL, IVORY))
	t.set_icon("unchecked", "CheckButton", _toggle(false, Color(PETROL, 0.28), IVORY))
	t.set_icon("checked_disabled", "CheckButton", _toggle(true, Color(PETROL, 0.35), IVORY))
	t.set_icon("unchecked_disabled", "CheckButton", _toggle(false, Color(PETROL, 0.15), IVORY))
	t.set_font("font", "CheckButton", semibold)
	t.set_font_size("font_size", "CheckButton", 18)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "CheckButton", INK)
	t.set_constant("h_separation", "CheckButton", 14)

	t.set_font("normal_font", "RichTextLabel", semibold)
	t.set_font("bold_font", "RichTextLabel", bold)
	t.set_font_size("normal_font_size", "RichTextLabel", 18)
	t.set_font_size("bold_font_size", "RichTextLabel", 18)
	t.set_color("default_color", "RichTextLabel", INK)

	t.set_constant("separation", "VBoxContainer", 10)
	t.set_constant("separation", "HBoxContainer", 12)
	t.set_constant("h_separation", "GridContainer", 16)
	t.set_constant("v_separation", "GridContainer", 16)
	t.set_stylebox("panel", "TooltipPanel", hud)
	t.set_color("font_color", "TooltipLabel", IVORY)
	return t


static func _label(t: Theme, variation: String, f: Font, size: int, color: Color) -> void:
	t.set_type_variation(variation, "Label")
	t.set_font("font", variation, f)
	t.set_font_size("font_size", variation, size)
	t.set_color("font_color", variation, color)


static func _panel(t: Theme, variation: String, box: StyleBox) -> void:
	t.set_type_variation(variation, "PanelContainer")
	t.set_stylebox("panel", variation, box)


static func _button(t: Theme, type: String, f: Font, size: int, normal: StyleBox, hover: StyleBox,
		pressed: StyleBox, disabled: StyleBox, fg: Color, fg_hover: Color, fg_pressed: Color,
		fg_disabled: Color, focus_color: Color) -> void:
	if type != "Button":
		t.set_type_variation(type, "Button")
	for box in [normal, hover, pressed, disabled]:
		if box is StyleBoxFlat and box.content_margin_left < 0:
			_margins(box, 22, 13, 22, 13)
	t.set_stylebox("normal", type, normal)
	t.set_stylebox("hover", type, hover)
	t.set_stylebox("pressed", type, pressed)
	t.set_stylebox("hover_pressed", type, pressed)
	t.set_stylebox("disabled", type, disabled)
	t.set_stylebox("focus", type, focus_box(focus_color, 7))
	t.set_font("font", type, f)
	t.set_font_size("font_size", type, size)
	t.set_color("font_color", type, fg)
	t.set_color("font_focus_color", type, fg)
	t.set_color("font_hover_color", type, fg_hover)
	t.set_color("font_hover_pressed_color", type, fg_pressed)
	t.set_color("font_pressed_color", type, fg_pressed)
	t.set_color("font_disabled_color", type, fg_disabled)
	t.set_constant("h_separation", type, 10)


static func _box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	return box


static func _outline(fill: Color, border: Color, width: int) -> StyleBoxFlat:
	var box := _box(fill, 3)
	box.border_color = border
	box.set_border_width_all(width)
	return box


static func focus_box(color: Color, radius: int) -> StyleBoxFlat:
	# A thick ring outside the control: visible on both paper and petrol.
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = color
	box.set_border_width_all(3)
	box.set_corner_radius_all(radius)
	box.set_expand_margin_all(5)
	box.anti_aliasing = true
	return box


static func _margins(box: StyleBox, l: float, t: float, r: float, b: float) -> void:
	box.content_margin_left = l
	box.content_margin_top = t
	box.content_margin_right = r
	box.content_margin_bottom = b


static func _circle(d: int, fill: Color, ring: Color, ring_width: float) -> ImageTexture:
	var img := Image.create_empty(d, d, false, Image.FORMAT_RGBA8)
	var c := (d - 1) / 2.0
	var r := d / 2.0 - 0.5
	for y in d:
		for x in d:
			var dist := Vector2(x - c, y - c).length()
			var col: Color = fill if dist < r - ring_width else ring
			col.a *= clampf(r - dist + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _toggle(on: bool, track: Color, knob: Color) -> ImageTexture:
	var w := 50
	var h := 28
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var r := h / 2.0
	var knob_c := Vector2(w - r, r) if on else Vector2(r, r)
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var cx := clampf(p.x, r, w - r)
			var d_track := p.distance_to(Vector2(cx, r))
			var a_track := clampf(r - d_track, 0.0, 1.0)
			var col := Color(track, track.a * a_track)
			var d_knob := p.distance_to(knob_c)
			var a_knob := clampf(r - 3.5 - d_knob, 0.0, 1.0)
			if a_knob > 0.0:
				col = col.lerp(Color(knob, 1.0), a_knob)
				col.a = maxf(col.a, a_knob)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func money(n: int) -> String:
	return ("-$" if n < 0 else "$") + count(absi(n))


static func count(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
