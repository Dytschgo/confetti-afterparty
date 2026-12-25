extends "res://verify/focused/room_gallery.gd"
## What one game tick costs while vacuuming the Aurora hall, part by part.
##   python scripts/gpu_run.py --seconds 40 -- --resolution 1600x900 \
##     --script res://verify/focused/aurora_tick.gd -- --save-dir=<empty> --out=<dir>
var sums := {}

func _time(label: String, call: Callable) -> void:
	var t := Time.get_ticks_usec()
	call.call()
	if not sums.has(label): sums[label] = []
	sums[label].append((Time.get_ticks_usec()-t)/1000.0)

func _run() -> void:
	room = 7
	journey = _prepare()
	journey.previous = 10
	set_meta("journey_session",journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.5)
	game.automated = true
	game.playing = true
	var d := 1.0/60.0
	for i in 420:
		var at := Vector2(-8.76+i*0.02,9.0-i*0.035)
		game.eye.position = Vector3(at.x,1.64+game.field.footing(at),at.y)
		game.eye.rotation = Vector3(-0.45,0.3*sin(i*0.05),0)
		if i%6 == 0:
			_time("sweep",func(): game._sweep(false))
		var mouth: Vector3 = game.flight_target()
		_time("view.animate",func(): game.view.animate(d,mouth))
		_time("show",func(): game.aurora_show.tick(d))
		_time("deliveries",func(): game.deliveries.tick(d))
		_time("hud",func(): game._update_hud())
		_time("target",func(): game._show_target(true,false))
		_time("link",func(): game.link.tick(d))
		_time("room",func(): game.room.advance(d) if game.room.has_method("advance") else null)
		_time("audio",func(): game._audio.tick(d,game.tour,0,false,0.0,game.organ,game.eye))
		_time("airflow",func(): game.tool.animate_airflow(d,game.eye.global_position,false))
		_time("upgrades",func(): game.upgrades.animate(d,true,false))
		_time("ring",func(): game.void_ring.advance(d,mouth,true,false))
		await physics_frame
	for label: String in sums:
		var s: Array = sums[label]
		s.sort()
		print("TICK %-14s p50 %.2f p95 %.2f max %.2f" % [label,s[s.size()/2],s[int(s.size()*0.95)],s[-1]])
	quit()
