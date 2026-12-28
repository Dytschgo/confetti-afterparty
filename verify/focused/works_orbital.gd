extends SceneTree
## Drive all three instruments via Arcade.handle, including mouse-only replays.
## godot --headless --audio-driver Dummy --path . --script res://verify/focused/works_orbital.gd
const Fixture = preload("res://verify/focused/fixture.gd")
const Arcade = preload("res://game/scale/orrery_arcade.gd")
const Trials = preload("res://game/scale/orrery_trials.gd")
const STEP := 1.0 / 60.0
var t := Fixture.new("works-orbital")
var _edges := 0
var _notes: Array[int] = []

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _key(a: Arcade, code: Key, down: bool, echo := false) -> bool:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	return a.handle(event)

func _tap(a: Arcade, code: Key) -> bool:
	var leave := _key(a, code, true)
	_key(a, code, false)
	return leave

func _button(a: Arcade, mouse: bool, down: bool, at := Vector2.ZERO, button := MOUSE_BUTTON_LEFT) -> bool:
	if not mouse:
		return _key(a, KEY_SPACE, down)
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = at
	return a.handle(event)

func _tick(a: Arcade, dt := STEP) -> void:
	if a.advance(dt):
		_edges += 1

func _act(a: Arcade, mouse: bool, at := Vector2.ZERO) -> void:
	_button(a, mouse, true, at)
	_button(a, mouse, false, at)
	_tick(a, 0.0)

func _run() -> void:
	for mouse: bool in [false, true]:
		for site in 3:
			var a := Arcade.new()
			root.add_child(a)
			a.position = Vector3(-38, 74, 37)
			a.rotation.y = 0.5
			var pose := a.transform
			a.setup(site, mouse, mouse, mouse, a if mouse else null)
			_notes.clear()
			a.note.connect(func(tier: int) -> void: _notes.append(tier))
			_edges = 0
			var name: String = Trials.NAMES[site] + (" mouse replay" if mouse else " keyboard")
			t.check(root.get_camera_3d() == a._view._camera and a.screen.get_parent().layer == 11,
				name + " owns its camera and overlay")
			_key(a, KEY_SPACE, true, true)
			_tick(a, 0.0)
			t.check(not a.game.started and _tap(a, KEY_ESCAPE) and not _tap(a, KEY_E)
				and not _button(a, true, true, Vector2.ZERO, MOUSE_BUTTON_RIGHT),
				name + " rejects key repeat and early banking")
			match site:
				Trials.Lab.ICE: _ice(a, mouse)
				Trials.Lab.ECLIPSE: _eclipse(a, mouse)
				Trials.Lab.TWINS: _twins(a, mouse)
			_tick(a, 0.0)
			t.check(a.game.won and _edges == 1 and _notes.count(4) == 1,
				name + " reports exactly one completion and fanfare")
			t.check(_tap(a, KEY_E) and _tap(a, KEY_ENTER) and _tap(a, KEY_ESCAPE)
				and _button(a, true, true, Vector2.ZERO, MOUSE_BUTTON_RIGHT)
				and a.transform == pose, name + " returns without moving the host")
			a.free()
	_retry_and_focus()
	_late_snap()
	t.finish(self)

func _fire(a: Arcade, mouse: bool, lane: int) -> void:
	if not mouse:
		for i in absi(lane - a.game.lane):
			_tap(a, KEY_A if lane < a.game.lane else KEY_D)
	# A direct click must work before any mouse motion, at a displaced origin.
	var at := Vector3(lane * Trials.LANE_WIDTH, a.game.ice_y, Arcade.Stage.Glider.KEEL.z)
	var pixel := a._view._camera.unproject_position(a._view.to_global(at))
	_act(a, mouse, pixel)

func _ice(a: Arcade, mouse: bool) -> void:
	var g := a.game
	_tick(a, 4.0)
	t.check(g.ice_y == Trials.ICE_TOP and not g.started, "crystals wait for the pilot")
	_fire(a, mouse, 1 if g.next_lane() != 1 else 0)
	t.check(g.score == 0 and g.misses == 1 and not g.shot_hit and g.shields == 3,
		"armor breaks a chain without charging a campaign shield")
	_tick(a, 0.5)
	for i in 5:
		var hot := g.next_lane()
		_fire(a, mouse, hot)
		_fire(a, mouse, hot)
		t.check(g.score == i + 1 and g.shot_hit and g.shot_left == 1.0
			and is_equal_approx(g.shot_at.x, hot * Trials.LANE_WIDTH), "one burst per core, including rapid double clicks")
		_tick(a, 0.095)
		t.check(is_equal_approx(g.shot_from.x, g.ship_x) and g.shot_left > 0.0,
			"laser stays attached to the ship as it banks")
		_tick(a, 0.305)
	t.check(g.won and g.boost_percent() == 10 and _notes == [1, 2, 3, 3, 4],
		"five cores credit the game with distinct input-time chimes")
	_tick(a, 3.0)
	t.check(g.shields == 2 and g.score == 5 and g.misses == 2, "a missed bonus wave spends one shield")
	_tick(a, 0.5)
	for i in 5:
		_fire(a, mouse, g.next_lane())
		_tick(a, 0.4)
	t.check(g.score == 10 and g.shields == 3 and g.boost_percent() == 20,
		"five more hits restore one shield and improve the bonus")
	for i in 3:
		_fire(a, mouse, 0 if g.next_lane() != 0 else 1)
		_tick(a, 0.5)
	t.check(g.crashed and g.shields == 0 and g.score == 10 and g.peak_speed <= 62.0,
		"third bonus miss ends the run with the banked score intact")

func _eclipse(a: Arcade, mouse: bool) -> void:
	var g := a.game
	var start := g.window_angle()
	_act(a, mouse)
	t.check(g.misses == 1 and g.window_angle() > start and not g.won, "early snap eases the next pass")
	for i in 6:
		var hand := i % 2
		for frame in 360:
			var gap := angle_difference(g.ring_angles[hand], g.ring_targets()[hand])
			if not g.ring_aligned(hand) and g.active_ring == hand and absf(gap) < 0.1:
				break
			_tick(a)
		t.check(g.in_window(), "moving pointer enters the indicated arc")
		_act(a, mouse)
		t.check(g.lock_count == i + 1 and g.ring_aligned(hand) and g.score == (i + 1) / 2,
			"each pair of latches awards one eclipse")
		if i == 0:
			_tick(a, 0.23)
			_act(a, mouse)
			t.check(g.misses == 2 and g.lock_count == 1 and g.ring_aligned(0),
				"an inner miss preserves the outer lock")
	_tick(a, 0.6)
	_act(a, mouse)
	t.check(g.moon.is_equal_approx(g.sun) and g.score == 3 and g.lock_count == 6,
		"totality persists through extra clicks")

func _twins(a: Arcade, mouse: bool) -> void:
	var g := a.game
	_button(a, mouse, true)
	_tick(a, 0.15)
	var first := g.preview()[0]
	_tick(a, 8.0 / 120.0 / (0.78 if mouse else 1.0))
	t.check(first.distance_to(g.comet) < 0.04, "predicted arc and live thrust agree")
	for frame in 180:
		if g.misses:
			break
		_tick(a)
	_button(a, mouse, false)
	t.check(g.misses == 1 and g.retry_left > 0.0 and g.score == 0, "unbroken thrust loses the first flight")
	_tick(a, 0.5)
	t.check(g.flight < 0.0 and g.comet == Trials.LAUNCH and g.trajectory.size() == 1, "retry clears flight history")
	for pass_index in 2:
		# Three held pulses. Dive a half-second longer to reach the lower beacon.
		var times := [0, 30, 69, 138, 180 if pass_index == 0 else 210]
		var next := 0
		for frame in 260:
			if next < times.size() and frame == times[next]:
				_button(a, mouse, next % 2 == 0)
				next += 1
			_tick(a, STEP / (0.78 if mouse else 1.0))
			if g.retry_left > 0.0 or g.won:
				break
		_button(a, mouse, false)
		t.check(g.hit and g.score == pass_index + 1 and g.misses == pass_index + 1,
			"thrust and coast through the gap to beacon %d" % (pass_index + 1))
		_tick(a, 0.5)
		if pass_index == 0:
			_act(a, mouse)
			_tick(a, 0.8)
			_tick(a, 0.5)
			t.check(g.score == 1 and g.target.y < 0 and g.flight < 0.0 and g.misses == 2,
				"a low miss preserves the upper beacon")

func _retry_and_focus() -> void:
	var a := Arcade.new()
	root.add_child(a)
	a.setup(Trials.Lab.TWINS, false, true, false)
	var g := a.game
	_key(a, KEY_SPACE, true)
	_tick(a, 0.8)
	_key(a, KEY_SPACE, false)
	_tick(a, 0.2)
	t.check(g.retry_left > 0.0 and g.misses == 1 and g.comet.distance_to(Trials.STARS[0]) < 0.95,
		"crossing the blue star strikes its physical edge")
	_button(a, true, true)
	t.check(g.retry_left == 0.0 and g.flight == 0.0 and g.comet == Trials.LAUNCH and g.thrust,
		"a fresh press during the impact restarts the flight")
	_key(a, KEY_SPACE, true)
	_button(a, true, false)
	t.check(g.thrust, "releasing one device keeps the other device's thrust")
	a.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.check(not g.thrust, "focus loss releases held controls")
	a.free()

func _late_snap() -> void:
	var g := Trials.new(Trials.Lab.ECLIPSE, false)
	g.advance(1.75)
	g.launch()
	t.check(g.feedback == "Too late" and g.misses == 1 and g.lock_count == 0,
		"tapping after the arc gives a late cue")
	for i in 20:
		g.advance(0.1)
		g.launch()
	t.check(g.lock_count == 0 and g.score == 0, "rapid presses cannot force a shutter lock")
