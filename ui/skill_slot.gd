extends Button
## One of the five places a skill can stand: Q, C and X, or boss I and II.
const P = preload("res://ui/ui_theme.gd")
const Glow = preload("res://ui/afterglow.gd")

var index := 0
var id := ""
var key := "Q"
## While a skill is held: "", "can" (it may be dropped here) or "over".
var drop := "":
	set(value):
		if drop != value:
			drop = value
			queue_redraw()
var lifted := false:
	set(value):
		lifted = value
		queue_redraw()
var _pop := 0.0
var _tween: Tween


func _init(slot := 0, side := 54.0) -> void:
	index = slot
	name = "Slot%d" % (slot + 1)
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for style in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	for change: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		change.connect(queue_redraw)


func hold(skill: String, words: String) -> void:
	id = skill
	key = words
	var what := "Boss passive" if index >= 3 else "Active skill"
	accessibility_name = "%s, slot %s, %s" % [what, key, Glow.skill_name(id) if id else "empty"]
	tooltip_text = "" if id.is_empty() else Glow.skill_name(id)
	queue_redraw()


func pop(reduced: bool) -> void:
	if _tween:
		_tween.kill()
	_pop = 0.0
	if reduced:
		return
	_tween = create_tween()
	_tween.tween_method(func(k: float) -> void:
		_pop = k
		queue_redraw(), 1.0, 0.0, 0.45)


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 3.0
	var tone := P.BRASS if index >= 3 else P.A.AQUA
	var bright := P.AMBER if index >= 3 else P.TEAL_LIGHT
	if drop:
		Glow.glow(self, c, r * (2.0 if drop == "over" else 1.6), Color(bright, 0.75 if drop == "over" else 0.35))
	elif id or is_hovered():
		Glow.glow(self, c, r * 1.45, Color(tone, 0.28))
	if id.is_empty():
		draw_circle(c, r, Color(P.GRAPHITE_DEEP, 0.8), true, -1.0, true)
		for i in 20:
			draw_arc(c, r, TAU * i / 20.0, TAU * (i + 0.56) / 20.0, 5, bright if drop or is_hovered() else P.HINT, 1.4, true)
		Glow.plus(self, c, r * 0.24, bright if drop or is_hovered() else P.HINT, 1.6)
	else:
		Glow.face(self, c, r - 1.5, id, not lifted)
		if lifted:
			draw_circle(c, r - 1.5, Color(P.SHADE, 0.55), true, -1.0, true)
		draw_arc(c, r, 0, TAU, 56, bright if drop or is_hovered() else tone, 1.8, true)
	if drop == "over":
		draw_arc(c, r + 3.0, 0, TAU, 56, Color.WHITE, 2.0, true)
	if has_focus(true):
		draw_arc(c, r + 4.0, 0, TAU, 56, P.TEAL_LIGHT, 2.0, true)
	if _pop > 0.0:
		draw_arc(c, r + (1.0 - _pop) * 16.0, 0, TAU, 56, Color(bright, _pop), 3.0, true)
	Glow.key(self, c + Vector2(r * 0.78, r * 0.72), key, 13 if key.length() < 4 else 10, bright if id else P.HINT)


## The key sign may hang over the edge; the fit check should see it.
func drawn_rect() -> Rect2:
	return Rect2(Vector2.ZERO, size)
