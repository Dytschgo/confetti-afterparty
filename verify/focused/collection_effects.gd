extends SceneTree
## Numeric model checks only. No game scene, files, saves, hardware timers or input.
## The separate legacy case owns journey schema, split ledgers and venue conversion.
const Fixture = preload("res://verify/focused/fixture.gd")
const Kit = preload("res://game/campaign/supplies.gd")
const Trial = preload("res://game/campaign/upgrade_trials.gd")
const Tour = preload("res://game/scale/tour.gd")
const Marks = preload("res://game/campaign/milestones.gd")
const Offer = preload("res://game/campaign/find_offer.gd")
const Scan = preload("res://game/campaign/paper_scan.gd")
# The approved retail schedule from power193.json, independent of the live price code.
const PAYMENTS := {
	"vacuum": [108],
	"motor": [20,25,30,35,50,160,340,620,51750,63250,213750,261250,2340000,2860000,4950000,6050000,
		9450000,11550000,41850000,51150000,63900000,78100000,83250000,101750000],
	"bag": [30,120,650,3000,18000,33750,41250,63000,77000,117000,143000,180000,220000,675000,825000,
		2250000,2750000,6750000,8250000,27000000,33000000,54000000,66000000],
	"pull": [80,7200,10800,36000,54000,340000,510000,960000,1440000,2400000,2640000,2960000,5100000,
		5610000,6290000,8100000,8910000,9990000,12600000,13860000,15540000,19800000,21780000,24420000],
	"speed": [95,8000,12000,72000,108000,280000,420000,760000,1140000,2720000,4080000,6000000,9000000,
		9600000,14400000,14800000,22200000,23200000,34800000],
	"wide": [85,6000,9000,60000,90000,240000,360000,680000,1020000,2320000,3480000,5200000,7800000,
		8200000,12300000,12800000,19200000,20000000,30000000],
	"reach": [100,10000,15000,64000,96000,260000,390000,720000,1080000,2520000,3780000,5600000,8400000,
		8800000,13200000,13600000,20400000,21200000,31800000],
	"walk": [45,76,114,44000,66000,220000,330000,600000,900000,2400000,3600000,9600000,14400000,26000000,
		39000000],
	"sprint": [65,104,156,54000,81000,248000,372000,640000,960000,2600000,3900000,10400000,15600000,
		24800000,37200000],
	"empty": [65,11600,17400,96000,144000,580000,870000,5000000,7500000,22000000,33000000],
	"tips": [120,12000,90000,110000,270000,330000,405000,495000,1080000,1320000,2160000,2640000,3600000,
		4400000,5850000,7150000,8550000,10450000],
	"luck": [35,450,65000,1000000,10000000],
}
const SLOTS := [18,100,500,5000,25000,120000,235000,350000,575000,800000,900000,1000000,1750000,
		2500000,3750000,5000000,7500000,10000000,15000000,20000000,35000000,50000000,75000000,100000000]
const CENTS := [100,110,120,125,130,135,140,145,150,155,160,165,170,175,180,185,190,195,200]
const PULL := [100,108,112,117,123,130,138,147,161,176,184,192,200,208,216,225,235,245,255,266,277,289,
		309,329,350]
const MOTOR := [6,8,10,13,16,20,36,145,780,1115,1450,2725,4000,5800,7600,8700,9800,11500,13200,18600,
		24000,31000,38000,46000,54000]
var t := Fixture.new("collection-effects")


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	_prices_and_effects()
	_previous_casts()
	_payments()
	_cleanup()
	_dose_and_timing()
	_interleaved()
	_small_sales()
	_service()
	_service_gifts()
	_legacy_limits()
	t.finish(self)


func _same(actual: float, expected: float, note: String) -> void:
	t.check(absf(actual - expected) < 0.000001,
			"%s expected %.8f, got %.8f" % [note, expected, actual])


func _buy(k: Kit, id: String, rank: int) -> bool:
	var cost: int = Trial.COSTS[id][rank - 1]
	var before := k.cash
	var quote := 0
	var parts := Trial.parts(id,rank-1)
	for index in parts:
		var price := k.price(id)
		if not t.check(k.level(id)==rank-1 and k.part_count(id)==parts and k.part_index(id)==index
				and price==Trial.part_price(id,rank-1,index) and k.buy(id),
				"%s %d part %d of %d" % [id,rank,index+1,parts]):
			return false
		quote += price
	return t.check(quote == cost and k.cash == before - cost and k.level(id) == rank and k.part_index(id)==0,
			"%s %d expected quote/debit $%d each, got $%d/$%d and rank %d"
			% [id, rank, cost, quote, before - k.cash, k.level(id)])


func _funded(vacuum := true, bags := 0) -> Kit:
	var k := Kit.new(true)
	k.cash = 1000000000
	if vacuum:
		_buy(k, "vacuum", 1)
	for i in bags:
		_buy(k, "bag", i + 1)
	return k


func _reopen(k: Kit, label: String) -> Kit:
	var copy := Kit.new(true)
	copy.items = k.items.duplicate()
	var state = JSON.parse_string(JSON.stringify(k.snapshot(), "", false, true))
	if not t.check(copy.restore(state), "%s restore the exact same in-memory kit" % label):
		return k
	return copy


func _declined(k: Kit, id: String, label: String) -> void:
	var before := k.snapshot()
	var refused := not k.affordable(id) and not k.buy(id)
	t.check(refused and k.snapshot() == before, "%s expected $0 debit and no state change, got $%d"
			% [label, int(before.cash) - k.cash])


func _prices_and_effects() -> void:
	var unowned := _funded(false)
	for id: String in ["motor", "pull", "speed", "wide", "reach", "empty", "tips", "luck", "shock", "overdrive", "magnet"]:
		_declined(unowned, id, id + " needs vacuum")
	_declined(unowned, "unknown", "unknown item")
	_same(unowned.cadence(), unowned.HAND_SECONDS, "hand spacing in seconds")
	_same(unowned.power(), 1, "hand intake")
	_same(unowned.capacity(), 18, "starting slots")
	t.check(not unowned.level("find") and not unowned.eligible_free_upgrades().has("find")
			and not unowned.grant_free_upgrade("find"), "Find requires SP even before the vacuum")
	for id in ["find"] + Kit.Belt.Ring.ACTIVES + Kit.Belt.Ring.PASSIVES:
		_declined(_funded(),id,id+" uses SP only")
	var offer := Offer.new()
	offer.advance(0.0, unowned, 1, true)
	offer.advance(20.0, unowned, 1, true)
	t.check("1 SP" in offer.hint(unowned,1) and unowned.belt.slot("find").is_empty(),"the last scrap points to Find in the tree")
	_same(Scan.DURATION, 8.0, "Find marker seconds")
	for prior in [0, 1, 2]:
		var old := unowned.snapshot()
		old.belt = Kit.Belt.new().snapshot()
		old.levels.find = prior
		var restored := Kit.new(true)
		if prior == 2:
			t.check(not restored.restore(old), "an invalid Find level is still rejected")
		else:
			t.check(restored.restore(old) and restored.level("find") == 1 and restored.cash == old.cash
					and restored.belt.equipped_ids()==old.get("equipped",Kit.Belt.DEFAULT_EQUIPPED), "old Find tier %d keeps cash and sockets" % prior)
	var paid := 0
	var purchases := 0
	for id: String in Trial.EQUIPMENT:
		var k := _funded(id not in ["vacuum", "bag", "walk", "sprint"], 4 if id == "pull" else 0)
		var tour := Tour.new()
		tour.kit = k
		var top: int = Trial.COSTS[id].size()
		_same(k.max_level(id), top, "%s tier limit" % id)
		if id=="motor":
			var opening := [20,25,30,35,50]
			for n in opening.size():
				k.cash = opening[n]-1
				_declined(k,"motor","tuning step %d short" % (n+1))
				k.cash += 1
				t.check(k.buy("motor") and k.cash==0 and k.power()==[8,10,13,16,20][n],"stock motor step %d" % (n+1))
				purchases += 1
				paid += opening[n]
		for rank in range(k.level(id) + 1, top + 1):
			var cost: int = Trial.COSTS[id][rank - 1]
			k.cash = k.price(id) - 1
			_declined(k, id, "%s %d one dollar short" % [id, rank])
			k.cash = cost
			var before := k.capacity()
			if not _buy(k, id, rank):
				return
			paid += cost
			purchases += Trial.parts(id,rank-1)
			if id != "bag":
				_same(k.capacity(), before, "%s %d unchanged capacity" % [id, rank])
			var note := "%s %d " % [id, rank]
			match id:
				"vacuum":
					_same(k.power(), 6, note + "powered intake")
					_same(k.cadence(), 0.19, note + "seconds per pulse")
				"motor":
					_same(tour.power(), Trial.BASE_PULL[rank], note + "raw ordinary intake")
					_same(k.machine(), maxi(0, rank - 3), note + "machine")
					_same(k.radius(), 0.74, note + "unmodified width")
					_same(k.cadence(), 0.19, note + "unmodified cadence")
				"bag":
					_same(tour.capacity(), Trial.BAG_SLOTS[rank], note + "slots before owning vacuum")
				"pull":
					var pieces := _productive(k, 100)
					_same(pieces, 6 * Trial.PULL_PERCENT[rank], note + "pieces in 100 ordinary pulses")
					_same(k.unload(), pieces, note + "one cash-out")
				"speed":
					_same(tour.sweep_interval(), 19.0 / Trial.FREQUENCY_PERCENT[rank], note + "seconds per pulse")
					_same(tour.power(), 6, note + "no second power bonus")
				"wide":
					_same(tour.radius(), 0.74 + Trial.WIDE_M[rank], note + "radius metres")
					k.items.impeller = true
					_same(k.sweep_radius(), 1.54 + Trial.WIDE_M[rank], note + "Impeller once")
					k.items.erase("impeller")
				"reach":
					_same(tour.reach(), 4.5 + Trial.REACH_M[rank], note + "direct metres")
					_same(tour.riptide_reach(), 8.0 + Trial.REACH_M[rank], note + "powered Tidal metres")
				"walk":
					_same(k.step(0.1, true, false), 3.7 + 0.2 * rank, note + "walk m/s")
				"sprint":
					k.stride.reset()
					_same(k.sprint_seconds(), 2.0 + rank, note + "tank seconds")
					_same(k.step(0.1, true, true), 5.0 + 0.2 * rank, note + "sprint m/s")
					_same(k.stride.stamina, 1.0 - 0.1 / (2.0 + rank), note + "stamina after 0.1 s")
				"empty":
					_same(k.unload_seconds(), [2.8,2.2,1.8,1.4,1.1,0.8,0.0][rank], note + "counter unload seconds")
					t.check(k.deposit(1) and k.unload() == 1 and k.transfer_armed, note + "sale $1 arms transfer")
					_same(k.transfer_left, 2 * rank, note + "armed seconds")
					_same(k.ordinary_limit(100), 150, note + "transfer intake per 100")
				"tips":
					_same(k.cents_per_piece(), 100 + 10 * rank, note + "cents per piece")
					t.check(k.deposit_hotel(5, 0) and k.deposit(5), note + "5 hotel plus 5 freight")
					_same(k.pending(), 10 + rank, note + "quoted dollars")
					_same(k.unload(), 10 + rank, note + "paid dollars")
		k.cash = 1000000000
		_same(k.price(id), -1, id + " exhausted quote")
		_declined(k, id, id + " above max")
	_same(purchases, 193, "equipment payments including five stock Motor steps")
	_same(paid, 1546058778, "equipment gross dollars without skills, service or special fittings")


## What each split line gives, bigger is better.
func _worth(k: Kit) -> Dictionary:
	return {"pull":float(k.mean_power_hundredths()),"speed":1.0/k.cadence(),"wide":k.radius(),"reach":k.direct_bonus(),
		"walk":k.walk_mps(),"sprint":k.sprint_mps()-k.walk_mps(),"empty":-k.unload_seconds(),
		"bag":k.capacity(),"tips":k.cents_per_piece()}


func _payments() -> void:
	var buys := 0
	var spent := 0
	t.check(Trial.EQUIPMENT == PAYMENTS.keys(), "cash equipment order")
	for id: String in PAYMENTS:
		var k := _funded(id != "vacuum")
		var prices: Array = PAYMENTS[id]
		t.check(k.step_count(id)==prices.size(),id+" counts each payment")
		var last := 0
		for step in prices.size():
			var rank := k.level(id)
			var index := k.part_index(id)
			var parts := k.part_count(id)
			var tune := id=="motor" and step<5
			var cost: int = prices[step]
			var note := "%s step %d" % [id,step+1]
			if not t.check(cost>last and k.step_index(id)==step and k.price(id)==cost
					and k.half(id)==(parts==2 and index==1) and k.half_next(id)==(parts==2 and index==0),
					note+" costs $%d and quotes the next part" % cost):
				return
			last = cost
			k.cash = cost-1
			_declined(k,id,note+" one dollar short")
			k.cash += 1
			var before := _worth(k)
			var original := k.snapshot()
			var card := k.preview_upgrade(id)
			var preview: Kit = k.preview_kit(id)
			if not t.check(card.get("id")==id and card.get("step")==step and card.get("price")==cost
					and preview!=k and preview.step_index(id)==step+1 and k.snapshot()==original,
					note+" both previews leave the source alone"):
				return
			var prize := _reopen(k,note+" before gift")
			if not t.check(k.buy(id) and k.cash==0 and k.step_index(id)==step+1
					and prize.grant_free_upgrade(id,card.step) and prize.cash==cost and prize.step_index(id)==step+1,
					note+" the price buys exactly one step and a gift waives only that price"):
				return
			var finished := not tune and index+1==parts
			var next_index := 0 if finished or tune else index+1
			t.check(k.level(id)==rank+int(finished) and k.part_index(id)==next_index
					and k.half(id)==(parts==2 and next_index==1),note+" counts only complete tiers")
			_same(k.progress(id),rank+int(finished)+float(next_index)/parts,note+" fractional progress")
			var after := _worth(k)
			if after.has(id) or id=="motor":
				for stat: String in after:
					if stat == ("pull" if id=="motor" else id):
						t.check(after[stat] > before[stat] + 0.0001, note+" improves immediately")
					else:
						_same(after[stat],before[stat],note+" leaves "+stat+" alone")
			match id:
				"motor": _same(k.power(),MOTOR[step+1],note+" base pieces")
				"bag": _same(k.capacity(),SLOTS[step+1],note+" bag slots")
				"tips": _same(k.cents_per_piece(),CENTS[step+1],note+" cents per piece")
				"pull": _same(k.pull_percent(),PULL[step+1],note+" integer percent")
			var equipped := k.snapshot()
			t.check(not k.grant_free_upgrade(id,card.step) and k.snapshot()==equipped,note+" refuses a stale prize")
			var copy := _reopen(k,note)
			for other: Kit in [preview,prize,copy]:
				t.check(other.price(id)==k.price(id) and other.step_index(id)==step+1
						and other.half(id)==k.half(id) and other.progress(id)==k.progress(id) and _worth(other)==after,
						note+" preview, prize and reload match the paid fitting")
			spent += cost
			buys += 1
		t.check(k.price(id)==-1 and k.level(id)==k.max_level(id) and k.preview_upgrade(id).is_empty()
				and not k.grant_free_upgrade(id),id+" cannot be won beyond the final payment")
	_same(buys, 193, "all cash equipment purchases including tunes and partial tiers")
	_same(spent, 1546058778, "all 193 payments sum to the gross price")
	# The sale boost of a half tier lasts an odd number of seconds.
	var k := _funded()
	_buy(k, "empty", 1)
	k.buy("empty")
	t.check(k.deposit(1) and k.unload() == 1 and k.transfer_left == 3.0, "half of Easy Empty II arms three seconds")
	k = _reopen(k, "armed half tier")
	_same(k.transfer_left, 3.0, "armed half boost after reload")
	# Old saves have no halves. Damaged ones are refused.
	var state := k.snapshot()
	state.transfer_left = 2.0
	state.erase("halves")
	var old := Kit.new(true)
	t.check(old.restore(state) and not old.half("empty") and old.price("empty") == 11600, "a save from before halves loads")
	for bad: Variant in [[], {"empty":1}, {"empty":false}, {"motor":true}, {"pull":true}, {"bag":true}, {1:true}]:
		state.halves = bad
		t.check(not Kit.new(true).restore(state), "refuses halves " + str(bad))
	var classic := Kit.new()
	classic.cash = 100000
	classic.buy("vacuum")
	classic.buy("wide")
	t.check(classic.price("wide") == 210 and not classic.half_next("wide") and not classic.snapshot().has("halves"), "classic sells whole tiers")


func _cleanup() -> void:
	var k := _funded()
	_same(k.floor_radius(100,100),0.74,"a stock vacuum has no Big Sweep bonus")
	for rank in range(1,k.max_level("wide")+1):
		_buy(k,"wide",rank)
		var base := k.sweep_radius()
		var earned: float = Trial.WIDE_M[rank]*Trial.WIDE_FINISH
		for total in [520,1380,1000000,100000000]:
			_same(k.floor_radius(total*55/100,total),base,"through 55 percent all purchased width remains")
			_same(k.floor_radius(total*65/100,total),base+earned*0.4,"the sweep grows gradually")
			_same(k.floor_radius(total*80/100,total),base+earned,"last fifth uses full coverage")
			_same(k.floor_radius(total,total),base+earned,"the coverage bonus is capped")
			_same(k.floor_radius(0,total),base,"next room keeps all purchased width")
	k.items.impeller = true
	_same(k.floor_radius(100,100),5.30,"apply the Impeller once without multiplying it")
	_same(k.floor_radius(0,0),k.sweep_radius(),"no floor, no cleanup bonus")
	var legacy := Kit.new()
	legacy.levels.vacuum = 1
	legacy.levels.wide = 1
	_same(legacy.floor_radius(100,100),legacy.sweep_radius(),"the classic brush stays unchanged")

func _productive(k: Kit, pulses: int) -> int:
	var start := k.count
	for i in pulses:
		var dose := k.ordinary_limit(k.power())
		if not k.deposit(dose):
			t.check(false, "pulse %d expected %d open slots, got %d" % [i, dose, k.capacity() - k.count])
			return -1
		# Return value means Q charge changed, not that the ordinary pickup failed.
		k.record_intake(dose, false)
	return k.count - start


# Keep checking the old numerical limits used when importing a recovering v1 cast.
func _previous_casts() -> void:
	for id: String in Kit.Belt.IDS:
		var k := _funded(true,4)
		k.belt = Kit.Belt.new()
		k.belt.collection = true
		for rank in range(1,Trial.COSTS[id].size()+1):
			k.levels[id] = rank
			t.check(k._configure(),"read paid tier of "+id)
			if id == "shock":
				_shock(k,rank)
			else:
				_burst(k,id,rank)

func _shock(k: Kit, rank: int) -> void:
	var cost := 31 - rank
	var note := "Q %d " % rank
	_same(k.belt.charge_cost(), cost, note + "charge cost")
	_same(k.shock_reach(), 3.75 + 0.2 * rank, note + "radius metres")
	_same(k.shock_power(), 6 * Trial.SHOCK_MULTIPLIER[rank], note + "quoted pieces")
	_productive(k, cost - 1)
	t.check(not k.belt.ready("shock") and not k.record_intake(0, false)
			and k.belt.slot("shock").pulls_needed == 1, note + "one productive pulse left after a miss")
	_productive(k, 1)
	t.check(k.belt.ready("shock") and k.belt.charge == cost and not k.record_intake(0, true),
			note + "ready after %d pulses, empty Q spends zero" % cost)
	var cap := k.shock_power()
	t.check(k.deposit(cap) and k.record_intake(cap, true) and k.belt.charge == 0,
			note + "one cast takes %d and consumes one charge" % cap)
	_same(k.belt.slot("shock").seconds, Trial.SHOCK_REST_SECONDS[rank], note + "recovery seconds")
	k.belt.tick(Trial.SHOCK_REST_SECONDS[rank])
	_same(k.unload(), 6 * cost + cap, note + "ordinary and Q dollars")


func _burst(k: Kit, id: String, rank: int) -> void:
	var active := 3.5 + 0.5 * rank
	var rest: float = Trial.REST_SECONDS[rank]
	var note := "%s %d " % [id, rank]
	t.check(k.belt.activate(id) and not k.belt.activate(id), note + "one live activation")
	_same(k.belt.slot(id).active_seconds, active, note + "active seconds")
	_same(k.belt.slot(id).seconds, active + rest, note + "total seconds")
	_same(k.ordinary_limit(100), 140 + 10 * rank if id == "overdrive" else 100, note + "pieces per 100")
	_same(k.belt.radius_bonus(), 0.5 + 0.1 * rank if id == "magnet" else 0.0, note + "extra metres")
	k.belt.tick(active)
	_same(k.belt.slot(id).seconds, rest, note + "remaining rest")
	t.check(not k.belt.ready(id) and not k.belt.slot(id).active, note + "rest starts after active time")
	_same(k.ordinary_limit(100), 100, note + "expired pull")
	_same(k.belt.radius_bonus(), 0, note + "expired radius")
	k.belt.tick(rest)
	t.check(k.belt.ready(id), note + "available at %.1f s" % (active + rest))


## A deterministic held-input schedule, not a measurement of the engine, input
## thread or room. First pulse at t=0. Preserve overshoot over [0,19) seconds.
func _pulse_window(source: Kit, hz: int, target: int) -> Vector2i:
	var k := _reopen(source, "cadence %d Hz" % hz)
	var tour := Tour.new()
	tour.kit = k
	var wait := 0.0
	var pulses := 0
	for frame in 19 * hz:
		if wait <= 0.000001:
			var taken := k.ordinary_limit(tour.power())
			if not tour.collect(taken):
				t.check(false, "%d Hz frame %d expected %d pieces in an open bag" % [hz, frame, taken])
				return Vector2i(-1, -1)
			k.record_intake(taken, false)
			wait += tour.sweep_interval()
			pulses += 1
		wait -= 1.0 / hz
	var expected := (target * 648) / 100
	t.check(pulses == target and k.count == expected and tour.removed == expected,
			"%d Hz expected %d pulses / %d pieces over 19 s, got %d / %d"
			% [hz, target, expected, pulses, k.count])
	return Vector2i(pulses, k.count)


func _dose_and_timing() -> void:
	var k := _funded(true, 3)
	_buy(k, "pull", 1)
	for speed in range(11):
		if speed:
			_buy(k, "speed", speed)
		var target: int = Trial.FREQUENCY_PERCENT[speed]
		var slow := _pulse_window(k, 60, target)
		var fast := _pulse_window(k, 120, target)
		t.check(slow == fast, "Fast Motor %d equal productive rate at 60 and 120 Hz, got %s / %s"
				% [speed, slow, fast])
	_same(k.cadence(), 19.0 / 186.0, "Fast X spacing after all purchases")
	_same(_productive(k, 1), 6, "first 6.48-piece pulse")
	for i in 8:
		k.power()
		k.shock_power()
		k.record_intake(0, false)
		k.record_intake(0, true)
	_same(k.snapshot().pull_remainder, 48, "previews and misses earn zero fractional intake")
	_same(_productive(k, 1), 6, "second pulse brings the bank to 0.96")
	k = _reopen(k, "fractional intake")
	_same(k.power(), 7, "6.48 plus the banked 0.96 gives 7 on the next pull")
	_same(_productive(k, 23), 150, "twenty-five 6.48 pulls total 162 including the first twelve pieces")
	_same(k.snapshot().pull_remainder, 0, "zero fractional residue after twenty-five pulses")
	_same(k.unload(), 162, "twenty-five productive pulses")
	t.check(k.belt.set_build({"find":1,"annihilator":3,"typhoon_drones":3},["","",""],["",""])
		and k.deposit(k.capacity()-1),"ready automatic Shockwave with one slot free")
	k.levels.find = 1
	var clipped := mini(k.shock_power(), k.capacity() - k.count)
	t.check(clipped == 1 and k.deposit(clipped) and k.record_intake(clipped, true)
			and k.count == k.capacity() and not k.deposit(1), "one Q fills the last slot, excess rejected")
	_same(k.snapshot().pull_remainder, 0, "Q earns zero ordinary fractions")
	_same(k.belt.charge, 0, "one clipped Q consumes the charge")
	_same(k.unload(), k.capacity(), "exact-full sale")
	_same(k.unload(), 0, "duplicate sale")
	_same(_productive(k, 100), 648, "Pull I buys +48 pieces over 100 stock pulses")
	t.check(not k.belt.ready("shock") and k.belt.charge==0, "manual pulses cannot skip the automatic wait")


func _interleaved() -> void:
	var k := _funded(true, 2)
	k.levels.find = 1
	var ranks := {"find":1}
	for id in Kit.Belt.Ring.ACTIVES:
		ranks[id] = 3
	t.check(k.belt.set_build(ranks,["","",""],["",""]),"all cleaning pairs work without boss slots")
	for id: String in ["tips", "empty"]:
		_buy(k, id, 1)
	t.check(k.deposit_hotel(3, 1) and k.deposit(7), "three hotel and seven ordinary pieces held")
	_same(k.pending(), 11, "Tip I on ten pieces")
	_buy(k, "tips", 2)
	_same(k.pending(), 12, "Tip II reprices only the held ten")
	_same(k.unload(), 12, "Tip II mixed sale")
	t.check(k.belt.effects.fire("overdrive",k.belt.training) and k.belt.effects.fire("magnet",k.belt.training)
		and k.belt.ready("shock"),"two active passives and a ready Shockwave")
	t.check(k.belt.train("overdrive") and k.belt.train("magnet"),"upgrade two cooling skills")
	_buy(k,"tips",3)
	_same(k.cents_per_piece(),130,"Tip III while both casts are active")
	_same(k.ordinary_limit(100),300,"double power and Easy Empty together")
	_same(k.belt.radius_bonus(),1.9,"Magnet extra reach")
	_same(k.shock_power(),108,"Shockwave ignores temporary boosts")
	t.check(k.deposit(1) and k.record_intake(1,true),"one accepted Shockwave piece")
	k.tick_transfer(20.0)
	k.record_intake(0,false)
	k.belt.tick(1.25,true,false)
	k = _reopen(k,"running Overdrive, stowed Magnet, Easy Empty armed")
	_same(k.belt.slot("overdrive").active_seconds,8.75,"burst still in progress")
	_same(k.belt.slot("magnet").active_seconds,12,"Magnet paused while stowed")
	_same(k.transfer_left,2.0,"Shockwave and misses leave the sale boost armed")
	_same(_productive(k,1),18,"6 boosted to 12 then 18 on the first ordinary pull")
	k.tick_transfer(2.0)
	_same(k.ordinary_limit(100),200,"only Overdrive after two productive seconds")
	k.belt.tick(74.99)
	t.check(k.belt.ready("overdrive") and not k.belt.ready("magnet"),"stowed Magnet has 0.01 s left")
	k.belt.tick(0.01)
	t.check(k.belt.ready("magnet") and not k.belt.activate("magnet"),"ready passives wait for a useful trigger")
	_same(k.unload(),24,"19 pieces at $1.30 pay $24 now")
	# The prior ten-piece mixed sale was paid exactly.
	_same(k.carry,700000,"19 pieces leave 70 cents")


func _small_sales() -> void:
	var k := _funded()
	var marks := Marks.new()
	marks.perks.money = 1
	k.bonuses(marks)
	for tier in range(1, 11):
		_buy(k, "tips", tier)
		var rate := 150 + 15 * tier
		var balance := k.cash
		var residue := k.carry
		for i in 103:
			var added := k.deposit_hotel(1, 0) if i % 2 == 0 else k.deposit(1)
			var quote := k.pending()
			if not added or k.unload() != quote:
				t.check(false, "tier %d tiny sale %d expected $%d" % [tier, i, quote])
				return
			if i == 47:
				k = _reopen(k, "tiny sales %d" % tier)
				k.bonuses(marks)
		var expected := residue + 103 * rate * 10000
		_same(k.cash - balance, expected / 1000000, "Tip %d tiny sale dollars with 150%% pay" % tier)
		_same(k.carry, expected % 1000000, "Tip %d saved millionths" % tier)
		_same(k.unload(), 0, "Tip %d no replay" % tier)


func _service() -> void:
	var stock := _funded()
	var paid := 108
	for price: int in [20,25,30,35,50]:
		t.check(stock.buy("motor"),"another stock step before service")
		paid += price
		var partial := _reopen(stock,"eligible stock motor")
		t.check(partial.service_refund()==paid and partial.claim_service(true) and partial.motor_steps==0 \
			and partial.power()==780 and not partial.service_refund(),"service only returns the actual $%d paid"%paid)
	for bad in [-1,1.5,6,true,"1"]:
		var altered := stock.snapshot()
		altered.motor_steps = bad
		t.check(not Kit.new(true).restore(altered),"refuse malformed stock tuning")
	var old := stock.snapshot()
	old.collection = 2
	old.erase("motor_steps")
	old.levels.erase("luck")
	old.levels.motor = 1
	var retained := Kit.new(true)
	t.check(retained.restore(old) and retained.power()==36 and retained.service_refund()==268 \
		and retained.price("motor")==340 and not retained.level("luck"),"old Motor I keeps its output and only its original service credit")
	t.check(retained.grant_free_upgrade("motor") and retained.level("motor")==2 and retained.service_refund()==268,
			"a new prize leaves the imported vacuum and Motor I credit intact")
	var refunds := [0, 108, 428, 768, 1388, 1388]
	for motor in range(-1, 5):
		var k := _funded(motor >= 0)
		if motor>0:
			for n in 5:
				t.check(k.buy("motor"),"buy tuning step %d" % (n+1))
		for rank in range(1, motor + 1):
			_buy(k, "motor", rank)
		t.check(k.deposit(18), "service fixture holds all 18 initial pieces")
		var before := k.cash
		var refund: int = refunds[motor + 1]
		_same(k.service_refund(), refund, "service quote at predecessor %d" % motor)
		t.check(not k.claim_service(false) and k.cash == before and k.count == 18,
				"unfinished hotels give $0 and leave 18 held")
		t.check(k.service_ready(true) and k.claim_service(true), "eligible service at predecessor %d" % motor)
		_same(k.cash - before, refund, "actual service at predecessor %d" % motor)
		_same(k.level("motor"), maxi(3, motor), "service preserves a stronger paid motor")
		_same(k.capacity(), 18, "service leaves 18 storage")
		_same(k.pending(), 18, "service leaves $18 pending")
		k = _reopen(k, "serviced kit")
		t.check(not k.claim_service(true) and k.service_refund() == 0 and k.cash == before + refund,
				"service never repeats after reload, expected extra $0")
		_same(k.unload(), 18, "only a real sale pays the held $18")


func _service_gifts() -> void:
	var k := _funded()
	for price in [20,25]:
		t.check(k.price("motor")==price and k.buy("motor"),"paid tuning before a key")
	for step in range(2,6):
		var card := k.preview_upgrade("motor")
		t.check(card.step==step and k.grant_free_upgrade("motor",card.step)
				and k.step_index("motor")==step+1 and k.service_refund()==153,
				"free motor step %d preserves only the paid vacuum and two tunes" % (step+1))
	k = _reopen(k,"three free tunes and a free Motor I")
	t.check(k.level("motor")==1 and k.motor_steps==5 and k.price("motor")==340
			and k.buy("motor") and k.grant_free_upgrade("motor",7),
			"buy Motor II at retail and win Motor III")
	k = _reopen(k,"paid and gifted motor steps")
	t.check(k.level("motor")==3 and k.service_refund()==493 and k.service_ready(true),
			"only the vacuum, two paid tunes and Motor II qualify for a refund")
	t.check(k.price("motor")==51750 and k.buy("motor"),"pay for the first half of Motor IV")
	var before := k.cash
	t.check(k.claim_service(true) and k.cash==before+493 and k.half("motor") and k.price("motor")==63250,
			"refund keeps the paid first half of Motor IV")
	k = _reopen(k,"refunded with Motor IV partly installed")
	t.check(k.step_index("motor")==9 and k.power()==1115 and k.cash==before+493 and not k.claim_service(true),
			"no replay of the invoice or loss of the first fitting")
	var free := Kit.new(true)
	t.check(not free.grant_free_upgrade("motor") and free.grant_free_upgrade("vacuum"),
			"a prize still needs its prerequisite")
	for bad in [-1,2,1.5,true,"1"]:
		var altered := free.snapshot()
		altered.service_gifts = bad
		t.check(not Kit.new(true).restore(altered),"reject malformed or unowned service gifts")
	for step in 8:
		t.check(free.grant_free_upgrade("motor",step) and free.power()==MOTOR[step+1]
				and free.service_refund()==0,"gift motor step %d" % (step+1))
		free = _reopen(free,"gifted motor step %d" % (step+1))
	t.check(free.level("motor")==3 and not free.service_refund() and not free.service_ready(true)
			and not free.claim_service(true) and free.cash==0,"no empty refund offer for an entirely free Motor III")


func _legacy_limits() -> void:
	# Reach the strongest classic kit through real buys, then test the resulting
	# usable effects. The journey fixture separately handles old file conversion.
	var k := Kit.new()
	k.cash = 1000000
	k.legacy_capacitor = 3
	for id: String in ["vacuum", "motor", "speed", "wide", "tips", "walk", "sprint", "shock"]:
		for i in k.max_level(id):
			if not t.check(k.buy(id), "classic %s %d funded" % [id, i + 1]):
				return
	if not t.check(k.adopt_collection(), "upgrade the fully paid classic machine once"):
		return
	t.check(k.level("find") == 1, "a classic machine without Find gets the free starter")
	k = _reopen(k, "retained performance")
	_same(k.cadence(), 19.0/186, "a classic 60 ms interval is limited to Fast Motor X")
	_same(k.radius(), 3.67, "legacy max brush exceeds draft 2.34 m")
	_same(k.walk_mps(), 4.9, "legacy paid walking speed")
	_same(k.sprint_mps(), 7.5, "legacy paid sprint speed")
	_same(k.cents_per_piece(), 500, "legacy $5 sale rate")
	_same(k.belt.charge_cost(), 8, "legacy capacitor short charge")
	_same(k.belt.max_charge(), 16, "legacy capacitor stores two charges")
	_same(k.belt.shock_multiplier(), 24, "legacy Q IV keeps 24 times intake")
	for id: String in ["speed", "wide", "tips"]:
		_declined(k, id, id + " already exceeds the draft maximum")
	# Retained stats may hide a half. It is then not sold on its own.
	for walk in range(1, 4):
		var part := Kit.new()
		part.cash = 1000000
		for id: String in ["vacuum", "speed", "wide"]:
			part.buy(id)
		for i in walk:
			part.buy("walk")
		part.adopt_collection()
		part.cash = 1000000000
		for id: String in ["speed", "wide", "walk"]:
			while part.price(id) >= 0:
				var before := _worth(part)
				t.check(part.buy(id) and _worth(part)[id] > before[id], "converted save: %s %d is worth its price" % [id, part.level(id)])
				part = _reopen(part, "converted save")
	t.check(k.deposit(5) and k.unload() == 25, "legacy rate pays $25 for five new pieces")
	_buy(k, "pull", 1)
	_same(_productive(k, 100), 5832000, "new +8% applies once over 100 capped 54000-piece pulses")
	_same(k.cadence(), 19.0/186, "buying power keeps the Fast Motor X interval")
