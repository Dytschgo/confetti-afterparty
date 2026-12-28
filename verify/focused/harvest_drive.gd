extends "res://verify/focused/first_routes.gd"
## Godot-local physical key state and a held mouse button; no desktop events.

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	t = Fixture.new("harvest-drive")
	_probe.call_deferred()

func _right(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _motion(g: Game, frames: int, velocity: Vector2, detail: String) -> void:
	var start := _position(g)
	for frame in frames:
		g._physics_process(DT)
	var movement := _position(g)-start
	t.check(g.playing and movement.distance_to(velocity*DT*frames)<0.0001,
		"%s, moved %s in %d ticks" % [detail,movement,frames])

func _drive(path: String, low: bool) -> int:
	var starter := Tour.new()
	starter.stage = 4
	starter.rank = 4
	starter.skills = [2,1,1]
	starter.medals = 15
	starter.root = path
	if not t.check(starter.save({}),"stage rank-four Orbital Pavilion"):
		return -1
	set_meta("tour_settings",{"volume":0.0,"low_graphics":low})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	g.eye.rotation = Vector3(-0.62,0,0)
	var target := g.field.aim(g.eye.position,-g.eye.basis.z,g.tour.reach())
	var near := g.field.nearest(g.eye.position)
	t.check(target.is_finite() and target.distance_to(near)>1.6,"separate aimed paper from underfoot paper")
	_key(KEY_W,true)
	_key(KEY_S,true)
	_right(true)
	t.check(Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.is_physical_key_pressed(KEY_W)
		and Input.is_physical_key_pressed(KEY_S),"physical brake and RMB held")
	_motion(g,1,Vector2.ZERO,"W+S brakes immediately")
	t.check(g.tour.bin>0 and g.field.last_hit.is_equal_approx(target) and g.view.flying>0,
		"stopped drive still harvests the aimed patch first")
	_key(KEY_W,false)
	_key(KEY_S,false)
	_motion(g,12,Vector2.UP*2.31,"hands-off cruise")
	_key(KEY_S,true)
	_motion(g,6,Vector2.DOWN*4.2,"reverse overrides cruise")
	_key(KEY_S,false)
	_key(KEY_D,true)
	_motion(g,6,Vector2.RIGHT*4.2,"strafe right without forward drift")
	_key(KEY_A,true)
	_motion(g,4,Vector2.ZERO,"A+D is a brake")
	_key(KEY_D,false)
	_motion(g,6,Vector2.LEFT*4.2,"strafe left without forward drift")
	_key(KEY_A,false)
	_key(KEY_W,true)
	_motion(g,6,Vector2.UP*4.2,"manual forward overrides cruise speed")
	_key(KEY_S,true)
	_motion(g,6,Vector2.ZERO,"W+S halts manual movement mid-sweep")
	_key(KEY_W,false)
	_key(KEY_S,false)
	var removed := g.tour.removed
	t.check(g.view.flying>0 and g.sweeping_last_tick,"active intake before release")
	_right(false)
	_motion(g,24,Vector2.ZERO,"release coasts nowhere")
	t.check(g.tour.removed==removed and not g.sweeping_last_tick and g.view.flying==0,
		"release drains committed flights without collecting more")

	# Stage the bag one piece short using actual remote IDs. Leave the spawn
	# lane intact so the last piece and the drive cutout use normal input.
	var gap := g.tour.capacity()-g.tour.bin-1
	var filled := g.field.pull(Vector3(-5.95,4.7,-1.85),Vector3.DOWN,gap,5.2,6.0)
	if t.check(filled==gap and g.tour.collect(filled),"stage a near-full bag from the west shoulder"):
		g.eye.rotation.x = -1.18
		_right(true)
		g._physics_process(DT)
		t.check(g.tour.bin==g.tour.capacity(),"last scrap fills the bag during cruise")
		var pulse := g.field.pulse
		_motion(g,24,Vector2.ZERO,"full bag stops automatic drive with RMB still down")
		t.check(not g.sweeping_last_tick and g.field.pulse==pulse and g.view.flying==0,
			"full bag suspends intake and drains the last flight")
		_key(KEY_S,true)
		_motion(g,6,Vector2.DOWN*3.4,"full bag permits normal manual return")
		_key(KEY_S,false)
		_right(false)
	t.check(g.field.live_count+g.tour.bin==starter.total() and g.tour.cash==0,"drive conserves IDs and gives no free credit")
	g.free()
	return removed

func _probe() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("harvest-drive")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	var normal := _drive(path.path_join("normal"),false)
	await process_frame
	var low := _drive(path.path_join("low"),true)
	t.check(normal>0 and normal==low,"matching manual route and pickup totals in both presets")
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
