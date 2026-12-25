extends "res://verify/focused/uniform_sales.gd"
## A real split Tour handoff. Normal found Room 102, Low walked past it.
## Both should have exactly one tip after a connected visit and a cold Resume.
const LegacyTour = preload("res://game/scale/tour.gd")
const GuestKey = preload("res://game/scale/lost_key.gd")

func _fixture_name() -> String:
	return "legacy-departure"

# Stage column depletion only. Run all credits and sales through the old model.
func _clean(prior: LegacyTour, bank: Field, target: int) -> bool:
	var cell := 0
	while prior.removed < target:
		var lot := mini(prior.capacity(),target-prior.removed)
		var due := lot
		while due:
			if cell >= bank.remaining.size():
				return false
			var n := mini(due,bank.remaining[cell])
			due -= n
			bank.remaining[cell] -= n
			bank.live_count -= n
			if not bank.remaining[cell]:
				cell += 1
		if not prior.collect(lot) or prior.unload()!=lot/1000:
			return false
	return bank.live_count==prior.total()-target

func _route_sales() -> bool:
	var prior := LegacyTour.new()
	prior.root = path.path_join("grand-tour-v1")
	var lobby := Field.new()
	if not lobby.setup(prior.total(),prior.seed_value(),{},true,true) or not _clean(prior,lobby,prior.quota()):
		return false
	prior.introduction_started = true
	if not prior.save(lobby.snapshot()) or not prior.advance(-1) or not prior.save({}) or prior.cash!=700:
		return false
	var bank := Field.new()
	if not bank.setup(prior.total(),prior.seed_value(),{},true,true) or not _clean(prior,bank,prior.total()):
		return false
	prior.introduction_started = true
	if not t.check(prior.cash == 3700 and prior.medals == 2,"3M legacy scraps sold in capacity-sized lots"):
		return false
	var key := GuestKey.new()
	key.setup(1,bank,{"slot":Vector3.ZERO},25)
	var spot := Vector3(key.site.x,1.64,key.site.y)
	if key.advance(1.0/60.0,bank,Vector3(0,1.64,8) if low else spot):
		prior.cash += key.value
	key.free()
	if not t.check(bank.lost_key == (not low) and prior.cash == (3700 if low else 3725),"Winter proof prior to travel"):
		return false
	if not prior.save(bank.snapshot()):
		return false
	# Ordinary gate restores the just-committed split slot before advancing.
	var ocean := LegacyTour.new()
	if not ocean.restore(prior.root) or not ocean.advance(-1) or not ocean.save({}):
		return false
	var pins := _digests(prior.root)
	var c := Campaign.new()
	c.open(path,true)
	var h := Ledger.new()
	if not h.setup(4819,c.hotel_path):
		return false
	c.check_hotel(h)
	j = Journey.new()
	if not t.check(j.open(c,h) and j.current==4 and j.imported and j.kit.cash==prior.cash and j.kit.serviced and j.kit.belt.garden_claimed,"carry prior pay and protect service and ride"):
		return false
	j.hotel.settings.low_graphics = low
	lifetime = 3000000
	var had_key := j.kit.items.has("key102")
	if not t.check(not j.kit.items.has("key101") and j.kit.count==0 and j.kit.pending()==0,
			"no unrelated key or payment at import"):
		return false
	if not j.travel(3) or not await _resume(VENUE_SCENE):
		return false
	if not t.check(j.current==3 and g.field.live_count==0 and g.field.furnished and j.kit.cash==prior.cash,"cleared Winter after ordinary transfer"):
		return false
	print("WINTER BEFORE claimed=",g.field.lost_key," historical=",not low," cash=",j.kit.cash)
	g.eye.position = spot
	g._check_key(1.0/60.0)
	print("WINTER AFTER cash=",j.kit.cash," lifetime=",j.milestone.lifetime)
	if not t.check(had_key==(not low) and g.field.lost_key and j.kit.items.has("key102") and j.kit.cash==3725,
			"one tip across paired split slots and connected replay"):
		return false
	if not await _resume(VENUE_SCENE):
		return false
	g.eye.position = spot
	g._check_key(1.0/60.0)
	if not t.check(j.kit.cash==3725 and j.kit.items.has("key102") and j.kit.belt.garden_claimed and not j.kit.claim_service(true),
			"no replay after connected Resume"):
		return false
	if not t.check(_digests(prior.root)==pins,"source slots unchanged after travel and two Resumes"):
		return false
	return _checks(path.path_join("more"))

func _digests(folder: String) -> Array:
	return [FileAccess.get_sha256(folder.path_join("tour-0.save")),FileAccess.get_sha256(folder.path_join("tour-1.save"))]

func _recover(base: String) -> Journey:
	var campaign := Campaign.new()
	campaign.open(base,true)
	var hotel := Ledger.new()
	if not hotel.setup(4819,campaign.hotel_path):
		return null
	campaign.check_hotel(hotel)
	var run := Journey.new()
	return run if run.open(campaign,hotel) else null

# This smaller fixture stages the end of Winter. Test both slot orders,
# genuine partial work and pairs which must not import earlier proof.
func _checks(base: String) -> bool:
	var prior := LegacyTour.new()
	prior.stage = 1
	var buckets := Field.new()
	if not buckets.setup(prior.total(),prior.seed_value(),{},true,true) or not _clean(prior,buckets,prior.total()-1000):
		return false
	var key := GuestKey.new()
	key.setup(1,buckets,{"slot":Vector3.ZERO},25)
	var collected := key.advance(1.0/60,buckets,Vector3(key.site.x,1.64,key.site.y))
	key.free()
	if not t.check(collected and buckets.lost_key,"key earned with 1000 scraps left"):
		return false
	prior.cash += 25
	var partial := buckets.snapshot()
	if not _clean(prior,buckets,prior.total()):
		return false
	var complete := buckets.snapshot()
	for kind: String in ["intact","reversed","partial","partial_missing","overwritten","gap","tick","balance","fittings","invalid","seed","count","medal","lap","torn"]:
		var old := LegacyTour.new()
		old.stage = 1
		old.root = base.path_join(kind).path_join("grand-tour-v1")
		old.generation = int(kind=="reversed")
		var short := kind.begins_with("partial")
		old.removed = old.total()-(1000 if short else 0)
		old.medals = 0 if short else 2
		old.cash = prior.cash-int(short)
		var field := (partial if short else complete).duplicate()
		match kind:
			"partial_missing":
				old.cash -= 25
				field.lost_key = false
			"invalid":
				field.lost_key = 7
			"seed":
				field.seed += 107
			"count":
				field.live += 1
		if not old.save(field):
			return false
		var handoff := LegacyTour.new()
		if not handoff.restore(old.root) or not handoff.advance(-1):
			return false
		match kind:
			"overwritten":
				if not handoff.save({}):
					return false
			"gap":
				handoff.generation += 2
			"tick":
				handoff.introduction_started = true
			"balance":
				handoff.cash += 1
			"fittings":
				handoff.upgrades.wide += 1
			"lap":
				handoff.laps += 1
			"medal":
				handoff.medals |= 1
		if not handoff.save({}):
			return false
		if kind=="torn":
			var broken := FileAccess.open(old.root.path_join("tour-1.save"),FileAccess.WRITE)
			if not broken:
				return false
			broken.store_line("incomplete")
			broken.close()
		var pins := _digests(old.root)
		var run := _recover(base.path_join(kind))
		var known := kind in ["partial","intact","reversed"]
		if not t.check(run!=null and run.current==4 and run.kit.cash==handoff.cash and not run.kit.pending()
				and run.kit.items.has("key102")==known and run.rooms.get("3",{}).get("lost_key",false)==known
				and run.kit.serviced and run.kit.belt.garden_claimed,"only an adjacent ordinary departure proves key ownership "+kind):
			return false
		if not t.check(run.travel(3) and run.removed()==old.removed and run.pace().removed==old.removed,
				"retain only proven cleaning "+kind):
			return false
		if short:
			if not t.check(run.tour.saved_field.columns==partial.columns and run.milestone.lifetime==2999000,
					"one thousand remaining without duplicate milestone "+kind):
				return false
		var again := _recover(base.path_join(kind))
		if not t.check(again!=null and again.current==3 and again.kit.cash==handoff.cash and again.kit.items.has("key102")==known
				and again.milestone.lifetime==run.milestone.lifetime and again.removed()==old.removed
				and _digests(old.root)==pins,"exact connected reopen with intact sources "+kind):
			return false
	return _ordinary_pairs(base.path_join("paired"))

# The same two-slot import also applies to the other old contracts. Use
# generated, bare floors here. The earlier Winter checks use actual sales.
func _ordinary_pairs(base: String) -> bool:
	var combined := 0
	for stage in LegacyTour.LAST:
		var old := LegacyTour.new()
		old.stage = stage
		old.medals = (1 << (stage+1))-1
		old.removed = old.total()
		old.root = base.path_join(str(stage)).path_join("grand-tour-v1")
		old.cash = 100+stage
		old.introduction_started = true
		var empty := Field.new()
		if not empty.setup(old.total(),old.seed_value(),{},true,true):
			return false
		empty.remaining.fill(0)
		empty.live_count = 0
		empty.lost_key = true
		combined += old.total()
		var data := empty.snapshot()
		var side := 0
		match stage:
			0:
				data.gallery_mask = 7
				old.claim_ticket.stamp(0,7)
			1:
				data.garden_pass = true
			3:
				data.arena_show = true
			4:
				data.service = [0,0,0,true]
				side = 1920
			7:
				data.service = [640,600,0,false]
				side = 680
		if not old.save(data):
			return false
		var next := LegacyTour.new()
		if not next.restore(old.root) or not next.advance(-1) or not next.save({}):
			return false
		var pins := _digests(old.root)
		var run := _recover(base.path_join(str(stage)))
		var room := stage+2
		var id := "key%d" % (101+stage)
		if not t.check(run!=null and run.current==room+1 and run.kit.cash==100+stage and run.kit.items.has(id)
				and run.rooms[str(room)].lost_key and run.milestone.lifetime==combined+side
				and run.kit.items.has("lens")==(stage==4) and not run.kit.items.has("impeller"),
				"retain the proven key, side work and original pay in room %d" % room):
			return false
		if not t.check(run.travel(room),"step back to %d" % room):
			return false
		var saved := _recover(base.path_join(str(stage)))
		if not t.check(saved!=null and saved.current==room and saved.kit.cash==100+stage and saved.kit.items.has(id)
				and saved.tour.saved_field.lost_key and saved.tour.saved_field.intro and saved.can_leave()
				and saved.milestone.lifetime==combined+side and _digests(old.root)==pins,
				"recovered floor, key and credit in room %d" % room):
			return false
	return _return_lap(base.path_join("encore"))

# A medal from an earlier lap and this lap's partial floor are both real.
# Neither that medal nor the fresh arrival should erase a paid side job.
func _return_lap(base: String) -> bool:
	for stage: int in [4,7]:
		var old := LegacyTour.new()
		old.root = base.path_join(str(stage)).path_join("grand-tour-v1")
		old.laps = 1
		old.medals = 511
		old.stage = stage
		old.rank = 5
		old.skills = [2,2,2]
		old.removed = old.quota()
		old.cash = 8115
		old.upgrades.wide = 4
		old.riptide = stage==7
		var floor_data := Field.new()
		if not floor_data.setup(old.total(),old.seed_value(),{},true,true):
			return false
		var left := old.removed
		for cell in floor_data.remaining.size():
			var take := mini(left,floor_data.remaining[cell])
			floor_data.remaining[cell] -= take
			floor_data.live_count -= take
			left -= take
			if not left:
				break
		var snap := floor_data.snapshot()
		snap.service = [0,0,0,true] if stage==4 else [0,0,501,false]
		var side := 1920 if stage==4 else 1419
		var expected := 414000000+old.removed+side
		if not old.save(snap):
			return false
		var next := LegacyTour.new()
		if not next.restore(old.root) or not next.advance(-1) or not next.save({}):
			return false
		var pins := _digests(old.root)
		var run := _recover(base.path_join(str(stage)))
		if not t.check(run!=null and run.kit.cash==8115 and run.tour.riptide==(stage==7)
				and run.kit.items.has("lens")==(stage==4) and not run.kit.items.has("impeller")
				and run.milestone.lifetime==expected and run.tour.laps==1 and not run.removed(),
				"earlier medals plus this lap's partial floor and side progress %d" % stage):
			return false
		if not run.travel(stage+2):
			return false
		var again := _recover(base.path_join(str(stage)))
		if not t.check(again!=null and again.kit.cash==8115 and again.milestone.lifetime==expected
				and again.tour.saved_field.columns==snap.columns and LegacyTour._service_valid(stage,again.tour.saved_field.get("service"))
				and again.tour.saved_field.service[0]==snap.service[0] and again.tour.saved_field.service[1]==snap.service[1]
				and again.tour.saved_field.service[2]==snap.service[2] and again.tour.saved_field.service[3]==snap.service[3]
				and again.removed()==old.removed and not again.can_leave() and again.tour.riptide==(stage==7)
				and again.kit.items.has("lens")==(stage==4) and not again.kit.items.has("impeller")
				and _digests(old.root)==pins,"actual current lap and side progress restored %d" % stage):
			return false
	return _archive_pairs(base.path_join("vintage"))

# A pre-ticket save could prove all three works at departure while its
# blank arrival had no place left to record that stamp. Rewrite ONLY the
# freshly written test slots. One missing field does not override an
# explicit different ticket in the other slot.
func _omit_ticket(folder: String, slot: int) -> bool:
	var fixture := folder.path_join("tour-%d.save" % slot)
	var stream := FileAccess.open(fixture,FileAccess.READ)
	if not stream:
		return false
	var digest := stream.get_line()
	var body := stream.get_line()
	stream.close()
	var record: Dictionary = JSON.parse_string(body)
	if digest!=body.sha256_text() or int(record.seq)%2!=slot or not record.erase("claim_ticket"):
		return false
	body = JSON.stringify(record)
	var out := FileAccess.open(fixture,FileAccess.WRITE)
	if not out:
		return false
	out.store_line(body.sha256_text())
	out.store_line(body)
	out.close()
	return true

func _archive_pairs(base: String) -> bool:
	for kind: String in ["early","recorded","explicit_none","explicit_stamp","no_mask"]:
		var before := LegacyTour.new()
		before.root = base.path_join(kind).path_join("grand-tour-v1")
		before.introduction_started = true
		before.medals = 1
		before.cash = 1025
		before.removed = before.total()
		var clean := Field.new()
		if not clean.setup(before.total(),before.seed_value(),{},true,true):
			return false
		clean.remaining.fill(0)
		clean.live_count = 0
		clean.lost_key = true
		var snapshot := clean.snapshot()
		if kind!="no_mask":
			snapshot.gallery_mask = 7
			before.claim_ticket.stamp(0,7)
		if not before.save(snapshot) or not before.advance(-1):
			return false
		if kind=="explicit_none":
			before.claim_ticket.state = 0
		if not before.save({}):
			return false
		if kind not in ["recorded","explicit_stamp"] and not _omit_ticket(before.root,1):
			return false
		if kind not in ["recorded","explicit_none"] and not _omit_ticket(before.root,0):
			return false
		var pins := _digests(before.root)
		var run := _recover(base.path_join(kind))
		var stamped := kind in ["early","recorded"]
		var keep := stamped or kind=="no_mask"
		if not t.check(run!=null and run.current==3 and run.kit.cash==1025 and not run.kit.pending()
				and run.kit.items.has("key101")==keep and run.tour.claim_ticket.stamped()==stamped
				and run.milestone.lifetime==1000000 and run.travel(2),"ticket and key follow proven prior work "+kind):
			return false
		var saved := _recover(base.path_join(kind))
		if not t.check(saved!=null and saved.current==2 and saved.kit.cash==1025 and saved.milestone.lifetime==1000000
				and saved.can_leave()==stamped and int(saved.tour.saved_field.get("gallery_mask",0))==(7 if stamped else 0)
				and saved.tour.claim_ticket.stamped()==stamped and saved.kit.items.has("key101")==keep
				and not saved.tour.claim_ticket.stamp(0,0) and _digests(before.root)==pins,
				"legacy works, stamp and tip survive cold connected return "+kind):
			return false
	return _plain_pairs(base.path_join("plain"))

# The first layouts could only retain a field with no furniture. Recover
# exact columns for them too, without giving them a room key.
func _plain_pairs(base: String) -> bool:
	for kind: String in ["layout1","layout2","forged_key"]:
		var old := LegacyTour.new()
		old.root = base.path_join(kind).path_join("grand-tour-v1")
		old.stage = 1
		var floor_data := Field.new()
		if kind=="layout1":
			floor_data.layout = 1
		if not floor_data.setup(old.total(),old.seed_value()) or not _clean(old,floor_data,old.quota()):
			return false
		var snap := floor_data.snapshot()
		var trusted := kind!="forged_key"
		if not trusted:
			snap.lost_key = true
		if not old.save(snap) or not old.advance(-1) or not old.save({}):
			return false
		var pins := _digests(old.root)
		var expected := 2100000 if trusted else 0
		var run := _recover(base.path_join(kind))
		if not t.check(run!=null and run.current==4 and run.kit.cash==2100 and not run.kit.items.has("key102")
				and run.milestone.lifetime==expected and run.travel(3),"ordinary Winter with old footprint "+kind):
			return false
		var saved := _recover(base.path_join(kind))
		if not t.check(saved!=null and saved.current==3 and saved.kit.cash==2100 and saved.removed()==expected
				and saved.milestone.lifetime==expected and not saved.kit.items.has("key102") and not saved.can_leave()
				and _digests(old.root)==pins,"no invented tip or key on an unfurnished floor "+kind):
			return false
		if trusted and not t.check(saved.tour.saved_field.columns==snap.columns and not saved.tour.saved_field.has("furnished")
				and saved.tour.saved_field.version==snap.version and saved.tour.saved_field.live==900000,
				"retain original recipe, footprint and columns "+kind):
			return false
	return true
