extends Control
## Shared Grand Art-Deco instrument bezel for every minigame scope.
##
## Every plate is laid out inside deco_safe(): a 24 px (logical) inset from all
## four viewport edges, so nothing clips at 1280x720, 1920x1080 or 2560x1080
## ultrawide (the project stretches canvas_items with aspect "expand", so the
## logical width only ever grows). Widths are measured, text shrinks to fit and
## then ellipsizes, and the control strip wraps onto two rows before it would
## overflow. Venue scopes supply copy and one accent colour; the frame, keycaps
## and drawn mouse icons stay identical across all of them.
##
## Control strings use one readable format, shared by the drawn strip and the
## screen-reader name:  "Key  Label   ·   Key / Key  Label". Two spaces split a
## key from its label; " / " separates alternative keys. Key tokens "Click",
## "R-Click", "M-Click", "Scroll", "Mouse" and "Drag" draw as mouse icons.

const DecoMetal = preload("res://ui/ui_theme.gd")
const Controls = preload("res://game/controls.gd")

const DECO_SAFE := 24.0
const DECO_INK := Color("102c39ec")
const DECO_DEEP := Color("0a1c26f2")
const DECO_BRASS := Color("e4ab58")
const DECO_BRASS_DIM := Color("9c7440")
const DECO_IVORY := Color("fff3ce")
const DECO_MINT := Color("71e7a2")
const DECO_CORAL := Color("ff8f6e")
const DECO_SLOT := Color("1f4353")
const DECO_CAP_FACE := Color("fff3ce")
const DECO_CAP_SIDE := Color("b98949")
const DECO_CAP_INK := Color("102c39")
const DECO_GAP := 12.0
const DECO_KEY_H := 24.0
const DECO_PAD_LACKS := ["Scroll", "Enter", "Drag", "Right drag", "Arrows"]
const DECO_MOUSE_TOKENS := ["Click", "R-Click", "M-Click", "Scroll", "Mouse", "Drag"]

var _deco_caps: Font = DecoMetal.font(700, false, 2)
var _deco_read: Font = DecoMetal.font(600, true)
var _deco_body: Font = DecoMetal.font(500)
var _deco_key: Font = DecoMetal.font(700)
var _deco_boxes := {}


## The rectangle every HUD plate must stay inside.
func deco_safe() -> Rect2:
	var m := DECO_SAFE
	return Rect2(Vector2(m, m), Vector2(maxf(0.0, size.x - m * 2.0), maxf(0.0, size.y - m * 2.0)))


# -- Text -------------------------------------------------------------------------

## Largest size <= px (but >= floor_px) at which text fits max_w.
func deco_fit(face: Font, text: String, px: int, max_w: float, floor_px := 11) -> int:
	var at := px
	while at > floor_px and face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, at).x > max_w:
		at -= 1
	return at


## Text trimmed with an ellipsis so it never exceeds max_w at px.
func deco_clip(face: Font, text: String, px: int, max_w: float) -> String:
	if face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_w:
		return text
	var cut := text
	while cut.length() > 1 and face.get_string_size(cut + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > max_w:
		cut = cut.substr(0, cut.length() - 1)
	return cut.strip_edges() + "…"


## Centred text on a baseline, shrunk then ellipsized to max_w. Returns width drawn.
func deco_text(centre_x: float, baseline: float, text: String, face: Font, px: int, color: Color,
		max_w := 100000.0, floor_px := 11, outline := 5) -> float:
	if text.is_empty():
		return 0.0
	var at := deco_fit(face, text, px, max_w, floor_px)
	var shown := deco_clip(face, text, at, max_w)
	var w := face.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, at).x
	var pt := Vector2(roundf(centre_x - w * 0.5), roundf(baseline))
	if outline > 0:
		draw_string_outline(face, pt, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, at, outline, DECO_DEEP)
	draw_string(face, pt, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, at, color)
	return w


## Left-aligned text, shrunk then ellipsized to max_w. Returns width drawn.
func deco_text_left(at: Vector2, text: String, face: Font, px: int, color: Color,
		max_w := 100000.0, floor_px := 11, outline := 4) -> float:
	if text.is_empty():
		return 0.0
	var fit := deco_fit(face, text, px, max_w, floor_px)
	var shown := deco_clip(face, text, fit, max_w)
	var pt := Vector2(roundf(at.x), roundf(at.y))
	if outline > 0:
		draw_string_outline(face, pt, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fit, outline, DECO_DEEP)
	draw_string(face, pt, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fit, color)
	return face.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x


# -- Plates -------------------------------------------------------------------------

## Stepped-corner Art-Deco plate: midnight fill, brass rim, faint inner inlay.
func deco_plate(rect: Rect2, edge: Color, fill := DECO_INK, cut := 9.0, inlay := true) -> void:
	if rect.size.x < 4.0 or rect.size.y < 4.0:
		return
	var c := minf(cut, minf(rect.size.x, rect.size.y) * 0.32)
	var points := _deco_octagon(rect, c)
	draw_colored_polygon(points, fill)
	var rim := points.duplicate()
	rim.append(points[0])
	draw_polyline(rim, edge, 1.5, true)
	if inlay and rect.size.y >= 26.0:
		var inner := _deco_octagon(rect.grow(-3.5), maxf(2.0, c - 2.5))
		inner.append(inner[0])
		draw_polyline(inner, Color(edge, 0.28), 1.0, true)
		# Small brass diamonds on the short sides: the Deco stud.
		var mid_y := rect.position.y + rect.size.y * 0.5
		_deco_diamond(Vector2(rect.position.x, mid_y), 3.2, edge)
		_deco_diamond(Vector2(rect.end.x, mid_y), 3.2, edge)


func _deco_octagon(r: Rect2, c: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	return PackedVector2Array([Vector2(a.x + c, a.y), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c),
		Vector2(b.x, b.y - c), Vector2(b.x - c, b.y), Vector2(a.x + c, b.y), Vector2(a.x, b.y - c),
		Vector2(a.x, a.y + c)])


func _deco_diamond(at: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r),
		at + Vector2(-r, 0)]), color)


func _deco_box(face: Color, border: Color, radius: int) -> StyleBoxFlat:
	var id := "%s|%s|%d" % [face.to_html(), border.to_html(), radius]
	if _deco_boxes.has(id):
		return _deco_boxes[id]
	var box := StyleBoxFlat.new()
	box.bg_color = face
	box.border_color = border
	box.set_border_width_all(1 if border.a > 0.0 else 0)
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	_deco_boxes[id] = box
	return box


# -- Keycaps and mouse icons ------------------------------------------------------

## Splits "Key  Label   ·   Key  Label" into [[keys:Array, label:String], ...].
func deco_parse(spec: String) -> Array:
	var out := []
	for raw in spec.split("·", false):
		var part := String(raw).strip_edges()
		if part.is_empty():
			continue
		var split := part.find("  ")
		var keys := part if split < 0 else part.substr(0, split).strip_edges()
		var label := "" if split < 0 else part.substr(split).strip_edges()
		if split < 0 and not _deco_is_key(part):
			keys = ""
			label = part
		var list := []
		if not keys.is_empty():
			for k in keys.split(" / ", false):
				var shown := Controls.token(String(k).strip_edges())
				# A controller has one button for what the keyboard offers twice.
				if shown not in list and not (Controls.pad_active and shown in DECO_PAD_LACKS):
					list.append(shown)
			if Controls.pad_active and list.size() > 1:
				list.erase("Shift")
		out.append([list, label])
	return out


func _deco_is_key(token: String) -> bool:
	return token.length() <= 6 or token in DECO_MOUSE_TOKENS


func _deco_cap_w(key: String, px: int) -> float:
	if key in DECO_MOUSE_TOKENS:
		return 22.0 if key in ["Click", "R-Click", "M-Click"] else (28.0 if key == "Scroll" else 30.0)
	return maxf(DECO_KEY_H, _deco_key.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 14.0)


func _deco_entry_w(entry: Array, cap_px: int, label_px: int) -> float:
	var keys: Array = entry[0]
	var w := 0.0
	for i in keys.size():
		w += _deco_cap_w(String(keys[i]), cap_px)
		if i < keys.size() - 1:
			w += 14.0
	var label := String(entry[1])
	if not label.is_empty():
		if w > 0.0:
			w += 7.0
		w += _deco_body.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px).x
	return w


## One keycap: ivory face, brass skirt, midnight legend (or a drawn mouse icon).
func deco_keycap(at: Vector2, key: String, cap_px: int, glow: Color) -> float:
	var w := _deco_cap_w(key, cap_px)
	var r := Rect2(at, Vector2(w, DECO_KEY_H - 2.0))
	draw_style_box(_deco_box(DECO_CAP_SIDE, Color(0, 0, 0, 0), 4), Rect2(r.position + Vector2(0, 2), r.size))
	draw_style_box(_deco_box(DECO_CAP_FACE, Color(DECO_CAP_SIDE, 0.9), 4), r)
	if key in DECO_MOUSE_TOKENS:
		_deco_mouse(r, key, glow)
	else:
		var tw := _deco_key.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_px).x
		var base := r.position.y + r.size.y * 0.5 + float(cap_px) * 0.36
		draw_string(_deco_key, Vector2(roundf(r.position.x + (w - tw) * 0.5), roundf(base)), key,
			HORIZONTAL_ALIGNMENT_LEFT, -1, cap_px, DECO_CAP_INK)
	return w


## A small vector mouse: body, split buttons, wheel; the used part is lit.
func _deco_mouse(cap: Rect2, key: String, glow: Color) -> void:
	var ink := DECO_CAP_INK
	var lit := glow.darkened(0.35)
	var body := Rect2(Vector2(cap.position.x + cap.size.x * 0.5 - 6.0, cap.position.y + 3.0), Vector2(12.0, 16.0))
	if key in ["Mouse", "Drag"]:
		body.position.x = cap.position.x + 5.0
	elif key == "Scroll":
		body.position.x = cap.position.x + 5.0
	var top := body.position.y + 6.5
	var cx := body.position.x + body.size.x * 0.5
	if key == "Click":
		draw_rect(Rect2(body.position + Vector2(1, 1), Vector2(5, 5.5)), lit)
	elif key == "R-Click":
		draw_rect(Rect2(Vector2(cx, body.position.y + 1), Vector2(5, 5.5)), lit)
	draw_style_box(_deco_box(Color(0, 0, 0, 0), ink, 5), body)
	draw_line(Vector2(body.position.x, top), Vector2(body.end.x, top), ink, 1.0, true)
	draw_line(Vector2(cx, body.position.y), Vector2(cx, top), ink, 1.0, true)
	var wheel := Rect2(Vector2(cx - 1.5, body.position.y + 2.0), Vector2(3.0, 4.5))
	draw_rect(wheel, lit if key in ["Scroll", "M-Click"] else ink)
	if key == "Scroll":
		# Up/down chevrons beside the wheel.
		var sx := body.end.x + 2.5
		draw_colored_polygon(PackedVector2Array([Vector2(sx, body.position.y + 4), Vector2(sx + 3, body.position.y + 1), Vector2(sx + 6, body.position.y + 4)]), lit)
		draw_colored_polygon(PackedVector2Array([Vector2(sx, body.end.y - 4), Vector2(sx + 3, body.end.y - 1), Vector2(sx + 6, body.end.y - 4)]), lit)
	elif key in ["Mouse", "Drag"]:
		# Four-way motion arrows to the right of the body.
		var m := Vector2(body.end.x + 7.0, body.position.y + body.size.y * 0.5)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var tip: Vector2 = m + d * 5.5
			var side: Vector2 = Vector2(-d.y, d.x) * 2.4
			draw_colored_polygon(PackedVector2Array([tip, tip - d * 3.0 + side, tip - d * 3.0 - side]), lit)
		if key == "Drag":
			draw_rect(Rect2(Vector2(cx, body.position.y + 1), Vector2(5, 5.5)), lit)


## Draws a run of entries starting at x on a row centred at mid_y.
func _deco_row(entries: Array, x: float, mid_y: float, cap_px: int, label_px: int, glow: Color) -> void:
	var at := x
	for n in entries.size():
		var entry: Array = entries[n]
		var keys: Array = entry[0]
		for i in keys.size():
			at += deco_keycap(Vector2(at, mid_y - DECO_KEY_H * 0.5), String(keys[i]), cap_px, glow)
			if i < keys.size() - 1:
				draw_string(_deco_body, Vector2(at + 4.0, mid_y + 5.0), "/", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(DECO_IVORY, 0.7))
				at += 14.0
		var label := String(entry[1])
		if not label.is_empty():
			if not keys.is_empty():
				at += 7.0
			var base := mid_y + float(label_px) * 0.36
			draw_string_outline(_deco_body, Vector2(roundf(at), roundf(base)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px, 4, DECO_DEEP)
			draw_string(_deco_body, Vector2(roundf(at), roundf(base)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px, DECO_IVORY)
			at += _deco_body.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px).x
		if n < entries.size() - 1:
			_deco_diamond(Vector2(at + 11.0, mid_y), 2.6, Color(glow, 0.85))
			at += 22.0


func _deco_row_w(entries: Array, cap_px: int, label_px: int) -> float:
	var w := 0.0
	for n in entries.size():
		w += _deco_entry_w(entries[n], cap_px, label_px)
		if n < entries.size() - 1:
			w += 22.0
	return w


# -- Layout blocks ----------------------------------------------------------------

## Top-left venue badge: numbered brass medallion plus the game name.
## Returns the occupied rect (including the optional replay tag below).
func deco_badge(index: int, title: String, edge: Color, replay := false, replay_color := DECO_BRASS,
		max_w := 340.0) -> Rect2:
	var safe := deco_safe()
	var px := 17
	var limit := minf(max_w, safe.size.x * 0.3) - 58.0
	px = deco_fit(_deco_caps, title, px, limit, 12)
	var name_w := minf(limit, _deco_caps.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	var rect := Rect2(safe.position, Vector2(name_w + 66.0, 44.0))
	deco_plate(rect, edge)
	var medal := rect.position + Vector2(24.0, 22.0)
	_deco_diamond(medal, 15.0, edge)
	_deco_diamond(medal, 13.0, DECO_DEEP)
	deco_text(medal.x, medal.y + 5.5, "%02d" % (index + 1), _deco_read, 14, edge, 22.0, 10, 0)
	deco_text_left(Vector2(rect.position.x + 48.0, rect.position.y + 28.5), title, _deco_caps, px, DECO_IVORY, limit, 12)
	if not replay:
		return rect
	var tag := Rect2(rect.position + Vector2(0.0, rect.size.y + 6.0), Vector2(minf(rect.size.x, 150.0), 22.0))
	deco_plate(tag, replay_color, DECO_DEEP, 6.0, false)
	deco_text(tag.position.x + tag.size.x * 0.5, tag.position.y + 15.5, "OPTIONAL REPLAY", _deco_caps, 11, replay_color, tag.size.x - 12.0, 9, 0)
	return Rect2(rect.position, Vector2(rect.size.x, rect.size.y + 28.0))


## Top-right exit cluster: one plate of keycap chips, right-aligned in the safe area.
## spec uses the control-string format, e.g. "R  Retry   ·   Esc  Leave".
func deco_exits(spec: String, edge: Color) -> Rect2:
	var safe := deco_safe()
	var entries := deco_parse(spec)
	var label_px := 15
	var width := _deco_row_w(entries, 13, label_px) + 30.0
	var limit := safe.size.x * 0.3
	while width > limit and label_px > 11:
		label_px -= 1
		width = _deco_row_w(entries, 12, label_px) + 30.0
	var cap_px := 13 if label_px == 15 else 12
	width = minf(_deco_row_w(entries, cap_px, label_px) + 30.0, maxf(120.0, limit))
	var rect := Rect2(Vector2(safe.end.x - width, safe.position.y + 3.0), Vector2(width, 38.0))
	deco_plate(rect, edge)
	_deco_row(entries, rect.position.x + 15.0, rect.position.y + rect.size.y * 0.5, cap_px, label_px, edge)
	return rect


## Top-centre objective plate with a segmented progress rail and optional detail.
## left/right are the inner edges of the neighbouring plates; the header is kept
## centred on the screen and narrows (and its text shrinks) to fit between them.
func deco_header(left_edge: float, right_edge: float, title: String, segments: int, fill: float,
		fill_color: Color, detail := "", detail_color := DECO_IVORY, edge := DECO_BRASS,
		slot_color := DECO_SLOT) -> Rect2:
	var safe := deco_safe()
	var mid := size.x * 0.5
	var room := 2.0 * minf(mid - left_edge, right_edge - mid) - DECO_GAP * 2.0
	var want := maxf(_deco_read.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x,
		_deco_body.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x) + 52.0
	var width := clampf(maxf(want, 380.0), 220.0, maxf(220.0, room))
	var h := 80.0 if not detail.is_empty() else 60.0
	var rect := Rect2(Vector2(mid - width * 0.5, safe.position.y), Vector2(width, h))
	deco_plate(rect, Color(edge, 0.75), Color(DECO_INK, 0.86))
	var top := rect.position.y
	deco_text(mid, top + 26.0, title, _deco_read, 21, DECO_IVORY, width - 36.0, 12)
	var n := maxi(1, segments)
	var bar_w := minf(340.0, width - 56.0)
	var seg_w := bar_w / float(n)
	for i in n:
		var slot := Rect2(mid - bar_w * 0.5 + float(i) * seg_w, top + 37.0, seg_w - 4.0, 6.0)
		draw_rect(slot.grow(1.0), DECO_DEEP)
		draw_rect(slot, slot_color)
		var part := clampf(fill * float(n) - float(i), 0.0, 1.0)
		if part > 0.0:
			draw_rect(Rect2(slot.position, Vector2(slot.size.x * part, slot.size.y)), fill_color)
	if not detail.is_empty():
		deco_text(mid, top + 64.0, detail, _deco_body, 14, detail_color, width - 36.0, 10)
	return rect


## Bottom control strip: keycap chips with short labels, wrapping to two rows
## only when one row cannot fit the safe width even at the smallest type.
func deco_controls(spec: String, accent: Color) -> Rect2:
	var safe := deco_safe()
	var entries := deco_parse(spec)
	var label_px := 16
	var cap_px := 14
	var pad := 22.0
	var limit := safe.size.x
	var rows := [entries]
	while _deco_row_w(entries, cap_px, label_px) + pad * 2.0 > limit and label_px > 12:
		label_px -= 1
		cap_px = maxi(12, cap_px - (1 if label_px % 2 == 0 else 0))
	if _deco_row_w(entries, cap_px, label_px) + pad * 2.0 > limit and entries.size() > 1:
		var best := 1
		var best_w := INF
		for cut in range(1, entries.size()):
			var w := maxf(_deco_row_w(entries.slice(0, cut), cap_px, label_px), _deco_row_w(entries.slice(cut), cap_px, label_px))
			if w < best_w:
				best_w = w
				best = cut
		rows = [entries.slice(0, best), entries.slice(best)]
	var widest := 0.0
	for row in rows:
		widest = maxf(widest, _deco_row_w(row, cap_px, label_px))
	var width := minf(limit, maxf(300.0, widest + pad * 2.0))
	var h := 44.0 + 30.0 * float(rows.size() - 1)
	var rect := Rect2(Vector2(size.x * 0.5 - width * 0.5, safe.end.y - h), Vector2(width, h))
	deco_plate(rect, accent)
	for r in rows.size():
		var row: Array = rows[r]
		var rw := _deco_row_w(row, cap_px, label_px)
		_deco_row(row, size.x * 0.5 - rw * 0.5, rect.position.y + 22.0 + 30.0 * float(r), cap_px, label_px, accent)
	return rect


## Live status pill resting just above the control strip.
func deco_status(text: String, accent: Color, above: float, px := 20) -> Rect2:
	if text.is_empty():
		return Rect2(Vector2(size.x * 0.5, above), Vector2.ZERO)
	text = Controls.say(text)
	var safe := deco_safe()
	var limit := safe.size.x
	var fit := deco_fit(_deco_read, text, px, limit - 40.0, 13)
	var w := clampf(_deco_read.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x + 40.0, 220.0, limit)
	var rect := Rect2(Vector2(size.x * 0.5 - w * 0.5, above - 8.0 - 32.0), Vector2(w, 32.0))
	deco_plate(rect, Color(accent, 0.75), Color(DECO_INK, 0.86), 8.0, false)
	deco_text(size.x * 0.5, rect.position.y + 22.5, text, _deco_read, fit, accent, w - 30.0, 12)
	return rect


## Thin caption chip (e.g. replay honesty line) resting above a given y.
func deco_caption(text: String, color: Color, above: float) -> Rect2:
	if text.is_empty():
		return Rect2(Vector2(size.x * 0.5, above), Vector2.ZERO)
	text = Controls.say(text)
	var limit := deco_safe().size.x
	var w := clampf(_deco_body.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 30.0, 200.0, limit)
	var rect := Rect2(Vector2(size.x * 0.5 - w * 0.5, above - 6.0 - 22.0), Vector2(w, 22.0))
	deco_plate(rect, Color(DECO_BRASS_DIM, 0.6), Color(DECO_DEEP, 0.8), 6.0, false)
	deco_text(size.x * 0.5, rect.position.y + 16.0, text, _deco_body, 14, color, w - 24.0, 10, 0)
	return rect
