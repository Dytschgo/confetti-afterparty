extends CanvasLayer
## The Proprietor fight, in the hotel's own quiet style: dark plates, ivory text,
## one key cap for each thing Nick can press.
## - Top left: health over stamina.
## - Bottom left: the tonic, the selected Ultra and the next one.
## - Bottom centre: the boss, with a mark where the second phase starts, poise
##   below and the damage just dealt. What to press shows above, only while new.
## - Bottom right: the Curtain Call's tickets.
## The middle of the screen stays free for the fight. The full list of controls
## is in the pause menu.

signal menu_action(action: StringName)
signal setting_changed(id: String, value: Variant)

const ThemeKit = preload("res://ui/ui_theme.gd")
const Menus = preload("res://ui/campaign_menus.gd")
const Quiet = preload("res://ui/quiet_list.gd")

const Skills = preload("res://game/campaign/skill_registry.gd")
const UltraManager = preload("res://game/factory/boss/boss_ultra_manager.gd")
const Book = preload("res://game/factory/boss/boss_book.gd")
const BOSS_NAME := "THE PROPRIETOR"
const BOSS_SUBTITLE := "Master of the Confetti Works"
const HEALTH := Color("e2473d")
const DARK := Color(0.05, 0.08, 0.09, 0.84)
## The layout, in 1280x720 units.
const EDGE := 24.0
const BLOCK_TALL := 60.0
const PROMPT_TALL := 44.0
## Wide enough for a key cap beside the icon.
const ULTRA_WELL := Vector2(84, 60)
const NEXT_WELL := Vector2(68, 48)
const AMMO_WIDE := 244.0
const BOSS_WIDE := 600.0
const BOSS_TALL := 60.0
const HEALTH_WIDE := 316.0
const CAPTION_WIDE := 510.0
const CAPTION_SIZE := 18
const MENU_WIDE := 420.0
## The usual control layout, for hint_text(). The pause menu opens the real one.
const HINTS := [
	[["WASD", "Move"], ["Mouse", "Camera"], ["Tab / MMB", "Lock on or free camera"]],
	[["LMB", "Attack"], ["Hold LMB", "Strong attack"], ["V", "Gun or blade"], ["RMB + LMB", "Aim and shoot"], ["Q", "Rift Tear"], ["R", "Reload"]],
	[["Shift", "Tap Roll / Hold Sprint"], ["Space", "Jump"], ["F", "Sun Tonic"], ["E", "Riposte"]],
	[["Ctrl / Alt", "Roll"], ["X / C", "GIGA ULTRA / Next"]],
]
## The first line of the opening lesson follows the lock: see prompt().
const LESSON := [["LMB", "Attack"], ["Ctrl", "Roll"], ["F", "Heal"]]
const Advice = preload("res://game/factory/boss/boss_advice.gd")
const CLEANER := "Cleaner"
const Options = preload("res://game/options.gd")
const Controls = preload("res://game/controls.gd")
const SettingsPanel = preload("res://ui/settings_panel.gd")

class HudCanvas extends Control:
	var painter: Callable
	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)

var _ultra_manager: UltraManager
var reduced_motion := false:
	set(value):
		reduced_motion = value
		if is_instance_valid(_ultra_manager):
			_ultra_manager.impact_reduced_motion = value

## Captions are drawn only while this is on (campaign subtitle setting).
var subtitles_enabled := true

## What the last frame drew: plate name to rectangle, and any text that ran out
## of its plate. The fit check reads both.
var painted := {}
var cut_text := PackedStringArray()

var _medium := ThemeKit.font(500)
var _bold := ThemeKit.font(600, true)
var _strong := ThemeKit.font(700)
var _back := Quiet.chip_box(Color(ThemeKit.SHADE, 0.78), Color.TRANSPARENT, 0)
var _cap := Quiet.chip_box(ThemeKit.IVORY, Color.TRANSPARENT, 0)
var _name_time := 0.0
var _dealt := 0.0
## 1 the moment the lock closes or opens, then fading.
var _lock_change := 0.0
var _dealt_time := 0.0
var _gun_time := 0.0
var _gun_out := 0.0
var _canvas: HudCanvas
var _vignette: TextureRect
var _banner: Control
var _banner_title: Label
var _banner_sub: Label
var _banner_time := 0.0
## 1 the moment an empty stamina bar lets him act again, then fading.
var _wind_back := 0.0
var _banner_length := 0.0
var _menu_root: Control
var _settings := Menus.new()
var _menu_title: Label
var _menu_body: Label
## The defeat card only: the last blow, and what would have helped.
var _menu_blow: Label
var _menu_advice: Label
var _menu_buttons: VBoxContainer
var _menu_kind: StringName = &""

var _view := {}
var _hp_ratio := 1.0
var _hp_trail := 1.0
var _hp_hold := 0.0
var _boss_ratio := 1.0
var _boss_trail := 1.0
var _boss_hold := 0.0
var _hurt := 0.0
var _hit := 0.0
var _bloom := 0.0
var _spread := 0.0
var _critical := false
var _heavy := false
var _speaker := ""
var _caption := ""
var _time := 0.0
var _hud_visible := true

func _ready() -> void:
	layer = 20
	var root := Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# BossScene adds the manager first. Standalone HUD previews omit it.
	_ultra_manager = get_node_or_null("../BossUltraManager") as UltraManager
	if _ultra_manager != null:
		_ultra_manager.impact_reduced_motion = reduced_motion
		_ultra_manager.build_impact_overlay(root)
	_vignette = TextureRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.texture = _radial_texture(Color(0.70, 0.02, 0.08, 0.0), Color(0.70, 0.02, 0.08, 0.80))
	_vignette.modulate = Color(1, 1, 1, 0)
	root.add_child(_vignette)
	_canvas = HudCanvas.new()
	_canvas.name = "HudCanvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.painter = _paint
	root.add_child(_canvas)
	_build_banner(root)
	_build_menu(root)

# --- public API -------------------------------------------------------------

var _freed := 0
var _freed_left := 0.0

func update_view(view: Dictionary, delta: float) -> void:
	# Name an Ultra when it is first shown and after each switch.
	_name_time = maxf(0.0, _name_time - delta)
	_dealt_time = maxf(0.0, _dealt_time - delta)
	if _dealt_time <= 0.0:
		_dealt = 0.0
	if view.get("ultra_id") != _view.get("ultra_id"):
		_name_time = 1.4
	if bool(view.get("locked_on", false)) != bool(_view.get("locked_on", false)):
		_lock_change = 1.0
	_lock_change = maxf(0.0, _lock_change - delta * 2.2)
	# Paper that a blade hit has freed since the last frame.
	var more := int(view.get("spare", 0)) - int(_view.get("spare", 0))
	_freed_left = maxf(0.0, _freed_left - delta)
	if more > 0 and not _view.is_empty():
		_freed = more + (_freed if _freed_left > 0.0 else 0)
		_freed_left = 1.6
	_view = view
	_time += delta
	# The ammunition steps aside while the sword does the work.
	_gun_time = 0.25 if bool(view.get("shooting", true)) else maxf(0.0, _gun_time - delta)
	_gun_out = move_toward(_gun_out, 1.0 if _gun_time > 0.0 else 0.0, delta * 5.0)
	var hp_max := maxf(1.0, float(view.get("player_max_hp", 100.0)))
	var boss_max := maxf(1.0, float(view.get("boss_max_hp", 1200.0)))
	_hp_ratio = clampf(float(view.get("player_hp", hp_max)) / hp_max, 0.0, 1.0)
	_boss_ratio = clampf(float(view.get("boss_hp", boss_max)) / boss_max, 0.0, 1.0)
	_hp_trail = _drain(_hp_trail, _hp_ratio, delta, true)
	_boss_trail = _drain(_boss_trail, _boss_ratio, delta, false)
	_hurt = maxf(0.0, _hurt - delta * 1.8)
	_wind_back = maxf(0.0, _wind_back - delta * 7.0)
	_hit = maxf(0.0, _hit - delta * (4.0 if _heavy else 8.8))
	_bloom *= exp(-15.0 * delta)
	_spread = lerpf(_spread, 1.0 if bool(view.get("sprinting", false)) else 0.0, 1.0 - exp(-12.0 * delta))
	_vignette.modulate = Color(1, 1, 1, _hurt)
	if _banner_length > 0.0:
		_banner_time += delta
		var k := _banner_time / _banner_length
		var alpha := clampf(minf(k * 5.0, (1.0 - k) * 3.0), 0.0, 1.0)
		_banner.modulate = Color(1, 1, 1, alpha)
		_banner.visible = k < 1.0
		if k >= 1.0:
			_banner_length = 0.0
	_canvas.queue_redraw()

func flash_damage(amount: float) -> void:
	_hurt = clampf(_hurt + 0.18 + amount * 0.008, 0.0, 0.45)

func flash_shot(heavy: bool) -> void:
	_bloom = 1.65 if heavy else 1.0

func flash_hit(critical: bool, heavy: bool) -> void:
	_hit = 1.0
	_critical = critical
	_heavy = heavy

## Damage adds up beside the boss's name while the blows keep coming.
func count_damage(amount: float) -> void:
	_dealt += amount
	_dealt_time = 2.2

func show_subtitle(speaker: String, line: String) -> void:
	_speaker = speaker
	_caption = line

static func hint_text() -> String:
	var rows := PackedStringArray()
	for row: Array in HINTS:
		var parts := PackedStringArray()
		for h: Array in row:
			parts.append("%s %s" % [h[0], h[1]])
		rows.append(" · ".join(parts))
	return "\n".join(rows)

func reset_feedback() -> void:
	_hit = 0.0
	_bloom = 0.0
	_spread = 0.0
	_hurt = 0.0
	_vignette.modulate.a = 0.0
	_hp_trail = 1.0
	_boss_trail = 1.0
	_dealt = 0.0
	_dealt_time = 0.0
	show_subtitle("", "")

## A fight that begins at the second half shows his bar as it is, not draining.
func start_boss_at(ratio: float) -> void:
	_boss_ratio = ratio
	_boss_trail = ratio

func set_hud_visible(on: bool) -> void:
	_hud_visible = on
	_canvas.visible = on

func show_banner(title: String, subtitle: String, seconds: float, color := ThemeKit.IVORY) -> void:
	_banner_title.text = title
	_banner_sub.text = subtitle
	_banner_sub.visible = not subtitle.is_empty()
	_banner_title.add_theme_color_override("font_color", color)
	_place_banner(0.60, 46)
	_banner_time = 0.0
	_banner_length = seconds
	_banner.visible = true
	_banner.modulate = Color(1, 1, 1, 0)

## The last words of a fight, alone in the middle of the screen.
func show_end(title: String, won: bool, seconds: float) -> void:
	show_banner(title, "", seconds, ThemeKit.AMBER if won else Color("c23a32"))
	# After a win Nick, the morning and the mask are the picture: stand above it.
	_place_banner(0.10 if won else 0.40, 68)

func show_second_try() -> void:
	show_banner("SECOND TRY", "", 1.8, ThemeKit.AMBER)
	# Above Nick, who is getting up, and below the face that waits for him.
	_place_banner(0.42, 34)

func _place_banner(top: float, pixels: int) -> void:
	_banner_title.add_theme_font_size_override("font_size", pixels)
	for part: Control in _banner.get_children():
		part.anchor_top = top
		part.anchor_bottom = top + (0.15 if pixels < 60 else 0.2)

func banner_text() -> String:
	return _banner_title.text if _banner.visible else ""

func show_intro(seconds := 3.4) -> void:
	show_banner(BOSS_NAME, "", seconds)

func clear_banner() -> void:
	_banner_length = 0.0
	_banner_time = 0.0
	if _banner != null:
		_banner.visible = false

func show_phase_two(refilled := false) -> void:
	show_banner(BOSS_SUBTITLE.to_upper(), "Sun Tonics refilled" if refilled else "", 1.7, ThemeKit.AMBER)
	# Low and small: the transformation is the thing to look at.
	_place_banner(0.64, 34)

## Kept for the way back from the settings.
var _half_offered := false
## The hall the player came from. Empty outside a campaign.
var last_hall := ""
var from_works := false

## The ways out of the fight, the same in the pause menu and after a loss.
func _ways_out() -> Array:
	var ways := []
	if from_works:
		ways.append(["Go to Confetti Works", &"works"])
	ways.append(["Go to Lobby", &"lobby"])
	if last_hall:
		ways.append(["Go to " + last_hall, &"hall"])
	return ways

func show_pause(half := _half_offered) -> void:
	_half_offered = half
	var rows := [["Resume", &"resume"], ["Restart fight", &"restart"]] + _ways_out() + [["Settings", &"settings"], ["Controls", &"controls"],
			["Main menu", &"title"], ["Quit game", &"quit"]]
	if half:
		rows.insert(2, ["Start at the second half", &"half"])
	_open_menu(&"pause", "The Proprietor", "", ThemeKit.IVORY, rows)

func show_victory(summary: Dictionary, crown := false) -> void:
	clear_banner()
	var body := Book.words(summary) + "\nTonics %d  ·  Ripostes %d  ·  Confetti %s" % [
		int(summary.get("flasks_used", 0)), int(summary.get("ripostes", 0)),
		ThemeKit.count(int(summary.get("confetti_spent", 0)))]
	if crown:
		body += "\n\nThe Proprietor's Crown is yours. It hangs above Lost & Found in the Lobby."
	_open_menu(&"victory", "Proprietor vanquished", body, ThemeKit.IVORY,
		[["Go to Lobby", &"continue"], ["Fight the whole fight" if summary.get("half", false) else "Fight again", &"fight_again"]])

func show_defeat(summary: Dictionary, half := false) -> void:
	clear_banner()
	var body := "The Proprietor had %d%% health remaining." % int(ceil(float(summary.get("boss_hp_ratio", 1.0)) * 100.0))
	var blow: Dictionary = summary.get("last_blow", {})
	_menu_blow.text = Advice.title(blow)
	_menu_advice.text = Advice.words(blow, summary.get("hits", {}))
	if int(summary.get("shots_won", 0)) > 0:
		body += "\nThe next try has %d more shots: %d." % [summary.shots_won, summary.shots_next]
	var rows := [["Try again", &"retry"]]
	if half:
		body += "\nYou may start where his wings open. A win from there counts, and is marked as one."
		rows = [["Try again", &"retry"], ["Start at the second half", &"half"]]
		if summary.get("half", false):
			# Whatever he just did comes first.
			rows = [["Second half again", &"half"], ["Whole fight", &"retry"]]
	_open_menu(&"defeat", "Swept away", body, ThemeKit.IVORY, rows + _ways_out())

## The hotel's own settings card, over the fight's pause menu.
func open_settings(settings: Dictionary, page := "") -> void:
	if not page.is_empty():
		SettingsPanel.once = page
	_menu_root.hide()
	_settings.open_works_settings(settings)

func _settings_action(id: String, value: Variant) -> void:
	if id in ["back", "resume"]:
		_settings.close_menu()
		show_pause()
	else:
		setting_changed.emit(id, value)

func hide_menu() -> void:
	_settings.close_menu()
	_menu_kind = &""
	_menu_root.visible = false
	_banner.visible = _banner_time < _banner_length
	if _canvas != null:
		_canvas.queue_redraw()

func menu_open() -> bool:
	return _menu_kind != &""

func menu_kind() -> StringName:
	return _menu_kind

func press(action: StringName) -> void:
	menu_action.emit(action)

# --- internals ------------------------------------------------------------------

func _drain(trail: float, value: float, delta: float, is_player: bool) -> float:
	if value >= trail:
		if is_player:
			_hp_hold = 0.0
		else:
			_boss_hold = 0.0
		return value
	var hold := _hp_hold if is_player else _boss_hold
	hold += delta
	if is_player:
		_hp_hold = hold
	else:
		_boss_hold = hold
	if hold < 0.55:
		return trail
	return move_toward(trail, value, delta * 0.48)

func _radial_texture(inner: Color, outer: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.58, 1.0])
	g.colors = PackedColorArray([inner, inner, outer])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	return tex

func _horizontal_feather(center_col: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.16, 0.84, 1.0])
	var clear := Color(center_col.r, center_col.g, center_col.b, 0.0)
	g.colors = PackedColorArray([clear, center_col, center_col, clear])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 4
	return tex

func _banner_label(box: Control, size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", ThemeKit.font(600, false, 3 if size > 30 else 0))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)
	return label

## The title card stands low, so the boss's entrance stays in view.
func _build_banner(root: Control) -> void:
	_banner = Control.new()
	_banner.name = "Banner"
	_banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	root.add_child(_banner)
	var back := TextureRect.new()
	back.anchor_right = 1.0
	back.anchor_top = 0.60
	back.anchor_bottom = 0.75
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_SCALE
	back.texture = _horizontal_feather(Color(ThemeKit.SHADE, 0.78))
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(back)
	var box := VBoxContainer.new()
	box.anchor_right = 1.0
	box.anchor_top = 0.60
	box.anchor_bottom = 0.75
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(box)
	_banner_title = _banner_label(box, 46, ThemeKit.IVORY)
	_banner_sub = _banner_label(box, 20, ThemeKit.IVORY)

func _build_menu(root: Control) -> void:
	# The same menu on the left edge as everywhere else in the hotel.
	_menu_root = Control.new()
	_menu_root.name = "Menu"
	_menu_root.theme = ThemeKit.build()
	_menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_root.visible = false
	root.add_child(_menu_root)
	root.add_child(_settings)
	_settings.action.connect(_settings_action)
	var box := Quiet.dock(_menu_root, MENU_WIDE)
	_menu_title = _menu_label(box, "Heading")
	_menu_blow = _menu_label(box, "CardTitle")
	_menu_advice = _menu_label(box, "BodyDark")
	_menu_body = _menu_label(box, "MutedDark")
	_menu_buttons = VBoxContainer.new()
	_menu_buttons.add_theme_constant_override("separation", 5)
	box.add_child(_menu_buttons)

func _menu_label(parent: Control, style: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = style
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _open_menu(kind: StringName, title: String, body: String, color: Color, buttons: Array) -> void:
	_menu_kind = kind
	_menu_title.text = title
	_menu_title.add_theme_color_override("font_color", color)
	_menu_body.text = body
	_menu_body.visible = not body.is_empty()
	for label: Label in [_menu_blow, _menu_advice]:
		label.visible = kind == &"defeat" and not label.text.is_empty()
	for child in _menu_buttons.get_children():
		_menu_buttons.remove_child(child)
		child.queue_free()
	var first: Button = null
	for entry: Array in buttons:
		var b := Quiet.row(String(entry[1]).to_pascal_case() + "Button", String(entry[0]))
		var action: StringName = entry[1]
		b.custom_minimum_size.y = 40 if kind == &"defeat" else 44
		b.pressed.connect(press.bind(action))
		_menu_buttons.add_child(b)
		if first == null:
			first = b
	_menu_root.visible = true
	_banner.visible = false
	if _canvas != null:
		_canvas.queue_redraw()
	if first != null and is_inside_tree():
		call_deferred("_focus_button", first)

func _focus_button(btn: Button) -> void:
	if is_instance_valid(btn) and btn.is_inside_tree():
		btn.grab_focus()

# --- painting ------------------------------------------------------------------

func _paint(c: Control) -> void:
	painted.clear()
	cut_text.clear()
	if not _hud_visible:
		return
	var size := c.size
	if subtitles_enabled and not _caption.is_empty() and _menu_kind != &"pause":
		_paint_subtitle(c, size)
	# A menu has the screen to itself.
	if menu_open() or String(_view.get("state", "")) == "victory":
		return
	if not reduced_motion and float(_view.get("dash", 0.0)) > 0.0:
		_paint_dash(c, size, float(_view["dash"]))
	if bool(_view.get("boss_visible", true)):
		_paint_boss(c, size)
	_paint_player(c, size)
	_paint_weapon(c, size)
	_paint_ultra(c, size)
	if bool(_view.get("paused", false)) or _view.get("state") == "defeat":
		return
	_paint_prompt(c, size)
	_paint_crosshair(c, size)
	_paint_core(c)
	_paint_away(c, size)

## What to press now, as [key, words] pairs. One thing at a time: the opening
## for a riposte. How to answer an attack is for the player to read off him.
static func prompt(view: Dictionary) -> Array:
	if view.get("state") == "intro" and view.get("attempts", 1) == 1:
		return [["Tab", "Free camera" if view.get("locked_on", true) else "Lock on"]] + LESSON
	if view.get("state") != "fight":
		return []
	if view.get("paper_out", false) and view.get("form_gun", false):
		return [["", "Out of paper"], ["V", "Take the blade"]]
	if view.get("paper_out", false) and (view.get("aiming", false) or view.get("paper_short", false)):
		return [["", "Out of paper"], ["LMB", "Strike with the blade"]] if not view.get("aiming", false) else [["", "Out of paper"], ["", "Stop aiming to use the blade"]]
	if view.get("paper_short", false):
		return [["", "Not enough paper for the Rift Tear"]]
	if view.get("teach_switch", false):
		return [["V", "Turn it into a gun"]]
	return []

func _paint_prompt(c: Control, size: Vector2) -> void:
	var pairs := prompt(_view)
	if pairs.is_empty():
		return
	var px := roundi(18 * Options.text)
	var width := 28.0
	for pair: Array in pairs:
		width += _wide(_bold, pair[1], px) + (_key_width(pair[0]) + 10.0 if pair[0] else 0.0)
	# Never wider than his plate below it: the edges line up.
	var gap := clampf((BOSS_WIDE - width) / maxf(pairs.size() - 1, 1.0), 12.0, 22.0)
	width += gap * (pairs.size() - 1)
	var plate := Rect2(((size.x - width) * 0.5), size.y - EDGE - BOSS_TALL - 8.0 - PROMPT_TALL, width, PROMPT_TALL)
	_plate(c, "prompt", plate)
	var x := plate.position.x + 14.0
	for pair: Array in pairs:
		if pair[0]:
			x += _key(c, Vector2(x, plate.get_center().y - 12.0), pair[0], true) + 10.0
		x += _say(c, plate, x, plate.get_center().y, pair[1], px, ThemeKit.IVORY) + gap

## Everything above this line is free for the arena and for captions.
func _floor_line(size: Vector2) -> float:
	return size.y - EDGE - BOSS_TALL - 8.0 - PROMPT_TALL - 8.0

func _caption_px() -> int:
	return roundi(CAPTION_SIZE * Options.text)

func _caption_block() -> TextParagraph:
	var block := TextParagraph.new()
	block.add_string(_caption, _medium, _caption_px())
	block.width = minf(CAPTION_WIDE * Options.text, ceilf(_wide(_medium, _caption, _caption_px())) + 2.0)
	return block

## The same caption plate as in the hotel.
func _paint_subtitle(c: Control, size: Vector2) -> void:
	var block := _caption_block()
	var words := block.get_size()
	var tag := _wide(_strong, _speaker, _caption_px())
	var inner := tag + 9.0 + block.width
	var tall := ceilf(words.y) + 14.0
	var left := MENU_WIDE if menu_open() else 0.0
	var plate := Rect2(left + (size.x - left - inner - 24.0) * 0.5, _floor_line(size) - tall + (PROMPT_TALL + 8.0 if prompt(_view).is_empty() else 0.0), inner + 24.0, tall)
	_plate(c, "caption", plate)
	var ours := _speaker == CLEANER
	_say(c, plate, plate.position.x + 12.0, plate.get_center().y, _speaker, _caption_px(),
			ThemeKit.TEAL_LIGHT if ours else ThemeKit.AMBER, _strong)
	block.draw(c.get_canvas_item(), Vector2(plate.position.x + 21.0 + tag, plate.position.y + 7.0).round(), ThemeKit.IVORY)

func _paint_dash(c: Control, size: Vector2, remaining: float) -> void:
	var alpha := smoothstep(0.0, 0.6, remaining) * 0.42
	for side: float in [-1.0, 1.0]:
		for i in 8:
			var phase := fposmod(1.0 - remaining + float(i) * 0.381, 1.0)
			var ray := Vector2(side * size.x * 0.5, (float(i) - 3.5) * size.y * 0.12)
			var tip := size * 0.5 + ray * (0.93 + 0.10 * phase)
			var tail := tip - ray * (0.05 + 0.065 * phase)
			c.draw_line(tail, tip, Color(ThemeKit.IVORY, alpha * (1.0 - phase * 0.6)), 1.0 + phase * 1.4, true)

# -- the few parts everything is made of --

## A dark plate. `painted` remembers it, so the fit check can see drawn parts.
func _plate(c: Control, id: String, rect: Rect2, line := Color.TRANSPARENT) -> void:
	painted[id] = rect
	_back.border_color = line
	_back.set_border_width_all(2 if line.a > 0.0 else 0)
	c.draw_style_box(_back, rect)

func _wide(font: Font, text: String, px: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

## Text centred on a line at `mid`. Returns its width.
func _say(c: Control, inside: Rect2, x: float, mid: float, text: String, px: int, color: Color, font: Font = null) -> float:
	if font == null:
		font = _bold
	var wide := _wide(font, text, px)
	var baseline := mid + (font.get_ascent(px) - font.get_descent(px)) * 0.5
	c.draw_string(font, Vector2(x, baseline).round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	if not inside.grow_individual(-4, 0, -4, 0).encloses(Rect2(x, mid - px * 0.5, wide, px)):
		cut_text.append(text)
	return wide

## The D-pad as an arrow: "Pad right" would hide the skill beside it.
func _short(key: String) -> String:
	key = Controls.token(key)
	return {"Pad up": "↑", "Pad down": "↓", "Pad left": "←", "Pad right": "→"}.get(key, key)

func _key_width(key: String) -> float:
	key = _short(key)
	return maxf(24.0, ceilf(_wide(_strong, key, 14)) + 14.0)

## A key cap: ivory when pressing it does something, dark when it does not.
func _key(c: Control, at: Vector2, key: String, live: bool) -> float:
	var cap := Rect2(at.round(), Vector2(_key_width(key), 24.0))
	key = _short(key)
	_cap.bg_color = ThemeKit.IVORY if live else Color(ThemeKit.GRAPHITE, 0.95)
	c.draw_style_box(_cap, cap)
	_say(c, cap, cap.position.x + (cap.size.x - _wide(_strong, key, 14)) * 0.5, cap.get_center().y, key, 14,
			ThemeKit.INK if live else ThemeKit.STEEL, _strong)
	return cap.size.x

func _bar(c: Control, rect: Rect2, ratio: float, trail: float, fill: Color) -> void:
	c.draw_rect(rect, Color(1, 1, 1, 0.12))
	if trail > ratio:
		c.draw_rect(Rect2(rect.position, Vector2(rect.size.x * trail, rect.size.y)), Color(ThemeKit.IVORY, 0.7))
	if ratio > 0.0:
		c.draw_rect(Rect2(rect.position, Vector2(rect.size.x * ratio, rect.size.y)), fill)

func _pulse(speed: float, low: float) -> float:
	return 1.0 if reduced_motion else lerpf(low, 1.0, 0.5 + 0.5 * sin(_time * speed))

# -- bottom centre: the boss --

func _paint_boss(c: Control, size: Vector2) -> void:
	var plate := Rect2((size.x - BOSS_WIDE) * 0.5, size.y - EDGE - BOSS_TALL, BOSS_WIDE, BOSS_TALL)
	_plate(c, "boss", plate)
	var staggered := bool(_view.get("staggered", false))
	var name_end := plate.position.x + 14.0 + _say(c, plate, plate.position.x + 14.0, plate.position.y + 15.0, "The Proprietor", 18, ThemeKit.IVORY)
	if _view.has("locked_on") and _view.get("state") != "defeat":
		_paint_lock_state(c, plate, name_end + 20.0, plate.position.y + 15.0)
	if _dealt >= 1.0:
		var sum := "Hit  %d" % roundi(_dealt)
		_say(c, plate, plate.end.x - 14.0 - _wide(_bold, sum, 18), plate.position.y + 15.0, sum, 18,
				Color(ThemeKit.IVORY, clampf(_dealt_time * 2.0, 0.0, 1.0)))
	var bar := Rect2(plate.position + Vector2(14, 28), Vector2(BOSS_WIDE - 28.0, 10.0))
	_bar(c, bar, _boss_ratio, _boss_trail, HEALTH)
	# Where he changes.
	if int(_view.get("phase", 1)) < 2:
		c.draw_rect(Rect2(bar.position.x + bar.size.x * float(_view.get("phase_at", 0.5)) - 1.0, bar.position.y, 2.0, bar.size.y), ThemeKit.IVORY)
	var poise := float(_view.get("poise", 100.0)) / maxf(1.0, float(_view.get("poise_max", 100.0)))
	if staggered:
		poise = float(_view.get("stagger_left", 0.0))
	# Named on the plate: nobody guessed what the thin amber line measured.
	var row := bar.position + Vector2(0, 20)
	var word := "Staggered" if staggered else "Stagger"
	_say(c, plate, row.x, row.y, word, 13, ThemeKit.AMBER)
	var from := _wide(_bold, "Staggered", 13) + 10.0
	_bar(c, Rect2(row + Vector2(from, -3), Vector2(bar.size.x - from, 6.0)), clampf(poise, 0.0, 1.0), 0.0, ThemeKit.AMBER)

## Whether the camera holds him, on his own plate, and the key when it does not.
func _paint_lock_state(c: Control, plate: Rect2, x: float, mid: float) -> void:
	if bool(_view["locked_on"]):
		var tint := ThemeKit.TEAL_LIGHT.lerp(ThemeKit.IVORY, _lock_change)
		_brackets(c, Vector2(x + 7.0, mid), 7.0, 4.0, tint, 2.0)
		c.draw_circle(Vector2(x + 7.0, mid), 2.0, tint, true, -1.0, true)
		_say(c, plate, x + 22.0, mid, "Locked on", 16, tint)
	elif _view.has("boss_away"):
		# The arrow at the edge of the screen shows the key.
		_brackets(c, Vector2(x + 7.0, mid), 7.0, 4.0, ThemeKit.STEEL_LIGHT, 2.0)
	else:
		x += _key(c, Vector2(x, mid - 12.0), "Tab", true) + 8.0
		_say(c, plate, x, mid, "Lock on", 16, ThemeKit.AMBER)

## Four corners of a square around `at`.
func _brackets(c: Control, at: Vector2, half: float, arm: float, tint: Color, wide: float) -> void:
	for i in 4:
		var out := Vector2(-1.0 if i in [0, 3] else 1.0, -1.0 if i < 2 else 1.0)
		var corner := at + out * half
		c.draw_polyline(PackedVector2Array([corner - Vector2(out.x * arm, 0), corner, corner - Vector2(0, out.y * arm)]), tint, wide, true)

## The camera is free and he is outside the picture: which way he is, and the
## key that brings him back.
func _paint_away(c: Control, size: Vector2) -> void:
	if not _view.has("boss_away"):
		return
	var side := float(_view["boss_away"])
	var tip := Vector2(size.x * 0.5 + side * (size.x * 0.5 - EDGE - 8.0), size.y * 0.5)
	var beat := 6.0 * (1.0 - _pulse(6.0, 0.0))
	tip.x -= side * beat
	var arrow := PackedVector2Array([tip, tip + Vector2(-side * 26.0, -24.0), tip + Vector2(-side * 17.0, 0.0), tip + Vector2(-side * 26.0, 24.0)])
	c.draw_colored_polygon(arrow, ThemeKit.AMBER)
	arrow.append(tip)
	c.draw_polyline(arrow, DARK, 3.0, true)
	var words := "Lock on"
	var wide := _key_width("Tab") + 8.0 + _wide(_bold, words, 16) + 20.0
	var plate := Rect2(tip.x + side * beat - side * 40.0 - (wide if side > 0.0 else 0.0), tip.y - 18.0, wide, 36.0)
	_plate(c, "away", plate)
	var x := plate.position.x + 10.0
	x += _key(c, Vector2(x, plate.get_center().y - 12.0), "Tab", true) + 8.0
	_say(c, plate, x, plate.get_center().y, words, 16, ThemeKit.AMBER)

# -- top left: Nick --

func _paint_player(c: Control, size: Vector2) -> void:
	var plate := Rect2(EDGE, EDGE, HEALTH_WIDE, 44.0)
	_plate(c, "health", plate)
	var low := _hp_ratio <= 0.35
	var fill := HEALTH if not low else HEALTH.lerp(Color.WHITE, 0.35 * (1.0 - _pulse(8.0, 0.0)))
	_bar(c, Rect2(plate.position + Vector2(8, 8), Vector2(HEALTH_WIDE - 16.0, 16)), _hp_ratio, _hp_trail, fill)
	var stamina := float(_view.get("stamina", 100.0)) / maxf(1.0, float(_view.get("stamina_max", 100.0)))
	_bar(c, Rect2(plate.position + Vector2(8, 28), Vector2((HEALTH_WIDE - 16.0) * 0.8, 8)), clampf(stamina, 0.0, 1.0), 0.0,
			ThemeKit.TEAL_LIGHT)
	var gauge := Rect2(plate.position + Vector2(8, 28), Vector2((HEALTH_WIDE - 16.0) * 0.8, 8))
	if stamina <= 0.0:
		# Spent: the bar is empty, and says so. The thin line under it is what is
		# left of the wait.
		c.draw_rect(gauge.grow(1.0), Color(HEALTH, 0.9), false, 1.0)
		c.draw_rect(Rect2(gauge.position + Vector2(0, gauge.size.y + 2.0), Vector2(gauge.size.x * float(_view.get("spent_left", 1.0)), 2.0)), HEALTH.lightened(0.2))
		_wind_back = 1.0
	elif _wind_back > 0.0:
		# Only the rim lights up: a filled bar would promise breath he lacks.
		c.draw_rect(gauge.grow(1.0), Color(ThemeKit.TEAL_LIGHT.lightened(0.4), _wind_back), false, 2.0)
	if bool(_view.get("second_try", false)):
		# The second try he bought: a small sun at the end of the stamina bar.
		var at := Vector2(plate.end.x - 20.0, plate.position.y + 34.0)
		for i in 8:
			var ray := Vector2.RIGHT.rotated(TAU * i / 8.0)
			c.draw_line(at + ray * 4.6, at + ray * 6.6, ThemeKit.AMBER, 2.0, true)
		c.draw_circle(at, 3.4, ThemeKit.AMBER, true, -1.0, true)
	# The tonic waits by the Ultras.
	var flasks := int(_view.get("flasks", 3))
	var well := Rect2(EDGE, size.y - EDGE - BLOCK_TALL, BLOCK_TALL, BLOCK_TALL)
	var drinking := bool(_view.get("drinking", false))
	_plate(c, "tonic", well, ThemeKit.AMBER if drinking or (low and flasks > 0) else Color.TRANSPARENT)
	_bottle(c, well.position + Vector2(39, 36), flasks > 0)
	_key(c, well.position + Vector2(5, 5), "F", flasks > 0)
	_say(c, well, well.position.x + 10.0, well.end.y - 14.0, str(flasks), 18, ThemeKit.IVORY if flasks > 0 else ThemeKit.STEEL)

## The Sun Tonic.
func _bottle(c: Control, at: Vector2, full: bool) -> void:
	var glass := ThemeKit.AMBER if full else Color(ThemeKit.STEEL, 0.45)
	c.draw_rect(Rect2(at + Vector2(-5, -19), Vector2(10, 4)), ThemeKit.IVORY if full else glass)
	c.draw_rect(Rect2(at + Vector2(-3, -15), Vector2(6, 8)), glass)
	c.draw_circle(at + Vector2(0, 3), 11.0, glass, true, -1.0, true)
	if full:
		c.draw_circle(at + Vector2(-4, 0), 2.6, Color(1, 1, 1, 0.75), true, -1.0, true)

# -- the corners: the Curtain Call and the Ultras --

func _paint_weapon(c: Control, size: Vector2) -> void:
	var mag := int(_view.get("magazine", 18))
	var most := maxi(1, int(_view.get("magazine_max", 18)))
	var reloading := bool(_view.get("reloading", false))
	var dry := bool(_view.get("reserve_empty", false))
	# What he holds, on the key that turns it into the other.
	var gun := bool(_view.get("form_gun", false))
	var well := Rect2(size.x - EDGE - BLOCK_TALL, size.y - EDGE - BLOCK_TALL, BLOCK_TALL, BLOCK_TALL)
	_plate(c, "form", well, Color(HEALTH, 1.0) if float(_view.get("form_lost", 0.0)) > 0.0 else Color.TRANSPARENT)
	if gun:
		_gun_mark(c, well.position + Vector2(33, 37))
	else:
		_blade_mark(c, well.position + Vector2(33, 34))
	_key(c, well.position + Vector2(5, 5), "V", true)
	if _gun_out <= 0.0:
		return
	var plate := Rect2(well.position.x - 6.0 - AMMO_WIDE, size.y - (EDGE + BLOCK_TALL) * smoothstep(0.0, 1.0, _gun_out), AMMO_WIDE, BLOCK_TALL)
	_plate(c, "ammo", plate)
	var mid := plate.position.y + 24.0
	var x := plate.position.x + 14.0
	var few := mag <= 3 and not reloading
	if reloading:
		_say(c, plate, x, mid, "Reloading", 18, ThemeKit.AMBER)
	elif dry and mag <= 0:
		var out := bool(_view.get("paper_out", false))
		_say(c, plate, x, mid, "Out of paper" if out else "Blade hits refill", 18 if out else 16, HEALTH.lightened(0.2) if out else ThemeKit.AMBER)
	else:
		x += _say(c, plate, x, mid, str(mag), 30, HEALTH.lightened(0.2) if few else ThemeKit.IVORY) + 8.0
		# Loaded, what the next reloads can use, and the paper only the blade frees.
		var spare := maxi(0, int(_view.get("spare", most)))
		if not dry and not _view.get("paper_last", false) and spare > 0:
			x += _say(c, plate, x, mid + 3.0, "+%d" % spare, 16, ThemeKit.STEEL_LIGHT) + 10.0
		if few and not dry and spare > 0 and not _view.get("paper_last", false):
			_key(c, Vector2(x, mid - 12.0), "R", true)
		var locked := maxi(0, int(_view.get("shots_left", 36)) - mag - spare)
		var left := "Last" if _view.get("paper_last", false) else "Blade hits refill" if spare <= 0 else "%d locked" % locked if locked > 0 else ""
		# A blade hit frees a few of them: say how many, where they appear.
		if _freed_left > 0.0:
			left = "Blade: +%d" % _freed
		_say(c, plate, plate.end.x - 14.0 - _wide(_bold, left, 16), mid + 3.0, left, 16,
				ThemeKit.AMBER if spare <= 0 or _freed_left > 0.0 else ThemeKit.STEEL_LIGHT)
	# One mark for each ticket in the magazine.
	var lit := float(_view.get("reload_progress", 0.0)) * most if reloading else float(mag)
	var step := (AMMO_WIDE - 28.0 + 2.0) / most
	for i in most:
		c.draw_rect(Rect2(plate.position.x + 14.0 + i * step, plate.end.y - 16.0, step - 2.0, 6.0),
				ThemeKit.IVORY if i < lit else Color(1, 1, 1, 0.14))

## The pressed-confetti sword, point up, in its five colours.
func _blade_mark(c: Control, at: Vector2) -> void:
	var along := Vector2(0.66, -0.75)
	var across := along.orthogonal()
	var colours := [ThemeKit.AMBER, HEALTH.lightened(0.15), Color("b46ae0"), ThemeKit.TEAL_LIGHT, ThemeKit.IVORY]
	for i in 5:
		var a := at + along * (-7.0 + i * 6.0)
		var b := a + along * 5.2
		var wide := 4.6 if i < 4 else 4.0
		c.draw_colored_polygon(PackedVector2Array([a + across * wide, b + across * wide, b - across * wide, a - across * wide]) if i < 4
				else PackedVector2Array([a + across * wide, a + along * 7.0, a - across * wide]), colours[i])
	c.draw_line(at - along * 9.0 + across * 8.0, at - along * 9.0 - across * 8.0, ThemeKit.AMBER, 3.0, true)
	c.draw_line(at - along * 9.0, at - along * 17.0, ThemeKit.STEEL_LIGHT, 4.0, true)

## The gun and its bell.
func _gun_mark(c: Control, at: Vector2) -> void:
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(-16, -4), at + Vector2(6, -4), at + Vector2(6, 4), at + Vector2(-16, 4)]), ThemeKit.STEEL_LIGHT)
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(-13, 4), at + Vector2(-6, 4), at + Vector2(-9, 14), at + Vector2(-16, 14)]), ThemeKit.STEEL)
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(6, -4), at + Vector2(17, -10), at + Vector2(17, 10), at + Vector2(6, 4)]), ThemeKit.AMBER)

## The selected Ultra, filling up as it charges, and the one [C] brings next.
func _paint_ultra(c: Control, size: Vector2) -> void:
	if not _view.has("ultra_charge"):
		return
	var id := str(_view.get("ultra_id", ""))
	var active := bool(_view.get("ultra_active", false))
	var ready := bool(_view.get("ultra_ready", false))
	var accent: Color = _view.get("ultra_accent", ThemeKit.AMBER)
	var well := Rect2(Vector2(EDGE + BLOCK_TALL + 6.0, size.y - EDGE - ULTRA_WELL.y), ULTRA_WELL)
	_plate(c, "ultra", well, Color(accent.lightened(0.25), _pulse(6.5, 0.55)) if ready or active else Color.TRANSPARENT)
	var level := clampf(float(_view.get("ultra_left", 1.0) if active else _view.get("ultra_charge", 0.0)), 0.0, 1.0)
	var room := well.grow(-3.0)
	# Almost full must not pass for full: the last strip only fills when it is.
	if not ready and not active:
		level *= 0.82
	c.draw_rect(Rect2(room.position.x, room.end.y - room.size.y * level, room.size.x, room.size.y * level), Color(accent, 0.48 if ready or active else 0.36))
	if level > 0.0 and not ready:
		# A bright edge shows how far it is.
		var top := maxf(room.position.y, room.end.y - room.size.y * level - 1.0)
		c.draw_rect(Rect2(room.position.x, top, room.size.x, 3.0), accent.lightened(0.35))
	_icon(c, Rect2(well.position + Vector2(33, 7), Vector2(46, 46)), id, 1.0 if ready or active else 0.6)
	_key(c, well.position + Vector2(8, 18), "X", ready)
	var list: Array = _view.get("ultra_list", [])
	if list.size() > 1 and not active:
		var next := Rect2(Vector2(well.end.x + 6.0, well.end.y - NEXT_WELL.y), NEXT_WELL)
		_plate(c, "next", next)
		_icon(c, Rect2(next.position + Vector2(29, 6), Vector2(36, 36)), str(list[(list.find(id) + 1) % list.size()]), 0.8)
		_key(c, next.position + Vector2(6, 12), "C", true)
	if active:
		# Under his health, never over the Proprietor's head.
		var title := str(_view.get("ultra_title", ""))
		var width := _wide(_bold, title, 18) + 24.0
		var plate := Rect2(EDGE, EDGE + 52.0, width, 32.0)
		_plate(c, "title", plate)
		_say(c, plate, plate.position.x + 12.0, plate.get_center().y, title, 18, accent.lightened(0.35))
	elif _name_time > 0.0 or bool(_view.get("ultra_early", false)):
		# The name shows for a moment after a switch, the charge after an early X.
		var words := str(_view.get("ultra_name", "")).capitalize()
		if bool(_view.get("ultra_early", false)):
			words = "%d%%  ·  Your hits charge it" % floori(100.0 * float(_view.get("ultra_charge", 0.0)))
		var width := _wide(_bold, words, 16) + 24.0
		var plate := Rect2(well.position.x, well.position.y - 34.0, width, 28.0)
		_plate(c, "name", plate)
		_say(c, plate, plate.position.x + 12.0, plate.get_center().y, words, 16, ThemeKit.IVORY)

func _icon(c: Control, rect: Rect2, id: String, strength: float) -> void:
	var icon := Skills.icon_texture(id)
	if icon != null:
		c.draw_texture_rect(icon, rect, false, Color(1, 1, 1, strength))

# -- the arena: threats, sight, core --

## The sight always stays on the optical axis. The separate lock dot
## follows the core, so a manual nudge never moves the centre dot.
func _paint_crosshair(c: Control, size: Vector2) -> void:
	var locked := bool(_view.get("locked_on", false)) and bool(_view.get("lock_visible", false))
	var center := size * 0.5
	var ads := float(_view.get("ads_blend", 0.0))
	var spread := 6.0 * _spread + 8.0 * _bloom * (1.0 - 0.55 * ads)
	var radius := lerpf(7.0, 3.5, ads) + spread * (0.35 if reduced_motion else 1.0)
	var marker := HEALTH if _critical else ThemeKit.AMBER
	var ivory := ThemeKit.IVORY.lerp(marker, _hit)
	# The sight belongs to the gun. With the blade out the view stays clean.
	var gun := ads > 0.3 or float(_view.get("charging", 0.0)) > 0.0
	for i in (4 if gun else 0):
		var dir := Vector2.RIGHT.rotated(PI * 0.5 * float(i))
		var inner := center + dir * radius
		var tip := inner + dir * lerpf(7.0, 5.0, ads)
		c.draw_line(inner - dir, tip + dir, DARK, 4.0, true)
		c.draw_line(inner, tip, ivory, 2.0, true)
	if gun or not locked:
		c.draw_circle(center, 2.6, DARK, true, -1.0, true)
		c.draw_circle(center, 1.6, ivory, true, -1.0, true)
	if _hit > 0.0 and gun:
		for i in 4:
			var diagonal := Vector2.RIGHT.rotated(PI * 0.5 * float(i) + PI * 0.25)
			var gap := radius + (2.0 if reduced_motion else 2.0 + _hit * 3.5)
			var length := 13.0 if _heavy else 7.5
			var start := center + diagonal * gap
			c.draw_line(start, start + diagonal * length, Color(DARK, _hit), 4.0, true)
			c.draw_line(start, start + diagonal * length, Color(marker, _hit), 2.5 if _critical else 1.8, true)
	var charge := float(_view.get("charging", 0.0))
	if charge > 0.0:
		c.draw_arc(center, 22.0, -PI * 0.5, -PI * 0.5 + TAU * charge, 36, ThemeKit.TEAL_LIGHT, 3.0, true)
	if locked:
		var at: Vector2 = _view["lock_pos"]
		c.draw_circle(at, 7.0, DARK, true, -1.0, true)
		c.draw_circle(at, 4.5, ThemeKit.IVORY, true, -1.0, true)
		# The corners close in on him as the lock takes hold.
		var half := 20.0 + (0.0 if reduced_motion else 26.0 * _lock_change * _lock_change)
		_brackets(c, at, half, 8.0, DARK, 5.0)
		_brackets(c, at, half, 8.0, ThemeKit.TEAL_LIGHT, 2.5)

## A ring on the kneeling boss's core while a riposte is possible.
func _paint_core(c: Control) -> void:
	if not bool(_view.get("riposte_ready", false)) or not _view.has("riposte_pos"):
		return
	var core: Vector2 = _view["riposte_pos"]
	var pulse := _pulse(9.0, 0.6)
	c.draw_arc(core, 30.0 + 6.0 * (1.0 - pulse), 0.0, TAU, 40, DARK, 6.0, true)
	c.draw_arc(core, 30.0 + 6.0 * (1.0 - pulse), 0.0, TAU, 40, ThemeKit.AMBER, 3.0, true)
	if not bool(_view.get("riposte_known", false)):
		_key(c, core + Vector2(-_key_width("LMB") * 0.5, 44), "LMB", true)
