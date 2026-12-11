extends CanvasLayer
## Confetti Afterparty interface ("Late Checkout" art direction).
##
## The game creates this with new(), adds it to the tree, connects `action`, and calls
## render(state) whenever gameplay publishes state. The UI only renders view state and emits
## actions; the game owns mode changes, mouse capture, Escape/E/B and persistence.
##
## Automation: every menu button has a stable name (StartButton, ResumeButton,
## SettingsButton, PhotosButton, QuitButton, BackButton, Upgrade_<id>, VolumeSlider,
## SensitivitySlider, LowGraphicsToggle). Only the active screen is attached to the tree,
## so find_child(name, true, false) returns the visible control for the current mode.
## Inactive screens are detached at the end of the frame in which the mode changes.
## Screens switch instantly (no fade) so focus, clicks and screenshots are never mid-transition.

signal action(name: String, value: Variant)

const P := preload("ui_theme.gd")
const Art := preload("ui_art.gd")
const Hud := preload("hud.gd")

const GAME_MODES := ["play", "pause", "shop"]
const SUB_MODES := ["settings", "photos"]

var root: Control
var hud: Hud

var _backdrop: Art.Backdrop
var _dim: ColorRect
var _host: Control
var _screens := {}
var _mode := ""
var _context := "night"
var _focus_memory := {}
var _built := false
var _detach_queued := false

# Title
var _start_button: Button
# Pause
var _pause_room: Label
var _pause_stats: Label
# Settings
var _volume: HSlider
var _volume_value: Label
var _sensitivity: HSlider
var _sensitivity_value: Label
var _low: CheckButton
var _low_value: Label
# Shop
var _shop_cash: Label
var _shop_grid: GridContainer
var _shop_back: Button
var _cards := {}
# Photos
var _prints := {}
# Ending
var _end_cleaned: Label
var _end_cash: Label
var _end_relics: Label
var _end_title: Label


func _init() -> void:
	name = "Interface"
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_ensure_built()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# Detached screens are not freed with the tree; free them explicitly.
		for screen in _screens.values():
			if is_instance_valid(screen) and screen.get_parent() == null:
				screen.free()


## Publishes the current game state to the interface. Safe to call every frame and
## re-entrantly from an `action` handler.
func render(state: Dictionary) -> void:
	_ensure_built()
	root.visible = true
	var mode := str(state.get("mode", "title"))
	_update_title(state)
	_update_pause(state)
	_update_settings(state)
	_update_shop(state)
	_update_photos(state)
	_update_ending(state)
	hud.update(state)
	_backdrop.animate = not bool(state.get("low_graphics", false))
	if mode != _mode:
		_switch(mode)


## Returns the attached, visible button with this name, or null.
func get_button(button_name: String) -> BaseButton:
	var node := _host.find_child(button_name, true, false) as BaseButton
	return node if node and node.is_visible_in_tree() else null


## Window-space centre of a control, suitable for Input.parse_input_event mouse clicks.
func click_position(control: Control) -> Vector2:
	var canvas_point := control.get_global_transform_with_canvas() * (control.size / 2.0)
	return control.get_viewport().get_final_transform() * canvas_point


func current_mode() -> String:
	return _mode


# -- Construction ------------------------------------------------------------

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	root = Control.new()
	root.name = "Root"
	root.theme = P.build()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	root.owner = self

	_backdrop = Art.Backdrop.new()
	_backdrop.name = "Backdrop"
	root.add_child(_backdrop)
	hud = Hud.new()
	root.add_child(hud)
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(P.PETROL_INK, 0.66)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_dim)
	_host = Control.new()
	_host.name = "Screens"
	_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_host)
	for node in [_backdrop, hud, _dim, _host]:
		node.owner = self
	_own(hud, hud)

	_build_title()
	_build_pause()
	_build_settings()
	_build_shop()
	_build_photos()
	_build_ending()
	for screen in _screens.values():
		_own(screen, screen)


func _own(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		_own(child, owner_node)


func _screen(mode: String) -> Control:
	var s := Control.new()
	s.name = mode.capitalize() + "Screen"
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screens[mode] = s
	return s


func _centered(parent: Control) -> CenterContainer:
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(c)
	return c


func _paper(parent: Control, width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "PaperPanel"
	panel.custom_minimum_size.x = width
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	return v


func _label(parent: Control, variation: String, text: String, wrap := false) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.text = text
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _button(parent: Control, id: String, text: String, variation: String, event: String, value: Variant = null) -> Button:
	var b := Button.new()
	b.name = id
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 52)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(_emit.bind(event, value))
	parent.add_child(b)
	return b


## Sliders have no focus stylebox of their own; give them the same ring as buttons.
func _focus_ring(control: Control) -> void:
	var ring := Panel.new()
	ring.name = "FocusRing"
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.add_theme_stylebox_override("panel", P.focus_box(P.FOCUS_LIGHT, 8))
	ring.visible = false
	control.add_child(ring)
	control.focus_entered.connect(func() -> void: ring.visible = true)
	control.focus_exited.connect(func() -> void: ring.visible = false)


func _gap(parent: Control, height: float) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


## Vertical menus wrap around at the ends and never jump sideways out of the list.
func _chain(buttons: Array) -> void:
	for i in buttons.size():
		var b: Control = buttons[i]
		b.focus_neighbor_left = NodePath(".")
		b.focus_neighbor_right = NodePath(".")
	var first: Control = buttons[0]
	var last: Control = buttons[-1]
	first.focus_neighbor_top = first.get_path_to(last)
	last.focus_neighbor_bottom = last.get_path_to(first)


func _build_title() -> void:
	var s := _screen("title")
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 104)
	m.add_theme_constant_override("margin_top", 56)
	m.add_theme_constant_override("margin_bottom", 64)
	s.add_child(m)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.custom_minimum_size.x = 520
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	_label(v, "EyebrowDark", "EVENTS LEVEL  ·  2:14 AM  ·  LATE CHECKOUT")
	var title := _label(v, "DisplayDark", "Confetti\nAfterparty")
	title.add_theme_constant_override("line_spacing", -14)
	_label(v, "BodyDark", "The party is over. The confetti is not.", true)
	_gap(v, 22)
	var menu := VBoxContainer.new()
	menu.name = "Menu"
	menu.custom_minimum_size.x = 300
	menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	menu.add_theme_constant_override("separation", 12)
	v.add_child(menu)
	_start_button = _button(menu, "StartButton", "Start shift", "DarkPrimaryButton", "start")
	var settings := _button(menu, "SettingsButton", "Settings", "DarkGhostButton", "settings")
	var quit := _button(menu, "QuitButton", "Quit", "DarkGhostButton", "quit")
	_chain([_start_button, settings, quit])
	_gap(v, 14)
	_label(v, "MutedDark", "Arrow keys or mouse to choose  ·  Enter to confirm")


func _build_pause() -> void:
	var s := _screen("pause")
	var v := _paper(_centered(s), 440)
	_label(v, "Eyebrow", "PAUSED")
	_pause_room = _label(v, "Heading", "", true)
	_pause_stats = _label(v, "Muted", "", true)
	v.add_child(Art.PrintStrip.new())
	_gap(v, 2)
	var resume := _button(v, "ResumeButton", "Resume", "", "resume")
	var settings := _button(v, "SettingsButton", "Settings", "GhostButton", "settings")
	var photos := _button(v, "PhotosButton", "Room photos", "GhostButton", "photos")
	var quit := _button(v, "QuitButton", "Save and quit", "GhostButton", "quit")
	_chain([resume, settings, photos, quit])
	_label(v, "Muted", "Esc returns to the floor").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_settings() -> void:
	var s := _screen("settings")
	var v := _paper(_centered(s), 600)
	_label(v, "Eyebrow", "SETTINGS")
	_label(v, "Heading", "Comfort and display")
	v.add_child(Art.PrintStrip.new())
	_gap(v, 4)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 22)
	v.add_child(grid)
	_volume = _slider(grid, "VolumeSlider", "Volume", 0.0, 1.0, 0.05, "volume")
	_volume_value = _value_label(grid)
	_sensitivity = _slider(grid, "SensitivitySlider", "Mouse sensitivity", 0.25, 2.0, 0.05, "sensitivity")
	_sensitivity_value = _value_label(grid)
	_label(grid, "PaperBody", "Low graphics")
	_low = CheckButton.new()
	_low.name = "LowGraphicsToggle"
	_low.focus_mode = Control.FOCUS_ALL
	_low.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_low.set("accessibility_name", "Low graphics")
	_low.toggled.connect(func(on: bool) -> void: _emit("low_graphics", on))
	grid.add_child(_low)
	_low_value = _value_label(grid)
	_label(v, "Muted", "Low graphics trims particles, lighting and menu motion for older hardware.", true)
	_gap(v, 4)
	var footer := HBoxContainer.new()
	v.add_child(footer)
	_label(footer, "Muted", "Esc goes back").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := _button(footer, "BackButton", "Back", "", "back")
	back.custom_minimum_size.x = 160
	_volume.focus_neighbor_top = _volume.get_path_to(back)
	back.focus_neighbor_bottom = back.get_path_to(_volume)
	back.focus_neighbor_top = back.get_path_to(_low)
	_low.focus_neighbor_bottom = _low.get_path_to(back)


func _slider(grid: GridContainer, id: String, text: String, lo: float, hi: float, step: float, event: String) -> HSlider:
	var l := _label(grid, "PaperBody", text)
	l.custom_minimum_size.x = 180
	var slider := HSlider.new()
	slider.name = id
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.focus_mode = Control.FOCUS_ALL
	slider.custom_minimum_size = Vector2(230, 32)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.set("accessibility_name", text)
	slider.value_changed.connect(func(v: float) -> void: _emit(event, v))
	grid.add_child(slider)
	_focus_ring(slider)
	return slider


func _value_label(grid: GridContainer) -> Label:
	var l := _label(grid, "CardCost", "")
	l.custom_minimum_size.x = 72
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return l


func _build_shop() -> void:
	var s := _screen("shop")
	var v := _paper(_centered(s), 1100)
	var head := HBoxContainer.new()
	v.add_child(head)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	_label(titles, "Eyebrow", "CLEANUP STATION  ·  SUPPLIES")
	_label(titles, "Heading", "Upgrade your kit")
	var wallet := VBoxContainer.new()
	wallet.add_theme_constant_override("separation", 0)
	head.add_child(wallet)
	_label(wallet, "Eyebrow", "CASH").horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_shop_cash = _label(wallet, "Stat", "$0")
	_shop_cash.name = "ShopCash"
	_shop_cash.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(Art.PrintStrip.new())
	_gap(v, 2)
	_shop_grid = GridContainer.new()
	_shop_grid.name = "Upgrades"
	_shop_grid.columns = 3
	v.add_child(_shop_grid)
	_gap(v, 2)
	var footer := HBoxContainer.new()
	v.add_child(footer)
	_label(footer, "Muted", "Click or press Enter to buy  ·  B or Esc to close").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_back = _button(footer, "BackButton", "Back to the floor", "GhostButton", "back")
	_shop_back.custom_minimum_size.x = 220


func _make_card(id: String) -> Dictionary:
	var b := Button.new()
	b.name = "Upgrade_" + id
	b.theme_type_variation = "UpgradeCard"
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(330, 150)
	b.pressed.connect(func() -> void: _emit("buy", id))
	_shop_grid.add_child(b)
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 16)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 12)
	b.add_child(m)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	m.add_child(row)
	var icon_well := PanelContainer.new()
	icon_well.theme_type_variation = "SlotEmpty"
	icon_well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_well.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon_well)
	var icon := Art.ItemIcon.new(id, 56)
	icon_well.add_child(icon)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	row.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var title := _label(top, "CardTitle", "")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	var level := _label(top, "Eyebrow", "")
	var detail := _label(v, "Muted", "", true)
	detail.max_lines_visible = 2
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bottom)
	var cost := _label(bottom, "CardCost", "")
	var status := _label(bottom, "Muted", "")
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.clip_text = true
	for l in [title, level, detail, cost, status]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.owner = _screens["shop"]
	_own(b, _screens["shop"])
	var card := {"button": b, "title": title, "level": level, "detail": detail, "cost": cost, "status": status, "icon": icon}
	_cards[id] = card
	return card


func _build_photos() -> void:
	var s := _screen("photos")
	var center := _centered(s)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)
	var eyebrow := _label(v, "EyebrowDark", "ROOM PHOTOS  ·  BEFORE AND AFTER")
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var heading := _label(v, "HeadingDark", "Look what you did to the place")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gap(v, 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 44)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	_prints["before"] = _print(row, "Before", "when you clocked in", -1.4)
	_prints["after"] = _print(row, "After", "when the floor came clean", 1.1)
	_gap(v, 12)
	var back := _button(v, "BackButton", "Back", "DarkPrimaryButton", "back")
	back.custom_minimum_size.x = 220
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _print(parent: Control, caption: String, sub: String, tilt_degrees: float) -> Dictionary:
	# Containers reset rotation, so the tilted print sits inside a plain holder.
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "PrintFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.rotation_degrees = tilt_degrees
	holder.add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	frame.add_child(v)
	var well := Panel.new()
	well.custom_minimum_size = Vector2(448, 252)
	var well_box := StyleBoxFlat.new()
	well_box.bg_color = P.PETROL_DEEP
	well.add_theme_stylebox_override("panel", well_box)
	v.add_child(well)
	var empty := Label.new()
	empty.theme_type_variation = "MutedDark"
	empty.text = "No photo yet\nClear this room to develop it"
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	well.add_child(empty)
	var picture := TextureRect.new()
	picture.name = caption + "Photo"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	well.add_child(picture)
	var cap := HBoxContainer.new()
	v.add_child(cap)
	_label(cap, "CardTitle", caption)
	var sub_label := _label(cap, "Muted", sub)
	sub_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var fit := func() -> void:
		var min_size := frame.get_combined_minimum_size()
		frame.size = min_size
		frame.pivot_offset = min_size / 2.0
		holder.custom_minimum_size = min_size
	frame.minimum_size_changed.connect(fit)
	fit.call()
	return {"picture": picture, "empty": empty}


func _build_ending() -> void:
	var s := _screen("ending")
	var v := _paper(_centered(s), 820)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	v.add_child(top)
	var trophy_well := PanelContainer.new()
	trophy_well.theme_type_variation = "SlotOwned"
	trophy_well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(trophy_well)
	trophy_well.add_child(Art.ItemIcon.new("crown", 128))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 6)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(words)
	_label(words, "Eyebrow", "SHIFT COMPLETE  ·  SUNRISE")
	_end_title = _label(words, "Display", "Lane's clean.\nSun's up.")
	_end_title.add_theme_constant_override("line_spacing", -10)
	_label(words, "Body", "The fan lane is clear. Keep cleaning for a full room clear and photo.", true)
	v.add_child(Art.PrintStrip.new())
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 14)
	v.add_child(stats)
	_end_cleaned = _stat(stats, "pieces cleaned here")
	_end_cash = _stat(stats, "cash on hand")
	_end_relics = _stat(stats, "shift milestones")
	_gap(v, 4)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	v.add_child(buttons)
	var photos := _button(buttons, "PhotosButton", "See before and after", "", "photos")
	photos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var resume := _button(buttons, "ResumeButton", "Keep cleaning", "GhostButton", "resume")
	resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var quit := _button(buttons, "QuitButton", "Save and quit", "GhostButton", "quit")
	quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for b in [photos, resume, quit]:
		b.focus_neighbor_top = NodePath(".")
		b.focus_neighbor_bottom = NodePath(".")
	photos.focus_neighbor_left = photos.get_path_to(quit)
	quit.focus_neighbor_right = quit.get_path_to(photos)


func _stat(parent: Control, caption: String) -> Label:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "StatPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	panel.add_child(v)
	var value := _label(v, "Stat", "")
	_label(v, "Muted", caption)
	return value


# -- Updates -------------------------------------------------------------------

func _update_title(s: Dictionary) -> void:
	_start_button.text = "Continue shift" if bool(s.get("has_save", false)) else "Start shift"


func _update_pause(s: Dictionary) -> void:
	_pause_room.text = str(s.get("room", ""))
	_pause_stats.text = "%s of %s pieces cleaned\n%s cash  ·  bag %s / %s" % [
		P.count(int(s.get("cleaned", 0))), P.count(int(s.get("total", 0))), P.money(int(s.get("cash", 0))),
		P.count(int(s.get("bag", 0))), P.count(int(s.get("capacity", 0)))]


func _update_settings(s: Dictionary) -> void:
	var volume := float(s.get("volume", 1.0))
	var sensitivity := float(s.get("sensitivity", 1.0))
	if not is_equal_approx(_volume.value, volume):
		_volume.set_value_no_signal(volume)
	if not is_equal_approx(_sensitivity.value, sensitivity):
		_sensitivity.set_value_no_signal(sensitivity)
	_volume_value.text = "%d%%" % int(round(volume * 100.0))
	_sensitivity_value.text = "%.2f×" % sensitivity
	var low := bool(s.get("low_graphics", false))
	if _low.button_pressed != low:
		_low.set_pressed_no_signal(low)
	_low_value.text = "On" if low else "Off"


func _update_shop(s: Dictionary) -> void:
	var cash := int(s.get("cash", 0))
	_shop_cash.text = P.money(cash)
	var seen := {}
	var index := 0
	for u in s.get("upgrades", []):
		var id := str(u.get("id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		var card: Dictionary = _cards[id] if _cards.has(id) else _make_card(id)
		var b: Button = card.button
		if b.get_index() != index:
			_shop_grid.move_child(b, index)
		index += 1
		b.visible = true
		var cost := int(u.get("cost", 0))
		var level := int(u.get("level", 0))
		var maxed := bool(u.get("owned", false))
		var available := bool(u.get("available", false))
		(card.title as Label).text = str(u.get("name", id))
		(card.level as Label).text = ("LV %d" % level) if level > 0 else ""
		(card.detail as Label).text = str(u.get("detail", ""))
		var cost_label: Label = card.cost
		var status: Label = card.status
		if maxed:
			cost_label.text = "Maxed"
			status.text = "Fully upgraded"
		else:
			cost_label.text = P.money(cost)
			if available:
				status.text = "Ready to buy"
			elif bool(u.get("locked_by_tool", false)):
				status.text = "Get the Lobby Vac first"
			elif cash < cost:
				status.text = "Need %s more" % P.money(cost - cash)
			else:
				status.text = "Unavailable"
		cost_label.modulate = Color.WHITE if available or maxed else Color(1, 1, 1, 0.55)
		status.add_theme_color_override("font_color", P.PETROL if available else P.INK_MUTED)
		(card.icon as Art.ItemIcon).owned = maxed or available or level > 0
		b.disabled = maxed or not available
		b.tooltip_text = ""
		b.set("accessibility_name", "%s, %s, %s" % [card.title.text, cost_label.text, status.text])
	for id in _cards:
		if not seen.has(id):
			(_cards[id].button as Button).visible = false


func _update_photos(s: Dictionary) -> void:
	for key in ["before", "after"]:
		var tex: Variant = s.get(key + "_photo", null)
		var p: Dictionary = _prints[key]
		var picture: TextureRect = p.picture
		picture.texture = tex as Texture2D if tex is Texture2D else null
		(p.empty as Label).visible = picture.texture == null


func _update_ending(s: Dictionary) -> void:
	_end_cleaned.text = "%s / %s" % [P.count(int(s.get("cleaned", 0))), P.count(int(s.get("total", 0)))]
	_end_cash.text = P.money(int(s.get("cash", 0)))
	var finds := int(bool(s.get("relic", false))) + int(bool(s.get("remote", false))) + int(bool(s.get("fan", false)))
	_end_relics.text = "%d / 3" % finds


# -- Mode switching and focus -------------------------------------------------------

func _switch(mode: String) -> void:
	var old := _mode
	var viewport := get_viewport()
	var focused: Control = viewport.gui_get_focus_owner() if viewport else null
	if old != "" and _screens.has(old) and focused and _screens[old].is_ancestor_of(focused):
		_focus_memory[old] = focused
	_mode = mode

	match mode:
		"title":
			_context = "night"
		"ending":
			_context = "sunrise"
		"settings", "photos":
			if old == "title":
				_context = "night"
			elif old == "ending":
				_context = "sunrise"
			elif old in GAME_MODES or old == "":
				_context = "game" if old != "" else "night"
		_:
			_context = "game"
	_backdrop.visible = _context != "game"
	_backdrop.variant = "sunrise" if _context == "sunrise" else "night"
	# Photos get the whole stage; pause, shop and settings keep the HUD dimmed behind.
	hud.visible = _context == "game" and mode != "photos"
	_dim.visible = _context == "game" and mode != "play"

	for m in _screens:
		var screen: Control = _screens[m]
		if m == mode:
			if screen.get_parent() == null:
				_host.add_child(screen)
				screen.owner = self
			screen.visible = true
		elif screen.get_parent() != null:
			screen.visible = false
			_queue_detach()

	if focused and is_instance_valid(focused) and focused.is_inside_tree() and not focused.is_visible_in_tree():
		focused.release_focus()
	if not _screens.has(mode):
		var owner_now: Control = viewport.gui_get_focus_owner() if viewport else null
		if owner_now and root.is_ancestor_of(owner_now):
			owner_now.release_focus()
		return

	var target: Control = null
	if old in SUB_MODES and _focus_memory.has(mode):
		var remembered: Variant = _focus_memory[mode]
		if is_instance_valid(remembered) and (remembered as Control).is_visible_in_tree():
			target = remembered
	if target == null:
		target = _default_focus(mode)
	if target:
		target.grab_focus()



func _default_focus(mode: String) -> Control:
	match mode:
		"title":
			return _start_button
		"pause":
			return _screens.pause.find_child("ResumeButton", true, false)
		"settings":
			return _volume
		"shop":
			# First card the player can buy; with nothing affordable, rest on Back so
			# Enter never lands on a dead card.
			for b in _shop_grid.get_children():
				if b.visible and not (b as Button).disabled:
					return b
			return _shop_back
		"photos":
			return _screens.photos.find_child("BackButton", true, false)
		"ending":
			return _screens.ending.find_child("PhotosButton", true, false)
	return null


func _queue_detach() -> void:
	if not _detach_queued:
		_detach_queued = true
		_detach_hidden.call_deferred()


func _detach_hidden() -> void:
	_detach_queued = false
	for m in _screens:
		var screen: Control = _screens[m]
		if m != _mode and screen.get_parent() == _host:
			_host.remove_child(screen)


func _emit(event: String, value: Variant = null) -> void:
	action.emit(event, value)
