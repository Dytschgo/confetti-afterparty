extends SceneTree
## End-to-end model route, not an input, throughput or timing test. Stage
## genuine column decrements in capacity-sized lots. Side jobs and portrait
## placements use the same checkpoint data as the interaction controllers.
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Field = preload("res://game/scale/field.gd")
const Ship = preload("res://game/campaign/mail_ship.gd")
const Old = preload("res://verify/focused/old_perks.gd")
const FULL := 414007660 # 414M + 1900 hotel + 3 jobs of 1920
const BILLION := 1000000000
var t := Fixture.new("journey-cycles")
var path := ""
var j: Journey
var cursor := 0
var lifetime := 0
var seen_billion := false
var ship := Ship.new()
var launches := 0

func _initialize() -> void:
	var root_path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or root_path.is_empty() or DirAccess.dir_exists_absolute(root_path.path_join("cycles")):
		ship.free()
		quit(2)
		return
	_run.call_deferred()

func _open() -> bool:
	var campaign := Campaign.new()
	campaign.open(path,true)
	var h := Ledger.new()
	if not h.setup(4819,campaign.hotel_path):
		return false
	campaign.check_hotel(h)
	j = Journey.new()
	return j.open(campaign,h) and not j.records.damaged and not j.imported and j.milestone.lifetime == lifetime

func _run() -> void:
	path = t.work_dir("cycles")
	ship.launched.connect(func(): launches+=1)
	var ok := _route()
	ship.free()
	t.check(ok and seen_billion and lifetime==5000000+3*FULL and j.milestone.run==4,"all cycles and final permanent choice")
	t.finish(self)

func _route() -> bool:
	if not t.check(_open() and j.begin(),"new profile"):
		return false
	for cycle in 4:
		var start := lifetime
		if not t.check(j.current==0 and j.started and j.kit.cash==0 and not j.kit.count and not j.completed and not j.kit.serviced and j.rooms.is_empty() and j.donated==0,"fresh temporary state run %d"%cycle):
			return false
		if not _hotel():
			return false
		for room in range(2,11):
			if not t.check(j.current==room and _floor(room,cycle==0 and room==4),"run %d floor %d"%[cycle,room]):
				return false
			if cycle==0 and room==4:
				break
		if cycle==0:
			if not t.check(lifetime==5000000 and not j.completed and not j.can_leave(),"five million on partial Ocean"):
				return false
		else:
			if not t.check(lifetime-start==FULL and j.completed and j.current==10 and j.tour.medals==511 and j.visited==2047 and j.kit.items.size()==14,"entire hotel, all nine contracts and annexes"):
				return false
			if not t.check(_open() and j.completed and j.tour.claim_ticket.state==2 and j.kit.items.size()==14 and not j.kit.count and j.tour.unload()==0,"reload completed Last Stop"):
				return false
		print("CYCLE ",cycle," lifetime=",lifetime," sold cash balance=",j.kit.cash," archived=",j.kit.items.size())
		# Restarts as older versions wrote them, bonuses included.
		var picks: Array = [["money","bag","power"],["power","money","bag","speed"],[],["speed"]][cycle]
		if not _restart(cycle,picks):
			return false
	return j.kit.items.size()==14 and j.milestone.speed_percent()==130 and j.ship_award

func _restart(cycle: int, picks: Array) -> bool:
	var old := j
	var wall := j.kit.items.duplicate()
	var perks := j.milestone.perks.duplicate()
	for pick: String in picks:
		perks[pick] += 1
	if not t.check(not Old.restart(j,4900+cycle,picks).is_empty() and Old.restart(old,5100,picks).is_empty() and old.restart(5100).is_empty(),"one confirmed restart per source"):
		return false
	if not t.check(_open() and j.milestone.run==cycle+1 and j.kit.items==wall and j.ship_award,"reopen after reset: wall and award"):
		return false
	return t.check(j.milestone.credit(cycle,4,10000000)==0 and j.milestone.lifetime==lifetime and j.milestone.perks==perks and j.kit._money==100+50*perks.money,"bonuses from the old version keep working and a previous pickup token cannot pay again")

func _hotel() -> bool:
	for room in 2:
		if room==1:
			j.earn("remote")
			j.earn("skate")
			if not j.hotel.fan_on():
				return false
		var ids := PackedInt32Array()
		for id in j.hotel.fields[room].alive.size():
			ids.append(id)
		while not ids.is_empty():
			var n := mini(j.kit.capacity(),ids.size())
			if n<=0 or j.hotel._commit_pickup(ids.slice(0,n)).size()!=n:
				return false
			lifetime += n
			j.tick(0.1)
			ids = ids.slice(n)
			if not j.hotel.begin_unload() or j.hotel.step_unload(3.0,true)<=0:
				return false
			if j.kit.affordable("vacuum"):
				j.hotel.buy("vacuum")
		if not t.check(j.hotel.reward_clear()>0 and j.hotel.reward_clear()==0 and j.milestone.lifetime==lifetime,"first clear reward once"):
			return false
		if room==1:
			if not j.kit.claim_service(j.hotel_clean()) or j.kit.claim_service(true):
				return false
		if not j.travel(room+1):
			return false
	return j.current==2 and j.kit.serviced

func _lot(f: Field, n: int) -> bool:
	if n<=0 or n>f.live_count or not j.tour.collect(n):
		return false
	var left := n
	while left and cursor<f.CELLS:
		var cut := mini(left,f.remaining[cursor])
		f.remaining[cursor] -= cut
		f.live_count -= cut
		left -= cut
		if not f.remaining[cursor]:
			cursor += 1
	lifetime += n
	j.tick(0.1)
	j.tick(0.1)
	return left==0 and j.milestone.lifetime==lifetime and f.live_count+j.removed()==f.total

func _floor(room: int, partial: bool, motor_cap := 11) -> bool:
	var f := Field.new()
	cursor = 0
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	if room==4:
		ship.restore(0)
		if not j.tour.claim_ticket.send(j.tour.stage) or j.tour.claim_ticket.send(j.tour.stage):
			return false
	var goal := 5000000-lifetime if partial else f.total
	var threshold := 5000000 if partial else BILLION
	while j.removed()<goal:
		var n := mini(j.kit.capacity(),goal-j.removed())
		if lifetime < threshold and lifetime+n >= threshold:
			n = maxi(1,threshold-1-lifetime)
		if not _lot(f,n):
			return false
		if lifetime==threshold-1 or lifetime==threshold:
			if not t.check(room==(4 if partial else 7),"milestone threshold %d"%lifetime):
				return false
			var cash := j.kit.cash
			if not t.check(j.checkpoint(f.snapshot()) and _open() and j.kit.count==n and j.kit.cash==cash,"resume holding threshold lot"):
				return false
			if lifetime==BILLION:
				seen_billion = true
		if room==4:
			var before := j.kit.cash
			var gift := mini(n,500000-j.donated)
			if j.contribute(ship,n)!=gift or j.kit.cash!=before or j.kit.count!=n-gift:
				return false
		var expected := j.kit.pending()
		var balance := j.kit.cash
		if j.tour.unload()!=expected or j.tour.unload()!=0 or j.kit.cash!=balance+expected:
			return false
		while j.kit.level("motor") < motor_cap and j.kit.affordable("motor"):
			if not j.kit.buy("motor"):
				return false
	f.lost_key = not partial
	var data := f.snapshot()
	if room==2:
		data.gallery_found = 7
		data.gallery_mask = 3
		if not t.check(not j.travel(3,data) and j.current==2 and not j.can_leave(),"no bypass at 2 of 3"):
			return false
		data.gallery_mask = 7
		if not j.tour.claim_ticket.stamp(0,7):
			return false
	if room==4 and not t.check(j.donated==500000 and j.ship_award and launches==j.milestone.run+1 and not j.contribute(ship,1),"one launch per actual paid-in batch"):
		return false
	if room in [6,9,10] and not _service(data):
		return false
	if not j.sync(data) or j.kit.items.has("key%d"%(99+room))==partial or j.milestone.lifetime!=lifetime:
		return false
	if partial:
		return j.checkpoint(data) and _open() and j.donated==500000 and j.ship_award and not j.kit.items.has("key103")
	if room==10 and not t.check(not j.completed and j.can_travel(11),"Express clears without auto-completing"):
		return false
	return j.travel(room+1,data)

func _service(data: Dictionary) -> bool:
	var cash := j.kit.cash
	var room := j.current
	data.service = [0,640,640,false]
	lifetime += 640
	if not j.sync(data) or not j.sync(data) or j.milestone.lifetime!=lifetime:
		return false
	if room==6:
		if not t.check(j.travel(0,data) and j.travel(room) and j.tour.saved_field.service==data.service,"return to unfinished annex"):
			return false
	data.service = [0,0,0,true]
	lifetime += 1280
	return j.sync(data) and j.sync(data) and j.kit.items.has(Journey.PARTS[room-2]) and j.kit.cash==cash and not j.kit.count and j.milestone.lifetime==lifetime
