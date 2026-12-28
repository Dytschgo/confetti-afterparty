extends "res://verify/focused/first_prestige.gd"
## Fork one earned perfect Sunrise sale into two Winter routes. Both use W
## walking and assisted nearest-paper aim. Only the G shortcut moves the
## player between stops. Timings exclude menus, inspection, loading and saves.
const SPLIT := 375000
var split_tick := -1

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("winter-route")
	_run_winter.call_deferred()

func _advance_tick(g: Game) -> void:
	super._advance_tick(g)
	if g.tour.stage==1 and split_tick<0 and g.tour.removed>=SPLIT:
		split_tick = ticks

func _earn(path: String) -> bool:
	var g := _open_gallery(path)
	var ok := g.playing and g.tour.stage==0 and g.tour.cash==0 and g.tour.removed==0 and g.tour.generation==0
	for i in SHOP.size():
		if not ok:
			break
		ok = _sweep_bag(g) and _sell(g)
	ok = ok and g.tour.can_prestige() and g.tour.bin==0 and g.tour.motor==2 and g.tour.medals==1 and g._checkpoint()
	g.free()
	return t.check(ok,"fresh room, four earned sales and perfect clear")

func _continue_button(g: Game, method: StringName) -> bool:
	for b: Button in g.overlay.find_children("*","Button",true,false):
		if not b.is_visible_in_tree() or b.disabled:
			continue
		for connection in b.pressed.get_connections():
			var fn: Callable = connection.callable
			if fn.get_object()==g and fn.get_method()==method and fn.get_bound_arguments()==[-1]:
				b.pressed.emit()
				return true
	return false

func _enter(g: Game, prestige: bool) -> bool:
	var wallet := g.tour.cash
	var fittings := g.tour.upgrades.duplicate()
	if not _travel(g,Vector2(0,-8.5)) or not g._at_gate():
		return false
	_tap(KEY_E)
	for method in [&"_confirm",&"_advance"]:
		if not (_choose(g,method) if prestige else _continue_button(g,method)):
			return false
	return t.check(g.playing and g.tour.stage==1 and g.tour.rank==int(prestige) and g.tour.cash==(0 if prestige else wallet)
		and g.tour.motor==(0 if prestige else 2) and g.tour.upgrades==fittings and g.field.live_count==3000000
		and _position(g)==START and not g.garden_pass.discovered,"Winter starts with the chosen branch's equipment")

func _guided_walk(g: Game, side: int) -> bool:
	_tap(KEY_G)
	_forward(true)
	for frame in 420:
		if g.garden_pass.endpoint(g.eye.position)==side or not g.playing:
			break
		_advance_tick(g)
	_forward(false)
	return t.check(g.garden_pass.endpoint(g.eye.position)==side,"walk to guided entrance")

func _winter_sale(g: Game, prestige: bool) -> Dictionary:
	ticks = 0
	pulls = 0
	empty = 0
	bursts = 0
	split_tick = -1
	inspection = -1
	walked_m = 0.0
	stalled = 0
	if not _guided_walk(g,1):
		return {}
	_tap(KEY_G)
	_advance_tick(g)
	t.check(g.garden_pass.discovered and _position(g).distance_to(Game.GardenPass.LANDINGS[0])<0.01 and g.charge==g._charge_cost(),"first ride arrives north with Q charged")
	var north_tick := ticks
	if not _sweep_bag(g):
		return {}
	var full_tick := ticks
	var full_walk := walked_m
	var held := g.tour.bin
	var balance := g.tour.cash
	var due := g.tour.pending_cash()
	if not _guided_walk(g,0):
		return {}
	var before := g.field.snapshot().columns as String
	var charge := g.charge
	_tap(KEY_G)
	_advance_tick(g)
	t.check(g.garden_pass.discovered and g._near_station() and g.charge==charge,"G returns to the station without recharging Q twice")
	t.check(g.tour.bin==held and g.tour.cash==balance and g.field.snapshot().columns==before,"crossing alone never sells or changes paper")
	_tap(KEY_E)
	_advance_tick(g)
	var first_sale := ticks
	_tap(KEY_E)
	t.check(g.tour.bin==0 and g.tour.cash==balance+due and due==(550 if prestige else 412),"one sale at the landing, duplicate E ignored")
	_tap(KEY_B)
	var row := g.overlay.find_child("Upgrade_empty",true,false) as Button
	if not t.check(g.shopping and row!=null and not row.disabled and g.tour.upgrade_cost("empty")==390,"afford Easy Empty II at the landing"):
		return {}
	row.pressed.emit()
	if g.shopping:
		_tap(KEY_ESCAPE)
	t.check(g.playing and g.tour.cash==balance+due-390 and g.tour.quick_bonus()==4.0,"buy permanent four-second boost")
	var data := {"prestige":prestige,"rank":g.tour.rank,"power":g.tour.power(),"capacity":g.tour.capacity(),
		"split_375k":split_tick,"full_tick":full_tick,"first_sale_tick":first_sale,"first_sale_s":first_sale*DT,
		"north_tick":north_tick,"held":held,"paid":due,"cash":g.tour.cash,"attempts":pulls,"misses":empty,"q":bursts,
		"walk_m":walked_m,"walk_to_pass_m":walked_m-full_walk,"inspection":inspection}
	print("WINTER_ROUTE ",JSON.stringify(data))
	return data

func _compare(path: String, prestige: bool) -> Dictionary:
	var g := _open_gallery(path)
	var data := {}
	if t.check(_enter(g,prestige),"walk to ballroom gate and choose branch"):
		data = _winter_sale(g,prestige)
	var original := g.field.snapshot()
	g.free()
	if data.is_empty():
		return {}
	g = _open_gallery(path)
	t.check(g.garden_pass.discovered and g.tour.upgrade_level("empty")==2 and g.tour.cash==data.cash and g.tour.bin==0
		and g.field.snapshot()==original and g.tour.rank==int(prestige),"restore exact field, payout, pass and fitting")
	if _guided_walk(g,1):
		_tap(KEY_G)
		t.check(_position(g).distance_to(Game.GardenPass.LANDINGS[0])<0.01 and g.charge==0,"ride back north after reopening without farming charge")
	g.free()
	return data

func _run_winter() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("winter-route")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	var earned := path.path_join("sunrise")
	if _earn(earned) and _fork(earned,path.path_join("boost")) and _fork(earned,path.path_join("keep")):
		await process_frame
		var boost := _compare(path.path_join("boost"),true)
		await process_frame
		var keep := _compare(path.path_join("keep"),false)
		t.check(not boost.is_empty() and not keep.is_empty() and boost.power>keep.power and boost.split_375k>0
			and keep.split_375k>0 and boost.held>keep.held,"two earned routes compared at the same 375k split")
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
