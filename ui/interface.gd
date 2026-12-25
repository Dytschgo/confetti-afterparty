extends CanvasLayer
## Confetti Afterparty interface (modern metallic art direction).
##
## The game creates this with new(), adds it to the tree, connects `action`, and calls
## render(state) whenever gameplay publishes state. The UI only renders view state and emits
## actions; the game owns mode changes, mouse capture and persistence.
##
## Automation: every menu button has a stable name (StartButton, ResumeButton,
## SettingsButton, PhotosButton, QuitButton, BackButton, Upgrade_<id>, VolumeSlider,
## SensitivitySlider, LowGraphicsToggle, VSyncToggle). Only the active screen is attached to the tree,
## so find_child(name, true, false) returns the visible control for the current mode.
## Inactive screens are detached at the end of the frame in which the mode changes.
## Screens switch instantly (no fade) so focus, clicks and screenshots are never mid-transition.

signal action(name: String, value: Variant)

const P := preload("ui_theme.gd")
const A := preload("ui_assets.gd")
const Art := preload("ui_art.gd")
const Hud := preload("hud.gd")
const SettingsPanel := preload("settings_panel.gd")
const Quiet := preload("res://ui/quiet_list.gd")
const CloseButton := preload("res://ui/close_button.gd")

const GAME_MODES := ["play", "pause", "shop"]
const SUB_MODES := ["settings", "photos"]
# Upgrade row geometry, measured on the approved row art at 76 px tall.
const ROW_HEIGHT := 76.0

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
var _restoring_focus := false

# Title
var _campaign_resume: Button
var _campaign_error: Label
var _cancel_new: Button
var _album_title: Label
var _albums: Array[Button] = []
var _start_button: Button
# Pause
var _pause_room: Label
var _pause_stats: Label
# Settings
var _settings_panel: SettingsPanel
# Shop
var _shop_cash: Label
var _shop_grid: VBoxContainer
var _shop_back: Button
var _vac_card := {}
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
	get_viewport().gui_focus_changed.connect(_on_focus_changed)


func _on_focus_changed(control: Control) -> void:
	if not _restoring_focus and root.is_ancestor_of(control):
		_emit("focus")


func _input(event: InputEvent) -> void:
	if _mode == "confirm_new" and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_emit("cancel_new")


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
	if not _screens.has(_mode):
		return null
	var node := _screens[_mode].find_child(button_name, true, false) as BaseButton
	return node if node and node.is_visible_in_tree() else null


## Window-space centre of a control, suitable for Input.parse_input_event mouse clicks.
func click_position(control: Control) -> Vector2:
	var canvas_point := control.get_global_transform_with_canvas() * (control.size / 2.0)
	return control.get_viewport().get_final_transform() * canvas_point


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
	_dim.color = Color(P.SHADE, 0.7)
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
	_build_confirm_new()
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


## Charcoal dialog frame with the ivory header lip (pause, settings, ending).
func _dialog(parent: Control, width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "Dialog"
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
	b.custom_minimum_size = Vector2(0, 46)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if variation != "":
		b.theme_type_variation = variation
	if variation == "QuietRow":
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		Quiet.follow_pointer(b)
	b.pressed.connect(_emit.bind(event, value))
	parent.add_child(b)
	return b


func _gap(parent: Control, height: float) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


## Places a child by anchors relative to its parent with pixel offsets.
func _pin(parent: Control, child: Control, anchors: Rect2, offsets: Rect2) -> Control:
	child.anchor_left = anchors.position.x
	child.anchor_top = anchors.position.y
	child.anchor_right = anchors.end.x
	child.anchor_bottom = anchors.end.y
	child.offset_left = offsets.position.x
	child.offset_top = offsets.position.y
	child.offset_right = offsets.end.x
	child.offset_bottom = offsets.end.y
	child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(child)
	return child


func _text(variation: String, text := "", align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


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
	m.add_theme_constant_override("margin_left", 84)
	m.add_theme_constant_override("margin_top", 56)
	m.add_theme_constant_override("margin_bottom", 64)
	s.add_child(m)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.custom_minimum_size.x = 500
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	var title := _label(v, "DisplayDark", "Confetti\nAfterparty")
	title.add_theme_constant_override("line_spacing", -18)
	_gap(v, 18)
	var menu := VBoxContainer.new()
	menu.name = "Menu"
	menu.custom_minimum_size.x = 330
	menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	menu.add_theme_constant_override("separation", 5)
	v.add_child(menu)
	_start_button = _button(menu, "StartButton", "New Game", "QuietRow", "new_game")
	_campaign_resume = _button(menu, "ResumeButton", "Resume Game", "QuietRow", "resume_game")
	_campaign_resume.disabled = true
	_campaign_resume.focus_mode = Control.FOCUS_NONE
	var settings := _button(menu, "SettingsButton", "Settings", "QuietRow", "settings")
	var quit := _button(menu, "QuitButton", "Quit", "QuietRow", "quit")
	_chain([_start_button, _campaign_resume, settings, quit])
	_campaign_error = _label(v, "BodyDark", "", true)
	_campaign_error.name = "CampaignError"
	_campaign_error.add_theme_color_override("font_color", P.AMBER)
	_campaign_error.hide()


func _build_confirm_new() -> void:
	var v := Quiet.dock(_screen("confirm_new"), 470)
	_label(v, "Heading", "Start a new game?")
	_gap(v, 4)
	_cancel_new = _button(v, "CancelButton", "Cancel", "QuietRow", "cancel_new")
	var confirm := _button(v, "ConfirmButton", "New run", "QuietRow", "confirm_new")
	_label(v, "MutedDark", "Keeps your collectibles.", true)
	var clean := _button(v, "CleanSlateButton", "Clean slate", "QuietRow", "confirm_clean_slate")
	_label(v, "MutedDark", "Keeps only your settings.", true)
	_chain([_cancel_new, confirm, clean])
	_gap(v, 4)
	_label(v, "MutedDark", "This game is backed up either way.", true)


func _build_pause() -> void:
	var s := _screen("pause")
	var v := Quiet.dock(s, 420)
	_label(v, "Heading", "Paused")
	var where := VBoxContainer.new()
	where.add_theme_constant_override("separation", 2)
	v.add_child(where)
	_pause_room = _label(where, "CardTitle", "", true)
	_pause_stats = _label(where, "Muted", "", true)
	_gap(v, 2)
	var resume := _button(v, "ResumeButton", "Resume shift", "QuietRow", "resume")
	var settings := _button(v, "SettingsButton", "Settings", "QuietRow", "settings")
	var photos := _button(v, "PhotosButton", "Room photos", "QuietRow", "photos")
	var quit := _button(v, "QuitButton", "Save and quit", "QuietRow", "quit")
	_chain([resume, settings, photos, quit])


func _build_settings() -> void:
	var s := _screen("settings")
	var v := Quiet.dock(s, 560)
	var top := HBoxContainer.new()
	v.add_child(top)
	_label(top, "Heading", "Settings").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# For the pointer, as in the pause menu. The keyboard has Esc.
	var cross := CloseButton.new()
	cross.name = "CloseMenu"
	cross.on_metal()
	cross.focus_mode = Control.FOCUS_NONE
	cross.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cross.pressed.connect(_emit.bind("back", null))
	top.add_child(cross)
	_settings_panel = SettingsPanel.new()
	v.add_child(_settings_panel)
	_settings_panel.action.connect(_emit)
	var back := _button(v, "BackButton", "Back", "QuietRow", "back")
	_settings_panel.link_back(back)


func _build_shop() -> void:
	var s := _screen("shop")
	var shell := Panel.new()
	shell.name = "SupplyShell"
	shell.custom_minimum_size = Vector2(980, 560)
	shell.mouse_filter = Control.MOUSE_FILTER_STOP
	shell.add_theme_stylebox_override("panel", A.plate("shop_shell", [0.17, 0.2, 0.17, 0.07], [0, 0, 0, 0]))
	_centered(s).add_child(shell)
	# Header lane: the ivory strip in the top of the shell art.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_pin(shell, head, Rect2(0, 0, 1, 0), Rect2(96, 8, -192, 22))
	var title := _text("InkHeading", "Supplies")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var caps := _text("InkCaps", "CASH ON HAND", HORIZONTAL_ALIGNMENT_RIGHT)
	_shop_cash = _text("InkHeading", "$0", HORIZONTAL_ALIGNMENT_RIGHT)
	_shop_cash.name = "ShopCash"
	for l in [caps, _shop_cash]:
		l.clip_text = false
		l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		head.add_child(l)

	var body := MarginContainer.new()
	for side in ["left", "right"]:
		body.add_theme_constant_override("margin_" + side, 44)
	body.add_theme_constant_override("margin_top", 58)
	body.add_theme_constant_override("margin_bottom", 30)
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shell.add_child(body)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	body.add_child(v)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 26)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(columns)
	_build_vac_card(columns)
	_shop_grid = VBoxContainer.new()
	_shop_grid.name = "Upgrades"
	_shop_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_grid.add_theme_constant_override("separation", 4)
	columns.add_child(_shop_grid)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 20)
	v.add_child(footer)
	_shop_back = _button(footer, "BackButton", "Back to the floor", "GhostButton", "back")
	_shop_back.custom_minimum_size.x = 250
	_label(footer, "Muted", "Click or press Enter to buy  ·  B or Esc to close").size_flags_horizontal = Control.SIZE_EXPAND_FILL


## The Lobby Vac is the tool purchase: a showcase card left of the upgrade rows.
func _build_vac_card(parent: Control) -> void:
	var b := Button.new()
	b.name = "Upgrade_vacuum"
	b.theme_type_variation = "ToolCard"
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(250, 0)
	_connect_shop_card(b, "vacuum")
	parent.add_child(b)
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 18)
	b.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)
	var icon := Art.ItemIcon.new("vacuum", 176)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(icon)
	_gap(v, 6)
	var title := _text("CardTitle", "Lobby Vac", HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_font_size_override("font_size", 24)
	v.add_child(title)
	var status := _text("Muted", "", HORIZONTAL_ALIGNMENT_CENTER)
	status.add_theme_font_size_override("font_size", 16)
	v.add_child(status)
	var cost := _text("CardCost", "", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(cost)
	_vac_card = {"button": b, "title": title, "status": status, "cost": cost, "icon": icon}


func _make_card(id: String) -> Dictionary:
	var b := Button.new()
	b.name = "Upgrade_" + id
	b.theme_type_variation = "UpgradeRow"
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(560, ROW_HEIGHT)
	_connect_shop_card(b, id)
	_shop_grid.add_child(b)
	# Positions follow the row art: icon well, ivory title bar, grey detail bar, price bay.
	var icon := Art.ItemIcon.new(id, 44)
	_pin(b, icon, Rect2(0, 0, 0, 0), Rect2(53, 15, 44, 46))
	var title := _pin(b, _text("InkTitle"), Rect2(0, 0, 1, 0), Rect2(142, 14, -340, 19)) as Label
	var level := _pin(b, _text("InkCaps", "", HORIZONTAL_ALIGNMENT_RIGHT), Rect2(1, 0, 0, 0), Rect2(-190, 14, 56, 19)) as Label
	level.add_theme_color_override("font_color", P.TEAL)
	var detail := _pin(b, _text("InkDetail"), Rect2(0, 0, 1, 0), Rect2(142, 39, -300, 18)) as Label
	var cost := _pin(b, _text("CardCost", "", HORIZONTAL_ALIGNMENT_RIGHT), Rect2(1, 0, 0, 0), Rect2(-110, 9, 92, 28)) as Label
	var status := _pin(b, _text("Muted", "", HORIZONTAL_ALIGNMENT_RIGHT), Rect2(1, 0, 0, 0), Rect2(-112, 38, 94, 28)) as Label
	status.add_theme_font_size_override("font_size", 12)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.max_lines_visible = 2
	status.clip_text = false
	b.owner = _screens["shop"]
	_own(b, _screens["shop"])
	var card := {"button": b, "title": title, "level": level, "detail": detail, "cost": cost, "status": status, "icon": icon}
	_cards[id] = card
	return card


func _connect_shop_card(button: Button, id: String) -> void:
	button.pressed.connect(_emit.bind("buy", id))
	button.gui_input.connect(func(event: InputEvent) -> void:
		if not button.disabled:
			return
		if event.is_action_pressed(&"ui_accept") or (event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
			_emit("shop_denied"))


func _build_photos() -> void:
	var s := _screen("photos")
	var center := _centered(s)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	center.add_child(v)
	var eyebrow := _label(v, "EyebrowDark", "ROOM PHOTOS  ·  BEFORE AND AFTER")
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var heading := _label(v, "HeadingDark", "Look what you did to the place")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_album_title = heading
	_gap(v, 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 36)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	_prints["before"] = _print(row, "Before", "when you clocked in")
	_prints["after"] = _print(row, "After", "when the floor came clean")
	_gap(v, 8)
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 12)
	v.add_child(tabs)
	_albums = [_button(tabs, "LobbyAlbum", "Hotel Lobby", "DarkGhostButton", "album", 0),
			_button(tabs, "DanceAlbum", "The After Hours", "DarkGhostButton", "album", 1)]
	for tab in _albums:
		tab.custom_minimum_size.x = 230
	var back := _button(tabs, "BackButton", "Back", "DarkGhostButton", "back")
	back.custom_minimum_size.x = 220
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


## Graphite photo mount: the picture shows through the frame's transparent window and
## the caption sits on its brushed lower rail.
func _print(parent: Control, caption: String, sub: String) -> Dictionary:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	parent.add_child(v)
	var frame := Art.Plate.new("photo_frame", Vector2(460, 262))
	frame.draw_art = false
	v.add_child(frame)
	var window := Rect2(0.029, 0.084, 0.941, 0.765)
	var well := ColorRect.new()
	well.color = P.GRAPHITE_DEEP
	frame.place(well, window)
	var empty := Label.new()
	empty.theme_type_variation = "MutedDark"
	empty.text = "No photo yet\nClear this room to develop it"
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	frame.place(empty, window)
	var picture := TextureRect.new()
	picture.name = caption + "Photo"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.place(picture, window.grow(0.006))
	var mount := TextureRect.new()
	mount.texture = A.tex("photo_frame")
	mount.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mount.stretch_mode = TextureRect.STRETCH_SCALE
	frame.place(mount, Rect2(0, 0, 1, 1))
	var cap := _text("InkHeading", caption, HORIZONTAL_ALIGNMENT_CENTER)
	frame.place(cap, Rect2(0.12, 0.865, 0.76, 0.11))
	for c in [well, empty, picture, mount]:
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub_label := _label(v, "MutedDark", sub)
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return {"picture": picture, "empty": empty}


func _build_ending() -> void:
	var s := _screen("ending")
	var center := _centered(s)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(row)
	var v := _dialog(row, 700)
	(v.get_parent() as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_label(v, "Eyebrow", "NEXT STOP  ·  GRAND TOUR")
	_end_title = _label(v, "Display", "Fan lane clear")
	_end_title.add_theme_constant_override("line_spacing", -12)
	_label(v, "Body", "Sell your bag and spend your hotel cash first. Press E at the rear doors for a one-way trip with your upgrades. Clear the room for a photo.", true)
	_gap(v, 2)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 10)
	v.add_child(stats)
	_end_cleaned = _stat(stats, "PIECES CLEANED HERE")
	_end_cash = _stat(stats, "HOTEL CASH")
	_end_relics = _stat(stats, "SHIFT MILESTONES")
	_gap(v, 2)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	v.add_child(buttons)
	var photos := _button(buttons, "PhotosButton", "Room photos", "", "photos")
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
	# Party Crown trophy beside the card.
	for b in [photos, resume, quit]:
		b.add_theme_font_size_override("font_size", 18)
	var crown := Art.ItemIcon.new("crown", 320)
	crown.name = "PartyCrown"
	crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(crown)


func _stat(parent: Control, caption: String) -> Label:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "StatPlate"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	panel.add_child(v)
	var value := _label(v, "Stat", "")
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cap := _label(v, "StatCaption", caption)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return value


# -- Updates -------------------------------------------------------------------

func _update_title(s: Dictionary) -> void:
	if s.get("mode", "title") != "title":
		return
	_campaign_error.text = str(s.get("campaign_error", "")).strip_edges()
	_campaign_error.visible = not _campaign_error.text.is_empty()
	var saved := bool(s.get("has_save", false))
	if _campaign_resume.disabled == (not saved):
		return
	# Re-route the default only when progress changes. Repeated renders
	# must not steal focus from Settings or a deliberate New Game choice.
	var refocus := _mode == "title" and get_viewport().gui_get_focus_owner() in [_start_button, _campaign_resume, null]
	_campaign_resume.disabled = not saved
	_campaign_resume.focus_mode = Control.FOCUS_ALL if saved else Control.FOCUS_NONE
	if refocus:
		_restoring_focus = true
		_default_focus("title").grab_focus()
		_restoring_focus = false


func _update_pause(s: Dictionary) -> void:
	_pause_room.text = str(s.get("room", ""))
	_pause_stats.text = "%s of %s pieces cleaned\n%s cash  ·  bag %s / %s" % [
		P.count(int(s.get("cleaned", 0))), P.count(int(s.get("total", 0))), P.money(int(s.get("cash", 0))),
		P.count(int(s.get("bag", 0))), P.count(int(s.get("capacity", 0)))]


func _update_settings(s: Dictionary) -> void:
	_settings_panel.update_settings(s)


func _update_shop(s: Dictionary) -> void:
	var cash := int(s.get("cash", 0))
	_shop_cash.text = P.money(cash)
	var seen := {}
	var rows: Array[Button] = []
	var index := 0
	var vac_seen := false
	for u in s.get("upgrades", []):
		var id := str(u.get("id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		var cost := int(u.get("cost", 0))
		var level := int(u.get("level", 0))
		var maxed := bool(u.get("owned", false))
		var available := bool(u.get("available", false))
		var status := _status(u, cash)
		if id == "vacuum":
			vac_seen = true
			var vb: Button = _vac_card.button
			vb.visible = true
			(_vac_card.title as Label).text = str(u.get("name", "Lobby Vac"))
			(_vac_card.status as Label).text = "Equipped" if maxed else status
			(_vac_card.status as Label).add_theme_color_override("font_color", P.TEAL_LIGHT if maxed or available else P.STEEL)
			(_vac_card.cost as Label).text = "" if maxed else P.money(cost)
			(_vac_card.icon as Art.ItemIcon).owned = true
			vb.disabled = maxed or not available
			vb.set("accessibility_name", "%s, %s" % [(_vac_card.title as Label).text, (_vac_card.status as Label).text])
			continue
		var card: Dictionary = _cards[id] if _cards.has(id) else _make_card(id)
		var b: Button = card.button
		if b.get_index() != index:
			_shop_grid.move_child(b, index)
		index += 1
		b.visible = true
		rows.append(b)
		(card.title as Label).text = str(u.get("name", id))
		(card.level as Label).text = ("LV %d" % level) if level > 0 else ""
		(card.detail as Label).text = str(u.get("detail", ""))
		var cost_label: Label = card.cost
		var status_label: Label = card.status
		cost_label.text = "Maxed" if maxed else P.money(cost)
		# The price bay is narrow: short statuses only; the full reason stays in the accessibility name.
		status_label.text = "" if maxed else ("Locked" if bool(u.get("locked_by_tool", false)) and not available else status)
		cost_label.modulate = Color.WHITE if available or maxed else Color(1, 1, 1, 0.6)
		status_label.add_theme_color_override("font_color", P.TEAL_LIGHT if available else P.STEEL)
		(card.icon as Art.ItemIcon).owned = true
		b.disabled = maxed or not available
		b.tooltip_text = ""
		b.set("accessibility_name", "%s, %s, %s" % [card.title.text, cost_label.text, status])
	(_vac_card.button as Button).visible = vac_seen
	for id in _cards:
		if not seen.has(id):
			(_cards[id].button as Button).visible = false
	_link_shop_focus(rows)


func _status(u: Dictionary, cash: int) -> String:
	var cost := int(u.get("cost", 0))
	if bool(u.get("available", false)):
		return "Ready to buy"
	if bool(u.get("locked_by_tool", false)):
		return "Get the Lobby Vac first"
	if cash < cost:
		return "Need %s" % P.money(cost - cash)
	return "Unavailable"


## Lobby Vac card on the left, rows in a column, Back underneath.
func _link_shop_focus(rows: Array[Button]) -> void:
	var vac: Button = _vac_card.button
	var back := _shop_back
	var vac_on := vac.visible
	if rows.is_empty():
		return
	for i in rows.size():
		var b := rows[i]
		b.focus_neighbor_left = b.get_path_to(vac) if vac_on else NodePath(".")
		b.focus_neighbor_right = NodePath(".")
		b.focus_neighbor_top = b.get_path_to(rows[i - 1]) if i > 0 else b.get_path_to(back)
		b.focus_neighbor_bottom = b.get_path_to(rows[i + 1]) if i < rows.size() - 1 else b.get_path_to(back)
	vac.focus_neighbor_right = vac.get_path_to(rows[0])
	vac.focus_neighbor_left = NodePath(".")
	vac.focus_neighbor_top = vac.get_path_to(back)
	vac.focus_neighbor_bottom = vac.get_path_to(back)
	back.focus_neighbor_top = back.get_path_to(vac) if vac_on else back.get_path_to(rows[-1])
	back.focus_neighbor_bottom = back.get_path_to(vac) if vac_on else back.get_path_to(rows[0])
	back.focus_neighbor_right = back.get_path_to(rows[-1])
	back.focus_neighbor_left = NodePath(".")


func _update_photos(s: Dictionary) -> void:
	_album_title.text = str(s.get("album_room", "Room photos"))
	# The room on show is the lit one.
	for i in _albums.size():
		_albums[i].theme_type_variation = &"DarkPrimaryButton" if i == int(s.get("album_index", 0)) else &"DarkGhostButton"
	for key in ["before", "after"]:
		var tex: Variant = s.get(key + "_photo", null)
		var p: Dictionary = _prints[key]
		var picture: TextureRect = p.picture
		picture.texture = tex as Texture2D if tex is Texture2D else null
		(p.empty as Label).visible = picture.texture == null
		if key == "before":
			p.empty.text = "No arrival photo saved"
		else:
			var left := int(s.get("album_left", 0))
			p.empty.text = "%s left to clean for this photo" % left if left > 0 else "No clear photo saved"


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
		"title", "confirm_new":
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
		if is_instance_valid(remembered) and (remembered as Control).is_visible_in_tree() and remembered.focus_mode != Control.FOCUS_NONE:
			target = remembered
	if target == null:
		target = _default_focus(mode)
	if target:
		_restoring_focus = true
		target.grab_focus()
		_restoring_focus = false



func _default_focus(mode: String) -> Control:
	match mode:
		"title":
			return _start_button if _campaign_resume.disabled else _campaign_resume
		"confirm_new":
			return _cancel_new
		"pause":
			return _screens.pause.find_child("ResumeButton", true, false)
		"settings":
			return _settings_panel.first()
		"shop":
			# First card the player can buy; with nothing affordable, rest on Back so
			# Enter never lands on a dead card.
			var vac: Button = _vac_card.button
			if vac.visible and not vac.disabled:
				return vac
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
