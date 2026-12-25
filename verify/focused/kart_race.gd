extends SceneTree
## How the Rooftop Circuit drives, measured the way the player's screen shows
## it: keys go in through the arcade, the host ticks 60 times a second, and the
## camera and karts are read at each drawn frame of a slow, a usual and a fast
## screen. With --old it measures any build that has the same nodes, so the same
## limits can be tried on an older kart.
const Fixture = preload("res://verify/focused/fixture.gd")
const Arcade = preload("res://game/scale/activities/neon/arcade.gd")
const HOST := 1.0 / 60.0
const WARM := 0.35

var t := Fixture.new("kart-race")
var last_way := Vector3.ZERO


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	_run.call_deferred()


func _key(a, code: Key, on: bool) -> void:
	if on == a._down.has(code):
		return
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = on
	a.handle(e)


func _open(reduced := false) -> Arcade:
	var a := Arcade.new()
	root.add_child(a)
	a.set_process(false)
	a.setup(1, false, true, reduced)
	a.set_process(false)
	return a


func _kart(a) -> Node3D:
	return a._view._kart._kart


func _cam(a) -> Camera3D:
	return a._view.camera


func _nose(a) -> float:
	var way := -_kart(a).global_basis.z
	return atan2(-way.x, -way.z)


## The old race had a sample list, the new one a road object.
func _ahead(a, metres: float) -> Vector2:
	if "race" in a.game:
		var me = a.game.race.karts[0]
		return a.game.race.track.at(me.metres + metres)
	var g = a.game
	return g.track_points[posmod(g.kart_seg + maxi(1, roundi(metres / (g.track_length / g.track_points.size()))), g.track_points.size())]


func _follow(a) -> void:
	var here := Vector2(_kart(a).position.x, _kart(a).position.z)
	var way := -_kart(a).basis.z
	var off := Vector2(way.x, way.z).angle_to(_ahead(a, 17.0) - here)
	_key(a, KEY_D, off > 0.05)
	_key(a, KEY_A, off < -0.05)


func _step(a, seconds: float, steer := true) -> void:
	for i in roundi(seconds / HOST):
		if steer:
			_follow(a)
		a.advance(HOST)


func _launch(a, seconds := 7.0) -> void:
	_key(a, KEY_W, true)
	_step(a, seconds)


## Drawn frames against host ticks, as Godot does it: a tick runs when its time
## has come and the frame shows what the arcade makes of the time in between.
func _film(a, rate: float, seconds: float, mouse := false) -> Dictionary:
	var frame := 1.0 / rate
	var owed := 0.0
	var before: Array[Vector3] = []
	var turns: Array[float] = []
	var stands: Array[Vector2] = []
	var pitches: Array[float] = []
	var roll := 0.0
	for n in roundi(seconds * rate):
		owed += frame
		while owed >= HOST - 0.000001:
			owed -= HOST
			_follow(a)
			if mouse:
				var e := InputEventMouseMotion.new()
				e.relative = Vector2(randf_range(-90, 90), randf_range(-90, 90))
				a.handle(e)
			a.advance(HOST)
		if a.has_method("draw"):
			a.draw(owed / HOST, frame)
		var lens := _cam(a).transform
		roll = maxf(roll, absf(asin(clampf(lens.basis.x.y, -1, 1))))
		before.append(lens.origin)
		turns.append(lens.basis.get_euler().y)
		pitches.append(lens.basis.get_euler().x)
		# Where the kart stands on the picture, side to side and up and down.
		var seen := lens.affine_inverse() * _kart(a).position
		stands.append(Vector2(seen.x, seen.y) / maxf(0.1, -seen.z))
	var stalls := 0
	var uneven := 0.0
	var yaw_jerk := 0.0
	var pitch_jerk := 0.0
	var shake := 0.0
	for n in range(2, before.size()):
		var one := before[n - 1].distance_to(before[n - 2])
		var two := before[n].distance_to(before[n - 1])
		stalls += int(two < 0.2 * one or one < 0.2 * two)
		uneven = maxf(uneven, absf(two - one) / maxf(0.02, maxf(one, two)))
		yaw_jerk = maxf(yaw_jerk, absf(angle_difference(turns[n - 1], turns[n]) - angle_difference(turns[n - 2], turns[n - 1])) * rate)
		pitch_jerk = maxf(pitch_jerk, absf(pitches[n] - 2.0 * pitches[n - 1] + pitches[n - 2]) * rate)
		shake = maxf(shake, (stands[n] - 2.0 * stands[n - 1] + stands[n - 2]).length())
	return {"roll": roll, "stalls": stalls, "uneven": uneven, "yaw": yaw_jerk, "pitch": pitch_jerk, "shake": shake}


func _wobble() -> void:
	for rate: float in [40.0, 60.0, 144.0, 165.0]:
		var a := _open()
		_launch(a, 6.0)
		var film := _film(a, rate, 9.0, rate == 144.0)
		print("KART %d Hz: %s" % [rate, film])
		t.check(film.roll < 0.0005, "%d Hz: the camera never rolls (%.5f rad)" % [rate, film.roll])
		t.check(film.stalls == 0, "%d Hz: every drawn frame moves on (%d stand still or jump)" % [rate, film.stalls])
		t.check(film.uneven < 0.35, "%d Hz: even steps from frame to frame (%.2f)" % [rate, film.uneven])
		t.check(film.yaw < 0.20 and film.pitch < 0.14, "%d Hz: the view turns smoothly (yaw %.3f, pitch %.3f rad/s a frame)" % [rate, film.yaw, film.pitch])
		t.check(film.shake < 0.012, "%d Hz: the kart sits still in the picture (%.4f)" % [rate, film.shake])
		a.free()


func _straight(a) -> void:
	_launch(a, 6.0)
	_key(a, KEY_A, false)
	_key(a, KEY_D, false)
	for i in 20:
		a.advance(HOST)


func _steering() -> void:
	var a := _open()
	_straight(a)
	var speeds: Array[float] = []
	var from := _nose(a)
	var last := from
	_key(a, KEY_A, true)
	for i in 30:
		a.advance(HOST)
		speeds.append(angle_difference(last, _nose(a)) / HOST)
		last = _nose(a)
	var full := speeds[20]
	var ready := 0
	while ready < 29 and speeds[ready] < full * 0.63:
		ready += 1
	t.check(absf(speeds[0]) > 0.03, "the first tick after the key already turns the kart (%.3f rad/s)" % speeds[0])
	t.check(full > 0.7 and (ready + 1) * HOST < 0.10, "steering reaches its strength in %.0f ms (%.2f rad/s)" % [(ready + 1) * HOST * 1000, full])
	_key(a, KEY_A, false)
	for i in 8:
		a.advance(HOST)
	last = _nose(a)
	a.advance(HOST)
	t.check(absf(angle_difference(last, _nose(a))) / HOST < 0.4, "and it ends when the key does")
	a.free()


func _bends() -> void:
	var a := _open()
	_step(a, 4.0, false)
	var race = a.game.race
	var me = race.karts[0]
	var found := {}
	for speed: float in [8.0, 18.0, 30.0]:
		for slide in [false, true]:
			race.restart()
			race.phase = race.Phase.RACE
			race.clock = 5.0
			me = race.karts[0]
			for i in range(1, race.karts.size()):
				race.karts[i].pos = race.track.at(600.0 + i * 20.0)
				race.karts[i].metres = 600.0 + i * 20.0
			me.metres = 40.0
			me.pos = race.track.at(40.0, 5.0)
			me.velocity = me.forward() * speed
			me.steer = -1.0
			var way: Vector2 = me.velocity
			var run := 0.0
			var turned := 0.0
			for i in 60:
				race.drive(-1.0, 1.0 if me.pace() < speed else 0.0, slide)
				race._move(me, true)
				if i > 25:
					run += me.velocity.length() * race.TICK
					turned += absf(way.angle_to(me.velocity))
				way = me.velocity
			found[[speed, slide]] = run / maxf(0.0001, turned)
	print("KART turning circles %s" % found)
	t.check(found[[8.0, false]] < 9.0 and found[[30.0, false]] > found[[8.0, false]] * 2.0, "tight when slow, wide when fast")
	t.check(found[[30.0, true]] < found[[30.0, false]] * 0.80, "holding drift cuts the bend (%.0f m against %.0f m)" % [found[[30.0, true]], found[[30.0, false]]])
	t.check(found[[30.0, true]] < 20.0, "a drift makes the tightest hairpin at full speed")
	a.free()


func _boost() -> void:
	# The same three seconds twice, once with one press of the key.
	var way := []
	var kick := 0.0
	var view := 0.0
	for press in [false, true]:
		var a := _open()
		_straight(a)
		if a.has_method("draw"):
			a.draw(1.0, HOST)
		var from := _kart(a).position
		var before := from
		var fov := _cam(a).fov
		var usual := 0.0
		var run := 0.0
		if not press:
			_step(a, HOST, false)
		if press:
			_key(a, KEY_SPACE, true)
		for i in 180:
			_follow(a)
			a.advance(HOST)
			run += _kart(a).position.distance_to(before)
			if i == 0:
				usual = _kart(a).position.distance_to(before)
			if i == 6 and press:
				kick = _kart(a).position.distance_to(before) / HOST
			before = _kart(a).position
			if press:
				view = maxf(view, _cam(a).fov - fov)
		way.append(run)
		a.free()
	print("KART boost: %s m in 3 s, %.1f m/s after 0.1 s, view +%.1f" % [way, kick, view])
	t.check(way[1] - way[0] > 14.0, "one boost is worth %.0f m, six karts long" % (way[1] - way[0]))
	t.check(kick > 38.0, "the kick is there within a tenth of a second (%.0f m/s)" % kick)
	t.check(view > 10.0, "and the view opens (%.0f degrees)" % view)


func _contact() -> void:
	# Drive into the pack for half a lap, then look at every hit there can be.
	var a := _open()
	_key(a, KEY_W, true)
	var worst := 0.0
	var hits := 0
	for i in 60 * 24:
		_follow(a)
		a.advance(HOST)
		var me := _kart(a)
		for rival: Node3D in a._view._kart._rivals:
			if absf(rival.position.y - me.position.y) < 1.3:
				worst = maxf(worst, _inside(me, rival))
	print("KART deepest overlap on the pack drive %.3f m" % worst)
	t.check(worst < 0.06, "karts never stand inside each other (%.2f m)" % worst)
	var race = a.game.race
	# Side by side, nose to tail and across, at rising speeds.
	for angle: float in [0.0, 0.25, 0.6, 1.2]:
		for speed: float in [12.0, 30.0, 44.0]:
			race.restart()
			race.phase = race.Phase.RACE
			race.clock = 9.0
			for k in range(2, race.karts.size()):
				race.karts[k].metres = 700.0 + 30.0 * k
				race.karts[k].pos = race.track.at(race.karts[k].metres)
			var me = race.karts[0]
			var other = race.karts[1]
			other.metres = 60.0
			other.pos = race.track.at(60.0, 0.0)
			var way: Vector2 = race.track.tangent_at(60.0)
			other.velocity = way * 10.0
			me.metres = 55.0
			var aim := way.rotated(angle)
			me.pos = other.pos - aim * 4.5
			me.velocity = aim * speed
			me.yaw = atan2(-aim.x, -aim.y)
			var pushed: float = other.velocity.length()
			var deep := 0.0
			var glued := 0
			var strongest := 0.0
			for i in 90:
				race.drive(0.0, 1.0, false)
				race.advance(HOST)
				deep = maxf(deep, race.overlap(me, other).length())
				strongest = maxf(strongest, (other.velocity - way * pushed).length())
				glued = glued + 1 if me.pos.distance_to(other.pos) < 2.4 else 0
			hits += int(strongest > 1.0)
			t.check(deep < 0.03 and glued < 45, "hit at %.2f rad, %.0f m/s: no overlap (%.3f), no sticking (%d ticks)" % [angle, speed, deep, glued])
	t.check(hits == 12, "every hit moves the other kart (%d of 12)" % hits)
	a.free()


func _inside(a: Node3D, b: Node3D) -> float:
	# Two upright boxes the size of the kart's body, seen from above.
	const HALF := Vector2(1.0, 1.38)
	var gap := Vector2(b.position.x - a.position.x, b.position.z - a.position.z)
	var least := INF
	var size := a.basis.x.length()
	var half := HALF if size < 1.05 and "race" in a.get_parent()._stage._trial else HALF * size / 1.2
	var sides: Array[Vector2] = []
	for node: Node3D in [a, b]:
		for axis: Vector3 in [node.basis.x, node.basis.z]:
			sides.append(Vector2(axis.x, axis.z).normalized())
	for axis in sides:
		var reach := (absf(axis.dot(sides[0])) + absf(axis.dot(sides[2]))) * half.x + (absf(axis.dot(sides[1])) + absf(axis.dot(sides[3]))) * half.y
		least = minf(least, reach - absf(gap.dot(axis)))
	return maxf(0.0, least)


func _walls() -> void:
	var a := _open()
	var race = a.game.race
	var out := 0.0
	var stuck := 0
	var flips := 0
	for metres: float in [40.0, 350.0, 560.0, 1330.0]:
		for side: float in [-1.0, 1.0]:
			for angle: float in [0.15, 0.5, 1.0, 1.5]:
				race.restart()
				race.phase = race.Phase.RACE
				race.clock = 9.0
				var me = race.karts[0]
				for k in range(1, race.karts.size()):
					race.karts[k].metres = fposmod(metres + 500.0 + 20.0 * k, race.track.length)
					race.karts[k].pos = race.track.at(race.karts[k].metres)
				me.metres = metres
				me.pos = race.track.at(metres, side * 4.0)
				var way: Vector2 = race.track.tangent_at(metres).rotated(side * angle)
				me.velocity = way * 34.0
				me.yaw = atan2(-way.x, -way.y)
				me.height = race.track.height_at(metres, side * 4.0)
				var from: float = me.travel
				var last := 0.0
				for i in 150:
					# Hold the wheel into the rail, then let go.
					race.drive(side if i < 50 else 0.0, 1.0, false)
					race.advance(HOST)
					out = maxf(out, absf(me.side) - race.track.width_at(me.metres) + 1.0)
					if i > 20 and i < 50:
						flips += int(signf(me.turn) != signf(last) and absf(me.turn - last) > 0.35)
					last = me.turn
				if me.travel - from < 25.0:
					stuck += 1
					print("KART held at %.0f m, side %.0f, %.2f rad: %.1f m" % [metres, side, angle, me.travel - from])
	t.check(out <= 0.02, "no kart leaves the road (%.2f m)" % out)
	t.check(stuck == 0, "no wall holds a kart (%d of 32)" % stuck)
	t.check(flips == 0, "and none makes it shiver (%d)" % flips)
	# Steering away from a rail works at once.
	race.restart()
	race.phase = race.Phase.RACE
	var me = race.karts[0]
	me.metres = 60.0
	me.pos = race.track.at(60.0, race.track.width_at(60.0) - 1.1)
	me.velocity = me.forward() * 28.0
	for i in 30:
		race.drive(-1.0, 1.0, false)
		race.advance(HOST)
	t.check(race.track.width_at(me.metres) - me.side > 3.5, "half a second of steering leaves the rail %.1f m behind" % (race.track.width_at(me.metres) - me.side))
	a.free()


func _race() -> void:
	# Three drivers: one drifts and boosts, one only drives, one is clumsy.
	var places := []
	var moods := []
	for style in 3:
		var a := _open()
		var race = a.game.race
		var changes := 0
		var place: int = race.place
		var slips := 0
		var close := 0
		var ticks := 0
		while not a.game.won and ticks < 60 * 170:
			ticks += 1
			var me = race.karts[0]
			_key(a, KEY_W, style < 2 or ticks % 4 != 0)
			if ticks % 6 == 0:
				var ahead: float = me.metres + 6.0 + maxf(4.0, me.pace()) * 0.55
				var off: float = me.forward().angle_to(race.track.at(ahead, race.track.line_at(ahead) * 0.8) - me.pos)
				_key(a, KEY_D, off > 0.05)
				_key(a, KEY_A, off < -0.05)
			if style == 0:
				var bend: float = absf(race.track.bend_at(me.metres + 14.0))
				_key(a, KEY_SHIFT, bend > 0.026 or me.drift != 0 and bend > 0.018)
			if style < 2:
				_key(a, KEY_SPACE, me.cells >= 1.0 and race.track.pace_at(me.metres + 30.0) > 45.0 and ticks % 30 == 0)
			a.advance(HOST)
			changes += int(race.place != place)
			place = race.place
			for i in range(1, 6):
				slips += int(race.karts[i].slip > 0.0)
				close += int(absf(race.karts[i].travel - me.travel) < 40.0)
		places.append(race.place)
		moods.append("%.0f s, place %d, %d changes, %d rival mistakes, a rival near %.0f%% of the time" % [race.clock, race.place, changes, slips / 60, minf(100.0, 100.0 * close / ticks)])
		t.check(a.game.won, "driver %d finishes: %s" % [style, moods[-1]])
		t.check(changes >= 3 and slips > 60, "with overtaking and rivals that slip")
		a.free()
	t.check(places[0] == 1 and places[2] > places[0], "good driving wins, clumsy driving does not (%s)" % [places])


func _track() -> void:
	var a := _open()
	var track = a.game.race.track
	var bends := {}
	for i in track.count:
		bends[clampi(int(1.0 / maxf(0.001, absf(track.bends[i])) / 25.0), 0, 5)] = true
	t.check(track.length * a.game.race.LAPS > 2.0 * 3 * 483.0, "the race is more than twice as long (%.0f m)" % (track.length * a.game.race.LAPS))
	t.check(track.length > 3 * 483.0 and Array(track.widths).min() >= 7.9, "a lap is over three times as long and the road twice as wide (%.0f m)" % track.length)
	t.check(bends.size() >= 5, "bends of every size")
	t.check(Array(track.heights).max() - Array(track.heights).min() > 40.0, "a climb over the arena")
	a.free()


func _run() -> void:
	seed(4)
	var only := Fixture.arg("part")
	for part: String in ["track", "wobble", "steering", "bends", "boost", "contact", "walls", "race"]:
		if only.is_empty() or part in only.split(","):
			call("_" + part)
	t.finish(self)
