extends SceneTree
## In-memory fixtures only. Never call open, checkpoint, save_game or travel.
## The empty Ledger setup path disables both file reads and directory creation.
const Journey = preload("res://game/campaign/journey.gd")
const Venue = preload("res://game/campaign/venue_identity.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("collection-legacy")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	_hotel_only()
	_older_collection()
	_old_drives()
	_classic_suction()
	_partial_tip()
	_prizes()
	_mixed(3200000,false)
	_mixed(4000000,false)
	_mixed(3200000,true)
	_moved()
	t.finish(self)

func _old() -> Journey:
	var j := Journey.new()
	j.profile = Journey.Campaign.new()
	j.hotel = Journey.Ledger.new()
	if not t.check(j.hotel.setup(4819,""),"empty in-memory ledger"):
		return null
	j.started = true
	j._bind()
	return j

func _record(j: Journey, version: int) -> Dictionary:
	var d := j._snapshot().duplicate(true)
	d.format = version
	d.seq = 1
	# Match ProfileRecords serialization including the int-to-float round trip.
	return JSON.parse_string(JSON.stringify(d,"",false,true))

func _read(d: Dictionary, collection := true) -> Journey:
	var j := Journey.new()
	j.collection = collection
	j.profile = Journey.Campaign.new()
	if not j._restore(d.duplicate(true)):
		return null
	# Journey.open normally does this after the accepted record is selected.
	j._bind()
	return j

func _rejected(d: Dictionary, label: String) -> void:
	var probe := Journey.new()
	probe.collection = true
	probe.profile = Journey.Campaign.new()
	probe.kit.cash = 71
	t.check(not probe._restore(d.duplicate(true),true) and not probe._restore(d.duplicate(true)) \
		and probe.kit.cash == 71 and probe.current == 0 and probe.rooms.is_empty(),label)

func _hotel_only() -> void:
	var old := _old()
	if not old:
		return
	old.kit.levels.vacuum = 1
	old.kit.levels.bag = 4
	old.kit.hotel_tiers = 3
	old.kit.cash = 120
	var d := _record(old,1)
	t.check(old.kit.capacity() == 261 and not d.has("venues") and not d.kit.has("collection"),
		"three historic +52 fittings and a connected fourth +21 on the stock vacuum")
	var j := _read(d)
	if not t.check(j != null,"accept legacy hotel"):
		return
	t.check(j.kit.capacity() == 261 and j.kit.former_capacity == 261 and j.kit.level("bag") == 1 \
		and j.kit.price("bag") == 120,"credit only the covered 100-slot rung")
	t.check(j.kit.buy("bag") and j.kit.cash == 0 and j.kit.capacity() == 500,"next payment buys real storage")
	t.check(j.kit.claim_service(true) and j.kit.cash == 108 and j.kit.capacity() == 500 \
		and not j.kit.claim_service(true),"service refunds one paid vacuum without moving the bag")
	var fresh := Journey.Kit.new(true)
	fresh.cash = 202396800
	for base in [100,500,5000,25000,120000,235000,350000,575000,800000,900000,1000000,
			1750000,2500000,3750000,5000000,7500000,10000000,15000000,20000000,35000000,50000000,75000000,100000000]:
		t.check(fresh.buy("bag") and fresh.capacity() == base,"hand bag base %d" % base)
	t.check(fresh.cash == 0 and fresh.price("bag") == -1 and not fresh.buy("bag"),"23 bag payments and no twenty-fourth")

func _older_collection() -> void:
	var j := _old()
	if not j:
		return
	j.collection = true
	j.kit = Journey.Kit.new(true)
	j.kit.cash = 100000000
	j._bind()
	# Original rank, its slots, next useful capacity and price.
	for row in [[3,50000,120000,18000],[4,150000,235000,33750],[5,250000,350000,75000]]:
		var d := _record(j,Journey.Records.AURORA)
		d.kit.collection = 2 if row[0] == 3 else 3
		if d.kit.collection == 2:
			d.kit.erase("motor_steps")
			d.kit.levels.erase("luck")
		d.kit.levels.merge({"vacuum":1,"bag":row[0],"pull":row[0]+2,"empty":1},true)
		d.hotel.levels = d.kit.levels.duplicate()
		d.kit.halves = {"pull":true,"empty":true}
		d.kit.transfer_left = 3.0
		d.kit.transfer_armed = true
		d.kit.count = row[1]
		d.hotel.bag = row[1]
		d.hotel.pending = row[1]
		var converted := _read(d)
		if not t.check(converted != null,"read old full Bag %d" % row[0]):
			return
		var next := _record(converted,Journey.Records.AURORA)
		var disk := _read(next)
		if not t.check(disk != null and next.kit.old_bag == row[1] and not next.kit.former_capacity \
				and next.venues.proof.is_empty(),"grandfathered storage stays separate from the classic route proof"):
			return
		var k := disk.kit
		t.check(k.capacity() == row[1] and k.count == row[1] and k.pending() == row[1] and k.cash == 100000000 \
			and k.half("empty") and k.transfer_armed and k.transfer_left == 3.0,"full bag, cash, half and armed timer survive")
		t.check(k.part_index("pull") == 2 and k.part_count("pull") == 3 and not k.half("pull") \
			and k.buy("pull") and k.level("pull") == row[0]+3,"previous half takes one last payment")
		t.check(k.price("bag") == row[3] and k.buy("bag") and k.capacity() == row[2] \
			and not k.snapshot().has("old_bag"),"buy the next real gain and retire the old bag")
		var bad := d.duplicate(true)
		bad.kit.count += 1
		bad.hotel.bag += 1
		bad.hotel.pending += 1
		_rejected(bad,"reject an overfilled old bag before migration")
		bad = d.duplicate(true)
		bad.kit.halves.bag = true
		_rejected(bad,"old bags were never sold in halves")
		bad = next.duplicate(true)
		bad.kit.pull_parts = 3
		_rejected(bad,"a completed third must be recorded as a full tier")

func _old_drives() -> void:
	for floor_power in [2500,50000,54500]:
		var old := _old()
		if not old:
			return
		old.kit.levels.vacuum = 1
		old.kit.levels.motor = 4 if floor_power == 2500 else 10
		old.kit.former_power = floor_power
		old.kit.cash = 101750000
		var converted := _read(_record(old,1))
		if not t.check(converted != null,"classic compressor and route proof"):
			return
		var prior := _record(converted,Journey.Records.AURORA)
		prior.kit.collection = 3
		prior.kit.halves = {"motor":true}
		if floor_power == 2500:
			_rejected(prior,"v3 rejects a covered 2375 midpoint even if today's fitting would give 2725")
			continue
		var imported := _read(prior)
		if not t.check(imported != null,"old drive midpoint exceeded the classic floor"):
			return
		var disk := _read(_record(imported,Journey.Records.AURORA))
		if not t.check(disk != null and disk.kit.machine() == 8 and disk.kit.former_power == floor_power \
				and disk.kit.power() == mini(floor_power,54000),"the installed head and proof survive the power cap and two reads"):
			return
		if floor_power < 54000:
			t.check(disk.kit.half("motor") and disk.kit.part_count("motor") == 2 and disk.kit.progress("motor") == 10.5 \
					and disk.kit.price("motor") == 101750000 and disk.kit.buy("motor") and disk.kit.cash == 0 and disk.kit.power() == 54000,
					"only the second fitting is still due")
		else:
			t.check(disk.kit.price("motor") == -1 and disk.kit.cash == 101750000,"no charge for a covered final fitting")

func _classic_suction() -> void:
	for motor in [0,11]:
		var old := _old()
		if not old:
			return
		old.kit.cash = 1000000000
		if not t.check(old.buy("vacuum") and old.kit.deposit(18),"classic vacuum with held paper"):
			return
		for i in motor:
			if not old.buy("motor"):
				t.check(false,"buy classic Motor %d" % (i+1))
				return
		for i in 4:
			if not old.buy("speed"):
				t.check(false,"buy classic Fast Motor %d" % (i+1))
				return
		var classic_power := old.kit.power()
		var classic_interval := old.kit.cadence()
		t.check(classic_power == (66528 if motor else 18) and classic_interval < 19.0/186,
			"the original classic machine still uses its own limits")
		var j := _read(_record(old,1))
		if not t.check(j != null and j.kit.level("motor") == motor and j.kit.count == 18 and j.kit.cash == old.kit.cash,
				"convert an actual classic Motor %d without charging or unloading" % motor):
			return
		var proof := j.kit.legacy_terms()
		t.check(proof.power == classic_power and proof.pulse_us == roundi(classic_interval*1000000) \
			and j.kit.power() == mini(54000,classic_power),"only the effective Collection base is capped")
		if motor:
			for i in 23:
				if not j.buy("pull"):
					t.check(false,"buy Pull Power step %d" % (i+1))
					return
		var disk := _read(_record(j,Journey.Records.AURORA))
		if not t.check(disk != null and disk.kit.legacy_terms() == proof and disk.kit.level("speed") == 10 \
				and is_equal_approx(disk.kit.cadence(),19.0/186) and disk.kit.price("speed") == -1 and not disk.buy("speed"),
				"Fast Motor X remains the fastest available interval, including on the stock motor"):
			return
		if not motor:
			t.check(disk.kit.price("motor") == 50 and disk.buy("motor") and disk.kit.power() == 20,
				"the stock motor can still buy its next useful tune")
			continue
		t.check(disk.kit.part_index("pull") == 2 and disk.kit.price("pull") == 24420000 and disk.buy("pull"),
			"resume keeps both paid thirds and charges only the final part")
		disk = _read(_record(disk,Journey.Records.AURORA))
		if not t.check(disk != null and disk.kit.legacy_terms() == proof and disk.kit.power() == 189000 \
				and roundi(disk.kit.power()/disk.kit.cadence()) == 1850211,"converted unboosted suction tops out at 1,850,211 per second"):
			return
		var perk := Journey.Milestones.new()
		perk.perks.power = 1
		disk.kit.bonuses(perk)
		t.check(disk.kit.power() == 255150 and disk.kit.legacy_terms() == proof,"the paid +35% perk applies after the cap")

func _partial_tip() -> void:
	var perk := Journey.Milestones.new()
	perk.perks.money = 1
	var k := Journey.Kit.new(true)
	k.bonuses(perk)
	k.cash = 102228
	t.check(k.buy("vacuum") and k.buy("tips") and k.buy("tips") and k.deposit_hotel(3,0) and k.buy("tips") \
		and k.cash == 0 and k.sale_units() == 1875000 and k.pending() == 5,"a half Tip Jar tier keeps the exact +50% rate")
	var disk := Journey.Kit.new(true)
	disk.bonuses(perk)
	t.check(disk.restore(JSON.parse_string(JSON.stringify(k.snapshot()))) and disk.half("tips") \
		and disk.unload() == 5 and disk.carry == 625000 and disk.sell_direct(5) == 10 \
		and disk.cash == 15 and disk.carry == 0,"partial cents carry through resume, a bag sale and a direct sale")

func _prizes() -> void:
	var k := Journey.Kit.new(true)
	k.cash = 1000
	t.check(k.buy("vacuum") and k.buy("motor"),"pay for the vacuum and first tune")
	var card := k.preview_upgrade("motor")
	t.check(k.grant_free_upgrade("motor",card.step) and not k.grant_free_upgrade("motor",card.step) \
		and k.motor_steps == 2 and k.service_refund() == 128,"a tune card cannot repeat or create credit")
	var saved := k.snapshot()
	saved.tune_gifts = 4
	t.check(not Journey.Kit.new(true).restore(saved),"reject a receipt for an unowned tune")
	t.check(k.buy("motor") and k.buy("motor") and k.grant_free_upgrade("motor") and k.buy("motor") \
		and k.grant_free_upgrade("motor") and k.buy("motor") and k.grant_free_upgrade("motor"),
		"mix paid and free stock tunes, Motor tiers and the first Motor IV fitting")
	var disk := Journey.Kit.new(true)
	t.check(disk.restore(JSON.parse_string(JSON.stringify(k.snapshot()))) and disk.service_refund() == 973 \
		and disk.claim_service(true) and disk.cash == 1000 and disk.half("motor"),"refund paid parts once without losing a gifted head")
	k = Journey.Kit.new(true)
	t.check(k.restore(disk.snapshot()) and not k.claim_service(true) and k.cash == 1000,"the refund cannot repeat after resume")

## Stage exact physical counts without modeling movement. IDs, seeds, masks
## and every count still go through Journey's normal validators on restore.
func _floor(j: Journey, room: int, taken: int) -> bool:
	var total: int = Journey.TOTALS[room]
	var field := Journey.Field.new()
	if not field.setup(total,4819+107*(room-2),{},true,true):
		return false
	var left := taken
	for i in field.remaining.size():
		var n := mini(left,field.remaining[i])
		field.remaining[i] -= n
		field.live_count -= n
		left -= n
		if not left:
			break
	if left or not j.clocks[room].setup(total,taken):
		return false
	j.rooms[str(room)] = field.snapshot()
	j.visited |= 1 << room
	if taken == total:
		j.tour.medals |= 1 << (room-2)
	return j.milestone.credit(j.milestone.run,room,taken) == taken

func _mixed(base: int, perks: bool) -> void:
	var j := _old()
	if not j:
		return
	if perks:
		var m := j.milestone.snapshot()
		m.run = 1
		m.lifetime = 1000000
		m.perks.bag = 1
		if not t.check(j.milestone.restore(m),"a real paid +50% bag perk from an earlier run"):
			return
		j.kit.items = {"skate":true,"key106":true}
		j._bind()
	var total := base + (base/2+16 if perks else 0)
	var k := j.kit
	k.levels.merge({"vacuum":1,"motor":5,"bag":4,"tips":3,"shock":4,"overdrive":3,
		"magnet":2,"wide":2,"walk":3,"sprint":2,"empty":2},true)
	k.former_capacity = base
	k.serviced = true
	k.cash = 7000000
	if not t.check(k._configure() and k.belt.grant_garden() and k.belt.activate("overdrive") \
		and k.belt.activate("magnet"),"old active belt and one Garden charge"):
		return
	k.step(0.075,true,true)
	k.transfer_left = 4.0
	k.transfer_armed = true
	if not t.check(j.hotel._commit_pickup(PackedInt32Array([1,2,3])).size() == 3 \
		and j.commit_main_pickup(),"three real hotel IDs held"):
		return
	# An earlier hotel quote promised $5 per piece. The current tier pays
	# $4. The old Tour sold 999 scraps without completing a thousand.
	k.hotel_due = 15
	k.split_tail = 999
	k.split_tips = 1
	k.carry = 900000
	if not t.check(k.deposit(total-3) and _floor(j,4,total-3+999),"one exact-full mixed sale waiting"):
		return
	j.last_away = 4
	j.legacy_return = 4
	j._select(4)
	var d := _record(j,1)
	var before := JSON.stringify(d,"",false,true)
	var due := 4*total+4
	if not t.check(k.capacity() == total and k.pending() == due and _read(d,false) != null,
		"legacy source passes original validation at %d" % total):
		return
	var probe := Journey.new()
	probe.collection = true
	probe.profile = Journey.Campaign.new()
	probe.kit.cash = 71
	t.check(probe._restore(d,true) and probe.kit.cash == 71 and probe.rooms.is_empty(),
		"peer validation never installs or converts a live kit")
	if not perks:
		var bad := d.duplicate(true)
		bad.hotel.pending += 1
		_rejected(bad,"reject a stale pending mirror before repricing")
		bad = d.duplicate(true)
		bad.kit.levels.bag = 5
		bad.hotel.levels.bag = 5
		_rejected(bad,"old rank V is invalid even though new rank V exists")
		bad = d.duplicate(true)
		bad.kit.former_capacity = base-1
		_rejected(bad,"reject an old overfill before assigning any new storage")
		bad = d.duplicate(true)
		bad.kit.split_tips = 4
		_rejected(bad,"a tail cannot claim a tip higher than the original tier")
		bad = d.duplicate(true)
		bad.kit.erase("rate_version")
		bad.kit.erase("split_tips")
		bad.hotel.pending = (900000+15*1000000+(total-3+999)*13*100)/1000000
		var unversioned := _read(bad)
		# A missing tail rate inherits the merged 13/10 tier. With 999
		# pieces and the old carry this crosses one more whole dollar.
		t.check(unversioned != null and unversioned.kit.pending() == due+1,
			"validate the historical quote before lifting the rate on an unversioned wallet")
	var converted := _read(d)
	if not t.check(converted != null and JSON.stringify(d,"",false,true) == before,
		"conversion leaves the input record and clock history untouched"):
		return
	var c := converted.kit
	var split := base < 3750000
	t.check(c.level("bag") == 9 and c.former_capacity == base and c.capacity() == total \
		and c.count == total and c.price("bag") == (675000 if split else 1500000) and not c.deposit(1),
		"retain raw base, apply perk and wall once, skip charges through 2.5M")
	t.check(c.pending() == due and c.hotel_due == 15 and c.split_tail == 999 and c.split_tips == 1 \
		and c.cash == k.cash and not c.claim_service(true),"no service refund, conversion sale or lost premium")
	t.check(c.belt.charge == k.belt.charge and c.belt.garden_claimed and not c.belt.grant_garden() \
		and c.belt.slot("overdrive").active and c.belt.slot("magnet").active \
		and is_equal_approx(c.stride.stamina,k.stride.stamina) and c.transfer_armed and c.transfer_left == 4.0,
		"active C/X, paid Q charge, stamina and armed Easy Empty survive")
	var next := _record(converted,Journey.Records.AURORA)
	if not t.check(next.kit.get("collection") == Journey.Kit.COLLECTION_FORMAT and Venue.valid_manifest(next),
		"the current kit and validated venue envelope travel together"):
		return
	var v2 := next.duplicate(true)
	v2.kit.collection = 2
	v2.kit.erase("motor_steps")
	v2.kit.levels.erase("luck")
	v2.hotel.levels.erase("luck")
	var migrated := _read(v2)
	t.check(migrated!=null and migrated.kit.level("luck")==0 and migrated.kit.motor_steps==0 \
		and migrated.kit.level("motor")==c.level("motor") and migrated.kit.power()==c.power() \
		and migrated.kit.pending()==c.pending() and migrated.kit.cash==c.cash,"pre-Luck Collection retains its motor, full bag and wallet without unearned finds")
	var malformed := next.duplicate(true)
	malformed.kit.levels.erase("luck")
	malformed.hotel.levels.erase("luck")
	_rejected(malformed,"a damaged current save cannot claim the old Luck default")
	var missing := next.duplicate(true)
	missing.erase("venues")
	_rejected(missing,"a Collection kit cannot masquerade as an untagged legacy bag")
	var stripped := next.duplicate(true)
	stripped.kit.erase("collection")
	_rejected(stripped,"a tagged route cannot smuggle in a legacy kit")
	var reopened := _read(next)
	if not t.check(reopened != null and reopened.current == 4 and reopened.tour.stage == 2 \
		and reopened.rooms["4"].columns == d.rooms["4"].columns and reopened.milestone.lifetime == d.marks.lifetime \
		and reopened.kit.capacity() == total and reopened.kit.pending() == due,"cold read is idempotent"):
		return
	var after := reopened.kit
	t.check(reopened.tour.unload() == due and after.cash == 7000000+due and after.carry == 998900 \
		and not after.split_tail and not after.split_tips and not after.hotel_due and not after.count,
		"exact old sale with once-only split tail and fractional remainder")
	var paid := _read(_record(reopened,Journey.Records.AURORA))
	if not t.check(paid != null and paid.tour.unload() == 0 and paid.kit.cash == after.cash \
		and paid.kit.carry == 998900 and paid.milestone.lifetime == d.marks.lifetime,"sale cannot replay on Resume"):
		return
	var empty := _record(paid,Journey.Records.AURORA)
	var altered := empty.duplicate(true)
	altered.kit.retained = {}
	_rejected(altered,"empty imported bag cannot silently lose paid effects")
	altered = empty.duplicate(true)
	altered.kit.retained.cents = 200
	_rejected(altered,"historical premium cannot change on an empty bag")
	altered = empty.duplicate(true)
	altered.kit.levels.tips = 0
	altered.hotel.levels.tips = 0
	_rejected(altered,"a historical premium needs the credited Tip Jar tiers")
	altered = empty.duplicate(true)
	altered.kit.former_capacity -= 1
	_rejected(altered,"the retained bag cannot shrink silently between ladder steps")
	t.check(paid.kit.deposit(1) and paid.kit.unload() >= 4,"the superior paid rate survives the sale")
	t.check(paid.kit.buy("motor") and paid.kit.capacity() == total,"the first Motor VI fitting preserves the imported bag")
	if split:
		t.check(paid.kit.buy("bag") and paid.kit.base_slots() == 3750000 and paid.kit.price("bag") == 825000,
			"a retained capacity below 3.75M can buy a useful midpoint")
	var expected := 7500016 if perks else 5000000
	t.check(paid.kit.buy("bag") and paid.kit.capacity() == expected,"the final fitting buys 5M raw slots once")

func _moved() -> void:
	var j := _old()
	if not j or not t.check(_floor(j,7,100000000) and _floor(j,10,100000000),"two distinct 100M floors"):
		return
	j.rooms["7"].lost_key = true
	j.rooms["7"].intro = true
	j.rooms["10"].service = [640,603,403,false]
	j.kit.items = {"key106":true,"key109":true}
	j.kit.cash = 123
	j.last_away = 7
	j.completed = true
	j._select(10)
	if not t.check(j.milestone.credit_service(10,1646,0),"Express side payment is lifetime only"):
		return
	var d := _record(j,1)
	var restored := _read(d)
	if not t.check(restored != null and restored.completed and restored.current == 10 and restored.last_away == 7 \
		and restored.tour.stage == 8 and restored.milestone.lifetime == 200000274,"prior ending and distinct Lobby return"):
		return
	t.check(restored.rooms["7"].lost_key and not restored.rooms["10"].lost_key \
		and restored.kit.items.has("key109") and restored.kit.cash == 123,"wall slot and paid key remain distinct")
	var saved := _record(restored,Journey.Records.AURORA)
	t.check(Venue.valid_manifest(saved) and saved.venues.current == "express" and saved.venues.away == "aurora",
		"names bind the existing storage IDs")
	var swapped := saved.duplicate(true)
	swapped.rooms["7"] = saved.rooms["10"]
	swapped.rooms["10"] = saved.rooms["7"]
	_rejected(swapped,"equal totals cannot exchange seeds, narration or service history")
	swapped = saved.duplicate(true)
	swapped.venues.current = "aurora"
	_rejected(swapped,"a named current venue must agree with the numeric ID")
