extends CanvasLayer
## The Proprietor fight. It leaves the hotel's glass behind: thin gold bars and
## carved letters stand straight on the picture, as in the fights it takes after.
## - Top left: health over stamina, and the boss passives beside them.
## - Bottom left: the tonic and the Ultras he brought, the chosen one first.
## - Bottom centre: the boss, with a mark where the second phase starts, his
##   poise under it, and the damage just dealt. What to press shows above.
## - Bottom right: what he holds, and the gun's paper.
## The middle of the screen stays free for the fight. The full list of controls
## is in the pause menu.

signal menu_action(action: StringName)
signal setting_changed(id: String, value: Variant)

const ThemeKit = preload("res://ui/ui_theme.gd")
const Menus = preload("res://ui/campaign_menus.gd")
const Quiet = preload("res://ui/quiet_list.gd")
const Glow = preload("res://ui/afterglow.gd")
const Look = preload("res://game/factory/boss/fight_look.gd")
const Report = preload("res://game/factory/boss/boss_report.gd")

const Skills = preload("res://game/campaign/skill_registry.gd")
const UltraManager = preload("res://game/factory/boss/boss_ultra_manager.gd")
const BOSS_NAME := "THE PROPRIETOR"
const BOSS_SUBTITLE := "Master of the Confetti Works"
const FIGHT_LAYER := 20
const HEALTH := Color("e2473d")
const DARK := Color(0.05, 0.08, 0.09, 0.84)
## The layout, in 1280x720 units.
const EDGE := 24.0
const BLOCK_TALL := 60.0
const PROMPT_TALL := 44.0
## The chosen Ultra and those behind it: middle, measured from the left edge, and
## radius of each place.
const ULTRA_AT := [[114.0, 31.0], [186.0, 22.0], [241.0, 22.0]]
const AMMO_WIDE := 216.0
const BOSS_WIDE := 600.0
const BOSS_TALL := 64.0
const HEALTH_WIDE := 316.0
const CAPTION_WIDE := 510.0
const CAPTION_SIZE := 18
const MENU_WIDE := 420.0
## The usual control layout, for hint_text(). The pause menu opens the real one.
const HINTS := [
	[["WASD", "Move"], ["Mouse", "Camera"], ["Tab / MMB", "Lock on or free camera"]],
	[["LMB", "Attack"], ["Hold LMB", "Strong attack"], ["V", "Gun or blade"], ["RMB + LMB", "Aim and shoot"], ["Q", "Rift Tear"], ["R", "Reload"]],
	[["Shift", "Tap Roll / Hold Sprint"], ["Space", "Jump"], ["F", "Sun Tonic"], ["E", "Riposte"]],
	[["Ctrl / Alt", "Roll"], ["X / C", "Ultra / Next"]],
]
## The first line of the opening lesson follows the lock: see prompt().
const LESSON := [["LMB", "Attack"], ["Ctrl", "Roll"], ["F", "Heal"]]
const Advice = preload("res://game/factory/boss/boss_advice.gd")
const CLEANER := "Cleaner"
const Options = preload("res://game/options.gd")
const Controls = preload("res://game/controls.gd")
const SettingsPanel = preload("res://ui/settings_panel.gd")
const Shop = preload("res://ui/campaign_shop.gd")
signal kit_changed
signal shop_cue(cue: StringName)
var kit_enabled := false
var _workshop: Shop
var _shade: ColorRect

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
var _carved := ThemeKit.fight(700, 1)
var _back := ThemeKit.A.glass("room_plate")
var _cap := ThemeKit.A.glass("keycap")
## The cooldown ring can be restored without replaying the activation.
var _passive_wait := {}
var cues := preload("res://ui/passive_cues.gd").new()
var _name_time := 0.0
## 1 right after [C], while the medallions move up one place.
var _turn := 0.0
## 1 the moment the gauge is full, then fading.
var _ready_flash := 0.0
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
var _banner_art: HudCanvas
var _banner_kind := &""
var _gild := ShaderMaterial.new()
var _report := Report.new()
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
var _menu_buttons: BoxContainer
var _list: VBoxContainer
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
	layer = FIGHT_LAYER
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
	cues.fight = true
	_canvas.add_child(cues)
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
	if view.get("ultra_id") != _view.get("ultra_id") or view.get("ultra_build") != _view.get("ultra_build") \
			or (view.get("state") == "fight" and _view.get("state") == "intro"):
		_name_time = 2.1
	if view.get("ultra_id") != _view.get("ultra_id") and _view.has("ultra_id") and not view.get("ultra_active", false):
		_turn = 0.0 if reduced_motion else 1.0
	_turn = maxf(0.0, _turn - delta * 6.0)
	if view.get("ultra_ready", false) and not _view.get("ultra_ready", false):
		_ready_flash = 1.0
	_ready_flash = maxf(0.0, _ready_flash - delta * 1.7)
	if bool(view.get("locked_on", false)) != bool(_view.get("locked_on", false)):
		_lock_change = 1.0
	_lock_change = maxf(0.0, _lock_change - delta * 2.2)
	# Paper that a blade hit has freed since the last frame.
	var more := int(view.get("spare", 0)) - int(_view.get("spare", 0))
	_freed_left = maxf(0.0, _freed_left - delta)
	if more > 0 and not _view.is_empty():
		_freed = more + (_freed if _freed_left > 0.0 else 0)
		_freed_left = 1.6
	_watch_passives(view)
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
		_banner_art.queue_redraw()
		_gild.set_shader_parameter("tall", _banner_title.size.y)
		# It comes slowly closer, as such words do.
		_banner_title.pivot_offset = _banner_title.size * 0.5
		_banner_title.scale = Vector2.ONE * (1.0 if reduced_motion else 0.95 + 0.06 * k)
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
	clear_passives()
	_passive_wait.clear()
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

func notify_passive(id: String, quiet := false) -> void:
	if _hud_visible and not menu_open():
		cues.play(id, quiet or reduced_motion)

func clear_passives() -> void:
	cues.clear()

func show_banner(title: String, subtitle: String, seconds: float, color := Look.GOLD_PALE, kind := &"") -> void:
	_banner_kind = kind
	_banner_title.text = title
	_banner_sub.text = subtitle
	_banner_sub.visible = not subtitle.is_empty()
	_banner_title.add_theme_color_override("font_color", color)
	_banner_title.add_theme_font_override("font", ThemeKit.fight_ornate() if kind in [&"name", &"master"] else ThemeKit.fight(700, 5))
	_place_banner(0.55, 0.76, 58)
	_banner_time = 0.0
	_banner_length = seconds
	_banner.visible = true
	_banner.modulate = Color(1, 1, 1, 0)

## The last words of a fight, alone in the middle of the screen.
func show_end(title: String, won: bool, seconds: float) -> void:
	show_banner(title, "", seconds, Look.GOLD_PALE if won else Color("d2382c"), &"won" if won else &"lost")
	# After a win Nick, the morning and the mask are the picture: stand above it.
	if won:
		_place_banner(0.07, 0.31, 58)
	else:
		_place_banner(0.36, 0.64, 92)

func show_second_try() -> void:
	show_banner("SECOND TRY", "", 1.8, Look.GOLD_PALE, &"again")
	# Above Nick, who is getting up, and below the face that waits for him.
	_place_banner(0.40, 0.56, 42)

func _place_banner(top: float, bottom: float, pixels: int) -> void:
	_banner_title.add_theme_font_size_override("font_size", pixels)
	var box := _banner_title.get_parent() as Control
	box.anchor_top = top
	box.anchor_bottom = bottom

## The dark band, and the gold that opens from its middle.
func _paint_banner(c: Control) -> void:
	var box := _banner_title.get_parent() as Control
	var band := Rect2(0, c.size.y * box.anchor_top, c.size.x, c.size.y * (box.anchor_bottom - box.anchor_top))
	var dark := Color(0.02, 0.01, 0.01, 0.82)
	var clear := Color(dark, 0.0)
	var third := band.size.y * 0.3
	for part: Array in [[0.0, third, clear, dark], [third, band.size.y - third * 2.0, dark, dark], [band.size.y - third, third, dark, clear]]:
		var y: float = band.position.y + part[0]
		c.draw_polygon(PackedVector2Array([Vector2(0, y), Vector2(band.size.x, y), Vector2(band.size.x, y + part[1]), Vector2(0, y + part[1])]),
				PackedColorArray([part[2], part[2], part[3], part[3]]))
	if _banner_kind == &"lost":
		return
	var open := 1.0 if reduced_motion else 1.0 - pow(1.0 - clampf(_banner_time / 0.9, 0.0, 1.0), 3.0)
	var mid := band.get_center()
	var title := _banner_title.size.y * 0.5
	if _banner_kind == &"again":
		c.draw_texture_rect(Look.SECOND_TRY, Rect2(mid + Vector2(-42, -title - 82), Vector2(84, 84)), false)
		Look.flourish(c, Vector2(mid.x, mid.y + title + 6.0), 260.0 * open, Look.GOLD, true, 7.0)
		return
	var tall := (box.get_combined_minimum_size().y) * 0.5
	Look.flourish(c, Vector2(mid.x, mid.y - tall - 2.0), 430.0 * open, Look.GOLD, false, 10.0)
	Look.flourish(c, Vector2(mid.x, mid.y + tall + 4.0), 430.0 * open, Look.GOLD, true, 10.0)

func banner_text() -> String:
	return _banner_title.text if _banner.visible else ""

func show_intro(seconds := 3.4) -> void:
	show_banner(BOSS_NAME.capitalize(), "", seconds, Look.GOLD_PALE, &"name")
	_place_banner(0.53, 0.76, 66)

## The portrait (layer 11) or loading card is already opaque. Give the font
## atlas and canvas pipelines a real draw below it, with no live feedback,
## timers, audio, or previous ammunition count to carry into the fight.
func rehearse_intro(view: Dictionary) -> void:
	if view.is_empty():
		hide()
		layer = FIGHT_LAYER
		clear_banner()
		_view = {}
		_name_time = 0.0
		return
	layer = 1
	_view = view
	_view.attempts = 1
	_name_time = 2.1
	show_intro()
	show()
	_canvas.queue_redraw()

func clear_banner() -> void:
	_banner_length = 0.0
	_banner_time = 0.0
	if _banner != null:
		_banner.visible = false

func show_phase_two(refilled := false) -> void:
	show_banner(BOSS_SUBTITLE, "Sun Tonics refilled" if refilled else "", 1.7, Look.GOLD_PALE, &"master")
	# Low and small: the transformation is the thing to look at.
	_place_banner(0.58, 0.78, 40)

## Kept for the way back from the settings.
var _half_offered := false
## The campaign, for "Where to?". Null outside of one.
var campaign: RefCounted
var maxed_practice := false

## The way out of the fight, the same in the pause menu and after a loss.
func _ways_out() -> Array:
	if maxed_practice:
		return [["Quit practice", &"quit"]]
	return [["Where to?", &"places"]] if campaign else [["Leave", &"lobby"]]

## The same choice of places as in every pause menu.
func open_places() -> void:
	_menu_root.hide()
	_settings.open_places(campaign, _settings.Journey.FIGHT)

func show_pause(half := _half_offered) -> void:
	_half_offered = half
	var rows := [["Resume", &"resume"], ["Restart fight", &"restart"]]
	if not maxed_practice:
		rows.append_array(_ways_out())
	rows.append_array([["Settings", &"settings"], ["Controls", &"controls"]])
	rows.append_array(_ways_out() if maxed_practice else [["Main menu", &"title"], ["Quit game", &"quit"]])
	if half:
		rows.insert(2, ["Start at the second half", &"half"])
	if kit_enabled:
		rows.insert(3 if half else 2, ["Prepare next attempt", &"kit"])
	_open_menu(&"pause", "The Proprietor", "Maxed practice · No saves" if maxed_practice else "", Look.GOLD_PALE, rows)

func show_victory(summary: Dictionary, crown := false) -> void:
	clear_banner()
	var rows := [["To the Lobby", &"continue"], ["Fight the whole fight" if summary.get("half", false) else "Fight again", &"fight_again"]]
	if maxed_practice:
		rows = [rows[1]] + _ways_out()
	if kit_enabled:
		rows.append(["Change fight kit", &"kit"])
	_open_menu(&"victory", "", "", ThemeKit.IVORY, rows)
	_report.reduced_motion = reduced_motion
	_report.open(summary, crown)

func show_defeat(summary: Dictionary, half := false) -> void:
	clear_banner()
	var body := "The Proprietor had %d%% health remaining." % int(ceil(float(summary.get("boss_hp_ratio", 1.0)) * 100.0))
	if summary.has("boss_hp_remaining"):
		body = "%d HP left   ·   %.1f DPS" % [ceili(summary.boss_hp_remaining), summary.effective_dps]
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
	if kit_enabled:
		rows.append(["Change fight kit", &"kit"])
	_open_menu(&"defeat", "Swept away", body, Color("ee5a48"), rows + _ways_out())

func fitting() -> bool:
	return _workshop != null and _workshop.visible

func open_kit(journey: RefCounted) -> void:
	if not _workshop:
		_shade = ColorRect.new()
		_shade.color = Color(0.02, 0.05, 0.08, 0.72)
		add_child(_shade)
		_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_workshop = Shop.new()
		_shade.add_child(_workshop)
		_workshop.closed.connect(_return_from_kit)
		_workshop.kit_changed.connect(kit_changed.emit)
		_workshop.cue.connect(shop_cue.emit)
	_menu_root.hide()
	_shade.show()
	_workshop.open_fight_kit(journey, true)

func _return_from_kit() -> void:
	_workshop.close_shop()
	_shade.hide()
	_menu_root.show()
	Controls.focus(_menu_buttons.get_node("KitButton"))

## The hotel's own settings card, over the fight's pause menu.
func open_settings(settings: Dictionary, page := "") -> void:
	if not page.is_empty():
		SettingsPanel.once = page
	_menu_root.hide()
	_settings.open_works_settings(settings)

func _settings_action(id: String, value: Variant) -> void:
	if id in ["return_away", "factory"]:
		_settings.close_menu()
		menu_action.emit(StringName("place%d" % int(value)))
	elif id == "back" and _settings.page == "rooms":
		_settings.close_menu()
		_menu_root.show()
		Controls.focus(_menu_buttons.get_node("PlacesButton"))
	elif id in ["back", "resume"]:
		_settings.close_menu()
		show_pause()
	else:
		setting_changed.emit(id, value)

func hide_menu() -> void:
	if fitting():
		_workshop.close_shop()
		_shade.hide()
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

func _banner_label(box: Control, size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", ThemeKit.fight(700, 5) if size > 30 else ThemeKit.fight(600, 1))
	label.add_theme_constant_override("outline_size", 10)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.01, 0.55))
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
	_banner_art = HudCanvas.new()
	_banner_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_art.painter = _paint_banner
	_banner.add_child(_banner_art)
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
	_gild.shader = Shader.new()
	_gild.shader.code = Look.GILD
	_banner_title.material = _gild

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
	_menu_title.add_theme_font_override("font", ThemeKit.fight(700))
	_menu_blow = _menu_label(box, "CardTitle")
	_menu_advice = _menu_label(box, "BodyDark")
	_menu_body = _menu_label(box, "MutedDark")
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 12)
	box.add_child(_list)
	_menu_buttons = _list
	_report.sign_for = _report_sign
	_report.hide()
	_menu_root.add_child(_report)

func _menu_label(parent: Control, style: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = style
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _open_menu(kind: StringName, title: String, body: String, color: Color, buttons: Array) -> void:
	clear_passives()
	_menu_kind = kind
	_menu_title.text = title
	_menu_title.add_theme_color_override("font_color", color)
	_menu_body.text = body
	_menu_body.visible = not body.is_empty()
	for label: Label in [_menu_blow, _menu_advice]:
		label.visible = kind == &"defeat" and not label.text.is_empty()
	# The last page is a plate of its own in the middle of the screen.
	var won := kind == &"victory"
	for rows: BoxContainer in [_list, _report.buttons]:
		for child in rows.get_children():
			rows.remove_child(child)
			child.queue_free()
	_menu_buttons = _report.buttons if won else _list
	_report.visible = won
	for part: String in ["Shade", "CampaignCard"]:
		(_menu_root.get_node(part) as Control).visible = not won
	var first: Button = null
	for entry: Array in buttons:
		var b := Button.new() if won else Quiet.row("Row", String(entry[0]))
		b.name = String(entry[1]).to_pascal_case() + "Button"
		b.text = String(entry[0])
		var action: StringName = entry[1]
		if won:
			Report.dress(b, first == null)
		else:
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
		Controls.focus(btn)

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
	if view.get("staggered", false):
		if not view.has("riposte_gap") or view.get("riposte_known", false):
			return []
		if view.get("riposte_ready", false):
			# While aiming the primary button still fires. The dedicated
			# riposte action works without having to drop the sights.
			return [["E" if view.get("aiming", false) else "LMB", "Riposte"]]
		if float(view.get("stagger_seconds", 0.0)) > 0.4:
			if not view.get("riposte_front", true):
				return [["", "Move in front of him"]]
			if float(view.riposte_gap) > 0.0:
				return [["", "Move closer to the core"]]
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
	# The same strip every time, so nothing jumps when the words change.
	var plate := Rect2((size.x - BOSS_WIDE) * 0.5, size.y - EDGE - BOSS_TALL - 8.0 - PROMPT_TALL, BOSS_WIDE, PROMPT_TALL)
	painted["prompt"] = plate
	Look.strip(c, plate.grow_individual(30, -3, 30, -3), width + 40.0)
	var x := (size.x - width) * 0.5 + 14.0
	for pair: Array in pairs:
		if pair[0]:
			x += _key(c, Vector2(x, plate.get_center().y - 12.0), pair[0], true) + 10.0
		x += _carve(c, plate, x, plate.get_center().y, pair[1], px, ThemeKit.IVORY) + gap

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
	var left := MENU_WIDE if menu_open() and _menu_kind != &"victory" else 0.0
	var plate := Rect2(left + (size.x - left - inner - 24.0) * 0.5, size.y - EDGE - tall if _menu_kind == &"victory" else _floor_line(size) - tall + (PROMPT_TALL + 8.0 if prompt(_view).is_empty() else 0.0), inner + 24.0, tall)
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

## A glass plate. `painted` remembers it, so the fit check can see drawn parts.
func _plate(c: Control, id: String, rect: Rect2, line := Color.TRANSPARENT) -> void:
	painted[id] = rect
	var lit := line.a > 0.0
	_back.top = Color("1c100cE6")
	_back.bottom = Color("0b0606EE")
	_back.radius = 4.0
	_back.line_top = line if lit else Color(Look.GOLD, 0.6)
	_back.line_bottom = Color(line, line.a * 0.7) if lit else Color(Look.GOLD_DIM, 0.6)
	_back.width = 2.0 if lit else 1.0
	_back.glow = Color(line, 0.22 * line.a) if lit else Color.TRANSPARENT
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

## Letters straight on the picture, with a dark edge to stand on.
func _carve(c: Control, inside: Rect2, x: float, mid: float, text: String, px: int, color: Color, font: Font = null) -> float:
	var face := _bold if font == null else font
	c.draw_string_outline(face, Vector2(x, mid + (face.get_ascent(px) - face.get_descent(px)) * 0.5).round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px,
			5, Color(0.03, 0.015, 0.01, 0.8 * color.a))
	return _say(c, inside, x, mid, text, px, color, face)

## The D-pad as an arrow: "Pad right" would hide the skill beside it.
func _short(key: String) -> String:
	key = Controls.token(key)
	return {"Pad up": "↑", "Pad down": "↓", "Pad left": "←", "Pad right": "→"}.get(key, key)

func _key_width(key: String) -> float:
	key = _short(key)
	return maxf(24.0, ceilf(_wide(_strong, key, 14)) + 14.0)

## A key cap: lit when pressing it does something, dull when it does not.
func _key(c: Control, at: Vector2, key: String, live: bool) -> float:
	var cap := Rect2(at.round(), Vector2(_key_width(key), 24.0))
	key = _short(key)
	_cap.top = Color("4b3115") if live else Color("1a1310E0")
	_cap.bottom = Color("1d110a") if live else Color("0d0908E0")
	_cap.line_top = Look.GOLD_PALE if live else Color("5c5040")
	_cap.line_bottom = Look.GOLD if live else Color("403830")
	c.draw_style_box(_cap, cap)
	_say(c, cap, cap.position.x + (cap.size.x - _wide(_strong, key, 14)) * 0.5, cap.get_center().y, key, 14,
			Color.WHITE if live else ThemeKit.STEEL, _strong)
	return cap.size.x

func _pulse(speed: float, low: float) -> float:
	return 1.0 if reduced_motion else lerpf(low, 1.0, 0.5 + 0.5 * sin(_time * speed))

# -- bottom centre: the boss --

## Fill as the player breaks poise. At the break the full bar becomes
## the time left to riposte and empties as the Proprietor stands up.
static func stagger_fill(view: Dictionary) -> float:
	if view.get("staggered", false):
		return clampf(float(view.get("stagger_left", 0.0)), 0.0, 1.0)
	var total := maxf(1.0, float(view.get("poise_max", 100.0)))
	return clampf(1.0 - float(view.get("poise", total)) / total, 0.0, 1.0)


func _paint_boss(c: Control, size: Vector2) -> void:
	var plate := Rect2((size.x - BOSS_WIDE) * 0.5, size.y - EDGE - BOSS_TALL, BOSS_WIDE, BOSS_TALL)
	painted["boss"] = plate
	Look.feather(c, plate.grow_individual(60, 14, 60, 18), 0.7)
	var staggered := bool(_view.get("staggered", false))
	var bar := Rect2(plate.position + Vector2(0, 28), Vector2(BOSS_WIDE, 9.0))
	var name_end := plate.position.x + 4.0 + _carve(c, plate, plate.position.x + 4.0, plate.position.y + 11.0, "The Proprietor", 21, Look.GOLD_PALE, _carved)
	if _view.has("locked_on") and _view.get("state") != "defeat":
		_paint_lock_state(c, plate, name_end + 16.0, plate.position.y + 11.0)
	if _dealt >= 1.0:
		var sum := str(roundi(_dealt))
		_carve(c, plate, plate.end.x - 16.0 - _wide(_carved, sum, 21), plate.position.y + 11.0, sum, 21,
				Color(ThemeKit.IVORY, clampf(_dealt_time * 2.0, 0.0, 1.0)), _carved)
	Look.bar(c, bar, _boss_ratio, _boss_trail, Look.BLOOD, 24.0)
	# Where he changes: a small point on the upper line.
	if int(_view.get("phase", 1)) < 2:
		var x := bar.position.x + bar.size.x * float(_view.get("phase_at", 0.5))
		c.draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Look.GOLD_PALE, 1.5)
		c.draw_colored_polygon(PackedVector2Array([Vector2(x - 5.0, bar.position.y - 9.0), Vector2(x + 5.0, bar.position.y - 9.0), Vector2(x, bar.position.y - 1.0)]), Look.GOLD_PALE)
	# Named under it: nobody guessed what the thin amber line measured.
	var level := stagger_fill(_view)
	var mid := Vector2(plate.get_center().x, bar.end.y + 9.0)
	Look.poise(c, mid, BOSS_WIDE * 0.6, level, _pulse(9.0, 0.3) if staggered else smoothstep(0.7, 1.0, level))
	var word := "Staggered" if staggered else "Stagger"
	_carve(c, plate, mid.x - _wide(_carved, word, 12) * 0.5, mid.y + 11.0, word, 12, Color(Look.POISE, 1.0 if staggered else 0.75 + 0.25 * level), _carved)

## Whether the camera holds him, beside his name, and the key when it does not.
func _paint_lock_state(c: Control, plate: Rect2, x: float, mid: float) -> void:
	if bool(_view["locked_on"]):
		var tint := Look.GOLD.lerp(Color.WHITE, _lock_change)
		_brackets(c, Vector2(x + 7.0, mid), 7.0, 4.0, tint, 2.0)
		c.draw_circle(Vector2(x + 7.0, mid), 2.0, tint, true, -1.0, true)
	elif _view.has("boss_away"):
		# The arrow at the edge of the screen shows the key.
		_brackets(c, Vector2(x + 7.0, mid), 7.0, 4.0, ThemeKit.STEEL_LIGHT, 2.0)
	else:
		x += _key(c, Vector2(x, mid - 12.0), "Tab", true) + 8.0
		_carve(c, plate, x, mid, "Lock on", 16, ThemeKit.AMBER)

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
	var plate := Rect2(EDGE, EDGE, HEALTH_WIDE, 36.0)
	painted["health"] = plate
	Look.feather(c, plate.grow_individual(30, 26, 40, 26), 0.6)
	var low := _hp_ratio <= 0.35
	var fill := HEALTH if not low else HEALTH.lerp(Color.WHITE, 0.35 * (1.0 - _pulse(8.0, 0.0)))
	Look.bar(c, Rect2(plate.position + Vector2(1, 3), Vector2(HEALTH_WIDE - 15.0, 11)), _hp_ratio, _hp_trail, fill, 13.0, false)
	var stamina := float(_view.get("stamina", 100.0)) / maxf(1.0, float(_view.get("stamina_max", 100.0)))
	var gauge := Rect2(plate.position + Vector2(1, 23), Vector2((HEALTH_WIDE - 16.0) * 0.8, 7))
	Look.bar(c, gauge, clampf(stamina, 0.0, 1.0), 0.0, Look.BREATH, 10.0, false)
	if stamina <= 0.0:
		# Spent: the bar is empty, and says so. The thin line under it is what is
		# left of the wait.
		c.draw_rect(gauge.grow(1.0), Color(HEALTH, 0.9), false, 1.0)
		c.draw_rect(Rect2(gauge.position + Vector2(0, gauge.size.y + 4.0), Vector2(gauge.size.x * float(_view.get("spent_left", 1.0)), 2.0)), HEALTH.lightened(0.2))
		_wind_back = 1.0
	elif _wind_back > 0.0:
		# Only the rim lights up: a filled bar would promise breath he lacks.
		c.draw_rect(gauge.grow(1.0), Color(Look.BREATH.lightened(0.4), _wind_back), false, 2.0)
	if bool(_view.get("second_try", false)):
		# The second try he bought, at the end of the stamina bar.
		c.draw_texture_rect(Look.SECOND_TRY, Rect2(Vector2(plate.end.x - 40.0, plate.position.y + 15.0), Vector2(24, 24)), false)
	_paint_passives(c, plate)
	# The tonic waits by the Ultras.
	var flasks := int(_view.get("flasks", 3))
	var well := Rect2(EDGE, size.y - EDGE - BLOCK_TALL, 52.0, BLOCK_TALL)
	painted["tonic"] = well
	var drinking := bool(_view.get("drinking", false))
	var at := Vector2(well.position.x + 26.0, well.end.y - 29.0)
	var wanted := drinking or (low and flasks > 0)
	if wanted:
		Glow.glow(c, at, 46.0, Color(Look.POISE, 0.7 * _pulse(6.0, 0.4)))
	Look.well(c, at, 26.0, Look.GOLD_PALE if wanted else Look.GOLD if flasks > 0 else Look.GOLD_DIM)
	c.draw_texture_rect(Look.TONIC, Rect2(at - Vector2(21, 22), Vector2(42, 42)), false, Color.WHITE if flasks > 0 else Color(0.3, 0.3, 0.32, 0.8))
	_key(c, well.position + Vector2(0, -2), "F", flasks > 0)
	var tag := at + Vector2(18, 18)
	c.draw_circle(tag, 10.0, Color("1d110a"), true, -1.0, true)
	c.draw_arc(tag, 10.0, 0.0, TAU, 32, Look.GOLD if flasks > 0 else Look.GOLD_DIM, 1.5, true)
	_say(c, Rect2(tag - Vector2(16, 12), Vector2(32, 24)), tag.x - _wide(_strong, str(flasks), 15) * 0.5, tag.y, str(flasks), 15, ThemeKit.IVORY if flasks > 0 else ThemeKit.STEEL, _strong)

func _watch_passives(view: Dictionary) -> void:
	if view.get("paused", false) or view.get("state") in ["victory", "defeat"]:
		clear_passives()
	var waits: Dictionary = view.get("passive_cooldowns", {})
	for id: String in view.get("passives", []):
		var left := float(waits.get(id, 0.0))
		if left <= 0.0:
			_passive_wait.erase(id)
		elif left > float(_passive_wait.get(id, 0.0)):
			_passive_wait[id] = left

## The passives he brought. They act by themselves, so they have no key: lit
## is ready, a filling ring is the wait, and the flash is the moment one works.
func _paint_passives(c: Control, beside: Rect2) -> void:
	var waits: Dictionary = _view.get("passive_cooldowns", {})
	var slot := 0
	for id: String in _view.get("passives", []):
		if id.is_empty():
			continue
		var r := 21.0
		var at := Vector2(beside.end.x + 16.0 + r + slot * (r * 2.0 + 14.0), beside.get_center().y)
		slot += 1
		painted["passive%d" % slot] = Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0)
		var left := float(waits.get(id, 0.0))
		var flash := cues.flash(id)
		if left <= 0.0 or flash > 0.0:
			Glow.glow(c, at, r * (1.5 + 0.5 * flash), Color(ThemeKit.AMBER, 0.3 + 0.5 * flash))
		Glow.face(c, at, r - 1.5, id, left <= 0.0)
		if left <= 0.0:
			c.draw_arc(at, r, 0.0, TAU, 48, Look.GOLD, 2.0, true)
			continue
		c.draw_circle(at, r - 1.5, Color(ThemeKit.SHADE, 0.6), true, -1.0, true)
		c.draw_arc(at, r, 0.0, TAU, 48, Look.GOLD_DIM, 2.0, true)
		c.draw_arc(at, r, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - left / maxf(left, float(_passive_wait.get(id, left)))), 48, Look.GOLD_PALE, 2.0, true)
		if flash > 0.0:
			c.draw_arc(at, r + (1.0 - flash) * 8.0, 0.0, TAU, 48, Color(ThemeKit.GOLD, flash), 2.5, true)
		var words := str(ceili(left))
		_say(c, painted["passive%d" % slot], at.x - _wide(_bold, words, 17) * 0.5, at.y, words, 17, ThemeKit.IVORY)

# -- the corners: the Curtain Call and the Ultras --

func _paint_weapon(c: Control, size: Vector2) -> void:
	var mag := int(_view.get("magazine", 18))
	var most := maxi(1, int(_view.get("magazine_max", 18)))
	var reloading := bool(_view.get("reloading", false))
	var dry := bool(_view.get("reserve_empty", false))
	# What he holds, on the key that turns it into the other.
	var gun := bool(_view.get("form_gun", false))
	var well := Rect2(size.x - EDGE - BLOCK_TALL, size.y - EDGE - BLOCK_TALL, BLOCK_TALL, BLOCK_TALL)
	painted["form"] = well
	var at := Vector2(well.end.x - 29.0, well.end.y - 29.0)
	Look.well(c, at, 28.0, HEALTH.lightened(0.2) if float(_view.get("form_lost", 0.0)) > 0.0 else Look.GOLD)
	if gun:
		_gun_mark(c, at)
	else:
		_blade_mark(c, at + Vector2(-1, 1))
	_key(c, well.position + Vector2(-4, -2), "V", true)
	if _gun_out <= 0.0:
		return
	var rise := smoothstep(0.0, 1.0, _gun_out)
	var plate := Rect2(well.position.x - 14.0 - AMMO_WIDE, size.y - (EDGE + BLOCK_TALL) * rise, AMMO_WIDE, BLOCK_TALL)
	painted["ammo"] = plate
	Look.feather(c, plate.grow_individual(20, 14, 10, 20), 0.75 * rise)
	var mid := plate.position.y + 20.0
	var x := plate.position.x + 6.0
	var few := mag <= 3 and not reloading
	var spare := maxi(0, int(_view.get("spare", most)))
	var last := bool(_view.get("paper_last", false))
	x += _carve(c, plate, x, mid, str(mag), 36, HEALTH.lightened(0.25) if few else Look.GOLD_PALE if not reloading else ThemeKit.STEEL_LIGHT, _carved) + 10.0
	# Loaded, and what the next reloads can use.
	if not dry and not last and spare > 0:
		x += _carve(c, plate, x, mid + 5.0, "+%d" % spare, 18, ThemeKit.IVORY, _carved) + 10.0
		if few:
			_key(c, Vector2(x, mid - 10.0), "R", true)
	# The sword stands for the paper that only its hits set free: how much is
	# left, how much this one brought, or that it is needed now.
	var locked := maxi(0, int(_view.get("shots_left", 36)) - mag - spare)
	var out := bool(_view.get("paper_out", false)) or last
	if not out and (locked > 0 or spare <= 0):
		var freed := _freed_left > 0.0
		var words := "+%d" % _freed if freed else str(locked) if locked > 0 else ""
		var wide := _wide(_carved, words, 18)
		var tint := Look.POISE if freed or spare <= 0 else Color(ThemeKit.STEEL_LIGHT, 0.9)
		_carve(c, plate, plate.end.x - 4.0 - wide, mid + 5.0, words, 18, tint, _carved)
		var spot := Vector2(plate.end.x - 18.0 - wide, mid + 4.0)
		if freed or spare <= 0:
			Glow.glow(c, spot, 24.0, Color(Look.POISE, 0.6 * _pulse(6.0, 0.3)))
		_blade_mark(c, spot, 0.62)
	# One mark for each ticket in the magazine.
	var lit := float(_view.get("reload_progress", 0.0)) * most if reloading else float(mag)
	var row := Rect2(plate.position.x + 6.0, plate.end.y - 14.0, AMMO_WIDE - 10.0, 7.0)
	c.draw_rect(row.grow(2.0), Look.INK)
	var step := (row.size.x + 2.0) / most
	for i in most:
		c.draw_rect(Rect2(row.position.x + i * step, row.position.y, step - 2.0, row.size.y),
				(Look.POISE if reloading else Look.GOLD_PALE) if i < lit else Color(1, 1, 1, 0.12))
	for y: float in [row.position.y - 3.0, row.end.y + 3.0]:
		c.draw_line(Vector2(row.position.x - 2.0, y), Vector2(row.end.x + 2.0, y), Look.GOLD if y < row.position.y else Look.GOLD_DIM, 1.0)

## The pressed-confetti sword, point up, in its five colours.
func _blade_mark(c: Control, at: Vector2, k := 1.0) -> void:
	var along := Vector2(0.66, -0.75)
	var across := along.orthogonal()
	var colours := [ThemeKit.AMBER, HEALTH.lightened(0.15), Color("b46ae0"), ThemeKit.TEAL_LIGHT, ThemeKit.IVORY]
	for i in 5:
		var a := at + along * (-7.0 + i * 6.0) * k
		var b := a + along * 5.2 * k
		var wide := (4.6 if i < 4 else 4.0) * k
		c.draw_colored_polygon(PackedVector2Array([a + across * wide, b + across * wide, b - across * wide, a - across * wide]) if i < 4
				else PackedVector2Array([a + across * wide, a + along * 7.0 * k, a - across * wide]), colours[i])
	c.draw_line(at + (-along * 9.0 + across * 8.0) * k, at + (-along * 9.0 - across * 8.0) * k, ThemeKit.AMBER, 3.0 * k, true)
	c.draw_line(at - along * 9.0 * k, at - along * 17.0 * k, ThemeKit.STEEL_LIGHT, 4.0 * k, true)

## The gun and its bell.
func _gun_mark(c: Control, at: Vector2) -> void:
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(-16, -4), at + Vector2(6, -4), at + Vector2(6, 4), at + Vector2(-16, 4)]), ThemeKit.STEEL_LIGHT)
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(-13, 4), at + Vector2(-6, 4), at + Vector2(-9, 14), at + Vector2(-16, 14)]), ThemeKit.STEEL)
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(6, -4), at + Vector2(17, -10), at + Vector2(17, 10), at + Vector2(6, 4)]), ThemeKit.AMBER)

## The Ultras he brought. The chosen one stands first and is the largest; [C]
## moves the row up by one. One gauge fills them all.
func _paint_ultra(c: Control, size: Vector2) -> void:
	if not _view.has("ultra_charge"):
		return
	var id := str(_view.get("ultra_id", ""))
	if id.is_empty():
		return
	var active := bool(_view.get("ultra_active", false))
	var ready := bool(_view.get("ultra_ready", false))
	var giga := bool(_view.get("ultra_build", {}).get("mastered", false))
	var accent: Color = _view.get("ultra_accent", ThemeKit.AMBER)
	var level := clampf(float(_view.get("ultra_left", 1.0) if active else _view.get("ultra_charge", 0.0)), 0.0, 1.0)
	var floor_line := size.y - EDGE
	var t := 0.35 if reduced_motion else _time
	var list: Array = _view.get("ultra_list", [])
	var row := [id]
	for i in range(1, mini(list.size(), 3)):
		row.append(str(list[(maxi(0, list.find(id)) + i) % list.size()]))
	for i in range(row.size() - 1, -1, -1):
		var home: Array = ULTRA_AT[i]
		var r: float = home[1]
		var at := Vector2(EDGE + float(home[0]), floor_line - r - 2.0)
		painted["ultra" if i == 0 else "next%d" % i] = Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0)
		var light := 1.0
		if _turn > 0.0:
			if i == row.size() - 1 and i > 0:
				light = 1.0 - _turn
			elif i + 1 < ULTRA_AT.size():
				var from: Array = ULTRA_AT[i + 1]
				var k := _turn * _turn
				r = lerpf(r, from[1], k)
				at = at.lerp(Vector2(EDGE + float(from[0]), floor_line - float(from[1]) - 2.0), k)
		var tone: Color = accent if i == 0 else UltraManager.spec(row[i]).get("accent", ThemeKit.AMBER)
		if i == 0:
			if active:
				Glow.glow(c, at, r * 2.1, Color(tone, 0.6 * _pulse(6.5, 0.5)))
			elif ready:
				Look.ready(c, at, r, id, tone, t)
			Look.ultra(c, at, r, id, tone, level, ready or active, giga, light)
			if _ready_flash > 0.0 and not reduced_motion:
				c.draw_arc(at, r + (1.0 - _ready_flash) * 34.0, 0.0, TAU, 64, Color(tone.lightened(0.4), _ready_flash), 4.0 * _ready_flash + 0.5, true)
		else:
			if ready:
				Glow.glow(c, at, r * 1.6, Color(tone, 0.32 * light))
			Look.ultra(c, at, r, row[i], tone, 0.0 if active else level, ready, false, light)
	var lead := Vector2(EDGE + float(ULTRA_AT[0][0]), floor_line - float(ULTRA_AT[0][1]) - 2.0)
	_key(c, lead + Vector2(-12, -46), "X", ready)
	if row.size() > 1 and not active:
		_key(c, Vector2(EDGE + float(ULTRA_AT[1][0]) - 12.0, floor_line - float(ULTRA_AT[1][1]) * 2.0 - 18.0), "C", true)
	if active:
		# Under his health, never over the Proprietor's head.
		var title := str(_view.get("ultra_title", ""))
		var plate := Rect2(EDGE, EDGE + 50.0, _wide(_carved, title, 22) + 12.0, 34.0)
		painted["title"] = plate
		Look.feather(c, plate.grow_individual(30, 12, 30, 12), 0.8)
		_carve(c, plate, plate.position.x + 5.0, plate.get_center().y, title, 22, accent.lightened(0.45), _carved)
	elif _name_time > 0.0 or bool(_view.get("ultra_early", false)):
		# The name shows for a moment after a switch, the charge after an early X.
		var early := bool(_view.get("ultra_early", false))
		var words := "%d%%" % floori(100.0 * float(_view.get("ultra_charge", 0.0))) if early else str(_view.get("ultra_name", "")).capitalize()
		var lead_in := 30.0 if early else 6.0
		var plate := Rect2(EDGE, floor_line - 112.0, _wide(_carved, words, 18) + lead_in + 8.0, 28.0)
		painted["name"] = plate
		Look.feather(c, plate.grow_individual(20, 12, 20, 12), 0.75)
		if early:
			# Blade hits fill it.
			_blade_mark(c, Vector2(plate.position.x + 15.0, plate.get_center().y), 0.7)
		_carve(c, plate, plate.position.x + lead_in, plate.get_center().y, words, 18, Look.GOLD_PALE, _carved)

## The small signs of the last page.
func _report_sign(c: Control, id: String, at: Vector2) -> void:
	match id:
		"blade": _blade_mark(c, at, 0.8)
		"gun": _gun_mark(c, at)
		_:
			c.draw_circle(at, 6.0, Look.POISE, true, -1.0, true)
			for i in 8:
				var way := Vector2.from_angle(TAU * i / 8.0)
				Look.ray(c, at + way * 6.0, at + way * 13.0, 2.4, Look.BLOOD.lightened(0.2))

## Resolve the whole belt under the blackout or the fitting screen, including
## the third slot that only becomes visible after cycling the selected Ultra.
static func prepare_art(ultras: Array[String], passives: Array[String]) -> void:
	for id in ultras:
		if not Glow.art(id):
			Skills.icon_texture(id)
	if not passives.is_empty():
		Glow.soft()
		for id in passives:
			Glow.art(id)


static func request_art(paths: Array[String], ids: Array[String]) -> void:
	for id in ids:
		var path := Glow.A.DIR + "skill_" + id + ".png"
		if not ResourceLoader.has_cached(path):
			paths.append(path)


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
	if _view.has("windup"):
		_paint_windup(c, _view["lock_pos"], _view["windup"])


## Two hands meet at twelve on release. The clock sits outside the reticle
## so the weapon sight, target and direction of the blade stay unobstructed.
func _paint_windup(c: Control, core: Vector2, k: float) -> void:
	var chime := bool(_view["chime"])
	var part := int(_view.get("signature_beat", 0))
	var count := 2 if _view.get("follow_up", false) else 1
	var r := 42.0 if chime or part > 0 else 35.0
	var tint := Color("f9b8ff") if chime or part > 0 else ThemeKit.AMBER
	var light := ThemeKit.IVORY if _view["planted"] else tint
	var top := -PI * 0.5
	var travel := PI * 0.57
	c.draw_arc(core, r, top - travel, top + travel, 36, DARK, 6.0, true)
	for half in [-1.0, 1.0]:
		var start := top + float(half) * travel
		var end := lerpf(start, top, k)
		c.draw_arc(core, r, start, end, 20, light, 3.0, true)
		var hand := core + Vector2.from_angle(end) * r
		c.draw_circle(hand, 4.6, DARK, true, -1.0, true)
		c.draw_circle(hand, 3.0, light, true, -1.0, true)
	if part > 0:
		# Three facets count the signature. The raised, solid one is
		# readable even without colour or the bell.
		for i in range(1, 4):
			var at := core + Vector2(16.0 * (i - 2), -r - (9.0 if i == part else 3.0))
			var facet := PackedVector2Array([at + Vector2.UP * 8, at + Vector2.RIGHT * 5,
					at + Vector2.DOWN * 8, at + Vector2.LEFT * 5, at + Vector2.UP * 8])
			c.draw_colored_polygon(facet.slice(0, 4), light if i == part else DARK)
			c.draw_polyline(facet, DARK, 4.0, true)
			c.draw_polyline(facet, tint, 1.5, true)
		return
	if chime:
		# A single heavy diamond at noon. Reserve the two strokes for a pair.
		var crown := core + Vector2.UP * (r + 1.0)
		var gem := PackedVector2Array([crown + Vector2.UP * 11, crown + Vector2.RIGHT * 7,
				crown + Vector2.DOWN * 9, crown + Vector2.LEFT * 7])
		c.draw_colored_polygon(gem, tint)
		gem.append(gem[0])
		c.draw_polyline(gem, DARK, 3.0, true)
		return
	for i in count:
		var mark := core + Vector2((float(i) - 0.5 * (count - 1)) * 8.0, -r)
		c.draw_line(mark + Vector2(0, 5), mark - Vector2(0, 11), DARK, 7.0, true)
		c.draw_line(mark + Vector2(0, 3), mark - Vector2(0, 9), tint, 3.0, true)

## A ring on the kneeling boss's core while a riposte is possible.
func _paint_core(c: Control) -> void:
	if not bool(_view.get("riposte_ready", false)) or not _view.has("riposte_pos"):
		return
	var core: Vector2 = _view["riposte_pos"]
	var pulse := _pulse(9.0, 0.6)
	c.draw_arc(core, 30.0 + 6.0 * (1.0 - pulse), 0.0, TAU, 40, DARK, 6.0, true)
	c.draw_arc(core, 30.0 + 6.0 * (1.0 - pulse), 0.0, TAU, 40, ThemeKit.AMBER, 3.0, true)
