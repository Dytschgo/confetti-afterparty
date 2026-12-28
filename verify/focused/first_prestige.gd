extends "res://verify/focused/first_routes.gd"
## Fresh Tour, no seeded inventory or progress. The aim assist chooses live
## targets like F. Only W moves the player, even on returns and the exit.
## Ticks exclude menu decisions, reading, discovery inspection and loading.
const LIMIT := 36000
const SHOP := [["motor","tips"],["motor","speed","bag"],["wide","shock","empty"],[]]
var quota_tick := -1
var clear_tick := -1
var bursts := 0
var purchases := []
var sales := []
var moving := false

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("first-prestige")
	_prove.call_deferred()

func _forward(down: bool) -> void:
	if moving != down:
		_key(KEY_W,down)
		moving = down

func _advance_tick(g: Game) -> void:
	_step(g)
	if g.finds.current:
		_inspect(g)
	if quota_tick<0 and g.tour.removed>=g.tour.quota():
		quota_tick = ticks
		t.check(not g.tour.can_prestige() and g.tour.removed<g.tour.total(),"70 percent offers travel before prestige")
	if clear_tick<0 and not g.field.live_count:
		clear_tick = ticks

func _travel(g: Game, to: Vector2) -> bool:
	_forward(true)
	for frame in 640:
		var offset := to-_position(g)
		if ticks>=LIMIT or offset.length()<0.08 or not g.playing:
			break
		_look_at(g,Vector3(to.x,1.64,to.y))
		_advance_tick(g)
	_forward(false)
	return t.check(_position(g).distance_to(to)<0.08,"walk to "+str(to))

func _sweep_bag(g: Game) -> bool:
	var last := ticks
	_primary(true)
	while g.playing and g.field.live_count and g.tour.bin<g.tour.capacity() and ticks<LIMIT and ticks-last<480:
		var before := g.tour.removed
		if moving or g.cooldown<=DT+0.000001 or g.charge>=g._charge_cost():
			var next := g.field.nearest(g.eye.position)
			# Approach perimeter paper along the aisle inside the booth
			# line; sweep the last metres from there without pushing into seats.
			var approach := Vector3(clampf(next.x,-9.4,9.4),next.y,clampf(next.z,-9.1,9.1))
			var walk := next.distance_to(g.eye.position)>3.0 and _position(g).distance_to(Vector2(approach.x,approach.z))>0.1
			_look_at(g,approach if walk else next)
			_forward(walk)
			if not walk and g.charge>=g._charge_cost() and g.pulse_time<=0:
				_tap(KEY_Q)
				bursts += int(g.tour.removed>before)
		_advance_tick(g)
		if g.tour.removed>before:
			last = ticks
	_primary(false)
	_forward(false)
	if g.tour.bin<g.tour.capacity() and g.field.live_count:
		print("PRESTIGE stalled ",ticks," ",g.tour.removed," ",g.eye.position," target ",g.field.nearest(g.eye.position))
	return t.check(g.playing and (not g.field.live_count or g.tour.bin==g.tour.capacity()),"clean to full bag or bare floor")

func _sell(g: Game) -> bool:
	if not _travel(g,START) or not g._near_station():
		return false
	var balance := g.tour.cash
	var due := g.tour.pending_cash()
	_tap(KEY_E)
	if not t.check(due>0 and g.tour.cash==balance+due and g.tour.bin==0,"sell all held paper once"):
		return false
	t.check(due==[200,275,412,193][sales.size()],"Tip Jar carries partial credit across unloads")
	sales.append([ticks,g.tour.removed,due])
	print("FIRST_SALE ",sales.back())
	for id in SHOP[sales.size()-1]:
		var cost := g.tour.upgrade_cost(id)
		balance = g.tour.cash
		if not g.shopping:
			_tap(KEY_B)
		var row := g.overlay.find_child("Upgrade_"+id,true,false) as Button
		if not t.check(g.shopping and row!=null and not row.disabled and balance>=cost,"afford "+id):
			return false
		row.pressed.emit()
		if not t.check(g.tour.cash==balance-cost,"debit "+id):
			return false
		purchases.append([ticks,id,cost])
	if g.shopping:
		_tap(KEY_ESCAPE)
	return g.playing

func _choose(g: Game, method: StringName) -> bool:
	for b: Button in g.overlay.find_children("*","Button",true,false):
		if not b.is_visible_in_tree() or b.disabled:
			continue
		for connection in b.pressed.get_connections():
			var callback: Callable = connection.callable
			if callback.get_object()==g and callback.get_method()==method and callback.get_bound_arguments()==[0]:
				b.pressed.emit()
				return true
	return false

func _play(g: Game) -> bool:
	if not t.check(g.playing and g.tour.stage==0 and g.tour.cash==0 and g.tour.motor==0 and g.field.live_count==1000000 and _position(g)==START,"fresh Sunrise Ballroom"):
		return false
	for i in SHOP.size():
		if not _sweep_bag(g) or not _sell(g):
			return false
	if not t.check(g.tour.can_prestige() and quota_tick>0 and clear_tick>quota_tick and g.tour.medals==1 and g.tour.bin==0 and bursts>0,"perfect clear earned after quota"):
		return false
	t.check(g.tour.cash==340+(g.lost_key.value if g.field.lost_key else 0) and g.tour.tip_tenths==0,"eight purchases spend $740 of $1080 plus any earned key")
	var reset := g.tour.cash
	var gear := g.tour.upgrades.duplicate()
	if not _travel(g,Vector2(0,-8.5)) or not g._at_gate():
		return false
	_tap(KEY_E)
	if not t.check(_choose(g,&"_confirm") and g.confirming,"choose Turbine at exit"):
		return false
	if not t.check(_choose(g,&"_advance"),"confirm promotion"):
		return false
	print("FIRST_PRESTIGE ",JSON.stringify({"quota_tick":quota_tick,"clear_tick":clear_tick,"winter_tick":ticks,
		"simulation_s":ticks*DT,"walk_m":walked_m,"primary_attempts":pulls,"misses":empty,"successful_q":bursts,
		"inspection_tick":inspection,"sales":sales,"purchases":purchases,"cash_reset":reset}))
	return t.check(g.playing and g.tour.stage==1 and g.tour.rank==1 and g.tour.skills==[1,0,0] and g.tour.cash==0
		and g.tour.motor==0 and g.tour.upgrades==gear and g.field.live_count==3000000,"Winter Garden resets only temporary gear and money")

func _prove() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("first-prestige")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	var g := _open_gallery(path)
	var ok := _play(g)
	var gear := g.tour.upgrades.duplicate()
	g.free()
	if t.check(ok,"reach Winter Garden from new game"):
		await process_frame
		g = _open_gallery(path)
		t.check(g.playing and g.tour.stage==1 and g.tour.rank==1 and g.tour.skills==[1,0,0] and g.tour.medals==1
			and g.tour.cash==0 and g.tour.motor==0 and g.tour.bin==0 and g.tour.upgrades==gear and gear.values().min()==1
			and g.field.live_count==3000000,"reload promotion, medal, fresh field and all six workshop fittings")
		g.free()
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
