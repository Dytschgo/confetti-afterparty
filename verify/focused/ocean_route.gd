extends "res://verify/focused/winter_route.gd"
## One continuous earned save. No staged progress. Entrance, workshop and
## mail prompts use actual controls; aim and menu choices are assisted.
func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("ocean-route")
	_ocean_route.call_deferred()

func _shop_row(g: Game, id: String) -> bool:
	var level := g.tour.upgrade_level(id)
	var balance := g.tour.cash
	var cost := g.tour.upgrade_cost(id)
	_tap(KEY_B)
	var row := g.overlay.find_child("Upgrade_"+id,true,false) as Button
	if not t.check(g.shopping and row!=null and not row.disabled and balance>=cost and cost>0,"afford "+id):
		return false
	row.pressed.emit()
	if g.shopping:
		_tap(KEY_ESCAPE)
	print("OCEAN_BUY ",[g.tour.stage,ticks,id,level+1,cost,g.tour.cash])
	return t.check(g.playing and g.tour.cash==balance-cost and g.tour.upgrade_level(id)==level+1,"buy "+id+" once")

func _winter_clear(g: Game) -> bool:
	if not _enter(g,true):
		return false
	quota_tick = -1
	clear_tick = -1
	if _winter_sale(g,true).is_empty() or not _shop_row(g,"motor"):
		return false
	var next := ["wide","speed","bag","tips"]
	var deposits := 1
	for i in 6:
		if not g.field.live_count:
			break
		if not _sweep_bag(g) or not _travel(g,START):
			return false
		var due := g.tour.pending_cash()
		var cash := g.tour.cash
		_tap(KEY_E)
		_advance_tick(g)
		if not t.check(due>0 and g.tour.cash==cash+due and g.tour.bin==0,"Winter sale"):
			return false
		deposits += 1
		while not next.is_empty() and g.tour.cash>=g.tour.upgrade_cost(next.front()):
			if not _shop_row(g,next.pop_front()):
				return false
	if not t.check(next.is_empty() and g.tour.medals==3 and g.tour.can_prestige() and clear_tick>quota_tick and quota_tick>0,"full Winter clear with earned gear"):
		return false
	var gear := g.tour.upgrades.duplicate()
	if not _travel(g,Vector2(0,-8.5)) or not g._at_gate():
		return false
	var reset := g.tour.cash
	_tap(KEY_E)
	if not _choose(g,&"_confirm") or not _choose(g,&"_advance"):
		return false
	print("WINTER_CLEAR ",JSON.stringify({"quota_tick":quota_tick,"clear_tick":clear_tick,"exit_tick":ticks,"sim_s":ticks*DT,
		"sales":deposits,"cash_reset":reset,"walk_m":walked_m,"attempts":pulls,"misses":empty,"q":bursts}))
	return t.check(g.playing and g.port_dispatch!=null and g.tour.stage==2 and g.tour.rank==2 and g.tour.skills==[2,0,0]
		and g.tour.cash==0 and g.tour.motor==0 and g.tour.upgrades==gear and g.field.live_count==10000000,"second Turbine prestige opens fresh Ocean Terminal")

func _retain(g: Game, label: String) -> bool:
	var copy := g.origin_path.get_base_dir().path_join(label)
	if not g._checkpoint() or not _fork(g.origin_path,copy):
		return false
	var loaded := Tour.new()
	if not t.check(loaded.restore(copy) and loaded.generation==g.tour.generation and loaded.stage==2 and loaded.rank==2
		and loaded.cash==g.tour.cash and loaded.bin==g.tour.bin and loaded.removed==g.tour.removed and loaded.upgrades==g.tour.upgrades
		and (loaded.saved_field.is_empty() if g.tour.removed==0 else loaded.saved_field.columns==g.field.snapshot().columns),"verify earned copy "+label):
		return false
	print("OCEAN_CHECKPOINT ",copy," generation ",loaded.generation," held ",loaded.bin)
	return true

func _mail(g: Game) -> bool:
	ticks = 0
	walked_m = 0.0
	pulls = 0
	empty = 0
	bursts = 0
	if not _retain(g,"ocean-start") or not _sweep_bag(g) or not _retain(g,"ocean-full"):
		return false
	var filled := ticks
	var held := g.tour.bin
	var wallet := g.tour.cash
	var due := g.tour.pending_cash()
	# Reach the closer chute via the central aisle, away from booth legs.
	var side := 1 if _position(g).x>0 else 0
	var stop: Vector2 = Game.PortDispatch.STOPS[side]
	var line := Vector2(signf(stop.x)*9.35,stop.y)
	if not _travel(g,line) or not _travel(g,Vector2(signf(stop.x)*10.25,stop.y)):
		return false
	if not t.check(g.port_dispatch.endpoint(g.eye.position)==side and not g._near_station(),"reach mail chute on foot"):
		return false
	var here := g.eye.position
	_tap(KEY_G)
	var sold := ticks
	t.check(g.eye.position==here and g.port_dispatch.bag.visible and g.port_dispatch.paid and g.tour.bin==0
		and held==1200000 and due==1440 and g.tour.cash==wallet+due,"Port Mail pays Tip Jar II without moving player")
	_tap(KEY_G)
	for i in 60:
		_advance_tick(g)
	_tap(KEY_G)
	t.check(not g.port_dispatch.bag.visible and g.tour.cash==wallet+due,"duplicate G cannot pay twice")
	if not _travel(g,line) or not _travel(g,START) or not _shop_row(g,"shock"):
		return false
	print("OCEAN_SALE ",JSON.stringify({"full_tick":filled,"sale_tick":sold,"upgrade_tick":ticks,"sim_s":ticks*DT,
		"walk_m":walked_m,"held":held,"sale":due,"cash":g.tour.cash,"power":g.tour.power(),"attempts":pulls,"misses":empty,"q":bursts}))
	return t.check(g.tour.cash==wallet+due-900 and g.tour.shock_multiplier()==16 and g._charge_cost()==28,"mail proceeds fund Shockwave II")

func _ocean_route() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("ocean-route")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	if _earn(path):
		await process_frame
		var g := _open_gallery(path)
		var passed := _winter_clear(g) and _mail(g)
		var field := g.field.snapshot()
		var gear := g.tour.upgrades.duplicate()
		var cash := g.tour.cash
		g.free()
		if t.check(passed,"reach Ocean on earned progression"):
			await process_frame
			g = _open_gallery(path)
			t.check(g.playing and g.tour.stage==2 and g.tour.rank==2 and g.tour.skills==[2,0,0] and g.tour.medals==3
				and g.tour.upgrades==gear and gear.values().min()==2 and g.tour.cash==cash and g.tour.bin==0
				and g.field.snapshot()==field and g.tour.removed==1200000,"restore both promotions, mail, columns and six second-tier fittings")
			g.free()
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
