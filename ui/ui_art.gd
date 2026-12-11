extends RefCounted
## Code-drawn Late Checkout artwork. Generated art comes from ui_assets.gd when present.

const P := preload("ui_theme.gd")

const Assets := preload("ui_assets.gd")


## Full-screen venue backdrop: "night" (dance floor) or "sunrise" (ballroom).
class Backdrop extends Control:
	var variant := "night":
		set(v):
			variant = v
			queue_redraw()
	var animate := true:
		set(v):
			animate = v
			set_process(v and is_visible_in_tree())
	var _t := 0.0
	var _confetti: Array = []
	var _floor_bits: Array = []
	var _facets: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		set_anchors_preset(Control.PRESET_FULL_RECT)
		var rng := RandomNumberGenerator.new()
		rng.seed = 1987
		var colors := [P.CORAL, P.BRASS_LIGHT, P.CYAN, P.IVORY, Color("e98f7a"), P.PETROL_LIGHT]
		for i in 64:
			_confetti.append({
				"p": Vector2(rng.randf(), rng.randf()),
				"v": rng.randf_range(0.018, 0.05),
				"sway": rng.randf_range(0.0, TAU),
				"rot": rng.randf_range(0.0, TAU),
				"spin": rng.randf_range(-2.2, 2.2),
				"size": Vector2(rng.randf_range(5, 10), rng.randf_range(3, 6)),
				"color": colors[i % colors.size()],
			})
		for i in 220:
			var depth := pow(rng.randf(), 0.6)
			_floor_bits.append({
				"p": Vector2(rng.randf(), depth),
				"rot": rng.randf_range(0.0, TAU),
				"size": rng.randf_range(4.0, 9.0),
				"color": colors[rng.randi() % colors.size()],
			})
		for i in 256:
			_facets.append(rng.randf())

	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED:
			set_process(animate and is_visible_in_tree())
		elif what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		for c in _confetti:
			c.p.y += c.v * delta
			c.p.x += sin(_t * 0.7 + c.sway) * 0.004 * delta
			c.rot += c.spin * delta
			if c.p.y > 1.05:
				c.p.y = -0.05
		queue_redraw()

	func _draw() -> void:
		if variant == "sunrise":
			_draw_sunrise()
		else:
			_draw_night()
		_draw_drift()
		_draw_band()

	func _gradient(rect: Rect2, top: Color, bottom: Color) -> void:
		var pts := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
		draw_polygon(pts, PackedColorArray([top, top, bottom, bottom]))

	func _hgradient(rect: Rect2, left: Color, right: Color) -> void:
		var pts := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
		draw_polygon(pts, PackedColorArray([left, right, right, left]))

	func _draw_night() -> void:
		var w := size.x
		var h := size.y
		var horizon := h * 0.64
		_gradient(Rect2(0, 0, w, horizon), P.PETROL_INK, P.PETROL_DEEP)
		# Stage rails: neon cyan and coral.
		for rail in [[0.47, P.CORAL], [0.51, P.CYAN]]:
			var y: float = h * rail[0]
			var col: Color = rail[1]
			for g in 4:
				draw_line(Vector2(w * 0.38, y), Vector2(w, y), Color(col, 0.08), 10.0 - g * 2.5)
			draw_line(Vector2(w * 0.38, y), Vector2(w, y), Color(col, 0.95), 2.0)
		# Stage riser.
		draw_rect(Rect2(w * 0.42, horizon - h * 0.07, w * 0.58, h * 0.07), Color(P.PETROL_INK, 0.9))
		draw_line(Vector2(w * 0.42, horizon - h * 0.07), Vector2(w, horizon - h * 0.07), Color(P.CORAL, 0.7), 2.0)
		# Perspective checker dance floor.
		var vp := Vector2(w * 0.66, h * 0.36)
		_gradient(Rect2(0, horizon, w, h - horizon), P.PETROL_DEEP, Color("0e2c33"))
		var rows := 9
		var cols := 22
		for r in rows:
			var y0 := horizon + (h - horizon) * pow(float(r) / rows, 1.7)
			var y1 := horizon + (h - horizon) * pow(float(r + 1) / rows, 1.7)
			for c in cols:
				if (r + c) % 2 == 0:
					continue
				var xb0 := -w * 0.9 + (w * 2.8) * float(c) / cols
				var xb1 := -w * 0.9 + (w * 2.8) * float(c + 1) / cols
				var pts := PackedVector2Array([
					_floor_x(vp, xb0, y0, h), _floor_x(vp, xb1, y0, h),
					_floor_x(vp, xb1, y1, h), _floor_x(vp, xb0, y1, h)])
				var glow := 0.10 + 0.08 * float(r) / rows
				draw_colored_polygon(pts, Color(P.PETROL_LIGHT, glow))
		draw_line(Vector2(0, horizon), Vector2(w, horizon), Color(P.CYAN, 0.35), 2.0)
		# Light beams from the mirror ball.
		var ball := Vector2(w * 0.75, h * 0.27)
		var radius := minf(w, h) * 0.17
		var beams := [[Vector2(-0.9, 1.0), P.CYAN], [Vector2(-0.35, 1.0), P.CORAL], [Vector2(0.25, 1.0), P.CYAN], [Vector2(0.7, 1.0), P.BRASS_LIGHT]]
		for b in beams:
			var dir: Vector2 = (b[0] as Vector2).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var far := ball + dir * h * 1.1
			draw_colored_polygon(PackedVector2Array([ball, far + perp * h * 0.12, far - perp * h * 0.12]), Color(b[1], 0.055))
		_draw_floor_bits(horizon, h, 1.0)
		_draw_ball(ball, radius)
		# Readability wash behind the left-hand title column.
		_hgradient(Rect2(0, 0, w * 0.62, h), Color(P.PETROL_INK, 0.9), Color(P.PETROL_INK, 0.0))

	func _floor_x(vp: Vector2, x_bottom: float, y: float, h: float) -> Vector2:
		var t := (y - vp.y) / (h - vp.y)
		return Vector2(vp.x + (x_bottom - vp.x) * t, y)

	func _draw_floor_bits(horizon: float, h: float, alpha: float) -> void:
		for b in _floor_bits:
			var depth: float = b.p.y
			var pos := Vector2(b.p.x * size.x, horizon + (h - horizon) * depth)
			var s: float = b.size * (0.45 + depth)
			draw_set_transform(pos, b.rot, Vector2(1.0, 0.55))
			draw_rect(Rect2(-s / 2, -s / 2, s, s), Color(b.color, (0.35 + 0.5 * depth) * alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_ball(c: Vector2, r: float) -> void:
		draw_line(Vector2(c.x, 0), c - Vector2(0, r), Color(P.BRASS, 0.8), 2.0)
		for g in 5:
			draw_circle(c, r + 18 - g * 3, Color(P.CYAN, 0.025))
		draw_circle(c, r, Color("3b5a60"))
		var step := r / 6.5
		var light := Vector2(-0.55, -0.65).normalized()
		var spin := int(_t * 2.0)
		var i := 0
		var gy := -r
		while gy < r:
			var gx := -r
			while gx < r:
				var center := Vector2(gx + step / 2, gy + step / 2)
				if center.length() < r - step * 0.35:
					var n := center / r
					var lit := clampf(0.3 + 0.75 * maxf(0.0, n.dot(light)) + 0.25 * (1.0 - n.length()), 0.0, 1.0)
					var rnd: float = _facets[(i + spin * 7) % _facets.size()]
					var col := P.PETROL_LIGHT.lerp(P.IVORY, lit)
					if rnd > 0.93:
						col = P.CYAN
					elif rnd < 0.05:
						col = Color("f08f7c")
					col = col.darkened(0.25 * rnd)
					draw_rect(Rect2(c + center - Vector2(step, step) / 2 + Vector2.ONE, Vector2(step, step) - Vector2.ONE * 2), col)
				i += 1
				gx += step
			gy += step
		draw_arc(c, r, 0, TAU, 64, Color(P.PETROL_INK, 0.6), 2.0, true)
		var glint := c + Vector2(-r * 0.42, -r * 0.48)
		var pulse := 0.6 + 0.4 * sin(_t * 3.0)
		draw_line(glint - Vector2(14, 0) * pulse, glint + Vector2(14, 0) * pulse, Color(P.IVORY, 0.9), 2.0)
		draw_line(glint - Vector2(0, 14) * pulse, glint + Vector2(0, 14) * pulse, Color(P.IVORY, 0.9), 2.0)

	func _draw_sunrise() -> void:
		var w := size.x
		var h := size.y
		var horizon := h * 0.66
		_gradient(Rect2(0, 0, w, horizon), Color("d98a77"), Color("f6dcc0"))
		var sun := Vector2(w * 0.5, horizon - h * 0.05)
		for g in 8:
			draw_circle(sun, h * (0.36 - g * 0.035), Color(Color("fff1d6"), 0.07 + g * 0.012))
		draw_circle(sun, h * 0.08, Color("fff4dc"))
		# Tall ballroom windows with petrol mullions.
		var win_w := w * 0.13
		for k in 6:
			var x := w * 0.035 + k * w * 0.162
			var top := h * 0.1
			var rect := Rect2(x, top, win_w, horizon - top)
			draw_rect(rect, Color(P.PETROL_DEEP, 0.85), false, 6.0)
			for m in 1:
				draw_line(Vector2(x + win_w / 2, top), Vector2(x + win_w / 2, horizon), Color(P.PETROL_DEEP, 0.7), 3.0)
			for m in 4:
				var y := top + (horizon - top) * (m + 1) / 5.0
				draw_line(Vector2(x, y), Vector2(x + win_w, y), Color(P.PETROL_DEEP, 0.6), 3.0)
		# Curtains.
		for side in [0.0, 1.0]:
			var cx: float = w * side
			var cw := w * 0.07
			var x0: float = cx - (cw if side > 0.5 else 0.0)
			_hgradient(Rect2(x0, 0, cw, horizon), Color(P.CORAL_DEEP, 0.95), Color(P.CORAL, 0.85))
		# Parquet floor washed by sunrise.
		_gradient(Rect2(0, horizon, w, h - horizon), Color("c98a6c"), Color("8e4f3d"))
		var vp := Vector2(w * 0.5, h * 0.3)
		for c in 28:
			var xb := -w * 0.8 + w * 2.6 * c / 28.0
			draw_line(_floor_x(vp, xb, horizon, h), Vector2(xb, h), Color(P.PETROL_INK, 0.12), 2.0)
		for r in 8:
			var y := horizon + (h - horizon) * pow(r / 8.0, 1.6)
			draw_line(Vector2(0, y), Vector2(w, y), Color(P.PETROL_INK, 0.1), 1.0)
		_gradient(Rect2(0, horizon, w, (h - horizon) * 0.4), Color(Color("fff1d6"), 0.35), Color(Color("fff1d6"), 0.0))
		_draw_floor_bits(horizon, h, 0.55)
		draw_rect(Rect2(0, 0, w, h), Color(P.PETROL_INK, 0.18))

	func _draw_drift() -> void:
		var a := 0.85 if variant == "night" else 0.7
		for c in _confetti:
			var pos := Vector2(c.p.x * size.x, c.p.y * size.y)
			var squash := 0.35 + 0.65 * absf(sin(c.rot * 0.7))
			draw_set_transform(pos, c.rot, Vector2(1.0, squash))
			draw_rect(Rect2(-c.size / 2, c.size), Color(c.color, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_band() -> void:
		# Sharp geometric print along the bottom edge.
		var y := size.y - 12.0
		draw_rect(Rect2(0, y, size.x, 12), P.PETROL_INK)
		var tw := 18.0
		var cols := [P.BRASS, P.CORAL, P.CYAN, P.IVORY]
		var x := 0.0
		var k := 0
		while x < size.x:
			draw_colored_polygon(PackedVector2Array([Vector2(x, y + 12), Vector2(x + tw / 2, y + 2), Vector2(x + tw, y + 12)]), Color(cols[k % 4], 0.9))
			x += tw
			k += 1


## Thin geometric sawtooth rule used to divide paper cards.
class PrintStrip extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(0, 10)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var tw := 14.0
		var cols := [P.BRASS, P.CORAL, P.PETROL]
		var x := 0.0
		var k := 0
		draw_line(Vector2(0, size.y - 0.5), Vector2(size.x, size.y - 0.5), Color(P.PETROL, 0.5), 1.0)
		while x + tw <= size.x + 0.1:
			var col: Color = cols[k % 3]
			draw_colored_polygon(PackedVector2Array([Vector2(x, size.y), Vector2(x + tw / 2, 1), Vector2(x + tw, size.y)]), col)
			x += tw
			k += 1


## Horizontal meter with an optional gate marker; eases toward its target value.
class Meter extends Control:
	var target := 0.0
	var shown := 0.0
	var marker := -1.0:
		set(v):
			marker = v
			queue_redraw()
	var fill := P.BRASS
	var track := Color(P.IVORY, 0.16)
	var marker_color := P.IVORY

	func _init(height := 8.0) -> void:
		custom_minimum_size = Vector2(0, height)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func set_value(v: float, instant := false) -> void:
		v = clampf(v, 0.0, 1.0)
		if is_equal_approx(v, target) and not instant:
			return
		target = v
		if instant:
			shown = v
			queue_redraw()
		else:
			set_process(true)

	func set_fill(c: Color) -> void:
		if c != fill:
			fill = c
			queue_redraw()

	func _process(delta: float) -> void:
		shown = move_toward(shown, target, maxf(absf(target - shown) * 10.0, 0.25) * delta)
		if is_equal_approx(shown, target):
			shown = target
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), track)
		if shown > 0.0:
			draw_rect(Rect2(0, 0, size.x * shown, size.y), fill)
		if marker >= 0.0:
			var x := roundf(size.x * marker)
			draw_rect(Rect2(x - 1, -4, 3, size.y + 8), marker_color)


## Icon slot: generated art when available, otherwise a drawn pictogram.
## owned=false shows a dim silhouette so the shelf reads as "still to find".
class ItemIcon extends Control:
	var kind := "":
		set(v):
			kind = v
			_texture = Assets.party_item(ART.get(v, ""))
			queue_redraw()
	var owned := true:
		set(v):
			owned = v
			queue_redraw()
	var _texture: Texture2D
	# Disco Skate is the room relic; the crown is the end-of-shift trophy.
	const ART := {"relic": "skate", "remote": "remote", "vacuum": "vacuum", "crown": "crown"}

	func _init(k := "", px := 44.0) -> void:
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		kind = k

	func has_art() -> bool:
		return _texture != null

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var off := (size - Vector2(s, s)) / 2
		if _texture:
			var ts := _texture.get_size()
			var k := s / maxf(ts.x, ts.y)
			var dst := Rect2(off + (Vector2(s, s) - ts * k) / 2, ts * k)
			draw_texture_rect(_texture, dst, false, Color.WHITE if owned else Color(0.05, 0.12, 0.14, 0.75))
			return
		var ink := P.BRASS_LIGHT if owned else Color(P.IVORY, 0.28)
		var c := off + Vector2(s, s) / 2
		var r := s * 0.38
		match kind:
			"fan":
				draw_arc(c, r, 0, TAU, 40, ink, 2.0, true)
				for k in 3:
					var a := _blade_angle(k)
					var tip := c + Vector2.from_angle(a) * r * 0.85
					var side := c + Vector2.from_angle(a + 0.7) * r * 0.55
					draw_colored_polygon(PackedVector2Array([c, side, tip]), ink)
				draw_circle(c, r * 0.14, P.PETROL_INK if owned else Color(0, 0, 0, 0))
			"relic":
				var boot := PackedVector2Array([c + Vector2(-r * 0.55, -r), c + Vector2(-r * 0.05, -r), c + Vector2(0, -r * 0.1), c + Vector2(r * 0.8, r * 0.05), c + Vector2(r * 0.8, r * 0.45), c + Vector2(-r * 0.55, r * 0.45)])
				draw_colored_polygon(boot, ink)
				draw_circle(c + Vector2(-r * 0.3, r * 0.72), r * 0.2, ink)
				draw_circle(c + Vector2(r * 0.5, r * 0.72), r * 0.2, ink)
			"speed":
				for k in 3:
					var x := c.x - r * 0.75 + k * r * 0.5
					draw_polyline(PackedVector2Array([Vector2(x, c.y - r * 0.55), Vector2(x + r * 0.45, c.y), Vector2(x, c.y + r * 0.55)]), ink, 3.0)
			"crown":
				var pts := PackedVector2Array([c + Vector2(-r, r * 0.5), c + Vector2(-r, -r * 0.4), c + Vector2(-r * 0.5, 0), c + Vector2(0, -r * 0.7), c + Vector2(r * 0.5, 0), c + Vector2(r, -r * 0.4), c + Vector2(r, r * 0.5)])
				draw_colored_polygon(pts, ink)
			"remote":
				draw_rect(Rect2(c - Vector2(r * 0.5, r * 0.8), Vector2(r, r * 1.6)), ink, false, 2.0)
				draw_circle(c - Vector2(0, r * 0.35), r * 0.2, ink)
			"width":
				draw_line(c - Vector2(r, 0), c + Vector2(r, 0), ink, 3.0)
				for d in [-1.0, 1.0]:
					draw_line(c + Vector2(r * d, 0), c + Vector2(r * 0.55 * d, -r * 0.4), ink, 3.0)
					draw_line(c + Vector2(r * d, 0), c + Vector2(r * 0.55 * d, r * 0.4), ink, 3.0)
			"capacity":
				draw_rect(Rect2(c - Vector2(r * 0.75, r * 0.45), Vector2(r * 1.5, r * 1.25)), ink)
				draw_arc(c - Vector2(0, r * 0.45), r * 0.42, PI, TAU, 16, ink, 3.0)
			"value":
				draw_circle(c, r, ink)
				draw_circle(c, r * 0.72, Color(P.PETROL_INK, 0.35))
				draw_rect(Rect2(c - Vector2(r * 0.12, r * 0.5), Vector2(r * 0.24, r)), ink)
			"unload":
				for k in 2:
					var y := c.y - r * 0.6 + k * r * 0.5
					draw_polyline(PackedVector2Array([Vector2(c.x - r * 0.6, y), Vector2(c.x, y + r * 0.45), Vector2(c.x + r * 0.6, y)]), ink, 3.0)
				draw_line(c + Vector2(-r, r * 0.75), c + Vector2(r, r * 0.75), ink, 3.0)
			_:
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), ink)

	func _blade_angle(k: int) -> float:
		return -PI / 2 + k * TAU / 3.0
