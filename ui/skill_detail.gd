extends PanelContainer
## The right side of the skill tree: what the chosen skill does while cleaning
## and in the boss fight, what the next level changes, and what it leads to.
signal train(id: String)
signal equip(id: String)
signal rewards
signal go(id: String)
signal picked(id: String)
signal mode_changed

const P = preload("res://ui/ui_theme.gd")
const Quiet = preload("res://ui/quiet_list.gd")
const Glow = preload("res://ui/afterglow.gd")
const Facts = preload("res://ui/skill_facts.gd")
const Dialog = preload("res://ui/skill_dialog.gd")
const Controls = preload("res://game/controls.gd")
const Ring = Glow.Ring
const PAIR := Ring.PAIR_LEVEL

var boss := false
var id := "find"
var train_button := Button.new()
var equip_button := Button.new()
var tabs: Array[Button] = []
var links: Array[Button] = []
var _nodes := {}
var _points := 0
var _keys: Array = []
var _title := Label.new()
var _level := Label.new()
var _pips := Control.new()
var _tab_row := HBoxContainer.new()
var _about := Label.new()
var _figures := GridContainer.new()
var _related := VBoxContainer.new()
var _head := Label.new()
var _note := Label.new()
var _wake: Texture2D


func _init() -> void:
	name = "Detail"
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	var glass := StyleBoxEmpty.new()
	glass.content_margin_left = 28
	glass.content_margin_right = 26
	glass.content_margin_top = 18
	glass.content_margin_bottom = 16
	add_theme_stylebox_override("panel", glass)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	column.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(column)
	_line(column, _title, "Title", "Heading", 29)
	var row := HBoxContainer.new()
	column.add_child(row)
	_line(row, _level, "Level", "HudBody", 16)
	_pips.name = "Pips"
	_pips.custom_minimum_size = Vector2(150, 18)
	_pips.size_flags_horizontal = SIZE_EXPAND_FILL
	_pips.mouse_filter = MOUSE_FILTER_IGNORE
	_pips.draw.connect(_draw_pips)
	row.add_child(_pips)
	_tab_row.add_theme_constant_override("separation", 22)
	column.add_child(_tab_row)
	_tab_row.draw.connect(func() -> void: _tab_row.draw_line(Vector2(0, _tab_row.size.y - 1), Vector2(_tab_row.size.x, _tab_row.size.y - 1), Color(P.LINE, 0.35), 1.0))
	for i in 2:
		var tab := Button.new()
		tab.name = ["CleaningTab", "BossTab"][i]
		tab.text = ["Cleaning", "Boss fight"][i]
		tab.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		tab.add_theme_font_size_override("font_size", 17)
		tab.pressed.connect(set_mode.bind(i == 1))
		tab.focus_entered.connect(func() -> void: picked.emit(tab.name))
		_tab_row.add_child(tab)
		tabs.append(tab)
	_line(column, _about, "About", "Body", 17)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_figures.name = "Figures"
	_figures.columns = 4
	_figures.add_theme_constant_override("h_separation", 14)
	_figures.add_theme_constant_override("v_separation", 5)
	column.add_child(_figures)
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(gap)
	_related.name = "Related"
	_related.add_theme_constant_override("separation", 6)
	column.add_child(_related)
	_line(column, _note, "Note", "Muted", 15)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for entry: Array in [[train_button, "TrainButton", "Button", 48], [equip_button, "TreeEquip", "GhostButton", 42]]:
		var b: Button = entry[0]
		b.name = entry[1]
		b.theme_type_variation = entry[2]
		b.custom_minimum_size.y = entry[3]
		b.add_theme_font_size_override("font_size", 18 if b == train_button else 17)
		b.focus_entered.connect(func() -> void: picked.emit(b.name))
		column.add_child(b)
	train_button.pressed.connect(func() -> void: train.emit(id))
	equip_button.pressed.connect(func() -> void:
		if id == "find":
			rewards.emit()
		else:
			equip.emit(id))


func _line(parent: Control, label: Label, title: String, style: String, px: int) -> void:
	label.name = title
	label.theme_type_variation = style
	label.add_theme_font_size_override("font_size", px)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)


func set_mode(fight: bool) -> void:
	if id == "find" or boss == fight:
		return
	boss = fight
	_write()
	mode_changed.emit()


func fill(nodes: Dictionary, points: int, keys: Array) -> void:
	_nodes = nodes
	_points = points
	_keys = keys
	_write()


func show_skill(skill: String) -> void:
	if skill != id or links.is_empty():
		id = skill
		_write()


func _level_of(skill: String) -> int:
	return int(_nodes[skill].rank)


func _owned_passives() -> int:
	return Ring.PASSIVES.filter(func(s: String) -> bool: return _level_of(s) > 0).size()


## The passives that the next level of this skill opens.
func gains(skill: String) -> Array:
	if skill not in Ring.ACTIVES or _level_of(skill) != PAIR - 1:
		return []
	return Ring.links(skill).filter(func(passive: String) -> bool:
		return Ring.parents(passive).all(func(p: String) -> bool: return p == skill or _level_of(p) >= PAIR))


func _write() -> void:
	if _nodes.is_empty():
		return
	var node: Dictionary = _nodes[id]
	var level: int = node.rank
	var top: int = node.max_rank
	var root := id == "find"
	var passive := id in Ring.PASSIVES
	var phase := _owned_passives() / 2
	_wake = P.A.tex(Facts.WAKE[id]) if Facts.WAKE.has(id) else null
	_title.text = node.name
	_level.text = "%d / 6 passives" % _owned_passives() if root else ("Level %d / %d" % [level, top] if level else ("Locked" if passive else "Not trained"))
	_level.add_theme_color_override("font_color", P.IVORY if level or root else P.STEEL)
	_pips.queue_redraw()
	_tab_row.visible = not root
	for i in 2:
		var on := (i == 1) == boss
		Quiet.tab_look(tabs[i], on)
		tabs[i].accessibility_name = tabs[i].text + (", shown" if on else "")
	_about.text = Facts.about(id, boss, node)
	for child in _figures.get_children():
		_figures.remove_child(child)
		child.queue_free()
	for row: Array in Facts.figures(id, level, boss):
		_figure(row)
	_figures.visible = _figures.get_child_count() > 0
	_relate(node, level, phase)
	var cost: int = node.cost
	train_button.visible = not (root and level > 0)
	train_button.disabled = not node.available
	train_button.focus_mode = FOCUS_NONE if train_button.disabled else FOCUS_ALL
	if level >= top:
		train_button.text = "Maximum level"
	elif not root and _level_of("find") == 0:
		train_button.text = "Unlock Find first"
	elif passive and level == 0:
		train_button.text = "Both skills need level %d" % PAIR
	elif cost > _points:
		train_button.text = "Need %d more SP" % (cost - _points)
	else:
		train_button.text = "%s   |   %d SP" % ["Upgrade" if level else "Unlock", cost]
	train_button.accessibility_name = "%s, %s" % [node.name, train_button.text.replace("   |  ", ",").replace("SP", "skill points")]
	equip_button.visible = level > 0 and (not passive or boss)
	var slot: int = node.slot
	if root:
		equip_button.text = "Skill point rewards"
	elif slot >= 0 and slot < _keys.size():
		equip_button.text = "Change slot (%s)" % _keys[slot]
	else:
		equip_button.text = "Equip boss passive" if passive else "Equip skill"
	queue_redraw()


func _figure(row: Array) -> void:
	var now: String = row[1]
	var next: String = row[2]
	var same := now == next
	for i in 4:
		var label := Label.new()
		label.theme_type_variation = "HudBody" if i != 0 else "Muted"
		label.add_theme_font_size_override("font_size", 16)
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.text = [row[0], now if now else ("" if next else "–"), "→" if now and next and not same else "", "" if same else next][i]
		if i == 0:
			label.size_flags_horizontal = SIZE_EXPAND_FILL
		else:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if i == 2:
			label.add_theme_color_override("font_color", P.HINT)
		if i == 3:
			label.custom_minimum_size.x = 56
			label.add_theme_color_override("font_color", P.TEAL_LIGHT)
		_figures.add_child(label)


func _relate(node: Dictionary, level: int, phase: int) -> void:
	for child in _related.get_children():
		_related.remove_child(child)
		if child != _head:
			child.queue_free()
	links.clear()
	_head.theme_type_variation = "Eyebrow"
	_head.add_theme_color_override("font_color", P.HINT)
	_head.mouse_filter = MOUSE_FILTER_IGNORE
	_related.add_child(_head)
	var note := ""
	if id == "find":
		_head.text = "FIND EVOLVES WITH YOUR PASSIVES"
		for i in range(1, 4):
			_stage(Ring.FIND_NAMES[i], i * 2, phase >= i)
		note = "Always on %s while cleaning." % Controls.label(KEY_F, "rooms") if level else "Unlock Find to start training active skills."
	elif _level_of("find") == 0:
		_head.text = "START IN THE MIDDLE"
		_pair("find", "1 SP", P.AMBER)
	elif id in Ring.PASSIVES:
		_head.text = "UNLOCKED BY" if level else "REACH LEVEL %d IN BOTH" % PAIR
		for parent: String in node.parents:
			var n := _level_of(parent)
			_pair(parent, "Lv. %d" % n if n >= PAIR else "%d / %d" % [n, PAIR], P.TEAL_LIGHT if n >= PAIR else P.AMBER)
		if level == 0:
			note = "Level 1 comes free."
		elif boss:
			note = "On boss slot %s." % _keys[node.slot] if node.slot >= 3 else "Equip it for the next boss fight."
		else:
			note = "Works by itself whenever it is ready."
	else:
		var opens := gains(id)
		_head.text = "UNLOCKS AT LEVEL %d" % PAIR if opens else "LINKED PASSIVES"
		for passive: String in (opens if opens else Ring.links(id)):
			var n := _level_of(passive)
			var ready := Ring.parents(passive).filter(func(p: String) -> bool: return _level_of(p) >= PAIR).size()
			_pair(passive, "Passive" if opens else ("Lv. %d" % n if n else "%d / 2" % ready), P.AMBER if opens or not n else P.TEAL_LIGHT)
		var after := (_owned_passives() + opens.size()) / 2
		if after > phase:
			note = "Find evolves into %s." % Ring.FIND_NAMES[after]
	_note.text = note
	_note.visible = not note.is_empty()


func _stage(title: String, count: int, on: bool) -> void:
	var line := Control.new()
	line.custom_minimum_size.y = 26
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.draw.connect(func() -> void:
		Glow.diamond(line, Vector2(8, 13), 6.0, P.TEAL_LIGHT if on else P.HINT, on)
		var font := P.font(600)
		line.draw_string(font, Vector2(26, 19), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, P.IVORY if on else P.STEEL)
		line.draw_string(font, Vector2(0, 19), "%d passives" % count, HORIZONTAL_ALIGNMENT_RIGHT, line.size.x, 16, P.TEAL_LIGHT if on else P.HINT))
	_related.add_child(line)


func _pair(skill: String, status: String, tint: Color) -> void:
	var b := Dialog.PairRow.new()
	b.name = "Go_" + skill
	b.skill = "" if skill == "find" else skill
	b.title = _nodes[skill].name
	b.status = status
	b.tint = tint
	b.focus_mode = FOCUS_ALL
	b.custom_minimum_size.y = 38
	b.accessibility_name = "%s, %s" % [b.title, status]
	b.pressed.connect(func() -> void: go.emit(skill))
	b.focus_entered.connect(func() -> void: picked.emit(b.name))
	_related.add_child(b)
	links.append(b)


## Everything here that takes the focus, from top to bottom.
func stops() -> Array[Button]:
	var out: Array[Button] = []
	if _tab_row.visible:
		out.append_array(tabs)
	out.append_array(links)
	for b: Button in [train_button, equip_button]:
		if b.visible and not b.disabled:
			out.append(b)
	return out


func _draw_pips() -> void:
	var node: Dictionary = _nodes.get(id, {})
	if node.is_empty():
		return
	var top: int = 6 if id == "find" else node.max_rank
	var on: int = _owned_passives() if id == "find" else node.rank
	var x := 10.0
	for i in top:
		var tint := P.TEAL_LIGHT if i < on else (P.AMBER if i == on and node.available and id != "find" else Color("28484f"))
		var box := PackedVector2Array([Vector2(x + 3, 6), Vector2(x + 21, 6), Vector2(x + 18, 13), Vector2(x, 13)])
		if i <= on and tint != Color("28484f"):
			Glow.glow(_pips, Vector2(x + 10, 9.5), 16.0, Color(tint, 0.25))
		_pips.draw_colored_polygon(box, tint)
		x += 23.0


func _draw() -> void:
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
			PackedColorArray([Color("04262eE6"), Color("021218E0"), Color("010c12E6"), Color("02151bE6")]))
	draw_polyline_colors(PackedVector2Array([Vector2(0.5, 0), Vector2(0.5, size.y * 0.35), Vector2(0.5, size.y)]),
			PackedColorArray([Color(P.LINE, 0.4), Color(P.A.AQUA, 0.75), Color(P.LINE, 0.35)]), 1.2, true)
	if _wake:
		var wide := size.x * 0.86
		var high := wide * _wake.get_height() / _wake.get_width()
		draw_texture_rect(_wake, Rect2(size.x - wide, 0, wide, high), false, Color(1, 1, 1, 0.34))
	elif id != "find":
		var picture := Glow.art(id)
		if picture:
			draw_texture_rect(picture, Rect2(size.x - 170, -36, 190, 190), false, Color(0.75, 0.85, 0.9, 0.17))
