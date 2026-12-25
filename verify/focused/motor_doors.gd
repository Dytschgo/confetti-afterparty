extends "res://verify/focused/connected_restart.gd"
## Candidate-only integration. The inherited model route commits real hotel IDs,
## column decrements, sales, travel and snapshots. It stages the fan prerequisite,
## voluntary service and portrait mask. No aim, physics or pacing claims.
const FIRST_OFFER := Journey.FIRST_PACED_DRIVE
const FIRST_ROOM := FIRST_OFFER-2
const QUARTERS := [250000,750000,2500000,7500000,15000000,25000000,10000000,17500000]
const COST := [1750,3900,8000,18000,36000,52000,68000,86500]
const OLD_FIELDS := ["started","hotel","kit","marks","wall","current","last_away","visited",
	"rooms","clocks","travel","completed","legacy_return","ship","award"]

func _initialize() -> void:
	t = Fixture.new("motor-doors")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path) \
			or OS.get_cmdline_user_args() != PackedStringArray(["--save-dir="+path]):
		ship.free()
		quit(2)
		return
	_offers.call_deferred()

func _offers() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	t.check(await _matrix(),"fresh campaign, eight offers, restart and unversioned checkpoint")
	if current_scene:
		current_scene.queue_free()
	ship.free()
	await process_frame
	t.finish(self)

func _locked(room: int, cleaned: int) -> bool:
	var gate := j.drive_gate()
	var label: Variant = gate.get("label")
	return t.check(j.drives_paced and gate.get("room")==room and gate.get("target")==QUARTERS[room-2] \
		and gate.get("cleaned")==cleaned and gate.get("key")=="key%d"%(99+room) \
		and label is String and not str(label).is_empty() and (room!=2 or label=="Ballroom 25%") \
		and j.kit.level("motor")==room+1 and j.kit.price("motor")==COST[room-2],
		"Motor %d locked at %d from room %d: %s"%[room+2,cleaned,j.current,gate])

func _deny() -> bool:
	var before := j.kit.snapshot().duplicate(true)
	return t.check(j.kit.cash>=j.kit.price("motor") and not j.kit.affordable("motor") and j.unseen_drive()==0 \
		and not j.buy("motor") and not j.buy("motor") and not j.kit.buy("motor") \
		and not j.tour.upgrade() and not j.hotel.buy("motor") and j.kit.snapshot()==before,
		"funded denials through Journey, bound kit, Tour and Ledger preserve kit")

func _paid(f: Field, until: int) -> bool:
	while j.removed()<until:
		var n := mini(until-j.removed(),j.kit.capacity())
		if not _lot(f,n):
			return false
		var balance := j.kit.cash
		if j.kit.pending()!=n or j.tour.unload()!=n or j.tour.unload()!=0 or j.kit.cash!=balance+n:
			return false
	return j.removed()==until

func _shop_event(room: int, allow: bool) -> bool:
	if not await _title() or not await _choose(current_scene.ui,"ResumeButton"):
		return false
	if room>=2 and not await _arrive(VENUE_SCENE):
		return false
	await process_frame
	var g = current_scene
	var live: Journey = g.journey
	# The positive case is earned in Winter and carried back to the hotel.
	if room<2:
		var spot: Vector2 = g.venue.station()
		live.hotel.position = Vector3(spot.x,0,spot.y-1.0)
		live.hotel.yaw = PI
		g.update_pose()
	else:
		g.eye.position = Vector3(0,1.64,8.5)
	await physics_frame
	var offer := "B  Supplies  ·  Motor V ready" if allow else "B  Supplies"
	var actual: String = g.context_text() if room<2 else g.link.prompt()
	if not t.check(actual==offer and g.pages.supplies_prompt(live)==offer,
			"honest empty station invitation in room %d, %s"%[room,actual]):
		return false
	var untouched := live.kit.snapshot().duplicate(true)
	if room<2:
		if allow:
			# An affordable Find reminder sends B to Abilities. The drive
			# stays unseen until the player actually sees the Supplies tab.
			var hint := preload("res://game/campaign/find_offer.gd").new()
			hint.advance(0.01,live.kit,8,true,true)
			hint.advance(21.0,live.kit,8,true,true)
			if not t.check(hint.buying(live.kit,8) and g.pages.supplies_prompt(live,hint.buying(live.kit,8))=="B  Supplies"
					and live.unseen_drive()==5,"one B prompt while both Find and Motor V are available"):
				return false
			g.pages.show_page("shop",-1,{},true)
			var show_hint: bool = g.pages.shop.find_child("AbilitiesTab",true,false).has_focus()
			g.pages.close()
			if not t.check(show_hint and live.unseen_drive()==5 and live.kit.snapshot()==untouched,
					"viewing only Abilities leaves the fitting unseen and cash alone"):
				return false
		# Compare the two HUD quotes without committing any staged paper.
		if not t.check(live.kit.deposit(1208) and live.kit.pending()==1208,"stage a four-digit carried quote"):
			return false
		g.draw_ui()
		t.check(g.ui.hud.pending_label.text=="+$1,208 pending" and g.context_text()=="E  Unload $1,208    B  Supplies",
				"the amount on E matches the pending plate, without a motor offer")
		if not t.check(live.kit.donate(1208) and live.kit.snapshot()==untouched and g.context_text()==offer,
				"clear only the staged quote before continuing"):
			return false
		g.draw_ui()
	await _tap(KEY_B)
	if not t.check(g.pages.supplies_prompt(live)=="B  Supplies" and live.seen_drive==(5 if allow else 0)
			and live.kit.snapshot()==untouched and not live._snapshot().has("seen_drive"),
			"viewing a ready tier quiets only this session, no spending or stored choice"):
		return false
	if not t.check(live.current==room and g.pages.mode=="shop" and live.kit.cash>=COST[FIRST_ROOM-2] and live.kit.affordable("motor")==allow \
		and live.drive_gate().is_empty()==allow and live.kit.level("motor")==FIRST_OFFER-1,
		"cold Resume, B and funded offer in room %d"%room):
		return false
	var receipt = g.pages.shop.find_child("Receipt",true,false)
	if not allow and room < 2:
		# A refused Motor click must replace the previous receipt in both hotel shops.
		var payment: int = live.kit.price("wide")
		var initial: int = live.kit.cash
		if not await _choose(g.pages.shop,"Buy_wide") or not t.check(payment>0 and live.kit.cash==initial-payment
				and receipt.visible and receipt.text.contains("Big Sweep"), "paid hotel receipt %d: %s"%[room,receipt.text]):
			return false
	var before := live.kit.snapshot().duplicate(true)
	if not allow:
		if not await _choose(g.pages.shop,"Buy_motor") or not t.check(live.kit.snapshot()==before
				and receipt.visible and receipt.text=="Opens at Winter 25%",
				"locked Motor V answers without taking money in room %d: %s"%[room,receipt.text]):
			return false
	# Deliver a stale purchase intent directly to the live signal. A disabled
	# button alone must not let the controller spend on a locked motor.
	g.pages.shop.purchase.emit("motor")
	if allow:
		if not t.check(live.kit.level("motor")==FIRST_OFFER and live.kit.cash==before.cash-COST[FIRST_ROOM-2],
				"Lobby controller charges first gated motor once"):
			return false
	else:
		if not t.check(live.kit.snapshot()==before,"connected shop rejects locked motor in room %d"%room):
			return false
	await _tap(KEY_B)
	if not t.check(g.pages.mode!="shop","shop closes"):
		return false
	g.queue_free()
	await process_frame
	await process_frame
	return _open() and j.current==room and j.kit.level("motor")==int(before.levels.motor)+int(allow) \
		and j.kit.cash==before.cash-(COST[FIRST_ROOM-2] if allow else 0)

func _alternates(room: int, below: int) -> bool:
	# Synthetic alternate histories in RAM ONLY. A real forward trip requires
	# 100%, so no legal new run can isolate visited from the 25% predicate.
	var grade := j.kit.level("motor")
	var money := j.kit.cash
	var visits := j.visited
	j.visited |= 1 << (room+1)
	var next_ok := j.drive_gate().is_empty() and j.kit.affordable("motor")
	j.visited = visits
	if not t.check(next_ok and _locked(room,below),"following floor independently waives the requirement"):
		return false
	if room<9:
		j.visited |= 1 << 10
		var end_ok := j.drive_gate().is_empty()
		j.visited = visits
		if not t.check(end_ok,"later visit without adjacent bit also waives requirement"):
			return false
	# Throw this instance away without checkpointing so the main run cannot
	# accidentally use a key to pass a later threshold test.
	if not j.earn("key%d"%(101 if room==9 else 100+room)) or not _locked(room,below):
		return false
	if not t.check(j.earn("key%d"%(99+room)) and j.drive_gate().is_empty() \
			and j.kit.affordable("motor") and j.kit.level("motor")==grade and j.kit.cash==money and j.unseen_drive()==room+2,"matching key unlocks an offer only"):
		return false
	return _open() and _locked(room,below)

func _matrix() -> bool:
	var plain := Journey.Kit.new()
	plain.cash = 108+160+340+620+1750
	if not t.check(plain.buy("vacuum") and plain.buy("motor") and plain.buy("motor") \
			and plain.buy("motor") and plain.buy("motor") and plain.cash==0,
			"unbound kit remains a commerce model"):
		return false
	if not _open() or not j.begin() or not j.drives_paced or not j.drive_gate().is_empty() or not _hotel():
		return false
	if not t.check(FIRST_OFFER==5,"first restriction is Motor V"):
		return false
	print("FIRST_PACED_DRIVE=",FIRST_OFFER)
	for room in range(2,10):
		if not t.check(await _threshold(room),"room %d offer"%room):
			return false
	if not j.drive_gate().is_empty() or j.kit.price("motor")!=-1 or j.unseen_drive()!=0:
		return false
	var before := j.kit.snapshot().duplicate(true)
	if not t.check(not j.buy("motor") and before==j.kit.snapshot(),"XI is max and cannot be double-billed"):
		return false
	return _legacy()

# The voluntary service supplies III. Keep IV available on the first
# 1,800-piece deposit, before a key or quarter clear.
func _early(f: Field) -> bool:
	var before := j.kit.cash
	if not t.check(_paid(f,1800) and j.kit.cash==before+1800 and j.kit.count==0,"first 1,800-piece deposit pays $1,800"):
		return false
	var balance := j.kit.cash
	j.kit.cash = COST[0]-1
	t.check(j.unseen_drive()==0,"cannot afford IV yet")
	j.kit.cash = COST[0]
	t.check(j.unseen_drive()==4,"exact cash opens IV without spending")
	j.kit.serviced = false
	t.check(j.unseen_drive()==0,"free service wins over a paid fitting")
	j.kit.serviced = true
	j.kit.cash = balance
	return t.check(j.drive_gate().is_empty() and j.kit.affordable("motor") and j.buy("motor") \
			and j.kit.cash==before+50 and j.kit.level("motor")==4 and _locked(3,0),
			"first deposit alone covers Motor IV with $50 left over, V awaits Winter")

func _threshold(room: int) -> bool:
	cursor = 0
	var f := Field.new()
	var goal: int = QUARTERS[room-2]
	var price: int = COST[room-2]
	if j.current!=room or not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	if room>=FIRST_ROOM and not _locked(room,0):
		return false
	if room==2 and not _early(f):
		return false
	if room<FIRST_ROOM:
		if not _paid(f,f.total) or not _locked(3,0):
			return false
		if not j.travel(1,f.snapshot()) or not await _shop_event(1,false) or not j.travel(room):
			return false
		return _next(f,room)
	if not _paid(f,goal-1) or not _locked(room,goal-1) or not _deny():
		return false
	if room==FIRST_ROOM:
		var start := j.kit.cash
		if not t.check(j.buy("shock") and j.kit.cash==start-150 and j.kit.level("shock")==1 \
				and _locked(room,goal-1),"independent Shockwave purchase"):
			return false
	if not j.checkpoint(f.snapshot()) or not _alternates(room,goal-1):
		return false
	if room==FIRST_ROOM and not await _shop_event(room,false):
		return false
	if not j.travel(0) or not _locked(room,goal-1) or not _deny():
		return false
	if room==FIRST_ROOM and not await _shop_event(0,false):
		return false
	if not j.travel(room) or not _locked(room,goal-1):
		return false
	var money := j.kit.cash
	if not t.check(_lot(f,1) and j.drive_gate().is_empty() and j.kit.affordable("motor") and j.kit.count==1 and j.kit.cash==money \
			and j.kit.level("motor")==room+1,"exactly 25% unsold, before sync, no free motor"):
		return false
	if not j.travel(0,f.snapshot()) or not _open() or not j.drive_gate().is_empty() \
			or j.kit.count!=1 or j.kit.cash!=money or not j.travel(room):
		return false
	if not t.check(j.removed()==goal and j.drive_gate().is_empty() and j.tour.unload()==1 \
			and _paid(f,goal+1) and j.drive_gate().is_empty() and j.kit.cash==money+2 and j.unseen_drive()==room+2,
			"threshold survives Lobby and cold reload, +1 still open"):
		return false
	if not j.checkpoint(f.snapshot()):
		return false
	if room==FIRST_ROOM:
		if not j.travel(0) or not await _shop_event(0,true) or not j.travel(room):
			return false
	elif not j.buy("motor"):
		return false
	if not t.check(j.kit.level("motor")==room+2 and j.kit.cash==money+2-price \
			and j.checkpoint(f.snapshot()) and _open() and j.kit.level("motor")==room+2 \
			and j.kit.cash==money+2-price,"listed price once, equipment and wallet persisted"):
		return false
	if room<9 and (not _locked(room+1,0) or not _deny()):
		return false
	print("OFFER motor=",room+2," threshold=",goal," price=",price," cash=",j.kit.cash)
	if not _paid(f,f.total):
		return false
	return _next(f,room)

func _next(f: Field, room: int) -> bool:
	var data := f.snapshot()
	if room==2:
		data.gallery_found = 7
		data.gallery_mask = 7
		if not j.tour.claim_ticket.stamp(0,7):
			return false
	return j.travel(room+1,data)

func _legacy() -> bool:
	# Build a pre-policy outer record from this test's own data only.
	if not j.restart(4900) or not _open() or not _hotel():
		return false
	var f := Field.new()
	cursor = 0
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true) or not _early(f):
		return false
	if not t.check(_paid(f,18000) and _locked(FIRST_ROOM,18000 if FIRST_ROOM==2 else 0) \
			and _deny() and j.checkpoint(f.snapshot()),"New Game resets eligibility despite previous visits"):
		return false
	var state := j._snapshot()
	var original := {}
	for key in OLD_FIELDS:
		original[key] = state[key]
	if not t.check(state.get("drives_paced")==true and j.records.save(original) and _open() and not j.drives_paced \
			and j.drive_gate().is_empty() and j.kit.level("motor")==FIRST_OFFER-1,"old unflagged sale policy"):
		return false
	var start := j.kit.cash
	if not t.check(j.checkpoint(f.snapshot()) and _open() and j.drive_gate().is_empty() \
			and not j.drives_paced and j.unseen_drive()==5 and j.buy("motor") and j.kit.cash==start-COST[FIRST_ROOM-2] \
			and j.checkpoint(f.snapshot()) and _open() and not j.drives_paced \
			and j.kit.level("motor")==FIRST_OFFER and j.drive_gate().is_empty(),
			"legacy stays unrestricted across save, upgrade and reload"):
		return false
	var key_id := "key%d"%(99+FIRST_ROOM)
	if not j.earn(key_id) or not j.checkpoint(f.snapshot()) or j.restart(4901).is_empty():
		return false
	if not _open() or not j.kit.items.has(key_id) or not _hotel() or not j.drive_gate().is_empty():
		return false
	cursor = 0
	f = Field.new()
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true) or not _paid(f,18000):
		return false
	if FIRST_OFFER==5 and not j.buy("motor"):
		return false
	return t.check(j.kit.level("motor")==FIRST_OFFER-1 and j.drive_gate().is_empty() and j.buy("motor") \
			and _locked(FIRST_ROOM+1,0) and _deny(),"legacy restart uses fresh policy, inherited key waives one offer")
