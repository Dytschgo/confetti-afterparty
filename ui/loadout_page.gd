extends Control
## The five places side by side: three active skills, which are the Ultras of the
## boss fight, and two boss passives. Every unlocked skill waits below them.
## Between attempts and in the Works this page is the fight kit.
signal picked(id: String)
signal equip(slot: int, id: String)
signal choose_slot(id: String)
signal edit_slot(slot: int)
signal leave

const P = preload("res://ui/ui_theme.gd")
const Glow = preload("res://ui/afterglow.gd")
const Medal = preload("res://ui/skill_medal.gd")
const Slot = preload("res://ui/skill_slot.gd")
const Drag = preload("res://ui/skill_drag.gd")
const Facts = preload("res://ui/skill_facts.gd")
const Build = preload("res://game/campaign/boss_build.gd")
const Controls = preload("res://game/controls.gd")
const Ring = Glow.Ring
const GAP := 16.0
const CARD := Vector2(236, 316)
const BOSS := Vector2(396, 150)
const TOP := 72.0
const POOL_Y := 404.0

var reduced := false
var drag := Drag.new()
var slots: Array[Button] = []
var medals := {}
var done := Button.new()
var _cards: Array[Control] = []
var _names := {}
var _title: Label
var _summary: Label
var _hint: Label
var _pool: Label
var _tip := ""
var _message := 0.0


func _init() -> void:
	name = "Loadout"
	mouse_filter = MOUSE_FILTER_IGNORE
	_title = _text(self, "Title", "Heading", Rect2(28, 18, 380, 40), 28)
	_summary = _text(self, "Summary", "Muted", Rect2(420, 20, 756, 38), 17, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 5:
		var card := Control.new()
		card.name = "Card%d" % (i + 1)
		card.mouse_filter = MOUSE_FILTER_IGNORE
		card.position = Vector2(24 + i * (CARD.x + GAP), TOP) if i < 3 else Vector2(780, TOP + (i - 3) * (BOSS.y + GAP))
		card.size = CARD if i < 3 else BOSS
		add_child(card)
		card.draw.connect(_draw_card.bind(card, i))
		var slot := Slot.new(i, 116.0 if i < 3 else 92.0)
		slot.position = Vector2((CARD.x - 116) * 0.5, 36) if i < 3 else Vector2(20, 24)
		card.add_child(slot)
		slots.append(slot)
		drag.add_slot(slot)
		slot.pressed.connect(func() -> void:
			if not drag.swallowed():
				edit_slot.emit(i))
		slot.focus_entered.connect(func() -> void: picked.emit(slot.name))
		if i < 3:
			_text(card, "Level", "HudBody", Rect2(116, 10, CARD.x - 132, 22), 15, HORIZONTAL_ALIGNMENT_RIGHT)
			_text(card, "Skill", "CardTitle", Rect2(10, 157, CARD.x - 20, 28), 20, HORIZONTAL_ALIGNMENT_CENTER)
			_wrap(_text(card, "Clean", "Muted", Rect2(18, 188, CARD.x - 36, 58), 15))
			_wrap(_text(card, "Fight", "HudBody", Rect2(18, 257, CARD.x - 36, 54), 15))
		else:
			_text(card, "Level", "HudBody", Rect2(BOSS.x - 122, 26, 102, 28), 15, HORIZONTAL_ALIGNMENT_RIGHT)
			_text(card, "Skill", "CardTitle", Rect2(134, 26, BOSS.x - 254, 28), 20)
			_wrap(_text(card, "Fight", "HudBody", Rect2(134, 60, BOSS.x - 154, 82), 15))
		_cards.append(card)
	_pool = _text(self, "PoolTitle", "Eyebrow", Rect2(28, POOL_Y, 700, 22), 13)
	for id: String in Ring.ACTIVES + Ring.PASSIVES:
		var medal := Medal.new(id)
		medal.name = "Pool_" + id
		medal.size = Vector2(62, 62)
		add_child(medal)
		medals[id] = medal
		_names[id] = _text(self, "PoolName_" + id, "HudBody", Rect2(0, 0, 120, 20), 14, HORIZONTAL_ALIGNMENT_CENTER)
		_names[id].vertical_alignment = VERTICAL_ALIGNMENT_TOP
		# Twelve skills side by side leave room for one word in a line.
		_names[id].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_names[id].add_theme_constant_override("line_spacing", -3)
		medal.focus_entered.connect(func() -> void: picked.emit(medal.name))
		medal.pressed.connect(func() -> void:
			if not drag.swallowed():
				choose_slot.emit(id))
		drag.watch(medal, func() -> String: return id)
	_hint = _text(self, "Hint", "HudBody", Rect2(28, 556, 860, 44), 16)
	done.name = "Done"
	done.position = Vector2(916, 554)
	done.size = Vector2(260, 48)
	done.add_theme_font_size_override("font_size", 18)
	done.pressed.connect(leave.emit)
	done.focus_entered.connect(func() -> void: picked.emit("Done"))
	add_child(done)
	add_child(drag)
	drag.neutral.assign(_cards)
	drag.dropped.connect(equip.emit)
	drag.cleared.connect(func(slot: int, _id: String) -> void: equip.emit(slot, ""))
	resized.connect(func() -> void: drag.size = size)
	set_process(false)


func _text(parent: Control, id: String, style: String, box: Rect2, px: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.name = id
	label.theme_type_variation = style
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	parent.add_child(label)
	label.position = box.position
	label.size = box.size
	return label


func _wrap(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.add_theme_constant_override("line_spacing", -1)


## stage: "rooms", "works" (before the fight) or "retry" (between attempts).
func fill(belt: RefCounted, stage: String, keys: Array) -> void:
	var loadout: Array = belt.equipped_ids() + belt.boss_passives()
	drag.loadout = loadout
	drag.keys = keys
	_title.text = {"rooms": "Loadout", "works": "Before the fight", "retry": "Next attempt"}[stage]
	_summary.text = "Counts from the next attempt." if stage == "retry" else "Your three skills are also your Ultras."
	done.text = {"rooms": "Close", "works": "Back to the Works", "retry": "Back to fight menu"}[stage]
	done.theme_type_variation = "GhostButton" if stage == "rooms" else "Button"
	for i in 5:
		var id: String = loadout[i]
		var card := _cards[i]
		slots[i].hold(id, keys[i])
		var level: int = belt.skill_level(id) if id else 0
		card.get_node("Level").text = "Level %d / %d" % [level, Ring.limit(id)] if id else ""
		card.get_node("Skill").text = Glow.skill_name(id) if id else "Empty slot"
		card.get_node("Skill").add_theme_color_override("font_color", P.IVORY if id else P.STEEL)
		if i < 3:
			card.get_node("Clean").text = Facts.about(id, false) if id else "Drag a skill here."
			card.get_node("Fight").text = "Ultra: " + Build.value(id, level, Ring.signature(level)).replace("  ·  ", ", ").replace(" · ", ", ") if id else ""
			card.get_node("Fight").add_theme_color_override("font_color", P.GOLD)
		else:
			card.get_node("Fight").text = "%s Every %d s." % [Ring.FIGHT[id], Ring.BOSS_WAIT[level]] if id else "Drag a passive here."
			card.get_node("Fight").add_theme_color_override("font_color", P.STEEL_LIGHT if id else P.STEEL)
		card.queue_redraw()
	var owned := medals.keys().filter(func(id: String) -> bool: return belt.skill_level(id) > 0)
	_pool.text = "YOUR SKILLS" if owned else "NO SKILLS YET, TRAIN ONE IN THE SKILL TREE"
	var step := minf(148.0, 1152.0 / maxi(1, owned.size()))
	for id: String in medals:
		var at := owned.find(id)
		medals[id].visible = at >= 0
		_names[id].visible = at >= 0
		if at < 0:
			continue
		var x := 24.0 + step * (at + 0.5)
		medals[id].position = Vector2(roundf(x - 31.0), POOL_Y + 32.0)
		medals[id].show_state({"level": belt.skill_level(id), "top": Ring.limit(id), "state": "owned"})
		_names[id].text = Glow.skill_name(id)
		_names[id].position = Vector2(x - (step - 6.0) * 0.5, POOL_Y + 102.0)
		_names[id].size = Vector2(step - 6.0, 36.0)
		var slot := loadout.find(id)
		_names[id].add_theme_color_override("font_color", P.STEEL if slot < 0 else (P.GOLD if slot >= 3 else P.TEAL_LIGHT))
		medals[id].accessibility_name = "%s, level %d, %s" % [_names[id].text, belt.skill_level(id), "slot " + keys[slot] if slot >= 0 else "not equipped"]
	var ultras := loadout.slice(0, 3).filter(func(id: String) -> bool: return not id.is_empty()).size()
	_tip = "%s on a slot to fill, swap or empty it." % Controls.pad_name(KEY_ENTER, "menu") if Controls.pad_active else "Drag to equip or swap. Drag out of a slot to unequip."
	if stage != "rooms":
		_tip = "Land hits to charge an Ultra, then press %s%s." % [Controls.label(KEY_X, "fight"), ". %s picks the next one" % Controls.label(KEY_C, "fight") if ultras > 1 else ""] if ultras \
				else "Equip an active skill to bring an Ultra into the fight."
	if _message <= 0.0:
		_rest()


func _rest() -> void:
	_hint.text = _tip
	_hint.add_theme_color_override("font_color", P.STEEL)


func quiet() -> void:
	_message = 0.0
	_rest()


func say(words: String, tint := P.GOLD) -> void:
	_hint.text = words
	_hint.accessibility_name = words
	_hint.add_theme_color_override("font_color", tint)
	_message = P.notice_seconds(words)
	set_process(true)


func _process(delta: float) -> void:
	_message -= delta
	if _message <= 0.0:
		set_process(false)
		_rest()


func pop(slot: int) -> void:
	slots[slot].pop(reduced)


func focus_slot(index: int) -> void:
	Controls.focus(slots[clampi(index, 0, 4)])


func link(heads: Array[Button], close: Button) -> void:
	var pool: Array[Button] = []
	for id: String in medals:
		if medals[id].visible:
			pool.append(medals[id])
	var tops := heads.duplicate()
	tops.append(close)
	var rows: Array = [tops, slots]
	if pool:
		rows.append(pool)
	rows.append([done])
	for r in rows.size():
		var line: Array = rows[r]
		var above: Array = rows[r - 1]
		var below: Array = rows[(r + 1) % rows.size()]
		for i in line.size():
			var b: Button = line[i]
			b.focus_neighbor_left = b.get_path_to(line[maxi(0, i - 1)])
			b.focus_neighbor_right = b.get_path_to(line[mini(i + 1, line.size() - 1)])
			b.focus_neighbor_top = b.get_path_to(_across(b, above))
			b.focus_neighbor_bottom = b.get_path_to(_across(b, below))
	# The two boss places stand above each other.
	slots[3].focus_neighbor_bottom = slots[3].get_path_to(slots[4])
	slots[4].focus_neighbor_top = slots[4].get_path_to(slots[3])
	slots[4].focus_neighbor_left = slots[4].get_path_to(slots[2])
	var order: Array[Button] = heads.duplicate()
	order.append_array(slots)
	order.append_array(pool)
	order.append_array([done, close])
	for i in order.size():
		order[i].focus_previous = order[i].get_path_to(order[i - 1])
		order[i].focus_next = order[i].get_path_to(order[(i + 1) % order.size()])


static func _across(from: Button, line: Array) -> Button:
	var best: Button = line[0]
	for b: Button in line:
		if absf(b.get_global_rect().get_center().x - from.get_global_rect().get_center().x) < absf(best.get_global_rect().get_center().x - from.get_global_rect().get_center().x):
			best = b
	return best


func _draw() -> void:
	draw_line(Vector2(24, POOL_Y - 2), Vector2(size.x - 24, POOL_Y - 2), Color(P.LINE, 0.3), 1.0)
	draw_line(Vector2(24, 542), Vector2(size.x - 24, 542), Color(P.LINE, 0.3), 1.0)


func _draw_card(card: Control, i: int) -> void:
	var tone := P.BRASS if i >= 3 else P.A.AQUA
	var held: bool = not slots[i].id.is_empty()
	var box := P.A.glass("stat_plate")
	box.radius = 10.0
	box.line_top = Color(tone, 0.6 if held else 0.28)
	box.line_bottom = Color(tone, 0.22 if held else 0.14)
	card.draw_style_box(box, Rect2(Vector2.ZERO, card.size))
	if held:
		Glow.glow(card, slots[i].position + slots[i].size * 0.5, slots[i].size.x * 0.95, Color(tone, 0.3))
	if i < 3 and held:
		card.draw_line(Vector2(18, 250), Vector2(card.size.x - 18, 250), Color(P.LINE, 0.28), 1.0)
