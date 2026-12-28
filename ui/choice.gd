extends Button
## One of a few named values: ‹ Borderless ›. Left and Right step through them,
## as does a click on either arrow; Enter takes the next one.
signal chosen(value: Variant)

const P := preload("ui_theme.gd")
const Quiet := preload("quiet_list.gd")
const ARROW := 30.0

var options: Array = [] # [value, words]
var index := 0
var _way := 1


func _init(list: Array) -> void:
	options = list
	custom_minimum_size = Vector2(165, 34)
	size_flags_horizontal = SIZE_EXPAND_FILL
	theme_type_variation = "QuietRow"
	add_theme_font_size_override("font_size", 18)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		add_theme_stylebox_override(state, Quiet.chip_box(Color(1, 1, 1, 0.12 if state == "hover" else 0.05), Color(P.STEEL, 0.45)))
	add_theme_stylebox_override("focus", P.focus_box(P.TEAL_LIGHT, 5))
	for state in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, P.IVORY)
	pressed.connect(_clicked)
	_write()


func select(value: Variant) -> void:
	for i in options.size():
		# A saved number can come back a hair off its own limit.
		if is_equal_approx(options[i][0], value) if value is float else options[i][0] == value:
			index = i
	_write()


func value() -> Variant:
	return options[index][0]


func _write() -> void:
	text = str(options[index][1])
	queue_redraw()


func step(by: int) -> void:
	index = posmod(index + by, options.size())
	_write()
	chosen.emit(value())


func _clicked() -> void:
	step(_way)
	_way = 1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_way = -1 if event.position.x < size.x * 0.3 else 1
	elif event is InputEventKey and event.pressed:
		_way = 1
		for way: Array in [["ui_left", -1], ["ui_right", 1]]:
			if event.is_action_pressed(way[0], true):
				step(way[1])
				accept_event()


func _draw() -> void:
	var tint := P.TEAL_LIGHT if has_focus(true) or is_hovered() else P.STEEL
	for side: float in [-1.0, 1.0]:
		var at := Vector2(size.x * 0.5 + side * (size.x * 0.5 - ARROW * 0.5), size.y * 0.5)
		draw_polyline(PackedVector2Array([at + Vector2(-side * 3, -6), at + Vector2(side * 3, 0), at + Vector2(-side * 3, 6)]), tint, 2.0, true)
