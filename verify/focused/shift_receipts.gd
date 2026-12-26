extends "res://verify/focused/connected_effects.gd"
## Reuse connected-effects' disposable-save guard and key/button events.
## Fixtures stage positions, equipment, Q charge and prior freight. Only
## gameplay gets to commit a cast or credit the wallet and room recorder.
const TOUR := "res://game/scale/grand_tour.tscn"
const Metal = preload("res://ui/ui_theme.gd")
const Port = preload("res://game/scale/port_dispatch.gd")

func _run() -> void:
	t = Fixture.new("shift-receipts")
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await process_frame
	var ok := _front_desk() and await _reopen() and await _visit(2) and _full_cycle()
	if ok:
		ok = await _visit(4) and _ocean_sales() and _mail_retry(0) and _mail_retry(1) and await _reopen()
	if ok:
		ok = await _visit(6) and _annex_cast() and t.check(
				not cues.has(&"full"),"service-only Q clear does not announce a full sale bag") and await _reopen()
	if ok:
		ok = await _visit(7) and _auto_transfer() and t.check(
				not cues.has(&"full"),"automatic Q sale never asks the player to empty the bag") and await _reopen()
	if ok:
		ok = await _visit(10) and _collector_full()
	_mouse(false)
	t.check(ok,"receipts survived hotel, mail, service and automatic payment checkpoints")
	if current_scene:
		current_scene.process_mode = Node.PROCESS_MODE_DISABLED
		for player: AudioStreamPlayer in current_scene.find_children("*","AudioStreamPlayer",true,false):
			player.stop()
		current_scene.queue_free()
	await process_frame
	await create_timer(0.5).timeout
	t.finish(self)

func _visit(room: int) -> bool:
	var j = current_scene.journey
	j.previous = room-1
	j.visited |= 1 << room
	j._select(room)
	j.kit.levels.motor = room+1
	j.kit.serviced = true
	j.kit.belt.tick(2.0)
	set_meta("journey_session",j)
	change_scene_to_file(TOUR)
	await scene_changed
	await process_frame
	cues.clear()
	current_scene.sound.cue_dispatched.connect(func(id): cues.append(id))
	return t.check(current_scene.playing and current_scene.journey==j and not j.pace().shock_uses
			and not j.pace().cash_paid,"no inherited payment or Q in "+j.title(room))

func _reopen() -> bool:
	# Do not checkpoint here. Read the last receipt saved by the game.
	var previous = current_scene.journey
	# A sale is written beside the picture. Wait for that writer, nothing more.
	t.check(previous.finish_autosave(),"the last sale reached the disk")
	var cash: int = previous.kit.cash
	var carry: int = previous.kit.carry
	var receipts := []
	for clock in previous.clocks:
		receipts.append(clock.snapshot().stats)
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await process_frame
	if not _choose(current_scene.ui,"ResumeButton"):
		return false
	if previous.current>=2 and not await _arrive(TOUR):
		return false
	var next = current_scene.journey
	var valid: bool = previous!=next and next.warning.is_empty() and next.current==previous.current
	for room in receipts.size():
		valid = valid and next.clocks[room].snapshot().stats==receipts[room]
	return t.check(valid and not current_scene.pages.receipt.visible and next.kit.cash==cash
			and next.kit.carry==carry and not next.kit.count,"Resume reads exact wallet and all room payment and Q records, no replay")

func _cast_ok(g, amount: int, gain: int) -> bool:
	var card = g.pages.receipt
	var p = g.journey.pace()
	var uses: int = p.shock_uses
	var marked := int(round(p.seconds*1000000))
	var ok: bool = amount>0 and card.visible and card.number.text==Metal.count(amount) and uses==1 \
			and p.shock_times()==[marked] and card.pending_delta==gain and not card.has_node("PendingGain")
	card._process(0.3)
	_edge(KEY_Q,true,true)
	_tap(KEY_Q)
	return t.check(ok and card.visible and is_equal_approx(card.age,0.3) and p.shock_uses==uses
			and p.shock_times()==[marked],"productive Q shows the actual count and pending gain exactly once")

func _menus(g, hotel: bool) -> bool:
	var words = g.pages.subtitles
	if hotel:
		g.cleaner_voice.play_line(&"start",g.cleaner_voice.EVENTS.start,false)
		g._process(0.01)
	else:
		# The speakers leave a pause after the last line, so the greeting of a
		# hall may still be waiting. Give it its turn.
		for i in 300:
			if g._audio.speaking():
				break
			g._audio.tick(1.0/30.0,g.tour,0,false,0.75,null,g.eye)
		g._update_hud()
	var playing: bool = words.visible and g.pages.receipt.visible
	var page := "pause" if hotel else "shop"
	var key := KEY_ESCAPE if hotel else KEY_B
	_tap(key)
	if hotel:
		g._process(0.01)
	else:
		g._update_hud()
	var hidden: bool = g.pages.mode==page and not words.visible and not g.pages.receipt.visible
	_tap(KEY_Q)
	_tap(KEY_ESCAPE)
	return t.check(playing and hidden and g.pages.mode.is_empty() and not g.pages.receipt.visible
			and g.journey.pace().shock_uses==1,page+" suppresses active caption, receipt and extra Q")

func _station_approach(g) -> bool:
	var k = g.journey.kit
	var cash: int = k.cash
	var held: int = k.count
	var quote: String = "$%d" % k.pending()
	g.ledger.pitch = -0.18
	g.ledger.yaw = PI/2
	g.ledger.position = Vector3(-1.55,0,6)
	g.update_pose()
	t.check(not g.context_text().contains("Move closer"),"distant station does not take over")
	g.ledger.position.x = -3.55 # 2.15 m east of the Lobby station
	g.ledger.yaw = -PI/2
	g.update_pose()
	t.check(not g.context_text().contains("Move closer"),"no station hint facing away")
	g.ledger.yaw = PI/2
	g.ledger.pitch = -1.1
	g.update_pose()
	g.message("Room reward")
	t.check(g.context_text().begins_with("Move closer") and g.view_state().notice=="Room reward",
			"looking down at the station mat still gives guidance and keeps unrelated awards")
	g.notice_time = 0.0
	g.ledger.pitch = -0.18
	g.update_pose()
	_tap(KEY_E)
	var hint: Dictionary = g.view_state()
	if not t.check(held>0 and not g.near_station() and g.ledger.unload_elapsed<0 and k.cash==cash and k.count==held
			and hint.prompt=="Move closer to sell · "+quote+" pending" and hint.notice=="","E denied outside, quoted amount without stale toast"):
		return false
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = KEY_W
		event.physical_keycode = KEY_W
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		if down:
			g._physics_process(1.0/60)
			t.check(not g.near_station(),"one step still outside 2.05 m")
			g._physics_process(1.0/60)
	if not t.check(g.near_station() and g.context_text()=="E  Unload "+quote+"    B  Supplies","walk across the original 2.05 m threshold"):
		return false
	_tap(KEY_E)
	g._physics_process(0.1)
	g._process(1.0/60.0)
	var hud = g.ui.hud
	return t.check(g.ledger.unload_elapsed>=0 and k.count==held and k.cash==cash and not hud.prompt_panel.is_visible_in_tree()
			and hud.unload_caption.is_visible_in_tree() and hud.unload_caption.text=="Unloading • stay in range"
			and hud.unload_value.is_visible_in_tree() and not hud.notice_panel.visible,"one combined progress panel during the timed sale")

func _front_desk() -> bool:
	var g = current_scene
	if not _choose(g.ui,"StartButton"):
		return false
	var j = g.journey
	var k = j.kit
	k.cash = 1000
	if not k.buy("vacuum") or not k.buy("shock") or not k.buy("empty") or not k.belt.grant_shock():
		return false
	var cash: int = k.cash
	g.ledger.pitch = 0.15
	g.update_pose()
	_tap(KEY_Q)
	t.check(not g.pages.receipt.visible and not j.pace().shock_uses and k.belt.ready("shock"),"sky miss keeps charge and records nothing")
	g.ledger.position = Vector3(-3,0,4.5)
	g.ledger.yaw = 0
	g.ledger.pitch = -0.82
	g.update_pose()
	g._physics_process(0.05)
	_tap(KEY_Q)
	var picked: int = j.removed()
	if not _cast_ok(g,picked,picked) or not _menus(g,true):
		return false
	if not _station_approach(g):
		return false
	var station := Vector3(-4.3,0,6)
	var hud = g.ui.hud
	var quote: String = hud.pending_label.text
	var fill: float = hud.bag_meter.target
	g.ledger.position = Vector3.ZERO
	g._physics_process(0.1)
	g._process(1.0/60.0)
	t.check(not hud.unload_panel.visible and fill>0 and hud.bag_meter.target==fill
			and hud.pending_label.text==quote and quote=="+%s pending"%Metal.money(picked),
			"cancelling unload hides the transfer immediately and keeps the loaded bag and quote")
	t.check(g.ledger.unload_elapsed<0 and k.cash==cash and k.count==picked and not j.pace().cash_paid,
			"abandoned unloading has no sale and keeps the Q pickup")
	g.ledger.position = station
	g.update_pose()
	_tap(KEY_E)
	t.check(g.view_state().notice=="","retry retires the old cancellation message")
	var duration: float = g.ledger.unload_duration
	g._process(1.0/60.0)
	t.check(hud.unload_panel.visible and hud.unload_value.text=="0%" and not hud.prompt_panel.visible,
			"retry begins a fresh single transfer at zero")
	g._physics_process(duration-0.003)
	g._process(0.1)
	t.check(hud.unload_value.text=="99%" and hud.bag_meter.target==fill and hud.pending_label.text==quote,
			"last cancellable tick keeps the pending quote and never shows a completed sale")
	_tap(KEY_E)
	t.check(duration<2.8 and not j.pace().cash_paid and k.count==picked,"Easy Empty remains unpaid just before settlement")
	g._physics_process(0.013)
	g._process(1.0/60.0)
	t.check(not hud.unload_panel.visible and hud.bag_meter.shown==0.0 and hud.bag_meter.target==0.0
			and hud.cash_label.text==Metal.money(cash+picked) and hud.pending_label.text!=quote,
			"sale switches the meter, credit and prompt together on the first refreshed frame")
	_tap(KEY_E)
	g._physics_process(0.1)
	g.ledger.position = Vector3(-3.55,0,6)
	g.update_pose()
	t.check(not g.context_text().contains("Move closer"),"no sale hint with an empty bag")
	return t.check(not k.count and k.cash==cash+picked and j.pace().cash_paid==picked,
			"one accelerated lobby payment despite repeated E")

func _at(g, x: float, z: float) -> void:
	g.eye.position = Vector3(x,1.64+g.field.footing(Vector2(x,z)),z)
	g.eye.rotation = Vector3(-1.1,0,0)
	g._physics_process(0.05)

func _ocean_sales() -> bool:
	var g = current_scene
	var j = g.journey
	var k = j.kit
	var cash: int = k.cash
	_at(g,0,8.2)
	k.deposit(1)
	_tap(KEY_E)
	t.check(k.cash==cash+1 and not k.count and k.carry==0 and j.pace().cash_paid==1,
			"even a single piece has a payable value")
	_at(g,2,1)
	k.belt.grant_shock()
	_tap(KEY_Q)
	var picked: int = j.removed()
	if not _cast_ok(g,picked,picked) or not _menus(g,false):
		return false
	var due: int = 1+k.pending()
	var east: Vector2 = Port.STOPS[1]
	_at(g,east.x-1.6,east.y)
	_tap(KEY_E)
	if not t.check(g.pages.mode=="freight" and j.pace().cash_paid==1 and k.cash==cash+1,"mail counter opening grants no sale"):
		return false
	if not _choose(g.pages.port,"SellCargo"):
		return false
	t.check(due>0 and k.cash==cash+due and j.pace().cash_paid==due and not k.count,"east Port Mail counts the Q freight once")
	# Odd-sized cargo lots must also settle exactly.
	k.deposit(1371)
	due += k.pending()
	_at(g,0,8.2)
	_tap(KEY_E)
	_tap(KEY_E)
	t.check(not k.count and k.cash==cash+due and j.pace().cash_paid==due,"station payment adds to mail and rejects empty repeat")
	g.port_dispatch.tick(2.0)
	k.deposit(3148)
	due += k.pending()
	var west: Vector2 = Port.STOPS[0]
	_at(g,west.x+1.6,west.y)
	_tap(KEY_E)
	_tap(KEY_E)
	return t.check(not k.count and k.cash==cash+due and j.pace().cash_paid==due,"west chute dispatch adds only one payment")

func _mail_retry(side: int) -> bool:
	var g = current_scene
	var j = g.journey
	var k = j.kit
	var mail = g.port_dispatch
	var stop: Vector2 = Port.STOPS[side]
	_at(g,stop.x-signf(stop.x)*1.8,stop.y)
	for i in 45:
		g._physics_process(1.0/60.0)
	var cash: int = k.cash
	var booked: int = j.pace().cash_paid
	var donated: int = j.donated
	var removed: int = j.removed()
	var chimes := cues.count(&"money")
	# Stage the first lot only. The second must be harvested during the toss.
	k.deposit(17)
	var due: int = k.pending()
	_tap(KEY_E)
	if side==1 and not _choose(g.pages.port,"SellCargo"):
		return false
	if not t.check(not k.count and k.cash==cash+due and mail.bag.elapsed==0.0 and mail.paid,
			"first mail sale launches the sack at chute %d" % side):
		return false
	g.eye.look_at(g.field.nearest(g.eye.position))
	_mouse(true)
	for i in 12:
		g._physics_process(1.0/60.0)
	_mouse(false)
	var elapsed: float = mail.bag.elapsed
	var lot: int = k.count
	if not t.check(elapsed>0 and lot>0 and j.removed()==removed+lot and k.pending()>0,
			"held suction picks up a fresh lot during delivery"):
		return false
	var quote: int = k.pending()
	_tap(KEY_E)
	if side==1:
		for i in 48:
			g._physics_process(1.0/60.0)
		if not t.check(g.pages.mode=="freight" and not g.playing and mail.bag.elapsed==elapsed
				and k.count==lot and k.cash==cash+due and j.pace().cash_paid==booked+due,
				"east confirmation pauses the toss without settling the second lot"):
			return false
		if not _choose(g.pages.port,"SellCargo"):
			return false
	due += quote
	if not t.check(g.playing and not k.count and k.cash==cash+due and j.pace().cash_paid==booked+due
			and mail.bag.elapsed==0.0 and mail.paid and mail.lamps[side].emission.is_equal_approx(Port.SENT)
			and cues.count(&"money")==chimes+1,"second sale replaces only the previous visual at chute %d" % side):
		return false
	g._physics_process(1.0/60.0)
	elapsed = mail.bag.elapsed
	if side==0:
		_tap(KEY_E)
		t.check(mail.bag.elapsed==elapsed and mail.paid,"empty retry leaves the new sack and its sound alone")
	for i in 45:
		g._physics_process(1.0/60.0)
	return t.check(mail.bag.elapsed<0 and not mail.paid and mail.lamps[side].emission.is_equal_approx(Port.READY)
			and cues.count(&"money")==chimes+2 and not k.count and k.cash==cash+due
			and j.pace().cash_paid==booked+due and j.donated==donated and j.removed()==removed+lot,
			"both sales settle once with two chimes, no donation and no replay")

func _annex_cast() -> bool:
	var g = current_scene
	var j = g.journey
	_at(g,0,8.2)
	g.eye.look_at(g.service_beacon.aim_point())
	_tap(KEY_E)
	if not t.check(g.service.inside,"E into the Annex"):
		return false
	var s = g.service
	g.eye.position = s.OFFSET+Vector3(-6,1.64,-3.1)
	g.eye.look_at(s.point(0))
	j.kit.belt.grant_shock()
	_tap(KEY_Q)
	var n: int = 640-s.live[0]
	if not _cast_ok(g,n,0):
		return false
	var card = g.pages.receipt
	card._process(0.86)
	t.check(card.visible and card.modulate.a<0.1,"receipt fades before 1.2 seconds")
	card._process(0.05)
	return t.check(not card.visible and n==640 and not j.kit.count and not j.removed() and not j.pace().cash_paid,
			"service clear records Q without main-floor paper, pending cash or sale")

func _auto_transfer() -> bool:
	var g = current_scene
	var j = g.journey
	var k = j.kit
	# Legacy Logistics II fixture, just short of a full bag.
	g.tour.skills[2] = 2
	k.deposit(k.capacity()-2015)
	var cash: int = k.cash
	var pending: int = k.pending()
	var paid: int = k.capacity()
	_at(g,2,1)
	k.belt.grant_shock()
	_tap(KEY_Q)
	return _cast_ok(g,2015,paid-pending) and t.check(j.removed()==2015 and not k.count
			and k.cash==cash+paid and j.pace().cash_paid==paid,"full-bin Q records its sale before auto-transfer checkpoint")

# Only prior cargo is staged. The final ID must come from the live room via
# LMB, and the player has to sell at the station before hearing FULL again.
func _fill_last(g, ordinal: int) -> bool:
	var j = g.journey
	var k = j.kit
	var prior: int = j.removed()
	var live: int = g.field.live_count
	var count: int = k.capacity()
	if not t.check(k.count==0 and k.deposit(count-1),"stage one free slot"):
		return false
	g._physics_process(1.0/60.0)
	t.check(cues.count(&"full")==ordinal-1,"one free slot is quiet")
	_mouse(true)
	for i in 30:
		g._physics_process(1.0/60.0)
		if k.count==count:
			break
	t.check(k.count==count and j.removed()==prior+1 and g.field.live_count==live-1,
			"LMB filled the last slot with exactly one live ID")
	t.check(cues.count(&"full")==ordinal,"one immediate FULL at capacity, fill %d"%ordinal)
	for i in 36:
		g._physics_process(1.0/60.0)
	_mouse(false)
	_mouse(true)
	g._physics_process(1.0/60.0)
	_mouse(false)
	g._physics_process(1.0/60.0)
	return t.check(k.count==count and j.removed()==prior+1 and g.field.live_count==live-1
			and cues.count(&"full")==ordinal,"held and retried LMB cannot repeat FULL or take another ID")

func _full_cycle() -> bool:
	var g = current_scene
	var j = g.journey
	for ordinal in [1,2]:
		_at(g,4,-2)
		if not _fill_last(g,ordinal):
			return false
		var due: int = j.kit.pending()
		var cash: int = j.kit.cash
		var paid: int = j.pace().cash_paid
		_at(g,0,8.2)
		_tap(KEY_E)
		if not t.check(due>0 and not j.kit.count and j.kit.cash==cash+due
				and j.pace().cash_paid==paid+due and cues.count(&"full")==ordinal,
				"E settles one full bag without another FULL cue"):
			return false
	return true

func _collector_full() -> bool:
	var g = current_scene
	g.tour.skills[2] = 0 # End the preceding legacy auto-transfer fixture.
	_at(g,0,8.2)
	_tap(KEY_V)
	if not t.check(g.ride.mounted,"board the Rail Collector"):
		return false
	# Same approach as ride_game. Move the rollers beyond the bare apron.
	for i in 36:
		g._drive_step(1.0/60.0,1.0,0.0,false)
	for i in 36:
		g._drive_step(1.0/60.0,1.0,0.28,false)
	return _fill_last(g,1)
