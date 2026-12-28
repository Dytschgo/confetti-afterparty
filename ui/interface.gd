extends CanvasLayer
## Confetti Afterparty interface (modern metallic art direction).
##
## The game creates this with new(), adds it to the tree, connects `action`, and calls
## render(state) whenever gameplay publishes state. The UI only renders view state and emits
## actions; the game owns mode changes, mouse capture and persistence.
##
## Automation: every menu button has a stable name (StartButton, ResumeButton,
## SettingsButton, QuitButton, BackButton, Upgrade_<id>, VolumeSlider,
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
const Controls = preload("res://game/controls.gd")
const Glyph := preload("res://ui/glyph.gd")
const PartyTitle := preload("res://ui/party_title.gd")
const FallingPaper := preload("res://ui/falling_paper.gd")

const GAME_MODES := ["play", "pause", "shop"]
const SUB_MODES := ["settings"]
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
var _party: PartyTitle
var _paper: FallingPaper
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
	hud.update(state)
	var calm := bool(state.get("low_graphics", false)) or bool(state.get("reduce_motion", false))
	if _paper.still != calm:
		_paper.still = calm
		_party.still = calm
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
	_paper = FallingPaper.new()
	_backdrop.add_child(_paper)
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
	m.add_theme_constant_override("margin_top", 40)
	m.add_theme_constant_override("margin_bottom", 48)
	s.add_child(m)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.custom_minimum_size.x = 500
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	_party = PartyTitle.new()
	v.add_child(_party)
	_gap(v, 26)
	var menu := VBoxContainer.new()
	menu.name = "Menu"
	menu.custom_minimum_size.x = 330
	menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	menu.add_theme_constant_override("separation", 16)
	v.add_child(menu)
	_start_button = _button(menu, "StartButton", "New game", "QuietRow", "new_game")
	_campaign_resume = _button(menu, "ResumeButton", "Continue", "QuietRow", "resume_game")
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
	var v := Quiet.dock(_screen("confirm_new"), 500)
	_label(v, "Heading", "Start a new game")
	_gap(v, 10)
	var confirm := _fresh_start(v, "ConfirmButton", "Keep my collectibles", "confirm_new", true)
	_gap(v, 4)
	var clean := _fresh_start(v, "CleanSlateButton", "Erase everything", "confirm_clean_slate", false)
	_gap(v, 18)
	_cancel_new = _button(v, "CancelButton", "Cancel", "QuietRow", "cancel_new")
	_chain([confirm, clean, _cancel_new])


## One way to begin again. The icons say what stays and what goes.
func _fresh_start(parent: Control, id: String, text: String, event: String, keeps: bool) -> Button:
	var b := _button(parent, id, "", "QuietRow", event)
	b.custom_minimum_size.y = 128
	b.accessibility_name = text + (": rooms, cash and upgrades start over, collectibles stay" if keeps else ": rooms, cash, upgrades and collectibles start over")
	var title := _label(b, "CardTitle", text)
	title.add_theme_font_size_override("font_size", 23)
	title.position = Vector2(22, 14)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parts := [["trophy", "Collectibles", keeps], ["rooms", "Rooms", false], ["cash", "Cash", false], ["bolt", "Upgrades", false]]
	for i in parts.size():
		var stays: bool = parts[i][2]
		var icon := Glyph.new(parts[i][0], 30, P.TEAL_LIGHT if stays else Color(P.STEEL, 0.55))
		icon.struck = not stays
		icon.position = Vector2(56 + i * 100 - 15, 54)
		b.add_child(icon)
		if stays:
			var tick := Glyph.new("check", 16, P.AMBER)
			tick.position = icon.position + Vector2(26, -6)
			b.add_child(tick)
		var word := _label(b, "Muted", parts[i][1])
		word.add_theme_font_size_override("font_size", 14)
		word.add_theme_color_override("font_color", P.IVORY if stays else P.STEEL)
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		word.position = Vector2(56 + i * 100 - 50, 92)
		word.size = Vector2(100, 20)
		word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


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
	var quit := _button(v, "QuitButton", "Save and quit", "QuietRow", "quit")
	_chain([resume, settings, quit])


func _build_settings() -> void:
	var s := _screen("settings")
	var v := Quiet.dock(s, 560)
	_label(v, "Heading", "Settings")
	# For the pointer, as in the pause menu. The keyboard has Esc.
	Quiet.cross(s, 560, _emit.bind("back", null))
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
		Controls.focus(_default_focus("title"))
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
		"settings":
			if old == "title":
				_context = "night"
			elif old in GAME_MODES or old == "":
				_context = "game" if old != "" else "night"
		_:
			_context = "game"
	_backdrop.visible = _context != "game"
	# Pause, shop and settings keep the HUD dimmed behind.
	hud.visible = _context == "game"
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
		Controls.focus(target)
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
