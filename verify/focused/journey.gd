extends SceneTree
## State-level conservation. Interactions and steering have separate play routes.
const Old = preload("res://verify/focused/old_perks.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
const Ship = preload("res://game/campaign/mail_ship.gd")
var t := Fixture.new("journey")

func _initialize() -> void:
	call_deferred("run")

func load_game(path: String, accepted := true) -> Journey:
	var c := Campaign.new()
	c.open(path,true)
	var h := Ledger.new()
	t.check(h.setup(4819,c.hotel_path),"open hotel")
	c.check_hotel(h)
	var j := Journey.new()
	t.check(j.open(c,h)==accepted,"open connected state")
	return j

func fill_room(j: Journey, amount: int) -> void:
	var h := j.hotel
	var ids := PackedInt32Array()
	for id in h.fields[h.room].alive.size():
		if h.fields[h.room].alive[id] and ids.size()<amount:
			ids.append(id)
	var ok := true
	while not ids.is_empty():
		var size := mini(j.kit.capacity()-j.kit.count,ids.size())
		ok = ok and h._commit_pickup(ids.slice(0,size)).size()==size
		ids = ids.slice(size)
		j.tick(0.16)
		if h.bag_full():
			ok = ok and h.begin_unload() and h.step_unload(5.0,true)>0
		if not ok or not size:
			break
	h.reward_clear()
	t.check(ok and ids.is_empty(),"honor bag capacity for %d hotel pieces"%amount)

func field_at(j: Journey) -> Field:
	var f := Field.new()
	t.check(f.setup(j.tour.total(),j.tour.seed_value(),j.tour.saved_field,true,true),"recreate same room")
	return f

func stage(j: Journey, f: Field, pieces: int) -> void:
	var left := pieces
	for c in f.CELLS:
		var delta := mini(left,f.remaining[c])
		f.remaining[c] -= delta
		f.live_count -= delta
		left -= delta
		if not left:
			break
	var ok := left==0
	while pieces:
		if j.kit.capacity() == j.kit.count:
			j.tour.unload()
		var n := mini(j.kit.capacity()-j.kit.count,pieces)
		if n==0 or not j.tour.collect(n):
			ok = false
			break
		pieces -= n
		j.tick(0.1)
	t.check(ok,"staged paper debit matches aggregate")

func run() -> void:
	var path := t.work_dir("one")
	if path.is_empty():
		quit(2)
		return
	var j := load_game(path)
	t.check(not j.started and j.current==0 and j.begin(),"new game always starts in Lobby")
	fill_room(j,519)
	t.check(not j.can_travel(1) and not j.travel(1),"519 never opens the Lobby")
	t.check(j.hotel.buy("vacuum") and j.hotel.buy("width") and j.hotel.buy("motor"),"buy once from cash earned by hand")
	fill_room(j,1)
	t.check(j.travel(1) and j.hotel.room==1,"lobby 520 opens forward")
	fill_room(j,1379)
	t.check(not j.travel(2) and j.travel(0) and j.travel(1),"return and revisit with one club scrap")
	j = load_game(path)
	t.check(j.current==1 and j.hotel.fields[1].left==1 and j.milestone.lifetime==1899,"room and one live ID survive")
	j.hotel.remote = true
	j.hotel.relic = true
	j.hotel.fan_on()
	fill_room(j,1)
	var money := j.kit.cash
	var held := j.kit.count
	var claim := j.kit.pending()
	t.check(j.travel(2) and j.kit.cash==money and j.tour.bin==held and j.tour.pending_cash()==claim,"no money, bag or equipment swap at Ballroom")
	t.check(j.tour.upgrade_level("wide")==1 and j.kit.level("motor")==1,"same drive and width")
	var f := field_at(j)
	stage(j,f,17)
	var snap := f.snapshot()
	snap.gallery_found = 5
	snap.gallery_mask = 1
	t.check(j.travel(0,snap) and j.hotel.bag==held+17 and j.hotel.pending==claim+17,"same mixed bag follows the player")
	t.check(j.hotel.begin_unload() and j.hotel.step_unload(5.0,true)==claim+17,"one sale across rooms")
	t.check(j.checkpoint(),"save after payment")
	j = load_game(path)
	t.check(j.current==0 and j.last_away==2 and j.milestone.lifetime==1917,"resume at lobby with return destination")
	t.check(j.tour.unload()==0 and j.kit.cash==money+claim+17 and j.kit.carry==0,"mixed-bag sale stays paid once")
	t.check(j.travel(2) and j.tour.saved_field.gallery_found==5 and j.tour.saved_field.gallery_mask==1,"return to exact display progress")
	t.check(j.kit.claim_service(j.hotel_clean()) and not j.kit.claim_service(true) and j.kit.levels.motor==3,"voluntary shop fit, never duplicated")
	f = field_at(j)
	stage(j,f,999983)
	snap = f.snapshot()
	snap.gallery_found = 7
	snap.gallery_mask = 3
	t.check(not j.travel(3,snap),"a clean ballroom still needs all three exhibits")
	snap.gallery_mask = 7
	t.check(j.travel(3,snap),"gallery complete")
	j = load_game(path)
	t.check(j.current==3 and j.kit.serviced and j.kit.levels.motor==3 and j.milestone.lifetime==1001900,"hotel credit and lifetime persist")
	f = field_at(j)
	stage(j,f,3000000)
	t.check(j.travel(4,f.snapshot()),"enter port")
	f = field_at(j)
	stage(j,f,998100)
	t.check(j.checkpoint(f.snapshot()) and j.milestone.lifetime==5000000,"five million lifetime pickups")
	var old_path := j.records.folder
	var prior_checkout := load_game(path)
	var prior_generation := prior_checkout.records.generation
	t.check(not Old.restart(j,8309,["money","bag","power"]).is_empty(),"a restart as older versions wrote it, bonuses included")
	# Another session can continue collecting after checkout. Its save must fail,
	# even if the two old slot hashes have not changed since the handoff.
	var retired_field := field_at(prior_checkout)
	stage(prior_checkout,retired_field,1)
	t.check(prior_checkout.records.retired() and not prior_checkout.checkpoint(retired_field.snapshot()) and prior_checkout.records.generation==prior_generation,
			"a restart retires the old writer even before the first new pickup")
	j = load_game(path)
	t.check(j.records.folder!=old_path and j.current==0 and j.started and j.milestone.run==1,"resume on new run")
	t.check(j.kit.cash==0 and j.kit.count==0 and not j.kit.serviced and j.kit.levels.values().count(0)==j.kit.levels.size(),"cash, bag, service and temporary parts reset")
	t.check(j.kit.items.has("skate") and j.kit.items.has("remote") and j.milestone.money_percent()==150 and j.milestone.lifetime==5000000,"perks, credit and archive survive")
	t.check(j.hotel.fields[0].left==520 and j.hotel.fields[1].left==1380 and j.rooms.is_empty(),"cleaning resets")
	fill_room(j,5)
	t.check(j.checkpoint() and j.milestone.lifetime==5000005,"new picks add exactly once")
	j = load_game(path)
	t.check(j.milestone.lifetime==5000005 and j.kit.pending()==7,"new pay and lifetime survive")
	var stale := load_game(path)
	fill_room(j,1)
	t.check(j.checkpoint() and not stale.checkpoint(),"stale second player cannot overwrite")
	var newest := j.records.path(j.records.generation%2)
	var file := FileAccess.open(newest,FileAccess.WRITE)
	file.store_string("torn")
	file.close()
	j = load_game(path)
	t.check(j.milestone.lifetime==5000005 and j.records.damaged and j.checkpoint(),"recover and heal the older slot")
	var prior_new_game := load_game(path)
	var old_slot := prior_new_game.records.generation
	t.check(not j.restart(801).is_empty(),"explicit New Game retains permanent records")
	fill_room(prior_new_game,1)
	t.check(prior_new_game.records.retired() and not prior_new_game.checkpoint() and prior_new_game.records.generation==old_slot,
			"New Game retires the old writer even before the first new pickup")
	j = load_game(path)
	t.check(j.current==0 and j.milestone.lifetime==5000005 and j.milestone.run==2 and j.milestone.money_percent()==150,"a new run never erases bonuses from an older version")
	test_legacy(t.work_dir("old"))
	t.finish(self)

func test_legacy(path: String) -> void:
	var h := Ledger.new()
	t.check(h.setup(4819,path),"stage split profile")
	h.cash = 332
	h.levels = {"vacuum":1,"width":2}
	h.room = 1
	h.route_known = true
	h.prefer_tour = true
	h.campaign_started = true
	h.fields[1].remove(PackedInt32Array([2,4,6]),3)
	t.check(h.save_game(),"legacy hotel saved")
	var r := Tour.new()
	r.root = path.path_join("grand-tour-v1")
	r.cash = 155
	r.motor = 2
	var f := Field.new()
	f.setup(r.total(),r.seed_value(),{},true,true)
	for c in f.CELLS:
		if f.remaining[c]:
			f.remaining[c] -= 1
			break
	f.live_count -= 1
	r.removed = 1
	r.bin = 1
	t.check(r.save(f.snapshot()),"legacy Tour saved")
	var hashes := [FileAccess.get_sha256(path.path_join("shift-1.save")),FileAccess.get_sha256(r.root.path_join("tour-1.save"))]
	var j := load_game(path)
	t.check(j.current==2 and j.kit.cash==487 and j.milestone.lifetime==4 and j.kit.count==1,"legacy room, two wallets and proven lifetime")
	t.check(j.kit.levels.wide==2 and j.kit.power()>=r.power() and j.kit.capacity()>=r.capacity(),"no downgrade")
	t.check(j.checkpoint(),"migrate to separate slots")
	j = load_game(path)
	t.check(j.current==2 and j.milestone.lifetime==4 and j.kit.cash==487,"reopening does not import twice")
	t.check(hashes==[FileAccess.get_sha256(path.path_join("shift-1.save")),FileAccess.get_sha256(r.root.path_join("tour-1.save"))],"preserve both legacy records")
