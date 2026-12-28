extends "res://verify/focused/uniform_sales.gd"
## Dummy-only logical cue dispatch, not playback or mix evidence.
## Same fresh absolute path guard and staged earned kit as uniform-sales.
## No manual completion of either sack, no calls to _unload or page().
const Dispatch = preload("res://game/scale/port_dispatch.gd")
const Mix = preload("res://game/sounds.gd")
var _events: Array[StringName] = []
var _phase := "boot"
var _step_no := 0

func _fixture_name() -> String:
	return "rapid-confirmation"

func _watch_sound(node: Node) -> void:
	# Listen before the restored scene's first frame, not only after _arrive.
	if node.get_script()==Mix:
		node.connect(&"cue_dispatched",_cue)

func _cue(id: StringName) -> void:
	if id in [&"money",&"unload",&"shop_upgrade"]:
		_events.append(id)
		print("CONFIRM ",_phase," +",_step_no," ",id)

func _advance_station(n: int, label: String) -> void:
	_phase = label
	for i in n:
		_step_no = i+1
		g._physics_process(1.0/60.0)
	_step_no = 0

func _paid(amount: int, label: String) -> bool:
	return t.check(_events.count(&"money")==1 and _events.count(&"unload")==1 and j.kit.cash==amount
		and not j.kit.count and not j.kit.pending() and not g.save_failed,label+" / one money, one dock, settled balance")

func _at_station() -> void:
	g.eye.position = Vector3(0,1.64,8.5)
	g.eye.look_at(Vector3(0,1.05,10))
	g._update_hud()

func _sale_then_service() -> bool:
	_at_station()
	if not _add(1800):
		return false
	var due := j.kit.pending()
	var balance := j.kit.cash + due
	var refund := j.kit.service_refund()
	if not t.check(due==1800 and refund==608 and not j.kit.serviced,"earned Motor II lot, unclaimed service"):
		return false
	_events.clear()
	_phase = "early E"
	await _tap(KEY_E)
	sold += due
	_advance_station(6,"early throw")
	if not t.check(g.playing and g.station.bag.elapsed>=0.0 and not _events.has(&"money") and j.kit.cash==balance and j.kit.count==0
			and _events.count(&"unload")==1,"E paid with sack still airborne"):
		return false
	_phase = "early B"
	await _tap(KEY_B)
	if not t.check(g.pages.mode=="shop" and not g.playing,"B entered Supplies before landing"):
		return false
	# Continue after a missing dispatch so a chime delayed until Esc is logged.
	_paid(balance,"by shop entry before any refund")
	_advance_station(50,"paused shop")
	_paid(balance,"shop stays open")
	_phase = "service"
	if not await _choose(g.pages.shop,"Buy_service"):
		return false
	balance += refund
	t.check(j.kit.serviced and not j.kit.service_refund() and _events.count(&"shop_upgrade")==1,
		"one service confirmation, no second cash sound")
	_paid(balance,"service refunded exactly once")
	_phase = "back"
	await _tap(KEY_ESCAPE)
	if not t.check(g.playing and g.pages.mode.is_empty(),"Esc returns to room"):
		return false
	_advance_station(90,"after service")
	t.check(g.station.bag.elapsed<0.0,"early throw is finished")
	_paid(balance,"no delayed credit after Esc")
	_phase = "cold"
	if not g.link.checkpoint() or not await _resume(VENUE_SCENE):
		return false
	_at_station()
	_advance_station(90,"cold station")
	_paid(balance,"cold Resume keeps payment silent")
	await _tap(KEY_E)
	_advance_station(50,"cold empty E")
	return _paid(balance,"empty E after reload") and t.check(j.kit.serviced and g.field.live_count==1000000-sold
		and _events.count(&"shop_upgrade")==1,"service and sold IDs survived reload without replay")

func _stationary() -> bool:
	_at_station()
	if not _add(1800):
		return false
	var balance := j.kit.cash + j.kit.pending()
	_events.clear()
	_phase = "ordinary E"
	await _tap(KEY_E)
	sold += 1800
	_advance_station(40,"ordinary in transit")
	t.check(g.station.bag.elapsed>=0 and not _events.has(&"money"),"no chime through 40/60 s")
	_advance_station(1,"ordinary landing")
	t.check(g.station.bag.elapsed<0 and g.playing,"ordinary throw landed before menu")
	_paid(balance,"normal animation completed")
	await _tap(KEY_B)
	if not t.check(g.pages.mode=="shop","ordinary B"):
		return false
	_paid(balance,"no second receipt on later B")
	await _tap(KEY_ESCAPE)
	_advance_station(60,"later Esc")
	return _paid(balance,"stationary after menu")

func _overlap() -> bool:
	var balance := j.kit.cash
	_events.clear()
	for n in [21,37]:
		if not _add(n):
			return false
		_phase = "quick sale "+str(n)
		await _tap(KEY_E)
		sold += n
		balance += n
		_advance_station(6,"in flight")
		t.check(j.kit.cash==balance and not j.kit.count and g.station.bag.elapsed>=0,"each load settled, newest throw active")
		if n==21:
			t.check(_events.count(&"unload")==1 and not _events.has(&"money"),"first animation still in progress")
		else:
			t.check(_events.count(&"unload")==2 and _events.count(&"money")==1,"second transfer flushed only the first pending chime")
	_advance_station(90,"final landing")
	return t.check(_events.count(&"unload")==2 and _events.count(&"money")==2 and j.kit.cash==balance and not g.save_failed,
		"two distinct sales got two receipts")

func _port_stage() -> bool:
	# Stage the remaining Ballroom and Winter masks as in journey_cycles.
	# Only inventory for the two Port interactions is needed.
	cursor = 0
	while g.field.live_count:
		if not _lot(g.field,mini(j.kit.capacity(),g.field.live_count)) or j.tour.unload()<=0:
			return false
	g.field.lost_key = true
	var data: Dictionary = g.field.snapshot()
	data.gallery_found = 7
	data.gallery_mask = 7
	if not j.tour.claim_ticket.stamp(0,7) or not j.travel(3,data) or not _floor(3,false,3):
		return false
	return await _resume(VENUE_SCENE)

func _port_lot(side: int) -> bool:
	cursor = 0
	if not _lot(g.field,1800):
		return false
	var stop: Vector2 = Dispatch.STOPS[side]
	var at := stop + Vector2(-signf(stop.x)*1.6,0)
	g.eye.position = Vector3(at.x,1.64+g.field.footing(at),at.y)
	g.eye.look_at(g.port_dispatch.target(side))
	g._update_hud()
	return t.check(g.port_dispatch.endpoint(g.eye.position)==side and j.kit.pending()==1800,"Port Mail loaded "+str(side))

func _port_cues() -> bool:
	if not await _port_stage() or j.current!=4 or not _port_lot(0):
		return false
	var balance := j.kit.cash + j.kit.pending()
	_events.clear()
	_phase = "west sale"
	await _tap(KEY_E)
	_advance_station(60,"west throw")
	if not _paid(balance,"direct west dispatch") or j.donated or not _port_lot(1):
		return false
	_events.clear()
	_phase = "east donation"
	await _tap(KEY_E)
	if not t.check(g.pages.mode=="freight","east opens cargo menu") or not await _choose(g.pages.port,"DonateCargo"):
		return false
	_advance_station(90,"gift")
	# The counter shows the paper landing, then closes itself.
	for i in 400:
		if g.playing:
			break
		await process_frame
	return t.check(g.playing and not g.save_failed and j.donated==1800 and j.kit.cash==balance
		and not j.kit.count and not j.kit.pending() and _events.count(&"unload")==1 and not _events.has(&"money"),
		"donation dispatches one sack but no payment")

func _route_sales() -> bool:
	node_added.connect(_watch_sound)
	if not _hotel_earnings() or not await _resume(HOTEL_SCENE) or not await _door(true):
		return false
	if not await _sale_then_service() or not await _stationary() or not await _overlap():
		return false
	return await _port_cues()
