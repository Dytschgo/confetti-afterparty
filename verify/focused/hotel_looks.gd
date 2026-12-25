extends "res://verify/focused/room_gallery.gd"
## Pictures of the Lobby and After Hours at chosen shares of a clean floor and
## from chosen places, without the held machine. Needs the real renderer:
##   python scripts/gpu_run.py -- --script res://verify/focused/hotel_looks.gd -- \
##     --save-dir=<empty dir> --out=<dir> --room=0 --steps=0,0.4,1 "--views=start:0,6.7,0,-8;desk:-4,-3,20,0"
## A view is name:x,z,yaw,pitch[,eye height], angles in degrees. --hud keeps the
## interface. --bake writes six faces for scripts/lobby_mirror.py instead.
var steps := PackedStringArray(["0"])
var views := PackedStringArray(["start:0,6.7,0,-8"])
var hud := false
var bake := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--steps="): steps = a.trim_prefix("--steps=").split(",")
		elif a.begins_with("--views="): views = a.trim_prefix("--views=").split(";")
		elif a == "--hud": hud = true
		elif a == "--bake": bake = true
	super()


## --new starts with empty pockets and bare hands.
func _prepare():
	var j = super()
	if "--new" in OS.get_cmdline_user_args():
		j.kit.cash = 0
		for id: String in j.kit.levels:
			j.kit.levels[id] = 0
	return j


## Takes paper off from the entrance inwards, by the game's own bookkeeping.
func _clean(share: float) -> void:
	var field = game.ledger.fields[room]
	var order := range(field.points.size())
	if room == 1:
		order.sort_custom(func(a: int, b: int) -> bool: return field.points[a].y > field.points[b].y)
	var want := roundi((1.0 - share) * order.size())
	var ids := PackedInt32Array()
	for id: int in order:
		if field.left - ids.size() <= want:
			break
		if field.alive[id]:
			ids.append(id)
	if not ids.is_empty():
		field.remove(ids, ids.size())
		game.rebuild_paper()
		for show in [game.get("lobby"), game.get("club")]:
			if is_instance_valid(show):
				show.swept()


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.6)
	if "--fan" in OS.get_cmdline_user_args():
		await _fan()
		quit()
		return
	if "--gusts" in OS.get_cmdline_user_args():
		await _gusts()
		quit()
		return
	if "--reveal" in OS.get_cmdline_user_args():
		await _wait(2.0)
		var last := Time.get_ticks_usec()
		var worst := 0.0
		game.ledger.relic = true
		game._award_discovery(&"skate")
		for i in 120:
			await process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, (now - last) / 1000.0)
			last = now
		print("REVEAL error-free worst frame %.1f ms" % worst)
		await _shot("reveal")
		quit()
		return
	if "--demo" in OS.get_cmdline_user_args():
		await _demo()
		quit()
		return
	if bake:
		await _bake()
		quit()
		return
	game.ui.visible = hud
	for layer in game.find_children("*", "CanvasLayer", true, false):
		layer.visible = hud
	for step in steps:
		_clean(float(step))
		await _wait(0.4 if step == steps[0] else 3.2)
		for view in views:
			var at := view.get_slice(":", 1).split_floats(",")
			game.ledger.position = Vector3(at[0], 0, at[1])
			game.ledger.yaw = deg_to_rad(at[2])
			game.ledger.pitch = deg_to_rad(at[3])
			game.set_physics_process(false)
			game.update_pose()
			if at.size() > 4:
				game.rig.position.y += at[4] - game.camera.global_position.y
			await _wait(0.12)
			game.tool_mount.visible = hud
			await _shot("%s_%03d" % [view.get_slice(":", 0), roundi(float(step) * 100)])
	quit()


## The way to the fan, the blast every 0.45 s, the lane, and the last sweep.
func _fan() -> void:
	var l = game.ledger
	var field = l.fields[1]
	l.relic = true
	l.remote = true
	field.remove(field.lane_ids, field.lane_ids.size())
	game.rebuild_paper()
	game._after_plugin_pickup_hotel(field, true)
	game.finds.pending.clear()
	var stand := views[0].get_slice(":", 1).split_floats(",")
	l.position = Vector3(stand[0], 0, stand[1])
	l.yaw = deg_to_rad(stand[2])
	l.pitch = deg_to_rad(stand[3])
	game.update_pose()
	await _wait(0.8)
	await _shot("fan_ready")
	game.start_fan()
	for i in 6:
		await _wait(0.33)
		await _shot("fan_%d" % i)
	while game.fan_time > 0.0:
		await process_frame
	await _wait(0.3)
	await _shot("fan_lane")
	var rest := []
	for id in field.points.size():
		if field.alive[id]:
			rest.append(id)
	field.remove(PackedInt32Array(rest), rest.size())
	game.rebuild_paper()
	game._after_plugin_pickup_hotel(field, true)
	for i in 3:
		await _wait(1.2)
		await _shot("show_%d" % i)


func _stand(at: PackedFloat64Array) -> void:
	game.ledger.position = Vector3(at[0], 0, at[1])
	game.ledger.yaw = deg_to_rad(at[2])
	game.ledger.pitch = deg_to_rad(at[3])
	game.update_pose()


## Each aimed gust: the aim, the flight and the landed paper. One view a gust.
func _gusts() -> void:
	var l = game.ledger
	var field = l.fields[1]
	l.relic = true
	l.remote = true
	game.start_fan()
	game.fan_time = 0.0
	game.finish_fan()
	# The runway and a third of the rest are swept by now.
	field.remove(PackedInt32Array(range(field.remote_begin, field.points.size())), 1380)
	var early := range(0, field.remote_begin).filter(func(id): return id % 3 == 0)
	field.remove(PackedInt32Array(early), early.size())
	l.ending = true
	game.club.restore()
	game.rebuild_paper()
	for i in 3:
		_stand(PackedFloat64Array(Array(views[i].get_slice(":", 1).split_floats(","))))
		await _wait(0.9)
		await _shot("gust%d_aim" % (i + 1))
		var last := Time.get_ticks_usec()
		var worst := 0.0
		game.interact()
		for frame in 40:
			await process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - last) / 1000.0)
			last = Time.get_ticks_usec()
		print("GUST %d moves %d pieces, worst frame %.1f ms" % [i + 1, game.club._heap.size(), worst])
		await _wait(0.4)
		await _shot("gust%d_air" % (i + 1))
		while game.fan_time > 0.0:
			await process_frame
		await _wait(0.5)
		await _shot("gust%d_down" % (i + 1))
		if i < 2:
			field.remove(game.club._heap, game.club._heap.size())
			game.rebuild_paper()


## The first minute: bare hands, the lent vacuum, and Supplies in between.
func _demo() -> void:
	var l = game.ledger
	game.set_mode("play")
	_stand(PackedFloat64Array([0, 6.7, 0, -8]))
	await _wait(0.6)
	await _shot("demo_start")
	_stand(PackedFloat64Array(Array(views[0].get_slice(":", 1).split_floats(","))))
	await _wait(0.4)
	await _shot("demo_cart")
	l.fields[0].remove(PackedInt32Array([519]), 1)
	game._menu_action("shop")
	await _wait(1.5)
	await _shot("demo_shop")
	game._menu_action("back")
	await _wait(0.4)
	l.fields[0].remove(game.lobby._ids[&"cart"], 40)
	game.rebuild_paper()
	game._pay_finds()
	await _wait(0.9)
	await _shot("demo_lent")


func _bake() -> void:
	_clean(1.0)
	await _wait(5.0)
	for mirror in game.lobby.find_children("MirrorGlass*", "MeshInstance3D", true, false):
		mirror.hide()
	game.tool_mount.hide()
	var port := SubViewport.new()
	port.size = Vector2i(1024, 1024)
	port.msaa_3d = Viewport.MSAA_4X
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(port)
	var eye := Camera3D.new()
	eye.fov = 90.0
	eye.environment = game._hotel_env
	port.add_child(eye)
	var turns := {"front": Vector3.ZERO, "left": Vector3(0, 90, 0), "back": Vector3(0, 180, 0), "right": Vector3(0, -90, 0),
		"up": Vector3(90, 0, 0), "down": Vector3(-90, 0, 0)}
	for face: String in turns:
		eye.rotation_degrees = turns[face]
		eye.position = Vector3(0, 1.7, 0.6)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		port.get_texture().get_image().save_png(out.path_join(face + ".png"))
