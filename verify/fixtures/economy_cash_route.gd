extends "res://verify/focused/collection_shopper.gd"
## Paper and foil only, using the same shop and return intervals as collection_economy.
## Each stop is a possible shop visit. A visit while carrying paper is not a sale.
const Fixture = preload("res://verify/focused/fixture.gd")
const Foil = Journey.Tour.Foil
const Identity = Journey.Identity

## Compare a partial Works sweep with a full sale. This has no effect on shop eligibility.
const CHECKPOINT := Identity.WORKS_TOTAL * 35 / 100
var _pieces := 0
var _sales := 0
var _paid := 0
var _investment := 0
var _first_buy := ""
var _stock_cents := kit.cents_per_piece()
var _events: Array[Dictionary] = []


func _init(build: String, limits := {}) -> void:
	super(build, limits)
	game.started = true


func simulate(t: Fixture, label: String, works_limit := Identity.WORKS_TOTAL) -> Dictionary:
	var stages: Array[Dictionary] = []
	var minimum := {}
	for room: int in Identity.ORDER + [Journey.WORKS]:
		var size: int = Identity.WORKS_TOTAL if room == Journey.WORKS else Journey.TOTALS[room]
		var stage := stages.size() + 1
		var swept := 0
		advance(room, 0)
		if room == Journey.WORKS:
			# Arming all sites and confirming the low-ammo warning requires no sale.
			minimum = _snapshot(stage, room, size, swept)
		var limit := works_limit if room == Journey.WORKS else size
		while swept < limit:
			var batch := mini(limit - swept, _batch(room, size, swept))
			var failure := _stop(stage, room, size, swept, batch)
			if not failure.is_empty():
				t.check(false, "%s room %d after %d pieces: %s" % [strategy, room, swept, failure])
				return {}
			swept += batch
		if room == Identity.room_for("sunrise"):
			# The cash model assumes all three portraits are placed before departure.
			game.rooms[str(room)] = {"gallery_mask": Journey.Hunt.ALL}
		if room != Journey.WORKS and not game.can_travel(game.next_room()):
			t.check(false, "%s cannot leave %s" % [strategy, game.place_title(room)])
			return {}
		stages.append(_snapshot(stage, room, size, swept))
	if _first_buy != "vacuum":
		t.check(false, "%s must save for the Lobby Vac first" % strategy)
		return {}
	return {"id": strategy, "label": label, "cadence": "Buy the vacuum first. " + _cadence(), "minimum": minimum,
		"stages": stages, "events": _events}


func income_case(t: Fixture, swept: int) -> Dictionary:
	if simulate(t, "", swept).is_empty():
		return {}
	var complete := true
	for id: String in EQUIPMENT:
		if id not in caps and kit.level(id) != kit.max_level(id):
			complete = false
	return {
		"swept": game.valley_swept, "pct": 100.0 * game.valley_swept / Identity.WORKS_TOTAL,
		"luck": caps.luck, "tips": caps.tips, "luck_level": kit.level("luck"), "tips_level": kit.level("tips"),
		"luck_steps": kit.step_index("luck"), "tips_steps": kit.step_index("tips"),
		"caps_reached": kit.progress("luck") == caps.luck and kit.progress("tips") == caps.tips,
		"investment": _investment, "earned": _paid + kit.foil_earned, "spent": spent,
		"balance": kit.cash, "purchases": purchases, "other_complete": complete,
	}


func _cadence() -> String:
	match strategy:
		"bag-only": return "Sell and shop at a full bag or room end."
		"carry": return "Standard stops, but in Works sell only at a full bag or room end."
		"checkpoint": return "As carry, plus a comparison stop at 35% of the Works. No equipment is locked."
	return "Sell and shop after at most one tenth of the room, a full bag or room end."


func _batch(room: int, size: int, swept: int) -> int:
	var count := mini(kit.capacity() - kit.count, size - swept)
	if strategy == "bag-only":
		return count
	var tenth := maxi(1, size / 10)
	if strategy == "checkpoint" and room == Journey.WORKS:
		# Keep the ordinary tenth stops on either side of the extra shop visit.
		count = mini(count, tenth - swept % tenth)
		if swept < CHECKPOINT:
			count = mini(count, CHECKPOINT - swept)
	return mini(count, tenth)


func _stop(stage: int, room: int, size: int, swept: int, batch: int) -> String:
	if batch <= 0 or maxi(_sales, _events.size()) >= 4096:
		return "no progress or excessive trips"
	var wallet := kit.cash
	var luck := kit.level("luck")
	var after := swept + batch
	if room < Identity.HOTEL_COUNT or room == Journey.WORKS:
		var ok := kit.deposit_hotel(batch, room) if room < Identity.HOTEL_COUNT else kit.deposit(batch)
		if not ok:
			return "deposit rejected"
		Foil.pickup(kit, room, after, batch)
	elif not game.tour.collect(batch) or game.tour.removed != after:
		return "hall pickup rejected"
	_pieces += batch
	var foil := kit.cash - wallet
	if foil != Foil.total(room, after, luck) - Foil.total(room, swept, luck):
		return "foil must pay immediately at the pickup rank"
	# Whole hundreds away from the Lobby's tutorial have no random tail.
	if room != Identity.room_for("lobby") and swept % 100 == 0 and batch % 100 == 0 \
			and foil != batch / 100 * luck * Foil.VALUE[room]:
		return "expected one foil find per rank and hundred pieces"

	var sold := 0
	var paid := 0
	var cents := kit.cents_per_piece()
	var carry_bag := room == Journey.WORKS and strategy in ["carry", "checkpoint"]
	if not carry_bag or kit.count == kit.capacity() or after == size:
		sold = kit.count
		var due := kit.carry + sold * cents * (Kit.DOLLAR / 100)
		var quote := kit.pending()
		paid = kit.unload()
		if sold <= 0 or paid != quote or paid != due / Kit.DOLLAR or kit.carry != due % Kit.DOLLAR \
				or kit.count or kit.pending():
			return "sale or fractional change disagrees with the quote"
		_sales += 1
		_paid += paid

	var bought: Array[Dictionary] = []
	if not shop(room, after, false, _receipt.bind(bought)):
		return "shop rejected a quoted purchase"
	if kit.cash < 0 or kit.cash + spent != _paid + kit.foil_earned:
		return "wallet disagrees with sales, foil and spending"
	if kit.count:
		var pending := kit.carry + kit.count * kit.cents_per_piece() * (Kit.DOLLAR / 100)
		if kit.count > kit.capacity() or kit.pending() != pending / Kit.DOLLAR:
			return "held paper exceeds capacity or disagrees with the current sale quote"
	if not caps.is_empty():
		return ""
	var remaining := wallet + foil + paid
	for item: Dictionary in bought:
		if item.cost <= 0 or item.cost > remaining:
			return "ordered purchase exceeds available funds"
		remaining -= item.cost
	if kit.cash != remaining:
		return "receipts disagree with the wallet"
	var event := _snapshot(stage, room, size, after)
	event.merge({"bought": bought, "sold": sold, "paid": paid, "sale_cents": cents, "pickup_luck": luck})
	_events.append(event)
	return ""


func _receipt(id: String, cost: int, bought: Array[Dictionary]) -> void:
	if purchases == 1:
		_first_buy = id
	if not caps.is_empty():
		if id in caps:
			_investment += cost
		return
	# Post-purchase state, including the denominator of the next tier when the last part just closed.
	bought.append({"id": id, "cost": cost, "level": kit.level(id),
		"part_index": kit.part_index(id), "part_count": kit.part_count(id),
		"tunes": kit.motor_steps, "rate": rate(), "capacity": kit.capacity(),
		"cents_per_piece": kit.cents_per_piece()})


func _snapshot(stage: int, room: int, size: int, swept: int) -> Dictionary:
	var levels := {}
	var partials := {}
	var maxed := true
	for id: String in EQUIPMENT:
		levels[id] = kit.level(id)
		if kit.part_index(id):
			partials[id] = [kit.part_index(id), kit.part_count(id)]
		maxed = maxed and levels[id] == kit.max_level(id)
	var base := (_pieces - kit.count) * _stock_cents / 100
	return {
		"id": "works" if room == Journey.WORKS else Identity.key(room),
		"stage": stage, "room": room, "name": game.place_title(room), "size": size,
		"swept": swept, "pct": 100.0 * swept / size, "pieces": _pieces,
		"sales": _sales, "base": base, "tips": _paid - base, "foil": kit.foil_earned,
		"earned": _paid + kit.foil_earned, "spent": spent, "net": kit.cash,
		"purchases": purchases, "levels": levels, "partials": partials,
		"motor": drive(), "tunes": kit.motor_steps, "rate": rate(), "capacity": kit.capacity(),
		"pending": kit.pending(), "held": kit.count, "carry": kit.carry,
		"cents_per_piece": kit.cents_per_piece(), "foil_per_find": Foil.VALUE[room],
		"maxed": maxed,
	}
