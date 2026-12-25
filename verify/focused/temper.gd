extends "res://verify/focused/first_routes.gd"
## Staged masks and charge, real game input, cash and save/reload paths.
func _initialize() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("temper")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not base.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	t = Fixture.new("temper")
	_cases.call_deferred(path)

func _cases(path: String) -> void:
	for low in [false,true]:
		set_meta("tour_settings",{"volume":0.0,"low_graphics":low})
		_final_cast(path.path_join("manual-"+str(low)))
		await process_frame
		for shutter in [false,true]:
			_split_cast(path.path_join("split-%s-%s"%[low,shutter]),shutter)
			await process_frame
		_hand_then_cast(path.path_join("primary-"+str(low)))
		await process_frame
		_repeat_cast(path.path_join("relay-"+str(low)))
		await process_frame
	_guard(path.path_join("guard"))
	await create_timer(.35).timeout
	t.finish(self)

func _open(path: String) -> Game:
	var g := Game.new()
	g.origin_path = path
	g.automated = true
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	return g

func _seed(path: String, last_seal: bool, extra := false) -> bool:
	var d := Tour.new()
	d.root = path
	d.stage = 6
	d.rank = 5
	d.skills = [2,2,1] if last_seal else [2,1,2]
	d.motor = 4
	d.medals = 63
	d.upgrades.shock = 4
	d.upgrades.bag = 4
	var f := Field.new()
	if not t.check(f.setup(d.total(),d.seed_value(),{},true,true),"fresh Foundry field"):
		return false
	# Manual cast opens the third plate and finishes the room. Relay starts
	# with three already clear, and one patch of paper well away from them.
	var at: Vector2 = Game.Forge.SITES[2] if last_seal else CREST
	# The split-cast test isolates two forge notices from the unrelated
	# Room 101 pickup cue on the first active frame of a cleared floor.
	f.lost_key = extra
	f.live_count = 0
	for c in Field.CELLS:
		var depth := f.remaining[c]
		f.remaining[c] = 0
		if f.centers[c].distance_to(at)<=Game.Forge.RADIUS or (extra and Vector2(absf(f.centers[c].x),f.centers[c].y).distance_to(Vector2(5,5))<1.0):
			f.remaining[c] = mini(depth,depth/5+1)
		f.live_count += f.remaining[c]
	return t.check(f.live_count>0 and d.collect(d.total()-f.live_count) and d.save(f.snapshot()),"legacy save with no stamp")

func _stance(g: Game, at: Vector2) -> void:
	g.eye.position = Vector3(at.x,g.field.height(at)+1.64,at.y)
	g.eye.rotation = Vector3(-PI/2,0,0)

func _final_cast(path: String) -> void:
	if not _seed(path,true):
		return
	var g := _open(path)
	t.check(g.forge.mask==3 and g.tour.temper==Tour.Temper.NONE,"ordinary two-seal state")
	g.charge = g._charge_cost()
	_stance(g,Game.Forge.SITES[2])
	_tap(KEY_Q)
	t.check(g.forge.mask==7 and g.tour.removed==g.tour.total() and g.charge==0,"Q lights the last plate on perfect clear")
	t.check(g.tour.temper==Tour.Temper.STAMPED and not g.tour.cash and not g.tour.tempered(),"stamp is optional and free")
	g.free()
	g = _open(path)
	var power := g.tour.power()
	var radius := g._shock_radius()
	var cost := g._charge_cost()
	_tap(KEY_B)
	var row := g.overlay.find_child("Upgrade_shock",true,false) as Button
	if not t.check(row!=null and row.disabled and (row.get_node("TierStatus") as Label).text=="Unload first","pending credit is not cash"):
		g.free()
		return
	row.pressed.emit()
	t.check(g.tour.bin==40000000 and not g.tour.cash and not g.tour.tempered(),"disabled row cannot spend")
	_tap(KEY_B)
	_tap(KEY_E)
	var paid := g.tour.cash
	t.check(paid==40000 and not g.tour.bin,"one full sale")
	g.shop_repeat = true
	_tap(KEY_B)
	row = g.overlay.find_child("Upgrade_shock",true,false) as Button
	if not t.check(row!=null and not row.disabled and not row.has_focus() and (row.get_node("TierPrice") as Label).text=="$12,000","priced cosmetic never steals default focus"):
		g.free()
		return
	row.grab_focus()
	_tap(KEY_ENTER)
	t.check(g.shopping and g.tour.tempered() and g.tour.cash==paid-Tour.TEMPER_PRICE,"one purchase from the shock row")
	var seq := g.tour.generation
	_tap(KEY_ENTER)
	t.check(not g.tour.fit_temper() and g.tour.cash==28000 and seq==g.tour.generation,"repeat input cannot charge twice")
	var prior := g._room_snapshot()
	g.tour.temper = 9
	g.tour.cash = 0
	t.check(g.tour.save(prior),"write a newer checksummed invalid mark over the prior generation")
	g.free()
	g = _open(path)
	t.check(g.ready_to_save and not g.save_failed and g.tour.generation==seq and g._room_snapshot()==prior,"recover actual paid field and generation")
	t.check(g.tour.tempered() and g.tour.cash==28000 and g.iris.mat.get_shader_parameter("tempered")==true,"reload keeps finish and wallet")
	t.check(g.tour.power()==power and is_equal_approx(g._shock_radius(),radius) and g._charge_cost()==cost and g.tour.upgrade_cost("shock")==0,"no fifth tier or power change")
	t.check(g.tour.advance(-1) and g.tour.save({}),"ordinary Tidal exit")
	g.free()
	g = _open(path)
	t.check(g.tour.stage==7 and g.tour.tempered() and g.iris.mat.get_shader_parameter("tempered")==true,"shares gilding with Tidal")
	g.free()

func _split_cast(path: String, shutter: bool) -> void:
	if not _seed(path,true,true):
		return
	if shutter:
		var flag := FileAccess.open(path.path_join("foundry-bays.opt-in"),FileAccess.WRITE)
		flag.close()
	var g := _open(path)
	t.check((g.foundry_bays != null) == shutter and g.forge.mask==3,"preset and two seals")
	g.charge = g._charge_cost()
	_stance(g,Game.Forge.SITES[2])
	if shutter:
		_primary(true)
		_key(KEY_Q,true)
	else:
		_tap(KEY_Q)
	t.check(g.forge.mask == 7 and g.field.live_count > 0 and g.tour.temper == Tour.Temper.STAMPED,"stamp on third seal with remote scraps")
	t.check(g.charge == (g._charge_cost() if shutter else 0),"respect existing Night Key refund")
	t.check(g.notice == Game.KEY_FORGED,"Night Key receipt stays first")
	# Stay on the empty seal until the chamber is ready. A held Q then
	# hits another patch with the Night Key refund, before the first cue ends.
	for i in 180:
		if shutter and i==42:
			_stance(g,Vector2(5,5))
		g._physics_process(DT)
		if shutter and i==56:
			t.check(g.pulse_time>0 and g.field.live_count>0,"repeat uses the refund on a live patch")
			t.check(g.notice == Game.KEY_FORGED,"held Q does not cut off the key, observed "+g.notice)
	if shutter:
		_key(KEY_Q,false)
		_primary(false)
	t.check(g.notice==g._sunfire_notice() and not g._sunfire_pending,"stamp announced after the key, saw %s, %.1f s left, pending %s" % [g.notice,g.notice_time,g._sunfire_pending])
	g._shock_feedback("Recurring burst")
	t.check(g.notice==g._sunfire_notice(),"earned notice has its own protected time")
	g.notice_time = 0.0
	g._shock_feedback("Next burst")
	t.check(g.notice=="Next burst","shock feedback resumes after the cue")
	g.free()

func _hand_then_cast(path: String) -> void:
	if not _seed(path,true,true):
		return
	var flag := FileAccess.open(path.path_join("foundry-bays.opt-in"),FileAccess.WRITE)
	flag.close()
	var g := _open(path)
	_stance(g,Game.Forge.SITES[2])
	_primary(true)
	for i in 24:
		g._physics_process(DT)
		if g.forge.mask==7:
			break
	t.check(g.forge.mask==7 and g.charge==g._charge_cost() and g.tour.temper==Tour.Temper.NONE,"regular suction earns key and charge without a stamp")
	t.check(g.notice==Game.KEY_FORGED,"key shown on ordinary suction")
	g._shock_feedback("Refilled")
	t.check(g.notice==Game.KEY_FORGED,"ready prompt respects an active key receipt before the stamp")
	_stance(g,Vector2(5,5))
	_key(KEY_Q,true)
	g._physics_process(DT)
	_key(KEY_Q,false)
	_primary(false)
	t.check(g.field.live_count>0 and g.tour.temper==Tour.Temper.STAMPED,"productive follow-up cast earns the finish")
	t.check(g.notice==Game.KEY_FORGED and g._sunfire_pending,"separate Q queues behind a recent ordinary key")
	for i in 180:
		g._physics_process(DT)
	t.check(g.notice==g._sunfire_notice() and not g._sunfire_pending,"follow-up casts still show both receipts")
	g.free()

func _repeat_cast(path: String) -> void:
	if not _seed(path,false):
		return
	var g := _open(path)
	t.check(g.forge.mask==7 and g.tour.temper==Tour.Temper.NONE,"old key never retroactively stamps")
	g.charge = g._charge_cost()
	g.eye.position = Vector3(0,40,0)
	_primary(true)
	_key(KEY_Q,true)
	t.check(g.afterglow_age>=0 and not g.tour.temper and g.charge==g._charge_cost(),"manual miss only arms Relay")
	# Let the arm age while looking away. Do not allow intervening primary
	# pulls to finish the staged patch before the repeat opportunity.
	for i in 18:
		g._physics_process(DT)
	_stance(g,CREST)
	for i in 10:
		g._physics_process(DT)
		if g.pulse_time>0:
			break
	_primary(false)
	_key(KEY_Q,false)
	t.check(g.pulse_time>0 and g.tour.temper==Tour.Temper.STAMPED and g.tour.cash==40000 and not g.tour.bin,"Relay perfect and Auto-transfer together")
	g.free()
	g = _open(path)
	t.check(g.tour.temper==Tour.Temper.STAMPED and g.tour.cash==40000,"automatic sale saves stamp atomically")
	t.check(g.tour.advance(-1) and g.tour.save({}),"stamp never blocks exit")
	g.free()
	g = _open(path)
	t.check(g.tour.stage==7 and g.tour.fit_temper() and g.tour.cash==28000,"can wait until Tidal to pay")
	g.free()

func _guard(path: String) -> void:
	var d := Tour.new()
	d.root = path
	d.stage = 6
	d.medals = 63
	d.cash = 12000
	d.removed = 100
	d.upgrades.shock = 3
	t.check(not d.stamp_temper(7),"requires IV")
	d.upgrades.shock = 4
	t.check(not d.stamp_temper(3) and not d.fit_temper(),"needs all three seals")
	t.check(d.stamp_temper(7) and not d.stamp_temper(7) and d.save({}),"stamp granted once")
	d.temper = 9
	t.check(d.save({}),"write a checksummed invalid latest mark")
	var read := Tour.new()
	t.check(read.restore(path) and read.generation==1 and read.temper==Tour.Temper.STAMPED,"malformed state falls back")
	read.cash = Tour.TEMPER_PRICE-1
	t.check(not read.fit_temper() and read.cash==11999,"one dollar short retains stamp")
	read.cash += 1
	t.check(read.fit_temper() and read.cash==0,"exact cash")
	read.stage = Tour.LAST
	read.removed = read.total()
	t.check(read.new_lap() and read.save({}),"new tour")
	var lap := Tour.new()
	t.check(lap.restore(path) and lap.laps==1 and lap.tempered() and lap.stage==0,"finish persists after a new lap")
