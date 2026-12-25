extends RefCounted
## Grand Tour supply shop: seven upgrades in the metal shell and row art from ui/interface.gd.
##
## build(game, v) takes the VBox from game._panel(), lifts it out of the generic Dialog plate
## into a full-width shop shell, and fills it with two columns of UpgradeRow buttons plus a
## notes card that explains whichever row has focus. Rows stay focusable when they cannot be
## bought, so keyboard and gamepad can read every tier; Enter on a ready row calls
## game._buy_upgrade(id). game._resume() closes the shop.

const P := preload("res://ui/ui_theme.gd")
const Controls := preload("res://game/controls.gd")
const Tour := preload("res://game/scale/tour.gd")
const A := preload("res://ui/ui_assets.gd")
const Art := preload("res://ui/ui_art.gd")
const BoostArt := preload("res://game/scale/boost_art.gd")

const ORDER := ["motor", "wide", "speed", "bag", "tips", "empty", "shock"]
const MAX_TIER := 4
const SHELL_WIDTH := 1180.0
const ROW_HEIGHT := 76.0
const ROW_GAP := 6
const COLUMN_GAP := 22
const NAMES := {
	"motor": "Motor", "wide": "Big Sweep", "speed": "Fast Motor", "bag": "Roomy Bag",
	"tips": "Tip Jar", "empty": "Easy Empty", "shock": "Shockwave",
}
const PITCH := {
	"motor": "Base power and bag. Resets on prestige.",
	"wide": "Each tier adds 0.15 m of radius.",
	"speed": "Faster pulls. Survives prestige.",
	"bag": "Each tier adds 25% of base capacity.",
	"tips": "Each tier adds 10% to every sale.",
	"empty": "After a sale, sweep to start the boost.",
}
const ICONS := {"wide": "width", "speed": "speed", "bag": "capacity", "tips": "value", "empty": "unload"}

static func build(game, v: VBoxContainer, focus_id := "") -> void:
	var shell := _rehouse(v)
	var tour = game.tour
	var cash := int(tour.cash)
	# Pending credit includes Tip Jar and carried tenths. It can only fund
	# a purchase after the player actually unloads at the station.
	var pending := int(tour.pending_cash())

	# Header lane: the ivory strip along the top of the shell art.
	var head_margin := MarginContainer.new()
	head_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_margin.add_theme_constant_override("margin_left", 52)
	head_margin.add_theme_constant_override("margin_right", 52)
	head_margin.custom_minimum_size.y = 22
	shell.get_child(0).add_child(head_margin)
	shell.get_child(0).move_child(head_margin, 0)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head_margin.add_child(head)
	var title := _text("InkHeading", "Grand Tour supplies")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var coin := preload("res://ui/hud.gd").CashCoin.new()
	coin.custom_minimum_size = Vector2(28, 26)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(coin)
	var purse := _text("InkHeading", P.money(cash), HORIZONTAL_ALIGNMENT_RIGHT)
	purse.name = "ShopCash"
	head.add_child(purse)
	purse.clip_text = false
	purse.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING

	var lede := _text("Muted", "Keep your upgrades across rooms   ·   Prestige or a new tour resets the motor")
	lede.name = "ShopSummary"
	# _workbench supplies an ID only after a successful repeat purchase and
	# checkpoint. The row previews the next tier; this records what was fitted.
	if ORDER.has(focus_id) and game.shop_repeat and tour.upgrade_level(focus_id) > 0:
		lede.text = _receipt(game, focus_id)
		lede.add_theme_color_override("font_color", P.TEAL_LIGHT)
	lede.add_theme_font_size_override("font_size", 14)
	v.add_child(lede)

	# Two columns, filled row by row: left motor/wide/speed/bag, right tips/empty/shock/notes.
	var grid := GridContainer.new()
	grid.name = "Upgrades"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", COLUMN_GAP)
	grid.add_theme_constant_override("v_separation", ROW_GAP)
	v.add_child(grid)
	var notes := _notes_card()
	var rows := {}
	var states := {}
	for id: String in ORDER:
		var level := int(tour.upgrade_level(id))
		var cost := int(tour.upgrade_cost(id))
		var maxed := cost <= 0 or level >= MAX_TIER
		states[id] = {"level": level, "cost": cost, "maxed": maxed, "ready": not maxed and cash >= cost}
		states[id].after_sale = not maxed and cash < cost and cash + pending >= cost
		if id == "shock":
			# Include permanent mastery effects in both the current and next readings.
			var pulls := int(game._charge_cost())
			var radius := float(game._shock_radius())
			states[id].pitch = ("Q   ·   %d pulls   ·   %.2f m radius" % [pulls, radius] if maxed
				else "Q   ·   %d › %d pulls   ·   %.2f › %.2f m" % [pulls, pulls - 2, radius, radius + 0.35])
		else:
			states[id].pitch = PITCH[id]
	# Keep the existing row, tier pips, focus graph and price bay. Sunfire
	# is a finish, never a fifth tier or a second default purchase.
	if int(states.shock.level)==MAX_TIER:
		var q: Dictionary = states.shock
		if tour.temper == Tour.Temper.STAMPED:
			q.finish = true
			q.cost = Tour.TEMPER_PRICE
			q.ready = cash >= q.cost
			q.after_sale = not q.ready and cash + pending >= q.cost
			q.detail = "Sunfire   ·   Gild Q rings"
			q.pitch = "%d pulls   ·   %.2f m   ·   Style only" % [game._charge_cost(), game._shock_radius()]
		elif tour.tempered():
			q.detail = "%d× power   ·   Sunfire fitted" % tour.shock_multiplier()
		elif tour.stage==6 and tour.removed < tour.total() and game.forge:
			q.detail = "Sunfire   ·   %d/3 seals" % game.forge.count_lit()
		elif tour.stage>=6:
			q.detail = "Sunfire   ·   Next tour"
		if q.has("detail") and not (ORDER.has(focus_id) and game.shop_repeat):
			if tour.temper == Tour.Temper.STAMPED:
				lede.text = "Sunfire earned   ·   Select Shockwave to gild Q rings   ·   Cosmetic only   ·   Stays across rooms and tours"
			elif not tour.tempered() and tour.stage==6 and tour.removed < tour.total():
				lede.text = "Sunfire   ·   Optional gold finish   ·   Use Q on the last seal or sweep paper with Q once all three shine"
			elif not tour.tempered():
				lede.text = "Next tour   ·   Earn Sunfire in Ember Foundry with a Shockwave on or after the third seal"
	# Riptide is a separate choice on the existing tier-IV row. Do not
	# turn a repeated confirm on the last ordinary tier into a $24k sale.
	if tour.stage==7 and tour.machine()==7 and int(states.wide.level)==MAX_TIER and game.service:
		var w: Dictionary = states.wide
		var flowing: bool = tour.current_ready(game.service.live)
		if tour.riptide:
			w.detail = "Riptide fitted   ·   +2 m reach" if flowing else "Riptide   ·   Offline"
			w.pitch = "Nautilus   ·   RMB reaches 2 m farther" if flowing else "Restart two pumps each tour."
		elif not flowing:
			w.detail = "Riptide   ·   %d/2 pumps" % game.service.live.count(0)
			w.pitch = "G at dock   ·   Clear two pumps."
		elif game.riptide_wait:
			w.detail = "Riptide   ·   Reopen to fit"
			w.pitch = "New attachment   ·   Reopen shop."
		else:
			w.riptide = true
			w.cost = Tour.RIPTIDE_PRICE
			w.ready = cash>=w.cost
			w.after_sale = not w.ready and cash+pending>=w.cost
			w.detail = "Riptide   ·   +2 m RMB reach"
			w.pitch = "Nautilus   ·   Repump each tour."
			if lede.text.begins_with("Keep your upgrades"):
				lede.text = "Riptide   ·   Nautilus only   ·   Keep the jets forever. Restart two pumps each tour for +2 m RMB reach."
	notes["back"] = _back_note(states, pending, tour.tempered())
	var left := ORDER.slice(0, 4)
	var right := ORDER.slice(4)
	for i in 4:
		var lid: String = left[i]
		rows[lid] = _row(game, lid, states[lid], cash, notes)
		grid.add_child(rows[lid])
		if i < right.size():
			var rid: String = right[i]
			rows[rid] = _row(game, rid, states[rid], cash, notes)
			grid.add_child(rows[rid])
		else:
			grid.add_child(notes.panel)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 20)
	v.add_child(footer)
	var back := Button.new()
	back.name = "BackButton"
	back.text = "Back to cleaning"
	back.theme_type_variation = "GhostButton"
	back.focus_mode = Control.FOCUS_ALL
	back.custom_minimum_size = Vector2(260, 46)
	back.pressed.connect(func() -> void:
		if back.is_visible_in_tree():
			game._resume())
	back.focus_entered.connect(func() -> void: _show_note(notes, "", {}))
	back.mouse_entered.connect(back.grab_focus)
	footer.add_child(back)
	var keep := Button.new()
	keep.name = "KeepShopOpen"
	keep.theme_type_variation = "GhostButton"
	keep.focus_mode = Control.FOCUS_ALL
	keep.custom_minimum_size = Vector2(270, 46)
	keep.toggle_mode = true
	keep.button_pressed = game.shop_repeat
	keep.text = _repeat_text(keep.button_pressed)
	keep.toggled.connect(func(enabled: bool) -> void:
		if not keep.is_visible_in_tree() or not game.shopping:
			return
		game.shop_repeat = enabled
		keep.text = _repeat_text(enabled)
		game.sound.play_ui(&"ui_click"))
	keep.mouse_entered.connect(keep.grab_focus)
	keep.focus_entered.connect(func() -> void:
		_show_note(notes, "", {"title":"Keep shop open", "body":"Stay here after each purchase."}))
	footer.add_child(keep)
	var hint := _text("Muted", "Enter or A to select   ·   B or Esc to close", HORIZONTAL_ALIGNMENT_RIGHT)
	hint.name = "ShopHint"
	if pending > 0:
		hint.text = "B or Esc to close   ·   E to unload +%s   ·   Then %s" % [P.money(pending), P.money(cash + pending)]
	hint.add_theme_font_size_override("font_size", 14)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(hint)

	_link_focus(rows, left, right, back, keep)

	# Never move repeated confirm input to another product, even on the final tier.
	var target: Control = back
	if rows.has(focus_id):
		target = rows[focus_id]
	else:
		for id: String in ORDER:
			if states[id].ready and not states[id].maxed:
				target = rows[id]
				break
	for line: Label in v.find_children("*", "Label", true, false):
		line.text = Controls.say(line.text)
	target.grab_focus()
	if target == back:
		_show_note(notes, "", {})


static func _repeat_text(enabled: bool) -> String:
	return "Keep shop open   ·   On" if enabled else "Keep shop open   ·   Off"


static func _receipt(game, id: String) -> String:
	var tour = game.tour
	var level := int(tour.upgrade_level(id))
	if id=="wide" and tour.stage==7 and tour.riptide:
		return "Riptide fitted   ·   Nautilus RMB reaches 2 m farther   ·   Restart two pumps each tour"
	if id=="shock" and tour.tempered():
		return "Fitted   ·   Sunfire   ·   Permanent gold Q rings   ·   Power unchanged"
	var effect := _effect(id, level)
	if id == "motor":
		effect = P.count(tour.power_for_motor(level)) + " per pulse"
	elif id == "shock":
		effect = "%d× power   ·   %d pulls   ·   %.2f m radius" % [
			tour.shock_multiplier(), game._charge_cost(), game._shock_radius()]
	var next := "MAX" if level == MAX_TIER else "Next " + P.money(tour.upgrade_cost(id))
	return "Fitted   ·   %s %d/%d   ·   %s   ·   %s" % [NAMES[id], level, MAX_TIER, effect, next]


## Swaps the generic Dialog plate for the shop shell, keeping the caller's VBox.
static func _rehouse(v: VBoxContainer) -> PanelContainer:
	var plate := v.get_parent()
	var holder: Node = plate.get_parent() if plate else null
	var shell := PanelContainer.new()
	shell.name = "TourShop"
	shell.custom_minimum_size.x = SHELL_WIDTH
	shell.mouse_filter = Control.MOUSE_FILTER_STOP
	# Content margins put the header in the ivory strip (y 8..30) and the body below the rim.
	shell.add_theme_stylebox_override("panel", A.plate("shop_shell", [0.17, 0.2, 0.17, 0.07], [44, 8, 44, 30]))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 28)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shell.add_child(stack)
	if plate:
		plate.remove_child(v)
	stack.add_child(v)
	v.add_theme_constant_override("separation", 12)
	if holder:
		holder.add_child(shell)
		holder.remove_child(plate)
		plate.queue_free()
	return shell


static func _row(game, id: String, s: Dictionary, cash: int, notes: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Upgrade_" + id
	b.theme_type_variation = "UpgradeRow"
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = not s.ready
	# Local to this workshop. Lift the metal behind the dark detail text
	# without changing the hotel theme, the teal focus rim or the price tint.
	if b.disabled:
		b.add_theme_stylebox_override("disabled", A.plate("shop_row",
			[0.235, 0.2, 0.22, 0.2], [0, 0, 0, 0], Color(0.88, 0.88, 0.88)))
	# Positions follow the row art: icon well, ivory title bar, grey detail bar, price bay.
	_pin(b, _icon(id, int(s.level)), Rect2(0, 0, 0, 0), Rect2(53, 15, 44, 46))
	var title := _pin(b, _text("InkTitle", NAMES[id]), Rect2(0, 0, 1, 0), Rect2(142, 14, -426, 19)) as Label
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# The pips and tier refer to the installed equipment, even after changing rooms.
	var owned := _text("InkTitle", "Owned %d/%d" % [int(s.level), MAX_TIER] if int(s.level) > 0 else "Base", HORIZONTAL_ALIGNMENT_RIGHT)
	owned.name = "TierOwned"
	owned.add_theme_font_size_override("font_size", 13)
	_pin(b, owned, Rect2(1, 0, 0, 0), Rect2(-278, 14, 70, 19))
	var pips := Pips.new()
	pips.level = int(s.level)
	_pin(b, pips, Rect2(1, 0, 0, 0), Rect2(-200, 17, 68, 13))
	var detail := _pin(b, _text("InkDetail", _detail(game.tour, id, int(s.level))), Rect2(0, 0, 1, 0), Rect2(142, 39, -276, 18)) as Label
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if s.has("detail"):
		detail.text = s.detail
	var cost := _pin(b, _text("CardCost", "", HORIZONTAL_ALIGNMENT_RIGHT), Rect2(1, 0, 0, 0), Rect2(-112, 9, 94, 28)) as Label
	var status := _pin(b, _text("Muted", "", HORIZONTAL_ALIGNMENT_RIGHT), Rect2(1, 0, 0, 0), Rect2(-114, 40, 96, 22)) as Label
	cost.name = "TierPrice"
	status.name = "TierStatus"
	status.add_theme_font_size_override("font_size", 12)
	var jet: bool = s.get("riptide",false)
	var optional := jet or bool(s.get("finish",false))
	if optional:
		cost.text = P.money(int(s.cost))
		cost.add_theme_font_size_override("font_size",17)
		status.text = ("Fit jets" if jet else "Gild Q") if s.ready else ("Unload first" if s.after_sale else "Need " + P.money(int(s.cost)-cash))
	elif s.maxed:
		cost.text = "MAX"
		cost.add_theme_color_override("font_color", P.TEAL_LIGHT)
		status.text = "Fully fitted"
	else:
		var caption := _text("Muted", "NEXT", HORIZONTAL_ALIGNMENT_RIGHT)
		caption.name = "TierNext"
		caption.add_theme_font_size_override("font_size", 11)
		caption.add_theme_color_override("font_color", P.TEAL_LIGHT)
		_pin(b, caption, Rect2(1, 0, 0, 0), Rect2(-112, 7, 94, 14))
		cost.offset_top = 21
		cost.offset_bottom = 42
		cost.add_theme_font_size_override("font_size", 17)
		status.offset_top = 42
		cost.text = P.money(int(s.cost))
		status.text = "Ready" if s.ready else "Need " + P.money(int(s.cost) - cash)
		if s.after_sale:
			status.text = "Unload first"
		if not s.ready:
			cost.modulate = Color(1, 1, 1, 0.6)
	status.add_theme_color_override("font_color", P.TEAL_LIGHT if s.ready or (s.maxed and not optional) else (P.AMBER if s.after_sale else P.STEEL))
	var tier := "Owned %d of %d" % [int(s.level), MAX_TIER] if int(s.level) > 0 else "Base, no tiers fitted"
	tier += ", fully fitted" if s.maxed else ", next tier costs %s, %s" % [cost.text, status.text]
	if optional:
		tier += (", optional fitting costs " if jet else ", optional finish costs ") + cost.text + ", " + status.text
	b.set("accessibility_name", "%s, %s. %s. %s" % [NAMES[id], tier, detail.text.replace("›", "to"), s.pitch])
	b.pressed.connect(func() -> void:
		if b.disabled or not b.is_visible_in_tree() or not game.shopping:
			return
		if jet:
			game._fit_riptide()
		elif s.get("finish",false):
			game._fit_temper()
		else:
			game._buy_upgrade(id))
	b.gui_input.connect(func(event: InputEvent) -> void:
		if not b.disabled:
			return
		if event.is_action_pressed(&"ui_accept") or (event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
			if "sound" in game and game.sound:
				game.sound.play_ui(&"shop_denied"))
	b.focus_entered.connect(func() -> void: _show_note(notes, id, s))
	b.mouse_entered.connect(b.grab_focus)
	return b


static func _icon(id: String, level: int) -> Control:
	if id == "motor":
		var t := TextureRect.new()
		t.texture = BoostArt.motor_icon(level)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return t
	if id == "shock":
		return ShockIcon.new()
	return Art.ItemIcon.new(ICONS.get(id, ""), 44)


## Current effect, then the next tier's, in the short form that fits the grey detail bar.
static func _detail(tour, id: String, level: int) -> String:
	if id == "motor":
		# Include the player's permanent Turbine skill, without temporary flow bonuses.
		var power := P.count(tour.power_for_motor(level))
		if level < MAX_TIER:
			power += "  ›  " + P.count(tour.power_for_motor(level + 1))
		return power + " per pulse"
	var now := _effect(id, level)
	return now + "  ·  maxed" if level >= MAX_TIER else "%s  ›  %s" % [now, _effect(id, level + 1)]


static func _effect(id: String, level: int) -> String:
	match id:
		"wide":
			return "Stock radius" if level <= 0 else "+%.2f m radius" % (0.15 * level)
		"speed":
			return "%d ms pulse" % (100 - 10 * level)
		"bag":
			return "Stock bag" if level <= 0 else "+%d%% bag" % (25 * level)
		"tips":
			return "No tips" if level <= 0 else "+%d%% sales" % (10 * level)
		"empty":
			return "No boost" if level <= 0 else "+50%% for %d s" % (2 * level)
		"shock":
			return "%d× power" % (8 + 4 * level)
	return ""


## The eighth cell: a darker row plate that explains the focused upgrade.
static func _notes_card() -> Dictionary:
	var panel := Panel.new()
	panel.name = "UpgradeNotes"
	panel.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", A.plate("shop_row", [0.235, 0.2, 0.22, 0.2], [0, 0, 0, 0], Color(0.92, 0.98, 0.98, 1.0)))
	var well := Control.new()
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(panel, well, Rect2(0, 0, 0, 0), Rect2(53, 15, 44, 46))
	var heading := _pin(panel, _text("InkTitle"), Rect2(0, 0, 1, 0), Rect2(142, 14, -268, 19)) as Label
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var body := _pin(panel, _text("InkDetail"), Rect2(0, 0, 1, 0), Rect2(142, 39, -276, 18)) as Label
	body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return {"panel": panel, "well": well, "heading": heading, "body": body}


# The safe default remains Back, even if the only available purchase is cosmetic.
static func _back_note(states: Dictionary, pending: int, fitted: bool) -> Dictionary:
	var w: Dictionary = states.wide
	if w.get("riptide",false):
		return {"title":"Riptide   ·   "+P.money(w.cost), "body":"Optional Nautilus jets   ·   Big Sweep"}
	var q: Dictionary = states.shock
	if q.get("finish",false):
		var price := P.money(q.cost)
		if q.ready:
			return {"title":"Sunfire ready   ·   " + price, "body":"Optional gold rings. Same power.", "shock":true}
		var hint := "Close, then E to unload." if pending > 0 else "Sell paper to afford the finish."
		return {"title":"Sunfire   ·   " + price, "body":hint, "shock":true}
	for id: String in ORDER:
		if not states[id].maxed:
			if pending > 0:
				return {"title":"Pending   ·   +" + P.money(pending), "body":"Close, then E to unload."}
			return {"title":"Shop notes", "body":"Sell paper to buy upgrades."}
	return {"title":"All upgrades fitted", "body":"Sunfire fitted. Gold Q rings." if fitted else "Every tier is installed.", "shock":true}


static func _show_note(notes: Dictionary, id: String, s: Dictionary) -> void:
	var well: Control = notes.well
	if not is_instance_valid(well):
		return
	for c in well.get_children():
		well.remove_child(c)
		c.queue_free()
	if id == "":
		var info: Dictionary = notes.back if s.is_empty() else s
		var badge: Control = ShockIcon.new() if info.get("shock",false) else preload("res://ui/hud.gd").CashCoin.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		well.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		(notes.heading as Label).text = info.title
		(notes.body as Label).text = info.body
		return
	var icon := _icon(id, mini(MAX_TIER, int(s.level)+1))
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	well.add_child(icon)
	var tier := "MAXED" if s.maxed else "NEXT %d/%d" % [int(s.level) + 1, MAX_TIER]
	if s.get("finish",false):
		tier = "SUNFIRE"
	elif s.get("riptide",false):
		tier = "RIPTIDE"
	(notes.heading as Label).text = "%s  ·  %s" % [NAMES[id], tier]
	(notes.body as Label).text = Controls.say(s.pitch)


## Up/down traverses one column, Tab traverses both, left/right crosses columns.
static func _link_focus(rows: Dictionary, left: Array, right: Array, back: Button, keep: Button) -> void:
	var columns := [left, right]
	var footer := [back, keep]
	var cycle: Array[Control] = []
	for c in 2:
		var col: Array = columns[c]
		var other: Array = columns[1 - c]
		var foot: Button = footer[c]
		for i in col.size():
			var b: Button = rows[col[i]]
			cycle.append(b)
			var up: Control = rows[col[i - 1]] if i > 0 else foot
			var down: Control = rows[col[i + 1]] if i < col.size() - 1 else foot
			var side: Control = rows[other[mini(i, other.size() - 1)]]
			b.focus_neighbor_top = b.get_path_to(up)
			b.focus_neighbor_bottom = b.get_path_to(down)
			b.focus_neighbor_left = b.get_path_to(side)
			b.focus_neighbor_right = b.get_path_to(side)
		foot.focus_neighbor_top = foot.get_path_to(rows[col[-1]])
		foot.focus_neighbor_bottom = foot.get_path_to(rows[col[0]])
		foot.focus_neighbor_left = foot.get_path_to(footer[1 - c])
		foot.focus_neighbor_right = foot.focus_neighbor_left
	cycle.append(back)
	cycle.append(keep)
	for i in cycle.size():
		cycle[i].focus_previous = cycle[i].get_path_to(cycle[i - 1])
		cycle[i].focus_next = cycle[i].get_path_to(cycle[(i + 1) % cycle.size()])


static func _text(variation: String, text := "", align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Places a child by anchors and pixel offsets, each Rect2 as position plus size (as interface.gd).
static func _pin(parent: Control, child: Control, anchors: Rect2, offsets: Rect2) -> Control:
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


## Four slanted tier slots on the ivory title bar: teal when fitted, ink outline when open.
class Pips extends Control:
	var level := 0:
		set(value):
			level = value
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := 11.0
		var h := 9.0
		var gap := 4.0
		var total := 4 * w + 3 * gap
		var x0 := size.x - total
		var y := (size.y - h) / 2.0
		for i in 4:
			var x := x0 + i * (w + gap)
			var quad := PackedVector2Array([
				Vector2(x + 3, y), Vector2(x + w, y), Vector2(x + w - 3, y + h), Vector2(x, y + h),
			])
			if i < level:
				draw_colored_polygon(quad, P.TEAL)
			else:
				var ring := quad.duplicate()
				ring.append(quad[0])
				draw_polyline(ring, Color(P.INK_MUTED, 0.7), 1.2, true)


## Concentric blast rings in brushed steel and teal, sized to the row's icon well.
class ShockIcon extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(44, 44)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) * 0.46
		draw_circle(c, r * 0.22, P.TEAL_LIGHT)
		draw_arc(c, r * 0.22, 0, TAU, 24, P.STEEL_LIGHT, 1.5, true)
		draw_arc(c, r * 0.5, 0, TAU, 32, P.TEAL_LIGHT, 2.5, true)
		draw_arc(c, r * 0.78, -2.6, 0.9, 28, P.STEEL_LIGHT, 2.5, true)
		draw_arc(c, r * 0.78, 1.2, 2.9, 16, P.STEEL_LIGHT, 2.5, true)
		draw_arc(c, r, -2.2, 0.4, 24, Color(P.STEEL, 0.8), 2.0, true)
		draw_arc(c, r, 1.6, 3.6, 18, Color(P.STEEL, 0.8), 2.0, true)
