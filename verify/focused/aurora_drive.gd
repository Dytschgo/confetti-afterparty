extends "res://verify/focused/harvest_drive.gd"
## Use Harvest's Godot-local input helpers to compare the two drive controls.

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	t = Fixture.new("aurora-drive")
	_aurora_run.call_deferred()

func _drive(path: String, low: bool) -> int:
	var starter := Tour.new()
	starter.stage = 5
	starter.rank = 5
	starter.skills = [2,2,1]
	starter.medals = 31
	starter.upgrades = {"bag":4,"empty":3,"shock":4,"speed":4,"tips":2,"wide":3}
	starter.root = path
	if not t.check(starter.save({}),"stage the fifth promotion with earned fittings"):
		return -1
	set_meta("tour_settings",{"volume":0.0,"low_graphics":low})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	t.check(g.tour.machine()==5 and g.tour.skills==starter.skills and g.tour.upgrades==starter.upgrades
		and g.field.live_count==100000000 and g.low==low,"Aurora loadout restored in the requested preset")
	# Miss both the sightline and nearest-paper assist, with a live field and free capacity.
	var spawn := g.eye.position
	g.eye.position += Vector3.UP*40
	t.check(g._sweep(true)==0 and g.boost<=0 and g.tour.bin==0,"a miss leaves Surge ready")
	g.eye.position = spawn
	g.eye.position.y = 1.64 + g.field.footing(_position(g))
	g.eye.rotation = Vector3(-0.62,0,0)
	var target := g.field.aim(g.eye.position,-g.eye.basis.z,g.tour.reach())
	var near := g.field.nearest(g.eye.position)
	t.check(target.is_finite() and target.distance_to(near)>1.0,"reticle and nearest scrap are distinct")
	_key(KEY_W,true)
	_key(KEY_S,true)
	_right(true)
	t.check(Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.is_physical_key_pressed(KEY_W)
		and Input.is_physical_key_pressed(KEY_S),"physical W+S and RMB held")
	_motion(g,1,Vector2.ZERO,"opposed keys brake cruise")
	var brush := g.tour.radius()*1.5
	t.check(g.field.last_hit.is_equal_approx(target) and g.view.flying>0 and g.tour.bin==g.tour.power()*6,
		"ready Surge takes triple the drive load at the reticle first")
	t.check(is_equal_approx(g.pull_radius,brush+0.65) and is_equal_approx(g.boost,1.2),
		"productive Surge adds 65 cm and starts the recharge")
	var first := g.tour.bin
	_key(KEY_W,false)
	_key(KEY_S,false)
	_motion(g,4,Vector2.UP*2.31,"automatic cruise")
	t.check(g.tour.bin-first==g.tour.power()*2 and is_equal_approx(g.pull_radius,brush)
		and is_equal_approx(g.boost,1.2-4*DT),"ordinary cooldown swipe uses the regular wide brush without restarting Surge")
	_key(KEY_S,true)
	_motion(g,6,Vector2.DOWN*4.2,"reverse overrides cruise")
	_key(KEY_S,false)
	_key(KEY_D,true)
	_motion(g,6,Vector2.RIGHT*4.2,"strafe without forward drift")
	_key(KEY_D,false)
	_key(KEY_W,true)
	_motion(g,6,Vector2.UP*4.2,"manual forward overrides cruise")
	_key(KEY_W,false)
	_right(false)
	var removed := g.tour.removed
	_motion(g,75,Vector2.ZERO,"release and recharge")
	t.check(g.boost<=0 and g.tour.removed==removed and g.view.flying==0,"release drains flights without extra pulls")

	# Stress the largest legal brush independently of the earned entry loadout.
	g.tour.motor = 4
	g.tour.elite = [0,3,0]
	for id in g.tour.upgrades:
		g.tour.upgrades[id] = 4
	g.chain = 24
	g.grace = 1.2
	var full_brush := (g.tour.radius()+0.4)*1.5
	t.check(g._sweep(true)==g.tour.power(24)*6 and is_equal_approx(g.pull_radius,full_brush+0.65)
		and is_equal_approx(g.boost,1.2),"Surge keeps maximum Flow, intake mastery, motor and Wide Sweep")
	t.check(g._sweep(true)==g.tour.power(24)*2 and is_equal_approx(g.pull_radius,full_brush),
		"cooldown preserves the full Flow brush")
	# Use real IDs distributed across the room to fill all but one bag slot.
	var gap := g.tour.capacity()-g.tour.bin-1
	var live := g.field.nearest(g.eye.position)
	var filled := g.field.pull(live+Vector3.UP*2,Vector3.DOWN,gap,40.0,10.0)
	if t.check(filled==gap and g.tour.collect(filled),"prepare a near-full bag"):
		_right(true)
		g._physics_process(DT)
		t.check(g.tour.bin==g.tour.capacity(),"last pickup fills the bin")
		var pulse := g.field.pulse
		_motion(g,24,Vector2.ZERO,"full bin brakes cruise with RMB still held")
		t.check(g.field.pulse==pulse and not g.sweeping_last_tick and g.view.flying==0,
			"full bin stops suction and drains the last flight")
		_key(KEY_S,true)
		_motion(g,6,Vector2.DOWN*3.4,"full bin allows manual return")
		_key(KEY_S,false)
		_right(false)
	t.check(g.field.live_count+g.tour.bin==starter.total() and g.tour.cash==0,"Aurora conserves every scrap")
	g.free()
	return removed

func _aurora_run() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("aurora-drive")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	var normal := _drive(path.path_join("normal"),false)
	await process_frame
	var low := _drive(path.path_join("low"),true)
	t.check(normal>0 and normal==low,"both presets collect identical amounts through the steering trace")
	await create_timer(0.45).timeout
	t.finish(self)
