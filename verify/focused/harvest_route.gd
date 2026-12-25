extends "res://verify/focused/vortex_route.gd"
## Replay the earned route into the Pavilion. Use only held primary suction
## here, including on the last scrap. No Q, sprint, right click or warp.
var spent := 0
var wake_tick := -1

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("harvest-route")
	_harvest_route.call_deferred()

func _orbital_copy(g: Game, label: String) -> bool:
	var path := g.origin_path.get_base_dir().path_join(label)
	if not g._checkpoint() or not _fork(g.origin_path,path):
		return false
	var disk := Tour.new()
	print("HARVEST_SAVE ",label," ",[ticks,g.tour.generation,g.tour.removed,g.tour.cash,g.tour.bin])
	return t.check(disk.restore(path) and disk.generation==g.tour.generation and disk.rank==4 and disk.stage==4
		and disk.removed==g.tour.removed and disk.bin==g.tour.bin and disk.cash==g.tour.cash and disk.tip_tenths==g.tour.tip_tenths
		and disk.upgrades==g.tour.upgrades and disk.motor==g.tour.motor and disk.saved_field.columns==g.field.snapshot().columns,
		"exact retained "+label)

func _wake(g: Game) -> bool:
	_reset_trace()
	deposited = 0
	trips = 0
	if not t.check(g.tour.rank==4 and g.tour.stage==4 and g.tour.cash==0 and g.tour.bin==0 and g.field.live_count==60000000
		and g.orbital_clock!=null and not g.orbital_clock.awake and g.tour.shock_multiplier()==24,"earned fresh Pavilion with Shockwave IV"):
		return false
	var clock := g.orbital_clock
	_primary(true)
	for frame in 480:
		if clock.awake or not g.playing:
			break
		if g.cooldown<=DT+0.000001:
			var best := -1
			for c in clock.cells:
				if g.field.remaining[c]>0 and (best<0 or g.field.remaining[c]>g.field.remaining[best]):
					best = c
			if best>=0:
				_aim_cell(g,best)
		_advance_tick(g)
	_primary(false)
	wake_tick = ticks
	var disk := Tour.new()
	if not t.check(clock.awake and clock.seal.visible and clock.progress==1.0 and not clock.sparks.visible and g.tour.bin==g.tour.removed
		and disk.restore(g.origin_path) and disk.removed==g.tour.removed and disk.saved_field.columns==g.field.snapshot().columns,"last marked column wakes and checkpoints the clock"):
		return false
	var inner := clock.inner_orbit.transform
	var outer := clock.outer_orbit.transform
	for i in 60:
		_advance_tick(g)
	return t.check(inner!=clock.inner_orbit.transform and outer!=clock.outer_orbit.transform,"both orbits turn") and _orbital_copy(g,"orbital-awake")

func _primary_bag(g: Game) -> bool:
	var last := ticks
	_primary(true)
	while g.playing and g.tour.bin<g.tour.capacity() and g.field.live_count and ticks<LIMIT and ticks-last<480:
		var before := g.tour.removed
		if moving or g.cooldown<=DT+0.000001:
			var p := g.field.nearest(g.eye.position)
			var aisle := Vector3(clampf(p.x,-9.4,9.4),p.y,clampf(p.z,-9.1,9.1))
			var walk := p.distance_to(g.eye.position)>3.0 and _position(g).distance_to(Vector2(aisle.x,aisle.z))>0.1
			_look_at(g,aisle if walk else p)
			_forward(walk)
		_advance_tick(g)
		if g.tour.removed>before:
			last = ticks
	_primary(false)
	_forward(false)
	if g.tour.bin<g.tour.capacity() and g.field.live_count:
		print("HARVEST_STALL ",[ticks,g.tour.removed,g.eye.position,g.field.nearest(g.eye.position)])
	return t.check(g.playing and (g.tour.bin==g.tour.capacity() or not g.field.live_count),"primary bag or final scrap")

func _logistics(g: Game, method: StringName) -> bool:
	for b: Button in g.overlay.find_children("*","Button",true,false):
		for link in b.pressed.get_connections():
			var fn: Callable = link.callable
			if fn.get_object()==g and fn.get_method()==method and fn.get_bound_arguments()==[2] and b.is_visible_in_tree() and not b.disabled:
				b.pressed.emit()
				return true
	return false

func _pavilion(g: Game) -> bool:
	if not t.check(g.orbital_clock.awake and g.orbital_clock.seal.visible and not g.orbital_clock.refresh(g.field)
		and g.tour.bin>0 and g.tour.bin==g.tour.removed and g.tour.cash==0,"restore discovered clock from real columns"):
		return false
	var orders := ["motor","bag","motor","speed","wide","motor","empty","motor","bag","speed"]
	for trip in 14:
		if not g.field.live_count:
			break
		if not _primary_bag(g) or not _deposit(g,false):
			return false
		while not orders.is_empty() and g.tour.cash>=g.tour.upgrade_cost(orders.front()):
			var id: String = orders.pop_front()
			spent += g.tour.upgrade_cost(id)
			if not _shop_row(g,id):
				return false
		if trip==0 and not _orbital_copy(g,"orbital-workshop"):
			return false
	var bonus := g.lost_key.value if g.field.lost_key else 0
	if not t.check(orders.is_empty() and g.tour.can_prestige() and g.tour.medals==31 and g.tour.removed==60000000
		and g.tour.cash==deposited+bonus-spent and deposited==72000 and g.tour.bin==0 and bursts==0
		and clear_tick>quota_tick and quota_tick>wake_tick,"60M conserved with exact payout, expenses and no Q"):
		return false
	if not _orbital_copy(g,"orbital-perfect") or not _travel(g,Vector2(0,-8.5)) or not g._at_gate():
		return false
	var gear := g.tour.upgrades.duplicate()
	var cash := g.tour.cash
	_tap(KEY_E)
	if not _logistics(g,&"_confirm") or not _logistics(g,&"_advance"):
		return false
	print("HARVEST_CLEAR ",JSON.stringify({"awake_tick":wake_tick,"quota_tick":quota_tick,"clear_tick":clear_tick,"exit_tick":ticks,
		"sim_s":ticks*DT,"sales":trips,"paid":deposited,"spent":spent,"key":bonus,"reset":cash,"attempts":pulls,"misses":empty,
		"walk_m":walked_m,"fittings":gear}))
	return t.check(g.playing and g.tour.stage==5 and g.tour.rank==5 and g.tour.skills==[2,2,1] and g.tour.upgrades==gear
		and g.tour.motor==0 and g.tour.cash==0 and g.tour.bin==0 and g.field.live_count==100000000,"fifth prestige to 100M Aurora") and _stash(g,"aurora-start")

func _harvest_route() -> void:
	var folder := Fixture.arg("save-dir")
	var base := folder.path_join("harvest-route")
	if folder.is_empty() or DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(base)!=OK:
		quit(2)
		return
	var path := base.path_join("earned")
	if not _earn(path):
		t.finish(self)
		return
	var gear := {}
	for step in 5:
		await process_frame
		var g := _open_gallery(path)
		var ok := false
		match step:
			0: ok = _winter_clear(g) and _mail(g) and _retain(g,"ocean-540")
			1: ok = _to_arena(g) and _stash(g,"arena-start") and _fund(g)
			2: ok = _finish_arena(g) and _wake(g)
			3:
				ok = _pavilion(g)
				gear = g.tour.upgrades.duplicate()
			4:
				ok = (g.playing and g.tour.stage==5 and g.tour.rank==5 and g.tour.medals==31 and g.tour.skills==[2,2,1]
					and g.tour.upgrades==gear and g.tour.shock_multiplier()==24 and g.tour.cash==0 and g.tour.motor==0
					and g.orbital_clock==null and g.aurora_show!=null and g.field.live_count==100000000)
		g.free()
		if not t.check(ok,["Ocean earned","Arena earned","Orbital clock earned","Aurora earned","reload the 100M contract with all fittings"][step]):
			break
	await create_timer(0.45).timeout
	t.finish(self)
