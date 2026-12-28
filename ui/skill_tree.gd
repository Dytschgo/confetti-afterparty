extends Control
## The ring of skills. Find stands in the middle, six active skills around it,
## and between each two of them the passive that both unlock at level 3. The
## page only shows and asks; the shop owns every purchase and every slot.
signal picked(id: String)
signal train(id: String)
signal equip(slot: int, id: String)
signal choose_slot(id: String)
signal edit_slot(slot: int)
signal reset
signal rewards
signal help

const P = preload("res://ui/ui_theme.gd")
const Glow = preload("res://ui/afterglow.gd")
const Medal = preload("res://ui/skill_medal.gd")
const Slot = preload("res://ui/skill_slot.gd")
const Drag = preload("res://ui/skill_drag.gd")
const Detail = preload("res://ui/skill_detail.gd")
const Ring = Glow.Ring
const Controls = preload("res://game/controls.gd")
## The wheel is planned on a sheet of 1000 x 700.
const SHEET := Vector2(1000, 700)
const MIDDLE := Vector2(500, 337)
const SIDE := 408.0
const BELT := 72.0
const TRAINED := Color("4af9e0")
const HOT := Color("ffbf54")
const SLATE := Color("536e79")
const FADED := Color("365b6a")
const REACHED := Color("78bdc5")
# Some names lean outwards, away from the lines beside them.
const LEAN := {"typhoon_drones": -0.21, "prism_ricochet": -0.05, "annihilator": 0.05, "chrono_singularity": 0.21}

var selected := "find"
var reduced := false
var points := 0
var nodes := {}
var detail := Detail.new()
var drag := Drag.new()
var slots: Array[Button] = []
var help_button: Button
var reset_button: Button
var train_button: Button:
	get: return detail.train_button
var equip_button: Button:
	get: return detail.equip_button
var _data := {}
var _keys: Array = []
var _captions := {}
var _sky := Control.new()
var _links := Control.new()
var _belt := Control.new()
var _hint := Label.new()
var _heads: Array[Button] = []
var _close: Button
var _message := 0.0
var _pointer := false
var _tween: Tween


func _init() -> void:
	name = "SkillTree"
	mouse_filter = MOUSE_FILTER_IGNORE
	for layer: Array in [[_sky, "Sky", _draw_sky], [_links, "Lines", _draw_links]]:
		layer[0].name = layer[1]
		layer[0].mouse_filter = MOUSE_FILTER_IGNORE
		layer[0].draw.connect(layer[2])
		add_child(layer[0])
	for id: String in ["find"] + Ring.ACTIVES + Ring.PASSIVES:
		var words := Label.new()
		words.name = "Caption_" + id
		words.theme_type_variation = "HudBody"
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		words.mouse_filter = MOUSE_FILTER_IGNORE
		words.add_theme_constant_override("outline_size", 7)
		words.add_theme_color_override("font_outline_color", Color(P.SHADE, 0.92))
		words.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		words.visible = id != "find"
		add_child(words)
		_captions[id] = words
	for id: String in ["find"] + Ring.ACTIVES + Ring.PASSIVES:
		var medal := Medal.new(id)
		add_child(medal)
		nodes[id] = medal
		medal.focus_entered.connect(_focus_node.bind(id))
		medal.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton:
				_pointer = true
			elif event is InputEventKey:
				_pointer = false)
		medal.pressed.connect(_press.bind(id))
		drag.watch(medal, func() -> String: return id if int(_data.get(id, {}).get("rank", 0)) > 0 else "")
	add_child(detail)
	detail.train.connect(train.emit)
	detail.equip.connect(choose_slot.emit)
	detail.rewards.connect(rewards.emit)
	detail.go.connect(select.bind(true))
	detail.picked.connect(picked.emit)
	detail.mode_changed.connect(_link)
	_belt.name = "Belt"
	_belt.mouse_filter = MOUSE_FILTER_IGNORE
	_belt.draw.connect(_draw_belt)
	add_child(_belt)
	for i in 5:
		var slot := Slot.new(i)
		_belt.add_child(slot)
		slots.append(slot)
		drag.add_slot(slot)
		slot.pressed.connect(func() -> void:
			if not drag.swallowed():
				edit_slot.emit(i))
		slot.focus_entered.connect(func() -> void: picked.emit(slot.name))
	_hint.name = "Hint"
	_hint.theme_type_variation = "HudBody"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.mouse_filter = MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("font_size", 16)
	_belt.add_child(_hint)
	help_button = _foot("HowToPlay", "How to play", help.emit)
	reset_button = _foot("ResetSkills", "Reset  $10M", reset.emit)
	add_child(drag)
	drag.neutral = [_belt]
	drag.dropped.connect(equip.emit)
	drag.cleared.connect(func(slot: int, _id: String) -> void: equip.emit(slot, ""))
	drag.lifted.connect(quiet)
	resized.connect(_layout)
	set_process(false)


func _foot(id: String, words: String, go: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.text = words
	b.theme_type_variation = "GhostButton"
	b.add_theme_font_size_override("font_size", 16)
	var bare := StyleBoxEmpty.new()
	bare.content_margin_left = 32
	bare.content_margin_right = 8
	for style in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(style, bare)
	b.draw.connect(_draw_sign.bind(b))
	b.pressed.connect(go)
	b.focus_entered.connect(func() -> void: picked.emit(id))
	_belt.add_child(b)
	return b


## The place of a skill on the planning sheet.
static func place(id: String) -> Vector2:
	if id == "find":
		return MIDDLE
	var passive := id in Ring.PASSIVES
	var i := (Ring.PASSIVES if passive else Ring.ACTIVES).find(id)
	var turn := i * PI / 3.0 + (PI / 6.0 if passive else 0.0)
	var wide := (418.0 if i % 3 == 1 else 328.0) if passive else 343.0
	return MIDDLE + Vector2(wide * sin(turn), -(284.0 if passive else 245.0) * cos(turn))


func _board() -> Vector2:
	return Vector2(size.x - SIDE, size.y - BELT)


func at(sheet: Vector2) -> Vector2:
	return sheet * _board() / SHEET


func _layout() -> void:
	var board := _board()
	if board.x < 100.0:
		return
	for part: Control in [_sky, _links]:
		part.size = board
	drag.size = size
	var unit := minf(board.x / 1000.0, board.y / 690.0)
	for id: String in nodes:
		var side := roundf(unit * (190.0 if id == "find" else (88.0 if id in Ring.PASSIVES else 122.0)))
		var middle := at(place(id))
		nodes[id].size = Vector2(side, side)
		nodes[id].position = (middle - Vector2(side, side) * 0.5).round()
		var words: Label = _captions[id]
		words.add_theme_font_size_override("font_size", 15 if id in Ring.PASSIVES else 17)
		words.size = Vector2(190, 22)
		words.position = (middle + Vector2(side * LEAN.get(id, 0.0) - 95.0, side * (0.6 if id not in Ring.PASSIVES else 0.62))).round()
	detail.position = Vector2(board.x, 0)
	detail.size = Vector2(SIDE, board.y)
	_belt.position = Vector2(0, board.y)
	_belt.size = Vector2(size.x, BELT)
	for i in 5:
		slots[i].position = Vector2([98, 164, 230, 366, 432][i], (BELT - 54.0) * 0.5)
	reset_button.size = Vector2(reset_button.get_minimum_size().x, 40)
	reset_button.position = Vector2(size.x - 20 - reset_button.size.x, (BELT - 40) * 0.5)
	help_button.size = Vector2(help_button.get_minimum_size().x, 40)
	help_button.position = reset_button.position - Vector2(help_button.size.x + 16, 0)
	_hint.position = Vector2(502, 8)
	_hint.size = Vector2(help_button.position.x - 502 - 12, BELT - 16)
	_links.queue_redraw()


## groups: journey.skill_tree(). keys: the five places as they read now.
func fill(groups: Array, balance: int, loadout: Array, keys: Array) -> void:
	points = balance
	_keys = keys
	_data.clear()
	for group: Array in groups:
		for node: Dictionary in group:
			_data[node.id] = node
	if not nodes.has(selected):
		selected = "find"
	drag.loadout = loadout
	drag.keys = keys
	var owned := Ring.PASSIVES.filter(func(p: String) -> bool: return _data[p].rank > 0).size()
	for id: String in nodes:
		var node: Dictionary = _data[id]
		nodes[id].show_state({"level": node.rank, "top": node.max_rank, "state": state(id), "chosen": id == selected, "phase": owned / 2,
				"points_word": _lens(node.rank, owned)})
		nodes[id].accessibility_name = _spoken(id, owned)
		_captions[id].text = node.name
	for i in 5:
		slots[i].hold(loadout[i], keys[i])
	reset_button.accessibility_name = "Reset skills for $10,000,000"
	detail.fill(_data, points, keys)
	if _message <= 0.0:
		_tip()
	_ink()
	_links.queue_redraw()
	_link()


static func _lens(level: int, owned: int) -> String:
	if level == 0:
		return "1 SP"
	if owned >= 2:
		return ["", "Enhanced", "Master", "Afterglow"][owned / 2]
	return "1 passive" if owned == 1 else "0 passives"


func _spoken(id: String, owned: int) -> String:
	var node: Dictionary = _data[id]
	if id == "find" and node.rank:
		return "%s, %d of 6 passives" % [node.name, owned]
	var words := "Level %d of %d" % [node.rank, node.max_rank] if node.rank else ("Available for %d skill point%s" % [node.cost, "" if node.cost == 1 else "s"] if node.available else str(node.requirement))
	return "%s, %s" % [node.name, words if words else "Needs more skill points"]


func node(id: String) -> Dictionary:
	return _data.get(id, {})


func state(id: String) -> String:
	var data: Dictionary = _data[id]
	if data.rank >= data.max_rank:
		return "maxed"
	if data.rank > 0:
		return "owned"
	if data.available:
		return "ready"
	return "locked" if not str(data.requirement).is_empty() else "open"


func select(id: String, focus := false) -> void:
	if not nodes.has(id):
		return
	var before := selected
	selected = id
	nodes[before].chosen = false
	nodes[id].chosen = true
	nodes[id].move_to_front()
	move_child(drag, -1)
	if not _data.is_empty():
		detail.show_skill(id)
		_ink()
		_links.queue_redraw()
		_link()
	if focus:
		Controls.focus(nodes[id])


func _focus_node(id: String) -> void:
	if id != selected:
		select(id)
	picked.emit("Node_" + id)


## A click chooses. Enter, or A on a controller, trains what is chosen.
func _press(id: String) -> void:
	if drag.swallowed():
		return
	if _pointer:
		_pointer = false
		select(id)
		return
	select(id)
	act()


func act() -> void:
	var data: Dictionary = _data[selected]
	if data.available:
		train.emit(selected)
	elif selected == "find" and data.rank:
		rewards.emit()
	elif data.rank == 0 and selected in Ring.PASSIVES and _data.find.rank:
		for parent: String in data.parents:
			if _data[parent].rank < Ring.PAIR_LEVEL:
				select(parent, true)
				return
	elif data.rank == 0 and _data.find.rank == 0:
		select("find", true)
	else:
		train.emit(selected)


func _ink() -> void:
	for id: String in _captions:
		var tint := P.STEEL
		if id == selected or state(id) == "ready" or (id in Ring.PASSIVES and _data[id].rank):
			tint = P.GOLD
		elif _data[id].rank:
			tint = P.IVORY
		_captions[id].add_theme_color_override("font_color", tint)


func celebrate(ids: Array) -> void:
	for id: String in ids:
		nodes[id].spark(reduced)


func pop(slot: int) -> void:
	slots[slot].pop(reduced)


## A line in the belt: what just happened, or how to use the page.
func say(words: String, tint := P.GOLD) -> void:
	_hint.text = words
	_hint.accessibility_name = words
	_hint.add_theme_color_override("font_color", tint)
	_fit_hint()
	_message = P.notice_seconds(words)
	set_process(true)


func quiet() -> void:
	_message = 0.0
	_tip()


func _tip() -> void:
	_hint.text = "%s to train,  %s to equip" % [Controls.pad_name(KEY_ENTER, "menu"), Controls.pad_name(KEY_N, "menu")] if Controls.pad_active else "Drag in to equip, out to unequip"
	_hint.add_theme_color_override("font_color", P.STEEL)
	_fit_hint()


func _fit_hint() -> void:
	var px := 16
	while px > 12 and _hint.get_theme_font("font").get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > _hint.size.x:
		px -= 1
	_hint.add_theme_font_size_override("font_size", px)


func _process(delta: float) -> void:
	_message -= delta
	if _message <= 0.0:
		set_process(false)
		_tip()


func arrive() -> void:
	if _tween:
		_tween.kill()
	modulate.a = 1.0
	if not reduced:
		modulate.a = 0.0
		_tween = create_tween()
		_tween.tween_property(self, "modulate:a", 1.0, 0.16)


func link(heads: Array[Button], close: Button) -> void:
	_heads = heads
	_close = close
	_link()


## Arrow keys follow the ring. Past its edge lie the details and the belt.
func _link() -> void:
	if _heads.is_empty() or _data.is_empty():
		return
	var side := detail.stops()
	var foot: Array[Button] = slots.duplicate()
	foot.append_array([help_button, reset_button])
	var first_side: Button = nodes[selected] if side.is_empty() else side[0]
	for b: Button in [train_button, equip_button]:
		if b in side:
			first_side = b
			break
	for id: String in nodes:
		var b: Button = nodes[id]
		var from := place(id)
		for way: Array in [["left", Vector2.LEFT], ["right", Vector2.RIGHT], ["top", Vector2.UP], ["bottom", Vector2.DOWN]]:
			var best := _nearest(id, from, way[1])
			var to: Button = nodes[best] if best else b
			if best.is_empty():
				match way[0]:
					"right": to = first_side
					"top": to = _heads[mini(1, _heads.size() - 1)]
					"bottom": to = slots[0] if from.x < 420 else (slots[2] if from.x < 580 else slots[3])
			b.set("focus_neighbor_" + way[0], b.get_path_to(to))
	for i in side.size():
		var b := side[i]
		b.focus_neighbor_left = b.get_path_to(nodes[selected])
		b.focus_neighbor_right = b.get_path_to(b)
		b.focus_neighbor_top = b.get_path_to(side[i - 1] if i else _close)
		b.focus_neighbor_bottom = b.get_path_to(side[i + 1] if i + 1 < side.size() else help_button)
	if side.size() > 1 and side[0] == detail.tabs[0]:
		side[0].focus_neighbor_right = side[0].get_path_to(side[1])
		side[1].focus_neighbor_left = side[1].get_path_to(side[0])
		side[1].focus_neighbor_top = side[1].get_path_to(_close)
		if side.size() > 2:
			side[0].focus_neighbor_bottom = side[0].get_path_to(side[2])
	for i in foot.size():
		var b := foot[i]
		b.focus_neighbor_left = b.get_path_to(foot[maxi(0, i - 1)])
		b.focus_neighbor_right = b.get_path_to(foot[mini(i + 1, foot.size() - 1)])
		b.focus_neighbor_top = b.get_path_to(nodes[selected] if i < 5 or side.is_empty() else side[-1])
		b.focus_neighbor_bottom = b.get_path_to(_heads[0])
	var tops: Array[Button] = _heads.duplicate()
	tops.append(_close)
	for i in tops.size():
		var b := tops[i]
		b.focus_neighbor_left = b.get_path_to(tops[maxi(0, i - 1)])
		b.focus_neighbor_right = b.get_path_to(tops[mini(i + 1, tops.size() - 1)])
		b.focus_neighbor_top = b.get_path_to(slots[0])
		b.focus_neighbor_bottom = b.get_path_to(nodes[selected])
	var order: Array[Button] = _heads.duplicate()
	for id: String in ["find"] + Ring.ACTIVES + Ring.PASSIVES:
		order.append(nodes[id])
	order.append_array(side)
	order.append_array(foot)
	order.append(_close)
	for i in order.size():
		var b := order[i]
		b.focus_previous = b.get_path_to(order[i - 1])
		b.focus_next = b.get_path_to(order[(i + 1) % order.size()])


static func _nearest(from: String, here: Vector2, way: Vector2) -> String:
	var best := ""
	var least := INF
	for id: String in ["find"] + Ring.ACTIVES + Ring.PASSIVES:
		if id == from:
			continue
		var to := place(id) - here
		var along := to.dot(way)
		var off := absf(to.cross(way))
		if along <= 1.0 or off > along * 2.4:
			continue
		var score := to.length() + off * 1.46
		if score < least:
			least = score
			best = id
	return best


# --- Drawing ------------------------------------------------------------------

func _draw_sky() -> void:
	var board := _sky.size
	Glow.glow(_sky, at(MIDDLE), board.x * 0.5, Color("06ead2", 0.2))
	Glow.glow(_sky, Vector2(board.x * 0.12, board.y * 0.1), 260.0, Color("1c5f7a", 0.22))
	Glow.glow(_sky, Vector2(board.x * 0.86, board.y * 0.92), 280.0, Color("1c5f7a", 0.2))
	for piece: Array in [["confetti_left", Vector2(4, 0), 0.8], ["confetti_floor", Vector2(0, board.y - 202.0), 0.72], ["confetti_right", Vector2(board.x - 272.0, board.y - 104.0), 0.74]]:
		var picture: Texture2D = P.A.tex(piece[0])
		if picture:
			_sky.draw_texture_rect(picture, Rect2(piece[1], picture.get_size() * piece[2]), false, Color(1, 1, 1, 0.8))
	# Loose scraps, all in one drawing.
	var dice := RandomNumberGenerator.new()
	dice.seed = 731
	var corners := PackedVector2Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()
	for i in 260:
		var middle := Vector2(dice.randf() * board.x, dice.randf() * board.y)
		var half := Vector2(dice.randf_range(0.6, 2.0), dice.randf_range(0.3, 0.9))
		var turn := dice.randf() * PI
		var tint := Color([Color("d2a35a"), Color("19c6c6"), Color("add5db"), Color("f9cb68")][i % 4], dice.randf_range(0.12, 0.5))
		var n := corners.size()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(middle + (corner * half).rotated(turn))
			tints.append(tint)
		order.append_array([n, n + 1, n + 2, n, n + 2, n + 3])
	RenderingServer.canvas_item_add_triangle_array(_sky.get_canvas_item(), order, corners, tints)


func _path(points_on: PackedVector2Array, tint: Color, power: bool, wide: float) -> void:
	if power:
		for halo: Array in [[wide * 5.0, 0.1], [wide * 2.8, 0.2]]:
			_links.draw_polyline(points_on, Color(tint, halo[1]), halo[0], true)
	_links.draw_polyline(points_on, Color("021017"), wide + 2.4, true)
	_links.draw_polyline(points_on, tint, wide, true)
	if power:
		_links.draw_polyline(points_on, Color("fff7d4"), 0.8, true)


func _oval(half: Vector2, tint: Color, wide: float, dashed := false) -> void:
	var line := PackedVector2Array()
	for i in 121:
		line.append(at(MIDDLE + Vector2.from_angle(TAU * i / 120.0) * half))
	if dashed:
		for i in range(0, 120, 2):
			_links.draw_line(line[i], line[i].lerp(line[i + 1], 0.3), tint, wide, true)
	else:
		_links.draw_polyline(line, tint, wide, true)


func _draw_links() -> void:
	if _data.is_empty():
		return
	var faint := Color("82cbd5", 0.15)
	_oval(Vector2(202, 164), faint, 1.1)
	_oval(Vector2(211, 171), Color(faint, 0.3), 2.4, true)
	_oval(Vector2(383, 277), faint, 1.1)
	_oval(Vector2(453, 322), faint, 1.1)
	var home := MIDDLE
	var knots := []
	for i in 6:
		var id: String = Ring.ACTIVES[i]
		var level: int = _data[id].rank
		var here := place(id)
		var near: bool = selected == id or (selected in Ring.PASSIVES and id in Ring.parents(selected))
		var hot: bool = near and _data.find.rank > 0
		var tint: Color = HOT if hot else (TRAINED if level else FADED)
		_path(PackedVector2Array([at(home), at(here)]), tint, hot or level > 0, 3.0 if hot else (1.8 if level else 1.4))
		knots.append([true, home.lerp(here, 0.5 if i == 0 else (0.64 if i == 3 else 0.59)), tint, 7.5 if hot else 5.0, level > 0])
		for passive: String in Ring.links(id):
			var there := place(passive)
			var reach := level >= Ring.PAIR_LEVEL
			var near_too: bool = selected == passive or selected == id
			var line: Color = HOT if _data[passive].rank > 0 else ((HOT if reach else Color("d3a65a")) if near_too else (REACHED if reach else SLATE))
			var half := (here + there) * 0.5
			var bend := half + (half - home) * Vector2(0.042, 0.052)
			var curve := PackedVector2Array()
			for step in 13:
				var k := step / 12.0
				curve.append(at(here.lerp(bend, k).lerp(bend.lerp(there, k), k)))
			_path(curve, line, _data[passive].rank > 0 or near_too, 2.6 if near_too else 2.0)
			knots.append([false, (half + bend) * 0.5, line, 4.2, reach])
	for knot: Array in knots:
		var middle := at(knot[1])
		if knot[0]:
			Glow.diamond(_links, middle, knot[3], knot[2], knot[4])
		else:
			_links.draw_circle(middle, knot[3], knot[2] if knot[4] else Color("071720"), true, -1.0, true)
			_links.draw_arc(middle, knot[3], 0, TAU, 24, knot[2], 1.8, true)


## A question mark, and an arrow that runs back.
func _draw_sign(b: Button) -> void:
	var c := Vector2(18, b.size.y * 0.5)
	var ink := P.TEAL_LIGHT if b.is_hovered() or b.has_focus(true) else P.STEEL
	if b == help_button:
		b.draw_arc(c, 8.0, 0, TAU, 32, ink, 1.5, true)
		var font := P.font(700)
		var wide := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		b.draw_string(font, c + Vector2(-wide * 0.5, 4.5), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)
	else:
		b.draw_arc(c, 7.0, -PI * 0.8, PI * 0.75, 28, ink, 1.6, true)
		var tip := c + Vector2.from_angle(-PI * 0.8) * 7.0
		b.draw_polyline(PackedVector2Array([tip + Vector2(-1.5, -5), tip + Vector2(-0.5, 0.5), tip + Vector2(5, 0)]), ink, 1.6, true)


func _draw_belt() -> void:
	var box := Rect2(Vector2.ZERO, _belt.size)
	_belt.draw_polygon(PackedVector2Array([Vector2(1, 0), Vector2(box.end.x - 1, 0), Vector2(box.end.x - 1, box.end.y - 14), Vector2(box.end.x - 14, box.end.y - 1), Vector2(14, box.end.y - 1), Vector2(1, box.end.y - 14)]),
			PackedColorArray([Color("06303aF0"), Color("042029F0"), Color("021218F0"), Color("021218F0"), Color("03191fF0"), Color("03191fF0")]))
	_belt.draw_line(Vector2(0, 0.5), Vector2(box.end.x, 0.5), Color(P.LINE, 0.5), 1.0)
	_belt.draw_line(Vector2(302, 16), Vector2(302, BELT - 16), Color(P.LINE, 0.4), 1.0)
	var font := P.font(650, false, 2)
	for words: Array in [["ACTIVE", 26.0], ["BOSS", 318.0]]:
		_belt.draw_string(font, Vector2(words[1], BELT * 0.5 + 5), words[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.STEEL)
