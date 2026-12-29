extends SceneTree
## Films the Midnight Express deliveries from a player's eye, in the real game:
##   python scripts/gpu_run.py --seconds 60 -- --script res://verify/focused/express_timetable.gd -- \
##     --save-dir=<empty dir> --out=<dir> [--part=first|second|last|looks|games|eyes0|eyes1|eyes2|waits] [--low] [--measure]
## Prints one TIMETABLE line per picture. --measure adds p95 and the longest
## frame of the whole arrival (vsync off, use gpu_run.py --exclusive).
const Journey = preload("res://game/campaign/journey.gd")
const Staged = preload("res://verify/fixtures/staged_skills.gd")
var opts := {"part":"first"}
var game: Node
var marks := []
var saved := 0.0
var pipelines := 0
var times: Array[float] = []
var last := 0
var lens := Camera3D.new()

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opts[a.trim_prefix("--").get_slice("=",0)] = a.get_slice("=",1) if "=" in a else "1"
	if not opts.has("out") or not opts.has("save-dir"):
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(opts.out)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH,true)
	process_frame.connect(func() -> void:
		var now := Time.get_ticks_usec()
		times.append((now-last)/1000.0)
		last = now
		if game and opts.has("measure"):
			if game.autosave < saved:
				marks.append("autosave ended in frame %d" % times.size())
			saved = game.autosave
			var built := 0
			for kind in [Performance.PIPELINE_COMPILATIONS_MESH,Performance.PIPELINE_COMPILATIONS_SURFACE,Performance.PIPELINE_COMPILATIONS_DRAW,Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
				built += int(Performance.get_monitor(kind))
			if built != pipelines:
				marks.append("%d pipelines by frame %d" % [built-pipelines,times.size()])
			pipelines = built
		if game and not game.playing and not game.shopping and not (game.arcade and game.arcade.active()):
			game._resume())
	_run.call_deferred()

func _wait(seconds: float) -> void:
	await create_timer(seconds,true,false,true).timeout

func _journey() -> Journey:
	var profile = load("res://game/campaign.gd").new()
	profile.open(opts["save-dir"],true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819,profile.hotel_path)
	profile.check_hotel(hotel)
	var j := Journey.new()
	j.collection = true
	j.open(profile,hotel)
	j.begin()
	j.visited = 2047
	j.kit.cash = 700000000
	if not Staged.equipment(j,{"vacuum":1,"motor":11,"bag":13,"pull":4}):
		return null
	hotel.settings["low_graphics"] = opts.has("low")
	hotel.settings["reduce_motion"] = opts.has("calm")
	j._select(10)
	if opts.has("from"):
		j.previous = int(opts.from)
	return j

## Leave this share of the hall on the floor, without a bag or a receipt.
func _clear(share: float) -> void:
	var field = game.field
	field.gather(game.eye.position,maxi(0,field.floor_left()-int(field.total*share)))
	game.tour.removed = field.total-field.live_count
	game.view._dirty.fill(1)
	if game.view._contact_texture:
		game.view._rebuild_contact()
	game.view._refresh_chunks()

func _see(at: Vector3, target: Vector3, fov := 75.0) -> void:
	lens.transform = Transform3D(Basis.looking_at(at.direction_to(target)),at)
	lens.fov = fov
	lens.make_current()

func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(opts.out.path_join("%s_%s.png" % [opts.part,label]))
	print("TIMETABLE %s_%s goal='%s' board='%s' floor=%d draws=%d prims=%d" % [opts.part,label,game.link.goal(),game.room.map_view.station.board.text,
		game.field.floor_left(),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])

func _run() -> void:
	var j := _journey()
	if not j:
		quit(1)
		return
	set_meta("journey_session",j)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.2)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game.room.add_child(lens)
	# The film lens is not the player's eye. The trains need not wait for it.
	game.deliveries.show_node.attended = false
	match opts.part:
		"first": await _first()
		"second": await _second()
		"last": await _last()
		"looks": await _looks()
		"games": await _games()
		"waits": await _waits()
		"eyes0","eyes1","eyes2": await _eyes(int(opts.part.right(1)))
	quit()

func _measure(label: String) -> void:
	var clock := 0.0
	for i in times.size():
		clock += times[i]
		if i >= 5 and times[i] > 25.0:
			print("TIMETABLE long frame %.1f ms at %.2f s, frame %d" % [times[i],clock/1000.0,i])
	print("TIMETABLE marks ",marks)
	var sorted := times.slice(5)
	sorted.sort()
	print("TIMETABLE measure %s frames=%d p50=%.2f p95=%.2f p99=%.2f max=%.2f" % [label,sorted.size(),sorted[sorted.size()/2],
		sorted[int(sorted.size()*0.95)],sorted[int(sorted.size()*0.99)],sorted[-1]])

func _film(eyes: Array, moments: Array) -> void:
	if opts.has("measure"):
		# Settle on the view first, so only the train itself is timed.
		_see(eyes[0][0],eyes[0][1])
		await _wait(8.0)
		times.clear()
		marks.clear()
		game.deliveries.start()
		await _wait(moments[-1])
		_measure(opts.part)
		return
	var start := Time.get_ticks_msec()
	for m: float in moments:
		await _wait(maxf(0.01,m-(Time.get_ticks_msec()-start)/1000.0))
		for i in eyes.size():
			_see(eyes[i][0],eyes[i][1])
			await process_frame
			await process_frame
			await _shot("%04.1f_%d" % [m,i])
		_see(eyes[0][0],eyes[0][1])

func _first() -> void:
	if not opts.has("measure"):
		await _shot("a_entry")
		await _wait(3.6)
		await _shot("b_his_train_leaves")
	_clear(0.07)
	if not opts.has("measure"):
		game.deliveries.start()
	await _film([[Vector3(1.0,1.75,3.4),Vector3(0.6,2.2,-14)],[Vector3(-9.6,2.6,-2),Vector3(3,1.8,-14)]],[1.5,3.4,5.0,7.2,9.0,11.0,13.5,17.0,20.5,24.0])

func _second() -> void:
	game.field.release_wave()
	game.field.land(2.0)
	game.deliveries.show_node.begin(0)
	game.deliveries.show_node.finish(0)
	_clear(0.065)
	await _wait(4.0)
	await _shot("a_velvet_call")
	if not opts.has("measure"):
		await _wait(3.0)
		_see(Vector3(1,1.7,-0.5),Vector3(26,3,-1.5))
		await _shot("b_east")
		_see(Vector3(-1,1.7,-0.5),Vector3(-26,3,-1.5))
		await _shot("c_west")
	if not opts.has("measure"):
		game.deliveries.start()
	await _film([[Vector3(-13.2,1.75,1.9),Vector3(-26,3.0,-3.5)],[Vector3(0,2.6,3.5),Vector3(-20,2.0,-3)]],[3.0,5.0,7.5,9.5,12.5,16.0,21.0])

func _last() -> void:
	game.field.land_all()
	game.deliveries.show_node._released = 3
	game.deliveries.show_node._last_train()
	_clear(0.02)
	await _wait(1.0)
	_clear(0.0)
	await _film([[Vector3(0,1.75,3.5),Vector3(-1,2.4,-14)],[Vector3(-3,1.7,-5.5),Vector3(-7.4,6.3,-10.6)]],[0.5,3.0,5.5,8.0,11.0])

## Close views of everything new, from more than one side.
func _looks() -> void:
	await _shot("entry")
	_clear(0.001)
	var show = game.deliveries.show_node
	show.set_process(false)
	var trains = show.trains
	trains.hide_train(trains.north)
	trains.show_train(trains.freight)
	trains.unload(trains.freight,1,1.9,5.0)
	trains.unload(trains.freight,2,99.0,5.0)
	for view: Array in [
		["sign",Vector3(0.1,1.64,8.0),Vector3(-2.62,2.0,7.3)],["sign_far",Vector3(3.0,1.64,5.0),Vector3(-2.62,1.7,7.3)],["sign_side",Vector3(-1.6,1.64,5.4),Vector3(-2.62,1.9,7.3)],
		["bay",Vector3(0.6,1.64,6.6),Vector3(3.55,0.6,8.0)],["bay_left",Vector3(5.9,1.64,6.0),Vector3(3.55,0.6,8.0)],["bay_back",Vector3(1.6,1.9,9.4),Vector3(3.55,0.5,7.8)],
		["wagons",Vector3(0.6,1.64,-7.6),Vector3(0.9,2.3,-14)],["wagon_left",Vector3(-4.0,1.64,-9.0),Vector3(1.0,2.3,-13.6)],["wagon_right",Vector3(9.5,1.64,-8.6),Vector3(4.0,2.2,-13.8)],
		["signal",Vector3(6.2,1.7,-9.2),Vector3(7.6,3.0,-12.7)],["kiosk",Vector3(9.4,1.7,-7.2),Vector3(11.6,2.0,-12.0)],["clock",Vector3(-5.0,1.7,-2.5),Vector3(-7.4,7.6,-10.6)],
		["board",Vector3(2.8,1.7,-3.0),Vector3(2.85,5.8,-10.9)],["mouth_east",Vector3(21.5,1.7,-3.4),Vector3(27.8,3.6,-12.0)],["mouth_west",Vector3(-20.6,1.7,-3.2),Vector3(-27.4,3.6,-12.0)],
		["mouth_hall",Vector3(12.6,1.7,1.8),Vector3(27.5,3.4,-9.0)],["junction",Vector3(-15.9,1.7,-0.5),Vector3(-18.4,0.8,-0.5)]]:
		_see(view[1],view[2],62.0)
		await _wait(0.12)
		await _shot(view[0])

## The three games of the Velvet Limited and the carriage they lead to.
func _games() -> void:
	_clear(0.05)
	var arcade = game.arcade
	for site in 3:
		arcade._mask = (1 << site)-1
		var stand: Vector2 = arcade._floor.landmarks["site_%d" % site]
		game.eye.make_current()
		game.eye.position = Vector3(stand.x,1.64,stand.y)
		game.eye.look_at(arcade._floor.targets[site])
		await _wait(0.4)
		await _shot("console%d" % site)
		arcade.try_enter()
		var limit := Time.get_ticks_msec()+9000
		while arcade._opening != 0 and Time.get_ticks_msec() < limit:
			await process_frame
		if not arcade._attempt:
			print("TIMETABLE site %d did not open" % site)
			continue
		await _wait(0.5)
		await _shot("game%d" % site)
		await _wait(7.2 if site == 1 else 0.6)
		await _shot("game%d_later" % site)
		arcade.leave()
		await _wait(0.4)

func _stand(at: Vector2, target: Vector3) -> void:
	game.eye.make_current()
	game.eye.position = Vector3(at.x,1.64+game.field.footing(at),at.y)
	game.eye.look_at(target)

## The mail train stands at a shut door and the player does nothing.
func _waits() -> void:
	var show = game.deliveries.show_node
	show.attended = true
	for earlier in 2:
		game.field.release_wave()
		game.field.land(2.0)
		show.begin(earlier)
		show.finish(earlier)
	show._plans.clear()
	for train in show._all:
		show.trains.hide_train(train)
	_clear(0.05)
	_stand(Vector2(5.0,-1.0),Vector3(show.SIGHTS[2].x+4.0,2.6,show.SIGHTS[2].y))
	game.deliveries.start()
	while show.waiting_wagon() != 1:
		await process_frame
	for after: float in [0.0,2.0,4.0]:
		await _shot("%.1f" % after)
		await _wait(2.0)

## One arrival as the player meets it: turned away, then towards the platform.
func _eyes(wave: int) -> void:
	var show = game.deliveries.show_node
	show.attended = true
	if wave == 0:
		var from: Vector3 = game.eye.position
		await _shot("a_spawn")
		_stand(Vector2(from.x,from.z-1.5),game.eye.position-game.eye.basis.z*9+Vector3(0,0,-1.5))
		await _wait(0.3)
		await _shot("b_step")
	for earlier in wave:
		game.field.release_wave()
		game.field.land(2.0)
		show.begin(earlier)
		show.finish(earlier)
	show._plans.clear()
	for train in show._all:
		show.trains.hide_train(train)
	_clear(0.05)
	_stand(Vector2(2.0,1.0),Vector3(3.6,1.2,8.0))
	game.deliveries.start()
	await _wait(3.2)
	await _shot("c_called")
	_stand([Vector2(1.0,2.0),Vector2(-8.0,-0.4),Vector2(5.0,-1.0)][wave],Vector3(show.SIGHTS[wave].x,2.6,show.SIGHTS[wave].y))
	await _wait(2.6)
	await _shot("d_rolls_in")
	await _wait(4.6 if wave < 2 else 3.6)
	if wave < 2:
		for i in 4:
			await _shot("e_pour%d" % i)
			await _wait(2.6)
		await _shot("f_after")
		return
	for turn: int in [1,2,3]:
		var door: Vector2 = show._door(turn)
		_stand(Vector2(door.x-1.2,-3.6),Vector3(door.x+0.3,2.6,-13.0))
		var limit := Time.get_ticks_msec()+14000
		while show.waiting_wagon() != turn and Time.get_ticks_msec() < limit:
			await process_frame
		await _wait(0.4)
		await _shot("e_shut%d" % turn)
		show._pull = 9.0
		await _wait(1.7)
		await _shot("f_open%d" % turn)
	await _wait(3.0)
	await _shot("g_after")
	_clear(0.01)
	_stand(Vector2(2,0),Vector3(-4,3,-14))
	await _wait(16.0)
	await _shot("h_last")
