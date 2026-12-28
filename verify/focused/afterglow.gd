extends "res://verify/focused/first_routes.gd"
## Synthetic Godot key/mouse events and fixed 60 Hz simulation. Never sends
## desktop input. Only the starting mask, charge, and inspection poses are staged.
const AuroraShow = preload("res://game/scale/aurora_show.gd")

class Meter extends Game:
	var casts := 0
	var spent := 0
	var balanced := true
	var regrants := 0
	func _discharge() -> void:
		var prior := charge
		var count_before := casts
		var seals := forge.mask if forge else 0
		super._discharge()
		var expected := prior - _charge_cost() * (casts-count_before)
		if foundry_bays and seals!=7 and forge.mask==7 and casts>count_before:
			expected = maxi(expected,_charge_cost())
			regrants += 1
		balanced = balanced and charge==expected

	func _sweep(alt: bool, burst := false) -> int:
		var prior := charge
		var seals := forge.mask if forge else 0
		var count := super._sweep(alt,burst)
		if not burst:
			var expected := mini(prior+int(count>0),_charge_cost()*(2 if tour.elite[2]>=2 else 1))
			if foundry_bays and seals!=7 and forge.mask==7:
				expected = maxi(expected,_charge_cost())
			balanced = balanced and charge==expected
		if burst and count > 0:
			casts += 1
			spent += count
		return count

func _initialize() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("afterglow")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or base.is_empty() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	t = Fixture.new("afterglow")
	_run_cases.call_deferred(path)

func _open_meter(path: String) -> Meter:
	var g := Meter.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	return g

func _run_cases(path: String) -> void:
	for low in [false,true]:
		set_meta("tour_settings",{"volume":0.0,"low_graphics":low})
		_trace(path.path_join("aurora-"+str(low)))
		await process_frame
	_bellows(path.path_join("bellows"))
	await process_frame
	_express(path.path_join("express"))
	await Fixture.drain_audio(self, 0.35)
	t.finish(self)

func _trace(path: String) -> void:
	var starter := Tour.new()
	starter.root = path
	starter.stage = 5
	starter.removed = AuroraShow.STEPS[1]-1
	starter.upgrades.shock = 4
	var f := Field.new()
	if not t.check(f.setup(starter.total(),starter.seed_value(),{},true,true),"build tower mask"):
		return
	for c in Field.CELLS:
		f.remaining[c] = maxi(0,f.first[c+1]-maxi(f.first[c],starter.removed))
	f.live_count = starter.total()-starter.removed
	if not t.check(starter.save(f.snapshot()),"one short of the second curtain"):
		return
	# The same milestone can be the last slot of a Logistics II bag.
	var sale_path := path.path_join("relay-transfer")
	starter.root = sale_path
	starter.rank = 2
	starter.skills = [0,0,2]
	starter.medals = 3
	starter.bin = starter.capacity()-1
	t.check(starter.save(f.snapshot()),"one slot before an automatic sale and the unlock")
	var auto := _open_meter(sale_path)
	auto.charge = auto._charge_cost()
	_tap(KEY_F)
	_tap(KEY_Q)
	var sold := starter.capacity()/1000
	t.check(auto.tour.removed==AuroraShow.STEPS[1] and not auto.tour.bin and auto.tour.cash==sold
		and "Aurora Relay" in auto.notice and "+$" in auto.notice,"the unlock and sale amount share the same notice")
	auto.free()
	auto = _open_meter(sale_path)
	_tap(KEY_E)
	t.check(auto._afterglow_available() and auto.tour.cash==sold and not auto.tour.bin,"reopen without a duplicate automatic sale")
	auto.free()
	var g := _open_meter(path)
	_primary(true)
	g.tour.laps = 1
	g.tour.medals |= 1 << 5
	t.check(not g._afterglow_available(),"a prior lap medal cannot skip the threshold this lap")
	g.tour.laps = 0
	g.tour.medals = 0
	g.charge = g._charge_cost()
	_tap(KEY_F)
	_key(KEY_Q,true)
	t.check(g.casts==1 and not g.charge and g.afterglow_age<0.0 and g._afterglow_available()
		and "Aurora Relay" in g.notice,"ordinary Q crosses the curtain without retroactively arming")
	_key(KEY_Q,false)
	_primary(false)
	t.check(g._checkpoint(),"save the milestone")
	g.free()
	g = _open_meter(path)
	t.check(g._afterglow_available() and g.afterglow_age<0.0 and g.tour.rank==0,"restored from progress without a held key or a rank")
	_primary(true)
	g.charge = g._charge_cost()-1
	_tap(KEY_F)
	_key(KEY_Q,true)
	t.check(g.notice==Game.CHARGE_HINT and g.notice_time>0.0,"one more pull needed when arming")
	g._physics_process(DT)
	t.check(g.charge==g._charge_cost() and (g.notice!=Game.CHARGE_HINT or g.notice_time<=0.0),"armed charge clears its now stale hint")
	g.eye.rotation.x = 1.35
	_mouse_edge(g,MOUSE_BUTTON_RIGHT,true)
	_mouse_edge(g,MOUSE_BUTTON_RIGHT,false)
	t.check(g.afterglow_age>=0.0,"rank-zero RMB release cannot cancel held LMB")
	for frame in 23:
		g._physics_process(DT)
	t.check(g.casts==0 and g.charge==g._charge_cost() and g.afterglow_age>0.25,"held miss retains the original charge")
	t.check(g.burst_label.text=="Q HELD" and g.burst_label.get_minimum_size().x<=54,"ready repeat has a distinct compact meter on a miss")
	# Face nearby live paper whenever a pull is due. The second charge
	# must be earned from scratch with no fresh keydown or echo.
	var start := g.tour.removed
	for frame in 420:
		if g.cooldown<=DT+0.000001:
			_tap(KEY_F)
		g._physics_process(DT)
		if g.casts==2:
			break
	t.check(g.casts==2 and g.spent>0 and g.charge<=1 and g.pulse_time>0.0
		and g.tour.removed>start+g.spent and g.field.live_count+g.tour.removed==g.tour.total(),
		"one held press spends a stored charge and earns the next with real sweeps")
	_key(KEY_Q,false)
	t.check(g.afterglow_age<0.0,"Q up cancels")
	g.charge = g._charge_cost()
	for frame in 42:
		g._physics_process(DT)
	t.check(g.casts==2 and g.charge==g._charge_cost(),"no repeats after release even when ready")
	t.check(g.burst_label.text=="Q ×1","releasing a repeat restores the stored charge count")
	_tap(KEY_F)
	_tap(KEY_Q)
	t.check(g.casts==3 and g.charge==0 and g.afterglow_age<0.0,"a tap remains immediate after earning")
	_key(KEY_Q,true)
	_primary(false)
	g._physics_process(DT)
	_primary(true)
	g._physics_process(DT)
	t.check(g.afterglow_age<0.0,"suction release requires a new press")
	_key(KEY_Q,false)
	_key(KEY_Q,true)
	_tap(KEY_ESCAPE)
	_tap(KEY_ESCAPE)
	t.check(g.playing and g.afterglow_age<0.0,"pause and resume forget held Q")
	_key(KEY_Q,false)
	_key(KEY_Q,true)
	_tap(KEY_B)
	t.check(g.shopping and not g.playing and g.afterglow_age<0.0,"opening Supplies cancels the relay")
	_primary(false)
	_tap(KEY_B)
	_primary(true)
	g._physics_process(DT)
	t.check(g.playing and not g.shopping and g.afterglow_age<0.0,"suction resumed after Supplies needs a fresh Q")
	_key(KEY_Q,false)
	_key(KEY_Q,true)
	t.check(g.afterglow_age>=0.0,"inspection starts with an armed press")
	g._begin_inspection()
	g._finish_inspection()
	t.check(g.playing and g.afterglow_age<0.0,"inspection cannot resume held Q")
	_key(KEY_Q,false)
	_key(KEY_Q,true)
	g._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_tap(KEY_ESCAPE)
	var echo := InputEventKey.new()
	echo.keycode = KEY_Q
	echo.echo = true
	echo.pressed = true
	g._input(echo)
	g._physics_process(DT)
	t.check(g.playing and g.afterglow_age<0.0,"focus return and keyboard echo cannot arm")
	_key(KEY_Q,false)
	_primary(false)
	var gap := g.tour.capacity()-g.tour.bin-1
	if gap > 0:
		var live := g.field.nearest(g.eye.position)
		var n := g.field.pull(live+Vector3.UP*2,Vector3.DOWN,gap,40.0,10.0)
		t.check(n==gap and g.tour.collect(n),"stage one free slot with live IDs")
		g.charge = 0
		_primary(true)
		_key(KEY_Q,true)
		_tap(KEY_F)
		for frame in 9:
			g._physics_process(DT)
		t.check(g.tour.bin==g.tour.capacity() and g.afterglow_age<0.0,"manual full bin cancels a pending hold")
		_primary(false)
		_key(KEY_Q,false)
	t.check(g.balanced,"exact cost per successful cast, one per ordinary pull, zero spent on misses")
	g.free()

func _mouse_edge(g: Game, button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	# A headless viewport can drop mouse events. Deliver the release to the
	# game too so we exercise cancellation before the next physics poll.
	if not down:
		g._input(event)

func _bellows(path: String) -> void:
	# Match bay_checks._late_save. Two seals lit, just over 20% paper on
	# the north plate, Capacitor II fitted and both slots available.
	var starter := Tour.new()
	starter.root = path
	starter.stage = 6
	starter.rank = 5
	starter.medals = 63
	starter.skills = [2,2,1]
	starter.motor = 4
	starter.elite = [1,3,2]
	starter.upgrades.shock = 4
	starter.upgrades.bag = 4
	var f := Field.new()
	if not t.check(f.setup(starter.total(),starter.seed_value(),{},true,true),"stage two seals"):
		return
	var site: Vector2 = Game.Forge.SITES[2]
	f.live_count = 0
	for c in Field.CELLS:
		var depth := f.remaining[c]
		var north := f.centers[c].distance_to(site)<=Game.Forge.RADIUS
		f.remaining[c] = mini(depth,depth/5+1) if north else depth/6
		f.live_count += f.remaining[c]
	if not t.check(starter.collect(starter.total()-f.live_count) and starter.save(f.snapshot()),"save rank five foundry"):
		return
	var marker := FileAccess.open(path.path_join("foundry-bays.opt-in"),FileAccess.WRITE)
	if not t.check(marker!=null,"enable seal reward on isolated fixture"):
		return
	marker.close()
	var g := _open_meter(path)
	var cost := g._charge_cost()
	t.check(g.forge.mask==3 and g.foundry_bays!=null and cost==8,"north seal ready")
	g.eye.position = Vector3(site.x,g.field.height(site)+1.64,site.y)
	g.eye.rotation = Vector3(-PI/2,0,0)
	g.charge = cost
	_primary(true)
	_key(KEY_Q,true)
	t.check(g.casts==1 and g.regrants==1 and g.charge==cost and g.night_key_hint,
		"the final seal regrants exactly one charge on a real Q")
	_mouse_edge(g,MOUSE_BUTTON_RIGHT,true)
	_mouse_edge(g,MOUSE_BUTTON_LEFT,false)
	t.check(g.afterglow_age>=0.0,"rank-five RMB keeps the relay active after LMB release")
	_primary(true)
	_mouse_edge(g,MOUSE_BUTTON_RIGHT,false)
	t.check(g.afterglow_age>=0.0,"LMB keeps the relay active after RMB release")
	# Start from both stored charges. The first repeat must leave exactly
	# one, plus at most the ordinary pull on that same physics tick.
	g.charge = cost*2
	g.eye.position = Vector3(0,1.64,5)
	for frame in 60:
		_tap(KEY_F)
		g._physics_process(DT)
		if g.casts>1:
			break
	t.check(g.casts==2 and g.charge in [cost,cost+1] and g.regrants==1 and g.balanced,
		"Reservoir spends once on held Q without replaying the Night Key")
	_mouse_edge(g,MOUSE_BUTTON_LEFT,false)
	t.check(g.afterglow_age<0.0,"last eligible button up cancels before a tick")
	_key(KEY_Q,false)
	g.free()

func _express(path: String) -> void:
	var starter := Tour.new()
	starter.root = path
	starter.stage = 8
	starter.medals = 1<<5
	if not t.check(starter.save({}),"express after an earned Aurora medal"):
		return
	var g := _open_meter(path)
	g.eye.position = Vector3(0,1.64,8)
	_primary(true)
	_key(KEY_Q,true)
	t.check(g.afterglow_age>=0.0,"earned on-foot carry-over")
	_tap(KEY_V)
	t.check(g.ride.mounted and g.afterglow_age<0.0 and not g._afterglow_available(),"boarding cancels the hold")
	_key(KEY_Q,false)
	_key(KEY_Q,true)
	t.check(g.afterglow_age<0.0,"mounted Q stays manual")
	_key(KEY_Q,false)
	_primary(false)
	g.free()
