extends Button
## The ✕ of every page: a thin ring with an ivory cross, lit in ice.
const P := preload("ui_theme.gd")

var side := 30.0


func _init() -> void:
	custom_minimum_size = Vector2(42, 34)
	size = custom_minimum_size
	accessibility_name = "Close"
	tooltip_text = "Close (Esc)"
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for style in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	for change: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited, button_down, button_up]:
		change.connect(queue_redraw)


## In a menu it stands beside the title and takes no more room than its ring.
func on_metal() -> void:
	side = 32.0
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size


## What the player sees, for the fit check; the click area can be larger.
func drawn_rect() -> Rect2:
	return Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))


func _draw() -> void:
	var lit := is_hovered() or has_focus(true)
	var c := size * 0.5
	var r := side * 0.5 - 1.0
	draw_circle(c, r, Color(P.TEAL, 0.55) if lit else Color(P.GRAPHITE, 0.6), true, -1.0, true)
	draw_arc(c, r, 0, TAU, 48, P.TEAL_LIGHT if lit else Color(P.STEEL, 0.8), 2.0 if has_focus(true) else 1.2, true)
	var arm := side * 0.17
	for way: float in [1.0, -1.0]:
		draw_line(c + Vector2(-arm, -arm * way), c + Vector2(arm, arm * way), P.IVORY, 1.8, true)
