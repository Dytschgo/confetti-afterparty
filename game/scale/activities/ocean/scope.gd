extends "res://ui/deco_scope.gd"
## The route, progress and way out stay visible throughout the attempt.
## Lighthouse Island shares the Deco safe area and keycaps with the terminal.
const Trials = preload("trials.gd")
const Metal = preload("res://ui/ui_theme.gd")
const Pictures := preload("res://ui/shows/ocean.gd")
const INK := Color("072236f5")
const STEEL := Color("48697a")
const MILK := Color("fff2d9")
const GOLD := Color("ffca69")
const GREEN := Color("75ffe1")
const CORAL := Color("ff9875")
const BRONZE := Color("784825")
const PLACE_INKS := [GOLD, Color("b9f3e7"), Color("eea272"), CORAL]
const HELM_RADIUS := 124.0
const DIAL_START := PI * 0.75
const DIAL_SWEEP := PI * 1.5
const AIM := [
	"Match six case tags to their chutes",
	"Make a shortcut with three containers",
	"Race the rival cutters to Lighthouse Island"
]
const KEYS := [
	"A / Click  Sun   ·   W / M-Click  Sail   ·   D / R-Click  Anchor",
	"WASD  Move crane   ·   Space / Click  Lower",
	"WASD / Drag  Drive   ·   Space / M-Click  Boost   ·   S / R-Click  Brake"
]
const DONE := ["All six cases dispatched", "Shortcut open", "Lighthouse Island reached"]
var _title := Metal.font(700, false, 1)
var _dial := Metal.font(650, true)
var _body := Metal.font(500)
var _game: Trials
var _replay := false
var _status := ""
var _accent := GOLD
var _action := ""
var _score := -1
var _result := ""
var _anim_time := 0.0
var _wind_phase := 0.0
var _last_knots := -1
var _race_log := ""

func result(message: String) -> void:
	_result = message
	refresh()

func setup(trial: Trials, replay: bool) -> void:
	_game = trial
	_replay = replay
	_deco_still = trial.reduced
	set_process(trial.site == Trials.Site.ISLAND)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()

func _process(delta: float) -> void:
	if not _game or _game.site != Trials.Site.ISLAND or _game.reduced or not is_visible_in_tree():
		return
	_anim_time += delta
	_wind_phase += delta * (_game.speed / Trials.CRUISE + float(_game.boost_left > 0.0))
	queue_redraw()

func refresh() -> void:
	var g := _game
	var old := _accent
	var message := ""
	_accent = GOLD
	_action = KEYS[g.site]
	if g.won:
		_accent = GREEN
		message = _result if not _result.is_empty() else (("Replay complete   ·   " + DONE[g.site]) if _replay else DONE[g.site])
		_action = "E / Enter  Return"
	elif g.feedback_left > 0.0:
		message = g.feedback
		_accent = CORAL if g.warning else GREEN
	else:
		match g.site:
			Trials.Site.DEPARTURES: message = _sorter()
			Trials.Site.FREIGHT: message = _crane()
			Trials.Site.ISLAND: message = _pilot()
	var log_changed := false
	if g.site == Trials.Site.ISLAND:
		var log_line := g.race_status() if g.won else "%s  ·  %s" % [Trials.PLACES[g.place()], g.race_gap()]
		log_changed = log_line != _race_log or (g.reduced and _last_knots != _knots())
		_race_log = log_line
		_last_knots = _knots()
	# The cue moves on its own, whether or not the words change.
	queue_redraw()
	if not log_changed and _status == message and old == _accent and _score == g.score:
		return
	_status = message
	_score = g.score
	accessibility_name = "%s. %s. %d of %d. %s. %s. %sEscape to leave." % [
		Trials.NAMES[g.site], AIM[g.site], _score, g.goal(), _status, _action, "" if g.won else "R to retry. "]
	if g.site == Trials.Site.ISLAND:
		accessibility_name += " " + _race_log

func _sorter() -> String:
	var g := _game
	var tag: String = Trials.TAGS[g.tag()]
	if g.belt == Trials.Belt.SEND:
		_accent = GREEN
		return "%s case dispatched" % tag
	if g.lever == -1:
		return "%s tag   ·   Set the lever to match" % tag
	if g.lever == g.tag():
		_accent = GREEN
		return "%s tag   ·   Lined up" % tag
	_accent = CORAL
	return "%s tag   ·   Lever set to %s" % [tag, Trials.TAGS[g.lever]]

func _crane() -> String:
	var g := _game
	if g.crane == Trials.Crane.FETCH:
		return "Picking up the next container"
	if g.crane == Trials.Crane.LOWER:
		return "Lowering onto pad %d" % (g.score + 1)
	if g.fitted():
		if g.steady():
			_accent = GREEN
			return "Aligned   ·   Space or click to lower"
		return "Release the controls   ·   Let the swing settle"
	var gap := g.pad() - g.cargo
	var guide := PackedStringArray()
	if absf(gap.x) > Trials.FIT.x:
		guide.append("%.1f m %s" % [absf(gap.x), "left" if gap.x < 0 else "right"])
	if absf(gap.y) > Trials.FIT.y:
		guide.append("%.1f m %s" % [absf(gap.y), "up" if gap.y < 0 else "down"])
	return "White dot to gold box   ·   " + "   ·   ".join(guide)

func _pilot() -> String:
	var g := _game
	if g.speed == 0.0:
		return "Hold W or drag to launch   ·   Gate centres, rings and wakes refill boost"
	if g.in_channel():
		_accent = GREEN
	return g.race_status()

func _draw() -> void:
	if not _game or size.x <= 0.0 or size.y <= 0.0:
		return
	var index := _game.site
	if index == Trials.Site.ISLAND:
		_draw_island()
		return
	var badge := deco_badge(index, Trials.NAMES[index].to_upper(), STEEL.lightened(0.35), _replay, GOLD)
	var exits := deco_exits("Esc  Leave" if _game.won else "H  How to   ·   R  Retry   ·   Esc  Leave", STEEL.lightened(0.35))
	var count := _game.goal()
	var fill := 1.0 if _game.won else float(_score) / float(maxi(1, count))
	deco_progress(badge.end.x, exits.position.x, ["case", "crate"][index], _score, count, fill, GREEN, STEEL.lightened(0.35))
	var strip := deco_controls(_action, _accent)
	if _game.won:
		deco_won(_result, strip.position.y)
	elif index == Trials.Site.DEPARTURES:
		_cue_sorter(strip.position.y)
	else:
		_cue_crane(strip.position.y)


## 1 while a success is shown, -1 while a mistake is, 0 in between.
func _verdict() -> int:
	if _game.feedback_left <= 0.0 or _game.feedback.begins_with("Ready"):
		return 0
	return -1 if _game.warning else 1


## The sign on the case and the key of its chute.
func _cue_sorter(above: float) -> void:
	var g := _game
	var tag := g.tag()
	var right := g.lever == tag or g.belt == Trials.Belt.SEND
	deco_cue([["draw", 36.0, func(at: Vector2) -> void: Pictures.emblem(self, tag, at, 17.0)],
		["icon", "arrow", Color(MILK, 0.6), 20.0], ["key", ["A", "W", "D"][tag], not right],
		["icon", "check", GREEN if right else Color(MILK, 0.15), 22.0]], GREEN if right else GOLD, above, 230.0, mini(0, _verdict()))


## The keys that bring the load over its box, the swing, and the key to lower it.
func _cue_crane(above: float) -> void:
	var g := _game
	var gap := g.pad() - g.cargo if g.crane == Trials.Crane.CARRY else Vector2.ZERO
	var side := signf(gap.x) if absf(gap.x) > Trials.FIT.x else 0.0
	var high := signf(gap.y) if absf(gap.y) > Trials.FIT.y else 0.0
	var over: bool = g.crane == Trials.Crane.CARRY and g.fitted()
	var ready: bool = over and g.steady()
	deco_cue([["key", "A", side < 0.0], ["key", "D", side > 0.0], ["key", "W", high < 0.0], ["key", "S", high > 0.0],
		["icon", "swing", GOLD if over and not ready else Color(MILK, 0.25), 26.0], ["key", "Space", ready]],
		GREEN if ready else GOLD, above, 330.0, _verdict())


func _draw_island() -> void:
	# Leave room for antialiasing and the studs beyond each plate's edge.
	var deck := deco_safe().grow(-6.0)
	var helm := deck.end - Vector2.ONE * HELM_RADIUS
	_draw_wind(deck)
	_draw_pennant(deck.position)
	_draw_gates(deck.position.y)
	var exits := deco_parse("Esc  Leave" if _game.won else "H  How to   ·   R  Retry   ·   Esc  Leave")
	var width := _deco_row_w(exits, 13, 15) + 32.0
	var pill := Rect2(deck.end.x - width, deck.position.y, width, 38.0)
	deco_plate(pill, DECO_BRASS)
	_deco_row(exits, pill.position.x + 16.0, pill.get_center().y, 13, 15, GOLD)
	_draw_orders(deck, helm.x - HELM_RADIUS - 16.0)
	if _game.clean_flash > 0.0 and not _game.reduced:
		_draw_confetti(helm)
	_draw_helm(helm)


# A clean gate throws paper out of the brass rim, clear of the racing line.
func _draw_confetti(hub: Vector2) -> void:
	var t := 1.0 - _game.clean_flash / Trials.CLEAN_TIME
	for i in 16:
		var seed := i * 2.4 + _score
		var direction := Vector2.from_angle(PI + fposmod(seed, PI))
		var at := hub + direction * (87.0 + (46.0 + 32.0 * sin(seed)) * t)
		at.y += 94.0 * t * t - 77.0 * t
		var ink: Color = [GOLD, GREEN, CORAL, MILK][i % 4]
		var tip := Vector2.from_angle(seed + 8.0 * t) * 7.0
		draw_line(at, at + tip, Color(ink, 1.0 - t * t), 3.5, true)


func _draw_orders(deck: Rect2, right: float) -> void:
	var keys := deco_parse(_action)
	var px := 16
	var room := right - deck.position.x
	while px > 12 and _deco_row_w(keys, 13, px) + 36.0 > room:
		px -= 1
	var width := _deco_row_w(keys, 13, px) + 36.0
	var mid := minf(deck.get_center().x, right - maxf(width, 230.0) * 0.5)
	var strip := Rect2(mid - width * 0.5, deck.end.y - 42.0, width, 42.0)
	deco_plate(strip, DECO_BRASS)
	_deco_row(keys, strip.position.x + 18.0, strip.get_center().y, 13, px, GOLD)
	if _game.won:
		deco_won(_result, strip.position.y, mid)
	elif _verdict() < 0:
		deco_cue([], _accent, strip.position.y, 230.0, -1, mid)
	elif _game.speed == 0.0:
		deco_cue([["key", "W", true], ["mouse", 1, true]], GOLD, strip.position.y, 230.0, 0, mid)


func _draw_pennant(origin: Vector2) -> void:
	var place := _game.place()
	var trim: Color = PLACE_INKS[place]
	var pole := origin + Vector2(7, 7)
	var foot := pole + Vector2(0, 88)
	draw_line(pole, foot, DECO_DEEP, 7.0, true)
	draw_line(pole, foot, DECO_BRASS, 4.0, true)
	draw_line(pole + Vector2.LEFT, foot + Vector2.LEFT, MILK, 1.0, true)
	draw_circle(pole, 7.0, DECO_DEEP, true, -1.0, true)
	draw_circle(pole, 5.5, DECO_BRASS, true, -1.0, true)
	draw_circle(pole - Vector2(1, 2), 2.5, MILK, true, -1.0, true)
	# Two matching curved hems, with the fly moving more than the hoist.
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var phase := 0.0 if _game.reduced else _anim_time * 2.7
	for i in 25:
		var t := i / 24.0
		var wave := -5.0 * sin(t * TAU) + 3.5 * t * sin(t * TAU - phase)
		var p := pole + Vector2(3.0 + t * 164.0, 11.0 + wave)
		top.append(p)
		bottom.append(p + Vector2.DOWN * (62.0 - t * 6.0))
	var notch := top[19] + Vector2.DOWN * 29.0
	var cloth := top.duplicate()
	cloth.append(notch)
	bottom.reverse()
	cloth.append_array(bottom)
	draw_colored_polygon(cloth, DECO_CAP_INK)
	# A narrow band of reflected light follows the fold ahead of the fork.
	var fold := top.slice(12, 18)
	fold.append_array(bottom.slice(7, 13))
	draw_colored_polygon(fold, Color(trim, 0.08))
	var fly := top.slice(17)
	fly.append(notch)
	draw_colored_polygon(fly, trim)
	fly = bottom.slice(0, 8)
	fly.append(notch)
	draw_colored_polygon(fly, trim.darkened(0.25))
	cloth.append(top[0])
	draw_polyline(cloth, DECO_DEEP, 5.0, true)
	draw_polyline(cloth, trim, 2.4, true)
	for i in top.size():
		top[i].y += 5.0
		bottom[i].y -= 5.0
	draw_polyline(top.slice(0, 18), Color(trim, 0.7), 1.2, true)
	draw_polyline(bottom.slice(7), Color(trim, 0.7), 1.2, true)
	deco_text(pole.x + 43.0, pole.y + 50.0, Trials.PLACES[place], _title, 32, trim, 64.0, 18, 2)
	deco_text(pole.x + 99.0, pole.y + 50.0, "/ 4", _dial, 25, MILK, 42.0, 16, 2)
	var plate := Rect2(foot + Vector2(5, -3), Vector2(140, 30))
	deco_plate(plate, trim, DECO_DEEP, 6.0, false)
	var reading := "%.2f s" % _game.race_time if _game.won else _game.race_gap()
	deco_text(plate.get_center().x, plate.end.y - 9.0, reading, _dial, 17, MILK, 126.0, 12, 0)
	if _replay:
		Glyph.paint(self, "again", Rect2(plate.end + Vector2(8, -26), Vector2(22, 22)), GOLD)


func _draw_gates(top: float) -> void:
	# The harbour course doubles the number of marks. Keep one flag per gate.
	var count := _game.goal()
	var spacing := minf(21.0, 450.0 / maxf(1.0, count - 1.0))
	var span := spacing * (count - 1)
	var left := size.x * 0.5 - (span + 144.0) * 0.5
	var right := size.x - left
	var frame := PackedVector2Array([Vector2(left, top), Vector2(right, top),
		Vector2(right - 17, top + 47), Vector2(right - 24, top + 52),
		Vector2(left + 24, top + 52), Vector2(left + 17, top + 47)])
	draw_colored_polygon(frame, DECO_INK)
	frame.append(frame[0])
	draw_polyline(frame, DECO_DEEP, 5.0, true)
	draw_polyline(frame, DECO_BRASS, 2.0, true)
	draw_line(Vector2(left + 9, top + 5), Vector2(right - 9, top + 5), DECO_BRASS_DIM, 1.0, true)
	var start := Vector2(left + 31, top + 35)
	draw_line(start, start + Vector2.RIGHT * span, DECO_BRASS_DIM, 2.0, true)
	if _score > 1:
		draw_line(start, start + Vector2.RIGHT * (spacing * (_score - 1)), DECO_MINT, 2.5, true)
	for i in count:
		var at := start + Vector2.RIGHT * (i * spacing)
		var flag := Color("ff7060") if i in _game.arches or i == count - 1 else GOLD
		if i < _score:
			flag = DECO_MINT
		var mast := at + Vector2.UP * 22.0
		draw_line(mast, at, DECO_IVORY, 1.2, true)
		var sail := PackedVector2Array([mast, mast + Vector2(10, 4.5), mast + Vector2(0, 9)])
		draw_colored_polygon(sail, flag)
		draw_polyline(sail, flag, 1.0, true)
		draw_circle(at, 5.0, DECO_DEEP, true, -1.0, true)
		draw_circle(at, 3.5, flag, i <= _score, -1.0 if i <= _score else 1.3, true)
		if i == _score:
			_deco_diamond(at + Vector2.DOWN * 9.5, 3.0, MILK)
	var divider := start.x + span + 19.0
	draw_line(Vector2(divider, top + 12), Vector2(divider, top + 41), DECO_BRASS_DIM, 1.2, true)
	deco_text(divider + 37.0, top + 33.0, "%d / %d" % [_score, count], _dial, 18, MILK, 66.0, 12, 0)


func _knots() -> int:
	return roundi(_game.speed * 1.45)


func _draw_helm(hub: Vector2) -> void:
	var turn := 0.0 if _game.reduced else _game.heading * 0.7
	# Recessed glass behind the turned spokes. The instruments stay upright.
	draw_circle(hub + Vector2.DOWN * 3.0, 94.0, Color(DECO_DEEP, 0.42), true, -1.0, true)
	draw_circle(hub, 90.0, Color(DECO_SLOT, 0.78), true, -1.0, true)
	draw_circle(hub, 71.0, Color(GREEN, 0.18), false, 9.0, true)
	for i in 8:
		_draw_spoke(hub, Vector2.from_angle(turn + i * TAU / 8.0))
	# Dark undercut, polished brass rim and engraved inner lip.
	draw_circle(hub, 81.0, DECO_DEEP, false, 17.0, true)
	draw_circle(hub, 81.0, BRONZE, false, 13.0, true)
	draw_circle(hub, 81.0, DECO_BRASS, false, 9.0, true)
	draw_circle(hub, 84.5, GOLD, false, 1.5, true)
	draw_circle(hub, 76.0, MILK, false, 1.0, true)
	draw_arc(hub, 82.0, PI, 1.55 * PI, 48, MILK, 2.0, true)
	for i in 8:
		var stud := hub + Vector2.from_angle(turn + i * TAU / 8.0) * 81.0
		draw_circle(stud, 3.6, BRONZE, true, -1.0, true)
		draw_circle(stud - Vector2.ONE * 0.6, 2.2, MILK, true, -1.0, true)
	_draw_boost(hub)
	draw_circle(hub, 54.0, DECO_DEEP, true, -1.0, true)
	draw_circle(hub, 51.0, DECO_BRASS, false, 3.0, true)
	draw_circle(hub, 49.0, DECO_CAP_INK, true, -1.0, true)
	draw_arc(hub, 44.0, DIAL_START, DIAL_START + DIAL_SWEEP, 96, DECO_SLOT, 5.0, true)
	var speed := clampf(_game.speed / (Trials.CRUISE * 1.46), 0.0, 1.0)
	if speed > 0.0:
		draw_arc(hub, 44.0, DIAL_START, DIAL_START + DIAL_SWEEP * speed, 96, GREEN, 4.0, true)
	for i in 25:
		var radial := Vector2.from_angle(DIAL_START + DIAL_SWEEP * i / 24.0)
		var inner := 35.0 if i % 4 == 0 else 37.5
		draw_line(hub + radial * inner, hub + radial * 39.5, DECO_BRASS, 1.2, true)
	deco_text(hub.x, hub.y + 9.0, str(_knots()), _dial, 39, MILK, 64.0, 24, 0)
	deco_text(hub.x, hub.y + 28.0, "KNOTS", _deco_caps, 12, MILK, 58.0, 10, 0)


func _draw_spoke(hub: Vector2, axis: Vector2) -> void:
	var side := axis.orthogonal()
	var end := hub + axis * 113.0
	var root := hub + axis * 49.0
	draw_line(root, end, DECO_DEEP, 11.0, true)
	draw_line(root, end, BRONZE, 8.0, true)
	draw_line(root + side, end + side, DECO_BRASS, 5.5, true)
	draw_line(root + side * 2.0, end + side * 2.0, MILK, 1.3, true)
	# Two collars and a pear-shaped handgrip beyond the rim.
	for radius: float in [58.0, 99.0]:
		var seat := hub + axis * radius
		draw_line(seat - side * 6.5, seat + side * 6.5, BRONZE, 5.0, true)
		draw_line(seat - side * 6.0, seat + side * 6.0, GOLD, 2.5, true)
	draw_circle(end, 7.3, DECO_DEEP, true, -1.0, true)
	draw_circle(end, 5.8, BRONZE, true, -1.0, true)
	draw_circle(end + side, 4.5, DECO_BRASS, true, -1.0, true)
	draw_line(end - axis * 9.0, end, DECO_BRASS, 6.0, true)
	draw_line(end - axis * 8.0 + side * 2.0, end + side * 3.0, MILK, 1.8, true)


func _draw_boost(hub: Vector2) -> void:
	var charge := clampf(_game.boost_meter, 0.0, 1.0)
	var active := _game.boost_left > 0.0
	var pulse := 0.5 if _game.reduced else 0.5 + 0.5 * sin(_anim_time * 9.0)
	var flare := GOLD.lerp(MILK, 0.2 + pulse * 0.6)
	draw_arc(hub, 92.0, DIAL_START, DIAL_START + DIAL_SWEEP, 120, DECO_DEEP, 11.0, true)
	# Steam stays visible even if the last half-charge was just spent.
	if active:
		draw_arc(hub, 92.0, DIAL_START, DIAL_START + DIAL_SWEEP, 120, Color(GOLD, 0.24 + pulse * 0.21), 15.0, true)
		draw_arc(hub, 96.0, DIAL_START, DIAL_START + DIAL_SWEEP, 120, flare, 2.0, true)
		_draw_steam(hub, flare)
	if charge > 0.0:
		var path := PackedVector2Array()
		var colors := PackedColorArray()
		var steps := maxi(2, ceili(112.0 * charge))
		for i in steps + 1:
			var t := charge * i / steps
			path.append(hub + Vector2.from_angle(DIAL_START + DIAL_SWEEP * t) * 92.0)
			colors.append(flare if active else DECO_MINT.lerp(GOLD, smoothstep(0.38, 1.0, t)))
		draw_polyline(path, Color(colors[0], 0.26), 12.0, true)
		draw_polyline_colors(path, colors, 6.5, true)
		draw_circle(path[-1], 3.3, MILK, true, -1.0, true)
	# The mark at twelve o'clock divides the two available charges.
	draw_line(hub + Vector2.UP * 88.0, hub + Vector2.UP * 96.0, DECO_DEEP, 2.0, true)


func _draw_steam(hub: Vector2, flare: Color) -> void:
	var phase := 0.0 if _game.reduced else _anim_time * 5.0
	for i in 3:
		var wisp := PackedVector2Array()
		for j in 13:
			var t := j / 12.0
			var x := 16.0 + i * 8.0 + 3.5 * sin(phase + t * TAU + i)
			wisp.append(hub + Vector2(x, -93.0 - t * (25.0 if i == 1 else 17.0)))
		draw_polyline(wisp, Color(GOLD, 0.25), 6.0, true)
		draw_polyline(wisp, flare, 2.0, true)


func _draw_wind(deck: Rect2) -> void:
	var speed := clampf(_game.speed / Trials.CRUISE, 0.0, 1.0)
	var boost := _game.boost_left > 0.0
	var calm := _game.reduced or (speed <= 0.0 and not boost)
	for corner in 4:
		var right := corner % 2 == 1
		var lower := corner >= 2
		var origin := Vector2(deck.end.x if right else deck.position.x, deck.end.y if lower else deck.position.y)
		var inward := Vector2(-1 if right else 1, -1 if lower else 1)
		# Route the gusts under the pennant and exits, and over the helm.
		var offset := 48.0 if right else (166.0 if _replay else 132.0)
		if lower:
			offset = 204.0 if right else 8.0
		origin.y += inward.y * offset
		if calm:
			var curl := PackedVector2Array()
			for i in 17:
				var t := i / 16.0
				curl.append(origin + inward * Vector2(4.0 + 70.0 * t, 4.0 + 18.0 * t + 4.0 * sin(t * TAU)))
			draw_polyline(curl, Color(DECO_BRASS, 0.85), 2.0, true)
			draw_line(curl[0] + inward * Vector2(0, 6), curl[8], Color(GREEN, 0.8), 1.4, true)
			continue
		for lane in (9 if boost else 5):
			var stagger := corner * 0.37 + lane * 0.618
			var phase := fposmod(_wind_phase * (0.8 + 0.09 * (lane % 4)) + stagger, 1.0)
			var gold := lane % 3 == 0
			var tint := GOLD if gold else GREEN
			var strength := 1.0 if boost else speed * 0.68
			var alpha := strength * sin(phase * PI)
			var length := (156.0 if boost else 42.0 + 56.0 * speed) * (1.0 - 0.1 * (lane % 4))
			var head := (1.0 - phase) * (185.0 if boost else 128.0) + 5.0
			var band := 10.0 + lane * 8.5
			var path := PackedVector2Array()
			var colors := PackedColorArray()
			for i in 17:
				var t := i / 16.0
				var x := head + length * t
				var y := band + x * 0.34 + 7.0 * sin(x * 0.042 + stagger * TAU + _anim_time * 2.0)
				path.append(origin + inward * Vector2(x, y))
				colors.append(Color(tint, alpha * (1.0 - t) * (0.55 + 0.45 * sin(PI * t))))
			var width := (3.4 if gold else 2.1) * (1.45 if boost else 1.0)
			draw_polyline(path, Color(tint, alpha * 0.11), width * 2.3, true)
			draw_polyline_colors(path, colors, width, true)
			if not gold:
				var fleck := path[0] + inward * Vector2(-3.0, 5.0)
				draw_line(fleck, fleck + inward * Vector2(5, 2), Color(Color.WHITE, alpha), 2.0, true)
				draw_circle(path[3] + inward * Vector2(2, -6), 1.5, Color(MILK, alpha), true, -1.0, true)
