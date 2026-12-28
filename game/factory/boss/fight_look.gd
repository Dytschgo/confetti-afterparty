extends RefCounted
## How the fight's screen is drawn: thin bars in gold with the points of the
## Proprietor's own rays, letters straight on the picture, and for each Ultra
## its own sign that it is ready. Everything is measured in the caller's units.
const P = preload("res://ui/ui_theme.gd")
const Glow = preload("res://ui/afterglow.gd")

const GOLD := Color("dcb469")
const GOLD_PALE := Color("fcebbd")
const GOLD_DIM := Color("7d6035")
const BLOOD := Color("c22f24")
const BREATH := Color("5fd3b4")
const POISE := Color("ffb23e")
const INK := Color(0.035, 0.022, 0.02, 0.86)
const MASK = preload("res://game/factory/boss/assets/ui_mask.png")
const TONIC = preload("res://game/factory/boss/assets/ui_tonic.png")
const SECOND_TRY = preload("res://game/factory/boss/assets/ui_try.png")

## Light from the top of a letter to its foot, like stamped gold.
const GILD := """
shader_type canvas_item;
uniform float tall = 60.0;
varying float y;
void vertex() { y = VERTEX.y; }
void fragment() {
	float k = clamp(y / tall, 0.0, 1.0);
	COLOR.rgb *= mix(vec3(1.12, 1.1, 1.06), vec3(0.66, 0.5, 0.36), smoothstep(0.28, 0.8, k));
}
"""


## Soft darkness under letters that stand on the bare picture.
static func feather(c: CanvasItem, rect: Rect2, strength := 0.6) -> void:
	c.draw_texture_rect(Glow.soft(), rect, false, Color(0.02, 0.012, 0.012, strength))


## A dark strip that fades out to both sides, solid for `solid` in its middle.
static func strip(c: CanvasItem, rect: Rect2, solid: float) -> void:
	var dark := Color(0.03, 0.015, 0.012, 0.66)
	var clear := Color(dark, 0.0)
	var from := maxf(rect.position.x + 20.0, rect.get_center().x - solid * 0.5)
	var to := minf(rect.end.x - 20.0, rect.get_center().x + solid * 0.5)
	for part: Array in [[rect.position.x, from, clear, dark], [from, to, dark, dark], [to, rect.end.x, dark, clear]]:
		c.draw_polygon(PackedVector2Array([Vector2(part[0], rect.position.y), Vector2(part[1], rect.position.y), Vector2(part[1], rect.end.y), Vector2(part[0], rect.end.y)]),
				PackedColorArray([part[2], part[3], part[3], part[2]]))


## A ray: a long thin point, lit on its upper side.
static func ray(c: CanvasItem, from: Vector2, tip: Vector2, half: float, tone: Color) -> void:
	var side := (tip - from).normalized().orthogonal() * half
	if side.y > 0.0:
		side = -side
	c.draw_colored_polygon(PackedVector2Array([from + side, tip, from]), tone)
	c.draw_colored_polygon(PackedVector2Array([from, tip, from - side]), tone.darkened(0.45))
	# Smooth edges on the slants.
	c.draw_line(from + side, tip, tone, 0.8, true)
	c.draw_line(from - side, tip, tone.darkened(0.45), 0.8, true)


static func _shaded(c: CanvasItem, rect: Rect2, top: Color, bottom: Color) -> void:
	if rect.size.x > 0.05:
		c.draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]),
				PackedColorArray([top, top, bottom, bottom]))


## A bar between two gold lines. `reach` is the length of the points at its ends.
static func bar(c: CanvasItem, rect: Rect2, ratio: float, trail: float, fill: Color, reach := 12.0, left := true) -> void:
	c.draw_rect(rect.grow(2.0), INK)
	if trail > ratio:
		_shaded(c, Rect2(rect.position, Vector2(rect.size.x * trail, rect.size.y)), Color("f7dfa6"), Color("b98d4a"))
	if ratio > 0.0:
		var full := Rect2(rect.position, Vector2(maxf(rect.size.x * ratio, 1.5), rect.size.y))
		_shaded(c, full, fill.lightened(0.24), fill.darkened(0.42))
		c.draw_rect(Rect2(full.end.x - 1.5, full.position.y, 1.5, full.size.y), fill.lightened(0.7))
	var high := rect.size.y * 0.5 + 2.5
	for way: float in [-1.0, 1.0]:
		var y := rect.get_center().y + way * high
		c.draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), GOLD if way < 0.0 else GOLD_DIM, 1.0)
	for way: float in ([-1.0, 1.0] if left else [1.0]):
		var foot := Vector2(rect.end.x if way > 0.0 else rect.position.x, rect.get_center().y)
		if reach > 16.0:
			for lean: float in [-0.62, 0.62]:
				ray(c, foot + Vector2(way * 1.0, lean * high), foot + Vector2(way * reach * 0.42, lean * (high + reach * 0.34)), 2.2, GOLD_DIM.lightened(0.15))
		ray(c, foot, foot + Vector2(way * reach, 0), high, GOLD)
	if not left:
		c.draw_line(Vector2(rect.position.x - 0.5, rect.position.y - 2.5), Vector2(rect.position.x - 0.5, rect.end.y + 2.5), GOLD, 1.0)


## His poise: it grows from the middle and breaks at both ends at once.
static func poise(c: CanvasItem, mid: Vector2, wide: float, level: float, light: float) -> void:
	c.draw_rect(Rect2(mid - Vector2(wide * 0.5 + 1.0, 3.0), Vector2(wide + 2.0, 6.0)), INK)
	for way: float in [-1.0, 1.0]:
		var end := mid + Vector2(way * wide * 0.5, 0)
		ray(c, end, end + Vector2(way * 9.0, 0), 3.0, GOLD_DIM)
	var half := wide * 0.5 * level
	if half > 0.5:
		if light > 0.0:
			c.draw_rect(Rect2(mid - Vector2(half, 4.0), Vector2(half * 2.0, 8.0)), Color(POISE, 0.3 * light))
		c.draw_rect(Rect2(mid - Vector2(half, 1.5), Vector2(half * 2.0, 3.0)), POISE.lerp(Color.WHITE, 0.45 * light))


## A dark round well with a thin gold rim.
static func well(c: CanvasItem, at: Vector2, r: float, rim := GOLD) -> void:
	feather(c, Rect2(at - Vector2(r, r) * 1.6, Vector2(r, r) * 3.2), 0.5)
	c.draw_circle(at, r, INK, true, -1.0, true)
	c.draw_arc(at, r, 0.0, TAU, 64, rim, 1.5, true)
	c.draw_arc(at, r - 3.0, 0.0, TAU, 64, Color(rim, rim.a * 0.3), 1.0, true)


## One Ultra. The picture fills from below while it charges.
static func ultra(c: CanvasItem, at: Vector2, r: float, id: String, accent: Color, level: float, lit: bool, giga: bool, light := 1.0) -> void:
	feather(c, Rect2(at - Vector2(r, r) * 1.5, Vector2(r, r) * 3.0), 0.5 * light)
	c.draw_circle(at, r + 2.0, Color(INK, light), true, -1.0, true)
	var picture := Glow.art(id)
	if picture:
		var box := Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0)
		var dim := Color(1, 1, 1, light) if lit else Color(0.34, 0.36, 0.4, light)
		c.draw_texture_rect(picture, box, false, dim)
		if not lit and level > 0.0:
			var px := picture.get_size()
			c.draw_texture_rect_region(picture, Rect2(box.position + Vector2(0, box.size.y * (1.0 - level)), Vector2(box.size.x, box.size.y * level)),
					Rect2(0, px.y * (1.0 - level), px.x, px.y * level), Color(0.82, 0.84, 0.88, light))
	var rim := GOLD_PALE if giga else GOLD
	c.draw_arc(at, r + 1.0, 0.0, TAU, 72, Color(GOLD_DIM, light), 3.0, true)
	if level > 0.0:
		c.draw_arc(at, r + 1.0, -PI * 0.5, -PI * 0.5 + TAU * level, 72, Color(accent.lightened(0.2) if lit else accent, light), 3.0, true)
	c.draw_arc(at, r + 3.4, 0.0, TAU, 72, Color(rim, 0.8 * light), 1.2, true)


## Ready: each Ultra says so in its own way. `t` runs in seconds, `r` is the
## radius of its medallion. Drawn behind it.
static func ready(c: CanvasItem, at: Vector2, r: float, id: String, accent: Color, t: float) -> void:
	Glow.glow(c, at, r * (1.75 + 0.12 * sin(t * 4.0)), Color(accent, 0.55))
	var out := r + 5.0
	match id:
		"annihilator":
			# Seven judgments fall in, one after another.
			for i in 7:
				var way := Vector2.from_angle(TAU * i / 7.0 - PI * 0.5)
				var k := fposmod(t * 0.9 - i / 7.0, 1.0)
				ray(c, at + way * out, at + way * (out + 8.0), 3.0, Color(accent, 0.75))
				ray(c, at + way * (out + 14.0 * (1.0 - k)), at + way * (out + 5.0 + 14.0 * (1.0 - k)), 2.0, Color(GOLD_PALE, sin(k * PI)))
		"solar_guillotine":
			# Twelve suns on the rim of a saw.
			for i in 12:
				var turn := t * 1.7 + TAU * i / 12.0
				var foot := Vector2.from_angle(turn) * (out - 1.0)
				var tip := Vector2.from_angle(turn + 0.24) * (out + 9.0)
				c.draw_colored_polygon(PackedVector2Array([at + foot, at + tip, at + Vector2.from_angle(turn + 0.36) * (out - 1.0)]), accent.lerp(GOLD_PALE, 0.5 + 0.5 * sin(t * 5.0 + i)))
		"chrono_singularity":
			# Two broken rings run against each other, and light falls in.
			for i in 3:
				var a := t * 1.5 + TAU * i / 3.0
				c.draw_arc(at, out + 2.0, a, a + 1.3, 20, accent, 2.0, true)
				var b := -t * 2.3 + TAU * i / 3.0
				c.draw_arc(at, out + 7.0, b, b + 0.8, 16, Color(accent.lightened(0.5), 0.8), 1.5, true)
			for i in 5:
				var k := fposmod(t * 0.6 + i * 0.2, 1.0)
				c.draw_circle(at + Vector2.from_angle(i * 2.4 + k * 3.0) * lerpf(out + 14.0, out, k), 1.6, Color(GOLD_PALE, sin(k * PI)), true, -1.0, true)
		"typhoon_drones":
			# Three arms of a storm, each led by its drone.
			for i in 3:
				var a := t * 2.6 + TAU * i / 3.0
				var arm := PackedVector2Array()
				var tint := PackedColorArray()
				for s in 14:
					arm.append(at + Vector2.from_angle(a - s * 0.13) * (out + 8.0 - s * 0.55))
					tint.append(Color(accent, 1.0 - s / 14.0))
				c.draw_polyline_colors(arm, tint, 3.0, true)
				c.draw_circle(arm[0], 2.8, GOLD_PALE, true, -1.0, true)
		"prism_ricochet":
			# A beam runs round its cage and changes colour at each mirror.
			for i in 6:
				var from := at + Vector2.from_angle(TAU * i / 6.0 - PI * 0.5) * (out + 7.0)
				var to := at + Vector2.from_angle(TAU * (i + 1) / 6.0 - PI * 0.5) * (out + 7.0)
				var tint := Color.from_hsv(fposmod(i / 6.0 + 0.82, 1.0), 0.6, 1.0)
				var k := fposmod(t * 1.1 - i / 6.0, 1.0)
				c.draw_line(from, to, Color(tint, 0.3 + 0.7 * pow(1.0 - k, 3.0)), 2.0, true)
				c.draw_circle(from, 1.8 + 1.8 * pow(1.0 - k, 6.0), Color(tint.lightened(0.5), 0.9), true, -1.0, true)
		"phantom_express":
			# The train goes round and round its little line.
			c.draw_arc(at, out + 3.0, 0.0, TAU, 72, GOLD_DIM, 1.2, true)
			c.draw_arc(at, out + 8.0, 0.0, TAU, 72, GOLD_DIM, 1.2, true)
			for i in 32:
				var way := Vector2.from_angle(TAU * i / 32.0)
				c.draw_line(at + way * (out + 1.5), at + way * (out + 9.5), Color(GOLD_DIM, 0.6), 1.2)
			for i in 4:
				var a := t * 1.9 - i * 0.2
				c.draw_arc(at, out + 5.5, a - 0.075, a + 0.075, 4, GOLD_PALE if i == 0 else accent, 6.0)
			for i in 4:
				var k := fposmod(t * 1.2 + i * 0.25, 1.0)
				c.draw_circle(at + Vector2.from_angle(t * 1.9 - k * 0.75) * (out + 7.0 + k * 7.0), 1.5 + k * 2.5, Color(1, 1, 1, 0.4 * (1.0 - k)), true, -1.0, true)
		_:
			c.draw_arc(at, out + 3.0 + 2.0 * sin(t * 4.0), 0.0, TAU, 64, accent, 2.0, true)


## Two hairlines that run out from a half sun in the middle.
static func flourish(c: CanvasItem, mid: Vector2, half: float, tone: Color, down := false, sun := 9.0) -> void:
	if half < 2.0:
		return
	var clear := Color(tone, 0.0)
	for way: float in [-1.0, 1.0]:
		c.draw_polyline_colors(PackedVector2Array([mid + Vector2(way * sun * 1.7, 0), mid + Vector2(way * half * 0.55, 0), mid + Vector2(way * half, 0)]),
				PackedColorArray([tone, tone, clear]), 1.5, true)
	var up := 1.0 if down else -1.0
	for i in 7:
		var way := Vector2.from_angle(up * (PI * (i + 1) / 8.0))
		ray(c, mid + way * sun * 0.62, mid + way * sun * (1.9 if i == 3 else 1.55 if i % 2 else 1.25), sun * 0.13, tone)
	c.draw_arc(mid, sun * 0.5, 0.0 if down else PI, PI if down else TAU, 16, tone, 1.6, true)
