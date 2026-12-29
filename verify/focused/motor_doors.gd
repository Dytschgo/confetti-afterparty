extends "res://verify/focused/connected_restart.gd"
## Candidate-only integration. The inherited model route commits real hotel IDs,
## column decrements, sales, travel and snapshots. It stages the fan prerequisite,
## voluntary service and portrait mask. No aim, physics or pacing claims.
const Paint = preload("res://ui/ui_theme.gd")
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

func _deny() -> bool:
	var before := j.kit.snapshot().duplicate(true)
	return t.check(j.kit.cash<j.kit.price("motor") and not j.kit.affordable("motor") and j.unseen_drive()==0 \
		and not j.buy("motor") and not j.buy("motor") and not j.kit.buy("motor") \
		and not j.tour.upgrade() and not j.hotel.buy("motor") and j.kit.snapshot()==before,
		"short wallet through Journey, bound kit, Tour and Ledger preserves every fitting")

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
	# Exercise the same Motor V offer at both hotels and the Ballroom.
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
		t.check(g.ui.hud.prompt_panel.word=="Unload" and g.context_text()=="E  Unload $1,208    B  Supplies",
				"the counter offers the sale, without a motor offer")
		if not t.check(live.kit.donate(1208) and live.kit.snapshot()==untouched and g.context_text()==offer,
				"clear only the staged quote before continuing"):
			return false
		g.draw_ui()
	await _tap(KEY_B)
	if not t.check(g.pages.supplies_prompt(live)=="B  Supplies" and live.seen_drive==(5 if allow else 0)
			and live.kit.snapshot()==untouched and not live._snapshot().has("seen_drive"),
			"viewing a ready tier quiets only this session, no spending or stored choice"):
		return false
	if not t.check(live.current==room and g.pages.mode=="shop" and live.kit.price("motor")==COST[1]
			and (live.kit.cash>=COST[1])==allow and live.kit.affordable("motor")==allow
			and live.kit.level("motor")==4 and not live.kit.items.has("key102"),
			"cold Resume shows the same Motor V price in room %d"%room):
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
	if not await _choose(g.pages.shop,"Buy_motor"):
		return false
	if allow:
		if not t.check(live.kit.level("motor")==5 and live.kit.cash==before.cash-COST[1]
				and receipt.visible and receipt.text=="Motor V  −$3,900",
				"the Lobby controller charges exactly once for Motor V before Winter"):
			return false
	elif not t.check(live.kit.snapshot()==before and receipt.visible
			and receipt.text=="Need "+Paint.money(COST[1]-before.cash),
			"the shortfall replaces the earlier receipt in room %d: %s"%[room,receipt.text]):
		return false
	# The live signal must recheck funds, even after a successful exact-price buy.
	var after := live.kit.snapshot().duplicate(true)
	g.pages.shop.purchase.emit("motor")
	if not t.check(live.kit.snapshot()==after,"a stale request cannot overdraw the wallet in room %d"%room):
		return false
	await _tap(KEY_B)
	if not t.check(g.pages.mode!="shop","shop closes"):
		return false
	g.queue_free()
	await process_frame
	await process_frame
	return _open() and j.current==room and j.kit.level("motor")==4+int(allow) and j.kit.cash==after.cash

func _matrix() -> bool:
	var plain := Journey.Kit.new()
	plain.cash = 108+160+340+620+1750
	if not t.check(not plain.buy("motor") and plain.buy("vacuum") and plain.buy("motor") and plain.buy("motor") \
			and plain.buy("motor") and plain.buy("motor") and plain.cash==0,
			"the classic vacuum is required and every prior motor is paid"):
		return false
	if not _open() or not j.begin() or not _hotel():
		return false
	for room in range(2,10):
		if not t.check(await _floor_offers(room),"room %d purchases and travel"%room):
			return false
	if not t.check(j.kit.level("motor")==11 and j.kit.price("motor")==-1 and j.unseen_drive()==0,
			"XI is the final fitting"):
		return false
	var before := j.kit.snapshot().duplicate(true)
	if not t.check(not j.buy("motor") and not j.kit.grant_free_upgrade("motor") and before==j.kit.snapshot(),
			"XI cannot be replaced or double-billed"):
		return false
	return _legacy()

# The voluntary service supplies III. Keep IV available on the first sale.
func _early(f: Field) -> bool:
	var before := j.kit.cash
	if not t.check(_paid(f,1800) and j.kit.cash==before+1800 and j.kit.count==0,"first 1,800-piece deposit pays $1,800"):
		return false
	var balance := j.kit.cash
	j.kit.cash = COST[0]-1
	if not _deny():
		return false
	j.kit.cash = COST[0]
	t.check(j.unseen_drive()==4,"exact cash opens IV without spending")
	j.kit.serviced = false
	t.check(j.unseen_drive()==0,"free service wins over a paid fitting")
	j.kit.serviced = true
	j.kit.cash = balance
	return t.check(j.kit.price("motor")==COST[0] and j.kit.affordable("motor") and j.buy("motor")
			and j.kit.cash==before+50 and j.kit.level("motor")==4 and j.kit.price("motor")==COST[1],
			"first deposit alone covers Motor IV with $50 left over")

func _before_winter(f: Field) -> bool:
	if not _early(f) or not _deny() or not j.checkpoint(f.snapshot()) or not await _shop_event(2,false):
		return false
	if not j.travel(1,f.snapshot()) or not await _shop_event(1,false) or not j.travel(0) \
			or not await _shop_event(0,false) or not j.travel(2):
		return false
	var need: int = COST[1]-j.kit.cash
	if not t.check(need>1 and _paid(f,j.removed()+need-1) and j.kit.cash==COST[1]-1 and _deny(),
			"earn all but the last dollar of Motor V"):
		return false
	if not t.check(_lot(f,1) and j.kit.pending()==1 and _deny() and j.travel(0,f.snapshot()) and _open()
			and j.kit.count==1 and _deny() and j.travel(2),"one unsold dollar stays unavailable across a cold Lobby visit"):
		return false
	if not t.check(j.tour.unload()==1 and j.kit.cash==COST[1] and j.unseen_drive()==5
			and not j.can_travel(3) and not j.kit.items.has("key102"),"the sale alone makes V ready"):
		return false
	return j.travel(0,f.snapshot()) and await _shop_event(0,true) and j.travel(2) and j.kit.cash==0

# Each remaining machine is affordable a full room before its former venue.
# Try different and matching keys on an unsaved copy of the same checkpoint.
func _next_machine(f: Field, tier: int) -> bool:
	var price: int = COST[tier-4]
	var start := j.kit.cash
	var key := "key%d"%(tier+97)
	if not t.check(j.kit.level("motor")==tier-1 and j.kit.price("motor")==price and j.kit.affordable("motor")
			and not j.kit.items.has(key) and j.unseen_drive()==tier and j.checkpoint(f.snapshot()),
			"Motor %d is ready before its former venue or key"%tier):
		return false
	var card := j.kit.preview_upgrade("motor")
	var slots := j.kit.capacity()
	if not t.check(j.earn("key101") and j.earn(key) and j.kit.capacity()==slots+2 and j.kit.cash==start
			and j.kit.level("motor")==tier-1 and j.kit.preview_upgrade("motor")==card,
			"neither key changes the fitting, price or wallet"):
		return false
	if not t.check(_open() and not j.kit.items.has(key) and not j.kit.items.has("key101")
			and j.kit.preview_upgrade("motor")==card and j.kit.grant_free_upgrade("motor",card.step)
			and j.kit.level("motor")==tier and j.kit.cash==start,
			"a prize fits the same next machine for free without either key"):
		return false
	if not _open():
		return false
	j.kit.cash = price-1
	if not _deny():
		return false
	j.kit.cash = start
	var bought := false
	match tier:
		6: bought = j.tour.upgrade()
		7: bought = j.hotel.buy("motor")
		8: bought = j.kit.buy("motor")
		_: bought = j.buy("motor")
	return t.check(bought and j.kit.level("motor")==tier and j.kit.cash==start-price
			and j.checkpoint(f.snapshot()) and _open() and j.kit.level("motor")==tier and j.kit.cash==start-price,
			"the listed price is debited once and Motor %d survives reload"%tier)

func _floor_offers(room: int) -> bool:
	cursor = 0
	var f := Field.new()
	var goal: int = QUARTERS[room-2]
	if j.current!=room or not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	if room==2:
		if not await _before_winter(f):
			return false
	elif room<=8:
		if room==3:
			var start := j.kit.cash
			if not t.check(j.buy("shock") and j.kit.cash==start-150 and j.kit.level("shock")==1,
					"independent Shockwave purchase"):
				return false
		if not _next_machine(f,room+3):
			return false
	# The old quarter marks are still useful travel and save boundaries.
	if not _paid(f,goal-1):
		return false
	var money := j.kit.cash
	var level := j.kit.level("motor")
	var quote := j.kit.price("motor")
	if not t.check(_lot(f,1) and j.removed()==goal and j.kit.count==1 and j.kit.cash==money
			and j.kit.level("motor")==level and j.kit.price("motor")==quote and not j.can_leave(),
			"quarter clear changes neither equipment nor price and leaves the exit closed"):
		return false
	if not j.travel(0,f.snapshot()) or not _open() or j.kit.count!=1 or j.kit.cash!=money or not j.travel(room):
		return false
	if not t.check(j.removed()==goal and j.tour.unload()==1 and _paid(f,goal+1)
			and j.kit.cash==money+2 and j.kit.level("motor")==level and j.kit.price("motor")==quote,
			"exact quarter, one past and cold travel keep the same quote and pay each piece once"):
		return false
	return _paid(f,f.total) and _next(f,room)

func _next(f: Field, room: int) -> bool:
	var data := f.snapshot()
	if room==2:
		data.gallery_found = 7
		data.gallery_mask = 7
		if not j.tour.claim_ticket.stamp(0,7):
			return false
	return j.travel(room+1,data)

func _legacy() -> bool:
	# Build both prior outer records from this test's own data only.
	if j.restart(4900).is_empty() or not _open() or not _hotel():
		return false
	var f := Field.new()
	cursor = 0
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true) or not _early(f):
		return false
	if not t.check(_paid(f,18000) and j.kit.affordable("motor") and j.checkpoint(f.snapshot()),
			"New Game earns Motor V again without visiting Winter"):
		return false
	var state := j._snapshot()
	var original := {}
	for key in OLD_FIELDS:
		original[key] = state[key]
	var start := j.kit.cash
	for flagged in [false,true]:
		var prior := original.duplicate(true)
		if flagged:
			prior.drives_paced = true
		if not t.check(j.records.save(prior) and _open() and j.kit.level("motor")==4 and j.kit.cash==start
				and j.unseen_drive()==5 and j.kit.affordable("motor") and j.kit.price("motor")==3900,
				"legacy record, old pacing flag present=%s, retains wallet and Motor IV"%flagged):
			return false
	if not t.check(j.checkpoint(f.snapshot()) and _open() and j.buy("motor") and j.kit.cash==start-3900
			and j.checkpoint(f.snapshot()) and _open() and j.kit.level("motor")==5 and j.kit.cash==start-3900
			and j.kit.affordable("motor"),"legacy purchase and next affordable offer survive cold reload"):
		return false
	if not j.earn("key102") or not j.checkpoint(f.snapshot()) or j.restart(4901).is_empty():
		return false
	if not _open() or not j.kit.items.has("key102") or not _hotel():
		return false
	cursor = 0
	f = Field.new()
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true) or not _paid(f,18000):
		return false
	start = j.kit.cash
	return t.check(j.kit.level("motor")==3 and j.buy("motor") and j.buy("motor") and j.buy("motor")
			and j.kit.level("motor")==6 and j.kit.cash==start-1750-3900-8000 and not j.kit.items.has("key103")
			and not j.can_leave(),"the inherited key skips no purchase and the next missing key blocks no sale")
