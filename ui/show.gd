extends Control
## One small moving picture that shows how something is done, on a loop. `paint`
## gets this control and the time in the loop from 0 to 1; the helpers below draw
## the actors every tutorial shares: a pointer, a mouse, key caps and rings.
const P := preload("res://ui/ui_theme.gd")
const Glow := preload("res://ui/afterglow.gd")
const Glyph := preload("res://ui/glyph.gd")
const Controls := preload("res://game/controls.gd")

var paint := Callable()
var seconds := 3.2
## The moment that explains the most, for players who asked for less motion.
var best := 0.75
var still := false:
	set(value):
		still = value
		set_process(not value)
		queue_redraw()
var _clock := 0.0


func _init(how := Callable(), box := Vector2(240, 170), length := 3.2, moment := 0.75) -> void:
	paint = how
	seconds = length
	best = moment
	custom_minimum_size = box
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_clock = fmod(_clock + minf(delta, 0.1), seconds)
		queue_redraw()


## Holds the loop at one moment, for captures.
func hold(moment: float) -> void:
	best = moment
	still = true


func _draw() -> void:
	if paint.is_valid():
		paint.call(self, best if still else _clock / seconds)


# --- Time ---------------------------------------------------------------------

## 0 before `from`, 1 after `to`, soft in between.
static func ease_in(t: float, from: float, to: float) -> float:
	return smoothstep(from, to, t)


## 1 while t is between the two moments.
static func during(t: float, from: float, to: float) -> bool:
	return t >= from and t < to


## Rises and falls once between the two moments.
static func pulse(t: float, from: float, to: float) -> float:
	return sin(PI * clampf((t - from) / (to - from), 0.0, 1.0))


# --- Actors -------------------------------------------------------------------

static func pointer(on: CanvasItem, tip: Vector2, down := false) -> void:
	var s := 1.0 if not down else 0.88
	var shape := PackedVector2Array()
	for p: Vector2 in [Vector2(0, 0), Vector2(0, 19), Vector2(4.6, 15), Vector2(8, 22), Vector2(11.4, 20.4), Vector2(8.2, 13.6), Vector2(14.4, 13.2)]:
		shape.append(tip + p * s)
	on.draw_colored_polygon(shape, Color.WHITE)
	shape.append(shape[0])
	on.draw_polyline(shape, P.SHADE, 1.6, true)


static func ripple(on: CanvasItem, at: Vector2, k: float, tint := P.IVORY) -> void:
	if k > 0.0 and k < 1.0:
		on.draw_arc(at, 6.0 + 20.0 * k, 0, TAU, 40, Color(tint, 1.0 - k), 2.0, true)


## A mouse with one button lit: 1 left, 2 right, 3 wheel, 0 none.
static func mouse(on: CanvasItem, middle: Vector2, side := 0, high := 34.0) -> Rect2:
	var box := Rect2(middle - Vector2(high * 0.34, high * 0.5), Vector2(high * 0.68, high))
	var r := int(high * 0.32)
	var body := StyleBoxFlat.new()
	body.bg_color = Color(P.GRAPHITE_DEEP, 0.95)
	body.set_corner_radius_all(r)
	body.anti_aliasing_size = 0.6
	on.draw_style_box(body, box)
	var split := box.position.y + high * 0.44
	if side == 1 or side == 2:
		var lit := StyleBoxFlat.new()
		lit.bg_color = P.TEAL_LIGHT
		lit.anti_aliasing_size = 0.6
		if side == 1:
			lit.corner_radius_top_left = r
		else:
			lit.corner_radius_top_right = r
		on.draw_style_box(lit, Rect2(box.position + Vector2(0 if side == 1 else box.size.x * 0.5, 0), Vector2(box.size.x * 0.5, high * 0.44)))
	body = StyleBoxFlat.new()
	body.draw_center = false
	body.border_color = P.STEEL_LIGHT
	body.set_border_width_all(2)
	body.set_corner_radius_all(r)
	body.anti_aliasing_size = 0.6
	on.draw_style_box(body, box)
	on.draw_line(Vector2(box.position.x + 1, split), Vector2(box.end.x - 1, split), P.STEEL_LIGHT, 1.4, true)
	on.draw_line(Vector2(middle.x, box.position.y + 1), Vector2(middle.x, split), P.STEEL_LIGHT, 1.4, true)
	if side == 3:
		on.draw_line(middle - Vector2(0, high * 0.36), middle - Vector2(0, high * 0.16), P.TEAL_LIGHT, 4.0, true)
	return box


## A key cap that goes down when pressed. Returns its box.
static func cap(on: CanvasItem, middle: Vector2, words: String, down := false, px := 18, padding := -1) -> Rect2:
	var font := P.font(700)
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var side := px * 1.75
	var extent := Vector2(maxf(side, wide + (px if padding < 0 else padding)), side)
	var box := Rect2(middle - extent * 0.5, extent)
	var foot := StyleBoxFlat.new()
	foot.bg_color = Color("0d5660") if down else Color("06262d")
	foot.set_corner_radius_all(6)
	on.draw_style_box(foot, Rect2(box.position + Vector2(0, 3), box.size))
	if down:
		box.position.y += 2.5
		Glow.glow(on, box.get_center(), box.size.x * 0.95, Color(P.TEAL_LIGHT, 0.4))
	var top := StyleBoxFlat.new()
	top.bg_color = P.TEAL if down else Color("12424b")
	top.border_color = P.TEAL_LIGHT if down else P.STEEL
	top.set_border_width_all(1)
	top.set_corner_radius_all(6)
	top.anti_aliasing_size = 0.6
	on.draw_style_box(top, box)
	on.draw_string(font, (box.get_center() + Vector2(-wide * 0.5, (font.get_ascent(px) - font.get_descent(px)) * 0.5)).round(), words,
			HORIZONTAL_ALIGNMENT_LEFT, -1, px, P.IVORY)
	return box


## Any control by its name: "mouse1", "mouse2", or the word on a key.
static func press(on: CanvasItem, middle: Vector2, what: String, down := false) -> Rect2:
	match what:
		"mouse1":
			return mouse(on, middle, 1 if down else 0)
		"mouse2":
			return mouse(on, middle, 2 if down else 0)
	return cap(on, middle, what, down)


static func words(on: CanvasItem, middle: Vector2, text: String, px: int, ink: Color, weight := 650) -> void:
	var font := P.font(weight)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	on.draw_string(font, (middle + Vector2(-wide * 0.5, (font.get_ascent(px) - font.get_descent(px)) * 0.5)).round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)


static func disc(on: CanvasItem, at: Vector2, r: float, tint: Color) -> void:
	on.draw_circle(at, r, tint, true, -1.0, true)


static func ring(on: CanvasItem, at: Vector2, r: float, tint: Color, wide := 2.0, share := 1.0) -> void:
	if share > 0.0:
		on.draw_arc(at, r, -PI * 0.5, -PI * 0.5 + TAU * minf(share, 1.0), maxi(8, int(56 * share)), tint, wide, true)


static func dashes(on: CanvasItem, from: Vector2, to: Vector2, tint: Color, wide := 1.6, shift := 0.0) -> void:
	var way := (to - from).normalized()
	var far := from.distance_to(to)
	var at := fmod(shift, 12.0) - 12.0
	while at < far:
		if at + 6.0 > 0.0:
			on.draw_line(from + way * maxf(0.0, at), from + way * minf(far, at + 6.0), tint, wide, true)
		at += 12.0


static func arrow(on: CanvasItem, from: Vector2, to: Vector2, tint: Color, wide := 2.0) -> void:
	var way := (to - from).normalized()
	on.draw_line(from, to, tint, wide, true)
	on.draw_polyline(PackedVector2Array([to - way.rotated(0.6) * wide * 4.0, to, to - way.rotated(-0.6) * wide * 4.0]), tint, wide, true)


## A burst of paper squares, k from 0 to 1.
static func burst(on: CanvasItem, at: Vector2, k: float, r := 34.0) -> void:
	if k <= 0.0 or k >= 1.0:
		return
	const PAPER := [Color("ffd27c"), Color("37e8d2"), Color("ff7a8a"), Color("f7f3e4"), Color("7fb7ff")]
	for i in 12:
		var way := Vector2.from_angle(i * TAU / 12.0 + 0.3 * (i % 3))
		var spot := at + way * r * (0.35 + 0.65 * k) * (0.7 + 0.3 * (i % 2)) + Vector2(0, 14.0 * k * k)
		on.draw_set_transform(spot, i + k * 5.0, Vector2.ONE)
		on.draw_rect(Rect2(-2.6, -1.8, 5.2, 3.6), Color(PAPER[i % 5], 1.0 - k * k))
	on.draw_set_transform(Vector2.ZERO)


# --- Shapes for the scenes in ui/shows ----------------------------------------

## The control strip names the whole stick. A picture needs the direction
## of each tilt, distinct from pressing L3 to see the guide again.
const STICK := {"A": "L←", "D": "L→", "W": "L↑", "S": "L↓"}


static func cue_key(canonical: String) -> String:
	if Controls.pad_active and STICK.has(canonical):
		return STICK[canonical]
	return Controls.token(canonical)


## A key by the name the game's code gives it, shown as the player's own.
static func key(on: CanvasItem, middle: Vector2, canonical: String, down := false, px := 15) -> Rect2:
	var compact := Controls.pad_active and STICK.has(canonical)
	return cap(on, middle, cue_key(canonical), down, px, 8 if compact else px)


## A row of keys centred on `middle`; `down` holds the pressed ones.
static func keys(on: CanvasItem, middle: Vector2, names: Array, down: Array, apart := 34.0) -> void:
	for i in names.size():
		key(on, middle + Vector2((i - (names.size() - 1) * 0.5) * apart, 0), names[i], names[i] in down)


## An action can move between mouse and keyboard. Keep the original spacing
## unless a longer binding would touch its neighbour or leave the picture.
func action(middle: Vector2, canonical: String, down: bool, alternative := "") -> void:
	var first := cue_key(canonical)
	var second := cue_key(alternative)
	var left := _button_width(first) * 0.5
	var right := left
	var apart := 58.0
	if not second.is_empty():
		var half := _button_width(second) * 0.5
		apart = maxf(apart, left + half + 5.0)
		right = apart + half
	middle.x = clampf(middle.x, left + 5.0, size.x - right - 5.0)
	_draw_button(middle, first, down)
	if not second.is_empty():
		_draw_button(middle + Vector2(apart, 0), second, down)


const MOUSE_SIDES := {"LMB": 1, "RMB": 2, "MMB": 3}


func _button_width(button: String) -> float:
	if button in MOUSE_SIDES:
		return 32.0 * 0.68
	return maxf(15.0 * 1.75, P.font(700).get_string_size(button, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 15.0)


func _draw_button(middle: Vector2, button: String, down: bool) -> Rect2:
	if button in MOUSE_SIDES:
		return mouse(self, middle, MOUSE_SIDES[button] if down else 0, 32.0)
	return cap(self, middle, button, down, 15)


static func box(on: CanvasItem, rect: Rect2, tint: Color, r := 5, line := Color.TRANSPARENT, wide := 2) -> void:
	var look := StyleBoxFlat.new()
	look.bg_color = tint
	look.draw_center = tint.a > 0.0
	look.set_corner_radius_all(r)
	look.anti_aliasing_size = 0.6
	if line.a > 0.0:
		look.border_color = line
		look.set_border_width_all(wide)
	on.draw_style_box(look, rect)


static func block(on: CanvasItem, middle: Vector2, extent: Vector2, tint: Color, r := 5, line := Color.TRANSPARENT, wide := 2) -> void:
	box(on, Rect2(middle - extent * 0.5, extent), tint, r, line, wide)


static func shape(on: CanvasItem, at: Vector2, points: Array, tint: Color, size := 1.0, turn := 0.0, line := Color.TRANSPARENT) -> void:
	var path := PackedVector2Array()
	for p: Vector2 in points:
		path.append(at + (p * size).rotated(turn))
	on.draw_colored_polygon(path, tint)
	path.append(path[0])
	on.draw_polyline(path, line if line.a > 0.0 else tint, 1.6 if line.a > 0.0 else 0.8, true)


static func icon(on: CanvasItem, middle: Vector2, side: float, what: String, tint: Color) -> void:
	Glyph.paint(on, what, Rect2(middle - Vector2(side, side) * 0.5, Vector2(side, side)), tint)


## Right or wrong, popping up at one spot. `k` goes from 0 to 1.
static func verdict(on: CanvasItem, at: Vector2, k: float, right := true, r := 14.0) -> void:
	if k <= 0.0:
		return
	var grown := r * (1.0 + 0.35 * sin(PI * minf(k * 2.0, 1.0)))
	var tint := Color("37e8a2") if right else P.CORAL
	disc(on, at, grown, P.SHADE)
	disc(on, at, grown - 2.0, tint)
	icon(on, at, grown * 1.05, "check" if right else "cross", P.SHADE)


static func bar(on: CanvasItem, rect: Rect2, share: float, tint: Color) -> void:
	box(on, rect, Color(P.SHADE, 0.85), int(rect.size.y * 0.5))
	if share > 0.02:
		box(on, Rect2(rect.position, Vector2(maxf(rect.size.y, rect.size.x * minf(share, 1.0)), rect.size.y)), tint, int(rect.size.y * 0.5))


## A swing that dies down, for hanging loads.
static func sway(t: float, from: float, to: float, wide: float) -> float:
	if t < from:
		return 0.0
	var k := clampf((t - from) / (to - from), 0.0, 1.0)
	return wide * pow(1.0 - k, 1.6) * sin(k * TAU * 2.5)
