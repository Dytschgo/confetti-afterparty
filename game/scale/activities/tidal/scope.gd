extends "res://ui/deco_scope.gd"
## Tidal Observatory HUD on CanvasLayer 11. Brass-edged plates at the screen
## edges keep the playfield clear: objective and progress up top, live status
## and controls at the bottom, plus a site panel (viewfinder, shell gauge or
## wreck chart). Colours are steady; the only flash is the camera shutter,
## dimmed under reduced motion. Every plate stays inside deco_safe().

const Trials = preload("res://game/scale/activities/tidal/trials.gd")
const PHOTOS := preload("res://assets/scale/tidal-photos.png")
const Whales = preload("res://game/scale/activities/tidal/whale_gallery.gd")
const Wreck = preload("res://game/scale/activities/tidal/sunken_grand.gd")
const Metal = preload("res://ui/ui_theme.gd")

const BRASS := Color("e6c06a")
const SEA := Color("6fe0ff")
const PEARL := Color("f8f1e4")
const MINT := Color("7dffcf")
const CORAL := Color("ff8a72")
const LILAC := Color("cfa8ff")
const INK := Color("06131ff0")
const SLOT := Color("1d3b4f")
const BRASS_LOCK := Color("b8892e")

const OBJECTIVES: Array[String] = [
	"Photograph 4 sea creatures",
	"Lift the pearl into three breathing shells",
	"Recover the front desk bell and bring it to the dock",
]
const CONTROLS: Array[String] = [
	"Scroll / Q E  Zoom   ·   Click / Space  Snap   ·   WASD / Right drag  Pan",
	"A / D  Slide   ·   Q / E  Aim   ·   Click / Space  Hold to spray   ·   F  Reset shot",
	"W / S  Thrust   ·   A / D  Turn   ·   Click / Space  Claw",
]
## Top-right retry wording per site (R restarts every site).
const WIN_LINES: Array[String] = [
	"All 4 creatures photographed!",
	"Every shell holds its pearl!",
	"The Sunken Grand's bell is home!",
]

var _title_font: Font = Metal.font(700, false, 2)
var _readout_font: Font = Metal.font(600, true)
var _caption_font: Font = Metal.font(500)
var _game
var _replay := false
var _status := ""
var _detail := ""
var _action := ""
var _accent := SEA
var _result := ""
var _view := {}


func setup(model, again: bool) -> void:
	_game = model
	_replay = again
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()


## Host may replace the win banner text.
func result(message: String) -> void:
	_result = message
	refresh()


func refresh() -> void:
	if _game == null:
		return
	var g = _game
	var site: int = g.site
	_accent = SEA
	_action = CONTROLS[site]
	var reading := ""
	match site:
		Trials.Site.WHALES:
			_view = g.preview()
			var frames: int = g.film
			_detail = "PHOTOS %d / %d   ·   FILM %d   ·   ZOOM x%.1f" % [g.score, g.goal, frames, g.zoom_ratio()]
			var subject: int = _view["subject"]
			if subject >= 0:
				var stars: int = _view["stars"]
				reading = "%s   ·   %s" % [Whales.SUBJECTS[subject], String(_view["note"])]
				_accent = MINT if stars >= 3 else (BRASS if stars == 2 else PEARL)
				if not g.steady():
					reading += "   ·   steady..."
			else:
				reading = "Move the mouse or WASD to find a subject"
		Trials.Site.PEARL:
			var open: float = g.shell_open()
			_detail = "SHELL %d / %d   ·   %s   ·   PRESSURE %d%%" % [mini(g.score + 1, g.goal), g.goal, "OPEN" if open >= 0.6 else "SHUT", int(float(g.pressure) * 100.0)]
			if g.in_shell:
				reading = "Pearl home!"
				_accent = MINT
			elif g.spraying:
				reading = "Spraying   ·   ease off to let the pearl drop in"
				_accent = BRASS
			else:
				reading = ["Aim right with E, then slide under the pearl",
						"Lift past the right edge of the shelf, then aim left",
						"Ride the current over the left edge of the shelf"][g.level]
		Trials.Site.WRECK:
			var found: int = g.keys_found()
			var bell := "BELL ABOARD" if g.carrying else ("GRILLE OPEN" if g.gate_open else "GRILLE LOCKED")
			_detail = "KEYS %d / 3   ·   HULL %d / %d   ·   %s" % [found, g.hull, Wreck.HULL, bell]
			if g.carrying:
				reading = "Bring the bell back to the glowing dock"
				_accent = MINT
			elif g.gate_open:
				reading = "The front desk is open   ·   face the bell, Space or click"
				_accent = BRASS
			else:
				reading = "Find the brass keys   ·   follow the chart"
			for i in g.jelly_count():
				if g.sub.distance_to(g.jelly_pos(i)) < 3.6:
					reading = "Jellyfish nearby   ·   steer clear of the violet rings"
					_accent = LILAC
					break
	if g.feedback_left > 0.0 and String(g.feedback) != "":
		reading = g.feedback
	if g.failed:
		_accent = CORAL
		reading = "Hull breached" if site == Trials.Site.WRECK else "Out of film"
		_action = "R / Space / Click  Try again   ·   Esc  Leave"
	elif g.won:
		_accent = MINT
		reading = _result if not _result.is_empty() else (("Replay complete   ·   " + WIN_LINES[site]) if _replay else WIN_LINES[site])
		_action = "E / Enter  Return to the Observatory"
	if _status != reading:
		_status = reading
		var mode := "Replay. " if _replay else ""
		accessibility_name = "%s%s. %s. %s. %s. %s. %sEscape to exit." % [mode, Trials.NAMES[site], OBJECTIVES[site], _detail, _status, _action, "" if g.won else "R to restart. "]
	queue_redraw()


func _plate(centre: Vector2, width: float, h: float, edge: Color) -> void:
	deco_plate(Rect2(centre - Vector2(width, h) * 0.5, Vector2(width, h)), edge, INK)


func _line(at: Vector2, text: String, face: Font, px: int, color: Color) -> void:
	var half := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5
	var pt := Vector2(roundf(at.x - half), roundf(at.y))
	draw_string_outline(face, pt, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, INK)
	draw_string(face, pt, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _left(at: Vector2, text: String, face: Font, px: int, color: Color) -> void:
	draw_string_outline(face, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, INK)
	draw_string(face, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _star(centre: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI * 0.5 + float(k) * PI / 5.0
		var rr := r if k % 2 == 0 else r * 0.45
		pts.append(centre + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, color)


func _draw() -> void:
	if _game == null or size.x < 16.0 or size.y < 16.0:
		return
	var g = _game
	var site: int = g.site
	match site:
		Trials.Site.WHALES:
			_draw_viewfinder(g)
		Trials.Site.PEARL:
			_draw_pearl(g)
		Trials.Site.WRECK:
			_draw_chart(g)
	var badge := deco_badge(site, Trials.NAMES[site].to_upper(), BRASS, _replay, LILAC)
	var exits := deco_exits("Esc  Leave" if g.won else "R  Retry   ·   Esc  Leave", _accent)
	var fill: float = g.progress()
	deco_header(badge.end.x, exits.position.x, OBJECTIVES[site], g.goal, fill, MINT if g.won else BRASS,
		_detail, MINT if g.won else PEARL, BRASS, SLOT)
	var strip := deco_controls(_action, _accent)
	deco_status(_status, _accent, strip.position.y)


func _draw_viewfinder(g) -> void:
	# Clear of the captions under the name plate and of the photo list.
	var r := Rect2(size * Vector2(0.25, 0.28), size * Vector2(0.5, 0.52))
	var stars: int = _view.get("stars", 0)
	var tone := MINT if stars >= 3 else (BRASS if stars == 2 else Color(PEARL, 0.75))
	var arm := 34.0
	for corner in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var c: Vector2 = corner
		var sx := 1.0 if c.x < size.x * 0.5 else -1.0
		var sy := 1.0 if c.y < size.y * 0.5 else -1.0
		draw_line(c, c + Vector2(arm * sx, 0.0), tone, 3.0)
		draw_line(c, c + Vector2(0.0, arm * sy), tone, 3.0)
	# Rule of thirds and the centring circle the judge uses.
	var faint := Color(PEARL, 0.16)
	for k in [1.0, 2.0]:
		var fx: float = r.position.x + r.size.x * k / 3.0
		var fy: float = r.position.y + r.size.y * k / 3.0
		draw_line(Vector2(fx, r.position.y), Vector2(fx, r.end.y), faint, 1.0)
		draw_line(Vector2(r.position.x, fy), Vector2(r.end.x, fy), faint, 1.0)
	var centre := size * 0.5
	var ring := size.y * 0.5 * Whales.CENTRE
	draw_arc(centre, ring, 0.0, TAU, 48, Color(tone, 0.55), 1.5, true)
	draw_line(centre - Vector2(10.0, 0.0), centre + Vector2(10.0, 0.0), tone, 1.5)
	draw_line(centre - Vector2(0.0, 10.0), centre + Vector2(0.0, 10.0), tone, 1.5)
	# Live framing marker on the best subject.
	var subject: int = _view.get("subject", -1)
	if subject >= 0:
		var nx: float = _view["x"]
		var ny: float = _view["y"]
		var fill: float = _view["fill"]
		var spot := centre + Vector2(nx * size.x * 0.5, -ny * size.y * 0.5)
		var rad := clampf(fill * size.y * 0.5, 10.0, size.y * 0.6)
		draw_arc(spot, rad, 0.0, TAU, 40, Color(tone, 0.8), 2.0, true)
		for k in 3:
			_star(spot + Vector2((float(k) - 1.0) * 18.0, -rad - 14.0), 7.0, tone if k < stars else Color(PEARL, 0.25))
	# Zoom ladder on the right: scroll-wheel keycap, + / - ends, brass slider
	# and a magnification readout. Kept inside the safe area.
	var safe := deco_safe()
	var zx := minf(r.end.x + 30.0, safe.end.x - 26.0)
	var ztop := r.position.y + 40.0
	var zh := r.size.y - 80.0
	var zt := (Whales.WIDE - float(g.fov)) / (Whales.WIDE - Whales.TIGHT)
	deco_plate(Rect2(Vector2(zx - 22.0, ztop - 52.0), Vector2(44.0, zh + 104.0)), Color(BRASS, 0.7), Color(INK, 0.72), 8.0, false)
	if not Controls.pad_active:
		deco_keycap(Vector2(zx - 14.0, ztop - 46.0), "Scroll", 12, BRASS)
	draw_line(Vector2(zx, ztop), Vector2(zx, ztop + zh), Color(PEARL, 0.35), 2.0)
	draw_line(Vector2(zx, ztop + zh * (1.0 - zt)), Vector2(zx, ztop + zh), BRASS, 3.0)
	for k in 5:
		var tick_y := ztop + zh * float(k) / 4.0
		draw_line(Vector2(zx - 5.0, tick_y), Vector2(zx + 5.0, tick_y), Color(PEARL, 0.45), 1.0)
	var knob := Vector2(zx, ztop + zh * (1.0 - zt))
	draw_colored_polygon(PackedVector2Array([knob + Vector2(-10, 0), knob + Vector2(0, -6), knob + Vector2(10, 0), knob + Vector2(0, 6)]), BRASS)
	# Crisp drawn + (zoom in, wheel up) and - (zoom out, wheel down) marks.
	draw_line(Vector2(zx - 5.0, ztop - 14.0), Vector2(zx + 5.0, ztop - 14.0), PEARL, 2.0)
	draw_line(Vector2(zx, ztop - 19.0), Vector2(zx, ztop - 9.0), PEARL, 2.0)
	draw_line(Vector2(zx - 5.0, ztop + zh + 14.0), Vector2(zx + 5.0, ztop + zh + 14.0), PEARL, 2.0)
	deco_text(zx, ztop + zh + 42.0, "x%.1f" % g.zoom_ratio(), _readout_font, 13, BRASS, 40.0, 9, 3)
	# Field journal checklist on the left.
	var jx := safe.position.x + 4.0
	var jy := size.y * 0.32
	_plate(Vector2(jx + 82.0, jy + 52.0), 170.0, 128.0, BRASS)
	_left(Vector2(jx + 10.0, jy + 6.0), "PHOTOS", _caption_font, 13, BRASS)
	for i in Whales.SUBJECTS.size():
		var got: bool = g.captured[i]
		var row_y := jy + 30.0 + float(i) * 24.0
		draw_rect(Rect2(Vector2(jx + 12.0, row_y - 12.0), Vector2(14.0, 14.0)), MINT if got else SLOT)
		_left(Vector2(jx + 34.0, row_y), Whales.SUBJECTS[i], _caption_font, 15, MINT if got else PEARL)
	# Film counter and the last print.
	var film: int = g.film
	for k in Whales.FILM:
		var fr := Rect2(Vector2(jx + 12.0 + float(k) * 15.0, jy + 132.0), Vector2(11.0, 15.0))
		draw_rect(fr, BRASS if k < film else SLOT)
	var last: Dictionary = g.last_photo
	if not last.is_empty():
		var card := Rect2(Vector2(jx + 12.0, jy + 160.0), Vector2(140.0, 78.0))
		draw_rect(card.grow(2.0), INK)
		draw_rect(card, PEARL)
		var who: int = last["subject"]
		var area := Rect2(card.position + Vector2(8.0, 8.0), Vector2(124.0, 40.0))
		draw_rect(area, Color("1f6f8b"))
		if who >= 0:
			draw_texture_rect_region(PHOTOS, area, Rect2(256.0 * who, 36.0, 256.0, 82.6))
			draw_rect(Rect2(area.position + Vector2(0.0, 25.0), Vector2(area.size.x, 15.0)), Color(INK, 0.6))
		var label := "Open water" if who < 0 else Whales.SUBJECTS[who]
		_left(card.position + Vector2(14.0, 45.0 if who >= 0 else 34.0), label, _caption_font, 13, PEARL)
		var got_stars: int = last["stars"]
		for k in 3:
			_star(card.position + Vector2(20.0 + float(k) * 20.0, 63.0), 7.0, BRASS if k < got_stars else Color("b9b2a0"))
	var flash: float = g.flash
	if flash > 0.0:
		var strength := 0.22 if g.reduced else 0.7
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 1.0, clampf(flash / 0.35, 0.0, 1.0) * strength))


func _draw_pearl(g) -> void:
	# Shell breathing dial and pressure column on the right edge.
	var cx := deco_safe().end.x - 52.0
	var cy := size.y * 0.42
	_plate(Vector2(cx, cy + 40.0), 104.0, 210.0, BRASS)
	var open: float = g.shell_open()
	_line(Vector2(cx, cy - 46.0), "SHELL", _caption_font, 13, BRASS)
	draw_arc(Vector2(cx, cy - 6.0), 24.0, PI, TAU, 24, SLOT, 6.0, true)
	draw_arc(Vector2(cx, cy - 6.0), 24.0, PI, PI + PI * open, 24, MINT if open >= 0.6 else CORAL, 6.0, true)
	_line(Vector2(cx, cy + 16.0), "OPEN" if open >= 0.6 else "SHUT", _caption_font, 13, MINT if open >= 0.6 else CORAL)
	_line(Vector2(cx, cy + 46.0), "JET", _caption_font, 13, BRASS)
	var col := Rect2(Vector2(cx - 9.0, cy + 54.0), Vector2(18.0, 76.0))
	draw_rect(col, SLOT)
	var p: float = g.pressure
	draw_rect(Rect2(Vector2(col.position.x, col.end.y - col.size.y * p), Vector2(col.size.x, col.size.y * p)), SEA)
	for k in g.goal:
		var done: bool = k < int(g.score)
		draw_circle(Vector2(cx - 22.0 + float(k) * 22.0, cy + 132.0 + 8.0), 7.0, PEARL if done else SLOT)


func _draw_chart(g) -> void:
	# Wreck chart: the tile map with keys, bell, dock and the sub.
	var rows := Wreck.MAP.size()
	var cols: int = Wreck.MAP[0].length()
	var cell := 8.0
	var w := float(cols) * cell
	var h := float(rows) * cell
	var safe := deco_safe()
	var origin := Vector2(safe.end.x - w - 9.0, safe.position.y + 67.0)
	_plate(origin + Vector2(w * 0.5, h * 0.5 + 12.0), w + 18.0, h + 52.0, BRASS)
	_left(origin + Vector2(0.0, -2.0), "CHART", _caption_font, 12, BRASS)
	for r in rows:
		var line: String = Wreck.MAP[r]
		for c in cols:
			var open: bool = not g.solid(c, r)
			draw_rect(Rect2(origin + Vector2(float(c), float(r)) * cell + Vector2(0.0, 6.0), Vector2(cell - 1.0, cell - 1.0)), Color("2b5468") if open else Color("0b1a26"))
			if line[c] == "G" and not g.gate_open:
				draw_rect(Rect2(origin + Vector2(float(c), float(r)) * cell + Vector2(0.0, 6.0), Vector2(cell - 1.0, cell - 1.0)), BRASS_LOCK)
	# Plan point -> chart pixel; cell centres sit on integer (c, r).
	var to_chart := func(p: Vector2) -> Vector2:
		return origin + (p / Wreck.CELL + Vector2(7.0, 7.0)) * cell + Vector2((cell - 1.0) * 0.5, 6.0 + (cell - 1.0) * 0.5)
	for i in 3:
		if not g.keys[i]:
			draw_circle(to_chart.call(g.key_spot(i)), 2.6, BRASS)
	if not g.carrying and not g.won:
		draw_circle(to_chart.call(g.bell_spot()), 3.0, MINT if g.gate_open else Color(BRASS, 0.5))
	draw_arc(to_chart.call(g.dock_spot()), 4.0, 0.0, TAU, 16, MINT if g.carrying else Color(MINT, 0.4), 1.5, true)
	for i in g.jelly_count():
		var hazard: Vector2 = to_chart.call(g.jelly_pos(i))
		draw_circle(hazard, 2.4, LILAC)
		draw_arc(hazard, (Wreck.JELLY_R + Wreck.SUB_R) * cell / Wreck.CELL, 0.0, TAU, 16, LILAC, 1.0, true)
	var sub_at: Vector2 = to_chart.call(g.sub)
	var fwd: Vector2 = g.forward()
	draw_colored_polygon(PackedVector2Array([sub_at + fwd * 5.0, sub_at + Vector2(-fwd.y, fwd.x) * 3.0 - fwd * 3.0, sub_at - Vector2(-fwd.y, fwd.x) * 3.0 - fwd * 3.0]), Color("ffd24a"))
	# Hull plates under the chart.
	var hull: int = g.hull
	for k in Wreck.HULL:
		draw_rect(Rect2(origin + Vector2(float(k) * 22.0, h + 22.0), Vector2(18.0, 10.0)), Color("ffd24a") if k < hull else CORAL.darkened(0.5))
