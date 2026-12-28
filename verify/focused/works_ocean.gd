extends SceneTree
## Drive each activity with key edges and the host clock only.
## No campaign, save staging, input injection or real-time waits.
const Fixture = preload("res://verify/focused/fixture.gd")
const Arcade = preload("res://game/scale/activities/ocean/arcade.gd")
const Trials = preload("res://game/scale/activities/ocean/trials.gd")
const ROUTES := [KEY_LEFT, KEY_UP, KEY_RIGHT]
const STEP := 1.0 / 30.0
var t := Fixture.new("works-ocean")
var edges := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _key(a: Arcade, code: Key, down: bool, physical := false, echo := false) -> bool:
	var event := InputEventKey.new()
	if physical:
		event.physical_keycode = code
	else:
		event.keycode = code
	event.pressed = down
	event.echo = echo
	return a.handle(event)

func _tap(a: Arcade, code: Key) -> bool:
	var exit_requested := _key(a, code, true)
	_key(a, code, false)
	return exit_requested

func _ticks(a: Arcade, count: int) -> void:
	for i in count:
		if a.advance(STEP):
			edges += 1

func _run() -> void:
	for replay: bool in [false, true]:
		for site in 3:
			var a := Arcade.new()
			a.position = Vector3(370, 327, -130)
			a.rotation.y = 0.48
			root.add_child(a)
			var host_pose := a.transform
			a.setup(site, replay, replay, replay)
			edges = 0
			var camera := root.get_camera_3d()
			var layer := a.screen.get_parent() as CanvasLayer
			var label: String = Trials.NAMES[site] + (" replay" if replay else " first visit")
			t.check(camera != null and a.is_ancestor_of(camera) and camera.current
				and camera.position.length() < 35.0 and layer != null and layer.layer == 11,
				label + " owns the active camera and overlay at a displaced origin")
			t.check(_tap(a, KEY_ESCAPE) and not _tap(a, KEY_E) and not _tap(a, KEY_ENTER)
				and not a.handle(InputEventMouseMotion.new()), label + " only Escape leaves before victory")
			_ticks(a, 105)
			t.check(edges == 0 and a.game.score == 0 and not a.game.won
				and a.screen.accessibility_name.contains("Escape"), label + " never scores unattended")
			match site:
				Trials.Site.DEPARTURES: _sort(a, replay)
				Trials.Site.FREIGHT: _bridge(a)
				Trials.Site.ISLAND: _sail(a)
			_ticks(a, 125)
			t.check(a.game.won and a.game.score == a.game.goal() and edges == 1
				and a.screen.accessibility_name.contains("Return"),
				label + " completes with exactly one report")
			t.check(_tap(a, KEY_E) and _tap(a, KEY_ENTER) and _tap(a, KEY_ESCAPE)
				and not _tap(a, KEY_R) and not a.advance(0.0) and a.transform == host_pose,
				label + " stays complete until the host handles departure")
			a.free()
	_test_boat_race_dynamics()
	_test_fair_pace()
	_test_wake_and_charge()
	_test_finish_order()
	_test_mouse_helm()
	t.finish(self)

func _test_fair_pace() -> void:
	# Same start and clock, with the player parked on opposite sides of the pack.
	# Include the last straight, where an unseen slowdown used to decide places.
	var behind := Trials.new(Trials.Site.ISLAND, false)
	var ahead := Trials.new(Trials.Site.ISLAND, false)
	behind.race_time = STEP
	ahead.race_time = STEP
	ahead.distance = Trials.GATES[-1].y - 1.0
	var largest := 0.0
	for step in 3600:
		behind._pack(STEP / 4, Trials.CRUISE)
		ahead._pack(STEP / 4, Trials.CRUISE)
		for i in 3:
			largest = maxf(largest, absf(behind.rival_distance[i] - ahead.rival_distance[i]))
	t.check(largest < 0.01 and behind.rival_distance[0] >= Trials.GATES[-1].y,
		"rivals keep their own pace from start to finish regardless of player gap (%.2f m)" % largest)
	var grounded := Trials.new(Trials.Site.ISLAND, false)
	var clear := Trials.new(Trials.Site.ISLAND, false)
	for g: Trials in [grounded, clear]:
		g.distance = g.next_pair().y - 0.1
		g.speed = Trials.CRUISE
		g.boat_x = 0.0 if g == grounded else g.next_pair().x
		g.advance(0.25, Vector2.DOWN)
	t.check(grounded.misses == 1 and grounded.speed == 0.0 and clear.score == 1
		and grounded.rival_distance == clear.rival_distance and grounded.race_time == clear.race_time,
		"a miss during a long frame stops only the player and costs the full elapsed time")

func _test_wake_and_charge() -> void:
	for quiet: bool in [false, true]:
		var wake := Trials.new(Trials.Site.ISLAND, quiet)
		var clear := Trials.new(Trials.Site.ISLAND, quiet)
		for g: Trials in [wake, clear]:
			g.boost_meter = 0.0
			g.speed = 12.0
			g.rival_speed[1] = 12.0
		clear.boat_x = -6.0
		for i in 5:
			wake.advance(STEP, Vector2.DOWN)
			clear.advance(STEP, Vector2.DOWN)
		t.check(wake.drafting == 1 and clear.drafting == -1 and wake.boost_meter > clear.boost_meter + 0.04
			and is_equal_approx(wake.speed, clear.speed) and is_equal_approx(wake.distance, clear.distance),
			"riding a wake earns charge without moving the boat for you (reduced %s)" % quiet)
		wake.boost_meter = 0.49
		wake.boost()
		t.check(wake.boost_left == 0.0 and is_equal_approx(wake.boost_meter, 0.49),
			"below the half-tank mark a tap spends nothing")
		wake.boost_meter = 0.5
		wake.boost()
		wake.advance(STEP, Vector2.DOWN)
		t.check(wake.boost_left > 0.0 and wake.boost_meter == 0.0 and wake.drafting == -1,
			"a charge is exactly half a tank and cannot refill from the wake while boosting")
		wake.advance(0.5, Vector2.UP)
		wake.advance(STEP, Vector2.ZERO)
		t.check(wake.boost_left == 0.0 and wake.speed == 0.0, "braking cuts boost without an automatic relaunch")
	var centre := Trials.new(Trials.Site.ISLAND, false)
	var edge := Trials.new(Trials.Site.ISLAND, false)
	for g: Trials in [centre, edge]:
		g.boat_x = g.next_pair().x + (1.2 if g == edge else 0.0)
		g.distance = g.next_pair().y - 0.05
		g.speed = Trials.CRUISE
		g.boost_meter = 0.1
		g.advance(STEP, Vector2.DOWN)
	t.check(centre.score == 1 and edge.score == 1 and centre.streak == 1 and edge.streak == 0
		and centre.boost_meter > edge.boost_meter + 0.07, "centre lines bank more boost than grazing the buoy")
	centre.retry()
	t.check(centre.streak == 0 and centre.clean_flash == 0.0 and centre.score == 1,
		"retry keeps the checkpoint and drops the chain")

func _test_finish_order() -> void:
	# Both hulls cross inside one 120 Hz step. The faster rival ends further
	# forward in both cases, but only wins if its bow actually crossed first.
	for rival_first: bool in [true, false]:
		var g := Trials.new(Trials.Site.ISLAND, false)
		g.score = g.goal() - 1
		g.race_time = 20.0
		g.boat_x = g.next_pair().x
		g.speed = 12.0
		g.distance = g.next_pair().y - 0.06
		g.rival_speed[2] = 24.0
		g.rival_distance[2] = g.next_pair().y - (0.08 if rival_first else 0.15)
		g.advance(STEP, Vector2.DOWN)
		var time := g.race_time
		g.advance(1.0, Vector2.DOWN)
		t.check(g.won and g.place() == int(rival_first) and g.race_time == time
			and absf(time - 20.005) < 0.0002 and g.distance == g.next_pair().y,
			"photo finish orders by crossing time and freezes the log (rival first %s)" % rival_first)

func _button(a: Arcade, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	a.handle(event)

func _test_mouse_helm() -> void:
	var a := Arcade.new()
	root.add_child(a)
	a.setup(Trials.Site.ISLAND, false, true, true)
	var g := a.game
	_button(a, MOUSE_BUTTON_LEFT, true)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(95, 0)
	a.handle(move)
	_ticks(a, 17)
	t.check(g.boat_x > 1.0 and g.speed > 5.0, "drag opens throttle and steers the cutter")
	_button(a, MOUSE_BUTTON_MIDDLE, true)
	_button(a, MOUSE_BUTTON_MIDDLE, false)
	_ticks(a, 2)
	t.check(g.boost_left > 0.0, "middle click boosts during a drag")
	_button(a, MOUSE_BUTTON_RIGHT, true)
	_ticks(a, 26)
	t.check(g.speed == 0.0, "mouse brake wins over held throttle")
	a.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_ticks(a, 10)
	t.check(g.speed == 0.0, "losing focus clears the mouse helm")
	_tap(a, KEY_R)
	_button(a, MOUSE_BUTTON_LEFT, true)
	_ticks(a, 95)
	t.check(g.misses == 1 and g.speed == 0.0 and g.distance == 0.0,
		"holding a drag through a miss cannot relaunch the cutter")
	_button(a, MOUSE_BUTTON_LEFT, false)
	a.free()

func _sort(a: Arcade, replay: bool) -> void:
	var g := a.game
	var first := g.tag()
	t.check(first == (1 if replay else 0) and g.approach == 1.0, "the first case waits at the fork")
	_key(a, ROUTES[first], true, false, true)
	t.check(g.lever == -1 and g.score == 0, "ignore held-key echo on entry")
	_tap(a, ROUTES[(first + 1) % 3])
	_ticks(a, 37)
	t.check(g.misses == 1 and g.tag() == first and g.score == 0 and g.belt == Trials.Belt.FEED,
		"wrong chute returns the same case")
	for i in g.goal():
		if i == 1:
			_tap(a, KEY_R)
			t.check(g.score == 1 and g.approach == 0.0, "retry keeps the first case")
		if i == g.goal() - 1:
			_ticks(a, 90)
			t.check(g.approach == 1.0 and edges == 0, "last case waits for a new lever throw")
		var code: Key = ROUTES[g.tag()]
		if i == 1:
			_tap(a, ROUTES[(g.tag() + 1) % 3])
			_ticks(a, 9)
			t.check(g.approach > 0.0 and g.lever != g.tag(), "a moving case allows a last-minute correction")
		_key(a, code, true, true)
		if i == g.goal() - 1:
			t.check(g.won and edges == 0, "key completes the waiting case between ticks")
			if a.advance(0.0):
				edges += 1
			t.check(edges == 1, "the key-triggered win is delivered on the very next tick")
		_ticks(a, 121)
		_key(a, code, false, true)
		if not t.check(g.score == i + 1, "one throw routes one case"):
			return

func _bridge(a: Arcade) -> void:
	var g := a.game
	_tap(a, KEY_SPACE)
	t.check(g.misses == 1 and g.score == 0 and g.crane == Trials.Crane.CARRY, "no release over open water")
	_key(a, KEY_A, true)
	_ticks(a, 7)
	t.check(g.trolley.x < g.cargo.x and g.cargo_height() > Trials.LIFT, "load lags and rises on the wires")
	_tap(a, KEY_R)
	_key(a, KEY_A, false)
	t.check(g.trolley == Trials.RACK[0] and g.cargo == g.trolley, "restage the swinging load")
	for i in g.goal():
		var direction := signf(g.pad().x - g.trolley.x)
		var key := KEY_LEFT if direction < 0 else KEY_RIGHT
		_key(a, key, true)
		for step in 100:
			if direction * (g.pad().x - g.trolley.x) <= 0.36:
				break
			_ticks(a, 1)
		_key(a, key, false)
		_ticks(a, 18)
		_key(a, KEY_S, true)
		for step in 100:
			if g.pad().y - g.trolley.y <= 0.08:
				break
			_ticks(a, 1)
		_key(a, KEY_S, false)
		_ticks(a, 80)
		if not t.check(g.fitted() and g.steady(), "settle on pad %d using the two axes" % (i + 1)):
			return
		_tap(a, KEY_SPACE)
		_tap(a, KEY_SPACE)
		_ticks(a, 79)
		if not t.check(g.score == i + 1, "one lock per container, including repeated Space"):
			return
		var box := a.find_child("Container%d" % i, true, false) as Node3D
		var pad: Vector2 = Trials.PADS[i]
		t.check(box != null and box.position == Vector3(pad.x, 0, pad.y), "the placed span stays on its pad")

func _sail(a: Arcade) -> void:
	var g := a.game
	_key(a, KEY_W, true)
	_ticks(a, 145)
	t.check(g.misses == 1 and g.score == 0 and g.speed == 0.0 and g.distance == 0.0,
		"straight ahead misses and held throttle cannot relaunch")
	_key(a, KEY_W, false)
	_key(a, KEY_UP, true)
	_ticks(a, 19)
	_key(a, KEY_UP, false)
	_key(a, KEY_DOWN, true)
	_ticks(a, 14)
	_key(a, KEY_DOWN, false)
	t.check(g.distance > 0.0 and g.speed == 0.0, "the brake brings the boat to rest")
	_tap(a, KEY_R)
	_key(a, KEY_W, true)
	var rudder := 0
	var retried := false
	for step in 1100:
		if g.won or g.misses > 2:
			break
		if g.score == 1 and not retried:
			_tap(a, KEY_R)
			_key(a, KEY_W, false)
			t.check(g.score == 1 and g.distance > Trials.GATES[0].y and g.speed == 0.0,
				"retry starts beyond the cleared buoys")
			var checkpoint := g.distance
			_key(a, KEY_W, true)
			_ticks(a, 128)
			_key(a, KEY_W, false)
			t.check(g.score == 1 and g.misses == 2 and g.distance == checkpoint and g.speed == 0.0,
				"missing the arch returns to the last safe mark")
			_key(a, KEY_W, true)
			retried = true
			rudder = 0
		var gap := g.next_pair().x - g.boat_x
		var steer := 0 if absf(gap) < 0.72 else int(signf(gap))
		if steer != rudder:
			if rudder:
				_key(a, KEY_A if rudder < 0 else KEY_D, false)
			if steer:
				_key(a, KEY_A if steer < 0 else KEY_D, true)
			rudder = steer
		_ticks(a, 1)
	_key(a, KEY_W, false)
	t.check(retried and g.misses == 2 and g.won and g.distance >= Trials.GATES[-1].y,
		"pilot through both sea arches to the island")

func _test_boat_race_dynamics() -> void:
	# 1. Boost response and reduced-motion camera comfort.
	for quiet: bool in [false, true]:
		var a := Arcade.new()
		root.add_child(a)
		a.setup(Trials.Site.ISLAND, false, false, quiet)
		var g := a.game
		var cam := root.get_camera_3d()
		var base_fov := cam.fov
		_key(a, KEY_W, true)
		_ticks(a, 18)
		var pre_speed := g.speed
		_tap(a, KEY_SPACE)
		_ticks(a, 12)
		_key(a, KEY_W, false)
		t.check(g.boost_left > 0.0 and g.speed > pre_speed + 3.0,
			"boat boost accelerates sharply via Space (%s)" % ("reduced" if quiet else "full"))
		if quiet:
			t.check(is_equal_approx(cam.fov, base_fov),
				"boat reduced motion keeps camera FOV steady during boost")
		else:
			t.check(cam.fov > base_fov + 2.0,
				"boat full motion widens camera FOV smoothly during boost")
		a.free()

	# 2. Independent rivals, overtakes, risk features (rings + rollers), and casual autopilot win.
	var a := Arcade.new()
	root.add_child(a)
	a.setup(Trials.Site.ISLAND, false, false, false)
	var g := a.game
	g.use_harbour()
	# Verify rivals advance independently even when player stops mid-race.
	_key(a, KEY_W, true)
	_ticks(a, 20)
	_key(a, KEY_W, false)
	_key(a, KEY_S, true)
	_ticks(a, 15)
	_key(a, KEY_S, false)
	var stopped_dist := g.distance
	var r_before := g.rival_distance.duplicate()
	_ticks(a, 90)
	var all_rivals_moved := true
	for i in 3:
		if g.rival_distance[i] - r_before[i] < 25.0:
			all_rivals_moved = false
	t.check(is_equal_approx(g.distance, stopped_dist) and all_rivals_moved and not g.won,
		"boat rivals race independently when the player stops and idle player never wins")
	a.free()

	# Full harbour run with simple competent autopilot hitting boost, current rings, and wake rollers.
	var race := Arcade.new()
	root.add_child(race)
	race.setup(Trials.Site.ISLAND, false, false, false, race)
	var sim := race.game
	_key(race, KEY_W, true)
	var rudder := 0
	var max_rival_x_spread := 0.0
	var max_rival_dist_spread := 0.0
	var prev_place := -1
	var place_changes := 0
	var ring_triggered := false
	var roller_launched := false
	var roller_landed := false
	var mistake_seen := false
	for step in 1800:
		if sim.won or sim.misses > 0:
			break
		var target_x := sim.next_pair().x
		if sim.score > 0 and sim.score < sim.goal():
			var feat := sim.feature_at(sim.score)
			var to_feat := feat.y - sim.distance
			if to_feat > 0.5 and to_feat < 12.0:
				target_x = feat.x
		var gap := target_x - sim.boat_x
		var steer := 0 if absf(gap) < 0.55 else int(signf(gap))
		if steer != rudder:
			if rudder:
				_key(race, KEY_A if rudder < 0 else KEY_D, false)
			if steer:
				_key(race, KEY_A if steer < 0 else KEY_D, true)
			rudder = steer
		if sim.score >= 1 and sim.boost_meter >= 0.55 and sim.boost_left <= 0.0 and absf(gap) < 1.2:
			_tap(race, KEY_SPACE)
		race.advance(STEP)
		if sim.ring_flash > 0.1:
			ring_triggered = true
		if sim.boat_air > 0.25:
			roller_launched = true
		if roller_launched and sim.boat_air == 0.0 and sim.splash_left > 0.0:
			roller_landed = true
		var min_rx := INF
		var max_rx := -INF
		var min_rd := INF
		var max_rd := -INF
		var place := 0
		for i in 3:
			var rd := sim.rival_distance[i]
			var rx := sim.rival_x(i, rd)
			min_rx = minf(min_rx, rx)
			max_rx = maxf(max_rx, rx)
			min_rd = minf(min_rd, rd)
			max_rd = maxf(max_rd, rd)
			if rd > sim.distance:
				place += 1
			if sim.rival_mistake[i] > 0.4:
				mistake_seen = true
		max_rival_x_spread = maxf(max_rival_x_spread, max_rx - min_rx)
		max_rival_dist_spread = maxf(max_rival_dist_spread, max_rd - min_rd)
		if prev_place != -1 and place != prev_place:
			place_changes += 1
		prev_place = place
	_key(race, KEY_W, false)
	if rudder:
		_key(race, KEY_A if rudder < 0 else KEY_D, false)
	t.check(sim.won and sim.misses == 0,
		"simple boat autopilot completes full harbour race cleanly without misses")
	t.check(sim.goal() == 32 and sim.place() == 0 and sim.race_time > 0.0,
		"taking rings and rollers can win the full harbour race")
	race.screen.result("Return to the hall")
	t.check(race.screen.accessibility_name.contains("1st") and race.screen.accessibility_name.contains("Return to the hall")
		and race.screen.accessibility_name.contains("%.2f s" % sim.race_time),
		"host reward keeps the placing and finish time")
	t.check(max_rival_x_spread > 2.5 and max_rival_dist_spread > 4.0 and mistake_seen,
		"boat rivals take varied independent lines and make small mistakes")
	t.check(place_changes >= 2,
		"boat race produces real overtakes between player and rivals (got %d)" % place_changes)
	t.check(ring_triggered and roller_launched and roller_landed,
		"boat risk features trigger current ring boost and wake roller jump/landing")
	race.free()
