extends SceneTree
## Focused fixture for the three Tidal Observatory activities.
## Covers local-transform isolation, Camera3D and CanvasLayer 11 ownership,
## exit / retry / replay semantics, the once-only win edge (including
## input-triggered wins observed with delta 0), no idle auto-win, and
## keyboard-driven completion of Whale Gallery and The Sunken Grand. Pearl
## Current is driven by real keys for its controls, then its three captures
## are staged by placing the pearl (as the neon fixture does for pinball).

const Fixture = preload("res://verify/focused/fixture.gd")
const Arcade = preload("res://game/scale/activities/tidal/arcade.gd")
const Trials = preload("res://game/scale/activities/tidal/trials.gd")
const Whales = preload("res://game/scale/activities/tidal/whale_gallery.gd")
const Pearl = preload("res://game/scale/activities/tidal/pearl_current.gd")
const Wreck = preload("res://game/scale/activities/tidal/sunken_grand.gd")

const DT := 1.0 / 60.0
const HOST_OFFSET := Vector3(0.0, 640.0, 0.0)

var t := Fixture.new("works-tidal")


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


func _set_key(a: Arcade, held: Dictionary, code: Key, want: bool) -> void:
	if bool(held.get(code, false)) != want:
		a.handle(_key(code, want))
		held[code] = want


func _release_all(a: Arcade, held: Dictionary) -> void:
	for code in held.keys():
		if held[code]:
			a.handle(_key(code, false))
	held.clear()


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
	t.check(not _tap(a, KEY_E) and not _tap(a, KEY_ENTER) and not _tap(a, KEY_KP_ENTER),
		"site %d ignores E and Enter before win" % site)
	t.check(not a.handle(_key(KEY_ESCAPE, true, true)), "site %d ignores echoed Escape" % site)
	t.check(a.handle(_key(KEY_ESCAPE, true)), "site %d exits on Escape any time" % site)
	a.handle(_key(KEY_ESCAPE, false))
	return a


func _test_no_auto_win() -> void:
	for site in 3:
		var a := _open_site(site)
		var wins := 0
		for _i in 900:
			if a.advance(DT):
				wins += 1
		t.check(wins == 0 and not a.game.won and not a.game.failed, "site %d never auto-wins or fails when idle" % site)
		t.check(not a.advance(0.0), "site %d delta zero stays quiet when idle" % site)
		a.free()


## Steer the viewfinder onto subject i with held keys and snap when composed.
func _shoot(a: Arcade, held: Dictionary, i: int, frames: int) -> bool:
	var g = a.game
	for _f in frames:
		var rel: Vector3 = g.subject_pos(i)
		var want_yaw := atan2(rel.x, -rel.z)
		var want_pitch := asin(clampf(rel.y / rel.length(), -1.0, 1.0))
		var ey := wrapf(want_yaw - float(g.yaw), -PI, PI)
		var ep := want_pitch - float(g.pitch)
		var tol := deg_to_rad(float(g.fov)) * 0.05
		_set_key(a, held, KEY_D, ey > tol)
		_set_key(a, held, KEY_A, ey < -tol)
		_set_key(a, held, KEY_W, ep > tol)
		_set_key(a, held, KEY_S, ep < -tol)
		var j: Dictionary = g.judge(i)
		var fill: float = j["fill"]
		_set_key(a, held, KEY_E, fill < 0.62)
		_set_key(a, held, KEY_Q, fill > 1.05)
		a.advance(DT)
		var stars: int = j["stars"]
		if stars >= 3 and g.steady() and g.shutter_ready():
			var best: Dictionary = g.preview()
			if int(best["subject"]) == i:
				_release_all(a, held)
				a.advance(0.0)
				return not _tap(a, KEY_SPACE)
	_release_all(a, held)
	return false


func _test_whales() -> void:
	var a := _open_site(Trials.Site.WHALES)
	var g = a.game
	var held := {}
	# Panning and zoom respond to held keys.
	var yaw0: float = g.yaw
	a.handle(_key(KEY_D, true))
	for _i in 30:
		a.advance(DT)
	a.handle(_key(KEY_D, false))
	t.check(float(g.yaw) > yaw0 + 0.1, "whales D pans the viewfinder right")
	a.handle(_key(KEY_E, true))
	for _i in 30:
		a.advance(DT)
	a.handle(_key(KEY_E, false))
	t.check(float(g.fov) < Whales.WIDE - 5.0, "whales E zooms in")
	t.check(not a.advance(DT), "whales zoom does not win")
	# An empty frame spends film without credit; a shutter gap guards spam.
	a.handle(_key(KEY_E, true))
	for _i in 90:
		a.advance(DT)
	a.handle(_key(KEY_E, false))
	g.yaw = -Whales.YAW_LIMIT
	g.pitch = Whales.PITCH_HIGH
	for _i in 40:
		a.advance(DT)
	var wait := 0
	while int(g.preview()["subject"]) != -1 and wait < 1200:
		a.advance(DT)
		wait += 1
	t.check(int(g.preview()["subject"]) == -1, "whales tight corner frame shows open water")
	var film0: int = g.film
	_tap(a, KEY_SPACE)
	_tap(a, KEY_SPACE)
	t.check(int(g.film) == film0 - 1 and int(g.score) == 0, "whales empty frame spends one frame, shutter gap blocks spam")
	# Run the roll out: fails cleanly, then R loads a fresh roll.
	while int(g.film) > 0:
		for _i in 40:
			a.advance(DT)
		_tap(a, KEY_SPACE)
	t.check(g.failed and not g.won, "whales an empty roll fails without winning")
	t.check(not a.advance(DT), "whales failure is not a win")
	t.check(not _tap(a, KEY_SPACE) and not g.failed and int(g.film) == Whales.FILM, "whales Space after a spent roll reloads film")
	# Complete the journal with real keys; the final snap wins inside handle().
	var credited := 0
	for i in Whales.SUBJECTS.size():
		var ok := false
		for _try in 3:
			if _shoot(a, held, i, 3600) and g.captured[i]:
				ok = true
				break
		if ok:
			credited += 1
			if not g.won:
				t.check(not a.advance(DT), "whales subject %d credit is not the win" % i)
	t.check(credited == 4 and g.won, "whales all four subjects photographed with keys")
	t.check(a.advance(0.0), "whales advance(0) reports the input-triggered win")
	t.check(not a.advance(DT) and not a.advance(0.0), "whales win reported once")
	t.check(not _tap(a, KEY_R) and g.won, "whales R is inert after win")
	t.check(_tap(a, KEY_E) and _tap(a, KEY_ENTER), "whales E and Enter exit after win")
	a.free()


func _test_pearl() -> void:
	var test := Pearl.new(Trials.Site.PEARL, false)
	for frame in 300:
		test.advance(DT,Vector2.ZERO,0.0,false)
	t.check(test.pearl_vel == Vector2.ZERO, "waiting on the sand cannot store downward momentum")
	var fresh := Pearl.new(Trials.Site.PEARL, false)
	for frame in 40:
		test.advance(DT,Vector2.ZERO,0.0,true)
		fresh.advance(DT,Vector2.ZERO,0.0,true)
	t.check(fresh.pearl.is_equal_approx(test.pearl) and fresh.pearl_vel.is_equal_approx(test.pearl_vel),
			"a five-second wait gives the same launch as immediate spray")
	test.pressure = 0
	test.pearl = Vector2(0.0,Pearl.CEILING-Pearl.PEARL_R)
	test.pearl_vel = Vector2(0.0,3.0)
	test.advance(DT,Vector2.ZERO,0.0,false)
	t.check(test.pearl_vel.y < 0.0, "a rising pearl rebounds from the tank ceiling")
	var shelf := Rect2(0,2,2,0.2)
	for sign_y in [1.0,-1.0]:
		test.pearl = shelf.get_center()+Pearl.TANK_UP*0.09*sign_y
		test._collide_rect(shelf, DT)
		t.check(is_equal_approx(test.pearl.y,2.1+sign_y*(0.1+Pearl.PEARL_R)),
				"expel embedded pearl through the nearest shelf face")
	# Play the first launch without touching model state. Let the pearl
	# rest first, then guide a rising shot to the right and release it.
	var launch := _open_site(Trials.Site.PEARL)
	var keys := {}
	for frame in 150:
		launch.advance(DT)
	for frame in 125:
		_set_key(launch,keys,KEY_A,frame < 10)
		_set_key(launch,keys,KEY_D,frame in range(10,20) or frame in range(50,70))
		_set_key(launch,keys,KEY_E,frame < 40)
		_set_key(launch,keys,KEY_SPACE,frame < 80)
		launch.advance(DT)
	_release_all(launch,keys)
	t.check(launch.game.score == 1, "launch into the first shell using only the carriage, aim and spray keys")
	launch.free()
	var a := _open_site(Trials.Site.PEARL)
	var g = a.game
	var c0: float = g.carriage
	a.handle(_key(KEY_D, true))
	for _i in 30:
		a.advance(DT)
	a.handle(_key(KEY_D, false))
	t.check(float(g.carriage) > c0 + 0.5, "pearl D slides the jet carriage")
	a.handle(_key(KEY_Q, true))
	for _i in 20:
		a.advance(DT)
	a.handle(_key(KEY_Q, false))
	t.check(float(g.swing) < -0.2, "pearl Q swings the nozzle left")
	# Put the nozzle under the pearl and spray: it lifts.
	g.carriage = float(g.pearl.x)
	g.swing = 0.0
	var y0: float = g.pearl.y
	a.handle(_key(KEY_SPACE, true))
	var peak := y0
	for _i in 40:
		a.advance(DT)
		peak = maxf(peak, float(g.pearl.y))
	t.check(float(g.pressure) > 0.9 and peak > y0 + 0.8, "pearl holding Space builds pressure and lifts the pearl")
	a.handle(_key(KEY_SPACE, false))
	for _i in 30:
		a.advance(DT)
	t.check(float(g.pressure) < 0.1 and not g.spraying, "pearl releasing Space stops the jet")
	t.check(not _tap(a, KEY_F) and is_equal_approx(float(g.pearl.y), Pearl.PEARL_R), "pearl F fetches the pearl back to the sand")
	t.check(is_equal_approx(g.carriage,g.pearl.x) and is_zero_approx(g.pressure) and is_zero_approx(g.swing),
			"fetch aligns a cold nozzle for a repeatable shot")
	# A fast pearl skims the open mouth without capture.
	g.pearl = g.shell_pos() + Vector2(0.0, 0.12)
	g.pearl_vel = Vector2(0.0, -6.0)
	a.advance(1.0 / 240.0)
	t.check(not g.in_shell, "pearl a fast pearl is not captured")
	# Stage three slow captures; the final one wins once.
	var wins := 0
	for level in Pearl.LAYOUTS.size():
		t.check(int(g.level) == level, "pearl on layout %d" % level)
		if float(Pearl.LAYOUTS[level]["period"]) > 0.0:
			# Wait for the shell to open; a closed shell bounces the pearl.
			var guard := 0
			while g.shell_open() >= 0.6 and guard < 900:
				a.advance(DT)
				guard += 1
			g.pearl = g.shell_pos() + Vector2(0.0, 0.5)
			g.pearl_vel = Vector2(0.0, -1.0)
			for _i in 6:
				a.advance(DT)
			t.check(not g.in_shell, "pearl layout %d closed shell refuses the pearl" % level)
			guard = 0
			while g.shell_open() < 0.95 and guard < 900:
				a.advance(DT)
				guard += 1
		g.pearl = g.shell_pos() + Vector2(0.0, 0.25)
		g.pearl_vel = Vector2(0.0, -0.5)
		for _i in 10:
			if a.advance(DT):
				wins += 1
		t.check(g.in_shell, "pearl layout %d captures a slow pearl" % level)
		for _i in 120:
			if a.advance(DT):
				wins += 1
	t.check(g.won and wins == 1 and int(g.score) == 3, "pearl three shells win exactly once")
	t.check(not a.advance(DT), "pearl stays quiet after win")
	t.check(_tap(a, KEY_E), "pearl E exits after win")
	a.free()
	# R restarts a part-finished attempt.
	var b := _open_site(Trials.Site.PEARL)
	b.game.pearl = b.game.shell_pos() + Vector2(0.0, 0.25)
	b.game.pearl_vel = Vector2.ZERO
	for _i in 120:
		b.advance(DT)
	t.check(int(b.game.score) == 1 and int(b.game.level) == 1, "pearl first shell advances the layout")
	t.check(not _tap(b, KEY_R) and int(b.game.score) == 0 and int(b.game.level) == 0, "pearl R restarts from the first shell")
	b.free()


func _cell(c: float, r: float) -> Vector2:
	return Vector2((c - 7.0) * Wreck.CELL, (r - 7.0) * Wreck.CELL)


## Drive toward a plan point with A / D / W only, keeping below scrape speed.
func _drive(a: Arcade, held: Dictionary, goal: Vector2, frames: int, reach := 0.7) -> bool:
	var g = a.game
	for _f in frames:
		var to: Vector2 = goal - g.sub
		if to.length() < reach:
			return true
		var err := wrapf(atan2(to.x, -to.y) - float(g.heading), -PI, PI)
		_set_key(a, held, KEY_D, err > 0.08)
		_set_key(a, held, KEY_A, err < -0.08)
		var speed: float = g.vel.length()
		_set_key(a, held, KEY_W, absf(err) < 0.45 and speed < minf(2.2, 0.8 + to.length()))
		_set_key(a, held, KEY_S, false)
		a.advance(DT)
		if g.failed:
			return false
	return false


func _face(a: Arcade, held: Dictionary, point: Vector2, frames: int) -> bool:
	var g = a.game
	_set_key(a, held, KEY_W, false)
	for _f in frames:
		var to: Vector2 = point - g.sub
		var err := wrapf(atan2(to.x, -to.y) - float(g.heading), -PI, PI)
		if absf(err) < 0.12:
			_set_key(a, held, KEY_A, false)
			_set_key(a, held, KEY_D, false)
			return true
		_set_key(a, held, KEY_D, err > 0.0)
		_set_key(a, held, KEY_A, err < 0.0)
		a.advance(DT)
	return false


func _test_wreck_rules() -> void:
	var a := _open_site(Trials.Site.WRECK)
	var g = a.game
	# The locked grille is solid and the claw cannot reach the bell yet.
	var gate: Vector2i = g.gate_cell()
	t.check(g.solid(gate.x, gate.y), "wreck front desk grille starts locked")
	_tap(a, KEY_SPACE)
	t.check(not g.carrying and int(g.score) == 0, "wreck claw grabs nothing at the dock")
	# A hard head-on wall hit costs one hull plate; cooldown prevents chains.
	g.sub = _cell(7.0, 11.0) + Vector2(3.0, 0.0)
	g.heading = PI * 0.5
	g.vel = Vector2(4.2, 0.0)
	for _i in 6:
		a.advance(DT)
	t.check(int(g.hull) == Wreck.HULL - 1, "wreck a hard scrape costs exactly one hull plate")
	# Repeated damage fails cleanly; Space relaunches.
	var tries := 0
	while not g.failed and tries < 20:
		tries += 1
		g._hit_cool = 0.0
		g.sub = _cell(7.0, 11.0) + Vector2(3.0, 0.0)
		g.vel = Vector2(4.2, 0.0)
		for _i in 6:
			a.advance(DT)
	t.check(g.failed and not g.won and not a.advance(DT), "wreck breached hull fails without a win")
	t.check(not _tap(a, KEY_SPACE) and not g.failed and int(g.hull) == Wreck.HULL, "wreck Space relaunches after a breach")
	g._sting_cool = 0.0
	g.sub = g.jelly_pos(2) + Vector2.RIGHT * 0.6
	a.advance(DT)
	t.check(g.hull == Wreck.HULL-1 and g.vel.length() > Wreck.SCRAPE, "a sting knocks the pilot toward the wall")
	g._impact(-g.vel.normalized())
	t.check(g.hull == Wreck.HULL-1, "one sting and its involuntary impact cost exactly one plate")
	_tap(a, KEY_R)
	t.check(g.jelly_clock == 0.0 and g.hull == Wreck.HULL, "relaunch restores the original patrol pattern")
	# Thrust and turn respond.
	var h0: float = g.heading
	a.handle(_key(KEY_D, true))
	for _i in 20:
		a.advance(DT)
	a.handle(_key(KEY_D, false))
	t.check(float(g.heading) > h0 + 0.3, "wreck D turns the sub")
	a.free()


func _test_wreck_run() -> void:
	var a := _open_site(Trials.Site.WRECK)
	var g = a.game
	var gate: Vector2i = g.gate_cell()
	var p := Wreck.cell_centre(gate.x,gate.y)
	var grille: Node3D = a._view._grille
	t.check(grille.visible and grille.position.is_equal_approx(Vector3(p.x,0,p.y))
		and a._view._locks.size() == 3,"the three-lock grille covers the blocked cell")
	var held := {}
	var legs: Array = [
		[_cell(7, 9), _cell(7, 8), _cell(3.5, 8), _cell(3.5, 6), _cell(2, 6), _cell(2, 5), _cell(2, 2)],
		[_cell(2, 5), _cell(2, 6), _cell(3.5, 6), _cell(3.5, 8), _cell(7, 8), _cell(7, 4.6), _cell(5.6, 3.0), _cell(6.0, 1.6), _cell(7, 1)],
		[_cell(8.4, 1.8), _cell(8.4, 3.2), _cell(7, 4.6), _cell(7, 8), _cell(10.5, 8), _cell(10.5, 6), _cell(12, 6), _cell(12, 5), _cell(12, 2)],
		[_cell(12, 5), _cell(12, 6), _cell(10.5, 6), _cell(10.5, 8), _cell(10, 9), _cell(10, 10)],
	]
	# Final approach stops just west of the bell plinth, inside claw reach.
	var ok := true
	for leg in legs:
		for point in leg:
			if not _drive(a, held, point, 2400):
				ok = false
				break
		if not ok:
			break
	t.check(ok and g.keys_found() == 3 and g.gate_open, "wreck three keys collected by driving, grille open")
	t.check(not grille.visible and a._view._locks.all(func(lock): return lock.material_override == a._view._unlocked),
		"all three lock faces light and the grille clears the sub")
	ok = ok and _drive(a, held, _cell(10.5, 10), 1200, 0.25)
	ok = ok and _face(a, held, g.bell_spot(), 600)
	for _i in 30:
		a.advance(DT)
	_release_all(a, held)
	t.check(not _tap(a, KEY_SPACE) and g.carrying, "wreck claw recovers the bell when facing it")
	t.check(not a.advance(DT), "wreck grabbing the bell is not the win")
	var home: Array = [_cell(10, 9), _cell(10, 8), _cell(8, 8), _cell(7, 9), _cell(7, 11), g.dock_spot()]
	var wins := 0
	for point in home:
		var goal: Vector2 = point
		for _f in 2400:
			if g.won:
				break
			if (goal - g.sub).length() < 0.7:
				break
			var to: Vector2 = goal - g.sub
			var err := wrapf(atan2(to.x, -to.y) - float(g.heading), -PI, PI)
			_set_key(a, held, KEY_D, err > 0.08)
			_set_key(a, held, KEY_A, err < -0.08)
			_set_key(a, held, KEY_W, absf(err) < 0.45 and float(g.vel.length()) < 2.0)
			if a.advance(DT):
				wins += 1
	_release_all(a, held)
	for _i in 10:
		if a.advance(DT):
			wins += 1
	t.check(g.won and wins == 1 and int(g.score) == 5, "wreck docking with the bell wins exactly once")
	t.check(_tap(a, KEY_ENTER), "wreck Enter exits after win")
	a.free()


func _test_modes() -> void:
	for site in 3:
		var a := _open_site(site, true, true, true)
		for _i in 12:
			a.advance(DT)
		t.check(a.screen.accessibility_name.contains("Replay"), "site %d replay mode exposes replay messaging" % site)
		a.screen.result("Custom host banner")
		t.check(a.screen._result == "Custom host banner", "site %d scope accepts host completion banner" % site)
		var before := a.get_child_count()
		a.free()
		t.check(before == 2, "site %d adds only its stage and HUD layer" % site)


func _run() -> void:
	_test_no_auto_win()
	_test_whales()
	_test_pearl()
	_test_wreck_rules()
	_test_wreck_run()
	_test_modes()
	t.finish(self)
