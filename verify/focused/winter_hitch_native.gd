extends "res://verify/focused/winter_play_shots.gd"
## Longest frame at each new moment in the Winter Garden: springs, pumps, the
## glass and the bloom. Run with gpu_run.py --exclusive, options as its parent.

func _part(label: String, seconds: float) -> void:
	await _wait(seconds)
	var s := times.duplicate()
	s.sort()
	print("HITCH part=%s n=%d p50=%.2f p95=%.2f max=%.1f" % [label,s.size(),s[s.size()/2],s[int(s.size()*0.95)],s[-1]])
	times.clear()

func _run() -> void:
	journey = _prepare()
	set_meta("journey_session",journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(4.0)
	_unpause()
	works = game.press.works
	_look_from(Vector2(0.6,7.6),Vector3(-1.5,1.0,0))
	await _wait(2.0)
	times.clear()
	await _part("quiet",3.0)
	for i in 4:
		works._wake(i)
		await _part("spring%d" % i,2.5)
	await _wait(3.0)
	_unpause()
	_look_from(Vector2(-2.7,2.1),Vector3(-3.1,1.25,0))
	await _wait(1.0)
	times.clear()
	for i in 4:
		works._flow[i] = 1.0
	await _wait(2.0)
	times.clear()
	for i in 4:
		for n in 40:
			if works.pressing < 0 and works.pressed & (1 << i):
				break
			game.link.interact()
			if i == 1:
				works.work += 0.1
			await _wait(0.12)
		await _part("juice%d" % i,1.0)
	_look_from(Vector2(2.2,5.2),Vector3(-2.0,2.6,-5.3))
	await _wait(1.0)
	times.clear()
	works._bloom()
	await _part("bloom",9.0)
	quit()
