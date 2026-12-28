extends "res://ui/deco_scope.gd"
## Midnight Circuit instruments on CanvasLayer 11. The kart visor shares
## the Deco scopes' safe area, fonts, keycaps and accessible control strings.

const Trials = preload("res://game/scale/activities/neon/trials.gd")
const Metal = preload("res://ui/ui_theme.gd")

const CYAN := Color("5cf7ff")
const MAGENTA := Color("ff5fa8")
const GOLD := Color("ffd466")
const MINT := Color("5cffbd")
const AMBER := Color("ff9e52")
const WHITE := Color("f7f3e8")
const INK := Color("070c1cf0")
const BACKDROP := Color("070c1cd8")
const SLOT_BG := Color("253352")
const KART_KMH_SCALE := 5.0
const KART_DIAL_MAX := 240.0
const PLACE_COLORS: Array[Color] = [GOLD, Color("b9f1ff"), AMBER, DECO_CORAL]
const KART_COLORS: Array[Color] = [WHITE, CYAN, MAGENTA, GOLD, MINT, Color("b98bff")]
const PLACE_SUFFIXES: Array[String] = ["st", "nd", "rd", "th"]

const OBJECTIVES: Array[String] = [
	"Repeat 3 drum patterns: 30 s double pay, 1.5M pieces at most",
	"Race 2 laps over the arena roof",
	"Light all 5 stars and sink the Golden Star Cup",
]
const CONTROLS: Array[String] = [
	"A S D F / 1-4  Drums   ·   Space  Re-watch",
	"W / S  Drive   ·   A / D  Steer   ·   Shift / E  Drift   ·   Space  Boost",
	"A / Click  Left flipper   ·   D / R-Click  Right flipper   ·   Space / M-Click  Launch   ·   W  Nudge",
]
const WIN_LINES: Array[String] = [
	"Three patterns played!",
	"Rooftop shortcut unlocked!",
	"Golden Star captured!",
]

var _title_font: Font = Metal.font(700, false, 2)
var _readout_font: Font = Metal.font(600, true)
var _caption_font: Font = Metal.font(500)
var _game: Trials
var _replay := false
var _status := ""
var _detail := ""
var _action := ""
var _fill := 0.0
var _segments := 3
var _accent := CYAN
var _result := ""
var _anim_time := 0.0
var _streak_phase := 0.0
var _map := PackedVector2Array()
var _map_box := Rect2()


func setup(model: Trials, again: bool) -> void:
	_game = model
	_replay = again
	_deco_still = model._slow
	set_process(model.site == Trials.Site.KART and not model._slow)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()


func result(message: String) -> void:
	_result = message
	refresh()


func _process(delta: float) -> void:
	if not _game or _game.site != Trials.Site.KART or _game._slow or not is_visible_in_tree():
		return
	_anim_time += delta
	# Integrate travel so changes in speed never jump the streaks backwards.
	var me := _game.race.karts[0]
	var rate := absf(me.pace()) * 0.045 + me.surge * 1.6
	_streak_phase = fposmod(_streak_phase + delta * rate, 1.0)
	queue_redraw()


func refresh() -> void:
	if not _game:
		return
	var g := _game
	_accent = CYAN
	_action = CONTROLS[g.site]
	var reading := ""
	match g.site:
		Trials.Site.DRUMS:
			_segments = Trials.DRUM_PATTERNS.size()
			var seq: Array = g.current_pattern()
			var sub := float(g.drum_step) / maxf(1.0, float(seq.size())) if g.drum_phase == Trials.DrumPhase.PLAY else 0.0
			_fill = 1.0 if g.won else (float(g.score) + sub * 0.85) / float(_segments)
			if g.drum_phase == Trials.DrumPhase.DEMO:
				_detail = "PHRASE %d / %d   ·   WATCHING LIGHTS" % [g.drum_round + 1, _segments]
				reading = "Watch the illuminated drum sequence"
				_accent = GOLD
			elif g.drum_phase == Trials.DrumPhase.PAUSE:
				_detail = "PHRASE %d / %d   ·   GET READY" % [g.drum_round + 1, _segments]
				reading = "Preparing next pattern"
				_accent = GOLD
			else:
				_detail = "PHRASE %d / %d   ·   BEAT %d / %d" % [g.drum_round + 1, _segments, g.drum_step, seq.size()]
				reading = "Your turn   ·   Play the pads in order"
				_accent = CYAN
		Trials.Site.KART:
			var race := g.race
			_segments = race.LAPS * race.track.SECTORS
			_fill = 1.0 if g.won else float(race.sector()) / _segments
			_detail = "LAP %d / %d   ·   %s   ·   BOOST %d / %d" % [race.lap(), race.LAPS, g.place_name(race.place),
				int(race.karts[0].cells), race.CELLS]
			reading = "Get ready" if not g.started else "Lap %d of %d" % [race.lap(), race.LAPS]
			_accent = GOLD if race.karts[0].boost > 0.0 or not g.started else CYAN
		Trials.Site.PINBALL:
			_segments = 6
			var lit := g.pinball_stars_count()
			_fill = 1.0 if g.won else float(lit) / 6.0
			var cup_txt := "CUP OPEN" if g.pinball_cup_open() else "CUP SEALED"
			_detail = "STARS %d / 5   ·   BALLS %d   ·   %s" % [lit, g.balls_left, cup_txt]
			if g.ball_in_shooter:
				reading = "Hold & release Space to launch" if g.plunger_charge <= 0.0 else "Plunger %d%%   ·   Release Space" % int(g.plunger_charge * 100.0)
				_accent = GOLD
			elif g.pinball_cup_open():
				reading = "Golden Star Cup open at the top crown!"
				_accent = GOLD
			else:
				reading = "Hit bumpers & side targets to light 5 stars"
				_accent = CYAN
	if g.feedback_left > 0.0 and not g.feedback.is_empty():
		reading = g.feedback
		if g.feedback.begins_with("Wrong drum") or g.feedback.begins_with("Time") or g.feedback.begins_with("All 3"):
			_accent = AMBER
	if g.failed:
		_accent = AMBER
		_action = "R / Space  Retry   ·   Esc  Leave"
	elif g.won:
		_accent = MINT
		reading = _result if not _result.is_empty() else (("Replay complete   ·   " + WIN_LINES[g.site]) if _replay else WIN_LINES[g.site])
		_action = "E / Enter  Return"
	if _status != reading:
		_status = reading
		var mode := "Replay. " if _replay else ""
		accessibility_name = "%s%s. %s. %s. %s. %s. %sEscape to exit." % [mode, Trials.NAMES[g.site], OBJECTIVES[g.site], _detail, _status, _action, "" if g.won else "R to retry. "]
	queue_redraw()


func _draw() -> void:
	if not _game or size.x < 16.0 or size.y < 16.0:
		return
	var idx := _game.site
	if idx == Trials.Site.KART:
		_draw_kart()
		return
	var badge := deco_badge(idx, Trials.NAMES[idx].to_upper(), CYAN, _replay, MAGENTA)
	var g := _game
	var exits := deco_exits("Esc  Leave" if g.won else "H  How to   ·   R  Retry   ·   Esc  Leave", CYAN)
	var bar := MINT if g.won else (GOLD if idx == Trials.Site.PINBALL and _fill >= 5.0 / 6.0 else CYAN)
	var extras := [["pips", g.balls_left, 3, WHITE, "ball"]] if idx == Trials.Site.PINBALL else []
	var done := _segments if g.won else (g.score if idx == Trials.Site.DRUMS else g.pinball_stars_count())
	deco_progress(badge.end.x, exits.position.x, ["drum", "flag", "star"][idx], done, _segments, _fill, bar,
		Color(MINT if g.won else CYAN, 0.8), DECO_OPEN, extras)
	var strip := deco_controls(_action, _accent)
	if g.won:
		deco_won(_result, strip.position.y)
	elif g.failed:
		deco_cue([["icon", "again", AMBER, 26.0], ["key", "Space", true]], AMBER, strip.position.y)
	elif idx == Trials.Site.DRUMS:
		_cue_drums(strip.position.y)
	else:
		_cue_pinball(strip.position.y)


## An eye while the lights play, a hand when it is the player's turn.
func _cue_drums(above: float) -> void:
	var g := _game
	var verdict := 0
	if g.feedback_left > 0.0:
		verdict = -1 if g.feedback.begins_with("Wrong") else (1 if "locked" in g.feedback else 0)
	var mine: bool = g.drum_phase == Trials.DrumPhase.PLAY
	deco_cue([["icon", "hand" if mine else "eye", CYAN if mine else GOLD, 28.0],
		["pips", g.drum_step if mine else 0, g.current_pattern().size(), MINT]], CYAN if mine else GOLD, above, 260.0, verdict)


## The plunger, the stars still dark, and the way to the open cup.
func _cue_pinball(above: float) -> void:
	var g := _game
	if g.ball_in_shooter:
		deco_cue([["key", "Space", true], ["bar", g.plunger_charge, GOLD, 120.0]], GOLD, above, 260.0)
	elif g.pinball_cup_open():
		deco_cue([["icon", "ball", WHITE, 18.0], ["icon", "arrow", GOLD, 24.0], ["icon", "trophy", GOLD, 28.0]], GOLD, above, 260.0)
	else:
		deco_cue([["icon", "ball", WHITE, 18.0], ["icon", "arrow", Color(WHITE, 0.6), 20.0],
			["pips", g.pinball_stars_count(), 5, GOLD, "star"]], CYAN, above, 260.0)


# -- Rooftop Circuit ------------------------------------------------------------

func _draw_kart() -> void:
	var race := _game.race
	var me := race.karts[0]
	var safe := deco_safe()
	var kmh := roundi(absf(me.pace()) * KART_KMH_SCALE)
	var speed := clampf(kmh / KART_DIAL_MAX, 0.0, 1.0)
	var charge := clampf(me.cells / race.CELLS, 0.0, 1.0)
	var active := me.boost > 0.0
	var ready := me.cells >= 1.0
	var pulse := 0.0 if _game._slow else 0.5 + 0.5 * sin(_anim_time * (9.0 if active else 3.5))
	var nitro := MAGENTA
	if active or ready:
		nitro = GOLD.lerp(WHITE, pulse * (0.50 if active else 0.22))
	_draw_corners(Rect2(Vector2.ZERO, size), speed, active, pulse)

	# Mirror the gauges about the centreline. Captions of a running game stand in
	# the top left corner, so the tips stay below them and the lap plate.
	var radius := safe.size.y * 0.85
	var sweep := asin(maxf(0.0, safe.size.y * 0.5 - 214.0) / radius)
	var inset := 32.0 + radius * (1.0 - cos(sweep))
	_draw_gauge(Vector2(safe.position.x + 32.0 + radius, size.y * 0.5), radius, sweep, speed, true, CYAN)
	var right := Vector2(safe.end.x - 32.0 - radius, size.y * 0.5)
	_draw_gauge(right, radius, sweep, charge, false, nitro)
	if ready or active:
		var aura := (0.16 if active else 0.07) + pulse * 0.12
		draw_arc(right, radius + 12.0, -sweep, sweep, 72, Color(GOLD, aura), 12.0, true)
		draw_arc(right, radius + 12.0, -sweep, sweep, 72, nitro, 2.0, true)
	_draw_kart_header(safe, inset)

	# Leave room for the shared plates' outer strokes and side studs.
	draw_set_transform(Vector2(-6, 0))
	var exits := deco_exits("Esc  Leave" if _game.won else "H  How to   ·   R  Retry   ·   Esc  Leave", CYAN)
	draw_set_transform(Vector2(0, -2))
	var strip := deco_controls(_action, _accent)
	draw_set_transform(Vector2.ZERO)
	_draw_place(Vector2(safe.end.x - inset - 82.0, exits.end.y + 88.0))
	_draw_map(Rect2(safe.position.x + inset + 34.0, strip.position.y - 194.0, 190.0, 150.0))
	_draw_call()
	var above := strip.position.y - 18.0
	if _game.won:
		deco_won(_result, above)
	else:
		_draw_dash(above, kmh, charge, nitro)


## Three, two, one, go. Over the road, large and gone at once.
func _draw_call() -> void:
	var race := _game.race
	var words := ""
	var tint := GOLD
	if race.phase == race.Phase.GRID and race.clock > -3.0:
		words = str(ceili(-race.clock))
	elif race.phase == race.Phase.RACE and race.clock < 0.9:
		words = "GO!"
		tint = MINT
	elif race.phase == race.Phase.DONE:
		words = _game.place_name(race.place).to_upper()
		tint = PLACE_COLORS[mini(race.place, 4) - 1]
	elif race.karts[0].lost > 0.5:
		words = "WRONG WAY"
		tint = AMBER
	if words:
		deco_text(size.x * 0.5, size.y * 0.36, words, _readout_font, 110 if words.length() < 5 else 58, tint, 600.0, 40, 16)


## The whole lap from above, with every kart on it.
func _draw_map(frame: Rect2) -> void:
	var track := _game.race.track
	if _map.is_empty():
		var box := Rect2(track.points[0], Vector2.ZERO)
		for p in track.points:
			box = box.expand(p)
		_map_box = box
		for i in range(0, track.count, 6):
			_map.append(track.points[i])
		_map.append(_map[0])
	var zoom := minf(frame.size.x / _map_box.size.x, frame.size.y / _map_box.size.y)
	var home := frame.get_center() - _map_box.get_center() * zoom
	draw_set_transform(home, 0.0, Vector2(zoom, zoom))
	draw_polyline(_map, Color(BACKDROP, 0.8), 8.0 / zoom, true)
	draw_polyline(_map, Color(CYAN, 0.75), 2.5 / zoom, true)
	draw_set_transform(Vector2.ZERO)
	var gate := home + track.points[0] * zoom
	draw_line(gate - Vector2(0, 6), gate + Vector2(0, 6), WHITE, 3.0, true)
	for i in range(_game.race.karts.size() - 1, -1, -1):
		var at := home + _game.race.karts[i].pos * zoom
		draw_circle(at, 7.0 if i == 0 else 5.0, INK)
		draw_circle(at, 5.0 if i == 0 else 3.5, KART_COLORS[i])


func _draw_gauge(origin: Vector2, radius: float, sweep: float, fill: float, left: bool, light: Color) -> void:
	var axis := PI if left else 0.0
	var start := axis - sweep if left else axis + sweep
	var finish := 2.0 * axis - start
	var tint := CYAN if left else MAGENTA
	draw_arc(origin, radius, start, finish, 72, Color(BACKDROP, 0.56), 24.0, true)
	draw_arc(origin, radius + 12.0, start, finish, 72, Color(tint, 0.70), 1.5, true)
	draw_arc(origin, radius - 6.0, start, finish, 72, Color(tint, 0.52), 1.0, true)
	draw_arc(origin, radius, start, finish, 72, Color(tint, 0.24), 7.0, true)

	var ticks := 36 if left else 18
	for i in ticks + 1:
		var t := float(i) / ticks
		var radial := Vector2.from_angle(lerpf(start, finish, t))
		var major := i % 6 == 0
		var length := 16.0 if major else 7.0
		var color := light if t <= fill else Color(WHITE, 0.56)
		var at := origin + radial * (radius - 10.0)
		draw_line(at, at - radial * length, color, 2.0 if major else 1.0, true)
		if major:
			draw_line(at + radial * 25.0, at + radial * 35.0, tint, 1.5, true)

	# One stud for each full boost.
	if not left:
		for cell in 3:
			var stud := Vector2.from_angle(lerpf(start, finish, (cell + 1) / 3.0))
			_deco_diamond(origin + stud * (radius - 16.0), 5.0, GOLD if fill >= (cell + 1) / 3.0 - 0.001 else Color(GOLD, 0.4))
	if fill <= 0.0:
		return
	var stop := lerpf(start, finish, fill)
	draw_arc(origin, radius, start, stop, 64, Color(light, 0.16), 22.0, true)
	draw_arc(origin, radius, start, stop, 64, Color(light, 0.28), 12.0, true)
	var rim := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 49:
		var t := i / 48.0
		rim.append(origin + Vector2.from_angle(lerpf(start, stop, t)) * radius)
		colors.append(tint.lerp(light, t * t))
	draw_polyline_colors(rim, colors, 6.0, true)
	draw_arc(origin, radius + 2.0, start, stop, 64, Color(WHITE, 0.65), 1.0, true)
	var needle := Vector2.from_angle(stop)
	draw_line(origin + needle * (radius + 9.0), origin + needle * (radius - 10.0), WHITE, 3.0, true)


func _draw_kart_header(safe: Rect2, inset: float) -> void:
	var mid := safe.get_center().x
	var top := safe.position.y
	var bow := PackedVector2Array()
	for i in 65:
		var u := i / 32.0 - 1.0
		bow.append(Vector2(mid + u * safe.size.x * 0.30, top + 6.0 + 25.0 * (1.0 - u * u)))
	draw_polyline(bow, Color(CYAN, 0.09), 9.0, true)
	draw_polyline(bow, Color(CYAN, 0.58), 1.25, true)

	# Captions of a running game stand in the top left corner, so stay below them.
	var lap := Rect2(safe.position + Vector2(inset + 34.0, 150.0), Vector2(220, 50))
	draw_style_box(_deco_box(BACKDROP, Color(CYAN, 0.75), 25), lap)
	var at := lap.position
	draw_line(at + Vector2(100, 10), at + Vector2(100, 40), Color(CYAN, 0.36), 1.0, true)
	deco_text(at.x + 53, at.y + 17, "LAP", _title_font, 12, CYAN)
	deco_text(at.x + 53, at.y + 41, "%d/%d" % [_game.race.lap(), _game.race.LAPS], _readout_font, 24, WHITE)
	deco_text(at.x + 156, at.y + 17, "TIME", _title_font, 12, CYAN)
	deco_text(at.x + 156, at.y + 41, "%.1fs" % _game.race.time(), _readout_font, 23, WHITE, 96.0)

	var race := _game.race
	var per_lap: int = race.track.SECTORS
	var done := race.sector() - (race.lap() - 1) * per_lap
	# Before the start the key and the light it waits for, then the parts of the lap.
	var panel := Rect2(mid - 122.0, top + 1.0, 244.0, 38.0)
	draw_style_box(_deco_box(BACKDROP, Color(CYAN, 0.60), 19), panel)
	var y := panel.get_center().y
	if _replay:
		Glyph.paint(self, "again", Rect2(panel.end.x + 10.0, y - 11.0, 22.0, 22.0), MAGENTA)
	if not _game.started:
		var parts := [["key", "W", true]]
		for i in 3:
			parts.append(["icon", "ball", MINT, 18.0])
		deco_parts(parts, Vector2(mid - deco_parts_w(parts) * 0.5, y))
		return
	Glyph.paint(self, "flag" if race.lap() >= race.LAPS else "again", Rect2(panel.position.x + 20.0, y - 10.0, 20.0, 20.0), _accent)
	var step := (panel.size.x - 74.0) / per_lap
	for i in per_lap:
		var passed: bool = i < done or _game.won
		draw_style_box(_deco_box(CYAN if passed else (GOLD if i == done else SLOT_BG), Color(0, 0, 0, 0), 4),
			Rect2(panel.position.x + 54.0 + step * i, y - 4.0, step - 4.0, 8.0))


func _draw_place(at: Vector2) -> void:
	var rank := _game.race.place - 1
	var medal := PLACE_COLORS[mini(rank, 3)]
	_deco_diamond(at, 57.0, BACKDROP)
	for side: int in [-1, 1]:
		var rim := PackedVector2Array([at + Vector2(0, -57), at + Vector2(57 * side, 0), at + Vector2(0, 57)])
		var hue := CYAN if side < 0 else MAGENTA
		draw_polyline(rim, Color(hue, 0.12), 12.0, true)
		draw_polyline(rim, hue, 2.0, true)
		draw_polyline(PackedVector2Array([at + Vector2(46 * side, -20), at + Vector2(66 * side, 0),
			at + Vector2(46 * side, 20)]), Color(hue, 0.74), 1.0, true)
	deco_text(at.x - 10, at.y + 10, str(rank + 1), _readout_font, 40, medal)
	deco_text(at.x + 14, at.y - 6, PLACE_SUFFIXES[mini(rank, 3)], _readout_font, 16, medal)
	deco_text(at.x + 15, at.y + 16, "/ %d" % _game.race.karts.size(), _readout_font, 16, WHITE)


func _draw_dash(above: float, kmh: int, charge: float, nitro: Color) -> void:
	var mid := size.x * 0.5
	var base := above - 8.0
	var cap := PackedVector2Array([Vector2(mid - 72, base), Vector2(mid - 48, base - 51),
		Vector2(mid - 38, base - 56), Vector2(mid + 38, base - 56),
		Vector2(mid + 48, base - 51), Vector2(mid + 72, base)])
	draw_colored_polygon(cap, BACKDROP)
	draw_polyline(cap, Color(CYAN, 0.14), 8.0, true)
	draw_polyline(cap, CYAN, 1.5, true)
	deco_text(mid, base - 19.0, str(kmh), _readout_font, 39, CYAN, 90.0)
	deco_text(mid, base - 3.0, "KM/H", _title_font, 12, WHITE)
	var me := _game.race.karts[0]
	if me.pace() < -0.5:
		deco_text(mid - 93, base - 33, "REV", _title_font, 12, AMBER)

	# Two halves of the same meter, filling from the speed readout outward.
	var label := "%d / 3" % int(me.cells)
	if me.boost > 0.0:
		label = "ACTIVE"
	deco_text(mid - 165, base - 32, "BOOST", _title_font, 14, WHITE)
	deco_text(mid + 165, base - 32, label, _title_font, 14, nitro)
	for side: int in [-1, 1]:
		var origin := Vector2(mid + side * 72, base + 653)
		var start := -PI * 0.5
		var sweep := side * 0.237
		draw_arc(origin, 676.0, start, start + sweep, 32, Color(nitro, 0.70), 13.0, true)
		draw_arc(origin, 676.0, start, start + sweep, 32, INK, 11.0, true)
		for i in 10:
			var part := clampf(charge * 10.0 - i, 0.0, 1.0)
			if part <= 0.0:
				break
			var a := start + sweep * (i + 0.07) * 0.1
			var b := a + sweep * part * 0.086
			var hue := CYAN.lerp(MAGENTA, i / 9.0)
			if me.boost > 0.0:
				hue = hue.lerp(nitro, 0.78)
			draw_arc(origin, 676.0, a, b, 4, hue, 7.0, true)


func _draw_corners(safe: Rect2, speed: float, active: bool, pulse: float) -> void:
	var moving := not _game._slow and not _game.won and not _game.failed
	var boost := moving and active
	var flash := smoothstep(0.9, 1.6, _game.race.karts[0].boost) if boost else 0.0
	var intensity := 0.12
	if boost:
		intensity += 0.18 + 0.12 * pulse + 0.24 * flash
	for corner in 4:
		var right := corner % 2 == 1
		var bottom := corner >= 2
		var at := Vector2(safe.end.x if right else safe.position.x, safe.end.y if bottom else safe.position.y)
		var inward := Vector2(-1 if right else 1, -1 if bottom else 1)
		at += inward * 4.0
		var hue := CYAN if right == bottom else MAGENTA
		var glow := hue.lerp(GOLD, 0.45 + 0.55 * flash) if boost else hue
		var wash := PackedVector2Array([at, at + inward * Vector2(298, 0), at + inward * Vector2(0, 178)])
		draw_polygon(wash, PackedColorArray([Color(glow, intensity), Color(glow, 0.0), Color(glow, 0.0)]))
		if not moving or (speed < 0.08 and not boost):
			continue

		# Stagger rays on both edges. Fade at each phase wrap to avoid popping.
		for i in 8:
			var edge := Vector2(22 + 67 * i, 0) if i < 4 else Vector2(0, 15 + (i - 4) * 38)
			var outer := at + inward * edge
			var ray := outer.direction_to(safe.get_center())
			var phase := fposmod(_streak_phase + i * 0.383 + corner * 0.17, 1.0)
			var head := outer + ray * ((1.0 - phase) * (96.0 if boost else 52.0))
			var length := (132.0 + 50.0 * flash if boost else 16.0 + 44.0 * speed) * (1.0 - 0.13 * (i % 4))
			var tip := head + ray * length
			var width := ray.orthogonal() * (2.7 if boost else 1.25)
			var alpha := sin(PI * phase) * (0.86 if boost else speed * 0.48)
			var color := CYAN if (i + corner) % 2 == 0 else MAGENTA
			if boost and i % 3 == 0:
				color = GOLD.lerp(WHITE, flash * 0.65)
			draw_polygon(PackedVector2Array([head - width, head + width, tip]),
				PackedColorArray([Color(color, alpha), Color(color, alpha), Color(color, 0.0)]))
			draw_line(head, tip, Color(color, alpha * 0.55), 1.0, true)
