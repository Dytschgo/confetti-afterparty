extends "res://verify/focused/room_gallery.gd"
## What an autosave costs the picture, at rest and while a load is landing.
## Headless. Options of room_gallery.gd.


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.0)
	_unpause()
	game.set_physics_process(false)
	_measure("rest")
	var field = game.field
	if field.waves:
		field.release_wave()
		await _wait(0.6)
		var t := Time.get_ticks_usec()
		var got: PackedInt32Array = field.land(0.02)
		print("PULL room=%d first landing %.1f ms (%d columns)" % [room, (Time.get_ticks_usec()-t)/1000.0, got.size()])
		t = Time.get_ticks_usec()
		game.view.arrive(got)
		print("PULL room=%d arrive %.1f ms" % [room, (Time.get_ticks_usec()-t)/1000.0])
		_measure("landing")
	quit()


func _measure(label: String) -> void:
	for i in 3:
		var t := Time.get_ticks_usec()
		var data: Dictionary = game.field.snapshot()
		var t1 := Time.get_ticks_usec()
		game._room_snapshot()
		var t2 := Time.get_ticks_usec()
		game.dirty = true
		game.save_failed = false
		game._save_during_play()
		var t3 := Time.get_ticks_usec()
		while journey.autosaving() and not journey.autosave_ready():
			OS.delay_msec(1)
		var t4 := Time.get_ticks_usec()
		var fine: bool = game._finish_autosave()
		print("PULL room=%d %s field=%.1f room=%.1f autosave=%.1f finish=%.1f ok=%s columns=%d" % [room, label, (t1-t)/1000.0, (t2-t1)/1000.0, (t3-t2)/1000.0, (Time.get_ticks_usec()-t4)/1000.0, fine, hash(data.columns)])
