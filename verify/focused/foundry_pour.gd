extends SceneTree
## Films the two pours of the Ember Foundry from a player's eye, in the real game:
##   python scripts/gpu_run.py --seconds 60 -- --script res://verify/focused/foundry_pour.gd -- \
##     --save-dir=<empty dir> --out=<dir> [--part=start|seals|pour|last|looks|sun] [--low] [--measure]
## Prints one POUR line per picture. --measure adds p95 and the longest
## frame of the whole pour (vsync off, use gpu_run.py --exclusive).
const Journey = preload("res://game/campaign/journey.gd")
const Staged = preload("res://verify/fixtures/staged_skills.gd")
var opts := {"part":"start"}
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
	j._select(8)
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
	print("POUR %s_%s goal='%s' floor=%d draws=%d prims=%d" % [opts.part,label,game.link.goal(),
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
	match opts.part:
		"start": await _start()
		"seals": await _seals()
		"pour": await _pour(0)
		"last": await _pour(1)
		"looks": await _looks()
		"sun": await _sun()
	quit()

func _measure(label: String) -> void:
	var clock := 0.0
	for i in times.size():
		clock += times[i]
		if times[i] > 25.0:
			print("POUR long frame %.1f ms at %.2f s, frame %d" % [times[i],clock/1000.0,i])
	print("POUR marks ",marks)
	var sorted := times.duplicate()
	sorted.sort()
	print("POUR measure %s frames=%d p50=%.2f p95=%.2f p99=%.2f max=%.2f" % [label,sorted.size(),sorted[sorted.size()/2],
		sorted[int(sorted.size()*0.95)],sorted[int(sorted.size()*0.99)],sorted[-1]])

func _film(eyes: Array, moments: Array) -> void:
	if opts.has("measure"):
		# Settle on the view first, so only the pour itself is timed.
		_see(eyes[0][0],eyes[0][1])
		await _wait(12.0)
		await process_frame
		times.clear()
		marks.clear()
		var began := Time.get_ticks_usec()
		game.deliveries.start()
		marks.append("start() took %.1f ms" % ((Time.get_ticks_usec()-began)/1000.0))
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

## Empty the plate of one seal, as a player would.
func _open_seal(i: int) -> void:
	var field = game.field
	for c in game.forge._columns[i]:
		field.live_count -= field.remaining[c]
		field.remaining[c] = 0
	game.tour.removed = field.total-field.live_count
	game.view._dirty.fill(1)
	if game.view._contact_texture:
		game.view._rebuild_contact()
	game.view._refresh_chunks()
	game.forge.refresh(field)
	game._reveal_seals(false)

func _start() -> void:
	await _shot("a_entry")
	await _wait(4.0)
	await _shot("b_later")
	for i in 3:
		game.eye.rotation.y += PI*0.5
		await _wait(0.3)
		await _shot("turn%d" % i)

func _seals() -> void:
	for i in 3:
		_see(Vector3(-0.6,2.1,6.2),Vector3(2.4,4.0,-8))
		_open_seal(i)
		for at: float in [0.8,1.5,2.2]:
			await _wait(at-(0.0 if at == 0.8 else at-0.75))
			await _shot("seal%d_%.0f" % [i+1,at*10])

func _pour(which: int) -> void:
	for i in 3:
		_open_seal(i)
	if which == 1:
		game.deliveries.start()
		game.field.land(2.0)
		game.deliveries.show_node.finish(0)
		game.deliveries.wave = -1
	# A hair above the trigger, so that the film starts the pour and not the hall.
	_clear(0.0902)
	if opts.has("measure"):
		await _film([[Vector3(-0.6,2.0,6.6),Vector3(1.6,2.8,-8)]],[16.0])
		return
	_see(Vector3(-0.6,2.0,6.6),Vector3(1.6,2.8,-8))
	await _wait(1.0)
	await _shot("a_waiting")
	game.deliveries.start()
	await _film([[Vector3(-0.6,2.0,6.6),Vector3(1.6,2.8,-8)],[Vector3(-7.6,2.6,-1.0),Vector3(3.0,2.6,-7.4)],[Vector3(9.4,3.4,5.0),Vector3(-3.0,0.8,-2.0)]],
		[1.6,3.9,4.7,5.6,6.6,8.0,10.0,12.2,14.0,17.0,21.0])

## Close views of everything new, from more than one side, on a bare floor.
func _looks() -> void:
	_clear(0.0005)
	var show = game.deliveries.show_node
	show.set_process(false)
	for layer in root.find_children("*","CanvasLayer",true,false):
		layer.hide()
	show._steps = 3
	show._travel = 1.0
	show._burn = 1.0
	show._opened = 1.0
	show._level = 0.6
	show._present(0.0)
	for view: Array in [
		["crucible_front",Vector3(2.6,1.64,-1.6),Vector3(3.5,5.4,-7)],["crucible_left",Vector3(-1.6,2.2,-6.0),Vector3(3.5,5.4,-7)],["crucible_right",Vector3(8.6,2.2,-5.2),Vector3(3.5,5.6,-7)],
		["crucible_under",Vector3(4.6,1.4,-5.4),Vector3(3.5,5.2,-7)],["crucible_high",Vector3(0.8,8.2,-3.0),Vector3(3.6,5.8,-7)],["crucible_back",Vector3(6.6,3.0,-10.6),Vector3(3.5,5.4,-7)],
		["trolley",Vector3(6.4,8.6,-3.6),Vector3(3.6,8.5,-7)],["channel",Vector3(-0.4,1.64,5.2),Vector3(1.6,0.0,-3)],["basin",Vector3(3.4,1.5,-4.7),Vector3(2.2,0.0,-7)],
		["wide",Vector3(0,1.64,6.5),Vector3(0,3.2,-9)]]:
		_see(view[1],view[2],62.0)
		await _wait(0.12)
		await _shot(view[0])
	show._travel = 0.0
	show._present(0.0)
	_see(Vector3(5.0,2.0,-1.0),Vector3(8.6,6.0,-7),62.0)
	await _wait(0.12)
	await _shot("parked")
	show._travel = 1.0
	show._wave = 0
	show._rung = 9
	show._notch = 9
	for at: float in [0.0,4.0]:
		show._elapsed = at
		show._present(0.0)
		for view: Array in [["tip_front",Vector3(1.6,1.64,-1.8),Vector3(2.9,4.0,-7)],["tip_side",Vector3(-1.4,2.4,-4.6),Vector3(3.0,4.0,-7)],["tip_high",Vector3(6.4,6.6,-3.4),Vector3(3.0,4.2,-7)]]:
			_see(view[1],view[2],62.0)
			await _wait(0.12)
			await _shot("%s_%.0f" % [view[0],at])

func _sun() -> void:
	_clear(0.05)
	game.forge.mask = 7
	for site in 4:
		_see(Vector3(-2.2,2.0,-1.4),Vector3(-3.2,4.9,-7),62.0)
		await _wait(1.2)
		await _shot("built%d" % site)
		if site == 3:
			break
		game.arcade._mask |= 1 << site
	_see(Vector3(-5.6,2.6,-4.6),Vector3(-3.3,4.9,-7),62.0)
	await _wait(0.2)
	await _shot("side")
	_see(Vector3(-0.8,3.2,-9.4),Vector3(-3.3,4.8,-7),62.0)
	await _wait(0.2)
	await _shot("back")
	_see(Vector3(0,1.64,7.6),Vector3(0,3.4,-9))
	await _wait(0.2)
	await _shot("far")
	_see(Vector3(-15.8,1.7,8.0),Vector3(-3.3,4.4,-7),62.0)
	await _wait(0.2)
	await _shot("from_kilns")
