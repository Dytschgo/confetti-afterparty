extends "res://verify/focused/uniform_sales.gd"
## C and X require space. The station and rooms share one running timer.
## Staged hotel and Ballroom lots, actual keys and a fresh profile.
func _fixture_name() -> String:
	return "full-belt"

func _guard(label:String) -> void:
	var before: Dictionary = j.kit.belt.snapshot().duplicate(true)
	await _tap(KEY_C)
	await _tap(KEY_X)
	t.check(j.kit.belt.snapshot()==before and j.kit.belt.ready("magnet") and j.kit.belt.ready("overdrive"),
			label+" cannot waste a burst with a full bag")

func _route_sales() -> bool:
	if not _hotel_earnings() or not j.kit.buy("magnet") or not j.kit.buy("overdrive") or not j.checkpoint():
		return false
	if not await _resume(HOTEL_SCENE) or not await _door(true) or not _add(1815):
		return false
	await _guard("Ballroom")
	if not await _door(false) or not await _resume(HOTEL_SCENE):
		return false
	t.check(j.kit.count==1815 and j.kit.pending()==1815 and j.kit.cash==32,"full and unsold through travel")
	await _guard("Lobby")
	if not await _unload(false) or not j.travel(2) or not await _resume(VENUE_SCENE):
		return false
	# Real button presses with empty storage should start both abilities.
	await _tap(KEY_C)
	await _tap(KEY_X)
	var belt := j.kit.belt
	if not t.check(belt.slot("magnet").active and belt.slot("overdrive").active,"working C and X before filling"):
		return false
	j.tick(0.5)
	var before := belt.snapshot()
	if not _add(1815):
		return false
	j.tick(6.0)
	t.check(belt.snapshot()==before and g.pages.bar.accessibility_name.count("paused")==2,
			"six seconds full cannot spend either running bonus, both wells show pause")
	if not await _door(false) or not await _resume(HOTEL_SCENE):
		return false
	t.check(j.kit.belt.snapshot()==before,"full-bag active windows survive travel and Resume")
	await _tap(KEY_C)
	t.check(g.notice.contains("Bag full") and not g.notice.contains("Ready in"),
			"stowed active timer never claims to be counting down")
	if not await _unload(true):
		return false
	j.tick(0.5)
	t.check(j.kit.belt.slot("magnet").active_seconds==3.0 and j.kit.belt.slot("overdrive").active_seconds==3.0,
			"both four-second abilities resume from the held remainder")
	j.tick(3.1)
	t.check(not j.kit.belt.ready("overdrive") and not j.kit.belt.slot("magnet").active,"cooldowns started")
	if not j.travel(2) or not await _resume(VENUE_SCENE) or not _add(1815):
		return false
	j.tick(25.0)
	t.check(j.kit.belt.ready("overdrive") and j.kit.belt.ready("magnet"),"spent cooldowns run even while full")
	return await _cancel_partial()

func _cancel_partial() -> bool:
	g.eye.position = Vector3(0,1.64,8.5)
	await _tap(KEY_E)
	if not t.check(j.kit.count==0,"start with an empty bag"):
		return false
	sold += 1815
	if not _add(37):
		return false
	await _tap(KEY_C)
	await _tap(KEY_X)
	if not await _door(false):
		return false
	var k := j.kit
	var at: Vector2 = g.venue.station()
	j.hotel.position = Vector3(at.x,0,at.y-1.0)
	g.update_pose()
	var cash := k.cash
	var start := k.belt.snapshot()
	await _tap(KEY_E)
	for frame in 70:
		g._physics_process(1.0/60.0)
	t.check(j.hotel.unload_elapsed>1.0 and k.count==37 and k.count<k.capacity()
			and k.belt.snapshot()==start,"partial unload alone pauses both bursts")
	j.hotel.position.z = at.y-3.6
	g.update_pose()
	g._physics_process(1.0/60.0)
	t.check(j.hotel.unload_elapsed<0.0 and k.cash==cash and k.pending()==37 and k.count==37
			and k.belt.snapshot()==start,"cancelling keeps all paper, cash and active time")
	var c: float = k.belt.slot("overdrive").active_seconds
	var x: float = k.belt.slot("magnet").active_seconds
	for frame in 30:
		g._physics_process(1.0/60.0)
	return t.check(c>0.5 and x>0.5 and is_equal_approx(k.belt.slot("overdrive").active_seconds,c-0.5)
			and is_equal_approx(k.belt.slot("magnet").active_seconds,x-0.5),"both timers resume after cancellation")

func _unload(active: bool) -> bool:
	var k := j.kit
	var money := k.cash
	var before := k.belt.snapshot()
	var station: Vector2 = g.venue.station()
	j.hotel.position = Vector3(station.x,0,station.y-1.0)
	g.update_pose()
	await _tap(KEY_E)
	if not t.check(j.hotel.unload_elapsed>=0 and k.cash==money,"transfer is timed in Lobby"):
		return false
	g._process(1.0/60.0)
	if active:
		t.check(g.pages.bar.accessibility_name.count("paused")==2,"both boosts visibly held during transfer")
	for frame in 181:
		g._physics_process(1.0/60.0)
		if j.hotel.unload_elapsed<0:
			break
	sold += 1815
	return t.check(k.cash==money+1815 and k.count==0 and k.belt.snapshot()==before,
			"sale settles once, no burst time spent unloading")
