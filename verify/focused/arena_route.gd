extends "res://verify/focused/ocean_route.gd"
## Earn Ocean, compare a single matched walking line on two disposable
## copies, then continue the untouched $540 shift to Neon. All timings are
## physics ticks with assisted aim, excluding menus, loading and inspection.
const THIRD := 5400

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("arena-route")
	_arena_route.call_deferred()

func _reset_trace() -> void:
	ticks = 0
	walked_m = 0.0
	pulls = 0
	empty = 0
	bursts = 0
	inspection = -1
	stalled = 0
	quota_tick = -1
	clear_tick = -1

func _right(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _line(path: String, wide: bool) -> Dictionary:
	_reset_trace()
	var g := _open_gallery(path)
	if not t.check(g.tour.cash==540 and g.tour.removed==1200000 and g.tour.bin==0,"same earned $540 shift") or not _travel(g,Vector2(6.25,7.0)):
		g.free()
		return {}
	var state := str(g.field.snapshot().columns).sha256_text()
	_aim(g,Vector2.UP)
	var start := _position(g)
	_key(KEY_W,true)
	if wide:
		_right(true)
	else:
		_primary(true)
	var attempts := 0
	var hits := 0
	var first_radius := 0.0
	var peak := 0.0
	var left := g.field.remaining.duplicate()
	for frame in 240:
		var prior := g.tour.removed
		var timer := g.cooldown
		_advance_tick(g)
		attempts += int(g.cooldown>timer)
		if g.tour.removed>prior:
			hits += 1
			if hits==1:
				first_radius = g.pull_radius
			peak = maxf(peak,g.pull_radius)
	_key(KEY_W,false)
	_right(false)
	_primary(false)
	var end := _position(g)
	var used := 0
	var bare := 0
	for c in Field.CELLS:
		if left[c]>g.field.remaining[c]:
			used += 1
			bare += int(g.field.remaining[c]==0)
	var taken := g.tour.bin
	var due := g.tour.pending_cash()
	t.check(attempts>0 and hits>0 and hits<=attempts and is_equal_approx(first_radius,g.tour.radius()*(1.5 if wide else 1.0)),"live mouse mode and brush size")
	t.check(start.distance_to(end)>13.5 and taken>0 and g.field.live_count+taken==8800000,"walked matching 4s section and conserved pickups")
	if not _travel(g,START):
		g.free()
		return {}
	_tap(KEY_E)
	t.check(g.tour.bin==0 and g.tour.cash==540+due and due==((taken/1000)*12)/10,"settle only the matched section")
	var report := {"wide":wide,"hash":state,"start":str(start),"end":str(end),"attempts":attempts,"misses":attempts-hits,
		"taken":taken,"earned":due,"radius":first_radius,"peak_radius":peak,"cells_touched":used,"cells_cleared":bare}
	print("OCEAN_LINE ",JSON.stringify(report))
	g.free()
	return report

func _until_funded(g: Game) -> bool:
	# Use the regular route until the next deposit can cover the balance.
	if g.tour.cash+g.tour.capacity()/1000*12/10<THIRD:
		return _sweep_bag(g)
	_primary(true)
	for i in 1800:
		if not g.playing or g.tour.cash+g.tour.pending_cash()>=THIRD or g.tour.bin==g.tour.capacity():
			break
		if moving or g.cooldown<=DT+0.000001 or g.charge>=g._charge_cost():
			var target := g.field.nearest(g.eye.position)
			_look_at(g,target)
			_forward(target.distance_to(g.eye.position)>3.0)
			if not moving and g.charge>=g._charge_cost() and g.pulse_time<=0:
				var before := g.tour.removed
				_tap(KEY_Q)
				bursts += int(g.tour.removed>before)
		_advance_tick(g)
	_primary(false)
	_forward(false)
	return t.check(g.tour.cash+g.tour.pending_cash()>=THIRD,"first sufficient bag and wallet")

func _buy_third(g: Game) -> bool:
	if not t.check(g.tour.upgrade_cost("shock")==THIRD and g.tour.cash==540 and g.tour.upgrade_level("shock")==2,"Shockwave III cost at restart"):
		return false
	for i in 6:
		if not _until_funded(g):
			return false
		var earned_tick := ticks
		var balance := g.tour.cash
		var due := g.tour.pending_cash()
		if not _travel(g,START):
			return false
		if g.tour.cash+due>=THIRD and not _retain(g,"ocean-before-sale"):
			return false
		_tap(KEY_E)
		_advance_tick(g)
		t.check(g.tour.cash==balance+due and g.tour.bin==0 and balance<THIRD,"deposit before any other purchases")
		if g.tour.cash>=THIRD:
			print("OCEAN_AFFORD ",JSON.stringify({"pending_tick":earned_tick,"buy_tick":ticks,"sales":i+1,"cash":g.tour.cash,
				"removed":g.tour.removed,"since_540":g.tour.removed-1200000,"price":THIRD,"inspection_tick":inspection}))
			if not _retain(g,"ocean-shock-iii-ready") or not _shop_row(g,"shock"):
				return false
			return t.check(g.tour.shock_multiplier()==20 and g._charge_cost()==26,"Shockwave III installed") and _retain(g,"ocean-shock-iii")
	return false

func _intake(g: Game, method: StringName) -> bool:
	for b: Button in g.overlay.find_children("*","Button",true,false):
		for link in b.pressed.get_connections():
			var fn: Callable = link.callable
			if fn.get_object()==g and fn.get_method()==method and fn.get_bound_arguments()==[1] and b.is_visible_in_tree() and not b.disabled:
				b.pressed.emit()
				return true
	return false

func _to_arena(g: Game) -> bool:
	_reset_trace()
	if not _buy_third(g):
		return false
	var casts := bursts
	for i in 6:
		if not g.field.live_count:
			break
		if not _sweep_bag(g) or not _travel(g,START):
			return false
		_tap(KEY_E)
		_advance_tick(g)
		if i==0 and not _shop_row(g,"motor"):
			return false
	if not t.check(g.tour.can_prestige() and g.tour.medals==7 and g.tour.bin==0 and bursts>casts and clear_tick>quota_tick and quota_tick>0,"perfect Ocean with third-tier bursts"):
		return false
	if not _retain(g,"ocean-perfect") or not _travel(g,Vector2(0,-8.5)) or not g._at_gate():
		return false
	var gear := g.tour.upgrades.duplicate()
	var wallet := g.tour.cash
	_tap(KEY_E)
	if not _intake(g,&"_confirm") or not _intake(g,&"_advance"):
		return false
	print("OCEAN_CLEAR ",JSON.stringify({"from":"Ocean $540 save","quota":quota_tick,"clear":clear_tick,"exit":ticks,
		"sim_s":ticks*DT,"walk_m":walked_m,"attempts":pulls,"misses":empty,"q":bursts,"reset":wallet}))
	return t.check(g.playing and g.tour.stage==3 and g.tour.skills==[2,1,0] and g.tour.rank==3 and g.tour.upgrades==gear
		and g.tour.cash==0 and g.tour.motor==0 and g.field.live_count==30000000 and g.arena_show!=null,"third prestige earns Neon Arena and Vortex")

func _arena_route() -> void:
	var folder := Fixture.arg("save-dir")
	var base := folder.path_join("arena-route")
	if folder.is_empty() or DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(base)!=OK:
		quit(2)
		return
	var path := base.path_join("earned")
	if _earn(path):
		await process_frame
		var g := _open_gallery(path)
		var earned := _winter_clear(g) and _mail(g) and _retain(g,"ocean-540")
		g.free()
		if t.check(earned,"earn both promotions and the initial mail sale") and _fork(path,base.path_join("normal")) and _fork(path,base.path_join("wide")):
			await process_frame
			var a := _line(base.path_join("normal"),false)
			await process_frame
			var b := _line(base.path_join("wide"),true)
			t.check(not a.is_empty() and not b.is_empty() and a.hash==b.hash and a.start==b.start and a.end==b.end
				and a.attempts==b.attempts and b.radius>a.radius,"matched starting paper, walking, and pulse cadence")
			if not a.is_empty() and not b.is_empty():
				t.check(b.taken > a.taken*1.20 and b.taken <= a.taken*1.40 and b.earned > a.earned
					and b.cells_touched>a.cells_touched and b.misses<=a.misses,"Crosswind adds flow throughput without widening misses")
			await process_frame
			g = _open_gallery(path)
			var passed := _to_arena(g)
			var gear := g.tour.upgrades.duplicate()
			g.free()
			var arena := base.path_join("arena-start")
			if t.check(passed,"advance from earned Ocean to Neon") and _fork(path,arena):
				await process_frame
				# Reopen the continuing profile. Never launch the retained
				# entry, even if a future build autosaves on first visit.
				g = _open_gallery(path)
				t.check(g.playing and g.tour.stage==3 and g.tour.rank==3 and g.tour.skills==[2,1,0] and g.tour.medals==7
					and g.tour.upgrades==gear and g.tour.shock_multiplier()==20 and g.tour.cash==0 and g.tour.bin==0
					and g.field.live_count==30000000 and g.arena_show!=null,"reload the earned Arena start")
				g.free()
				var staged := Tour.new()
				t.check(staged.restore(arena) and staged.stage==3 and staged.removed==0 and staged.bin==0
					and staged.saved_field.is_empty() and staged.upgrades==gear,"pristine Arena checkpoint without loading it into gameplay")
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
