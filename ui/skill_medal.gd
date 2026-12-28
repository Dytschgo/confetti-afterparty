extends Button
## One medallion of the ring. The page tells it what it is; it only draws.
const P = preload("res://ui/ui_theme.gd")
const Glow = preload("res://ui/afterglow.gd")

var id := ""
var level := 0
var top := 6
var chosen := false:
	set(value):
		if chosen != value:
			chosen = value
			queue_redraw()
## "owned", "maxed", "ready" (can be learned now), "open" (needs points) or "locked".
var state := "locked"
var phase := 0
var points_word := ""
## Held by the pointer: the medallion stays behind, dimmed.
var lifted := false:
	set(value):
		lifted = value
		modulate.a = 0.45 if value else 1.0
var _spark := 0.0
var _tween: Tween


func _init(skill := "") -> void:
	id = skill
	name = "Node_" + id
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for style in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	for change: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited, button_down, button_up]:
		change.connect(queue_redraw)


func _has_point(point: Vector2) -> bool:
	return point.distance_to(size * 0.5) <= size.x * 0.5


func show_state(now: Dictionary) -> void:
	for key: String in now:
		set(key, now[key])
	queue_redraw()


func tone() -> Color:
	if chosen or state == "ready" or (id in Glow.Ring.PASSIVES and level > 0):
		return P.AMBER
	return P.TEAL_LIGHT if level > 0 else Glow.DIM


## A short ring of light when a level is gained.
func spark(reduced: bool) -> void:
	if _tween:
		_tween.kill()
	_spark = 0.0
	if reduced:
		return
	_tween = create_tween()
	_tween.tween_method(func(k: float) -> void:
		_spark = k
		queue_redraw(), 1.0, 0.0, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _draw() -> void:
	var c := size * 0.5
	var r := size.x * 0.5
	var lit := is_hovered()
	if button_pressed or (is_pressed() and lit):
		r *= 0.97
	if id == "find":
		Glow.find(self, c, r, level > 0 or state == "ready", phase)
		if chosen:
			draw_arc(c, r * 1.07, 0, TAU, 80, P.GOLD, 1.6, true)
		_lens_words(c, r)
	else:
		var color := tone()
		var alive := level > 0 or state == "ready" or chosen
		if chosen:
			Glow.ticks(self, c, r, P.AMBER)
		Glow.medal(self, c, r, id, color, P.GOLD if color == P.AMBER else (Color("baf5ea") if level > 0 else Glow.DIM_LIT), alive,
				1.5 if lit or chosen else (1.0 if level > 0 else 0.25))
		var small := r * (0.4 if id in Glow.Ring.PASSIVES else 0.33)
		var at := c + Vector2(r * 0.72, r * 0.7)
		if level > 0:
			Glow.token(self, at, small, str(level), color, Color("eafffa") if color != P.AMBER else P.GOLD)
		else:
			Glow.token(self, at, small, "", color, P.GOLD if color == P.AMBER else Glow.DIM_LIT, "plus" if state == "ready" else "lock")
	if has_focus(true):
		draw_arc(c, r * (1.13 if id == "find" else 1.33 if chosen else 1.12), 0, TAU, 80, Color(P.TEAL_LIGHT, 0.95), 1.8, true)
	if _spark > 0.0:
		draw_arc(c, r * (1.7 - _spark * 0.6), 0, TAU, 80, Color(P.GOLD, _spark), 1.0 + 5.0 * _spark, true)
		Glow.glow(self, c, r * 1.9, Color(P.GOLD, 0.5 * _spark))


func _lens_words(c: Vector2, r: float) -> void:
	var gold := phase >= 3
	var light := P.GOLD if gold else P.TEAL_LIGHT
	Glow.diamond(self, c + Vector2(0, -r * 0.37), r * 0.16, light, level > 0)
	var big := P.font(650)
	var px := int(r * 0.4)
	_middle(big, "Find", c + Vector2(0, r * 0.12), px, P.IVORY)
	_middle(P.font(600), points_word, c + Vector2(0, r * 0.44), int(r * 0.2), P.AMBER if level == 0 else light)


func _middle(font: Font, words: String, base: Vector2, px: int, ink: Color) -> void:
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, (base - Vector2(wide * 0.5, 0)).round(), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
