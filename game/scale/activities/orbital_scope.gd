extends "res://ui/orrery_scope.gd"
## Ice Belt uses a visor around the flight corridor. The other instruments
## retain the shared orrery frame.

const CYAN := Color("5cf7ff")
const FROST := Color("ddfcff")
const GLASS := Color("06192bc9")
const FLIGHT_LIMIT := 62.0
const ARC_HALF := 0.51
const METER_HALF := 0.34

var _anim_time := 0.0
var _warp_phase := 0.0

func _process(delta: float) -> void:
	if not _game or _game.site != Trial.Lab.ICE or not is_visible_in_tree():
		return
	# Trial stores the arcade's reduced-motion setting in _slow.
	if _game._slow or _game.crashed:
		return
	_anim_time += delta
	# Integrate speed so changing throttle never resets a ray's position.
	_warp_phase += delta * (2.6 * _speed_fraction() + (1.8 if _game.boost_left > 0.0 else 0.0))
	queue_redraw()

func _speed_fraction() -> float:
	return clampf(_game.speed / FLIGHT_LIMIT, 0.0, 1.0)

func refresh() -> void:
	if _game.site == Trial.Lab.TWINS:
		super.refresh()
		return
	var g := _game
	if g.site == Trial.Lab.ICE:
		_fill = minf(1.0,float(g.score)/Trial.COMPLETION_GATES)
		_lit = g.next_lane() == g.lane
		_action = g.controls_prompt()
		# The launch prompt is already on the keycaps.
		_status = OBJECTIVES[Trial.Lab.ICE]
		if g.crashed:
			_status = "Run complete   ·   %d gates   ·   %.0f m/s peak" % [g.score,g.peak_speed]
		elif g.feedback_left > 0.0 and g.feedback != _action:
			_status = g.feedback
		elif g.started:
			var gap := g.next_lane() * Trial.LANE_WIDTH - g.ship_x
			var cue := "Hold course" if absf(gap) <= 1.05 else ("Move left" if gap < 0 else "Move right")
			_status = "%s   ·   Ring %d   ·   %d m" % [cue, g.scan_gate + 1, ceili(g.depth)]
		if g.won:
			_action = "Enter  Bank +%d%% speed & suction" % g.boost_percent()
	else:
		_fill = (g.score+g.exposure/Trial.EXPOSURE)/Trial.ECLIPSE_LOCKS if not g.won else 1.0
		_lit = g.locked() and g.moon.distance_to(g.sun) <= Trial.ALIGN
		var ring_name := "Outer ring" if g.active_ring == 0 else "Inner ring"
		var state := "Align %s" % ring_name
		if g.locked():
			state = "Center the moon" if not _lit else "Hold for resonance"
		_status = "%d / 3 locks   ·   %s" % [g.score,state]
		_action = g.controls_prompt() if g.has_method("controls_prompt") else "Mouse / WASD  Moon   ·   Scroll / Q E  Rotate ring"
		if g.won:
			_status = _result
			_action = "E / Enter  Return   ·   Esc  Leave"
		elif g.feedback_left > 0.0 and g.feedback != _action:
			_status = g.feedback
	accessibility_name = "%s. %s. %s. Escape to leave." % [Trial.NAMES[g.site],_status,_action]
	if g.site == Trial.Lab.ICE:
		accessibility_name += " %d gates. %d shields. %s. %s." % [g.score, g.shields, g.race_status(), _heading()]
	queue_redraw()

func _heading() -> String:
	match _game.site:
		Trial.Lab.ICE:
			return "Best  %d gates   ·   %.0f m/s" % [
				maxi(_game.best_gates,_game.score),maxf(_game.best_speed,_game.peak_speed)]
		Trial.Lab.ECLIPSE:
			return "Align three rings around the moon"
	return OBJECTIVES[_game.site]

func _marks() -> int:
	match _game.site:
		Trial.Lab.ICE:
			return Trial.COMPLETION_GATES
		Trial.Lab.ECLIPSE:
			return Trial.ECLIPSE_LOCKS
	return 2


func _draw() -> void:
	if not _game or _game.site != Trial.Lab.ICE:
		super._draw()
		return
	# Reserve room for the outermost glow as well as its centre line.
	var safe := deco_safe().grow(-7.0)
	if safe.size.x < 720.0 or safe.size.y < 480.0:
		return
	_draw_warp(safe)
	_draw_bracket(safe, true)
	_draw_bracket(safe, false)
	_draw_crest(safe)
	_draw_console(safe)


func _draw_warp(safe: Rect2) -> void:
	var centre := safe.get_center()
	var speed := _speed_fraction()
	var boost := _game.boost_left > 0.0
	var calm := _game._slow or _game.crashed or (speed == 0.0 and not boost)
	var power := 1.0 if boost else speed
	for corner in 4:
		var side := Vector2(-1 if corner % 2 == 0 else 1, -1 if corner < 2 else 1)
		var extent := safe.size * 0.5 * side
		# A stationary pair of light rails remains even in reduced motion.
		for ray: Vector2 in [Vector2(1, 0.78), Vector2(0.72, 1)]:
			var rail := extent * ray
			draw_line(centre + rail * 0.83, centre + rail, Color(CYAN, 0.28), 1.3, true)
		if calm:
			continue
		for i in (13 if boost else 8):
			# Distribute endpoints along both edges and stagger their travel.
			var fan := fposmod(i * 0.618 + corner * 0.13, 1.0) - 0.5
			var spoke := extent * Vector2(1.0 - maxf(fan, 0.0), 1.0 + minf(fan, 0.0))
			var phase := fposmod(_warp_phase * (0.85 + 0.07 * (i % 5)) + i * 0.37 + corner * 0.23, 1.0)
			var head := 0.71 + phase * 0.29
			var trail := (0.025 + power * 0.09 + (0.14 if boost else 0.0)) * (0.6 + 0.2 * (i % 3))
			var tip := centre + spoke * head
			var tail := centre + spoke * (head - trail)
			var hue := GOLD if i % 7 == 3 else (FROST if i % 3 == 0 else CYAN)
			var alpha := sqrt(power) * sin(phase * PI) * (1.0 if boost else 0.85)
			var width := 2.3 if boost and i % 3 == 0 else 1.2
			var line := PackedVector2Array([tail, tip])
			draw_polyline_colors(line, PackedColorArray([Color(hue, 0), Color(hue, alpha * 0.25)]), width * 3.5, true)
			draw_polyline_colors(line, PackedColorArray([Color(hue, 0), Color(hue, alpha)]), width, true)


func _draw_bracket(safe: Rect2, left: bool) -> void:
	var inward := 1.0 if left else -1.0
	var axis := PI if left else 0.0
	var mid := safe.get_center().y
	var edge := (safe.position.x if left else safe.end.x) + inward * 24.0
	var radius := safe.size.y * 0.78
	var pivot := Vector2(edge + inward * radius, mid)
	var start := axis - ARC_HALF
	var end_angle := axis + ARC_HALF
	draw_arc(pivot, radius - 12, start, end_angle, 80, Color(GLASS, 0.52), 36, true)
	draw_arc(pivot, radius, start, end_angle, 80, Color(CYAN, 0.15), 12, true)
	draw_arc(pivot, radius, start, end_angle, 80, CYAN, 2.6, true)
	draw_arc(pivot, radius + 6, start, end_angle, 80, Color(CYAN, 0.46), 1, true)
	for i in 61:
		var normal := Vector2.from_angle(lerpf(start, end_angle, i / 60.0))
		var major := i % 5 == 0
		var length := 21.0 if major else (10.0 if i % 2 == 0 else 6.0)
		var tick := GOLD if major else Color(CYAN, 0.67)
		var cap := i == 0 or i == 60
		draw_line(pivot + normal * (radius + (7 if cap else -6)),
			pivot + normal * (radius - 6 - length), CYAN if cap else tick, 2.0 if major else 1.0, true)
	var x := edge + inward * 83
	if left:
		var needle := Vector2.from_angle(lerpf(start, end_angle, _speed_fraction()))
		var pin := pivot + needle * radius
		draw_circle(pin, 8, Color(CYAN, 0.24), true, -1, true)
		_deco_diamond(pin, 5, FROST)
		deco_text(x, mid + 9, "%.0f m/s" % _game.speed, _readout, 29, FROST, 101)
		_draw_boost(pivot, radius - 156)
	else:
		deco_text(x, mid - 7, "x%d" % _game.score, _readout, 36, FROST, 95)
		deco_text(x, mid + 17, "BEST %d" % maxi(_game.best_gates, _game.score), _name_font, 13, GOLD, 98)
		deco_text(x, mid + 37, "%.0f m/s" % maxf(_game.best_speed, _game.peak_speed), _readout, 15, CYAN, 96)
		var step := METER_HALF * 2.0 / _marks()
		for i in _marks():
			var angle := METER_HALF - i * step
			var lit := i < _game.score
			draw_arc(pivot, radius - 156, angle - step + 0.016, angle, 14, GLASS, 10, true)
			draw_arc(pivot, radius - 156, angle - step + 0.016, angle, 14,
				GOLD if lit else Color(CYAN, 0.38), 4 if lit else 1, true)
		_draw_orbit(Vector2(x - 27, mid + 153))


func _draw_boost(pivot: Vector2, radius: float) -> void:
	var base := PI - METER_HALF
	var top := PI + METER_HALF
	var charge := clampf(_game.boost_meter, 0.0, 1.0)
	var burning := _game.boost_left > 0.0
	var pulse := 0.5 if _game._slow or _game.crashed else 0.5 + 0.5 * sin(_anim_time * 9.0)
	var plasma := CYAN.lerp(FROST, 0.55 + 0.45 * pulse) if burning else CYAN
	draw_arc(pivot, radius, base, top, 52, GLASS, 17, true)
	for offset: float in [-8.0, 8.0]:
		draw_arc(pivot, radius + offset, base, top, 52, GOLD if burning else Color(CYAN, 0.7), 1.4, true)
	if burning:
		draw_arc(pivot, radius, base, top, 52, Color(GOLD, 0.12 + pulse * 0.21), 25, true)
	if charge > 0.0:
		var tip := lerpf(base, top, charge)
		draw_arc(pivot, radius, base, tip, 52, Color(plasma, 0.22), 20, true)
		draw_arc(pivot, radius, base, tip, 52, plasma, 10, true)
		draw_arc(pivot, radius - 3, base, tip, 52, FROST, 2, true)
		draw_circle(pivot + Vector2.from_angle(tip) * radius, 5, FROST, true, -1, true)
	# Each half charge buys one launch.
	var half := pivot - Vector2(radius, 0)
	draw_line(half - Vector2(9, 0), half + Vector2(9, 0), DECO_DEEP, 2, true)
	var label := pivot + Vector2.from_angle(base) * radius + Vector2(0, 26)
	deco_text(label.x, label.y, "BOOST" if burning else "ION %d%%" % roundi(charge * 100),
		_name_font, 13, GOLD if burning else CYAN, 98)


func _draw_orbit(at: Vector2) -> void:
	var direction := Vector2(0.76, -0.65)
	draw_circle(at, 19, Color(GLASS, 0.66), true, -1, true)
	draw_arc(at, 19, 0, TAU, 48, Color(CYAN, 0.19), 7, true)
	draw_arc(at, 19, 0, TAU, 48, CYAN, 1.8, true)
	draw_line(at - direction * 29, at + direction * 29, Color(CYAN, 0.58), 1.4, true)
	draw_circle(at - direction * 19, 3, GOLD, true, -1, true)
	_deco_diamond(at, 3, FROST)
	var tip := at + direction * 30
	draw_polyline(PackedVector2Array([tip - Vector2(10, 0), tip, tip + Vector2(-2, 10)]), FROST, 2, true)


func _draw_crest(safe: Rect2) -> void:
	var x := safe.get_center().x
	var y := safe.position.y
	var glass := _deco_box(GLASS, Color(CYAN, 0.46), 16)
	var tag := "01  ICE BELT" + ("  ·  REPLAY" if _replay else "")
	var tag_width := 213.0 if _replay else 136.0
	draw_style_box(glass, Rect2(safe.position, Vector2(tag_width, 32)))
	deco_text(safe.position.x + tag_width * 0.5, y + 21, tag, _name_font, 13, CYAN, tag_width - 14, 11, 0)
	var exits := deco_parse("Esc  Leave")
	var w := _deco_row_w(exits, 13, 15)
	draw_style_box(glass, Rect2(safe.end.x - w - 24, y, w + 24, 34))
	_deco_row(exits, safe.end.x - w - 12, y + 17, 13, 15, CYAN)

	var ahead := 0
	for metres in _game.rival_distance:
		if metres > _game.distance:
			ahead += 1
	var place: String = "%s / 4" % ["1st", "2nd", "3rd", "4th"][ahead]
	# Two shallow orbital paths cradle the placement without covering the sky.
	var orbit := PackedVector2Array()
	var halo := PackedVector2Array()
	for i in 49:
		var angle := lerpf(-0.37, PI + 0.37, i / 48.0)
		orbit.append(Vector2(x + 98 * cos(angle), y + 23 + 21 * sin(angle)))
		halo.append(Vector2(x + 108 * cos(angle), y + 23 + 25 * sin(angle)))
	var pane := orbit.duplicate()
	pane.append(Vector2(x - 62, y))
	pane.append(Vector2(x + 62, y))
	draw_colored_polygon(pane, GLASS)
	draw_polyline(halo, Color(CYAN, 0.37), 1, true)
	draw_polyline(orbit, Color(CYAN, 0.16), 7, true)
	draw_polyline(orbit, CYAN, 1.5, true)
	for side: float in [-1.0, 1.0]:
		var pin := Vector2(x + side * 98, y + 23)
		_deco_diamond(pin, 3.5, FROST)
		draw_line(pin + Vector2(side * 8, 0), pin + Vector2(side * 32, -5), Color(CYAN, 0.58), 1.2, true)
	deco_text(x, y + 30, place, _name_font, 30, FROST, 152, 18, 3)

	var badge := Vector2(x, y + 66)
	draw_style_box(glass, Rect2(badge - Vector2(71, 15), Vector2(142, 30)))
	var gate := badge - Vector2(52, 0)
	draw_arc(gate, 7.0, 0, TAU, 24, GOLD, 1.8, true)
	draw_line(gate - Vector2(10, 0), gate + Vector2(10, 0), FROST, 1, true)
	deco_text(x - 23, badge.y + 6, "x%d" % _game.score, _readout, 18, FROST, 39, 11, 0)
	for i in _marks():
		var pip := badge + Vector2(6 + i * 12, 0)
		_deco_diamond(pip, 4.6, GOLD if i < _game.score else Color(CYAN, 0.62))
		if i >= _game.score:
			_deco_diamond(pip, 3.0, DECO_DEEP)


func _draw_console(safe: Rect2) -> void:
	var x := safe.get_center().x
	var row_y := safe.end.y - 19
	var entries := deco_parse(_action)
	var width := _deco_row_w(entries, 14, 16)
	var strip := Rect2(x - width * 0.5 - 20, row_y - 19, width + 40, 38)
	draw_style_box(_deco_box(GLASS, Color(CYAN, 0.43), 19), strip)
	_deco_row(entries, x - width * 0.5, row_y, 14, 16, CYAN)
	var accent := GOLD if _game.crashed or _game.boost_left > 0.0 else FROST
	deco_text(x, strip.position.y - 12, Controls.say(_status), _readout, 17, accent, safe.size.x - 180)
	for i in 3:
		_draw_shield(Vector2(x + (i - 1) * 44, strip.position.y - 55), i < _game.shields)


func _draw_shield(at: Vector2, charged: bool) -> void:
	var vertices := PackedVector2Array([
		Vector2(0, -16), Vector2(14, -11), Vector2(12, 4), Vector2(8, 11),
		Vector2(0, 17), Vector2(-8, 11), Vector2(-12, 4), Vector2(-14, -11)])
	var rim := PackedVector2Array()
	for v in vertices:
		rim.append(at + v)
	rim.append(rim[0])
	draw_polyline(rim, Color(GLASS, 0.85), 5, true)
	if not charged:
		draw_polyline(rim, Color(CYAN, 0.44), 1.6, true)
		return
	draw_polyline(rim, Color(CYAN, 0.19), 10, true)
	draw_polyline(rim, FROST, 1.7, true)
	# A raised centre and alternating light/dark planes give each crystal a bevel.
	var facets := [FROST, CYAN, Color("229ee7"), Color("1272ba"),
		Color("329dea"), Color("4be6ff"), Color("209eda"), CYAN]
	for i in vertices.size():
		var a := at + vertices[i] * 0.80
		var b := at + vertices[(i + 1) % vertices.size()] * 0.80
		draw_polygon(PackedVector2Array([at + Vector2(-2, -3), a, b]),
			PackedColorArray([FROST, facets[i], facets[i]]))
