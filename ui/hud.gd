extends Control
## In-game HUD for Confetti Afterparty. Pure view: it never takes mouse input or focus.
## Clusters: room + objective (top left), cleaning progress + gate and notices (top centre),
## cash (top right), bag + tool (bottom left), relic shelf + lane (bottom right),
## unload progress + context prompt (bottom centre).

const P := preload("ui_theme.gd")
const Art := preload("ui_art.gd")

const MARGIN := Vector2(24, 20)
const OBJECTIVE_MAX := 330.0
const ROOM_MAX := 330.0
const NOTICE_MAX := 400.0
const PROMPT_MAX := 520.0
# The game owns notice lifetime; this only guards against a notice that never clears.
const NOTICE_SECONDS := 9.0
const RELICS := [["relic", "Skate"], ["remote", "Remote"], ["fan", "Fan"]]

var room_eyebrow: Label
var room_label: Label
var objective_panel: PanelContainer
var objective_label: Label
var progress_panel: PanelContainer
var cleaned_value: Label
var progress_meter: Art.Meter
var gate_label: Label
var notice_panel: PanelContainer
var notice_label: Label
var cash_panel: PanelContainer
var cash_label: Label
var pending_label: Label
var delta_label: Label
var bag_panel: PanelContainer
var bag_value: Label
var bag_meter: Art.Meter
var tool_label: Label
var relic_panel: PanelContainer
var relic_slots := {}
var lane_label: Label
var unload_panel: PanelContainer
var unload_value: Label
var unload_meter: Art.Meter
var prompt_panel: PanelContainer
var prompt_label: RichTextLabel
var _key_split := RegEx.create_from_string("\\s{3,}")
var _key_hint := RegEx.create_from_string("^([A-Z]{1,5})\\s{2,}(\\S.*)$")

var _prev := {}
var _prompt_text := ""
var _notice_tween: Tween
var _delta_tween: Tween
var _cash_tween: Tween


func _init() -> void:
	name = "Hud"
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
	delta_label.modulate.a = 0.0
	delta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
	box.add_theme_constant_override("separation", 8)
	m.add_child(box)
	return box


func _panel(variation: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _label(variation: String, text: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _vbox(sep := 2) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_constant_override("separation", sep)
	return b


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


func _build_top_left() -> void:
	var box := _corner(Control.SIZE_SHRINK_BEGIN, Control.SIZE_SHRINK_BEGIN)
	box.name = "RoomCluster"
	var room := _panel("HudPanel")
	room.name = "RoomPanel"
	box.add_child(room)
	var v := _vbox(0)
	room.add_child(v)
	room_eyebrow = _label("HudLabel", "ROOM 1")
	room_label = _label("HudTitle", "")
	room_label.name = "RoomLabel"
	room_label.clip_text = true
	room_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(room_eyebrow)
	v.add_child(room_label)
	objective_panel = _panel("HudPaper")
	objective_panel.name = "ObjectivePanel"
	box.add_child(objective_panel)
	objective_label = _label("PaperBody", "")
	objective_label.name = "ObjectiveLabel"
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_panel.add_child(objective_label)


func _build_top_center() -> void:
	var box := _corner(Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_BEGIN)
	box.name = "ProgressCluster"
	box.add_theme_constant_override("separation", 10)
	progress_panel = _panel("HudPanel")
	progress_panel.name = "ProgressPanel"
	progress_panel.custom_minimum_size.x = 380
	progress_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(progress_panel)
	var v := _vbox(6)
	progress_panel.add_child(v)
	var row := _hbox()
	v.add_child(row)
	row.add_child(_label("HudLabel", "CLEANED"))
	row.add_child(_spacer())
	cleaned_value = _label("HudValue", "0 / 0")
	cleaned_value.name = "CleanedLabel"
	row.add_child(cleaned_value)
	progress_meter = Art.Meter.new(8)
	progress_meter.fill = P.BRASS_LIGHT
	progress_meter.marker_color = P.CYAN
	v.add_child(progress_meter)
	gate_label = _label("HudCaption", "")
	gate_label.name = "GateLabel"
	v.add_child(gate_label)
	notice_panel = _panel("NoticePanel")
	notice_panel.name = "NoticePanel"
	notice_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	notice_panel.visible = false
	box.add_child(notice_panel)
	notice_label = _label("PaperBody", "")
	notice_label.name = "NoticeLabel"
	notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice_panel.add_child(notice_label)


func _build_top_right() -> void:
	var box := _corner(Control.SIZE_SHRINK_END, Control.SIZE_SHRINK_BEGIN)
	box.name = "CashCluster"
	cash_panel = _panel("HudPanel")
	cash_panel.name = "CashPanel"
	cash_panel.custom_minimum_size.x = 196
	box.add_child(cash_panel)
	var v := _vbox(0)
	cash_panel.add_child(v)
	var eyebrow := _label("HudLabel", "CASH")
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(eyebrow)
	cash_label = _label("HudNumber", "$0")
	cash_label.name = "CashLabel"
	cash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(cash_label)
	pending_label = _label("HudCaption", "")
	pending_label.name = "PendingLabel"
	pending_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(pending_label)


func _build_bottom_left() -> void:
	var box := _corner(Control.SIZE_SHRINK_BEGIN, Control.SIZE_SHRINK_END)
	box.name = "BagCluster"
	bag_panel = _panel("HudPanel")
	bag_panel.name = "BagPanel"
	bag_panel.custom_minimum_size.x = 290
	box.add_child(bag_panel)
	var v := _vbox(6)
	bag_panel.add_child(v)
	var row := _hbox()
	v.add_child(row)
	row.add_child(_label("HudLabel", "BAG"))
	row.add_child(_spacer())
	bag_value = _label("HudValue", "0 / 0")
	bag_value.name = "BagLabel"
	row.add_child(bag_value)
	bag_meter = Art.Meter.new(10)
	v.add_child(bag_meter)
	var tool_row := _hbox(8)
	v.add_child(tool_row)
	tool_row.add_child(_label("HudLabel", "TOOL"))
	tool_label = _label("HudBody", "")
	tool_label.name = "ToolLabel"
	tool_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tool_label.clip_text = true
	tool_row.add_child(tool_label)


func _build_bottom_right() -> void:
	var box := _corner(Control.SIZE_SHRINK_END, Control.SIZE_SHRINK_END)
	box.name = "RelicCluster"
	relic_panel = _panel("HudPanel")
	relic_panel.name = "RelicPanel"
	box.add_child(relic_panel)
	var v := _vbox(6)
	relic_panel.add_child(v)
	var head := _hbox()
	v.add_child(head)
	head.add_child(_label("HudLabel", "RELICS"))
	head.add_child(_spacer())
	lane_label = _label("HudLabel", "")
	lane_label.name = "LaneLabel"
	head.add_child(lane_label)
	var row := _hbox(10)
	v.add_child(row)
	for r in RELICS:
		var slot_box := _vbox(3)
		slot_box.name = "Relic_%s" % r[0]
		row.add_child(slot_box)
		var slot := _panel("SlotEmpty")
		slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slot_box.add_child(slot)
		var icon := Art.ItemIcon.new(r[0], 50)
		icon.owned = false
		slot.add_child(icon)
		var cap := _label("HudCaption", r[1])
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.custom_minimum_size.x = 66
		slot_box.add_child(cap)
		relic_slots[r[0]] = {"panel": slot, "icon": icon, "label": cap}


func _build_bottom_center() -> void:
	var box := _corner(Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_END, 6)
	box.name = "PromptCluster"
	box.add_theme_constant_override("separation", 12)
	unload_panel = _panel("HudPanel")
	unload_panel.name = "UnloadPanel"
	unload_panel.custom_minimum_size.x = 340
	unload_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	unload_panel.visible = false
	box.add_child(unload_panel)
	var v := _vbox(6)
	unload_panel.add_child(v)
	var row := _hbox()
	v.add_child(row)
	row.add_child(_label("HudLabel", "UNLOADING"))
	row.add_child(_spacer())
	unload_value = _label("HudValue", "0%")
	unload_value.name = "UnloadLabel"
	row.add_child(unload_value)
	unload_meter = Art.Meter.new(10)
	unload_meter.fill = P.CYAN
	v.add_child(unload_meter)
	prompt_panel = _panel("PromptPanel")
	prompt_panel.name = "PromptPanel"
	prompt_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	prompt_panel.visible = false
	box.add_child(prompt_panel)
	prompt_label = RichTextLabel.new()
	prompt_label.name = "PromptLabel"
	prompt_label.bbcode_enabled = true
	prompt_label.fit_content = true
	prompt_label.scroll_active = false
	prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.focus_mode = Control.FOCUS_NONE
	prompt_panel.add_child(prompt_label)


# -- Update -----------------------------------------------------------------

func update(s: Dictionary) -> void:
	var room_index := int(s.get("room_index", 0))
	room_eyebrow.text = "ROOM %d" % (room_index + 1)
	_set_wrapped(room_label, str(s.get("room", "")), ROOM_MAX)

	var objective := str(s.get("objective", ""))
	objective_panel.visible = objective != ""
	_set_wrapped(objective_label, objective, OBJECTIVE_MAX)

	var cleaned := int(s.get("cleaned", 0))
	var total := int(s.get("total", 0))
	var gate := int(s.get("gate_target", 0))
	cleaned_value.text = "%s / %s" % [P.count(cleaned), P.count(total)]
	progress_meter.set_value(float(cleaned) / total if total > 0 else 0.0)
	progress_meter.marker = float(gate) / total if total > 0 and gate > 0 and gate < total else -1.0
	if gate <= 0 or gate >= total:
		# No separate gate in this room: count down to a full clear instead.
		gate_label.text = "Room clear \u2014 every piece counted" if cleaned >= total and total > 0 else "%s pieces to go" % P.count(maxi(total - cleaned, 0))
		if cleaned >= total and total > 0:
			gate_label.add_theme_color_override("font_color", P.CYAN)
		else:
			gate_label.remove_theme_color_override("font_color")
	elif cleaned >= gate:
		gate_label.text = "Gate open — next room unlocked"
		gate_label.add_theme_color_override("font_color", P.CYAN)
	else:
		gate_label.text = "Gate at %s · %s to go" % [P.count(gate), P.count(gate - cleaned)]
		gate_label.remove_theme_color_override("font_color")

	var cash := int(s.get("cash", 0))
	cash_label.text = P.money(cash)
	if _prev.has("cash") and int(_prev.cash) != cash:
		_show_delta(cash - int(_prev.cash))
	var pending := int(s.get("pending", 0))
	pending_label.text = ("+%s in bag" % P.money(pending)) if pending > 0 else "Bag is empty"

	var bag := int(s.get("bag", 0))
	var capacity := int(s.get("capacity", 0))
	var full := capacity > 0 and bag >= capacity
	bag_value.text = ("FULL  %s / %s" if full else "%s / %s") % [P.count(bag), P.count(capacity)]
	if full:
		bag_value.add_theme_color_override("font_color", Color("ff9a86"))
	else:
		bag_value.remove_theme_color_override("font_color")
	bag_meter.set_value(float(bag) / capacity if capacity > 0 else 0.0)
	bag_meter.set_fill(P.CORAL if full else P.BRASS_LIGHT)
	var tool := str(s.get("tool", ""))
	tool_label.text = tool if tool != "" else "Bare hands"

	for r in RELICS:
		var key: String = r[0]
		var owned := bool(s.get(key, false))
		var slot: Dictionary = relic_slots[key]
		var icon: Art.ItemIcon = slot.icon
		if icon.owned != owned:
			icon.owned = owned
			(slot.panel as PanelContainer).theme_type_variation = "SlotOwned" if owned else "SlotEmpty"
			(slot.label as Label).modulate.a = 1.0 if owned else 0.6
			if owned and _prev.has(key):
				_flash(slot.panel)
	var fan := bool(s.get("fan", false))
	var lane := int(s.get("lane_left", 0))
	lane_label.visible = fan
	if lane > 0:
		lane_label.text = "LANE %s LEFT" % P.count(lane)
		lane_label.add_theme_color_override("font_color", P.BRASS_LIGHT)
	else:
		lane_label.text = "LANE CLEAR"
		lane_label.add_theme_color_override("font_color", P.CYAN)

	var unload := float(s.get("unload_progress", -1.0))
	unload_panel.visible = unload >= 0.0
	if unload >= 0.0:
		unload_meter.set_value(unload, not _prev.has("unload_progress") or float(_prev.unload_progress) < 0.0)
		unload_value.text = "%d%%" % int(round(clampf(unload, 0.0, 1.0) * 100.0))

	var prompt := str(s.get("prompt", ""))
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
	label.text = text
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	label.custom_minimum_size.x = minf(ceilf(width) + 2.0, max_width)


## Renders "E  Unload $35    B  Supplies" with the leading key of each hint as a keycap.
func _set_prompt(text: String) -> void:
	if text == _prompt_text:
		return
	_prompt_text = text
	var parts: Array[String] = []
	var caps := 0
	var start := 0
	var segments: Array[String] = []
	for m in _key_split.search_all(text):
		segments.append(text.substr(start, m.get_start() - start))
		start = m.get_end()
	segments.append(text.substr(start))
	for segment in segments:
		var hint := _key_hint.search(segment)
		if hint:
			caps += 1
			parts.append("[bgcolor=#15262b][color=#f3ebdd] %s [/color][/bgcolor]\u00a0\u00a0%s" % [_escape(hint.get_string(1)), _escape(hint.get_string(2))])
		else:
			parts.append(_escape(segment))
	prompt_label.text = "[center]%s[/center]" % "      ".join(parts)
	var font := prompt_label.get_theme_font("normal_font")
	var font_size := prompt_label.get_theme_font_size("normal_font_size")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + caps * 18.0 + segments.size() * 8.0
	prompt_label.custom_minimum_size.x = minf(ceilf(width) + 4.0, PROMPT_MAX)


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


func _show_notice(text: String) -> void:
	if _notice_tween:
		_notice_tween.kill()
	if text == "":
		notice_panel.visible = false
		return
	_set_wrapped(notice_label, text, NOTICE_MAX)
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
	delta_label.add_theme_color_override("font_color", P.BRASS_LIGHT if delta > 0 else Color("ff9a86"))
	delta_label.size = delta_label.get_combined_minimum_size()
	var r := cash_panel.get_global_rect()
	var origin := get_global_rect().position
	var start := Vector2(r.end.x - delta_label.size.x - 16, r.end.y + 4) - origin
	delta_label.position = start
	delta_label.modulate.a = 1.0
	_delta_tween = create_tween().set_parallel()
	_delta_tween.tween_property(delta_label, "position:y", start.y + 18, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_delta_tween.tween_property(delta_label, "modulate:a", 0.0, 0.5).set_delay(0.7)
	cash_label.modulate = P.BRASS_LIGHT if delta > 0 else Color("ffb4a6")
	_cash_tween = create_tween()
	_cash_tween.tween_property(cash_label, "modulate", Color.WHITE, 0.6)


func _flash(target: CanvasItem) -> void:
	target.modulate = Color(1.6, 1.45, 1.0)
	var tw := create_tween()
	tw.tween_property(target, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)
