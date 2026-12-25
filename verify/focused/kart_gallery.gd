extends "res://verify/focused/room_gallery.gd"
## The Rooftop Circuit as the player sees it, in the real hall. Real renderer:
##   python scripts/gpu_run.py --seconds 60 -- --resolution 1600x900 \
##     --script res://verify/focused/kart_gallery.gd -- --save-dir=<empty> --out=<dir> \
##     --room=5 --at=0,2.5,9,30 [--burst=8] [--time=30] [--low] [--calm]
## --at: seconds of the race to photograph. --burst: that many pictures from
## each, 1/15 s apart. --time: only race that many seconds and time the frames.
## A simple driver holds the keys.
var marks: Array[float] = [0.5, 5.0, 14.0, 30.0]
var burst := 1
var still := false
var race_for := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			marks.assign(Array(a.trim_prefix("--at=").split(",")).map(func(s): return float(s)))
		elif a.begins_with("--burst="): burst = int(a.trim_prefix("--burst="))
		elif a.begins_with("--time="): race_for = float(a.trim_prefix("--time="))
		elif a == "--calm": still = true
	super()


func _hold(attempt, code: Key, on: bool) -> void:
	if on != attempt._down.has(code):
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = on
		attempt.handle(e)


func _drive(attempt, tick: int) -> void:
	var race = attempt.game.race
	var me = race.karts[0]
	_hold(attempt, KEY_W, true)
	if tick % 5 == 0:
		var ahead: float = me.metres + 6.0 + maxf(4.0, me.pace()) * 0.55
		var error: float = me.forward().angle_to(race.track.at(ahead, race.track.line_at(ahead) * 0.85) - me.pos)
		_hold(attempt, KEY_D, error > 0.05)
		_hold(attempt, KEY_A, error < -0.05)
	var bend: float = absf(race.track.bend_at(me.metres + 14.0))
	_hold(attempt, KEY_SHIFT, bend > 0.026 or me.drift != 0 and bend > 0.018)
	_hold(attempt, KEY_SPACE, me.cells >= 1.0 and me.boost <= 0.0 and race.track.pace_at(me.metres + 30.0) > 45.0 and tick % 40 == 0)


## Drives at the speed of the clock and prints how long the frames take.
func _real_time(attempt) -> void:
	var spent: Array[float] = []
	var owed := 0.0
	var before := Time.get_ticks_usec()
	var tick := 0
	while tick < race_for * 60.0:
		await process_frame
		var now := Time.get_ticks_usec()
		var delta := (now - before) / 1000000.0
		before = now
		if tick > 60:
			spent.append(delta * 1000.0)
		owed += minf(delta, 0.1)
		while owed >= 1.0 / 60.0:
			owed -= 1.0 / 60.0
			_drive(attempt, tick)
			attempt.advance(1.0 / 60.0)
			tick += 1
		attempt.draw(owed * 60.0, delta)
	spent.sort()
	print("KART frames n=%d p50=%.2f p95=%.2f p99=%.2f max=%.1f ms" % [spent.size(), spent[spent.size() / 2],
		spent[int(spent.size() * 0.95)], spent[int(spent.size() * 0.99)], spent[-1]])


func _run() -> void:
	journey = _prepare()
	if still:
		journey.hotel.settings["reduce_motion"] = true
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.5)
	_unpause()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(0.4)
	game.automated = true
	var arcade = game.arcade
	var stand: Vector2 = arcade._floor.landmarks["site_1"]
	game.eye.position = Vector3(stand.x, game.eye.position.y, stand.y)
	game.eye.look_at(arcade._floor.targets[1])
	arcade.try_enter()
	var attempt = arcade._attempt
	attempt.set_process(false)
	var tick := 0
	if race_for > 0.0:
		await _real_time(attempt)
		quit()
		return
	for mark in marks:
		while tick < int(mark * 60.0):
			_drive(attempt, tick)
			attempt.advance(1.0 / 60.0)
			attempt.draw(1.0, 1.0 / 60.0)
			tick += 1
		for i in burst:
			await _wait(0.03)
			await _shot("t%05.1f_%02d" % [mark, i], i == 0)
			for k in 4:
				_drive(attempt, tick)
				attempt.advance(1.0 / 60.0)
				attempt.draw(1.0, 1.0 / 60.0)
				tick += 1
	quit()
