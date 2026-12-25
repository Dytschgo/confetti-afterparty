extends "res://verify/focused/room_gallery.gd"
## The Neon Arena's encores and game prizes, seen by a player. Real renderer:
##   python scripts/gpu_run.py --seconds 60 -- --resolution 1600x900 \
##     --script res://verify/focused/neon_encore_gallery.gd -- --save-dir=<empty> \
##     --out=<dir> --room=5 --part=first|second|prizes|cannon [--low] [--calm]
## Prints the slowest frame of each scene.

const View = preload("res://game/scale/view.gd")
var part := "first"
var still := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.trim_prefix("--part=")
		elif a == "--calm": still = true
	super()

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
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	match part:
		"first": await _encore(0)
		"second":
			game.field.release_wave()
			game.field.land(2.0)
			game.view.arrive(PackedInt32Array(range(game.field.cell_count)))
			await _encore(1)
		"prizes": await _prizes()
		"cannon": await _cannon()
		"pace": await _figure()
		"steps": await _steps()
		"slow": await _slow()
	quit()

func _stand(at: Vector2, look: Vector3) -> void:
	game.eye.position = Vector3(at.x,1.64+game.field.footing(at),at.y)
	game.eye.look_at(look)

# Another window can take the focus, which pauses the game.
func _process(_delta: float) -> bool:
	if part == "slow" and times.size() and times[-1] > 25.0 and game and game.deliveries.active():
		print("ENCORE slow %.0f ms at %.2f, save %.1f, speaking %s, sections %s" % [times[-1],game.deliveries.show_node._clock,game.autosave,game._audio.speaking(),game.deliveries.show_node.parts.map(func(p): return p.fired)])
	if game and is_instance_valid(game) and game.is_inside_tree() and not game.playing:
		_unpause()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return false

## Taking a picture stalls the game; leave those frames out of the timing.
func _shot(label: String, measure := false) -> void:
	var kept := times.duplicate()
	await super(label,measure)
	await process_frame
	await process_frame
	times.assign(kept)

func _worst(label: String) -> void:
	var s := times.duplicate()
	s.sort()
	print("ENCORE %s n=%d p50=%.2f p95=%.2f max=%.1f" % [label,s.size(),s[s.size()/2],s[int(s.size()*0.95)],s[-1]])

func _sweep_to(keep: int) -> void:
	var f = game.field
	var n: int = f.gather(Vector3(0,1.6,-6),f.floor_left()-keep)
	game.tour.collect(n)
	journey.kit.unload()
	game.view.apply_pull(true)

func _encore(wave: int) -> void:
	_stand(Vector2(0,7.4),Vector3(0,2.6,-10))
	game.arena_show.discovered = true
	var keep := int(game.field.total*game.field.recipe.trigger(wave))
	_sweep_to(keep+20000)
	for i in 10:
		await _wait(0.5)
	times.clear()
	game.deliveries.start()
	await _wait(0.6)
	_worst("wave %d call" % wave)
	await _shot("w%d_call" % wave)
	var show = game.deliveries.show_node
	var length: float = show.seconds(wave)
	times.clear()
	var marks := [[-4.2,"promise"],[-1.9,"count"],[-0.75,"first_shot"],[0.35,"land1"],[length*0.36,"mid"],[length*0.66,"late"],[length-1.1,"last_shot"],[length-0.35,"last_land"]]
	for mark: Array in marks:
		while game.deliveries.active() and show._clock < mark[0]:
			# Skip the quiet stretches between two pictures.
			if mark[0] > 1.0 and show._clock < mark[0]-3.0:
				game.deliveries.tick(0.05)
			await process_frame
		if mark[1] == "mid":
			_worst("wave %d opening" % wave)
			times.clear()
			_stand(Vector2(0,7.4),Vector3(0,0.6,-6))
		await _shot("w%d_%s" % [wave,mark[1]])
	while game.deliveries.active():
		await process_frame
	_worst("wave %d rest" % wave)
	await _wait(0.6)
	await _shot("w%d_after" % wave)
	var lens := Camera3D.new()
	lens.fov = 60
	root.add_child(lens)
	lens.look_at_from_position(Vector3(0,17,12),Vector3(0,0,-1.5))
	lens.make_current()
	await _wait(0.2)
	await _shot("w%d_above" % wave)
	game.eye.make_current()
	lens.free()
	# Sweep one part clean and take its tip.
	var f = game.field
	f.taken.clear()
	f.dirty_prefix = 0
	for c: int in show.parts[0].cells:
		if f.remaining[c]:
			f.taken.append_array([c,f.first[c],f.remaining[c]])
			f.live_count -= f.remaining[c]
			game.tour.collect(f.remaining[c])
			f.remaining[c] = 0
	game.view.apply_pull(true)
	journey.kit.unload()
	await _wait(0.9)
	await _shot("w%d_paid" % wave)
	await _wait(1.6)
	await _shot("w%d_paid_in" % wave)
	# Then the rest, for the whole pot.
	for i in show.parts.size():
		for c: int in show.parts[i].cells:
			if f.remaining[c]:
				f.live_count -= f.remaining[c]
				game.tour.removed += f.remaining[c]
				f.remaining[c] = 0
		if i == show.parts.size()/2+1:
			await _wait(4.0)
			await _shot("w%d_pot_half" % wave)
	times.clear()
	for i in 3:
		await _wait(0.9)
		await _shot("w%d_pot%d" % [wave,i])
	_worst("wave %d payout" % wave)
	await _wait(2.5)
	await _shot("w%d_then" % wave)

func _figure() -> void:
	var lens := Camera3D.new()
	lens.fov = 60
	root.add_child(lens)
	lens.look_at_from_position(Vector3(0,17,12),Vector3(0,0,-1.5))
	lens.make_current()
	await _wait(0.2)
	await _shot("start_above")

func _prizes() -> void:
	game.arena_show.discovered = true
	for site in 3:
		_stand([Vector2(0,7.4),Vector2(-6,7.6),Vector2(6,7.6)][site],Vector3(0,0.6,-2))
		game.arena_show.won(site,game)
		times.clear()
		for i in 3:
			await _wait([1.6,1.5,1.7][i])
			await _shot("prize%d_%d" % [site,i])
		var prize = game.arena_show._prize
		if site == 0:
			prize._left = 0.1
		elif prize.active == site:
			prize._run = maxf(prize._run,prize._length-6.0)
		while prize.active >= 0:
			await process_frame
		_worst("prize %d" % site)

func _cannon() -> void:
	for node in game.eye.get_children():
		if node is Node3D:
			node.hide()
	for layer in root.find_children("*","CanvasLayer",true,false):
		layer.hide()
	var lens := Camera3D.new()
	lens.fov = 50
	lens.cull_mask &= ~View.PAPER_LAYER
	root.add_child(lens)
	lens.make_current()
	var show = game.deliveries.show_node
	game.process_mode = Node.PROCESS_MODE_DISABLED
	for pose in 2:
		if pose == 1:
			for cannon in show.cannons:
				cannon.aim(Vector3(3,0,2))
				cannon.charge = 1.0
				cannon.tick(3.0)
		for view: Array in [["front",Vector3(6.4,4.6,-5.4)],["side",Vector3(13.0,6.0,-9.0)],["back",Vector3(10.6,7.4,-14.0)],["under",Vector3(8.2,1.7,-8.2)]]:
			lens.look_at_from_position(view[1],Vector3(9.48,5.7,-10.7))
			await _wait(0.08)
			await _shot("cannon%d_%s" % [pose,view[0]])

## What each step of the call costs the first time it runs.
func _steps() -> void:
	_stand(Vector2(0,7.4),Vector3(0,2.6,-10))
	game.arena_show.discovered = true
	_sweep_to(int(game.field.total*game.field.recipe.trigger(0))+20000)
	await _wait(3.0)
	var show = game.deliveries.show_node
	for i in 12:
		times.clear()
		await _wait(0.5)
		print("ENCORE settle %d max=%.1f p50=%.1f n=%d" % [i,times.max(),times[times.size()/2],times.size()])
	for run in 2:
		times.clear()
		var from := Time.get_ticks_usec()
		if run == 0:
			game.deliveries.start()
		var own := (Time.get_ticks_usec()-from)/1000.0
		for i in 14:
			await process_frame
		print("ENCORE start own=%.1f frames=%s" % [own,times.map(func(ms): return snappedf(ms,0.1))])

## Every frame over 25 ms in the first half of an encore, with its moment.
func _slow() -> void:
	_stand(Vector2(0,7.4),Vector3(0,2.6,-10))
	game.arena_show.discovered = true
	_sweep_to(int(game.field.total*game.field.recipe.trigger(0))+20000)
	# Many short waits: one long frame would swallow a single long wait.
	for i in 14:
		await _wait(0.5)
	game.deliveries.start()
	while game.deliveries.active() and game.deliveries.show_node._clock < 24.0:
		await process_frame
