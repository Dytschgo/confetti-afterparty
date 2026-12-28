extends Control
## The name of the game on the title screen. Its letters drop in like a banner,
## then sway; paper sits on them.
const P := preload("ui_theme.gd")
const Bar := preload("confetti_bar.gd")
const LINES := ["Confetti", "Afterparty"]
const SIZES := [104, 86]
const BASE := [96.0, 182.0]
const INKS := [Color("ff6f7c"), Color("ffc146"), Color("4cf2cb"), Color("ff83d5"), Color("ffe373"), Color("79adff"), Color("ff984b"), Color("98eb76")]

var still := false:
	set(value):
		still = value
		set_process(not value)
		queue_redraw()
var _time := 0.0
var _letters: Array[Dictionary] = []
var _font: Font


func _init() -> void:
	name = "GameTitle"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(520, 214)
	accessibility_name = "Confetti Afterparty"
	_font = P.party()
	for row in LINES.size():
		var word: String = LINES[row]
		for i in word.length():
			_letters.append({"text": word[i], "row": row, "x": _font.get_string_size(word.left(i), HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[row]).x,
				"wide": _font.get_string_size(word[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[row]).x,
				"ink": INKS[i % INKS.size()] if row == 0 else P.IVORY, "wait": 0.05 * i + 0.28 * row})


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_time += delta
		queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(0, 14), -0.045)
	for pass_index in 2:
		for i in _letters.size():
			var one := _letters[i]
			var age: float = 9.0 if still else _time - one.wait
			if age <= 0.0:
				continue
			var drop := 1.0 - clampf(age / 0.5, 0.0, 1.0)
			var lift := -70.0 * drop * drop + sin(minf(age / 0.5, 1.0) * PI) * 9.0
			var sway := 0.0 if still else sin(_time * 1.5 + i * 0.55) * 1.6 * clampf(age - 0.5, 0.0, 1.0)
			var at := Vector2(4.0 + one.x, BASE[one.row] + lift + sway)
			var ink: Color = one.ink
			var show := clampf(age / 0.22, 0.0, 1.0)
			if pass_index == 0:
				draw_string_outline(_font, at + Vector2(3, 6), one.text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[one.row], 10, Color(P.SHADE, 0.75 * show))
				draw_string(_font, at + Vector2(3, 5), one.text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[one.row], Color(ink.darkened(0.6), show))
			else:
				draw_string(_font, at, one.text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[one.row], Color(ink, show))
	draw_set_transform(Vector2.ZERO)
