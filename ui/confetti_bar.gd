extends Control
## How clean a place is: a dark channel that fills with the game's own paper.
const P := preload("ui_theme.gd")
const PAPER := [Color("ff526a"), Color("ffe373"), Color("4cf2cb"), Color("ff83d5"), Color("98eb76"), Color("79adff"), Color("ff984b")]

var value := 0.0:
	set(v):
		value = clampf(v, 0.0, 1.0)
		queue_redraw()
## Pieces a square of the bar's own height holds.
var dense := 3.2


func _init(height := 14.0, share := 0.0) -> void:
	custom_minimum_size.y = height
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	value = share


func _draw() -> void:
	paint(self, Rect2(Vector2.ZERO, size), value, dense)


static func paint(on: CanvasItem, box: Rect2, share: float, dense := 3.2) -> void:
	var r := minf(box.size.y * 0.5, 7.0)
	var bed := StyleBoxFlat.new()
	bed.bg_color = Color("01080cE0")
	bed.set_corner_radius_all(int(r))
	bed.border_color = Color(P.LINE, 0.4)
	bed.set_border_width_all(1)
	bed.anti_aliasing = true
	on.draw_style_box(bed, box)
	var wide := (box.size.x - 2.0) * share
	if wide < 1.0:
		return
	var h := box.size.y - 2.0
	var from := box.position + Vector2.ONE
	var base := StyleBoxFlat.new()
	base.bg_color = Color("ff6f7c")
	base.set_corner_radius_all(int(minf(r - 1.0, wide * 0.5)))
	base.anti_aliasing = true
	on.draw_style_box(base, Rect2(from, Vector2(wide, h)))
	# The same pieces every time: the bar uncovers them from the left.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var count := int(box.size.x / h * dense)
	for i in count:
		var x := (i + rng.randf()) / count * (box.size.x - 2.0)
		var y := rng.randf_range(0.12, 0.88) * h
		var half := h * rng.randf_range(0.24, 0.42)
		var turn := rng.randf() * PI
		var color: Color = PAPER[rng.randi() % PAPER.size()]
		var flat := rng.randf_range(0.5, 0.95)
		if x + half > wide:
			continue
		var quad := PackedVector2Array()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var p := Vector2(x, y) + Vector2(corner.x * half, corner.y * half * flat).rotated(turn)
			quad.append(from + Vector2(clampf(p.x, 1.0, wide), clampf(p.y, 0.5, h - 0.5)))
		if Geometry2D.triangulate_polygon(quad).size() >= 3:
			on.draw_colored_polygon(quad, color)
	on.draw_rect(Rect2(from + Vector2(r * 0.5, 0.5), Vector2(maxf(0.0, wide - r), h * 0.28)), Color(1, 1, 1, 0.2))
