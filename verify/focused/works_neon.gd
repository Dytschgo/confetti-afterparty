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
	# Alone, without a hall, the big circuit stands at full size: 5 times its hall size.
	t.check(a._view.camera.global_position.distance_to(HOST_OFFSET) < (240.0 if site == Trials.Site.KART else 40.0),
		"site %d camera stays near host offset (%.0f m)" % [site, a._view.camera.global_position.distance_to(HOST_OFFSET)])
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


## The race itself (grip, contact, boost, rivals) is measured in kart_race.gd.
func _test_kart() -> void:
	var a := _open_site(Trials.Site.KART)
	_tap(a, KEY_R)
	var race = a.game.race
	for _i in 120:
		a.advance(DT)
	t.check(race.phase == race.Phase.GRID and a.game.score == 0, "the kart race waits for its lights")
	a.handle(_key(KEY_W, true))
	for _i in 300:
		a.advance(DT)
	t.check(race.phase == race.Phase.RACE and race.karts[0].travel > 10.0, "and then W drives")
	t.check(not _tap(a, KEY_R), "R retries kart without exiting")
	t.check(a.game.race.phase == race.Phase.GRID and a.game.score == 0 and not a.game.failed, "R puts the karts back on the grid")
	race = a.game.race
	# Held from just before the line, so the whole test takes a moment.
	var win_count := 0
	for lap in race.LAPS:
		for _i in 240:
			win_count += int(a.advance(DT))
		var me = race.karts[0]
		me.metres = race.track.length - 30.0
		me.travel = (lap + 1) * race.track.length - 30.0
		me.pos = race.track.at(me.metres)
		var way: Vector2 = race.track.tangent_at(me.metres)
		me.yaw = atan2(-way.x, -way.y)
		me.velocity = way * 28.0
		me.height = race.track.height_at(me.metres, 0.0)
		me.flying = false
		for _i in 120:
			win_count += int(a.advance(DT))
		t.check(a.game.score == lap + 1, "lap %d counts" % (lap + 1))
	t.check(a.game.won and win_count == 1, "the finish wins the game and is reported once (%d)" % win_count)
	a.handle(_key(KEY_W, false))
	t.check(not a.advance(DT), "kart advance stays false after win")
	t.check(_tap(a, KEY_E) and _tap(a, KEY_ENTER), "kart exits on E and Enter after win")
	a.free()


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
	_test_pinball()
	_test_modes()
	t.finish(self)
