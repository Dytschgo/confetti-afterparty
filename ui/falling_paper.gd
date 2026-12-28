extends Control
## Slow paper over a picture: a few pieces that turn as they fall.
const Bar := preload("confetti_bar.gd")

var still := false:
	set(value):
		still = value
		set_process(not value)
		queue_redraw()
var amount := 46
var _time := 0.0
var _bits: Array[Dictionary] = []


func _init(pieces := 46) -> void:
	amount = pieces
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	for i in amount:
		var near := rng.randf()
		_bits.append({"x": rng.randf(), "y": rng.randf(), "size": lerpf(4.0, 13.0, near * near), "fall": lerpf(0.02, 0.055, near),
			"spin": rng.randf_range(0.6, 2.2) * (1.0 if i % 2 else -1.0), "sway": rng.randf_range(0.01, 0.03), "phase": rng.randf() * TAU,
			"color": Bar.PAPER[i % Bar.PAPER.size()], "ink": lerpf(0.4, 0.9, near)})


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_time += delta
		queue_redraw()


func _draw() -> void:
	for bit in _bits:
		var fall := fposmod(bit.y + _time * bit.fall, 1.12) - 0.06
		var at := Vector2(bit.x + sin(_time * 0.7 + bit.phase) * bit.sway, fall) * size
		var turn: float = bit.phase + _time * bit.spin * 0.6
		# Seen from the side a piece is nearly a line.
		var flat := absf(cos(_time * bit.spin + bit.phase)) * 0.85 + 0.15
		var half: float = bit.size
		var a := Vector2(half, 0).rotated(turn)
		var b := Vector2(0, half * 0.7 * flat).rotated(turn)
		var shade: Color = (bit.color as Color).lerp(Color.BLACK, 0.35 * (1.0 - flat))
		draw_colored_polygon(PackedVector2Array([at - a - b, at + a - b, at + a + b, at - a + b]), Color(shade, bit.ink))
