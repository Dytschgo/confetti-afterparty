extends Control
## In-game HUD for Confetti Afterparty. Pure view: it never takes mouse input or focus.
## Split clusters on modern-metallic plates: room + objective (top left), cleanup
## progress + gate and alerts (top centre), cash + pending payout (top right), bag + tool
## (bottom left), relic shelf + lane (bottom right), unload + context prompt (bottom centre).
## Active timed boosts stack under the room and objective plates (top left).

const P := preload("ui_theme.gd")
const A := preload("ui_assets.gd")
const Art := preload("ui_art.gd")
const Controls = preload("res://game/controls.gd")
const Options = preload("res://game/options.gd")
const BoostStack := preload("boost_hud.gd")

const MARGIN := Vector2(20, 16)
const CASH_GAP := 4
const ROOM_MAX := 290.0
const OBJECTIVE_MAX := 335.0
const NOTICE_MAX := 380.0
# Keeps the prompt plate clear of the bag and relic clusters at 1280x720.
const PROMPT_MAX := 470.0
# The game owns notice lifetime; this only guards against a notice that never clears.
const NOTICE_SECONDS := 2.5
const RELICS := [["relic", "Disco Skate"], ["remote", "Stage-fan remote"], ["fan", "Stage fan"]]
# Wells of the relic shelf art (fractions of the plate).
const WELLS := [Rect2(0.132, 0.164, 0.2, 0.658), Rect2(0.4, 0.164, 0.2, 0.658), Rect2(0.668, 0.164, 0.198, 0.658)]

var room_eyebrow: Label
var room_label: Label
var objective_panel: PanelContainer
var objective_label: Label
## Boost badges. Finds journey.boosts on the HUD's owner by itself; hosts may
## also call bind_boosts() or update_boosts(), or pass "boosts" to update().
var boost_hud: BoostStack
var progress_panel: Control
var progress_pct: Label
var cleaned_value: Label
var progress_caption: Label
var progress_meter: Art.Meter
var gate_panel: PanelContainer
var gate_label: Label
var notice_panel: PanelContainer
var notice_label: Label
var cash_panel: PanelContainer
var cash_label: Label
var pending_panel: PanelContainer
var pending_label: Label
var delta_label: Label
var bag_panel: Control
var bag_value: Label
var bag_meter: Art.Meter
var tool_label: Label
var relic_hint: Label
var relic_panel: Control
var relic_slots := {}
var lane_panel: PanelContainer
var lane_label: Label
var unload_panel: Control
var unload_caption: Label
var unload_value: Label
var unload_meter: Art.Meter
var prompt_panel: PanelContainer
var prompt_label: HFlowContainer
var _key_split := RegEx.create_from_string("\\s{3,}")
var _key_hint := RegEx.create_from_string("^([A-Z]{1,5}|Space|Shift|Tab|Esc|[WA]/[SD])\\s{2,}(\\S.*)$")

var _prev := {}
var _goal := ""
var _prompt_text := "<unset>"
var _notice_tween: Tween
var _delta_tween: Tween
var _cash_tween: Tween


func _init() -> void:
	name = "Hud"
	add_to_group(Controls.PROMPTS)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top_left()
	_build_top_center()
	_build_top_right()
	_build_bottom_left()
	_build_bottom_right()
	_build_bottom_center()
	delta_label = _label("Delta", "")
	delta_label.name = "CashDelta"
	delta_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	delta_label.modulate.a = 0.0
	delta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	delta_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(delta_label)


# -- Layout -----------------------------------------------------------------

func _corner(h: int, v: int, extra_bottom := 0.0) -> BoxContainer:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", int(MARGIN.x))
	m.add_theme_constant_override("margin_right", int(MARGIN.x))
	m.add_theme_constant_override("margin_top", int(MARGIN.y))
	m.add_theme_constant_override("margin_bottom", int(MARGIN.y + extra_bottom))
	add_child(m)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = h
	box.size_flags_vertical = v
	box.add_theme_constant_override("separation", 6)
	m.add_child(box)
	return box


func _panel(variation: String, panel_name: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = panel_name
	p.theme_type_variation = variation
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _label(variation: String, text: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _hbox(sep := 10) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_constant_override("separation", sep)
	return b


func _spacer() -> Control:
	var s := Control.new()
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s


func _plate(art: String, plate_name: String, display: Vector2) -> Art.Plate:
	var p := Art.Plate.new(art, display)
	p.name = plate_name
	return p


func _centered(l: Label, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


func _build_top_left() -> void:
	var box := _corner(Control.SIZE_SHRINK_BEGIN, Control.SIZE_SHRINK_BEGIN)
	box.name = "RoomCluster"
	var room := _panel("RoomPlate", "RoomPanel")
	# The objective below can grow without shifting the room number.
	room.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	room.custom_minimum_size = Vector2(190, 40)
	box.add_child(room)
	var row := _hbox(12)
	room.add_child(row)
	room_label = _label("HudTitle", "")
	room_label.name = "RoomLabel"
	room_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	room_label.clip_text = true
	room_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(room_label)
	# Room number sits in the plaque's teal end-tab.
	room_eyebrow = _centered(_label("HudTab", "01"))
	room_eyebrow.name = "RoomNumber"
	room_eyebrow.custom_minimum_size.x = 34
	row.add_child(room_eyebrow)
	objective_panel = _panel("ObjectivePlate", "ObjectivePanel")
	objective_panel.custom_minimum_size.y = 34
	box.add_child(objective_panel)
	objective_label = _label("InkBody", "")
	objective_label.name = "ObjectiveLabel"
	objective_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_panel.add_child(objective_label)
	# Last in the cluster: hidden while empty, so the room and objective plates
	# never move, and the milestone notice stacks under any visible badges.
	boost_hud = BoostStack.new()
	box.add_child(boost_hud)


# Stretch only the flat part of the teal badge. The bevel slopes and the
# ivory counter keep their authored widths, even when the readout hits 100%.
func _draw_strip_plate(plate: Art.Plate, base: float, x1: int, x2: int) -> void:
	var tex := plate.texture
	var scale_x := base / tex.get_width()
	var extra := plate.size.x - base
	for bounds in [Vector2(0,x1),Vector2(x1,x2),Vector2(x2,tex.get_width())]:
		var src := Rect2(bounds.x,0,bounds.y-bounds.x,tex.get_height())
		var left := roundf(bounds.x*scale_x) + (extra if bounds.x>=x2 else 0.0)
		var right := roundf(bounds.y*scale_x) + (extra if bounds.y>=x2 else 0.0)
		plate.draw_texture_rect_region(tex,Rect2(left,0,right-left,plate.size.y),src)


class CashCoin extends Control:
	func _draw() -> void:
		var center := size*0.5
		draw_circle(center+Vector2.DOWN,12.5,Color("433023"),true,-1,true)
		draw_circle(center,12.0,Color("664319"),true,-1,true)
		draw_circle(center,10.7,Color("f1ab38"),true,-1,true)
		draw_arc(center,9.9,PI,TAU,24,Color("fff1aa"),1.5,true)
		draw_circle(center,8.3,Color("ae6717"),true,-1,true)
		draw_circle(center,7.6,Color("ffcc57"),true,-1,true)
		var font := get_theme_font("font","HudNumber")
		draw_string(font,center+Vector2(-10,5),"$",HORIZONTAL_ALIGNMENT_CENTER,20,14,Color("522e14"))


func _build_top_center() -> void:
	var box := _corner(Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_BEGIN)
	box.name = "ProgressCluster"
	box.add_theme_constant_override("separation", 6)
	progress_panel = _plate("progress_plate", "ProgressPanel", Vector2(398, 56.6))
	progress_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(progress_panel)
	var plate := progress_panel as Art.Plate
	plate.draw_art = false
	plate.draw.connect(_draw_strip_plate.bind(plate, 360.0, 137, 151))
	progress_pct = plate.place(_centered(_label("HudValue", "0%")), Rect2(0.16, 0.11, 0.16, 0.445)) as Label
	progress_pct.clip_text = false
	progress_pct.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	progress_pct.add_theme_font_size_override("font_size", 15)
	progress_pct.name = "ProgressPercent"
	var strip := _hbox(6)
	plate.place(strip, Rect2(0.354, 0.16, 0.529, 0.35))
	progress_caption = _label("InkCaps", "CLEANED")
	progress_caption.name = "ProgressCaption"
	progress_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	strip.add_child(progress_caption)
	strip.add_child(_spacer())
	cleaned_value = _label("InkValue", "0 / 0")
	cleaned_value.name = "CleanedLabel"
	cleaned_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	strip.add_child(cleaned_value)
	progress_meter = Art.Meter.new(8)
	progress_meter.name = "ProgressMeter"
	progress_meter.stretch = A.plate("progress_fill", [0.03, 0.3, 0.03, 0.3], [0, 0, 0, 0])
	progress_meter.tick = A.tex("progress_tick")
	plate.place(progress_meter, Rect2(0.058, 0.645, 0.904, 0.135))
	notice_panel = _panel("AlertPlate", "NoticePanel")
	notice_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	notice_panel.custom_minimum_size = Vector2(220, 58)
	notice_panel.visible = false
	box.add_child(notice_panel)
	notice_label = _label("HudBody", "")
	notice_label.name = "NoticeLabel"
	notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice_panel.add_child(notice_label)
	# One board at a time: a message takes the place of the count below it.
	gate_panel = _panel("HudChip", "GatePanel")
	gate_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(gate_panel)
	gate_label = _label("HudCaption", "")
	gate_label.name = "GateLabel"
	gate_panel.add_child(gate_label)
	notice_panel.visibility_changed.connect(func() -> void:
		gate_panel.modulate.a = 0.0 if notice_panel.visible else 1.0)


func _build_top_right() -> void:
	var box := _corner(Control.SIZE_SHRINK_END, Control.SIZE_SHRINK_BEGIN)
	box.name = "CashCluster"
	box.add_theme_constant_override("separation", CASH_GAP)
	cash_panel = _panel("CashPlate", "CashPanel")
	cash_panel.custom_minimum_size = Vector2(214, 40)
	box.add_child(cash_panel)
	var row := _hbox(26)
	cash_panel.add_child(row)
	var coin := CashCoin.new()
	coin.name = "CashIcon"
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin.custom_minimum_size = Vector2(46,30)
	row.add_child(coin)
	cash_label = _label("HudNumber", "$0")
	cash_label.name = "CashLabel"
	cash_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(cash_label)
	pending_panel = _panel("PendingPlate", "PendingPanel")
	pending_panel.custom_minimum_size = Vector2(176, 30)
	pending_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	box.add_child(pending_panel)
	pending_label = _label("HudCaption", "")
	pending_label.name = "PendingLabel"
	pending_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pending_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pending_panel.add_child(pending_label)


func _build_bottom_left() -> void:
	var box := _corner(Control.SIZE_SHRINK_BEGIN, Control.SIZE_SHRINK_END)
	box.name = "BagCluster"
	box.add_theme_constant_override("separation", 3)
	bag_panel = _plate("bag_plate", "BagPanel", Vector2(330, 58))
	box.add_child(bag_panel)
	var plate := bag_panel as Art.Plate
	plate.place(_centered(_label("HudTab", "BAG"), HORIZONTAL_ALIGNMENT_LEFT), Rect2(0.17, 0.16, 0.18, 0.35))
	# Keep the first and last digit on the ivory inset, inside both bevels.
	bag_value = plate.place(_centered(_label("InkValue", "0 / 0")), Rect2(0.497, 0.16, 0.352, 0.35)) as Label
	bag_value.name = "BagLabel"
	bag_meter = Art.Meter.new(12)
	bag_meter.name = "BagMeter"
	bag_meter.reveal = A.tex("bag_fill")
	bag_meter.reveal_band = Vector2(0.14, 0.86)
	bag_meter.fill = P.TEAL_LIGHT
	plate.place(bag_meter, Rect2(0.052, 0.63, 0.896, 0.2))
	var tool := _panel("ToolPlate", "ToolPanel")
	tool.custom_minimum_size = Vector2(330, 28)
	box.add_child(tool)
	tool_label = _label("HudBody", "")
	tool_label.name = "ToolLabel"
	tool_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tool_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tool_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tool_label.clip_text = true
	tool.add_child(tool_label)


func _build_bottom_right() -> void:
	var box := _corner(Control.SIZE_SHRINK_END, Control.SIZE_SHRINK_END)
	box.name = "RelicCluster"
	box.add_theme_constant_override("separation", 4)
	lane_panel = _panel("HudChip", "LanePanel")
	lane_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	lane_panel.visible = false
	box.add_child(lane_panel)
	lane_label = _label("HudLabel", "")
	lane_label.name = "LaneLabel"
	lane_panel.add_child(lane_label)
	relic_panel = _plate("relic_shelf", "RelicPanel", Vector2(250, 73))
	relic_hint = _label("HudLabel", "")
	relic_hint.name = "RelicHint"
	relic_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(relic_hint)
	box.add_child(relic_panel)
	var plate := relic_panel as Art.Plate
	for i in RELICS.size():
		var key: String = RELICS[i][0]
		var well: Rect2 = WELLS[i]
		var lit := TextureRect.new()
		lit.name = "Relic_%s" % key
		lit.texture = A.tex("slot_owned")
		lit.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lit.stretch_mode = TextureRect.STRETCH_SCALE
		lit.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lit.visible = false
		plate.place(lit, well.grow(0.012))
		var icon := Art.ItemIcon.new(key, 40)
		icon.owned = false
		icon.tooltip_text = RELICS[i][1]
		plate.place(icon, Rect2(well.position + well.size * 0.1, well.size * 0.8))
		relic_slots[key] = {"panel": lit, "icon": icon}


func _build_bottom_center() -> void:
	var box := _corner(Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_END, 4)
	box.name = "PromptCluster"
	box.add_theme_constant_override("separation", 8)
	unload_panel = _plate("unload_plate", "UnloadPanel", Vector2(384, 70.5))
	unload_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	unload_panel.visible = false
	box.add_child(unload_panel)
	var plate := unload_panel as Art.Plate
	# Preserve the original corners, slanted brass edges and fasteners.
	if plate.texture:
		plate.draw_art = false
		plate.draw.connect(_draw_strip_plate.bind(plate, 280.0, 272, 288))
	var strip := _hbox(6)
	plate.place(strip, Rect2(0.195, 0.09, 0.63, 0.29))
	unload_caption = _label("InkTitle", "Unloading")
	unload_caption.name = "UnloadInstruction"
	unload_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	strip.add_child(unload_caption)
	strip.add_child(_spacer())
	unload_value = _label("InkValue", "0%")
	unload_value.name = "UnloadLabel"
	unload_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	strip.add_child(unload_value)
	unload_meter = Art.Meter.new(10)
	unload_meter.name = "UnloadMeter"
	unload_meter.stretch = A.plate("progress_fill", [0.03, 0.3, 0.03, 0.3], [0, 0, 0, 0])
	plate.place(unload_meter, Rect2(0.085, 0.545, 0.83, 0.2))
	prompt_panel = _panel("PromptPlate", "PromptPanel")
	prompt_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	prompt_panel.custom_minimum_size.y = 42
	prompt_panel.visible = false
	box.add_child(prompt_panel)
	prompt_label = HFlowContainer.new()
	prompt_label.name = "PromptLabel"
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.alignment = FlowContainer.ALIGNMENT_CENTER
	prompt_label.add_theme_constant_override("h_separation", 22)
	prompt_label.add_theme_constant_override("v_separation", 6)
	prompt_panel.add_child(prompt_label)


# -- Update -----------------------------------------------------------------

## Follow a BoostManager (journey.boosts) directly.
func bind_boosts(manager) -> void:
	boost_hud.bind(manager)


## Show a list in BoostManager.active_list() format.
func update_boosts(active_list: Array) -> void:
	boost_hud.show_list(active_list)


func reset_room_feedback() -> void:
	_prev.clear()
	for tween in [_notice_tween, _cash_tween, _delta_tween]:
		if tween:
			tween.kill()
	delta_label.modulate.a = 0.0
	cash_label.modulate = Color.WHITE
	notice_panel.hide()
	progress_meter.set_value(0.0, true)
	bag_meter.set_value(0.0, true)


func update(s: Dictionary) -> void:
	if s.get("boosts") is Array:
		update_boosts(s.boosts)
	var room_index := int(s.get("room_index", 0))
	room_eyebrow.text = "%02d" % (room_index + 1)
	_set_wrapped(room_label, str(s.get("room", "")), ROOM_MAX)

	_goal = str(s.get("objective", ""))
	_objective()

	var cleaned := int(s.get("cleaned", 0))
	var total := int(s.get("total", 0))
	var gate := int(s.get("gate_target", 0))
	cleaned_value.text = "%s / %s" % [P.count(cleaned), P.count(total)]
	var ratio := float(cleaned) / total if total > 0 else 0.0
	@warning_ignore("integer_division")
	var pct := clampi(cleaned,0,total)*100 / total if total > 0 else 0
	progress_pct.text = "%d%%" % pct
	progress_meter.set_value(ratio)
	progress_meter.marker = float(gate) / total if total > 0 and gate > 0 and gate < total else -1.0
	# The hotel interface supplies a mode. Its countdown belongs on the ivory
	# progress strip, leaving the sightline below clear for the world sign.
	# Grand Tour drives the standalone chip itself, including service jobs.
	var hotel := s.has("mode")
	gate_panel.visible = not hotel
	progress_caption.text = "CLEANED"
	if hotel:
		if gate > 0 and gate < total:
			progress_caption.text = "GATE OPEN" if cleaned >= gate else "%s TO GATE" % P.count(gate - cleaned)
		elif total > 0:
			progress_caption.text = "CLEAR" if cleaned >= total else "%s LEFT" % P.count(total - cleaned)
		progress_panel.set("accessibility_name", "%s cleaned, %s" % [cleaned_value.text,progress_caption.text])
	elif gate <= 0 or gate >= total:
		# No separate gate in this room: count down to a full clear instead.
		if cleaned >= total and total > 0:
			gate_label.text = "Room clear — every piece counted"
			gate_label.add_theme_color_override("font_color", P.TEAL_LIGHT)
		else:
			gate_label.text = "%s pieces to go" % P.count(maxi(total - cleaned, 0))
			gate_label.remove_theme_color_override("font_color")
	elif cleaned >= gate:
		gate_label.text = "Gate open — next room unlocked"
		gate_label.add_theme_color_override("font_color", P.TEAL_LIGHT)
	else:
		gate_label.text = "Gate at %s · %s to go" % [P.count(gate), P.count(gate - cleaned)]
		gate_label.remove_theme_color_override("font_color")

	var cash := int(s.get("cash", 0))
	cash_label.text = P.money(cash)
	cash_label.accessibility_name = "Cash " + cash_label.text
	if _prev.has("cash") and int(_prev.cash) != cash:
		_show_delta(cash - int(_prev.cash))
	var pending := int(s.get("pending", 0))
	pending_label.text = ("+%s pending" % P.money(pending)) if pending > 0 else "Bag is empty"
	if s.has("pending_text"):
		pending_label.text = s.pending_text

	var bag := int(s.get("bag", 0))
	var capacity := int(s.get("capacity", 0))
	var bag_load := float(s.get("bag_load", bag))
	var full := capacity > 0 and bag_load >= capacity
	bag_value.text = ("FULL %s/%s" if full else "%s / %s") % [P.count(bag), P.count(capacity)]
	if not is_equal_approx(bag_load, float(bag)):
		bag_value.text = ("FULL %s/%s" if full else "%s / %s") % ["%.2f" % bag_load, P.count(capacity)]
	if full:
		bag_value.add_theme_color_override("font_color", Color("b3261b"))
	else:
		bag_value.remove_theme_color_override("font_color")
	# Empty on the same draw as the credit. Keep pickup easing and the
	# pre-sale fill while the player can still cancel by walking away.
	var empty_now := bag_load <= 0.0 and (bag_meter.shown > 0.0 or bag_meter.target > 0.0)
	bag_meter.set_value(bag_load / capacity if capacity > 0 else 0.0, empty_now)
	var tool := str(s.get("tool", ""))
	tool_label.text = tool if tool != "" else "By hand"

	for r in RELICS:
		var key: String = r[0]
		var owned := bool(s.get(key, false))
		var slot: Dictionary = relic_slots[key]
		var icon: Art.ItemIcon = slot.icon
		if icon.owned != owned:
			icon.owned = owned
			(slot.panel as Control).visible = owned
			if owned and _prev.has(key):
				_flash(icon)
	var fan := bool(s.get("fan", false))
	var lane := int(s.get("lane_left", 0))
	_relic_words(s)
	# In the tour the goal line already counts the runway.
	lane_panel.visible = fan and s.get("lane_badge", true)
	if lane > 0:
		lane_label.text = "FAN LANE · %s LEFT" % P.count(lane)
		lane_label.add_theme_color_override("font_color", P.AMBER)
	else:
		lane_label.text = "FAN LANE CLEAR"
		lane_label.add_theme_color_override("font_color", P.TEAL_LIGHT)

	var unload := float(s.get("unload_progress", -1.0))
	unload_panel.visible = unload >= 0.0
	if unload >= 0.0:
		unload_meter.set_value(unload, not _prev.has("unload_progress") or float(_prev.unload_progress) < 0.0)
		# A timed payment can still be cancelled on the last tick.
		var shown := roundi(clampf(unload, 0.0, 1.0) * 100.0)
		unload_value.text = "%d%%" % (mini(99, shown) if s.get("timed_unload", false) else shown)

	var prompt := str(s.get("prompt", ""))
	# Timed counter sales have one instruction. A throw with an unrelated
	# action in the prompt slot still keeps its own prompt.
	if unload >= 0.0:
		if s.get("timed_unload", false) and not prompt.is_empty():
			unload_caption.text = Controls.say(prompt)
			prompt = ""
		else:
			unload_caption.text = "Unloading"
	prompt_panel.visible = prompt != ""
	_set_prompt(prompt)

	var notice := str(s.get("notice", ""))
	if notice != str(_prev.get("notice", "")):
		_show_notice(notice)

	_prev = {"cash": cash, "notice": notice, "unload_progress": unload,
		"relic": s.get("relic", false), "remote": s.get("remote", false), "fan": fan}


func _set_wrapped(label: Label, text: String, max_width: float) -> void:
	if label.text == text and label.custom_minimum_size.x > 0.0:
		return
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	# Too long for one line: break it at a dot, not in the middle of a part.
	label.text = text.replace("   ·   ", "\n") if width + 2.0 > max_width else text
	label.custom_minimum_size.x = minf(ceilf(width) + 2.0, max_width)


## Lays out "E  Unload $35    B  Supplies" as keycap + label pairs on the interaction
## plate. Hints are separated by three or more spaces; a hint starts with a key name
## (one to five capitals) and two spaces. Anything else shows as plain text.
func _set_prompt(text: String) -> void:
	if text == _prompt_text:
		return
	_prompt_text = text
	for child in prompt_label.get_children():
		prompt_label.remove_child(child)
		child.queue_free()
	var segments: Array[String] = []
	var start := 0
	for m in _key_split.search_all(text):
		segments.append(text.substr(start, m.get_start() - start))
		start = m.get_end()
	segments.append(text.substr(start))
	var total := 0.0
	for segment in segments:
		if segment.strip_edges() == "":
			continue
		var item: Control
		var hint := _key_hint.search(segment)
		if hint:
			var pair := _hbox(8)
			var cap := _panel("KeyCap", "Key")
			cap.custom_minimum_size = Vector2(30, 28)
			var key_word := Controls.token(hint.get_string(1))
			var key := _centered(_label("HudKey", key_word))
			key.clip_text = false
			key.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			cap.custom_minimum_size.x = maxf(30, 18 + key_word.length()*12)
			cap.add_child(key)
			pair.add_child(cap)
			var words := _label("HudBody", Controls.say(hint.get_string(2)))
			words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			pair.add_child(words)
			item = pair
		else:
			var words := _label("HudBody", Controls.say(segment.strip_edges()))
			words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			words.custom_minimum_size.y = 28
			item = words
		prompt_label.add_child(item)
		if Options.text > 1.0:
			for label: Label in ([item] if item is Label else item.find_children("*", "Label", true, false)):
				Options.sized(label)
			if hint:
				(item.get_child(0) as Control).custom_minimum_size *= Options.text
		total += item.get_combined_minimum_size().x
	var gaps := maxf(prompt_label.get_child_count() - 1, 0) * 22.0
	prompt_label.custom_minimum_size.x = minf(ceilf(total + gaps) + 2.0, PROMPT_MAX)


var _fitted := []


func _objective() -> void:
	objective_panel.visible = _goal != ""
	var goal := Controls.say(_goal)
	# Large letters may use the free picture up to the progress plate.
	var room := OBJECTIVE_MAX
	if Options.text > 1.0 and size.x > 0.0:
		room = clampf((size.x - 440.0) * 0.5 - 92.0, OBJECTIVE_MAX, 520.0)
	var fit := [goal, room, Options.text]
	if fit == _fitted and objective_label.custom_minimum_size.x > 0.0:
		return
	_fitted = fit
	var clause := goal.find(": ")
	if clause > 0 and not "\n" in goal and _wide(objective_label, goal) > room:
		# Two halves read better than a last word on a line of its own.
		var halves := [goal.left(clause + 1), goal.substr(clause + 2)]
		var widest := maxf(_wide(objective_label, halves[0]), _wide(objective_label, halves[1]))
		if widest <= room:
			objective_label.text = "\n".join(halves)
			objective_label.custom_minimum_size.x = ceilf(widest)
			return
	_set_wrapped(objective_label, goal, room)


func _wide(label: Label, text: String) -> float:
	return label.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x + 2.0


func _ready() -> void:
	controls_changed()


## The halls have the skills in this corner and never say these words.
var says_relics := true

func _relic_words(s: Dictionary) -> void:
	relic_hint.text = "Skate  10% faster · passive" if s.get("relic", false) else ""
	if s.get("remote", false) and not s.get("fan", false):
		relic_hint.text += ("\n" if not relic_hint.text.is_empty() else "") + Controls.say("Remote  E at fan")
	relic_hint.visible = says_relics and not relic_hint.text.is_empty()


## The player took up the controller, chose a text size, or moved a key.
func controls_changed() -> void:
	for label: Label in [objective_label, notice_label, gate_label, lane_label]:
		Options.sized(label)
		label.custom_minimum_size.x = 0.0
	Options.sized(relic_hint)
	_relic_words(_prev)
	var text := _prompt_text
	_prompt_text = "<unset>"
	if text != "<unset>":
		_set_prompt(text)
	if _prev.has("notice"):
		_set_wrapped(notice_label, Controls.say(str(_prev.notice)), NOTICE_MAX)
	_objective()


func _show_notice(text: String) -> void:
	if _notice_tween:
		_notice_tween.kill()
	if text == "":
		notice_panel.visible = false
		return
	_set_wrapped(notice_label, Controls.say(text), NOTICE_MAX)
	notice_panel.visible = true
	notice_panel.modulate.a = 0.0
	_notice_tween = create_tween()
	_notice_tween.tween_property(notice_panel, "modulate:a", 1.0, 0.18)
	_notice_tween.tween_interval(NOTICE_SECONDS)
	_notice_tween.tween_property(notice_panel, "modulate:a", 0.0, 0.5)
	_notice_tween.tween_callback(func() -> void: notice_panel.visible = false)


func _show_delta(delta: int) -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	if _delta_tween:
		_delta_tween.kill()
	if _cash_tween:
		_cash_tween.kill()
	delta_label.text = ("+" if delta > 0 else "−") + P.money(absi(delta))
	delta_label.add_theme_color_override("font_color", P.IVORY if delta > 0 else Color("ffc2b4"))
	delta_label.size = delta_label.get_combined_minimum_size()
	# Suction can reveal the pending plate while a purchase is still fading.
	# Reserve its row even when empty and keep the tween relative to the HUD.
	var start_y := MARGIN.y + cash_panel.get_combined_minimum_size().y \
		+ pending_panel.get_combined_minimum_size().y + 2 * CASH_GAP
	delta_label.position = Vector2(size.x - MARGIN.x - delta_label.size.x, start_y)
	delta_label.modulate.a = 1.0
	_delta_tween = create_tween().set_parallel()
	_delta_tween.tween_property(delta_label, "position:y", start_y + 16, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_delta_tween.tween_property(delta_label, "modulate:a", 0.0, 0.5).set_delay(0.7)
	cash_label.modulate = Color(0.75, 1.25, 1.18) if delta > 0 else Color("ffb4a6")
	_cash_tween = create_tween()
	_cash_tween.tween_property(cash_label, "modulate", Color.WHITE, 0.6)


func _flash(target: CanvasItem) -> void:
	target.modulate = Color(1.6, 1.5, 1.3)
	var tw := create_tween()
	tw.tween_property(target, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)
