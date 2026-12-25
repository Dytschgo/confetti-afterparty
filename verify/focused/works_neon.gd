extends SceneTree
## Focused fixture for the three Neon Arena (Midnight Circuit)
## minigames. Exercises local-transform isolation, Camera3D and CanvasLayer 11
## ownership, exit/retry/replay semantics, input-triggered win reporting, and
## full playable completion for Stage Drums, Rooftop Circuit, and Star Pinball.

const Fixture = preload("res://verify/focused/fixture.gd")
const Arcade = preload("res://game/scale/activities/neon/arcade.gd")
const Trials = preload("res://game/scale/activities/neon/trials.gd")

const DT := 1.0 / 60.0
const HOST_OFFSET := Vector3(640.0, 384.0, -512.0)

var t := Fixture.new("works-neon")


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()


func _key(code: Key, pressed: bool, echo := false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	ev.echo = echo
	return ev


func _tap(a: Arcade, code: Key) -> bool:
	var out := a.handle(_key(code, true))
	a.handle(_key(code, false))
	return out


func _open_site(site: int, replay := false, low := false, reduced := false) -> Arcade:
	var a := Arcade.new()
	a.position = HOST_OFFSET
	root.add_child(a)
	a.setup(site, replay, low, reduced)
	t.check(a._view.position == Vector3.ZERO, "site %d stage stays at local zero" % site)
	t.check(a._view.camera.current, "site %d owns current Camera3D" % site)
	t.check(a._view.camera.global_position.distance_to(HOST_OFFSET) < 40.0,
		"site %d camera stays near host offset" % site)
	t.check(a._layer.layer == 11 and a.screen.get_parent() == a._layer,
		"site %d owns CanvasLayer 11 HUD" % site)
	t.check(not a.game.won and not a.game.failed, "site %d starts uncompleted" % site)
	t.check(not _tap(a, KEY_E) and not _tap(a, KEY_ENTER),
		"site %d ignores E and Enter before win" % site)
	t.check(a.handle(_key(KEY_ESCAPE, true)), "site %d exits on Escape any time" % site)
	a.handle(_key(KEY_ESCAPE, false))
	return a


func _test_no_auto_win() -> void:
	for site in 3:
		var a := _open_site(site)
		var wins := 0
		for _i in 300:
			if a.advance(DT):
				wins += 1
		t.check(wins == 0 and not a.game.won, "site %d never auto-wins when idle" % site)
		a.free()


func _test_drums() -> void:
	var a := _open_site(Trials.Site.DRUMS)
	var keys: Array[Key] = [KEY_A, KEY_S, KEY_D, KEY_F]
	# Wait for phrase 1 demo to finish.
	for _i in 360:
		a.advance(DT)
		if a.game.drum_phase == Trials.DrumPhase.PLAY:
			break
	t.check(a.game.drum_phase == Trials.DrumPhase.PLAY, "drums transitions from demo to play")
	# Wrong pad hit resets current phrase calmly without winning.
	var first_seq: Array = a.game.current_pattern()
	var wrong_pad: int = (int(first_seq[0]) + 1) % 4
	t.check(not _tap(a, keys[wrong_pad]), "wrong drum hit does not request exit")
	t.check(a.game.misses == 1 and a.game.drum_phase == Trials.DrumPhase.PAUSE and not a.game.won,
		"wrong drum hit increments misses and queues pattern replay")
	# Retry via R restores clean phrase 1 state.
	t.check(not _tap(a, KEY_R), "R retries drums without exiting")
	t.check(a.game.misses == 0 and a.game.score == 0 and a.game.drum_phase == Trials.DrumPhase.DEMO,
		"R resets drums attempt cleanly")
	# Complete all three phrases via real keyboard events.
	for phrase in Trials.DRUM_PATTERNS.size():
		var premature := false
		for _w in 480:
			if a.game.drum_phase == Trials.DrumPhase.PLAY:
				break
			if a.advance(DT):
				premature = true
		t.check(not premature and a.game.drum_phase == Trials.DrumPhase.PLAY, "drums ready for phrase %d" % (phrase + 1))
		var seq: Array = a.game.current_pattern()
		for step in seq.size():
			var pad: int = seq[step]
			var is_final := phrase == Trials.DRUM_PATTERNS.size() - 1 and step == seq.size() - 1
			t.check(not _tap(a, keys[pad]), "drum key never requests exit")
			if is_final:
				t.check(a.game.won, "final drum key triggers win during handle(event)")
				t.check(a.advance(DT), "advance returns true ONCE for input-triggered drum win")
				t.check(not a.advance(DT) and not a.advance(DT), "subsequent advances return false after drum win")
			else:
				t.check(not a.advance(DT), "intermediate drum beat does not win")
				a.advance(DT)
	t.check(a.game.score == 3 and a.game.won, "drums completes all 3 phrases")
	t.check(_tap(a, KEY_E) and _tap(a, KEY_ENTER), "drums allows E and Enter exit after win")
	a.free()


func _test_kart() -> void:
	var a := _open_site(Trials.Site.KART)
	# Timeout without clearing gates fails cleanly (no automatic win).
	a.handle(_key(KEY_W, true))
	a.advance(DT)
	a.handle(_key(KEY_W, false))
	for _i in 2200:
		a.advance(DT)
		if a.game.failed:
			break
	t.check(a.game.failed and not a.game.won, "kart timeout fails cleanly without auto-win")
	# Retry via R restores full clock and grid position.
	t.check(not _tap(a, KEY_R), "R retries kart without exiting")
	t.check(not a.game.failed and a.game.score == 0 and is_equal_approx(a.game.kart_time_left, a.game.kart_time_limit),
		"R resets kart clock and checkpoints")
	# Drive full rooftop lap through all 8 gates using real WASD + Space inputs.
	var held_a := false
	var held_d := false
	a.handle(_key(KEY_W, true))
	var win_count := 0
	var n := a.game.track_points.size()
	for _frame in 2100:
		var look_idx := posmod(a.game.kart_seg + 5, n)
		var target := a.game.track_points[look_idx]
		var to_t := (target - a.game.kart_pos).normalized()
		var fwd := a.game.kart_forward()
		var right := Vector2(-fwd.y, fwd.x)
		var side := to_t.dot(right)
		var want_d := side > 0.06
		var want_a := side < -0.06
		if want_d != held_d:
			a.handle(_key(KEY_D, want_d))
			held_d = want_d
		if want_a != held_a:
			a.handle(_key(KEY_A, want_a))
			held_a = want_a
		if a.game.kart_boost_meter >= 0.85 and a.game.kart_boost_left <= 0.0 and absf(side) < 0.18:
			_tap(a, KEY_SPACE)
		if a.advance(DT):
			win_count += 1
		if a.game.won:
			break
	a.handle(_key(KEY_W, false))
	if held_a:
		a.handle(_key(KEY_A, false))
	if held_d:
		a.handle(_key(KEY_D, false))
	t.check(a.game.won and a.game.score == Trials.KART_GATE_SAMPLES.size(),
		"kart clears all 8 rooftop checkpoints before clock expires")
	t.check(win_count == 1, "kart advance returns true once on finish")
	for _k in 5:
		t.check(not a.advance(DT), "kart advance stays false after win")
	t.check(_tap(a, KEY_E) and _tap(a, KEY_ENTER), "kart exits on E and Enter after win")
	a.free()


func _test_kart_wall_slide() -> void:
	# Drive into walls across corners, straights, both sides, steep angles (up to 85 deg),
	# and speeds (including boosting) and verify zero jitter, zero sticking, smooth slide.
	var angles := [0.25, 0.55, 0.90, 1.25, 1.48]
	var speeds := [10.0, 18.8, 24.4]
	var segs := [4, 24, 48, 72, 108, 122]
	for rooftop: bool in [false, true]:
		var max_derr := 0.0
		var max_dlat := 0.0
		var flips := 0
		var stuck := 0
		for seg: int in segs:
			for side: float in [-1.0, 1.0]:
				for ang: float in angles:
					for spd: float in speeds:
						var sim := Trials.new(Trials.Site.KART, false)
						if rooftop:
							sim.use_rooftop()
						var n := sim.track_points.size()
						var s_idx := posmod(seg, n)
						var tang := sim.track_tangents[s_idx]
						var right := sim.track_rights[s_idx]
						var dir := (tang * cos(ang) + right * (side * sin(ang))).normalized()
						sim.kart_seg = s_idx
						sim.kart_pos = sim.track_points[s_idx] + right * (side * 1.5)
						sim.kart_yaw = atan2(-dir.x, -dir.y)
						sim.kart_speed = spd
						sim.started = true
						if spd > 20.0:
							sim.kart_boost_left = 1.5
						sim._locate_kart()
						var prev_err := 0.0
						var prev_lat := 0.0
						var prev_sign := 0
						var wall_streak := 0
						var progressed := 0.0
						var last_pos := sim.kart_pos
						for f in 90:
							sim.advance(DT, Vector2(side, 1.0))
							var ty := atan2(-sim._kart_tangent.x, -sim._kart_tangent.y)
							var err := angle_difference(ty, sim.kart_yaw)
							var lat := sim._kart_lateral
							if sim._rail_side != 0.0:
								wall_streak += 1
							else:
								wall_streak = 0
							if wall_streak >= 16:
								var derr := err - prev_err
								max_derr = maxf(max_derr, absf(derr))
								max_dlat = maxf(max_dlat, absf(lat - prev_lat))
								if absf(derr) > 0.008:
									var sgn := 1 if derr > 0.0 else -1
									if prev_sign != 0 and sgn != prev_sign:
										flips += 1
									prev_sign = sgn
							if f >= 20:
								progressed += (sim.kart_pos - last_pos).dot(sim._kart_tangent)
							prev_err = err
							prev_lat = lat
							last_pos = sim.kart_pos
						if progressed < 6.0:
							stuck += 1
		var mode := "rooftop" if rooftop else "standalone"
		t.check(max_derr < 0.05 and max_dlat < 0.005 and flips == 0 and stuck == 0,
			"kart wall slide (%s) is jitter-free and never sticks (derr=%.4f dlat=%.4f flips=%d stuck=%d)" % [
				mode, max_derr, max_dlat, flips, stuck])


func _test_kart_jumps_rivals_and_recovery() -> void:
	# 1. Verify jumps launch cleanly over hurdles, land on track, and never fall off.
	for rooftop: bool in [false, true]:
		var sim := Trials.new(Trials.Site.KART, false)
		if rooftop:
			sim.use_rooftop()
		var limit := Trials.KART_HALF_WIDTH - Trials.KART_RADIUS * sim.kart_scale() - Trials.KART_SKIN
		var jumps_cleared := 0
		var max_lat_seen := 0.0
		for jump_sample: int in Trials.KART_JUMPS:
			var approach := posmod(jump_sample - 6, sim.track_points.size())
			sim.kart_seg = approach
			sim.kart_pos = sim.track_points[approach]
			sim.kart_yaw = atan2(-sim.track_tangents[approach].x, -sim.track_tangents[approach].y)
			sim.kart_speed = 22.0
			sim.kart_boost_left = 0.8
			sim.started = true
			sim.kart_flying = false
			sim.kart_air = 0.0
			sim._locate_kart()
			var peak_air := 0.0
			var landed := false
			for _f in 120:
				var look := posmod(sim.kart_seg + 4, sim.track_points.size())
				var to_t := (sim.track_points[look] - sim.kart_pos).normalized()
				var fwd := sim.kart_forward()
				var side := to_t.dot(Vector2(-fwd.y, fwd.x))
				sim.advance(DT, Vector2(clampf(side * 3.0, -1.0, 1.0), 1.0))
				max_lat_seen = maxf(max_lat_seen, absf(sim._kart_lateral))
				peak_air = maxf(peak_air, sim.kart_air)
				if peak_air > Trials.HURDLE_HEIGHT and not sim.kart_flying and sim.kart_air == 0.0 and sim.kart_landing > 0.0:
					landed = true
					break
			if peak_air > Trials.HURDLE_HEIGHT and landed:
				jumps_cleared += 1
		var mode := "rooftop" if rooftop else "standalone"
		t.check(jumps_cleared == Trials.KART_JUMPS.size() and max_lat_seen <= limit + 0.02,
			"kart clears and lands all %d jumps on track (%s, max_lat=%.2f)" % [
				Trials.KART_JUMPS.size(), mode, max_lat_seen])

	# 2. Verify quick automatic stuck recovery if turned backwards against a wall.
	var rec := Trials.new(Trials.Site.KART, false)
	rec.use_rooftop()
	rec.kart_seg = 40
	rec.kart_pos = rec.track_points[40] + rec.track_rights[40] * 2.2
	rec.kart_yaw = atan2(rec.track_tangents[40].x, rec.track_tangents[40].y) # backwards
	rec.kart_speed = 0.0
	rec.started = true
	rec._locate_kart()
	for _f in 90:
		rec.advance(DT, Vector2(0.0, 1.0))
	t.check(rec.kart_speed > 5.0 and rec.kart_forward().dot(rec._kart_tangent) > 0.85,
		"kart recovers quickly when stalled or facing backwards")

	# 3. Verify rooftop rivals vary independently, overtakes occur, and competent autopilot wins.
	var race := Trials.new(Trials.Site.KART, false)
	race.use_rooftop()
	# First check rivals advance independently when player stops mid-race.
	for _f in 30:
		race.advance(DT, Vector2(0.0, 1.0))
	var r_start := race.rival_metres.duplicate()
	for _f in 120:
		race.advance(DT, Vector2(0.0, -1.0))
	var rivals_independent := true
	for i in 3:
		if race.rival_metres[i] - r_start[i] < 18.0:
			rivals_independent = false
	t.check(rivals_independent and not race.won,
		"kart rivals keep racing independently when player brakes and idle/stopped player does not win")

	# Full 3-lap rooftop autopilot run.
	race.reset()
	var prev_place := -1
	var place_changes := 0
	var max_rival_spread := 0.0
	var rival_order_changed := false
	var first_leader := -1
	var n := race.track_points.size()
	for _f in 5400:
		var look := posmod(race.kart_seg + 5, n)
		var to_t := (race.track_points[look] - race.kart_pos).normalized()
		var fwd := race.kart_forward()
		var side := to_t.dot(Vector2(-fwd.y, fwd.x))
		if race.kart_boost_meter >= 0.65 and race.kart_boost_left <= 0.0 and absf(side) < 0.2:
			race.trigger_kart_boost()
		race.advance(DT, Vector2(clampf(side * 4.0, -1.0, 1.0), 1.0))
		var min_r := INF
		var max_r := -INF
		var leader := 0
		var place := 0
		for i in 3:
			var rm := race.rival_metres[i]
			min_r = minf(min_r, rm)
			max_r = maxf(max_r, rm)
			if rm > race.rival_metres[leader]:
				leader = i
			if rm > race.kart_progress:
				place += 1
		max_rival_spread = maxf(max_rival_spread, max_r - min_r)
		if first_leader == -1 and race.age > 2.0:
			first_leader = leader
		elif first_leader != -1 and leader != first_leader:
			rival_order_changed = true
		if prev_place != -1 and place != prev_place:
			place_changes += 1
		prev_place = place
		if race.won or race.failed:
			break
	t.check(race.won and not race.failed and race.kart_lap == Trials.KART_LAPS,
		"simple autopilot completes full 3-lap rooftop kart race with time to spare")
	t.check(max_rival_spread > 6.0 and (place_changes >= 2 or rival_order_changed),
		"kart rivals vary independently and produce overtakes (spread=%.1f changes=%d)" % [
			max_rival_spread, place_changes])


func _test_pinball() -> void:
	var a := _open_site(Trials.Site.PINBALL)
	# Plunger launch via Space hold & release.
	a.handle(_key(KEY_SPACE, true))
	for _i in 35:
		a.advance(DT)
	t.check(a.game.plunger_charge > 0.5, "holding Space charges pinball plunger")
	a.handle(_key(KEY_SPACE, false))
	for _i in 95:
		a.advance(DT)
	t.check(not a.game.ball_in_shooter, "plunger launches ball cleanly into upper playfield")
	# Both mechanical flippers respond to A and D.
	a.handle(_key(KEY_A, true))
	a.handle(_key(KEY_D, true))
	for _i in 12:
		a.advance(DT)
	t.check(a.game.flipper_left < 0.0 and a.game.flipper_right > PI,
		"A and D raise both physical pinball flippers")
	a.handle(_key(KEY_A, false))
	a.handle(_key(KEY_D, false))
	for _i in 24:
		a.advance(DT)
	t.check(is_equal_approx(a.game.flipper_left, Trials.LEFT_REST) and is_equal_approx(a.game.flipper_right, Trials.RIGHT_REST),
		"releasing A and D returns flippers to rest")
	# Verify physical ball drain decrements balls_left and R resets cleanly.
	a.game.ball_pos = Vector2(0.0, 4.9)
	a.game.ball_vel = Vector2(0.0, 9.0)
	for _i in 25:
		a.advance(DT)
	t.check(a.game.balls_left == 2 and a.game.ball_in_shooter,
		"drain decrements ball count and reloads shooter lane")
	_tap(a, KEY_R)
	t.check(a.game.balls_left == 3 and a.game.pinball_stars_count() == 0,
		"R resets pinball balls and star lights")
	# Strike all 5 star targets & pop bumpers physically, then sink the Golden Star Cup.
	a.game.ball_in_shooter = false
	var premature_pin := false
	for i in Trials.TARGET_POS.size():
		var tp: Vector2 = Trials.TARGET_POS[i]
		var approach := Vector2(1.0, 0.0) if tp.x < 0.0 else Vector2(-1.0, 0.0)
		a.game.ball_pos = tp + approach * (Trials.TARGET_R + Trials.BALL_R + 0.18)
		a.game.ball_vel = -approach * 10.0
		for _step in 10:
			if a.advance(DT):
				premature_pin = true
	for i in Trials.BUMPER_POS.size():
		var bp: Vector2 = Trials.BUMPER_POS[i]
		a.game.ball_pos = bp + Vector2(0.0, Trials.BUMPER_R + Trials.BALL_R + 0.18)
		a.game.ball_vel = Vector2(0.0, -10.0)
		for _step in 10:
			if a.advance(DT):
				premature_pin = true
	t.check(not premature_pin, "lighting stars never prematurely wins pinball")
	t.check(a.game.pinball_stars_count() == 5 and a.game.pinball_cup_open(),
		"hitting both side targets and all 3 bumpers opens the Golden Star Cup")
	# Sink the open Golden Star Cup cleanly during advance(DT).
	a.game.ball_pos = Trials.CUP_POS + Vector2(0.0, 0.95)
	a.game.ball_vel = Vector2(0.0, -11.0)
	var win_ticks := 0
	for _step in 30:
		if a.advance(DT):
			win_ticks += 1
	t.check(a.game.won and win_ticks == 1, "sinking Golden Star Cup wins and reports true ONCE")
	t.check(not a.advance(DT), "pinball advance stays false after win")
	t.check(_tap(a, KEY_E) and _tap(a, KEY_ENTER), "pinball exits on E and Enter after win")
	a.free()


func _test_modes() -> void:
	for site in 3:
		var a := _open_site(site, true, true, true)
		for _i in 12:
			a.advance(DT)
		t.check(a.screen.accessibility_name.contains("Replay"),
			"site %d replay mode exposes replay messaging" % site)
		a.screen.result("Custom host banner")
		t.check(a.screen._result == "Custom host banner",
			"site %d scope accepts host completion banner" % site)
		a.free()


func _run() -> void:
	_test_no_auto_win()
	_test_drums()
	_test_kart()
	_test_kart_wall_slide()
	_test_kart_jumps_rivals_and_recovery()
	_test_pinball()
	_test_modes()
	t.finish(self)
