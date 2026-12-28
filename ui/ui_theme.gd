extends RefCounted
## The Afterglow palette, fonts and Theme for the Confetti Afterparty interface:
## deep teal glass, ice for what is on or owned, amber for what to do next.
## Surfaces come from ui_assets.gd.

const A := preload("ui_assets.gd")

# Dark glass, from the lightest to the darkest.
const GRAPHITE := Color("0a2c34")
const GRAPHITE_DEEP := Color("03141a")
const SHADE := Color("010b10")
# Quiet words and outlines.
const STEEL := Color("9fbdc6")
const STEEL_LIGHT := Color("d3e5e8")
const HINT := Color("7da3ab")
const LINE := Color("649b97")
# Words.
const IVORY := Color("fff4da")
# Words on an amber button, and nothing else.
const INK := Color("1a1204")
const INK_MUTED := Color("9fbdc6")
const TEAL := Color("0a8f84")
const TEAL_LIGHT := Color("69ffe1")
const CORAL := Color("ff8a6a")
const AMBER := Color("ffc146")
const GOLD := Color("ffde85")
const BRASS := Color("d19435")
const RED := Color("ff6a5a")

const FOCUS := TEAL_LIGHT

const FONT_FAMILIES := ["Bahnschrift", "DIN Alternate", "Segoe UI", "Helvetica Neue", "Arial", "Liberation Sans", "sans-serif"]


static var _fonts := {}


## One font per look. Drawn text needs it to stay: its letters go with it.
static func font(weight := 400, tabular := false, spacing := 0) -> Font:
	var look := Vector3i(weight, int(tabular), spacing)
	if not _fonts.has(look):
		_fonts[look] = _font(weight, tabular, spacing)
	return _fonts[look]


## The lettering of the game's own name, for the title and big wins.
static func party() -> Font:
	return _face("party", "res://ui/fonts/Shrikhand-Regular.ttf")


## Carved capitals for the fight: its titles, names and end screens.
static func fight(weight := 600, spacing := 0) -> Font:
	var look := "fight%d/%d" % [weight, spacing]
	if not _fonts.has(look):
		var variation := FontVariation.new()
		variation.base_font = load("res://ui/fonts/Cinzel.ttf")
		variation.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		variation.spacing_glyph = spacing
		_fonts[look] = variation
	return _fonts[look]


## The same capitals with flourishes. For the one great name.
static func fight_ornate() -> Font:
	return _face("ornate", "res://ui/fonts/CinzelDecorative-Bold.ttf")


static func _face(look: String, path: String) -> Font:
	if not _fonts.has(look):
		_fonts[look] = load(path)
	return _fonts[look]


static func _font(weight: int, tabular: bool, spacing: int) -> Font:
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


# -- Plates (content margins in 1280x720 units) ---------------------------------------

static func dialog() -> StyleBox:
	return A.plate("dialog_frame", [0.045, 0.135, 0.045, 0.06], [34, 32, 34, 30])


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

	# Labels ---------------------------------------------------------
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
	# Figures and captions on the small plates ----------------------------------------
	_label(t, "InkCaps", caps, 11, STEEL)
	_label(t, "InkValue", numbers, 16, IVORY)
	_label(t, "InkBody", semibold, 16, IVORY)
	_label(t, "InkTitle", semibold, 15, IVORY)
	_label(t, "InkHeading", bold, 20, IVORY)
	_label(t, "InkDetail", body, 13, STEEL_LIGHT)
	_label(t, "Readout", numbers, 18, IVORY)
	_label(t, "Stat", numbers, 26, IVORY)
	_label(t, "StatCaption", semibold, 12, STEEL)
	_label(t, "PaperBody", semibold, 16, IVORY)
	# HUD ------------------------------------------------------------------------------
	_label(t, "HudLabel", caps, 12, STEEL_LIGHT)
	_label(t, "HudTab", caps, 13, IVORY)
	_label(t, "HudTitle", semibold, 19, IVORY)
	_label(t, "RoomNumber", numbers, 14, TEAL_LIGHT)
	t.set_stylebox("normal", "RoomNumber", A.glass("tab_number", [7, 2, 7, 3]))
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
	_panel(t, "RoomPlate", A.plate("room_plate", [0.05, 0.3, 0.17, 0.3], [16, 6, 8, 6]))
	_panel(t, "ObjectivePlate", A.plate("objective_plate", [0.12, 0.3, 0.035, 0.3], [18, 8, 16, 8]))
	_panel(t, "CashPlate", A.plate("cash_plate", [0.29, 0.3, 0.07, 0.3], [8, 4, 18, 4]))
	_panel(t, "PendingPlate", A.plate("pending_plate", [0.12, 0.3, 0.05, 0.3], [16, 4, 16, 4]))
	_panel(t, "ToolPlate", A.plate("tool_plate", [0.08, 0.3, 0.08, 0.3], [30, 4, 30, 4]))
	_panel(t, "AlertPlate", A.plate("alert_plate", [0.12, 0.25, 0.08, 0.22], [22, 13, 22, 13]))
	_panel(t, "PromptPlate", A.plate("prompt_plate", [0.27, 0.27, 0.06, 0.27], [18, 8, 18, 8]))
	_panel(t, "KeyCap", A.plate("keycap", [0.24, 0.24, 0.24, 0.24], [8, 3, 8, 4]))
	_panel(t, "StatPlate", A.plate("stat_plate", [0.11, 0.25, 0.11, 0.2], [24, 12, 24, 10]))
	_panel(t, "SlotEmpty", A.plate("slot_empty", [0.2, 0.2, 0.2, 0.2], [8, 8, 8, 8]))
	_panel(t, "SlotOwned", A.plate("slot_owned", [0.2, 0.2, 0.2, 0.2], [8, 8, 8, 8]))
	_panel(t, "ReadoutPlate", A.plate("readout_plate", [0.14, 0.3, 0.14, 0.3], [14, 3, 14, 4]))
	var chip := A.glass("tool_plate", [10, 2, 10, 3])
	_panel(t, "HudChip", chip)
	t.set_stylebox("panel", "TooltipPanel", chip)
	t.set_color("font_color", "TooltipLabel", IVORY)

	# Buttons ----------------------------------------------------------------------------
	var focus := button_plate("button_focus_overlay")
	var disabled := button_plate("button_disabled")
	# Primary: lit amber, the one thing to do next.
	for v in ["Button", "DarkPrimaryButton"]:
		_button(t, v, semibold, 19 if v == "Button" else 20, button_plate("button_primary"), button_plate("button_primary_hover"),
			button_plate("button_primary_down"), disabled, focus, INK, INK, INK, Color(STEEL, 0.75))
	# Secondary: quiet glass.
	for v in ["GhostButton", "DarkGhostButton"]:
		_button(t, v, semibold, 19, button_plate("button_secondary"), button_plate("button_secondary_hover"),
			button_plate("button_pressed"), disabled, focus, IVORY, Color.WHITE, TEAL_LIGHT, Color(STEEL, 0.6))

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

	# The room list: the same rows, taller, with a place for the game count.
	_button(t, "RoomChoice", semibold, 19, A.glass("shop_row"), A.glass("button_secondary_hover"), A.glass("button_pressed"), A.glass("shop_row"),
		A.glass("shop_row_selected"), IVORY, IVORY, IVORY, Color(IVORY, 0.5))

	# Menu lists: faint rows, one lit row for the selection.
	const Quiet := preload("quiet_list.gd")
	var lit := Quiet.row_box(true)
	_button(t, "QuietRow", semibold, 20, Quiet.row_box(false), Quiet.row_box(false, true), Quiet.row_box(true, false, true), Quiet.row_box(false), lit,
		IVORY, IVORY, TEAL_LIGHT, Color(IVORY, 0.35))
	t.set_color("font_focus_color", "QuietRow", Color.WHITE)

	t.set_stylebox("background", "ProgressBar", A.glass("progress_track", [0, 0, 0, 0]))
	t.set_stylebox("fill", "ProgressBar", A.glass("progress_fill", [0, 0, 0, 0]))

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
	t.set_stylebox("focus", "CheckButton", focus_box(FOCUS, 17))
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
	# A thin ice ring outside the control.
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
