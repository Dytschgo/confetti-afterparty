extends RefCounted
## Modern metallic palette, fonts and Theme for the Confetti Afterparty interface.
## Plates and buttons come from the approved artwork via ui_assets.gd; when a texture is
## missing the same theme falls back to flat graphite boxes.

const A := preload("ui_assets.gd")

# Charcoal anodized metal, satin silver, petrol teal and warm ivory (sampled from the art).
const GRAPHITE := Color("2a2c2e")
const GRAPHITE_DEEP := Color("151719")
const STEEL := Color("a7abad")
const STEEL_LIGHT := Color("d6d8d8")
const IVORY := Color("efe4d4")
const INK := Color("1d2022")
const INK_MUTED := Color("4a4f52")
const TEAL := Color("0b7a70")
const TEAL_LIGHT := Color("43d1c1")
const CORAL := Color("ec7448")
const AMBER := Color("f1b23c")
const RED := Color("f05a4a")
const SHADE := Color("0d1416")

const FOCUS := TEAL_LIGHT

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


# -- Plates (slice fractions l, t, r, b; content margins in 1280x720 units) -----------

static func dialog() -> StyleBox:
	return A.plate("dialog_frame", [0.045, 0.135, 0.045, 0.06], [34, 50, 34, 30])


static func button_plate(name: String, modulate := Color.WHITE) -> StyleBox:
	return A.plate(name, [0.075, 0.32, 0.075, 0.32], [34, 9, 34, 10], modulate)


static func build() -> Theme:
	var t := Theme.new()
	var body := font(400)
	var semibold := font(600)
	var bold := font(700)
	var numbers := font(650, true)
	var caps := font(650, false, 2)
	t.default_font = body
	t.default_font_size = 18

	# Labels on dark metal ---------------------------------------------------------
	t.set_color("font_color", "Label", IVORY)
	_label(t, "Eyebrow", caps, 13, TEAL_LIGHT)
	_label(t, "EyebrowDark", caps, 14, TEAL_LIGHT)
	_label(t, "Display", bold, 46, IVORY)
	_label(t, "DisplayDark", bold, 72, IVORY)
	_label(t, "Heading", bold, 34, IVORY)
	_label(t, "HeadingDark", bold, 34, IVORY)
	_label(t, "Body", body, 18, Color(IVORY, 0.92))
	_label(t, "BodyDark", body, 20, Color(IVORY, 0.92))
	_label(t, "Muted", body, 15, STEEL)
	_label(t, "MutedDark", body, 16, Color(IVORY, 0.78))
	_label(t, "Setting", semibold, 19, IVORY)
	_label(t, "CardTitle", semibold, 20, IVORY)
	_label(t, "CardCost", numbers, 20, IVORY)
	# Labels on ivory and silver faces -----------------------------------------------
	_label(t, "InkCaps", caps, 11, INK_MUTED)
	_label(t, "InkValue", numbers, 16, INK)
	_label(t, "InkBody", semibold, 16, INK)
	_label(t, "InkTitle", semibold, 15, INK)
	_label(t, "InkHeading", bold, 20, INK)
	_label(t, "InkDetail", body, 13, INK)
	_label(t, "Readout", numbers, 18, INK)
	_label(t, "Stat", numbers, 26, INK)
	_label(t, "StatCaption", semibold, 12, INK_MUTED)
	_label(t, "PaperBody", semibold, 16, INK)
	# HUD ------------------------------------------------------------------------------
	_label(t, "HudLabel", caps, 12, STEEL_LIGHT)
	_label(t, "HudTab", caps, 13, IVORY)
	_label(t, "HudTitle", semibold, 19, IVORY)
	_label(t, "HudNumber", numbers, 25, IVORY)
	_label(t, "HudValue", numbers, 17, IVORY)
	_label(t, "HudBody", semibold, 16, IVORY)
	_label(t, "HudCaption", semibold, 14, Color(IVORY, 0.92))
	_label(t, "HudKey", bold, 16, IVORY)
	_label(t, "Delta", numbers, 18, IVORY)
	for v in ["HudNumber", "HudValue", "HudTitle", "HudBody", "HudCaption", "HudTab", "HudKey", "Delta", "DisplayDark", "Display", "Heading", "HeadingDark", "CardCost"]:
		t.set_color("font_shadow_color", v, Color(0, 0, 0, 0.6))
		t.set_constant("shadow_offset_y", v, 1)
		t.set_constant("shadow_offset_x", v, 0)
	t.set_stylebox("normal", "Delta", A.plate("delta_chip", [0.16, 0.3, 0.16, 0.3], [16, 3, 16, 4]))

	# Panels ---------------------------------------------------------------------------
	_panel(t, "Dialog", dialog())
	_panel(t, "RoomPlate", A.plate("room_plate", [0.05, 0.3, 0.17, 0.3], [18, 6, 10, 6]))
	_panel(t, "ObjectivePlate", A.plate("objective_plate", [0.12, 0.3, 0.035, 0.3], [40, 10, 14, 10]))
	_panel(t, "CashPlate", A.plate("cash_plate", [0.29, 0.3, 0.07, 0.3], [6, 4, 20, 4]))
	_panel(t, "PendingPlate", A.plate("pending_plate", [0.12, 0.3, 0.05, 0.3], [30, 4, 14, 4]))
	_panel(t, "ToolPlate", A.plate("tool_plate", [0.08, 0.3, 0.08, 0.3], [30, 4, 30, 4]))
	_panel(t, "AlertPlate", A.plate("alert_plate", [0.12, 0.25, 0.08, 0.22], [24, 13, 18, 13]))
	_panel(t, "PromptPlate", A.plate("prompt_plate", [0.27, 0.27, 0.06, 0.27], [62, 9, 18, 9]))
	_panel(t, "KeyCap", A.plate("keycap", [0.24, 0.24, 0.24, 0.24], [8, 3, 8, 4]))
	_panel(t, "StatPlate", A.plate("stat_plate", [0.11, 0.25, 0.11, 0.2], [24, 12, 24, 10]))
	_panel(t, "SlotEmpty", A.plate("slot_empty", [0.2, 0.2, 0.2, 0.2], [8, 8, 8, 8]))
	_panel(t, "SlotOwned", A.plate("slot_owned", [0.2, 0.2, 0.2, 0.2], [8, 8, 8, 8]))
	_panel(t, "ReadoutPlate", A.plate("readout_plate", [0.14, 0.3, 0.14, 0.3], [14, 3, 14, 4]))
	var chip := StyleBoxFlat.new()
	chip.bg_color = Color(GRAPHITE_DEEP, 0.82)
	chip.border_color = Color(STEEL, 0.55)
	chip.set_border_width_all(1)
	chip.set_corner_radius_all(3)
	chip.content_margin_left = 10
	chip.content_margin_right = 10
	chip.content_margin_top = 2
	chip.content_margin_bottom = 3
	_panel(t, "HudChip", chip)
	t.set_stylebox("panel", "TooltipPanel", chip)
	t.set_color("font_color", "TooltipLabel", IVORY)

	# Buttons ----------------------------------------------------------------------------
	var focus := A.plate("button_focus_overlay", [0.075, 0.32, 0.075, 0.32], [0, 0, 0, 0])
	var pressed := button_plate("button_pressed")
	var disabled := button_plate("button_disabled", Color(1, 1, 1, 0.85))
	# Primary: satin ivory face.
	_button(t, "Button", semibold, 19, button_plate("button_primary"), button_plate("button_primary", Color(1.08, 1.08, 1.06)),
		pressed, disabled, focus, INK, INK, IVORY, Color(IVORY, 0.45))
	_button(t, "DarkPrimaryButton", semibold, 20, button_plate("button_primary"), button_plate("button_primary", Color(1.08, 1.08, 1.06)),
		pressed, disabled, focus, INK, INK, IVORY, Color(IVORY, 0.45))
	# Secondary: graphite face.
	for v in ["GhostButton", "DarkGhostButton"]:
		_button(t, v, semibold, 19, button_plate("button_secondary"), button_plate("button_secondary", Color(1.25, 1.25, 1.25)),
			pressed, disabled, focus, IVORY, Color.WHITE, IVORY, Color(IVORY, 0.45))

	# Upgrade rows and the Lobby Vac card.
	var row := A.plate("shop_row", [0.235, 0.2, 0.22, 0.2], [0, 0, 0, 0])
	var row_on := A.plate("shop_row_selected", [0.235, 0.2, 0.22, 0.2], [0, 0, 0, 0])
	var row_down := A.plate("shop_row_selected", [0.235, 0.2, 0.22, 0.2], [0, 0, 0, 0], Color(0.78, 0.84, 0.84))
	var row_off := A.plate("shop_row", [0.235, 0.2, 0.22, 0.2], [0, 0, 0, 0], Color(0.72, 0.72, 0.72, 0.92))
	_button(t, "UpgradeRow", semibold, 16, row, row_on, row_down, row_off, row_on, IVORY, IVORY, IVORY, Color(IVORY, 0.5))
	var card := A.plate("slot_empty", [0.2, 0.2, 0.2, 0.2], [14, 14, 14, 14])
	var card_on := A.plate("slot_owned", [0.2, 0.2, 0.2, 0.2], [14, 14, 14, 14])
	var card_down := A.plate("slot_owned", [0.2, 0.2, 0.2, 0.2], [14, 14, 14, 14], Color(0.8, 0.86, 0.86))
	var card_off := A.plate("slot_empty", [0.2, 0.2, 0.2, 0.2], [14, 14, 14, 14], Color(0.8, 0.8, 0.8, 0.95))
	_button(t, "ToolCard", semibold, 16, card, card_on, card_down, card_off, card_on, IVORY, IVORY, IVORY, Color(IVORY, 0.5))

	# A quiet backing for the room list. The shop artwork has a price
	# inlay across the middle, where the destination and game count go.
	var room := StyleBoxFlat.new()
	room.bg_color = Color("1b2023")
	room.border_color = Color(STEEL, 0.36)
	room.set_border_width_all(1)
	room.set_corner_radius_all(5)
	var room_hover := room.duplicate() as StyleBoxFlat
	room_hover.bg_color = Color("243d3f")
	room_hover.border_color = TEAL_LIGHT
	var room_down := room_hover.duplicate() as StyleBoxFlat
	room_down.bg_color = Color("113334")
	var room_focus := focus_box(FOCUS, 5)
	room_focus.set_expand_margin_all(0)
	room_focus.border_width_left = 6
	_button(t, "RoomChoice", semibold, 19, room, room_hover, room_down, room, room_focus,
		IVORY, IVORY, IVORY, Color(IVORY, 0.5))

	# Menu lists: faint rows, one ivory row for the selection.
	const Quiet := preload("quiet_list.gd")
	var lit := Quiet.row_box(true)
	_button(t, "QuietRow", semibold, 20, Quiet.row_box(false), Quiet.row_box(false, true), Quiet.row_box(true, false, true), Quiet.row_box(false), lit,
		IVORY, IVORY, INK, Color(IVORY, 0.35))
	t.set_color("font_focus_color", "QuietRow", INK)

	# Sliders and toggles ----------------------------------------------------------------
	t.set_stylebox("slider", "HSlider", A.plate("slider_track", [0.06, 0.3, 0.06, 0.3], [0, 10, 0, 10]))
	var fill := A.plate("slider_fill", [0.03, 0.3, 0.03, 0.3], [0, 0, 0, 0], Color.WHITE, [4.0, 5.5, 0.0, 5.5])
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", A.plate("slider_fill", [0.03, 0.3, 0.03, 0.3], [0, 0, 0, 0], Color(1.2, 1.25, 1.25), [4.0, 5.5, 0.0, 5.5]))
	t.set_stylebox("focus", "HSlider", StyleBoxEmpty.new())
	var thumb := A.half("slider_thumb")
	if thumb:
		t.set_icon("grabber", "HSlider", thumb)
		t.set_icon("grabber_highlight", "HSlider", A.half("slider_thumb", Color(1.15, 1.15, 1.12)))
		t.set_icon("grabber_disabled", "HSlider", A.half("slider_thumb", Color(0.6, 0.6, 0.6)))
	t.set_constant("center_grabber", "HSlider", 1)

	var flat := StyleBoxEmpty.new()
	flat.content_margin_left = 4
	flat.content_margin_right = 4
	flat.content_margin_top = 4
	flat.content_margin_bottom = 4
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(state, "CheckButton", flat)
	t.set_stylebox("focus", "CheckButton", focus_box(FOCUS, 15))
	var on := A.half("toggle_on")
	var off := A.half("toggle_off")
	if on and off:
		t.set_icon("checked", "CheckButton", on)
		t.set_icon("unchecked", "CheckButton", off)
		t.set_icon("checked_disabled", "CheckButton", A.half("toggle_on", Color(0.6, 0.6, 0.6)))
		t.set_icon("unchecked_disabled", "CheckButton", A.half("toggle_off", Color(0.6, 0.6, 0.6)))
	t.set_font("font", "CheckButton", semibold)
	t.set_font_size("font_size", "CheckButton", 18)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "CheckButton", IVORY)
	t.set_constant("h_separation", "CheckButton", 14)

	t.set_constant("separation", "VBoxContainer", 10)
	t.set_constant("separation", "HBoxContainer", 12)
	t.set_constant("h_separation", "GridContainer", 16)
	t.set_constant("v_separation", "GridContainer", 16)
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
		pressed: StyleBox, disabled: StyleBox, focus: StyleBox, fg: Color, fg_hover: Color,
		fg_pressed: Color, fg_disabled: Color) -> void:
	if type != "Button":
		t.set_type_variation(type, "Button")
	t.set_stylebox("normal", type, normal)
	t.set_stylebox("hover", type, hover)
	t.set_stylebox("pressed", type, pressed)
	t.set_stylebox("hover_pressed", type, pressed)
	t.set_stylebox("disabled", type, disabled)
	t.set_stylebox("focus", type, focus)
	t.set_font("font", type, f)
	t.set_font_size("font_size", type, size)
	t.set_color("font_color", type, fg)
	t.set_color("font_focus_color", type, fg)
	t.set_color("font_hover_color", type, fg_hover)
	t.set_color("font_hover_pressed_color", type, fg_pressed)
	t.set_color("font_pressed_color", type, fg_pressed)
	t.set_color("font_disabled_color", type, fg_disabled)
	t.set_color("font_outline_color", type, Color(0, 0, 0, 0))
	t.set_constant("h_separation", type, 10)


static func focus_box(color: Color, radius: int) -> StyleBoxFlat:
	# A thin teal reveal ring outside the control, matching the focused-button inlay.
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = color
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	box.set_expand_margin_all(4)
	box.anti_aliasing = true
	return box


## How long a passing notice stays up, everywhere: long enough to read it.
static func notice_seconds(text: String) -> float:
	return clampf(0.8 + text.replace("·", "").split(" ", false).size() * 0.3, 2.5, 6.0)


static func money(n: int) -> String:
	return ("-$" if n < 0 else "$") + count(absi(n))


static func short_count(n: int) -> String:
	# Truncate so an almost-full bag never rounds up to full.
	if n >= 1000000:
		return "%.2fM" % (floorf(n / 10000.0) / 100.0)
	if n >= 10000:
		return "%.1fk" % (floorf(n / 100.0) / 10.0)
	return count(n)


static func count(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
