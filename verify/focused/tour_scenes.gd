extends SceneTree
class_name GrandTourReplay
const Game = preload("res://game/scale/grand_tour.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var folder := ""
var native := false
var low := false
var game: Game
var stats := []

static func can_record_in(path: String) -> bool:
	# The replay owns <absolute --out>/tour, even when --save-dir was supplied.
	return Fixture.isolated_path(path) and DirAccess.dir_exists_absolute(path) \
			and not DirAccess.dir_exists_absolute(path.path_join("tour"))

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--packaged-tour") != OS.has_feature("template") or (args.has("--packaged-tour") and ProjectSettings.get_setting("application/run/main_scene") != "res://verify/focused/packed_chokepoint_native_entry.tscn"):
		quit(2)
		return
	native = args.has("--native-window")
	low = args.has("--low")
	for arg in args:
		if arg.begins_with("--out="):
			folder = arg.trim_prefix("--out=")
	if AudioServer.get_driver_name() != "Dummy" or not can_record_in(folder):
		quit(2)
		return
	if native:
		if DisplayServer.get_name() != "Windows" or not ProjectSettings.get_setting("display/window/size/no_focus",false):
			quit(2)
			return
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH,true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	elif DisplayServer.get_name()!="headless":
		quit(2)
		return
	_run.call_deferred()

func snap(id: String) -> void:
	if native:
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(folder.path_join(id+".png")) != OK:
			quit(1)
	else:
		await process_frame

func _contact_matches() -> bool:
	if low:
		return game.encore.paving.is_empty()
	if game.encore.paving.is_empty():
		return false
	var tex := game.encore.paving[0].get_shader_parameter("bank_heights") as ImageTexture
	if tex == null:
		return false
	# The Dummy driver has no image readback. Audit the CPU upload instead.
	var pixels := tex.get_image().get_data() if native else game.view._contact
	var heights := game.field.remaining
	if pixels.size() != heights.size():
		return false
	var scale := 255.0*game.field.rise/0.40
	var expected := PackedByteArray()
	for cell in pixels.size():
		expected.append(mini(255,roundi(heights[cell]*scale)))
	# Obstructed stacks are drawn on the reachable cell that hosts them.
	if game.field.access:
		for cell in game.field.access.displaced:
			var host: int = -game.field.links[cell]-1
			expected[host] = maxi(expected[host],expected[cell])
			expected[cell] = 0
	for cell in pixels.size():
		if pixels[cell] != expected[cell]:
			printerr("stale floor contact at ",cell)
			return false
	return true

func _advance_replay() -> void:
	if not low or game.tour.stage == 8:
		game.room.advance_landmark(1.0/60.0)

func reel(room: int, step: int) -> void:
	if native and not low and room in [3,7,8] and step % 2 == 0:
		await snap("reel-%d-%03d" % [room, int(step/2.0)])

func _run() -> void:
	await process_frame
	if native:
		if not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS) or not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH):
			quit(2)
			return
		FileAccess.open(folder.path_join("window-ready"),FileAccess.WRITE).store_string("ready")
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	if native and OS.get_cmdline_user_args().has("--train"):
		await _train()
		return
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
	game = Game.new()
	game.automated = true
	game.origin_path = folder.path_join("tour")
	root.add_child(game)
	for i in Game.Tour.TOTALS.size():
		if game.tour.stage != i or game.tour.rank != mini(i,5):
			quit(1)
			return
		if not game.ready_to_save:
			quit(1)
			return
		for j in 4:
			await process_frame
		if i == 0:
			await snap("menu")
		game.room.set_process(false)
		if not game.playing:
			printerr("Room did not start automatically")
			quit(1)
			return
		if game.encore.shafts.size() != (0 if low else 2):
			quit(1)
			return
		game.tool.set_suction_active(false)
		for k in 36:
			_advance_replay()
			game.tool.animate_sweep(1.0/60,game.eye.rotation.y,0,low)
			game.tool.animate_airflow(1.0/60,game.eye.global_position,low)
			if i == 0 and k in [1,9,18,35]:
				await snap("equip-%02d"%k)
		game.encore.tick(0.1,false)
		game._update_hud()
		await snap("room-%d"%i)
		var target := Vector3(0,0,6.3)
		game.eye.look_at(target)
		var frames := []
		var gpu := []
		var last := Time.get_ticks_usec()
		for j in (210 if native else 18):
			_advance_replay()
			if j % 6 == 0:
				if j > 0:
					game.eye.look_at(game.field.nearest(game.eye.position))
				game._sweep(false)
			game.tool.set_suction_active(true)
			game.encore.tick(1.0/60,false)
			game.upgrades.animate(1.0/60,true,false)
			game.tool.animate_sweep(1.0/60, game.eye.rotation.y,0.0,low)
			game.tool.animate_airflow(1.0/60,game.eye.global_position,low)
			game.view.animate(1.0/60,game.flight_target())
			game._show_target(true,false)
			game._update_hud()
			if native:
				await RenderingServer.frame_post_draw
				if j >= 30:
					frames.append((Time.get_ticks_usec()-last)/1000.0)
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
				last = Time.get_ticks_usec()
		game._update_hud()
		if not _contact_matches():
			quit(1)
			return
		await snap("cut-%d"%i)
		if i >= 2:
			game.eye.look_at(game.field.nearest(game.eye.position))
			game._sweep(true)
			for k in 18:
				_advance_replay()
				game.encore.tick(1.0/60,false)
				game.upgrades.animate(1.0/60,true,true)
				game.tool.animate_sweep(1.0/60,game.eye.rotation.y,0,low)
				game.tool.animate_airflow(1.0/60,game.eye.global_position,low)
				game.view.animate(1.0/60,game.flight_target())
				game._show_target(true,true)
				game._update_hud()
				await reel(i,k)
			game._update_hud()
			await snap("boost-%d"%i)
		if i == 8:
			for level in 4:
				game._workbench()
				if not game.shopping or game.tour.motor != level:
					printerr("Workshop opened with a premature purchase")
					quit(1)
					return
				if level == 0:
					await snap("motor-shop")
				game._buy_motor()
				if game.tour.motor != level+1:
					printerr("motor purchase failed ",level)
					quit(1)
					return
			for k in 45:
				_advance_replay()
				game.upgrades.animate(1.0/60,true,false)
			game._update_hud()
			await snap("motor-max")
			game.eye.look_at(game.field.nearest(game.eye.position))
			if not native:
				game.charge = game._charge_cost()
			var old := game.field.live_count
			game._discharge()
			var taken := old-game.field.live_count
			game._discharge()
			if taken <= 0 or old-game.field.live_count != taken or (not low and game.encore.paving.is_empty()):
				printerr("wave proof failed ",taken," ",game.charge," ",game.encore.paving.size())
				quit(1)
				return
			game._message("Shockwave!")
			for k in 10:
				_advance_replay()
				game.encore.tick(1.0/60,false)
				game.view.animate(1.0/60,game.flight_target())
				game._show_target(true,false)
			game._update_hud()
			await snap("shockwave")
			game.encore.tick(0.6,false)
		game.tool.set_suction_active(false)
		for k in 36:
			_advance_replay()
			game.tool.animate_sweep(1.0/60,game.eye.rotation.y,0,low)
			game.tool.animate_airflow(1.0/60,game.eye.global_position,low)
			game.view.animate(1.0/60,game.flight_target())
			game._show_target(false,false)
			game.upgrades.animate(1.0/60,false,false)
			game.encore.tick(1.0/60,false)
			if i != 8:
				await reel(i,18+k)
			if i == 5 and k in [1,9,18,35]:
				game._update_hud()
				await snap("release-%02d"%k)
		if game.tour.removed <= 0 or game.tour.removed+game.field.live_count!=game.tour.total() or not game._checkpoint():
			printerr("failed room ",i," ",game.tour.removed)
			quit(1)
			return
		frames.sort()
		gpu.sort()
		var result := {"room":i,"taken":game.tour.removed,"resident":game.view.count,"buffer":game.view.buffer_bytes}
		if native:
			result.p95 = frames[171]
			result.p99 = frames[178]
			result.gpu95 = gpu[171]
		stats.append(result)
		print(result)
		# Advance the remaining volume in deterministic overhead batches to test actual
		# save, skill, menu and transfer code. Excluded from the frame sample above.
		var f := game.field
		for c in f.cell_count:
			if f.remaining[c] == 0:
				continue
			# Furniture can displace a stack from its original grid cell.
			var p := f.centers[c]
			while f.remaining[c]:
				if game.tour.bin == game.tour.capacity():
					game.tour.unload()
				var count := f.pull(Vector3(p.x,3.1,p.y),Vector3.DOWN,game.tour.capacity()-game.tour.bin,1.5)
				if not game.tour.collect(count):
					quit(1)
					return
		game.tour.unload()
		game.dirty = true
		game.view.release()
		game.view = Game.View.new()
		game.view.setup(f,game.get_world_3d().scenario,low)
		for deck in game.encore.paving:
			game.view.bind_deck(deck)
		game.notice_time = 0
		game.chain = 0
		game.eye.position = Vector3(0,1.64,8)
		game.eye.rotation = Vector3(-0.12,0,0)
		game._update_hud()
		if not _contact_matches():
			quit(1)
			return
		# Recreate the reward at the last overhead batch position on the new view.
		game.encore.pickup(f.last_hit,game.view.ground_material,24,true)
		for k in 78:
			_advance_replay()
			game.encore.tick(1.0/60,false)
			await reel(i,(18 if i==8 else 54)+k)
			if i in [3,6,7,8] and k in [25,51,77]:
				await snap("finish-%d-%02d"%[i,k])
		game.encore.tick(1.5,false)
		if game.encore.success>=0.0 or game.encore.suction.w>0.0:
			quit(1)
			return
		await snap("clean-%d"%i)
		game.eye.position = Vector3(11.44,1.64,-9.44)
		game.eye.rotation = Vector3(-0.23,-PI*0.25,0)
		await snap("corner-%d"%i)
		game.eye.position = Vector3(0,1.64,8)
		game.eye.rotation = Vector3(-0.12,0,0)
		game.eye.position = Vector3(game.gate.position.x,1.64,-9.0)
		if not game._try_gate():
			printerr("Gate is not reachable")
			quit(1)
			return
		for k in 3:
			await process_frame
		await snap("reward-%d"%i)
		game._mastery()
		for step in 3:
			await process_frame
		await snap("workshop-%d"%i)
		game._learn(i%3)
		if game.tour.stars()!=0:
			quit(1)
			return
		game._menu(true)
		if i < Game.Tour.LAST:
			var branch: int = [2,2,0,0,1,-1,-1,-1][i]
			game._confirm(branch)
			await snap("confirm-%d"%i)
			game._advance(branch)
	if game.tour.elite != [3,3,3] or game.tour.medals != 511 or game.tour.removed != 100000000:
		quit(1)
		return
	FileAccess.open(folder.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(stats))
	FileAccess.open(folder.path_join("window-closing"),FileAccess.WRITE).store_string("done")
	game.sound.stop_all()
	game.music.set_process(false)
	for child in game.music.get_children():
		child.stop()
	OS.delay_msec(250)
	game.queue_free()
	await process_frame
	print("TOUR SCENES PASS")
	quit()

# Sample the actual render clock without reading pixels or writing PNGs during timing.
func _train() -> void:
	var room := Game.Rooms.new()
	root.add_child(room)
	room.build(8,low)
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.fov = 77
	eye.position = Vector3(0,1.64,5)
	eye.rotation.x = -0.08
	root.msaa_3d = Viewport.MSAA_2X if low else Viewport.MSAA_4X
	var show := preload("res://game/scale/encore.gd").new()
	root.add_child(show)
	show.load_hall(room,8,0,low)
	Engine.max_fps = 120
	var report := {"pass":true}
	for walk in [false,true]:
		var label := "walking" if walk else "standing"
		var rows := PackedStringArray(["wall_us,x,reflection_x,camera_x,gpu_ms"])
		for i in 60:
			await RenderingServer.frame_post_draw
		var start := Time.get_ticks_usec()
		var prev := room.moving.position.x
		var wraps := 0
		var err := 0.0
		var last := start
		var delta_ms := []
		var wrap_ms := []
		var stalled := 0
		var distance := 0.0
		while Time.get_ticks_usec()-start < 9050000:
			var t := (Time.get_ticks_usec()-start)*0.000001
			eye.position.x = 3.0*sin(t*1.1) if walk else 0.0
			show.tick((Time.get_ticks_usec()-last)*0.000001,false)
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			var x := room.moving.position.x
			var dx := prev-x
			var ms := (now-last)*0.001
			if dx < -5.0:
				dx += 10.3
				wraps += 1
				wrap_ms.append(ms)
			if absf(dx)<0.000001:
				stalled += 1
			distance += dx
			var reflection := x
			for mat in room.platform_decks:
				reflection = mat.get_shader_parameter("carriage_x")
				err = maxf(err,absf(x-reflection))
			rows.append("%d,%.7f,%.7f,%.6f,%.4f" % [now-start,x,reflection,eye.position.x,RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())])
			delta_ms.append(ms)
			prev = x
			last = now
		delta_ms.sort()
		var speed := distance/((last-start)*0.000001)
		var active := room.is_processing()
		report[label] = {"frames":delta_ms.size(),"wraps":wraps,"wrap_ms":wrap_ms,"speed":speed,"static_frames":stalled,"reflection_error":err,"p95":delta_ms[int(delta_ms.size()*0.95)],"p99":delta_ms[int(delta_ms.size()*0.99)],"max":delta_ms.back()}
		if err>0.0001 or (active and (wraps<3 or absf(speed-3.7)>0.08 or stalled>1)) or not active or (not low and room.platform_decks.is_empty()):
			report.pass=false
		FileAccess.open(folder.path_join(label+".csv"),FileAccess.WRITE).store_string("\n".join(rows))
		print(label,report[label])
		await snap(label)
	# Repeat with the real interactive playtest, HUD, tool and paper. The timing
	# sample above stays independent of this deterministic 60 fps recording.
	show.free()
	room.free()
	eye.free()
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
	set_meta("express_playtest",true)
	game = Game.new()
	game.automated = true
	root.add_child(game)
	if not game.express_playtest or not game.ready_to_save or game.field.live_count>=100000000 or game.field.live_count<=0:
		quit(1)
		return
	await snap("playtest-menu")
	game._resume()
	game.room.set_process(false)
	game.room._elapsed = 0
	game.room.advance_landmark(0)
	game._update_hud()
	var prior := 0.0
	var max_step_error := 0.0
	var crossings := 0
	for frame in 360:
		_advance_replay()
		game.encore.tick(1.0/60,false)
		game.tool.animate_sweep(1.0/60,0,0,low)
		game.upgrades.animate(1.0/60,false,false)
		if frame>=180:
			game.eye.position.x = 1.1*(1.0-cos((frame-180)*TAU/180.0))
		await RenderingServer.frame_post_draw
		var at := game.room.moving.position.x
		var delta := prior-at
		if delta < -5.0:
			delta += 10.3
			crossings += 1
		max_step_error = maxf(max_step_error,absf(delta-3.7/60))
		prior = at
		if not low or frame in [0,165,166,167,168,333,334,335,359]:
			var img := root.get_texture().get_image()
			if img.save_jpg(folder.path_join("platform-%03d.jpg"%frame),0.95)!=OK:
				quit(1)
				return
	report.recording = {"crossings":crossings,"max_error_m":max_step_error}
	if max_step_error>0.00001 or crossings!=2:
		report.pass=false
	game._start_express(false,false)
	if game.field.live_count!=100000000 or not game.origin_path.is_empty():
		report.pass=false
	game._resume()
	game._update_hud()
	await snap("full-room")
	game.queue_free()
	await process_frame
	FileAccess.open(folder.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(report))
	FileAccess.open(folder.path_join("window-closing"),FileAccess.WRITE).store_string("done")
	print("TRAIN PASS" if report.pass else "TRAIN FAIL")
	quit(0 if report.pass else 1)
