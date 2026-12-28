extends RefCounted
## The drawn pieces of the skill pages: metal rings, medallions, knots, tokens
## and small signs. Everything is measured in the caller's own units.
const P = preload("res://ui/ui_theme.gd")
const A = preload("res://ui/ui_assets.gd")
const Ring = preload("res://game/campaign/skill_ring.gd")
const DIM := Color("6b8c9d")
const DIM_LIT := Color("a3ccdb")
const BLACK := Color("01090d")
const SEGMENTS := 72
# Where the light catches a turned metal ring, once round: 0 tone, 1 lit, 2 dark, 3 white.
const METAL := [[0.0, 0], [0.12, 1], [0.17, 2], [0.25, 0], [0.37, 1], [0.43, 2], [0.5, 0], [0.62, 3], [0.69, 0], [0.78, 2], [0.89, 0], [1.0, 1]]

static var _soft: GradientTexture2D
static var _lens := {}


## The painted medallion of one of the twelve skills.
static func art(id: String) -> Texture2D:
	return A.tex("skill_" + id)


static func skill_name(id: String) -> String:
	const Skills = preload("res://game/campaign/skill_registry.gd")
	return Ring.NAMES[id] if Ring.NAMES.has(id) else ("Find" if id == "find" else Skills.display_name(id))


static func soft() -> GradientTexture2D:
	if not _soft:
		_soft = _radial([[0.0, Color.WHITE], [0.35, Color(1, 1, 1, 0.62)], [0.65, Color(1, 1, 1, 0.2)], [1.0, Color(1, 1, 1, 0.0)]], Vector2(0.5, 0.5))
	return _soft


static func _radial(stops: Array, middle: Vector2) -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array(stops.map(func(s: Array) -> float: return s[0]))
	ramp.colors = PackedColorArray(stops.map(func(s: Array) -> Color: return s[1]))
	var picture := GradientTexture2D.new()
	picture.gradient = ramp
	picture.fill = GradientTexture2D.FILL_RADIAL
	picture.fill_from = middle
	picture.fill_to = middle + Vector2(0.5, 0)
	picture.width = 128
	picture.height = 128
	return picture


static func glow(on: CanvasItem, at: Vector2, r: float, tint: Color) -> void:
	on.draw_texture_rect(soft(), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, tint)


## A band of turned metal between two radii.
static func metal(on: CanvasItem, at: Vector2, outer: float, inner: float, tone: Color, lit: Color, turn := 1.9) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var shades := [tone, lit, Color(P.A.PANEL).lerp(tone, 0.12), Color("fff4da")]
	for i in SEGMENTS + 1:
		var k := float(i) / SEGMENTS
		var shade := Color.WHITE
		for s in METAL.size() - 1:
			if k >= METAL[s][0]:
				shade = shades[METAL[s][1]].lerp(shades[METAL[s + 1][1]], (k - METAL[s][0]) / (METAL[s + 1][0] - METAL[s][0]))
		var way := Vector2.from_angle(turn + k * TAU)
		points.append(at + way * outer)
		points.append(at + way * inner)
		colors.append(shade)
		colors.append(shade)
		if i < SEGMENTS:
			var n := i * 2
			indices.append_array([n, n + 1, n + 2, n + 1, n + 3, n + 2])
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), indices, points, colors)
	on.draw_arc(at, outer, 0, TAU, SEGMENTS, lit, 1.2, true)
	on.draw_arc(at, inner, 0, TAU, SEGMENTS, BLACK, 1.4, true)


## A whole medallion. `alive` is false for a skill that is still locked.
static func medal(on: CanvasItem, at: Vector2, r: float, id: String, tone: Color, lit: Color, alive := true, light := 1.0) -> void:
	glow(on, at, r * 1.55, Color(tone, 0.42 * light))
	on.draw_circle(at, r + 2.0, BLACK, true, -1.0, true)
	var band := maxf(2.0, r * 0.085)
	metal(on, at, r, r - band, tone, lit)
	face(on, at, r - band, id, alive)
	on.draw_arc(at, r - band - 1.0, 0, TAU, SEGMENTS, Color(tone, 0.45), 1.4, true)


static func face(on: CanvasItem, at: Vector2, r: float, id: String, alive := true) -> void:
	on.draw_circle(at, r, P.GRAPHITE_DEEP, true, -1.0, true)
	var picture := art(id)
	if picture:
		on.draw_texture_rect(picture, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color.WHITE if alive else Color(0.55, 0.64, 0.7))


## The short strokes round the chosen medallion, and its four points.
static func ticks(on: CanvasItem, at: Vector2, r: float, tone: Color) -> void:
	for i in 60:
		var way := Vector2.from_angle(TAU * i / 60.0)
		on.draw_line(at + way * (r * 1.09), at + way * (r * 1.17), Color(tone, 0.92), maxf(1.2, r * 0.026), true)
	for i in 4:
		var way := Vector2.from_angle(PI * 0.5 * i)
		var side := way.orthogonal() * r * 0.09
		var tip := at + way * r * 1.28
		var mid := at + way * r * 1.15
		on.draw_colored_polygon(PackedVector2Array([tip, mid + side, at + way * r * 1.05, mid - side]), tone)


## The small round plate at the lower right: a level, a plus or a lock.
static func token(on: Control, at: Vector2, r: float, words: String, tone: Color, ink: Color, sign := "") -> void:
	on.draw_circle(at, r + 1.4, BLACK, true, -1.0, true)
	on.draw_circle(at, r, P.A.PANEL, true, -1.0, true)
	on.draw_circle(at + Vector2(0, r * 0.22), r * 0.74, P.GRAPHITE_DEEP, true, -1.0, true)
	on.draw_arc(at, r, 0, TAU, 40, tone, 1.5, true)
	match sign:
		"plus": plus(on, at, r * 0.46, ink, 2.0)
		"lock": lock(on, at, r * 0.5, ink)
		_:
			var font := P.font(700, true)
			var px := int(r * 1.32)
			var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			on.draw_string(font, (at + Vector2(-wide * 0.5, (font.get_ascent(px) - font.get_descent(px)) * 0.5)).round(), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)


static func plus(on: CanvasItem, at: Vector2, r: float, ink: Color, wide := 1.8) -> void:
	on.draw_line(at - Vector2(r, 0), at + Vector2(r, 0), ink, wide, true)
	on.draw_line(at - Vector2(0, r), at + Vector2(0, r), ink, wide, true)


static func lock(on: CanvasItem, at: Vector2, r: float, ink: Color) -> void:
	on.draw_arc(at + Vector2(0, -r * 0.25), r * 0.52, PI, TAU, 14, ink, maxf(1.3, r * 0.2), true)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(ink, 0.18)
	box.border_color = ink
	box.set_border_width_all(1 if r < 9 else 2)
	box.set_corner_radius_all(2)
	box.anti_aliasing = true
	on.draw_style_box(box, Rect2(at + Vector2(-r * 0.8, -r * 0.2), Vector2(r * 1.6, r * 1.15)))


static func diamond(on: CanvasItem, at: Vector2, r: float, tone: Color, full := false, hollow := true) -> void:
	var points := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
	if hollow:
		on.draw_colored_polygon(points, P.GRAPHITE_DEEP)
	if full:
		var core := r * (0.5 if hollow else 1.0)
		on.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -core), at + Vector2(core, 0), at + Vector2(0, core), at + Vector2(-core, 0)]), tone)
	if hollow:
		points.append(points[0])
		on.draw_polyline(points, tone, 1.8, true)


## A key as it reads on the keyboard or controller now.
static func key(on: Control, middle: Vector2, words: String, px: int, tone := P.STEEL) -> Rect2:
	var font := P.font(700)
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var box := Rect2(middle - Vector2(maxf(px * 1.45, wide + 9.0), px * 1.45) * 0.5, Vector2(maxf(px * 1.45, wide + 9.0), px * 1.45))
	var cap := P.A.glass("keycap")
	cap.line_top = tone
	cap.radius = 5.0
	on.draw_style_box(cap, box)
	on.draw_string(font, (middle + Vector2(-wide * 0.5, (font.get_ascent(px) - font.get_descent(px)) * 0.5)).round(), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, P.IVORY)
	return box


## The magnifier in the middle of the tree. Its glass turns gold at the end.
static func find(on: CanvasItem, at: Vector2, r: float, lit: bool, phase := 0) -> void:
	var gold := phase >= 3
	var light := P.AMBER if gold else P.TEAL_LIGHT
	glow(on, at, r * 2.5, Color(light, 0.5 if lit else 0.16))
	# The handle leaves the rim at the lower left.
	on.draw_set_transform(at, PI * 0.25)
	var half := r * 0.13
	_bar(on, Rect2(-half * 1.28, r * 0.93, half * 2.56, r * 0.2), [P.BRASS, P.GOLD, P.BRASS, BLACK])
	_bar(on, Rect2(-half, r * 1.11, half * 2.0, r * 0.48), [P.BRASS, BLACK, Color("0b5b5c"), P.A.AQUA if not gold else P.AMBER, P.A.PANEL, BLACK, P.BRASS])
	_bar(on, Rect2(-half * 1.12, r * 1.57, half * 2.24, r * 0.14), [P.BRASS, P.GOLD, Color("fff0c0"), P.BRASS, Color("5b3410")])
	on.draw_set_transform(Vector2.ZERO)
	on.draw_circle(at, r + 2.0, BLACK, true, -1.0, true)
	metal(on, at, r, r * 0.9, P.BRASS if lit else Color("7d6b4d"), P.GOLD if lit else Color("bfae8a"), 2.3)
	on.draw_circle(at, r * 0.895, BLACK, true, -1.0, true)
	var glass := r * 0.845
	var picture: Texture2D = _lens.get(gold)
	if not picture:
		picture = _radial([[0.0, Color("9b5c12") if gold else Color("0d6b69")], [0.42, Color("5c3108") if gold else Color("063c43")], [0.86, Color("2c1604") if gold else Color("02181e")],
				[0.985, Color("6e430d") if gold else Color("06484c")], [1.0, Color(0, 0, 0, 0)]], Vector2(0.5, 0.5))
		_lens[gold] = picture
	on.draw_texture_rect(picture, Rect2(at - Vector2(glass, glass), Vector2(glass, glass) * 2.0), false, Color.WHITE if lit else Color(0.6, 0.68, 0.72))
	on.draw_arc(at, glass, 0, TAU, SEGMENTS, light if lit else DIM, 2.0, true)
	# The sheen along the top of the glass.
	var sheen := PackedVector2Array()
	var fade := PackedColorArray()
	var strip := PackedInt32Array()
	for i in 25:
		var way := Vector2.from_angle(PI + PI * i / 24.0)
		sheen.append(at + way * glass * 0.9)
		fade.append(Color(1, 1, 1, 0.17 * -way.y))
		sheen.append(at + Vector2(way.x * glass * 0.9, minf(0.0, -glass * 0.18 * way.y * way.y)))
		fade.append(Color(1, 1, 1, 0.0))
		if i:
			var n := i * 2
			strip.append_array([n - 2, n - 1, n, n - 1, n + 1, n])
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), strip, sheen, fade)


static func _bar(on: CanvasItem, box: Rect2, shades: Array) -> void:
	var step := box.size.x / (shades.size() - 1)
	for i in shades.size() - 1:
		var x := box.position.x + step * i
		on.draw_polygon(PackedVector2Array([Vector2(x, box.position.y), Vector2(x + step, box.position.y), Vector2(x + step, box.end.y), Vector2(x, box.end.y)]),
				PackedColorArray([shades[i], shades[i + 1], shades[i + 1], shades[i]]))
