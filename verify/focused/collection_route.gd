extends SceneTree
## Simulated deposits to exercise the real linked saves and price book.
## No movement or timing claims. The independent Windows input route supplies those.
const Fixture = preload("res://verify/focused/fixture.gd")
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Identity = preload("res://game/campaign/venue_identity.gd")
const Feats = preload("res://game/scale/feats.gd")
const Campaign = Journey.Campaign
const Hall = Journey.Field
# Exercise a mid-room Luck purchase and an entire untrained route.
# Luck I pays once around the middle of each hundred, after purchase.
var t := Fixture.new("collection-route")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	for service in [true,false]:
		_opening(t.work_dir("service" if service else "paid"),service)
	_recovery(t.work_dir("recovery"))
	_mixed(t.work_dir("mixed"))
	_mixed_versions(t.work_dir("two-formats"))
	await _key_service(t.work_dir("paid-vac"),true)
	await _key_service(t.work_dir("by-hand"),false)
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

# Stage the two hotel clears and the column over the Sunrise key. Let the
# hall roll and equip the prize, then reopen the actual save before service.
func _key_service(path: String, paid_vac: bool) -> void:
	var j := _open(path)
	if not t.check(j!=null and j.begin() and Facts.clean(j,0,1.0) and j.hotel.reward_clear()==150,"earn the Lobby bonus"):
		return
	var paid := 108 if paid_vac else 0
	if paid_vac:
		if not t.check(j.buy("vacuum") and j.kit.cash==42,"pay for the vacuum"):
			return
	elif not t.check(j.buy("bag") and j.kit.cash==120,"Bag I brings the vacuum into the cheapest three"):
		return
	if not t.check(j.travel(1) and Facts.clean(j,1,1.0) and j.travel(2) and j.kit.service_ready(j.hotel_clean())
			and j.kit.service_refund()==paid,"enter Sunrise with unclaimed service"):
		return
	set_meta("journey_session",j)
	var g := preload("res://game/scale/grand_tour.gd").new()
	root.add_child(g)
	current_scene = g
	await process_frame
	g.set_physics_process(false)
	var cell := g.lost_key.cell
	j.kit.unload()
	while g.field.remaining[cell]:
		var count := mini(g.field.remaining[cell],j.kit.capacity())
		if not t.check(j.tour.collect(count) and j.kit.unload()==count,"clear one load from the key column"):
			g.free()
			return
		g.field.remaining[cell] -= count
		g.field.live_count -= count
	var cash := j.kit.cash
	var id := "motor" if paid_vac else "vacuum"
	g.eye.position = Vector3(g.lost_key.site.x,1.64,g.lost_key.site.y)
	var choices := j.kit.eligible_free_upgrades()
	if not t.check(choices==(["motor","bag","luck"] if paid_vac else ["walk","sprint","vacuum"]),
			"only the three cheapest eligible fittings reach the Sunrise key"):
		g.free()
		return
	# Reproduce a particular draw through the real random picker and card.
	for candidate in 64:
		seed(candidate)
		if j.kit.pick_random_free_upgrade().get("id")==id:
			seed(candidate)
			break
	g._check_key(0.0)
	if not t.check(g.finds.current and g._pending_key_upgrade==j.kit.preview_upgrade(id)
			and g._pending_key_upgrade.step==0,"Sunrise key offers "+id):
		g.free()
		return
	g.finds.current.dismiss()
	t.check(g._checkpoint() and j.kit.step_index(id)==1 and j.kit.level("vacuum")==1 and j.kit.level("motor")==0
			and j.kit.cash==cash and j.kit.price("motor")==(25 if paid_vac else 20),
			"fit exactly one "+id+" step and save with the normal next price")
	g.free()
	j = _open(path)
	if not t.check(j!=null and j.kit.step_index(id)==1 and j.kit.items.has("key101") and j.kit.service_refund()==paid,
			"after reload the key leaves the $%d invoice unchanged"%paid):
		return
	t.check(j.kit.claim_service(j.hotel_clean()) and j.kit.cash==cash+paid and j.kit.level("motor")==3
			and j.checkpoint(),"fit Motor III and refund only the $%d paid"%paid)
	j = _open(path)
	t.check(j!=null and not j.kit.claim_service(true) and j.kit.cash==cash+paid
			and j.kit.price("motor")==51750 and j.kit.step_index("motor")==8 and not j.buy("motor")
			and j.kit.grant_free_upgrade("motor",8) and j.kit.half("motor") and j.kit.price("motor")==63250
			and j.kit.cash==cash+paid,"no second refund, insufficient cash, and a prize fits only the first part of Motor IV")

func _open(path: String) -> Journey:
	if path.is_empty():
		return null
	var campaign := Campaign.new()
	campaign.open(path,true)
	var ledger := Journey.Ledger.new()
	if not ledger.setup(4819,campaign.hotel_path):
		return null
	campaign.check_hotel(ledger)
	var j := Journey.new()
	j.collection = true
	if not j.open(campaign,ledger) or not j.kit.collection:
		return null
	return j

func _gather(j: Journey,n: int) -> bool:
	var start := j.removed()
	if j.kit.count + n > j.kit.capacity() or start+n>Journey.TOTALS[j.current]:
		return false
	var left := n
	while left:
		var step := mini(left,j.hotel._pickup_limit())
		if step <= 0:
			return false
		var ids := PackedInt32Array(range(j.removed(),j.removed()+step))
		if j.hotel._commit_pickup(ids).size()!=step:
			return false
		j.kit.record_intake(step,false)
		left -= step
	j.tick(1.0/60)
	return j.removed()==start+n and j.commit_main_pickup()

func _sell(j: Journey) -> bool:
	var price := j.kit.pending()
	var wallet := j.kit.cash
	if price <= 0 or not j.hotel.begin_unload():
		return false
	if j.hotel.step_unload(j.hotel.unload_duration,true)!=price or j.hotel.begin_unload():
		return false
	return j.kit.cash == wallet+price and not j.kit.count and j.pace().record_sale(price)

func _buy(j: Journey,id: String,amount: int,slots: int) -> bool:
	var wallet := j.kit.cash
	return t.check(j.kit.price(id)==amount and j.buy(id) and j.kit.cash==wallet-amount \
		and j.kit.capacity()==slots,"buy %s for $%d with %d slots and $%d remaining"%[id,amount,slots,wallet-amount])

func _take(j: Journey,f: Hall,n: int) -> bool:
	# Test transaction boundaries without making a claim about controller reach.
	if n>f.live_count or n>j.kit.capacity()-j.kit.count:
		return false
	var left := n
	for col in f.remaining.size():
		var delta := mini(f.remaining[col],left)
		f.remaining[col] -= delta
		f.live_count -= delta
		left -= delta
		if left==0:
			break
	if left or not j.tour.collect(n):
		return false
	j.tick(1.0/60)
	return j.commit_main_pickup() and j.tour.removed==f.total-f.live_count

func _opening(path: String, service: bool) -> void:
	var j := _open(path)
	if not t.check(j!=null and j.begin() and j.kit.collection and j.kit.capacity()==18,
			"new Collection campaign starts with 18 slots"):
		return
	t.check(not j.buy("bag") and not j.buy("motor") and j.kit.cash==0,"empty wallet buys nothing")
	t.check(not j.kit.level("find") and j.skill_points()==2 and j.train_skill("find") and j.skill_points()==1,
		"train Find from the starting points before any money")
	for n in [18,18]:
		t.check(_gather(j,n) and j.kit.pending()==18 and _sell(j),"earn and unload a hand bag")
	if not _buy(j,"bag",30,100):
		return
	for n in [100,100]:
		t.check(_gather(j,n) and _sell(j),"hand bag I can actually hold and sell 100")
	_buy(j,"vacuum",108,100)
	if service:
		_buy(j,"luck",35,100)
	var lobby_extra := 3*8-35 if service else 0
	var hotel_extra := lobby_extra+14*12 if service else 0
	var ballroom_extra := 10000*10 if service else 0
	t.check(_gather(j,100) and _sell(j),"earn another 100 by vacuum")
	_buy(j,"bag",120,500)
	t.check(_gather(j,183) and not j.can_travel(1) and _sell(j),"1 left cannot open a door")
	j = _open(path) if j.checkpoint() else null
	if not t.check(j!=null and j.removed()==519 and j.kit.cash==261+lobby_extra and j.kit.level("luck")==int(service),"cold resume preserves the Luck purchase and only the earned foil"):
		return
	t.check(_gather(j,1) and j.hotel.reward_clear()==150 and not j.hotel.reward_clear() and _sell(j),"last ID earns exactly one clear bonus and $1")
	_buy(j,"wide",85,500)
	_buy(j,"sprint",65,500)
	t.check(j.kit.level("find")==1 and not j.buy("find"),"Find is already equipped after a cold resume")
	if not t.check(j.travel(1) and j.kit.cash==262+lobby_extra and j.kit.capacity()==500 and not j.kit.serviced,"travel gives no free storage"):
		return
	t.check(_gather(j,500) and _sell(j),"club earns $500 on first 500")
	if not _buy(j,"bag",650,5000):
		return
	t.check(not j.can_travel(2) and not j.hotel_clean(),"pay for Bag III while After Hours is still unfinished")
	t.check(j.earn("skate") and not j.earn("skate") and j.kit.capacity()==5015,"Skate adds 15 exactly once")
	t.check(_gather(j,500) and _sell(j),"another club load")
	t.check(_gather(j,380) and j.hotel.reward_clear()==350 and _sell(j),"club sale and clear pay once")
	if not t.check(j.travel(2) and j.kit.cash==1342+hotel_extra and j.kit.capacity()==5015 and j.kit.level("motor")==0,
			"enter Ballroom with Bag III before optional service"):
		return
	var f := Hall.new()
	if not t.check(f.setup(1000000,4819,{},true,true,true),"new Sunrise spill"):
		return
	if service:
		t.check(j.kit.claim_service(j.hotel_clean()) and j.kit.cash==1450+hotel_extra and not j.kit.claim_service(true),
			"the sole refund is the $108 actually paid")
	t.check(_take(j,f,1800) and j.kit.capacity()==5015 and j.kit.pending()==1800 and j.tour.pending_cash()==1800,
		"$1,800 for 1,800 through both preview paths, service=%s"%service)
	if not t.check(j.checkpoint(f.snapshot()),"write held 1,800 to slot"):
		return
	j = _open(path)
	if not t.check(j!=null and j.kit.pending()==1800 and j.kit.count==1800 and j.current==2 and j.kit.serviced==service,
			"cold Resume keeps the entire 1,800 purchase case"):
		return
	var before := j.kit.cash
	t.check(j.hotel.begin_unload() and j.hotel.unload_duration==2.8 and not j.hotel.step_unload(1.4,true)
			and j.hotel.unload_progress()==0.5 and j.intake_blocked() and not j.hotel.begin_unload()
			and j.kit.cash==before and j.kit.pending()==1800 and not j.kit.transfer_armed,
			"Ballroom at 50%% keeps the bag and wallet, service=%s"%service)
	if not t.check(j.checkpoint(f.snapshot()),"save in mid-unload"):
		return
	j = _open(path)
	if not t.check(j!=null and not j.unloading() and j.kit.count==1800 and j.kit.pending()==1800
			and j.kit.cash==before and not j.pace().cash_paid,"cold resume keeps the unsold bag, never a ghost payment"):
		return
	t.check(_sell(j) and not j.tour.unload() and j.kit.cash==before+1800 and j.pace().cash_paid==1800,
			"restart the timer for exactly one sale")
	if not service:
		for cost in [20,25,30,35,50,160,340,620]:
			if not _buy(j,"motor",cost,5015):
				return
	var short := j.kit.snapshot()
	t.check(j.kit.price("motor")==51750 and not j.buy("motor") and j.kit.snapshot()==short,
			"the first Ballroom sale cannot yet pay for Motor IV")
	for lot in [[3215,3000,25015],[25015,18000,120015],[120015,33750,235015]]:
		if not t.check(_take(j,f,lot[0]) and j.kit.pending()==lot[0] and _sell(j),"fund the next bag payment") \
				or not _buy(j,"bag",lot[1],lot[2]):
			return
	t.check(j.kit.level("bag")==5 and j.kit.half("bag") and j.kit.price("bag")==41250,
			"Bag VI first half adds 115,000 slots immediately")
	if not _buy(j,"bag",41250,350015) or not _buy(j,"motor",51750,350015):
		return
	t.check(j.kit.half("motor") and j.kit.power()==1115 and j.kit.machine()==1,
			"first fitting adds pull and installs the Twin Turbine head")
	if not t.check(j.checkpoint(f.snapshot()),"write a half-fitted motor"):
		return
	j = _open(path)
	if not t.check(j!=null and j.kit.half("motor") and j.kit.power()==1115 and j.kit.price("motor")==63250,
			"cold resume preserves the fitting and the remaining 55 percent"):
		return
	var money := j.kit.cash
	t.check(not j.buy("shock") and j.train_skill("annihilator") and j.kit.cash==money
		and j.kit.capacity()==350015,"only SP funds skills on a cold resume")
	if not t.check(_take(j,f,100015) and _sell(j) and j.removed()==250060,"sell the next load before half clear") \
			or not _buy(j,"motor",63250,350015):
		return
	t.check(j.kit.level("motor")==4 and j.kit.machine()==1 and j.kit.price("motor")==213750,
			"complete Motor IV in Sunrise, keeping the Twin Turbine head")
	if not t.check(_take(j,f,250015) and _sell(j),"earn Bag VII") or not _buy(j,"bag",63000,575015) \
			or not _buy(j,"bag",77000,800015):
		return
	if not t.check(_take(j,f,400015) and _sell(j),"earn Bag VIII and start IX") or not _buy(j,"bag",117000,900015) \
			or not _buy(j,"bag",143000,1000015) or not _buy(j,"bag",180000,1750015):
		return
	var last := f.live_count
	t.check(last==99910 and _take(j,f,last) and j.kit.pending()==last and _sell(j),"sell only the actual remainder")
	if service:
		if not _buy(j,"bag",220000,2500015):
			return
	else:
		short = j.kit.snapshot()
		t.check(j.kit.price("bag")==220000 and not j.buy("bag") and j.kit.snapshot()==short,
				"the paid route keeps its first half of Bag IX when short of the last payment")
	var end_cash := (-9550 if service else 209062)+hotel_extra+ballroom_extra
	var end_slots := 2500015 if service else 1750015
	var state := f.snapshot()
	state.gallery_found = 7
	state.gallery_mask = 3
	t.check(j.checkpoint(state) and not j.can_leave() and not j.can_travel(3),"100% plus only two hung still blocks the forward door")
	state.gallery_mask = 7
	t.check(not j.can_leave() and j.tour.saved_field.gallery_mask==3,"the caller's next edit cannot change the accepted portrait count")
	var paper_only := f.snapshot()
	t.check(j.checkpoint(paper_only) and not j.can_travel(3) and j.tour.saved_field.gallery_found==7 \
			and j.tour.saved_field.gallery_mask==3 and not paper_only.has("gallery_mask"),
			"a floor-only checkpoint keeps the carried portrait and both placements")
	t.check(j.checkpoint(state) and j.can_leave() and j.can_travel(3) and j.current==2,"three hung enable a deliberate exit")
	t.check(j.kit.cash==end_cash and j.pace().cash_paid==1000000 and j.milestone.lifetime==1001900,
			"100%% reconciles sales, wallet $%d and lifetime 1,001,900"%end_cash)
	if not t.check(j.travel(0,paper_only) and not paper_only.has("gallery_found"),"Lobby return with only the physical floor captured"):
		return
	j = _open(path)
	if not t.check(j!=null and j.current==0 and j.last_away==2 and j.kit.cash==end_cash and j.kit.capacity()==end_slots
			and j.kit.half("bag")==(not service) and j.kit.level("bag")==8+int(service),
			"cold Lobby resume preserves the last venue and every storage payment"):
		return
	t.check(j.travel(2) and j.tour.removed==1000000 and j.can_travel(3) and not j.tour.unload() and j.kit.cash==end_cash,
			"revisit restores portraits and no duplicate income")
	t.check(j.kit.power()==1450 and j.kit.cash<213750 and not j.buy("motor") and j.kit.cash==end_cash,
			"return trip keeps earned power and cannot overspend on Motor V")
	var saved := j._snapshot()
	t.check(Identity.valid_manifest(saved) and saved.venues.route==Identity.ROUTE,"storage remains addressable by venue during the first comparison")
	if not t.check(j.tour.medals==1 and not j.tour.feats and saved.venues.medals==["sunrise"],"opening earned only the Sunrise medal"):
		return
	var new_path := j.restart(6258)
	if not t.check(not new_path.is_empty() and not j.checkpoint(),"restart publishes a sibling and retires stale writer"):
		return
	var restarted := _open(path)
	t.check(restarted!=null and restarted.current==0 and restarted.kit.level("bag")==0 and restarted.kit.capacity()==33 \
		and restarted.kit.cash==0 and not restarted.kit.level("find") and restarted.skill_points()==2 and not restarted.kit.serviced,
		"new game restores starting SP, resets purchases and keeps exactly one Skate")
	if not t.check(restarted!=null and restarted.tour.medals==1 and not restarted.tour.feats \
			and restarted.milestone.lifetime==1001900 \
			and restarted.visited==1 and not restarted.can_travel(2),"New Game keeps Sunrise without reopening its door"):
		return
	if service:
		_new_run_trophies(path,restarted)

func _new_run_trophies(path: String, j: Journey) -> void:
	# Stage an Aurora finish and synthetic feat events in this disposable case.
	# Field progress, one last pickup, awards, restart and both reads use the models.
	var total: int = Journey.TOTALS[7]
	var field := Hall.new()
	if not t.check(field.setup(total,5354,{},true,true),"stage physical Aurora"):
		return
	field.remaining.fill(0)
	field.live_count = 0
	field.lost_key = true
	j.visited |= 1 << 7
	j._select(7)
	j.tour.removed = total-1
	if not t.check(j.tour.collect(1) and j.tour.medals==33,"Aurora adds its medal to Sunrise"):
		return
	var events := Feats.new()
	for i in Feats.VOID_TARGET:
		j.tour.feats |= events.collect(j.tour.feats,true,5,true)
	j.ship_award = true
	if not t.check(j.tour.feats==Feats.ALL and j.checkpoint(field.snapshot()),"save trophies and one unsold piece"):
		return
	var source := _open(path)
	if not t.check(source!=null and source.cleared_aurora_this_run(),"relay starts from this run’s actual clear"):
		return
	if not t.check(source!=null and source.tour.medals==33 and source.tour.feats==7 and source.kit.count==1 \
			and source.milestone.lifetime==101001900,"reopen before the new run"):
		return
	if not t.check(not source.restart(6259).is_empty() and not source.checkpoint(),"publish once and retire the prior writer"):
		return
	var fresh := _open(path)
	if not t.check(fresh!=null and fresh.tour.medals==33 and fresh.tour.feats==Feats.ALL and fresh.ship_award \
			and fresh.kit.items==source.kit.items and fresh.kit.items.has("key106"),"a new run preserves the earned bits and wall"):
		return
	var state := fresh._snapshot()
	t.check(Identity.valid_manifest(state) and state.venues.medals==["sunrise","aurora"] and state.venues.visited==["lobby"] \
		and state.venues.proof.is_empty() and state.venues.route==Identity.ROUTE,"named trophies stay separate from access")
	t.check(fresh.current==0 and fresh.visited==1 and fresh.rooms.is_empty() and not fresh.completed \
		and not fresh.can_travel(1) and not fresh.can_travel(2) and not fresh.can_travel(7) \
		and not fresh.cleared_aurora_this_run() and fresh.clocks[7].removed==0 and state.marks.marks.max()==0,"no doors, recreated clears, service progress or relay")
	t.check(fresh.milestone.run==2 and fresh.milestone.new_games==2 \
		and fresh.milestone.credit(1,7,total)==0 and fresh.milestone.lifetime==101001900 \
		and not fresh.kit.count and not fresh.kit.cash and not fresh.tour.unload(),"no replayed payout")
	events.reset()
	for i in Feats.VOID_TARGET:
		t.check(events.collect(fresh.tour.feats,true,5,true)==0,"no duplicate achievement %d"%i)
	if not t.check(not fresh.restart(6260).is_empty(),"confirm New Game with all three achievements"):
		return
	var again := _open(path)
	t.check(again!=null and again.tour.medals==33 and again.tour.feats==7 \
		and again.milestone.lifetime==101001900 and again.visited==1 and again.rooms.is_empty(),"second restart survives cold read")

func _mixed(path: String) -> void:
	var j := _open(path)
	if not t.check(j!=null and j.begin() and _gather(j,18),"hold full hand bag"):
		return
	# With no room exit yet use the same kit's freight adapter to cover both
	# rate sources; real route carry is measured in the Windows recording.
	t.check(_sell(j) and _gather(j,18) and _sell(j) and j.buy("bag"),"earn and buy bag I before the vacuum")
	t.check(_gather(j,100) and _sell(j) and _gather(j,100) and _sell(j) and j.buy("vacuum"),"vacuum without changing storage")
	t.check(_gather(j,93) and _sell(j) and _gather(j,7) and j.kit.deposit(6) and j.buy("tips"),"buy Tip Jar with 7 hotel and 6 freight held")
	t.check(j.kit.pending()==14 and j.kit.cents_per_piece()==110,"Tip Jar reprices the entire mixed bag together")
	t.check(j.kit.donate(2) and j.kit.pending()==12 and not j.kit.donate(5),"only eligible freight can be donated and no cash enters the wallet")
	var before := j.kit.cash
	t.check(j.kit.unload()==12 and j.kit.carry==100000 and j.kit.cash==before+12 and j.checkpoint(),"11 sold at $1.10 leave ten cents")
	j = _open(path)
	if not t.check(j!=null and j.kit.cash==before+12 and j.kit.carry==100000 and not j.kit.unload(),"ten-cent remainder survives cold resume"):
		return
	t.check(_gather(j,9) and j.kit.unload()==10 and not j.kit.carry,"9 more combine with change into $10")

# A disposable two-slot transfer. A classic launch must never select the
# older fallback and publish over the verified Collection slot.
func _mixed_versions(path: String) -> void:
	if not t.check(not path.is_empty(),"fresh two-version folder"):
		return
	var c := Campaign.new()
	c.open(path,true)
	var l := Journey.Ledger.new()
	if not t.check(l.setup(4819,c.hotel_path),"classic seed"):
		return
	c.check_hotel(l)
	var old := Journey.new()
	if not t.check(old.open(c,l) and old.begin() and _gather(old,11) and old.checkpoint(),"classic held bag"):
		return
	var upgraded := _open(path)
	if not t.check(upgraded!=null and upgraded.kit.count==11 and _sell(upgraded) and upgraded.checkpoint(),"first collection sale replaces just one slot"):
		return
	var older := old.records.path(old.records.generation%2)
	var newer := upgraded.records.path(upgraded.records.generation%2)
	var hashes := [FileAccess.get_sha256(older),FileAccess.get_sha256(newer)]
	if not t.check(older!=newer and not hashes.has("") and not old.checkpoint(),"stale writer leaves both generations alone"):
		return
	var reader := Campaign.new()
	reader.open(path,true)
	var ledger := Journey.Ledger.new()
	if not t.check(ledger.setup(4819,reader.hotel_path),"second classic load"):
		return
	reader.check_hotel(ledger)
	var classic := Journey.new()
	var opened := classic.open(reader,ledger)
	t.check(not opened and classic.blocked and not classic.begin() and not classic.checkpoint(),"classic cannot fall through to the unsold bag")
	t.check([FileAccess.get_sha256(older),FileAccess.get_sha256(newer)]==hashes,"no rewrite on refusal")
	var resumed := _open(path)
	t.check(resumed!=null and resumed.kit.cash==11 and not resumed.kit.pending() and not resumed.hotel.begin_unload() \
		and resumed.records.generation==upgraded.records.generation,"new launch sees exactly one sale")

func _recovery(path: String) -> void:
	var j := _open(path)
	if not t.check(j!=null and j.begin() and _gather(j,10) and j.checkpoint(),"recovery baseline"):
		return
	var clean := j._snapshot().duplicate(true)
	t.check(j._restore(clean,true),"valid held hotel paper passes before testing rate limits")
	var forged := clean.duplicate(true)
	forged.kit.hotel_due = 50
	forged.hotel.pending = 50
	t.check(not j._restore(forged,true),"a fresh $1 bag cannot claim a historical premium even when both quotes match")
	forged = clean.duplicate(true)
	forged.kit.split_tail = 1
	t.check(not j._restore(forged,true),"a fresh profile cannot claim an old split-sale credit")
	forged = clean.duplicate(true)
	forged.kit.retained = {"walk":0,"sprint":0,"cadence":0.19,"unload":2.8,"cents":500}
	t.check(not j._restore(forged,true),"an unpaid premium cannot appear on a fresh profile")
	var peer := _open(path)
	t.check(peer!=null and _sell(j) and j.checkpoint() and not peer.checkpoint() and peer.records.superseded,"a peer cannot replay a paid bag")
	var current := j.records.path(j.records.generation%2)
	var other := j.records.path(1-j.records.generation%2)
	var pinned := FileAccess.get_sha256(other)
	var file := FileAccess.open(current,FileAccess.WRITE)
	file.store_string("interrupted publication")
	file.close()
	var rescue := _open(path)
	t.check(rescue==null and FileAccess.get_sha256(other)==pinned,
		"refuse silent fallback on a torn v3 slot while preserving the prior slot")
	t.check(DirAccess.remove_absolute(current)==OK,"clear torn temporary slot to test valid prior slot")
	var again := _open(path)
	t.check(again!=null and again.kit.pending()==10 and not again.kit.cash and _sell(again) and again.checkpoint(),
		"one payment after recovery")
