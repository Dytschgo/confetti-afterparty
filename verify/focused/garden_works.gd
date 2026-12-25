extends "res://verify/focused/room_gallery.gd"
## The Winter Garden's springs, press, juices and bloom, played through in the
## real hall: one goal at a time, a prize for each, and saves of every age.
##   --headless --script res://verify/focused/garden_works.gd -- --save-dir=<empty dir>
const Tests = preload("res://verify/focused/fixture.gd")
const Works = preload("res://game/scale/maps/winter/works.gd")
const Press = preload("res://game/campaign/winter_press.gd")
const Layout = preload("res://game/scale/maps/winter/layout.gd")
var t := Tests.new("garden_works")
var works: Works


func _initialize() -> void:
	save = Tests.arg("save-dir")
	low = Tests.flag("low")
	room = 3
	_run.call_deferred()


func _stand(p: Vector2) -> void:
	game.eye.position = Vector3(p.x, 1.64, p.y)


# Straight off the floor's own books, as a pull would do it.
func _sweep(p: Vector2, radius: float) -> void:
	for n in 400:
		if not game.field._take_disc(Vector3(p.x, 1.6, p.y), Vector3(p.x, 0, p.y), 200000, radius, false):
			break


func _steps(seconds: float) -> void:
	for i in ceili(seconds / 0.1):
		game.press.tick(0.1, game.eye.position)
		journey.boosts.tick(0.1)


func _at(what: String) -> void:
	print("TIME %-8s %.1f s" % [what, Time.get_ticks_msec() / 1000.0])


func _goal() -> String:
	return game.link.goal()


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 10:
		await process_frame
	_unpause()
	await process_frame
	_at("open")
	game.set_process(false)
	game.set_physics_process(false)
	journey.kit.count = 0
	works = game.press.works
	var thaw = game.room.map_view.thaw
	var total: int = game.field.total
	t.check(total == 3000000 and game.field.live_count > 2990000, "the hall holds its three million")
	t.check(works.open == 0 and not works.bloomed and thaw.winter and thaw.crown == 0.0, "the garden starts in winter")
	t.check(_goal() == "Uncover the leaf spring: wider suction", "first goal: " + _goal())
	t.check(works.waypoint() == Layout.SPRINGS[0] and game.link.guidance() != Vector2.ZERO, "the arrow points at the same spring")
	for i in 4:
		t.check(works._full[i] > 5000 and works.cleared(i) < 0.6, "spring %d lies under %d pieces" % [i, works._left[i]])
		for bit in [Layout.PRESS + Vector2(0, 1.1), Layout.SPRINGS[i]]:
			t.check(game.field.walkable(bit) if game.field.has_method("walkable") else true, "open floor at %s" % bit)
	# Walking about must not swap the goal under the player.
	for p in [Vector2(-13, 0), Vector2(13, 0), Vector2(6, -14)]:
		_stand(p)
		_steps(0.9)
	t.check(_goal() == "Uncover the leaf spring: wider suction", "the goal stays put while the player walks")
	t.check(works.prompt(Vector3(-3.1, 1.6, 1.2)).is_empty(), "no pump without juice")
	var before: int = game.field.live_count
	var seen := {}
	for n in 4:
		var i: int = works._target
		t.check(i >= 0 and not seen.has(i), "spring %d comes next" % i)
		seen[i] = true
		_stand(Layout.SPRINGS[i])
		_sweep(Layout.SPRINGS[i], 0.8)
		_steps(0.9)
		t.check(not works.open & (1 << i) and works.cleared(i) > 0.1, "half of it is not enough (%d%%)" % (works.cleared(i) * 100))
		_sweep(Layout.SPRINGS[i], 1.7)
		_steps(0.9)
		t.check(works.open & (1 << i) != 0, "spring %d runs" % i)
		# The sap waits behind paper and the goal says so, never "press" too early.
		_steps(3.0)
		t.check(works.ready_jar() < 0 and works.running() == i and works._dammed[i] > 0.0, "paper dams its sap")
		t.check(_goal().begins_with("Clear the %s channel: sap to the press" % Works.NAMES[i]), "goal: " + _goal())
		t.check(works.waypoint().distance_to(works.sap_at(i)) < 0.01, "the arrow points at the dammed sap")
		var at := Layout.PRESS + Vector2(0, 1.2)
		_stand(at)
		t.check(game.link.prompt().find("press") < 0 and game.link.prompt().find("E  Pump") < 0, "no key before the jar is full")
		for p in works._ways[i]:
			_sweep(p, 0.45)
		_steps(0.9)
		t.check(_goal().begins_with("Follow the %s sap" % Works.NAMES[i]), "goal: " + _goal())
		var asked := false
		for step in 80:
			_steps(0.1)
			var wants := _goal().begins_with("Press the")
			if wants != not game.link.prompt().is_empty():
				asked = true
			if wants:
				break
		t.check(not asked and _goal() == "Press the %s juice: %s" % [Works.NAMES[i], Works.PRIZES[i]], "press goal and key come in the same moment: " + _goal())
		_steps(3.0)
		t.check(thaw.warm_at(Layout.SPRINGS[i]) > 0.99, "its corner thawed")
		var before_sip: float = thaw._budding()
		journey.boosts.clear()
		_squeeze(i)
		t.check(thaw._budding() > before_sip, "the juice brings the garden closer to spring")
		t.check(journey.boosts.has(Works.BOOSTS[i]) and works.pressed & (1 << i) != 0, "its own touch gives the juice")
		t.check(journey.boosts.remaining(Works.BOOSTS[i]) > 40.0, "it lasts %.0f s" % journey.boosts.remaining(Works.BOOSTS[i]))
		_steps(1.0)
		t.check(works._glass.visible and works._charms[i].visible, "the glass rides on the vacuum")
		t.check(game.link.prompt().find("Pump") < 0, "a jar pours once")
		_at("juice %d" % i)
		var saved: Dictionary = JSON.parse_string(JSON.stringify(game.press.snapshot()))
		t.check(Press.valid(game.field, saved, true) and Press.valid_clean_collection(saved), "the save with %s opens" % [saved.works])
	t.check(works.open == 15 and works.pressed == 15, "all four are done")
	if game.link._arch_home():
		t.check(false, "no arch goal with an empty bag")
	t.check(_goal() == "Clean to 75%: the cherry tree blooms", "goal: " + _goal())
	_steps(50.0)
	t.check(not works._glass.visible, "an empty glass leaves the vacuum")
	# A full bag: the station, or the arch when that is the short way.
	journey.kit.count = journey.kit.capacity()
	_stand(Vector2(3.6, 6.4))
	t.check(_goal() == "Unload at the station", "goal near the station: " + _goal())
	_stand(Vector2(-7.4, -4.0))
	t.check(_goal() == "Ride the arch: short way to the station", "goal in the north: " + _goal())
	journey.kit.count = 0
	for x in range(-23, 24, 2):
		for z in range(-17, 11, 2):
			if game.field.live_count > total * 0.2:
				_sweep(Vector2(x, z), 2.0)
	_at("swept")
	t.check(before > game.field.live_count, "swept to %d" % game.field.live_count)
	_steps(1.0)
	t.check(_goal() == "Look up: the cherry tree blooms", "the bloom is the goal while it opens: " + _goal())
	_steps(14.0)
	t.check(works.bloomed and thaw.crown == 1.0 and thaw.season == 1.0, "the cherry blooms at three quarters")
	t.check(journey.boosts.has(Works.FULL_BLOOM), "and makes everything stronger")
	t.check(_goal() == "Clean the floor: open Ocean Terminal", "last goal: " + _goal())
	_at("bloom")
	_old_saves()
	await _reopen()
	t.finish(self)


func _key(code: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


# Each juice as a hand would press it, and the ways that must not work.
func _squeeze(i: int) -> void:
	match i:
		Works.LEAF:
			for pump in 3:
				t.check(game.link.prompt() == "E  Pump the press   ·   %d/3" % pump, "prompt: " + game.link.prompt())
				game.link.interact()
				_steps(0.8)
		Works.ROSE:
			t.check(game.link.prompt().begins_with("E  Hold to squeeze slowly"), "prompt: " + game.link.prompt())
			game.link.interact()
			_steps(1.0)
			t.check(works.work == 0.0, "a tap squeezes no rose")
			_key(KEY_E)
			_steps(1.1)
			var half: float = works.work
			_key(KEY_E, false)
			_steps(0.5)
			t.check(half > 0.4 and works.work < half and works.work > half - 0.2, "let go, the plate creeps back")
			_key(KEY_E)
			_steps(1.6)
			_key(KEY_E, false)
		Works.CITRUS:
			for k in 20:
				if not works._top():
					break
				_steps(0.1)
			t.check("plate is up" in game.link.prompt(), "prompt: " + game.link.prompt())
			game.link.interact()
			_steps(0.6)
			t.check(works.work > 0.05 and works.work < 0.15, "a strike off the swing gives little: %.2f" % works.work)
			for n in 3:
				for k in 30:
					if works._top() and works._stroke < 0.0:
						break
					_steps(0.1)
				t.check(n > 0 or "Strike now" in game.link.prompt(), "prompt: " + game.link.prompt())
				game.link.interact()
				_steps(0.6)
		Works.FROST:
			t.check(game.link.prompt().begins_with("E  Tap to crack the ice") and works._ice.visible, "prompt: " + game.link.prompt())
			for n in 9:
				game.link.interact()
				_steps(0.2)
				if works.pressing < 0:
					break


func _old_saves() -> void:
	var f = game.field
	var rest := {"opened": false, "spent_mask": 0, "active_jar": -1, "pulls_left": 0}
	for change in [{}, {"juices": 0}, {"juices": 63}, {"opened": true}, {"opened": true, "spent_mask": 3},
			{"opened": true, "spent_mask": 1, "active_jar": 0, "pulls_left": 12, "juices": 5},
			{"works": [15, 3, 0]}, {"works": [15.0, 15.0, 1.0]}]:
		var saved := rest.merged(change, true)
		t.check(Press.valid(f, saved, true), "opens %s" % change)
	for change in [{"works": [1, 2, 0]}, {"works": [16, 0, 0]}, {"works": [7, 7, 1]}, {"works": [1, 0]},
			{"works": "x"}, {"works": [1.5, 0, 0]}, {"works": [NAN, 0, 0]}, {"works": {}}, {"juices": 64}]:
		t.check(not Press.valid(f, rest.merged(change, true), true), "refuses %s" % change)


# Leave with two springs open, one drunk, and come back to the same garden.
func _reopen() -> void:
	var saved: Dictionary = game.press.snapshot()
	saved.works = [7, 1, 0]
	saved.juices = 5
	var again := Press.new()
	game.room.add_child(again)
	t.check(again.setup(game.field, low, saved, true), "a half-finished garden opens")
	t.check(again.works.open & 7 == 7 and again.works.pressed == 1, "with its springs running")
	t.check(again.works._jar[1] == 1.0 and again.works._jar[0] == 0.0, "its jars as they were")
	t.check(again.snapshot().juices == 5, "and the old bottles remembered")
	again.queue_free()
	await process_frame
	await process_frame
	t.check(game.upgrades._model.find_children("JuiceGlass*", "", false, false).size() == 1, "no glass is left behind")
