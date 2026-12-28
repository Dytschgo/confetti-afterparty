extends "res://ui/orrery_scope.gd"
## The bezel uses the same logical canvas as the arcade pointer. Gameplay
## coordinates have +Y up and a fixed vertical field of view of 45 degrees.
const Ice = preload("res://game/scale/activities/orbital_mesh_ice.gd")
const Dial = preload("res://game/scale/activities/orbital_mesh_eclipse.gd")
const CYAN := Color("61eaff")
const CORAL := Color("ff826d")
const PEARL := Color("f4faff")
const GLASS := Color("081329e6")
const VIOLET := Color("ceb6ff")
const TITLES := Trial.NAMES
const GOALS := ["Shatter five gold crystals", "Snap three pairs of rings", "Fly through both beacons"]
const TINTS := [CYAN, GOLD, VIOLET]

# A release can arrive between simulation and draw. Freeze the guidance
# for this frame alongside Stage.present, which updates the 3D dots.
var _forecast := PackedVector2Array()
var _last_misses := 0
var _miss_at := -INF


func _heading() -> String:
	return GOALS[_game.site]


func _marks() -> int:
	return [Trial.COMPLETION_GATES, Trial.ECLIPSE_LOCKS * 2, 2][_game.site]


func refresh() -> void:
	var g := _game
	_action = g.controls_prompt(not Controls.pad_active)
	var count := g.score
	if _last_misses != g.misses:
		_miss_at = g.age
		_last_misses = g.misses
	match g.site:
		Trial.Lab.ICE:
			_lit = g.lane == g.next_lane() and g.ice_recover <= 0.0
			_status = _heading() if not g.started else "Fire at the gold crystal"
			if g.won:
				_status = "Keep firing for a bigger bonus"
				_action = "R-Click / E / Enter  Finish"
				if not g.crashed:
					_action = "Click / Space  Fire   ·   " + _action
			if g.crashed:
				_status = "Run complete"
		Trial.Lab.ECLIPSE:
			count = g.lock_count
			_lit = g.in_window()
			_status = "Snap now!" if _lit else "Wait for the diamond to enter the arc"
		Trial.Lab.TWINS:
			_lit = g.thrust and g.flight >= 0.0
			if not g.won and g.retry_left <= 0.0:
				_forecast = g.preview()
			_status = "Avoid the stars   ·   Reach the %s beacon" % ("upper" if g.score == 0 else "lower")
	if g.feedback_left > 0.0 and not g.crashed and not (g.site == Trial.Lab.ECLIPSE and _lit):
		_status = g.feedback
	if g.won and g.site != Trial.Lab.ICE:
		_status = "Total eclipse" if g.site == Trial.Lab.ECLIPSE else "Both beacons lit"
		if not _result.is_empty() and not _replay:
			_status = _result
		_action = "R-Click / E / Enter  Return"
	_fill = minf(1.0, float(count) / _marks())
	accessibility_name = "%s. %s. %d of %d. %s. %s. Escape to leave." % [
		TITLES[g.site], _heading(), mini(count, _marks()), _marks(), _status, _action]
	if g.site == Trial.Lab.ICE:
		accessibility_name += " %d shattered. Best %d." % [g.score, maxi(g.score, g.best_gates)]
		if g.won:
			accessibility_name += " %d shields." % g.shields
		if not g.crashed and g.ice_recover <= 0.0:
			accessibility_name += " Gold crystal on the %s." % ["left", "center", "right"][g.next_lane() + 1]
	queue_redraw()


func _unit(depth: float) -> float:
	return size.y / (2.0 * depth * tan(PI / 8.0))


func _screen(point: Vector2, unit: float) -> Vector2:
	return size * 0.5 + point * Vector2(1, -1) * unit


func _draw() -> void:
	if not _game or size.x < 16 or size.y < 16:
		return
	var safe := deco_safe()
	var accent: Color = TINTS[_game.site]
	match _game.site:
		Trial.Lab.ICE: _gallery(safe)
		Trial.Lab.ECLIPSE: _shutter()
		Trial.Lab.TWINS: _flight()
	_instrument(accent)
	deco_exits("Esc  Leave" if _game.won or _game.crashed else "H  How to   ·   Esc  Leave", accent)
	var edge := TEAL if _lit else accent
	if _game.age - _miss_at < 0.32 and not _game.crashed:
		edge = CORAL
	var above := safe.end.y
	if _game.site == Trial.Lab.ECLIPSE and not _game.won:
		# Keep the sweep unobstructed even when the hand travels through six o'clock.
		var entries := deco_parse(_action)
		var width := _deco_row_w(entries, 14, 16)
		var at := safe.position + Vector2(0, safe.size.y - 44)
		deco_plate(Rect2(at, Vector2(width + 44, 44)), edge, GLASS)
		_deco_row(entries, at.x + 22, at.y + 22, 14, 16, edge)
	else:
		above = deco_controls(_action, edge).position.y
	if _game.won:
		if _game.site == Trial.Lab.ICE:
			deco_cue([["icon", "bolt", GOLD, 24.0], ["text", "+%d%%" % _game.boost_percent()], ["key", "E", _game.crashed]], GOLD, above)
		else:
			deco_won(_result, above)
	elif _game.site == Trial.Lab.ICE and not _game.crashed and _game.score < 2:
		var way := _game.next_lane() - _game.lane
		deco_cue([["key", "A", way < 0], ["key", "D", way > 0], ["mouse", 1, _lit]], edge, above)


# Keycaps echo the current action for both held and momentary inputs.
func deco_keycap(at: Vector2, key: String, cap_px: int, glow: Color) -> float:
	var pressed := false
	if key == Controls.token("Click") or key == Controls.token("Space"):
		match _game.site:
			Trial.Lab.ICE: pressed = _game.shot_left > 0.47 and not _game.crashed
			Trial.Lab.ECLIPSE: pressed = _game.lock_pulse > 0.58 or _game.age - _miss_at < 0.14
			Trial.Lab.TWINS: pressed = _lit and _game.retry_left <= 0.0
	if pressed:
		var rect := Rect2(at, Vector2(_deco_cap_w(key, cap_px), DECO_KEY_H))
		draw_style_box(_deco_box(Color(glow, 0.23), glow, 6), rect.grow(3))
		if not _game._slow:
			at.y += 2.0
	return super.deco_keycap(at, key, cap_px, glow)


func _instrument(accent: Color) -> void:
	var badge := deco_badge(_game.site, String(TITLES[_game.site]).to_upper(), accent, _replay, accent)
	var done := roundi(_fill * _marks())
	var extras := []
	if _game.site == Trial.Lab.ICE:
		extras = [["icon", "trophy", GOLD, 20.0], ["text", str(maxi(_game.best_gates, _game.score)), GOLD]]
	deco_progress(badge.end.x, size.x, ["star", "ring", "flag"][_game.site], _game.score if _game.site == Trial.Lab.ICE and _game.won else done,
		_marks(), _fill, accent, accent, DECO_OPEN, extras, badge.position + Vector2(0, 52))


func _star(at: Vector2, radius: float, dye: Color, angle := 0.0) -> void:
	var points := PackedVector2Array()
	for i in 8:
		points.append(at + Vector2.from_angle(i * PI / 4.0 + angle) * radius * (1.0 if i % 2 == 0 else 0.28))
	draw_colored_polygon(points, dye)


func _gallery(safe: Rect2) -> void:
	var g := _game
	if g.crashed:
		_record_seal(safe.get_center() - Vector2(0, 62))
		return
	var u := _unit(-Ice.KEEL.z)
	var selected := Vector2(g.lane * Trial.LANE_WIDTH, g.ice_y)
	var at := _screen(selected, u)
	var line_y := _screen(Vector2(0, Trial.ICE_BOTTOM), u).y
	var top := _screen(Vector2(0, Trial.ICE_TOP), u).y
	var danger := g.ice_y < -0.18 or g.age - _miss_at < 0.42
	for lane in range(-1, 2):
		var x := _screen(Vector2(lane * Trial.LANE_WIDTH, 0), u).x
		var active := lane == g.lane
		var tone := CORAL if danger else CYAN
		var span := 0.98 * u
		for side: float in [-1, 1]:
			var corner := Vector2(x + side * span, line_y)
			draw_line(corner, corner - Vector2(side * span * 0.72, 0), Color(tone, 0.82 if active else 0.34), 2.0, true)
			draw_line(corner, corner - Vector2(0, 12), tone, 2.0, true)
			if active:
				draw_polyline_colors(PackedVector2Array([corner, Vector2(corner.x, top - u * 0.73)]),
					PackedColorArray([Color(tone, 0.75), Color(tone, 0.03)]), 2.0, true)
		if g.ice_recover <= 0.0 and lane != g.next_lane():
			# A closed lock identifies armour even without colour.
			var p := Vector2(x, at.y)
			draw_circle(p, 16, GLASS, true, -1, true)
			draw_arc(p - Vector2(0, 1), 5, PI, TAU, 18, PEARL, 2, true)
			draw_rect(Rect2(p - Vector2(7, 1), Vector2(14, 10)), PEARL)
			draw_circle(p + Vector2(0, 3), 2, GLASS)
	if g.ice_recover <= 0.0:
		# The lit portion shrinks to the loss line as the crystal falls.
		var ink := CORAL if danger else CYAN
		for side: float in [-1.0, 1.0]:
			var x := at.x + side * u * 0.98
			var start := Vector2(x, at.y)
			var end := Vector2(x, line_y)
			draw_line(start, end, Color(ink, 0.22), 8, true)
			draw_line(start, end, ink, 2, true)
			_deco_diamond(start, 6, GLASS)
			_deco_diamond(start, 4, PEARL)
		var focus := _screen(Vector2(g.next_lane() * Trial.LANE_WIDTH, g.ice_y), u)
		var glint := 0.0 if g._slow else sin(g.age * 6.0)
		_star(focus, u * (0.25 + glint * 0.025), Color("ffed96"))
		_star(focus, u * 0.16, Color.WHITE, PI * 0.25)
		for i in 4:
			var axis := Vector2.from_angle(i * PI * 0.5 + PI * 0.25)
			var tip := at + axis * u * 0.91
			var bracket := PackedVector2Array([tip - Vector2(axis.x * 29, 0), tip, tip - Vector2(0, axis.y * 29)])
			draw_polyline(bracket, GLASS, 7, true)
			draw_polyline(bracket, TEAL if _lit else CYAN, 3, true)
		if _lit:
			draw_arc(at, u * 0.84, 0, TAU, 96, Color(TEAL, 0.69), 2, true)
	if g.shot_left > 0.0:
		var start := _screen(g.shot_from, u)
		var impact := _screen(g.shot_at, u)
		var dye := CYAN if g.shot_hit else CORAL
		var power := g.shot_left
		if not g._slow:
			start = start.lerp(impact, smoothstep(0.73, 1.0, 1.0 - power))
		draw_line(start, impact, Color(dye, 0.18 * power), 32 * power, true)
		draw_line(start, impact, Color(dye, 0.42 * power), 16 * power, true)
		draw_line(start, impact, Color(dye, power), 9 * power, true)
		draw_line(start, impact, Color(PEARL, power), 4 * power, true)
		_burst(impact, power, GOLD if g.shot_hit else CORAL, u)
	if g.won:
		for i in 3:
			_shield(safe.end - Vector2(116 - i * 42, 28), i < g.shields)


func _record_seal(at: Vector2) -> void:
	draw_circle(at, 123, GLASS, true, -1, true)
	for radius: float in [106, 116, 123]:
		draw_arc(at, radius, 0, TAU, 112, GOLD if radius == 116 else CYAN, 2, true)
	for i in 48:
		var axis := Vector2.from_angle(i * PI / 24)
		var pin := at + axis * 116
		if i % 6 == 0:
			_deco_diamond(pin, 10, GLASS)
			_deco_diamond(pin, 7, GOLD)
			_deco_diamond(pin, 3, PEARL)
		else:
			draw_line(pin, pin - axis * 6, GOLD, 1, true)
	_star(at - Vector2(0, 72), 17, GOLD)
	deco_text(at.x, at.y + 26, str(_game.score), _readout, 64, PEARL, 175)
	deco_text(at.x, at.y + 63, "%.0f m/s" % _game.peak_speed, _readout, 18, GOLD)


func _burst(at: Vector2, power: float, color: Color, u: float) -> void:
	if power < 0.025:
		return
	var t := 1.0 - power
	if _game._slow:
		draw_arc(at, 0.46 * u, 0, TAU, 48, Color(color, power), 4, true)
		return
	draw_arc(at, u * (0.19 + t * 0.91), 0, TAU, 64, Color(color, power), 4 * power, true)
	_star(at, u * power * 0.82, Color(color, power * 0.53), PI * 0.25)
	_star(at, u * power * 0.64, Color(PEARL, sqrt(power)))
	draw_circle(at, u * power * 0.12, Color.WHITE, true, -1, true)
	for i in 20:
		var dir := Vector2.from_angle(i * 2.4)
		var p := at + dir * u * (0.15 + sqrt(t) * (0.48 + 0.20 * (i % 5))) + Vector2.DOWN * u * t * t * 0.55
		var shard := dir.rotated(5.0 * t) * (7 + i % 7) * power
		var side := shard.orthogonal() * 0.58
		draw_polygon(PackedVector2Array([p + shard * 2.0, p + side, p - shard, p - side]),
			PackedColorArray([PEARL, color, color.darkened(0.29), PEARL]))


func _shield(at: Vector2, charged: bool) -> void:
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
	draw_polyline(rim, PEARL, 1.7, true)
	# A raised centre and alternating light/dark planes give each crystal a bevel.
	var facets := [PEARL, CYAN, Color("229ee7"), Color("1272ba"),
		Color("329dea"), Color("4be6ff"), Color("209eda"), CYAN]
	for i in vertices.size():
		var a := at + vertices[i] * 0.80
		var b := at + vertices[(i + 1) % vertices.size()] * 0.80
		draw_polygon(PackedVector2Array([at + Vector2(-2, -3), a, b]),
			PackedColorArray([PEARL, facets[i], facets[i]]))


func _shutter() -> void:
	var g := _game
	if g.lock_pulse > 0.0 and not g._slow:
		# A successful shutter sends a segmented wave across the corona.
		var pulse := g.lock_pulse
		var r := _unit(7.2) * (1.53 + 0.50 * (1.0 - pulse))
		var centre := _screen(g.sun, _unit(7.2))
		for j in 24:
			var a := j * TAU / 24 + pulse * 0.09
			draw_arc(centre, r, a, a + 0.20, 9, Color(PEARL, pulse * 0.82), 5 * pulse, true)
	for i in 2:
		var u := _unit(Dial.DEPTHS[i])
		var centre := _screen(g.sun, u)
		var radius := Dial.RADII[i] * u
		var target := -g.ring_targets()[i]
		var pin := centre + Vector2.from_angle(target) * radius
		if g.ring_aligned(i) or g.won:
			draw_arc(centre, radius, 0, TAU, 144, Color(TEAL, 0.83), 3, true)
			_deco_diamond(pin, 14, GLASS)
			_deco_diamond(pin, 11, TEAL)
			_star(pin, 8, PEARL)
			if i == g.last_lock and g.lock_pulse > 0.0:
				_burst(pin, g.lock_pulse, TEAL, u * 0.68)
			continue
		if i != g.active_ring:
			continue
		var half := g.window_angle()
		var start := target - half
		var end := target + half
		var ink := PEARL if _lit else TEAL
		if g.age - _miss_at < 0.22:
			ink = CORAL
		draw_arc(centre, radius, start, end, 60, Color(TEAL, 0.19), 39, true)
		draw_arc(centre, radius, start, end, 60, GLASS, 26, true)
		draw_arc(centre, radius, start, end, 60, Color("0d7f8a") if not _lit else TEAL, 19, true)
		for side: float in [-1, 1]:
			draw_arc(centre, radius + side * 10, start, end, 60, ink, 2, true)
			var normal := Vector2.from_angle(target + side * half)
			var cap := centre + normal * radius
			draw_line(cap - normal * 20, cap + normal * 20, GLASS, 8, true)
			draw_line(cap - normal * 18, cap + normal * 18, ink, 4, true)
			_deco_diamond(cap + normal * 20, 6, ink)
		for j in range(1, 16):
			var tick := Vector2.from_angle(lerpf(start, end, j / 16.0))
			var height := 6 if j % 4 == 0 else 3
			draw_line(centre + tick * (radius - height), centre + tick * (radius + height), ink, 2, true)
		var angle := -g.ring_angles[i]
		var dir := Vector2.from_angle(angle)
		var p := centre + dir * radius
		var sweep := -g._direction()
		if not g._slow:
			for j in 12:
				var a := angle - sweep * j * 0.028
				var tail := centre + Vector2.from_angle(a) * radius
				draw_circle(tail, 8 - j * 0.52, Color(GOLD, (12 - j) * 0.061), true, -1, true)
		# Long radial tips and a dark outline keep the moving hand distinct
		# from the static enamel even when the moon passes under the track.
		var cross := dir.orthogonal()
		var diamond := PackedVector2Array([p + dir * 29, p + cross * 14, p - dir * 29, p - cross * 14, p + dir * 29])
		draw_polyline(diamond, GLASS, 7, true)
		draw_polygon(diamond.slice(0, 4), PackedColorArray([WHITE, GOLD, Color("ff7233"), WHITE]))
		draw_polyline(diamond, PEARL, 2, true)
		_deco_diamond(p, 8, GLASS)
		_deco_diamond(p, 5, TEAL if _lit else WHITE)
		if _lit:
			draw_arc(p, 33, 0, TAU, 44, TEAL, 2, true)
			# Targets sit on the flanks, so this prompt never crosses the dial.
			var cue := centre + Vector2.from_angle(target) * (Dial.RADII.x * u + 94)
			deco_parts([["mouse", 1, true]], cue - Vector2(12, 0))


func _flight() -> void:
	var g := _game
	var u := _unit(11.0)
	var p := _screen(g.comet, u)
	var gate := _screen(g.target, u)
	var home := _screen(Trial.LAUNCH, u)
	var tone := TEAL if _lit else GOLD
	# Thin striped rails mark the actual loss boundaries, not the viewport.
	for side: float in [-1, 1]:
		var y := _screen(Vector2(0, side * Trial.FLIGHT_LIMIT), u).y
		var warn := side * g.comet.y > Trial.FLIGHT_LIMIT - 0.55
		var ink := CORAL if warn else Color(VIOLET, 0.53)
		draw_line(Vector2(home.x - 52, y), Vector2(gate.x + 52, y), ink, 1.5, true)
		for j in 41:
			var tick := Vector2(lerpf(home.x - 52, gate.x + 52, j / 40.0), y)
			draw_line(tick, tick + Vector2(6, -side * (10 if j % 5 == 0 else 5)), ink, 2, true)
	for i in 2:
		var centre := _screen(Trial.STARS[i], u)
		var radius: float = (Trial.RADII[i] + 0.08) * u
		var close := p.distance_to(centre) < radius + 0.46 * u
		var ink := CORAL if close else Color(PEARL, 0.64)
		for j in 12:
			var angle := j * TAU / 12
			draw_arc(centre, radius, angle, angle + 0.39, 10, ink, 3 if close else 1.4, true)
	if g.won:
		return
	# Mark the upper and lower edges of the capture radius.
	for side: float in [-1, 1]:
		var edge := gate + Vector2(0, Trial.GATE_RADIUS * u * side)
		var tip := edge - Vector2(0.91 * u, 0)
		draw_line(tip, edge, Color(GOLD, 0.65), 2, true)
		_deco_diamond(tip, 5, GOLD)
	_star(gate, u * 0.19, GOLD)
	_star(gate, u * 0.10, PEARL, PI * 0.25)
	if g.retry_left > 0.0:
		if not g.hit:
			_burst(p, clampf(g.retry_left / 0.40, 0.0, 1.0), CORAL, u)
		return
	var waiting := g.flight < 0.0
	if waiting:
		tone = TEAL
	# Ring the forecast samples on bright backdrops, using the same integrator
	# as the three-dimensional dots. The last sample is an open sight.
	for i in _forecast.size():
		var dot := _screen(_forecast[i], u)
		var radius := u * 0.029 + 1.2
		draw_arc(dot, radius, 0, TAU, 16, GLASS, 1.7, true)
		if i == _forecast.size() - 1:
			draw_arc(dot, radius + 2.3, 0, TAU, 24, tone, 1.8, true)
	if not g._slow and not waiting:
		for i in range(4, mini(46, g.trajectory.size()), 3):
			var wake := _screen(g.trajectory[-i], u)
			var offset := sin(float(i) * 5.5 + g.flight * 0.14) * i * 0.34
			wake.y += offset
			_star(wake, 3.4 - i * 0.052, Color(tone, 1.0 - i / 48.0))
	var dir := Vector2.UP if _lit or waiting else Vector2.DOWN
	var arrow := p + dir * (0.82 if waiting else 0.46) * u
	for j in 2:
		var tip := arrow + dir * j * 8
		var mark := PackedVector2Array([tip + Vector2(-9, -dir.y * 5), tip, tip + Vector2(9, -dir.y * 5)])
		draw_polyline(mark, GLASS, 6, true)
		draw_polyline(mark, tone, 3, true)
	if waiting:
		deco_parts([["mouse", 1, true]], Vector2(p.x - 12.0, arrow.y - 40.0))
