extends Button
## The ✕ in a header strip: a dark key with an ivory cross, teal when lit.
## The key is as tall as the strip; the area that takes the click is larger.
const P := preload("ui_theme.gd")
const Quiet := preload("quiet_list.gd")

var side := 19.0
var line := P.INK_MUTED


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


## In a menu it stands on dark metal beside the title: larger, with a rim.
func on_metal() -> void:
	side = 32.0
	line = P.STEEL
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size


## What the player sees, for the fit check; the click area can be larger.
func drawn_rect() -> Rect2:
	return Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))


func _draw() -> void:
	var lit := is_hovered() or has_focus()
	draw_style_box(Quiet.chip_box(P.TEAL if lit else P.INK, P.TEAL_LIGHT if lit else line), drawn_rect())
	var c := size * 0.5
	var r := side * 0.21
	for way: float in [1.0, -1.0]:
		draw_line(c + Vector2(-r, -r * way), c + Vector2(r, r * way), P.IVORY, 2.0, true)
