extends Control
## One gesture for mouse, pen and touch: press a skill, move it over a slot and
## let go. A short press stays a click. Only a skill that was picked up from a
## slot can be cleared, by letting go away from every slot. Escape, a lost
## window and a changed layout put it back.
signal dropped(slot: int, id: String)
signal cleared(slot: int, id: String)
signal lifted

const P = preload("res://ui/ui_theme.gd")
const Glow = preload("res://ui/afterglow.gd")
const START := 6.0

## Five ids, "" for a free place, and what each place is called now.
var loadout: Array = ["", "", "", "", ""]
var keys: Array = ["Q", "C", "X", "I", "II"]
## Where letting go neither clears nor equips: the belt around the slots.
var neutral: Array[Control] = []
var _slots: Array[Button] = []
var _from: Control
var _id := ""
var _slot := -1
var _start := Vector2.ZERO
var _at := Vector2.ZERO
var _held := false
var _over := -1
var _clearing := false
var _hint := ""
var _swallow := false


func _init() -> void:
	name = "Drag"
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 20
	visibility_changed.connect(cancel)


## A place that takes a skill. Its own content can be picked up as well.
func add_slot(button: Button) -> void:
	_slots.append(button)
	watch(button, func() -> String: return loadout[button.index], button.index)


## Something that can be picked up. `held` answers its id, or "" if it stays.
func watch(button: Control, held: Callable, slot := -1) -> void:
	button.gui_input.connect(func(event: InputEvent) -> void:
		var press := event as InputEventMouseButton
		if press and press.button_index == MOUSE_BUTTON_LEFT and press.pressed and _from == null:
			_swallow = false
			var id: String = held.call()
			if id.is_empty() or id == "find":
				return
			_from = button
			_id = id
			_slot = slot
			_start = get_global_transform().affine_inverse() * (button.get_global_transform() * press.position))


func holding() -> bool:
	return _held


## True once after a drag: the release that ended it is not a click.
func swallowed() -> bool:
	var was := _swallow
	_swallow = false
	return was


func _input(event: InputEvent) -> void:
	if _from == null:
		return
	var key := event as InputEventKey
	if key and key.pressed and _held:
		if KEY_ESCAPE in [key.keycode, key.physical_keycode]:
			cancel()
		# No other key may change the page under a held skill.
		get_viewport().set_input_as_handled()
		return
	var motion := event as InputEventMouseMotion
	if motion:
		_move(get_global_transform_with_canvas().affine_inverse() * motion.position)
		return
	var press := event as InputEventMouseButton
	if press and press.button_index == MOUSE_BUTTON_LEFT and not press.pressed:
		_move(get_global_transform_with_canvas().affine_inverse() * press.position)
		_finish()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_RESIZED, NOTIFICATION_EXIT_TREE]:
		cancel()


func _active() -> bool:
	return _id in Glow.Ring.ACTIVES


func fits(slot: int) -> bool:
	return _active() == (slot < 3)


func _move(to: Vector2) -> void:
	if not is_instance_valid(_from) or not _from.is_visible_in_tree():
		cancel()
		return
	_at = to
	if not _held:
		if _start.distance_to(to) < START:
			return
		_held = true
		_swallow = true
		_from.set("lifted", true)
		lifted.emit()
	var point := get_global_transform() * to
	var under := -1
	for slot in _slots:
		if slot.is_visible_in_tree() and slot.get_global_rect().grow(4.0).has_point(point):
			under = slot.index
	var home: int = loadout.find(_id)
	_over = under if under >= 0 and under != home and fits(under) else -1
	var near := under >= 0 or neutral.any(func(c: Control) -> bool: return c.is_visible_in_tree() and c.get_global_rect().has_point(point))
	_clearing = _slot >= 0 and not near and get_rect().has_point(to)
	for slot in _slots:
		slot.drop = "" if slot.index == home or not fits(slot.index) else ("over" if slot.index == _over else "can")
	_hint = _words(under, home)
	queue_redraw()


func _words(under: int, home: int) -> String:
	if _over >= 0:
		if loadout[_over] == "":
			return "Equip on " + keys[_over]
		return "Swap %s ↔ %s" % [keys[home], keys[_over]] if home >= 0 else "Replace " + Glow.skill_name(loadout[_over])
	if under >= 0:
		if under == home:
			return "Release to keep" if _slot >= 0 else "Already equipped"
		return "Active slots only" if _active() else "Boss slots only"
	if _clearing:
		return "Release to unequip"
	if _slot >= 0:
		return "Drag out to unequip"
	return "Drop on %s, %s or %s" % [keys[0], keys[1], keys[2]] if _active() else "Drop on boss %s or %s" % [keys[3], keys[4]]


func _finish() -> void:
	var id := _id
	var over := _over
	var slot := _slot
	var clearing := _held and _clearing
	var was_held := _held
	_let_go()
	if not was_held:
		return
	if over >= 0:
		dropped.emit(over, id)
	elif clearing:
		cleared.emit(slot, id)


func cancel() -> void:
	if _from:
		_let_go()


func _let_go() -> void:
	if is_instance_valid(_from):
		_from.set("lifted", false)
	for slot in _slots:
		slot.drop = ""
	_from = null
	_id = ""
	_slot = -1
	_over = -1
	_held = false
	_clearing = false
	queue_redraw()


func _draw() -> void:
	if not _held:
		return
	var font := P.font(600)
	var px := 17
	var wide := font.get_string_size(_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 78.0
	var plate := Rect2(clampf(_at.x - 26.0, 4.0, maxf(4.0, size.x - wide - 4.0)), _at.y - 72.0 if _at.y > 84.0 else _at.y + 26.0, wide, 52.0)
	var box := P.A.glass("alert_plate")
	box.radius = 26.0
	box.spark = Color.TRANSPARENT
	box.shadow = 16.0
	var tone := P.CORAL if _clearing else (P.AMBER if not _active() else P.TEAL_LIGHT)
	box.line_top = tone
	box.line_bottom = Color(tone, 0.55)
	if _over >= 0:
		box.glow = Color(tone, 0.4)
	draw_style_box(box, plate)
	var c := Vector2(plate.position.x + 27.0, plate.get_center().y)
	Glow.face(self, c, 21.0, _id)
	draw_arc(c, 21.5, 0, TAU, 48, tone, 1.6, true)
	draw_string(font, Vector2(plate.position.x + 58.0, c.y + (font.get_ascent(px) - font.get_descent(px)) * 0.5).round(), _hint, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tone if _clearing or _over >= 0 else P.IVORY)
