extends SceneTree
## Focused fixture for the three Midnight Express minigames.
## Exercises host placement at y=640, local-space Camera3D and CanvasLayer 11
## ownership, exit/retry/replay semantics, note(tier) signal bounds, input-driven
## win reporting with advance(0.0), no auto-win when idle, failure & retry paths,
## and full playable completion on both presets for Clocktower Junction,
## The Velvet Limited (Suitcase 101), and Summit Run.

const Fixture = preload("res://verify/focused/fixture.gd")
const Arcade = preload("res://game/scale/activities/express/arcade.gd")
const Trials = preload("res://game/scale/activities/express/trials.gd")

const DT := 1.0 / 60.0
const HOST_OFFSET := Vector3(0.0, 640.0, 0.0)

var t := Fixture.new("works-express")


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()


func _key(code: Key, pressed: bool, echo := false, shift := false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	ev.echo = echo
	ev.shift_pressed = shift
	return ev


func _tap(a: Arcade, code: Key, shift := false) -> bool:
	var out := a.handle(_key(code, true, false, shift))
	a.handle(_key(code, false, false, shift))
	return out


func _open_site(site: int, replay := false, low := false, reduced := false) -> Arcade:
	var a := Arcade.new()
	a.position = HOST_OFFSET
	root.add_child(a)
	a.setup(site, replay, low, reduced)
	t.check(a._view.position == Vector3.ZERO, "site %d stage stays at local zero" % site)
	t.check(a._view.camera.current, "site %d owns current Camera3D" % site)
	t.check(a._view.camera.global_position.distance_to(HOST_OFFSET) < 40.0,
		"site %d camera stays near host offset y=640" % site)
	t.check(a._layer.layer == 11 and a.screen.get_parent() == a._layer,
		"site %d owns CanvasLayer 11 HUD" % site)
	t.check(not a.game.won and not a.game.failed, "site %d starts uncompleted" % site)
	t.check(not _tap(a, KEY_E) and not _tap(a, KEY_ENTER) and not _tap(a, KEY_KP_ENTER),
		"site %d ignores E and Enter before win" % site)
	t.check(not a.handle(_key(KEY_ESCAPE, true, true)), "site %d ignores echo Escape" % site)
	t.check(a.handle(_key(KEY_ESCAPE, true)), "site %d exits on Escape any time" % site)
	a.handle(_key(KEY_ESCAPE, false))
	t.check(not a.advance(0.0), "site %d advance(0.0) stays false before win" % site)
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


func _test_junction(low := false, reduced := false) -> void:
	var label := "low/reduced" if low and reduced else "full"
	var a := _open_site(Trials.Site.JUNCTION, false, low, reduced)
	var notes: Array[int] = []
	a.note.connect(func(tier: int) -> void: notes.append(tier))
	# Dispatching without setting switches routes to the WRONG depot (no accidental win).
	t.check(not _tap(a, KEY_SPACE), "junction dispatch never requests exit")
	var wrong_won := false
	for _i in 420:
		if a.advance(DT):
			wrong_won = true
		if a.game.misses > 0 and a.game.train_phase == Trials.TrainPhase.STAGED:
			break
	t.check(not wrong_won and a.game.misses == 1 and a.game.score == 0 and not a.game.won,
		"unswitched dispatch misses and reverses cleanly without winning (%s)" % label)
	# Retry via R restores clean attempt state.
	t.check(not _tap(a, KEY_R), "R retries junction without exiting (%s)" % label)
	t.check(a.game.misses == 0 and a.game.score == 0 and a.game.switches[0] == 0 and a.game.switches[1] == 0 and a.game.switches[2] == 0,
		"R resets junction switches and counters (%s)" % label)
	# Route all 4 missing luggage parcels via real keyboard switch throws + Space dispatch.
	# Parcel targets: 1 (0,1,x), 3 (1,x,1), 2 (1,x,0), 0 (0,0,x).
	var win_ticks := 0
	for p_idx in Trials.PARCEL_TARGETS.size():
		var target_depot: int = Trials.PARCEL_TARGETS[p_idx]
		var want_fork: int = target_depot >> 1
		var want_branch: int = target_depot % 2
		if a.game.switches[0] != want_fork:
			t.check(not _tap(a, KEY_1), "lever 1 key never exits")
		var branch_sw := 2 if want_fork == 1 else 1
		var branch_key := KEY_3 if want_fork == 1 else KEY_2
		if a.game.switches[branch_sw] != want_branch:
			t.check(not _tap(a, branch_key), "branch lever key never exits")
		t.check(a.game.active_route() == target_depot,
			"switches point to parcel %d target depot (%s)" % [p_idx + 1, label])
		# Dispatch and hold Space for steam speed.
		a.handle(_key(KEY_SPACE, true))
		for _step in 360:
			if a.advance(DT):
				win_ticks += 1
			if a.game.won or (p_idx < Trials.PARCEL_TARGETS.size() - 1 and a.game.score > p_idx and a.game.train_phase == Trials.TrainPhase.STAGED):
				break
		a.handle(_key(KEY_SPACE, false))
	t.check(a.game.won and a.game.score == Trials.PARCEL_TARGETS.size(),
		"junction delivers all 4 parcels (%s)" % label)
	t.check(win_ticks == 1, "junction advance returns true ONCE on win (%s)" % label)
	t.check(not a.advance(0.0) and not a.advance(DT),
		"junction advance stays false after win (%s)" % label)
	t.check(notes.has(4), "junction emits tier-4 note on win (%s)" % label)
	var tiers_ok := true
	for tier in notes:
		if tier < 1 or tier > 4:
			tiers_ok = false
	t.check(tiers_ok, "all junction note tiers stay in 1..4 (%s)" % label)
	t.check(_tap(a, KEY_E) and _tap(a, KEY_ENTER), "junction exits on E and Enter after win (%s)" % label)
	a.free()


func _test_velvet(low := false, reduced := false) -> void:
	var label := "low/reduced" if low and reduced else "full"
	var a := _open_site(Trials.Site.VELVET, false, low, reduced)
	var notes: Array[int] = []
	a.note.connect(func(tier: int) -> void: notes.append(tier))
	_test_hints(label, low, reduced)
	# Attempt blocked slide on Suitcase 101 directly into Emerald Wardrobe (no move, no win).
	t.check(not _tap(a, KEY_D), "blocked slide never exits")
	t.check(a.game.moves == 0 and not a.game.won, "blocked slide on Suitcase 101 does not move or win (%s)" % label)
	# Space jumps focus directly to the blocking Emerald Wardrobe (#2), then back to 101.
	_tap(a, KEY_SPACE)
	t.check(a.game.selected_trunk == 1, "Space focuses blocking trunk (%s)" % label)
	_tap(a, KEY_SPACE)
	t.check(a.game.selected_trunk == 0, "Space returns focus to Suitcase 101 (%s)" % label)
	# Test Undo (Z) and Retry (R).
	_tap(a, KEY_6)
	_tap(a, KEY_A)
	t.check(a.game.moves == 1 and int(a.game.trunks[5]["x"]) == 0, "Ivory Hatbox slides left cleanly (%s)" % label)
	_tap(a, KEY_Z)
	t.check(a.game.moves == 0 and int(a.game.trunks[5]["x"]) == 1, "Z undoes last trunk slide (%s)" % label)
	_tap(a, KEY_6)
	_tap(a, KEY_A)
	_tap(a, KEY_R)
	t.check(a.game.moves == 0 and a.game.selected_trunk == 0 and int(a.game.trunks[5]["x"]) == 1,
		"R resets Velvet Limited board cleanly (%s)" % label)
	# Execute complete 8-slide physical solution using real keyboard events:
	# [trunk_key, dir_key, repeat_count]
	var plan := [
		[KEY_3, KEY_D, 1], # Navy Steamer (2): (2,4) -> (3,4)
		[KEY_4, KEY_D, 1], # Mahogany Crate (3): (2,5) -> (3,5)
		[KEY_2, KEY_S, 2], # Emerald Wardrobe (1): (2,1) -> (2,3)
		[KEY_1, KEY_D, 4], # Suitcase 101 (0): (0,2) -> (4,2) EXIT!
	]
	for step_idx in plan.size():
		var item: Array = plan[step_idx]
		var trunk_key: Key = item[0]
		var dir_key: Key = item[1]
		var reps: int = int(item[2])
		t.check(not _tap(a, trunk_key), "trunk select key never exits")
		for r in reps:
			var is_final := step_idx == plan.size() - 1 and r == reps - 1
			t.check(not _tap(a, dir_key), "trunk slide key never requests exit")
			if is_final:
				t.check(a.game.won, "final slide of Suitcase 101 wins inside handle(event) (%s)" % label)
				t.check(a.advance(0.0), "advance(0.0) returns true ONCE for input-driven Velvet win (%s)" % label)
				t.check(not a.advance(0.0) and not a.advance(DT),
					"subsequent advances stay false after Velvet win (%s)" % label)
			else:
				t.check(not a.game.won and not a.advance(0.0),
					"intermediate trunk slide does not win (%s)" % label)
				a.advance(DT)
	t.check(a.game.won and a.game.moves == 8, "Velvet Limited solved cleanly in 8 moves (%s)" % label)
	t.check(notes.has(4), "Velvet Limited emits tier-4 note on win (%s)" % label)
	t.check(_tap(a, KEY_E) and _tap(a, KEY_ENTER), "Velvet Limited exits on E and Enter after win (%s)" % label)
	a.free()


func _test_hints(label: String, low: bool, reduced: bool) -> void:
	var guide := _open_site(Trials.Site.VELVET, false, low, reduced)
	# Following the hints alone solves it, and one appears by itself when idle.
	var began := Time.get_ticks_usec()
	var slides := 0
	while not guide.game.won and slides < 20:
		var hint: Array = guide.game.velvet_hint()
		if hint.is_empty():
			break
		var trunk: Dictionary = guide.game.trunks[hint[0]]
		guide.game.select_trunk(hint[0])
		guide.game.velvet_direction(Vector2i(hint[1], 0) if trunk["horiz"] else Vector2i(0, hint[1]))
		slides += 1
	print("HINT all %d took %.1f ms" % [slides, (Time.get_ticks_usec() - began) / 1000.0])
	t.check(guide.game.won and slides == 8, "hints lead to the shortest way out (%s)" % label)
	guide.game.reset()
	for _i in ceili((Trials.HINT_AFTER + 0.2) / DT):
		guide.advance(DT)
	t.check(guide.game.feedback.begins_with("Hint") and guide.game.moves == 0 and not guide.game.won,
		"an idle player gets the next slide (%s)" % label)
	guide.game.reset()
	guide.free()


func _test_summit(low := false, reduced := false) -> void:
	var label := "low/reduced" if low and reduced else "full"
	var a := _open_site(Trials.Site.SUMMIT, false, low, reduced)
	var notes: Array[int] = []
	a.note.connect(func(tier: int) -> void: notes.append(tier))
	# There is no clock to lose against. A slow driver still arrives.
	a.handle(_key(KEY_W, true))
	a.advance(DT)
	a.handle(_key(KEY_W, false))
	var idle_won := false
	for _i in ceili(70.0 / DT):
		idle_won = a.advance(DT) or idle_won
	t.check(not idle_won and not a.game.failed and not a.game.won,
		"a minute of waiting neither fails nor wins the summit (%s)" % label)
	t.check(not _tap(a, KEY_R), "R retries summit without exiting (%s)" % label)
	t.check(not a.game.failed and is_zero_approx(a.game.cart_s), "R resets the viaduct start (%s)" % label)
	_test_plain_drive(label, low, reduced)
	# Drive Rail Collector up the viaduct steering around drifts, then air-brake inside Mountain Station bay!
	var held_w := false
	var held_a := false
	var held_d := false
	var held_brake := false
	var win_ticks := 0
	var brake_start_s := 206.0 if reduced else 204.5
	for _frame in 2600:
		var want_brake := a.game.cart_s >= brake_start_s
		var want_w := not want_brake
		# Look ahead for nearest snow/confetti drift and steer cleanly to open lane.
		var desired_lat := 0.0
		if a.game.cart_s < Trials.BAY_S_MIN - 8.0:
			for spec in Trials.DRIFT_SPECS:
				var ds := float(spec[0]) - a.game.cart_s
				if ds > -1.0 and ds < 16.0:
					var dlat := float(spec[1])
					desired_lat = -2.6 if dlat >= 0.0 else 2.6
					break
		var lat_err := desired_lat - a.game.cart_lat
		var want_d := lat_err > 0.35 and not want_brake
		var want_a := lat_err < -0.35 and not want_brake
		if want_w != held_w:
			a.handle(_key(KEY_W, want_w))
			held_w = want_w
		if want_brake != held_brake:
			a.handle(_key(KEY_SPACE, want_brake))
			held_brake = want_brake
		if want_d != held_d:
			a.handle(_key(KEY_D, want_d))
			held_d = want_d
		if want_a != held_a:
			a.handle(_key(KEY_A, want_a))
			held_a = want_a
		if a.advance(DT):
			win_ticks += 1
		if a.game.won or a.game.failed:
			break
	if held_w:
		a.handle(_key(KEY_W, false))
	if held_brake:
		a.handle(_key(KEY_SPACE, false))
	if held_a:
		a.handle(_key(KEY_A, false))
	if held_d:
		a.handle(_key(KEY_D, false))
	t.check(a.game.won and a.game.in_delivery_bay() and a.game.arch_passed == Trials.ARCH_STATIONS.size(),
		"summit drives through arches and brakes inside Mountain Station bay (%s)" % label)
	t.check(win_ticks == 1, "summit advance returns true ONCE on delivery (%s)" % label)
	t.check(not a.advance(0.0) and not a.advance(DT),
		"summit advance stays false after win (%s)" % label)
	t.check(notes.has(4), "summit emits tier-4 note on win (%s)" % label)
	t.check(_tap(a, KEY_E) and _tap(a, KEY_ENTER), "summit exits on E and Enter after win (%s)" % label)
	a.free()


func _test_plain_drive(label: String, low: bool, reduced: bool) -> void:
	var plain := _open_site(Trials.Site.SUMMIT, false, low, reduced)
	# W held, then let go in the bay, no brake key. Calm motion needs no steering;
	# otherwise the bends want a hand on A and D.
	plain.handle(_key(KEY_W, true))
	var plain_won := false
	var held := 0
	for _i in ceili(60.0 / DT):
		var want := 0
		if not reduced and absf(plain.game.cart_lat) > 0.9:
			want = KEY_A if plain.game.cart_lat > 0.0 else KEY_D
		if want != held:
			if held:
				plain.handle(_key(held, false))
			if want:
				plain.handle(_key(want, true))
			held = want
		plain_won = plain.advance(DT) or plain_won
		if plain.game.in_delivery_bay():
			plain.handle(_key(KEY_W, false))
		if plain_won:
			break
	print("SUMMIT plain drive %.1f s" % plain.game.cart_clock)
	t.check(plain_won and plain.game.cart_clock < 32.0, "holding W and letting go in the bay is enough (%s)" % label)
	plain.handle(_key(KEY_W, false))
	plain.free()
	if reduced:
		return
	# W alone no longer delivers the suitcase: the bends carry it to the rail.
	var lazy := _open_site(Trials.Site.SUMMIT, false, low, reduced)
	lazy.handle(_key(KEY_W, true))
	var scraped := 0
	for _i in ceili(40.0 / DT):
		lazy.advance(DT)
		scraped += int(absf(lazy.game.cart_lat) >= Trials.DRIVE_MAX_LAT)
		if lazy.game.in_delivery_bay():
			lazy.handle(_key(KEY_W, false))
	print("SUMMIT W alone: won %s, %.1f s on the rail, at %.0f m" % [lazy.game.won, scraped * DT, lazy.game.cart_s])
	t.check(scraped * DT > 2.0 and lazy.game.cart_s > Trials.BAY_S_MIN, "without steering the Collector scrapes the rail but never sticks")
	lazy.handle(_key(KEY_W, false))
	lazy.free()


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


func _click(a: Arcade, point: Vector2, pressed: bool) -> bool:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = pressed
	return a.handle(event)


func _pointer_games() -> void:
	var a := _open_site(Trials.Site.JUNCTION)
	for i in 3:
		var knob: Vector3 = a._view._junction._levers[i].to_global(Vector3.UP * 0.52)
		var point := a._view.camera.unproject_position(knob)
		_click(a,point,true)
		_click(a,point,false)
		t.check(a.game.switches[i] == 1,"click visible lever %d" % i)
	_click(a,Vector2(5,5),true)
	t.check(a._steam and a.game.train_phase != Trials.TrainPhase.STAGED,"click away from a lever dispatches")
	_click(a,Vector2(5,5),false)
	t.check(not a._steam,"release ends steam")
	a.free()
	a = _open_site(Trials.Site.VELVET)
	var wins := 0
	for move in 8:
		var hint := a.game.velvet_hint()
		if hint.is_empty():
			break
		var index: int = hint[0]
		var from: Vector2 = a._view._velvet.trunk_center(index)
		var delta: Vector2 = a._view._velvet.slide_axis(index,a.game.trunks[index].horiz)*hint[1]
		var down := from + delta*0.32 if move%2 else from
		_click(a,down,true)
		_click(a,down if move%2 else from+delta,false)
		t.check(a.game.moves == move+1,"tap or drag a visible suitcase %d" % move)
		for frame in 26:
			if a.advance(DT):
				wins += 1
	t.check(wins==1 and _click(a,Vector2.ZERO,true),"pointer solution wins once and exits")
	a.free()
	a = _open_site(Trials.Site.SUMMIT,false,true,true)
	var center := root.get_visible_rect().get_center()
	_click(a,center,true)
	for frame in 2200:
		if a.game.in_delivery_bay():
			_click(a,center,false)
		if a.advance(DT):
			break
	t.check(a.game.won,"mouse drive and release in the station")
	a.free()


func _run() -> void:
	_pointer_games()
	_test_no_auto_win()
	_test_junction(false, false)
	_test_junction(true, true)
	_test_velvet(false, false)
	_test_velvet(true, true)
	_test_summit(false, false)
	_test_summit(true, true)
	_test_modes()
	t.finish(self)
