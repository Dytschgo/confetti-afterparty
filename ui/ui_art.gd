extends RefCounted
## Drawn pieces of the modern-metallic interface: backdrops, fixed instrument plates,
## meters and item sprites. Textures come from ui_assets.gd; every class has a drawn
## fallback so the UI still works without ui/art/.

const P := preload("ui_theme.gd")
const A := preload("ui_assets.gd")


## Full-screen backdrop: "night" (title venue) or "sunrise" (end-of-shift ballroom),
## cover-fitted, with a readability wash on the side that carries text.
class Backdrop extends Control:
	var variant := "night":
		set(v):
			variant = v
			queue_redraw()
	## Kept for the interface contract; the painted backdrops are static.
	var animate := true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var t := A.tex("sunrise_backdrop" if variant == "sunrise" else "title_backdrop")
		if t == null:
			_gradient(Rect2(Vector2.ZERO, size), P.GRAPHITE, P.SHADE)
		else:
			var ts := t.get_size()
			var k := maxf(size.x / ts.x, size.y / ts.y)
			var draw_size := ts * k
			draw_texture_rect(t, Rect2((size - draw_size) / 2.0, draw_size), false)
		if variant == "sunrise":
			draw_rect(Rect2(Vector2.ZERO, size), Color(P.SHADE, 0.28))
		else:
			# Charcoal opening for the title column, as in the approved composition.
			var w := size.x * 0.62
			var pts := PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, size.y), Vector2(0, size.y)])
			draw_polygon(pts, PackedColorArray([Color(P.SHADE, 0.86), Color(P.SHADE, 0.0), Color(P.SHADE, 0.0), Color(P.SHADE, 0.86)]))

	func _gradient(rect: Rect2, top: Color, bottom: Color) -> void:
		var pts := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
		draw_polygon(pts, PackedColorArray([top, top, bottom, bottom]))


## A fixed-proportion instrument plate (progress, bag, unload, relic shelf, photo frame).
## Children are placed by fractions of the art with place().
class Plate extends Control:
	var texture: Texture2D
	var fallback := Color(0.13, 0.14, 0.15, 0.94)
	## False when a child draws the art on top of other children (photo frame).
	var draw_art := true:
		set(v):
			draw_art = v
			queue_redraw()

	func _init(art: String, display_size: Vector2) -> void:
		texture = A.tex(art)
		custom_minimum_size = display_size
		size = display_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Anchors a child to a fractional rect of the art (x0, y0, x1, y1).
	func place(child: Control, r: Rect2, parent_index := -1) -> Control:
		child.anchor_left = r.position.x
		child.anchor_top = r.position.y
		child.anchor_right = r.end.x
		child.anchor_bottom = r.end.y
		child.offset_left = 0
		child.offset_top = 0
		child.offset_right = 0
		child.offset_bottom = 0
		add_child(child)
		if parent_index >= 0:
			move_child(child, parent_index)
		return child

	func _draw() -> void:
		if not draw_art:
			return
		if texture:
			draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
		else:
			draw_rect(Rect2(Vector2.ZERO, size), fallback)
			draw_rect(Rect2(Vector2.ZERO, size), P.STEEL, false, 2.0)


## Horizontal meter that eases toward its target. With `reveal` set, a fixed strip
## (the confetti fill) is uncovered from the left, so its colours never move; with
## `stretch` set, a capped strip (teal fill) stretches to the current value.
class Meter extends Control:
	var target := 0.0
	var shown := 0.0
	var marker := -1.0:
		set(v):
			marker = v
			queue_redraw()
	var fill := P.TEAL
	var track := Color(0, 0, 0, 0)
	var reveal: Texture2D
	## Vertical band of the reveal texture to use (fractions), so pieces keep their shape.
	var reveal_band := Vector2(0.0, 1.0)
	var stretch: StyleBox
	var tick: Texture2D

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
		if track.a > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), track)
		if shown > 0.0:
			var w := size.x * shown
			if reveal:
				var ts := reveal.get_size()
				var src := Rect2(0, ts.y * reveal_band.x, ts.x * shown, ts.y * (reveal_band.y - reveal_band.x))
				draw_texture_rect_region(reveal, Rect2(0, 0, w, size.y), src, Color.WHITE, false, true)
			elif stretch:
				# Keep both rounded caps visible even for a sliver of progress.
				stretch.draw(get_canvas_item(), Rect2(0, 0, maxf(w, size.y * 1.2), size.y))
			else:
				draw_rect(Rect2(0, 0, w, size.y), fill)
		if marker >= 0.0:
			var x := roundf(size.x * marker)
			if tick:
				var ts := tick.get_size() * A.DRAW_SCALE
				draw_texture_rect(tick, Rect2(Vector2(x - ts.x / 2.0, size.y - 1.0), ts), false)
				draw_rect(Rect2(x - 1, 0, 2, size.y), Color(P.IVORY, 0.9))
			else:
				draw_rect(Rect2(x - 1, -3, 3, size.y + 6), P.IVORY)


## Item sprite (relics, trophy, tools and upgrade icons). owned=false shows a dark
## silhouette so the shelf reads as "still to find".
class ItemIcon extends Control:
	const ART := {
		"relic": "item_skate", "remote": "item_remote", "fan": "item_fan", "crown": "item_crown",
		"vacuum": "item_vac", "width": "icon_width", "speed": "icon_speed",
		"capacity": "icon_capacity", "value": "icon_value", "unload": "icon_unload",
	}
	var kind := "":
		set(v):
			kind = v
			_texture = A.tex(ART.get(v, "")) if ART.has(v) else null
			queue_redraw()
	var owned := true:
		set(v):
			owned = v
			queue_redraw()
	var _texture: Texture2D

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
			draw_texture_rect(_texture, dst, false, Color.WHITE if owned else Color(0.17, 0.2, 0.21, 0.9))
			return
		# Fallback pictogram.
		var ink := P.STEEL_LIGHT if owned else Color(P.IVORY, 0.25)
		var c := off + Vector2(s, s) / 2
		var r := s * 0.36
		draw_arc(c, r, 0, TAU, 32, ink, 2.5, true)
		draw_circle(c, r * 0.3, ink)
