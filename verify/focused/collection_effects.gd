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
var t := Fixture.new("collection-effects")


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	_prices_and_effects()
	_dose_and_timing()
	_interleaved()
	_small_sales()
	_service()
	_legacy_limits()
	t.finish(self)


func _same(actual: float, expected: float, note: String) -> void:
	t.check(absf(actual - expected) < 0.000001,
			"%s expected %.8f, got %.8f" % [note, expected, actual])


func _buy(k: Kit, id: String, rank: int) -> bool:
	var cost: int = Trial.COSTS[id][rank - 1]
	var before := k.cash
	var quote := k.price(id)
	var bought := k.buy(id)
	return t.check(quote == cost and bought and k.cash == before - cost and k.level(id) == rank,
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
	for id: String in ["motor", "pull", "speed", "wide", "reach", "empty", "tips", "shock", "overdrive", "magnet"]:
		_declined(unowned, id, id + " needs vacuum")
	_declined(unowned, "unknown", "unknown item")
	_same(unowned.cadence(), unowned.HAND_SECONDS, "hand spacing in seconds")
	_same(unowned.power(), 1, "hand intake")
	_same(unowned.capacity(), 18, "starting slots")
	var paid := 0
	var purchases := 0
	for id: String in Trial.COSTS:
		var k := _funded(id not in ["vacuum", "bag", "walk", "sprint", "find"], 4 if id in ["pull", "shock"] else 0)
		var tour := Tour.new()
		tour.kit = k
		var top: int = Trial.COSTS[id].size()
		_same(k.max_level(id), top, "%s purchasable ranks" % id)
		for rank in range(1, top + 1):
			var cost: int = Trial.COSTS[id][rank - 1]
			k.cash = cost - 1
			_declined(k, id, "%s %d one dollar short" % [id, rank])
			k.cash = cost
			var before := k.capacity()
			if not _buy(k, id, rank):
				return
			paid += cost
			purchases += 1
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
				"find":
					var offer := Offer.new()
					offer.advance(0.0, k, 1, true)
					offer.advance(20.0, k, 1, true)
					t.check(offer.hint(k, 1).begins_with("F") and k.belt.slot("find").is_empty(),
							note + "paid F prompt for Last 1 uses zero belt slots")
					_same(Scan.DURATION, 8.0, note + "marker seconds")
				"shock":
					_shock(k, rank)
				"overdrive", "magnet":
					_burst(k, id, rank)
		k.cash = 1000000000
		_same(k.price(id), -1, id + " exhausted quote")
		_declined(k, id, id + " above max")
	_same(purchases, 129, "ordinary cash purchases")
	_same(paid, 1027967588, "ordinary gross dollars without service or special fittings")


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
	var expected := (target * 660) / 100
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
	_same(_productive(k, 1), 6, "first 6.60-piece pulse")
	for i in 8:
		k.power()
		k.shock_power()
		k.record_intake(0, false)
		k.record_intake(0, true)
	_same(k.snapshot().pull_remainder, 60, "previews and misses earn zero fractional intake")
	k = _reopen(k, "fractional intake")
	_same(k.power(), 7, "6 plus the banked 0.60 gives 7 on the next pull")
	_same(_productive(k, 4), 27, "five 6.60 pulls total 33 including the first 6")
	_same(k.snapshot().pull_remainder, 0, "zero fractional residue after five pulses")
	_same(k.unload(), 33, "five productive pulses")
	_buy(k, "shock", 1)
	t.check(k.belt.grant_shock() and k.deposit(k.capacity() - 1), "ready Q with one slot free")
	var clipped := mini(k.shock_power(), k.capacity() - k.count)
	t.check(clipped == 1 and k.deposit(clipped) and k.record_intake(clipped, true)
			and k.count == k.capacity() and not k.deposit(1), "one Q fills the last slot, excess rejected")
	_same(k.snapshot().pull_remainder, 0, "Q earns zero ordinary fractions")
	_same(k.belt.charge, 0, "one clipped Q consumes the charge")
	_same(k.unload(), k.capacity(), "exact-full sale")
	_same(k.unload(), 0, "duplicate sale")
	_same(_productive(k, 100), 660, "Pull I buys +60 pieces over 100 stock pulses")
	_same(k.belt.charge, 30, "Q saturates at 30 despite 100 productive pulses")


func _interleaved() -> void:
	var k := _funded(true, 2)
	for id: String in ["tips", "empty", "overdrive", "magnet", "shock"]:
		_buy(k, id, 1)
	t.check(k.deposit_hotel(3, 1) and k.deposit(7), "three hotel and seven ordinary pieces held")
	_same(k.pending(), 11, "Tip I on ten pieces")
	_buy(k, "tips", 2)
	_same(k.pending(), 12, "Tip II reprices only the held ten")
	_same(k.unload(), 12, "Tip II mixed sale")
	t.check(k.belt.activate("overdrive") and k.belt.activate("magnet") and k.belt.grant_shock(),
			"C and X active with one Q ready")
	_buy(k, "overdrive", 2)
	_buy(k, "magnet", 2)
	_buy(k, "tips", 3)
	_same(k.cents_per_piece(), 130, "Tip III while both casts are active")
	_same(k.ordinary_limit(100), 225, "C I and Easy Empty 1.5 times each")
	_same(k.belt.radius_bonus(), 0.60, "X I remains at fired strength after X II")
	_same(k.shock_power(), 72, "Q I ignores C, X and Easy Empty")
	t.check(k.deposit(1) and k.record_intake(1, true), "one accepted Q piece")
	k.tick_transfer(20.0)
	k.record_intake(0, false)
	k.belt.tick(1.25, true, false)
	k = _reopen(k, "C I in use, X I stowed, Easy Empty armed")
	_same(k.belt.slot("overdrive").active_seconds, 2.75, "C active seconds after 1.25")
	_same(k.belt.slot("magnet").active_seconds, 4.0, "X stowed seconds")
	_same(k.transfer_left, 2.0, "Q and misses leave the sale boost armed")
	_same(_productive(k, 1), 13, "6 boosted to 9, then 13 on first ordinary pull")
	k.tick_transfer(2.0)
	_same(k.ordinary_limit(100), 150, "only C I remains after 2 productive seconds")
	k.belt.tick(63.99)
	t.check(k.belt.ready("overdrive") and not k.belt.ready("magnet"), "C ready while X has 0.01 s rest")
	k.belt.tick(0.01)
	t.check(k.belt.activate("overdrive") and k.belt.activate("magnet"), "both tier II casts now available")
	_same(k.ordinary_limit(100), 160, "next C II pays +60 per 100")
	_same(k.belt.radius_bonus(), 0.70, "next X II pays +0.70 m")
	_same(k.unload(), 18, "14 pieces at $1.30 pay $18 now")
	_same(k.carry, 200000, "14 pieces leave $0.20 after payment")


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
	var refunds := [0, 108, 268, 608, 1228, 1228]
	for motor in range(-1, 5):
		var k := _funded(motor >= 0)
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
	k = _reopen(k, "retained performance")
	_same(k.cadence(), 0.060, "legacy 60 ms spacing beats draft max")
	_same(k.radius(), 3.67, "legacy max brush exceeds draft 2.34 m")
	_same(k.walk_mps(), 4.9, "legacy paid walking speed")
	_same(k.sprint_mps(), 7.5, "legacy paid sprint speed")
	_same(k.cents_per_piece(), 500, "legacy $5 sale rate")
	_same(k.belt.charge_cost(), 8, "legacy capacitor short charge")
	_same(k.belt.max_charge(), 16, "legacy capacitor stores two charges")
	_same(k.belt.shock_multiplier(), 24, "legacy Q IV keeps 24 times intake")
	for id: String in ["speed", "wide", "tips"]:
		_declined(k, id, id + " already exceeds the draft maximum")
	t.check(k.deposit(5) and k.unload() == 25, "legacy rate pays $25 for five new pieces")
	_buy(k, "pull", 1)
	_same(_productive(k, 100), 7318080, "new +10% applies once over 100 retained 66528-piece pulses")
	_same(k.cadence(), 0.060, "buying power preserves the retained 60 ms cadence")
