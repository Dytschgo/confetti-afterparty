extends Control
## The shared instrument frame of every minigame scope, on Afterglow glass.
##
## Every plate is laid out inside deco_safe(): a 24 px (logical) inset from all
## four viewport edges, so nothing clips at 1280x720, 1920x1080 or 2560x1080
## ultrawide (the project stretches canvas_items with aspect "expand", so the
## logical width only ever grows). Widths are measured, text shrinks to fit and
## then ellipsizes, and the control strip wraps onto two rows before it would
## overflow. Venue scopes supply copy and one accent colour; the frame, keycaps
## and drawn mouse icons stay identical across all of them.
##
## Words are for names only. How far the player is, what comes next and whether it
## worked are pictures: deco_progress(), deco_cue() and deco_won().
##
## Control strings use one readable format, shared by the drawn strip and the
## screen-reader name:  "Key  Label   ·   Key / Key  Label". Two spaces split a
## key from its label; " / " separates alternative keys. Key tokens "Click",
## "R-Click", "M-Click", "Scroll", "Mouse" and "Drag" draw as mouse icons.

const DecoMetal = preload("res://ui/ui_theme.gd")
const Controls = preload("res://game/controls.gd")
const Glyph := preload("res://ui/glyph.gd")
const Show := preload("res://ui/show.gd")

const DECO_SAFE := 24.0
const DECO_INK := Color("072830ec")
const DECO_DEEP := Color("02131af2")
const DECO_BRASS := Color("d19435")
const DECO_BRASS_DIM := Color("7a5a2b")
const DECO_IVORY := Color("fff4da")
const DECO_MINT := Color("71e7a2")
const DECO_CORAL := Color("ff8a6a")
const DECO_SLOT := Color("12404a")
## A step still open: light enough to count on dark glass.
const DECO_OPEN := Color("9fbdc64d")
const DECO_CAP_INK := Color("06242c")
const DECO_GAP := 12.0
const DECO_KEY_H := 24.0
## The empty space between two controls. No dot, no diamond.
const DECO_APART := 26.0
const DECO_PAD_LACKS := ["Scroll", "Enter", "Drag", "Right drag", "Arrows"]
const DECO_MOUSE_TOKENS := ["Click", "R-Click", "M-Click", "Scroll", "Mouse", "Drag"]

var _deco_caps: Font = DecoMetal.font(700, false, 2)
var _deco_read: Font = DecoMetal.font(600, true)
var _deco_body: Font = DecoMetal.font(500)
var _deco_key: Font = DecoMetal.font(700)
var _deco_boxes := {}
var _deco_cap := DecoMetal.A.glass("keycap")
## True for players who asked for less motion.
var _deco_still := false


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

## A glass plate: dark at the foot, a thin rim in the edge colour, and light where
## that rim catches it. `inlay` is for the main plates; small chips go without.
func deco_plate(rect: Rect2, edge: Color, fill := DECO_INK, cut := 9.0, inlay := true) -> void:
	if rect.size.x < 4.0 or rect.size.y < 4.0:
		return
	var id := "%s|%s|%.1f|%s" % [edge.to_html(), fill.to_html(), cut, inlay]
	if not _deco_boxes.has(id):
		# A blinking edge makes a new look every frame; start again at some point.
		if _deco_boxes.size() > 96:
			_deco_boxes.clear()
		var box := DecoMetal.A.glass("room_plate")
		box.top = fill.lerp(Color(DecoMetal.GRAPHITE, fill.a), 0.55)
		box.bottom = fill.lerp(Color(DecoMetal.GRAPHITE_DEEP, fill.a), 0.7)
		box.line_top = Color(edge, 0.85 * edge.a)
		box.line_bottom = Color(edge, 0.4 * edge.a)
		box.radius = cut
		if inlay:
			box.spark = edge
		_deco_boxes[id] = box
	draw_style_box(_deco_boxes[id], rect)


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
				var shown := deco_button(String(k).strip_edges())
				# A controller has one button for what the keyboard offers twice.
				if shown not in list and not (Controls.pad_active and shown in DECO_PAD_LACKS):
					list.append(shown)
			if Controls.pad_active and list.size() > 1:
				list.erase("Shift")
		out.append([list, label])
	return out


## Only the picture needs to distinguish individual stick directions.
func deco_button(key: String, directional := false) -> String:
	if not Controls.pad_active and key == "Enter":
		return Controls.label(KEY_ENTER)
	return Show.cue_key(key) if directional else Controls.token(key)


## Failed games already put retry and leave on the bottom strip.
func deco_menu(won: bool, failed: bool) -> String:
	if won:
		return "Esc  Leave"
	return "H  How to" if failed else "H  How to   ·   R  Retry   ·   Esc  Leave"


## Read the same alternatives as the two strips, skipping actions that the
## current hint already describes in full.
func deco_instructions(actions: String, menu: String, covered := []) -> String:
	var lines := PackedStringArray()
	for entry: Array in deco_parse(actions + "   ·   " + menu):
		if entry[1] in covered:
			continue
		var keys := " or ".join(entry[0])
		lines.append(entry[1] + ", " + keys if not keys.is_empty() else entry[1])
	return ". ".join(lines) + "."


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


## One keycap, as everywhere in the game, or a drawn mouse icon.
func deco_keycap(at: Vector2, key: String, cap_px: int, glow: Color) -> float:
	var w := _deco_cap_w(key, cap_px)
	var r := Rect2(at, Vector2(w, DECO_KEY_H - 2.0))
	draw_style_box(_deco_cap, r)
	if key in DECO_MOUSE_TOKENS:
		_deco_mouse(r, key, glow)
	else:
		var tw := _deco_key.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_px).x
		var base := r.position.y + r.size.y * 0.5 + float(cap_px) * 0.36
		draw_string(_deco_key, Vector2(roundf(r.position.x + (w - tw) * 0.5), roundf(base)), key,
			HORIZONTAL_ALIGNMENT_LEFT, -1, cap_px, DECO_IVORY)
	return w


## A small vector mouse: body, split buttons, wheel; the used part is lit.
func _deco_mouse(cap: Rect2, key: String, glow: Color) -> void:
	var ink := DecoMetal.STEEL_LIGHT
	var lit := glow.lightened(0.15)
	var body := Rect2(Vector2(cap.position.x + cap.size.x * 0.5 - 6.0, cap.position.y + 3.0), Vector2(12.0, 16.0))
	if key in ["Mouse", "Drag"]:
		body.position.x = cap.position.x + 5.0
	elif key == "Scroll":
		body.position.x = cap.position.x + 5.0
	var top := body.position.y + 6.5
	var cx := body.position.x + body.size.x * 0.5
	if key in ["Click", "Drag"]:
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
			at += DECO_APART


func _deco_row_w(entries: Array, cap_px: int, label_px: int) -> float:
	var w := 0.0
	for n in entries.size():
		w += _deco_entry_w(entries[n], cap_px, label_px)
		if n < entries.size() - 1:
			w += DECO_APART
	return w


# -- Layout blocks ----------------------------------------------------------------

## Top-left: the name of the game, and a round arrow when it is played again.
## The index is the game's place in its room, for scopes that want it.
func deco_badge(_index: int, title: String, edge: Color, replay := false, replay_color := DECO_BRASS,
		max_w := 340.0) -> Rect2:
	var safe := deco_safe()
	var room := 30.0 if replay else 0.0
	var limit := minf(max_w, safe.size.x * 0.3) - 40.0 - room
	var px := deco_fit(_deco_caps, title, 17, limit, 12)
	var name_w := minf(limit, _deco_caps.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	var rect := Rect2(safe.position, Vector2(name_w + 40.0 + room, 44.0))
	deco_plate(rect, edge)
	deco_text_left(Vector2(rect.position.x + 20.0, rect.position.y + 28.5), title, _deco_caps, px, DECO_IVORY, limit, 12)
	if replay:
		Glyph.paint(self, "again", Rect2(rect.end - Vector2(40.0, 33.0), Vector2(22.0, 22.0)), replay_color)
	return rect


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


## Top centre: how far the game is, as an icon, a rail and a count. What to do is
## shown by the moving pictures before the start (game_guide.gd), not written here.
## `extras` are parts of deco_parts(), such as the film or the balls left.
func deco_progress(left_edge: float, right_edge: float, icon: String, done: int, segments: int, fill: float,
		fill_color: Color, edge := DECO_BRASS, slot_color := DECO_OPEN, extras := [], at := Vector2.INF) -> Rect2:
	var mid := size.x * 0.5
	var n := maxi(1, segments)
	var room := maxf(220.0, 2.0 * minf(mid - left_edge, right_edge - mid) - DECO_GAP * 2.0)
	var extra_w := deco_parts_w(extras)
	var side := 118.0 + (extra_w + 34.0 if extra_w > 0.0 else 0.0)
	var rail_w := clampf(n * 34.0, 120.0, maxf(60.0, minf(260.0, room - side)))
	var width := rail_w + side
	var rect := Rect2(Vector2(roundf(mid - width * 0.5), deco_safe().position.y) if at == Vector2.INF else at, Vector2(width, 44.0))
	deco_plate(rect, Color(edge, 0.75), Color(DECO_INK, 0.86))
	var y := rect.position.y + 22.0
	var x := rect.position.x + 18.0
	Glyph.paint(self, icon, Rect2(Vector2(x, y - 11.0), Vector2(22.0, 22.0)), fill_color)
	x += 34.0
	var step := rail_w / n
	for i in n:
		var slot := Rect2(x + i * step, y - 4.0, step - 4.0, 8.0)
		draw_style_box(_deco_box(slot_color, Color(0, 0, 0, 0), 4), slot)
		var part := clampf(fill * n - i, 0.0, 1.0)
		if part > 0.0:
			draw_style_box(_deco_box(fill_color, Color(0, 0, 0, 0), 4), Rect2(slot.position, Vector2(maxf(8.0, slot.size.x * part), 8.0)))
	x += rail_w + 8.0
	deco_text_left(Vector2(x, y + 6.5), "%d/%d" % [done, segments], _deco_read, 18, DECO_IVORY, 60.0, 12, 0)
	if extra_w > 0.0:
		var line := rect.end.x - extra_w - 34.0
		draw_line(Vector2(line, y - 11.0), Vector2(line, y + 11.0), Color(edge, 0.4), 1.0, true)
		deco_parts(extras, Vector2(line + 16.0, y))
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


## The next step as a picture, right above the control strip. The plate keeps its
## size, whatever it shows. `verdict` 1 is a check, -1 a cross; both take the
## place of the parts for the moment they last.
func deco_cue(parts: Array, accent: Color, above: float, wide := 230.0, verdict := 0, mid := -1.0) -> Rect2:
	var rect := Rect2(Vector2(roundf((mid if mid >= 0.0 else size.x * 0.5) - wide * 0.5), above - 10.0 - 50.0), Vector2(wide, 50.0))
	if verdict:
		accent = DECO_MINT if verdict > 0 else DECO_CORAL
		parts = [["icon", "check" if verdict > 0 else "cross", accent, 28.0]]
	if parts.is_empty():
		return Rect2(Vector2(size.x * 0.5, above), Vector2.ZERO)
	deco_plate(rect, accent, Color(DECO_INK, 0.86), 12.0, verdict != 0)
	deco_parts(parts, Vector2(rect.get_center().x - deco_parts_w(parts) * 0.5, rect.get_center().y))
	return rect


const DECO_PART_GAP := 12.0

## One part of a cue:
##   ["key", "W", lit]          a key cap; a lit one goes up and down
##   ["mouse", 1, lit]          a mouse with a button, 0 for just moving it
##   ["icon", "crown", tint, side]
##   ["bar", share, tint, wide, from, to]   a meter, with a lit target from..to
##   ["pips", done, total, tint, icon]      small icons or dots, the first `done` lit
##   ["text", "12 m", tint]
##   ["draw", wide, Callable(middle)]       anything of the game's own
func deco_part_w(part: Array) -> float:
	match part[0]:
		"key":
			return maxf(30.0, _deco_key.get_string_size(deco_button(part[1], true), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 16.0)
		"mouse":
			return 24.0 if not Controls.pad_active else deco_part_w(["key", ["Mouse", "Click", "R-Click"][part[1]], false])
		"icon":
			return part[3] if part.size() > 3 else 24.0
		"bar":
			return part[3] if part.size() > 3 else 120.0
		"pips":
			return part[2] * (20.0 if part.size() > 4 else 15.0) - 3.0
		"text":
			return _deco_read.get_string_size(part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		"draw":
			return part[1]
	return 0.0


func deco_parts_w(parts: Array) -> float:
	var w := 0.0
	for part: Array in parts:
		w += deco_part_w(part) + DECO_PART_GAP
	return maxf(0.0, w - DECO_PART_GAP)


func deco_parts(parts: Array, at: Vector2) -> void:
	for part: Array in parts:
		var w := deco_part_w(part)
		var mid := Vector2(roundf(at.x + w * 0.5), at.y)
		match part[0]:
			"key":
				_deco_press(mid, deco_button(part[1], true), part[2], w)
			"mouse":
				if Controls.pad_active:
					_deco_press(mid, Controls.token(["Mouse", "Click", "R-Click"][part[1]]), part[2], w)
				else:
					Show.mouse(self, mid, part[1] if part[2] and _deco_beat() else 0, 32.0)
			"icon":
				Glyph.paint(self, part[1], Rect2(mid - Vector2(w, w) * 0.5, Vector2(w, w)), part[2])
			"bar":
				var slot := Rect2(at.x, at.y - 5.0, w, 10.0)
				draw_style_box(_deco_box(DECO_OPEN, Color(0, 0, 0, 0), 5), slot)
				if part.size() > 5:
					var goal := Rect2(at.x + w * part[4], at.y - 8.0, w * (part[5] - part[4]), 16.0)
					draw_style_box(_deco_box(Color(DECO_MINT, 0.35), DECO_MINT, 4), goal)
				var filled := w * clampf(part[1], 0.0, 1.0)
				if filled > 1.0:
					draw_style_box(_deco_box(part[2], Color(0, 0, 0, 0), 5), Rect2(slot.position, Vector2(maxf(10.0, filled), 10.0)))
			"pips":
				var step := 20.0 if part.size() > 4 else 15.0
				for i in part[2]:
					var lit: bool = i < part[1]
					var spot := Vector2(at.x + i * step + (step - 3.0) * 0.5, at.y)
					if part.size() > 4:
						Glyph.paint(self, part[4], Rect2(spot - Vector2(8.5, 8.5), Vector2(17, 17)), part[3] if lit else Color(DecoMetal.STEEL, 0.6))
					else:
						draw_circle(spot, 5.5, part[3] if lit else DECO_OPEN, true, -1.0, true)
			"text":
				var tint: Color = part[2] if part.size() > 2 else DECO_IVORY
				draw_string(_deco_read, Vector2(roundf(at.x), roundf(at.y + 6.5)), part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, tint)
			"draw":
				part[2].call(mid)
		at.x += w + DECO_PART_GAP


## The rhythm of every lit key: down for a third of a second, up for longer.
func _deco_beat() -> bool:
	return _deco_still or Time.get_ticks_msec() % 900 < 420


func _deco_press(mid: Vector2, words: String, lit: bool, wide: float) -> void:
	var down := lit and _deco_beat()
	var box := Rect2(mid - Vector2(wide, 28.0) * 0.5, Vector2(wide, 28.0))
	if down:
		box.position.y += 1.5
		draw_style_box(_deco_box(DecoMetal.TEAL, DecoMetal.TEAL_LIGHT, 7), box)
	else:
		draw_style_box(_deco_box(Color("12424b"), DecoMetal.TEAL_LIGHT if lit else Color(DecoMetal.STEEL, 0.55), 7), box)
	var w := _deco_key.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(_deco_key, Vector2(roundf(mid.x - w * 0.5), roundf(box.get_center().y + 5.8)), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			DECO_IVORY if lit else Color(DECO_IVORY, 0.45))


## A won game: a check, and what it brought as icons with their numbers.
func deco_won(result: String, above: float, mid := -1.0) -> Rect2:
	var parts := [["icon", "check", DECO_MINT, 28.0]]
	parts.append_array(deco_prizes(result))
	return deco_cue(parts, DECO_MINT, above, maxf(230.0, deco_parts_w(parts) + 52.0), 0, mid)


## The prizes in the host's result line, as parts of a cue.
static func deco_prizes(result: String) -> Array:
	const FOUND := [
		[r"\+\$\d+k", "cash", "$0"], [r"(\d+) of 3 won", "game", "$1/3"], [r"(\d+) crystals", "star", "$1"],
		["Shortcut open", "unlock", ""], ["Gold Star", "star", ""], ["double pay", "cash", "×2"], ["Sunfire fitted", "flame", ""],
		["belt clears|crane clears|tide flushes", "broom", ""], ["unlocked|ready", "gift", ""], [r"(?<!\$)\+\d+%", "bolt", "$0"],
	]
	var parts := []
	for rule: Array in FOUND:
		var hit := RegEx.create_from_string(rule[0]).search(result)
		if hit == null:
			continue
		parts.append(["icon", rule[1], DecoMetal.AMBER, 22.0])
		var said: String = rule[2]
		if said == "$0":
			said = hit.get_string()
		elif "$1" in said:
			said = said.replace("$1", hit.get_string(1))
		if said:
			parts.append(["text", said])
	return parts
