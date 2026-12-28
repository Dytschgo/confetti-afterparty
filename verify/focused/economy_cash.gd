extends SceneTree
## Fast Collection cash comparisons. Emit only measured shopping stops in the
## isolated run directory. The report contains no paths, wall times or seeds.
const Fixture = preload("res://verify/focused/fixture.gd")
const Baseline = preload("res://verify/focused/collection_economy.gd")
const Route = preload("res://verify/fixtures/economy_cash_route.gd")
const Journey = Route.Journey
const Kit = Journey.Kit
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const Lobby = preload("res://game/campaign/lobby_show.gd")
const Club = preload("res://game/campaign/club_show.gd")
const BUILDS := {
	"route": "Vacuum, then cheapest",
	"eco": "Tip Jar, Luck, Motor",
	"motor": "Motor, Pull Power, Fast Motor",
	"bank": "Bank for income and Motor",
	"tips-last": "Delay Tip Jar until Works",
	"luck-last": "Delay Luck until Works",
	"bag-only": "Vacuum, then cheapest at full bags",
	"carry": "Vacuum, then cheapest with paper held",
	"gate": "Vacuum, then cheapest at the Motor gate",
}
const OPTIONAL := {
	"reset": Journey.Training.RESET_PRICE,
	"riptide": Journey.Tour.RIPTIDE_PRICE,
	"temper": Journey.Tour.TEMPER_PRICE,
	"tonic": Valley.HELP.tonic,
	"second_try": Valley.HELP.second_try,
}
var t := Fixture.new("economy-cash")
var _measure := Fixture.flag("economy-measure")
var _warnings: Array[String] = []
var _motor_target := 0


func _initialize() -> void:
	_run.call_deferred()


## Only balance expectations are advisory during an explicit tuning run.
## Sales, purchases, sweep limits and wallet reconciliation always use t.check.
func _balance(condition: bool, detail: String) -> void:
	if _measure and not condition:
		_warnings.append("Balance target missed. " + detail)
		print("CASH ", _warnings.back())
	else:
		t.check(condition, detail)


func _run() -> void:
	var start := Time.get_ticks_msec()
	var folder := Fixture.arg("save-dir")
	if not t.check(Fixture.isolated_path(folder) and not FileAccess.file_exists(folder)
			and not DirAccess.dir_exists_absolute(folder), "fresh absolute --save-dir"):
		t.finish(self)
		return
	var tracks := _tracks()
	var budget := 0
	var count := 0
	for track: Dictionary in tracks.values():
		budget += track.cost
		count += track.purchases
	var schedule := _installments(tracks)
	if t.failures:
		t.finish(self)
		return
	_balance(budget == Baseline.BUDGET and count == Baseline.PURCHASES,
		"Expected $%d for %d purchases. Current shop costs $%d for %d."
		% [Baseline.BUDGET, Baseline.PURCHASES, budget, count])
	var routes := {}
	var incomplete: Array[String] = []
	for id: String in BUILDS:
		var player := Route.new(id)
		player.motor_target = _motor_target
		var route := player.simulate(t, BUILDS[id])
		if route.is_empty():
			t.finish(self)
			return
		var last: Dictionary = route.stages.back()
		t.check(last.maxed == (player.spent == budget) and last.maxed == (player.purchases == count),
			id + " completion matches the live tier prices, halves and tuning parts")
		_check_route(player, route, schedule)
		if not last.maxed:
			incomplete.append("%s (%d/%d)" % [id, last.purchases, count])
		routes[id] = route
	if not incomplete.is_empty():
		_balance(false, "Equipment remains unfinished after the full Works sale for %s." % ", ".join(incomplete))
	if not t.failures:
		_check_strategies(routes)
	if t.failures:
		t.finish(self)
		return
	var grid := _income_grid(routes, tracks, schedule)
	if not t.failures:
		var excluded := _excluded()
		var report := {"schema_version": 1, "currency": "cash", "equipment_cost": budget,
			"equipment_purchases": count, "tracks": tracks.values(), "optional_costs": OPTIONAL,
			"excluded": excluded, "assumptions": _assumptions(excluded), "routes": routes.values(),
			"income_grid": grid}
		if not incomplete.is_empty():
			report.installments = schedule
		if routes.route.minimum.next_motor_gate.get("room") != Journey.WORKS:
			report.works_motor_target = _motor_target
		if not _warnings.is_empty():
			report.warnings = _warnings
		_write(folder, report)
		print("CASH %d routes, %d income cases and report in %d ms after startup" % [
			routes.size(), grid.size(), Time.get_ticks_msec() - start])
	t.finish(self)


func _income_grid(routes: Dictionary, tracks: Dictionary, schedule: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var other_cost := 0
	var other_parts := 0
	for id: String in tracks:
		if id not in ["luck", "tips"]:
			other_cost += tracks[id].cost
			other_parts += tracks[id].purchases
		elif tracks[id].tiers != tracks[id].purchases:
			t.check(false, "income caps require whole Luck and Tip Jar tiers, cannot represent split " + id)
			return []
	# Sell at the real gate, even when buying the last item now takes longer.
	# A separate uncapped sale keeps both the carry and full-route cadence intact.
	var sold := Route.new("route").simulate(t, "Gate cash-out", _motor_target)
	if sold.is_empty():
		return []
	var held := _gate_visit(routes.gate)
	var settled: Dictionary = sold.stages.back()
	_balance(settled.earned == held.earned + held.pending and settled.spent == held.spent
		and settled.purchases == held.purchases and settled.net == held.net + held.pending,
		"Selling at the Motor gate should leave the same purchases and settle all pending paper.")
	for stop: Dictionary in [settled, routes.route.stages.back()]:
		var candidates: Array[Dictionary] = []
		var minimum := Kit.LIMIT
		for luck in tracks.luck.tiers + 1:
			for tips in tracks.tips.tiers + 1:
				var player := Route.new("route", {"luck": luck, "tips": tips})
				var row := player.income_case(t, stop.swept)
				if row.is_empty():
					return []
				var investment := 0
				for id in ["luck", "tips"]:
					for level in player.kit.level(id):
						investment += schedule[id][level]
				if row.swept != stop.swept or player.kit.count or row.luck_level > luck or row.tips_level > tips \
						or row.investment != investment or row.balance + row.spent != row.earned \
						or row.other_complete != (row.spent - row.investment == other_cost) \
						or row.other_complete != (row.purchases - row.luck_level - row.tips_level == other_parts):
					t.check(false, "unsettled or invalid income case " + str(row))
					return []
				row.aids_affordable = row.balance >= OPTIONAL.tonic + OPTIONAL.second_try
				row.best = false
				if row.caps_reached and row.other_complete and row.aids_affordable:
					candidates.append(row)
					minimum = mini(minimum, row.investment)
				rows.append(row)
		for row: Dictionary in candidates:
			row.best = row.investment == minimum
		_balance(not candidates.is_empty(), "Gear and both aids should be affordable after selling at %s%%." % stop.pct)
		var full: Dictionary = rows.back()
		_balance(full.caps_reached, "Unrestricted shopping should reach both income caps by %s%%." % stop.pct)
		t.check(not stop.pending and full.earned == stop.earned and full.spent == stop.spent
			and full.balance == stop.net and full.purchases == stop.purchases,
			"unrestricted income reproduces the settled reference at %s%%" % stop.pct)
	return rows


func _tracks() -> Dictionary:
	var kit := Kit.new(true)
	var tracks := {}
	for id: String in Kit.Trial.EQUIPMENT:
		var cost := 0
		var count := 0
		for level in kit.max_level(id):
			cost += kit.costs()[id][level]
			count += 1 + int(Kit.Trial.splits(id, level))
		if id == "motor":
			for tune: int in Kit.Trial.TUNE_COST:
				cost += tune
				count += 1
		tracks[id] = {"id": id, "label": Kit.LABELS[id], "tiers": kit.max_level(id),
			"purchases": count, "cost": cost}
	return tracks


## Catalog only. Never grant a shopper these funds or fill in missing receipts.
## Ask Journey about the final gate even if no shopper can afford the preceding part.
func _installments(tracks: Dictionary) -> Dictionary:
	var catalog := Journey.new()
	catalog.collection = true
	catalog.kit = Kit.new(true)
	var kit := catalog.kit
	var schedule := {}
	for id: String in tracks:
		var prices: Array[int] = []
		var total := 0
		for part in tracks[id].purchases:
			if id == "motor" and part == tracks[id].purchases - 1:
				var gate := catalog.drive_gate()
				_motor_target = gate.get("target", 0)
				if not t.check(gate.get("room") == Journey.WORKS and _motor_target > 0
						and _motor_target < Journey.Identity.WORKS_TOTAL,
						"cash grid requires a final Motor gate inside the Works sweep"):
					return {}
			var price := kit.price(id)
			kit.cash = price
			if price <= 0 or not kit.buy(id) or kit.cash != 0:
				t.check(false, "invalid %s quote or debit on installment %d" % [id, part + 1])
				return {}
			total += price
			prices.append(price)
		if not t.check(total == tracks[id].cost and kit.level(id) == tracks[id].tiers and kit.price(id) < 0,
				id + " installments match the complete tier cost"):
			return {}
		schedule[id] = prices
	return schedule


func _check_route(player: Route, route: Dictionary, schedule: Dictionary) -> void:
	var last: Dictionary = route.stages.back()
	var entry: Dictionary = route.minimum
	var name: String = route.id
	t.check(player.game.can_enter_factory() and entry.swept == 0 and not entry.maxed
		and entry.net == route.stages[-2].net and entry.pieces == route.stages[-2].pieces,
		name + " reaches Works without counting an optional Works sweep")
	var counts := {}
	for event: Dictionary in route.events:
		for item: Dictionary in event.bought:
			var part: int = counts.get(item.id, 0)
			if part >= schedule[item.id].size() or item.cost != schedule[item.id][part]:
				t.check(false, "%s paid an incorrect %s installment" % [name, item.id])
				return
			counts[item.id] = part + 1
	if player.final_room >= 0:
		t.check(player.final_room == Journey.WORKS and player.final_at >= _motor_target,
			name + " respects the final Motor gate")
	for id: String in schedule:
		var parts: int = counts.get(id, 0)
		var complete: bool = parts == schedule[id].size()
		var next: int = -1 if complete else schedule[id][parts]
		t.check(player.kit.price(id) == next and (player.kit.level(id) == player.kit.max_level(id)) == complete,
			"%s receipts match the installed %s parts and next quote" % [name, id])
	var extras := 0
	for price: int in OPTIONAL.values():
		extras += price
	t.check(last.swept == last.size and not last.held and not last.pending, name + " sells the full Works sweep")
	if last.maxed:
		_balance(last.net >= extras, name + " should also cover optional fittings, both aids and one reset.")
	var copy := Kit.new(true)
	t.check(copy.restore(player.kit.snapshot()) and copy.cash == last.net and copy.carry == last.carry,
		name + " preserves the wallet and fractional change on reload")


func _first_max(route: Dictionary) -> Dictionary:
	for event: Dictionary in route.events:
		if event.maxed:
			return event
	return {}


func _gate_visit(route: Dictionary) -> Dictionary:
	for event: Dictionary in route.events:
		if event.room == Journey.WORKS and event.swept == _motor_target:
			return event
	return {}


func _check_strategies(routes: Dictionary) -> void:
	var normal: Dictionary = routes.route.minimum
	var gate := _gate_visit(routes.gate)
	if not t.check(not gate.is_empty(), "extra Works stop at the actual final Motor gate"):
		return
	if normal.next_motor_gate.get("room") == Journey.WORKS:
		t.check(normal.next_motor_gate.target == _motor_target, "Works entry agrees with the final Motor gate")
	else:
		_balance(false, "The final Motor offer was unavailable at Works entry. The shop gate is %d pieces." % _motor_target)
	var ordinary := _first_max(routes.route)
	var carry := _first_max(routes.carry)
	_balance(gate.maxed and gate.held == _motor_target and gate.pending > 0 and not gate.paid and gate.net >= 0,
		"The extra shop visit should finish all gear at the Motor gate without selling the bag.")
	if not ordinary.is_empty() and not carry.is_empty():
		_balance(ordinary.swept > _motor_target and ordinary.swept - _motor_target <= ordinary.size / 10
			and carry.swept == ordinary.swept and carry.pending > 0
			and carry.net + carry.pending == ordinary.net and ordinary.swept < ordinary.size,
			"Ordinary and carry routes should finish together at the first stop past the gate.")
	_balance(routes.bank.minimum.earned > routes.eco.minimum.earned and routes.eco.minimum.earned > normal.earned
		and normal.earned > routes.motor.minimum.earned and routes.bank.minimum.purchases < normal.purchases,
		"Banking and early income should beat cheapest, which should beat Motor first at Works entry.")
	for id in ["tips", "luck"]:
		var delayed: Dictionary = routes[id + "-last"]
		var finish := _first_max(delayed)
		t.check(not delayed.minimum.levels[id], id + " deferred until Works")
		if not ordinary.is_empty() and not finish.is_empty():
			_balance(delayed.minimum.earned < normal.earned and finish.swept > ordinary.swept,
				"Delaying %s should reduce entry income and postpone completion." % id)
	var bag := _first_max(routes["bag-only"])
	if not ordinary.is_empty() and not bag.is_empty():
		_balance(routes["bag-only"].minimum.sales < normal.sales and bag.swept > ordinary.swept,
			"Waiting for full bags should trade fewer sales for later completion.")
	var orbit := Journey.Identity.position(Journey.Activities.ORBIT)
	var reference: Dictionary = routes.route.stages[orbit]
	_balance(routes.eco.stages[orbit].levels.tips > reference.levels.tips
		and routes.motor.stages[orbit].rate > reference.rate and reference.rate > routes.bank.stages[orbit].rate,
		"Income first should have more Tip Jar and Motor first higher sustained pull through Orbital.")


func _excluded() -> Dictionary:
	# These amounts describe omitted sources. Crediting them at the end would
	# miss changes to the earlier purchase order, bag size and income ranks.
	var hotel := Journey.Ledger.new()
	hotel.setup(Journey.Identity.FIRST_SEED, "")
	var clears := 0
	for room in Journey.Identity.HOTEL_COUNT:
		hotel.room = room
		hotel.fields[room].left = 0
		clears += hotel.reward_clear()
	var prizes := 0
	for room: int in Journey.Activities.DIRECT + Journey.Activities.PARTS.keys():
		prizes += Journey.Tour.Foil.prize(room) * Journey.Activities.count_done(Journey.Activities.ALL)
	return {"hotel_clears": clears, "hotel_finds": Lobby.TIP * Lobby.FINDS.size() + Club.TIP,
		"skate_slots": Kit.Bags.wall_slots({"skate": true}), "skate_speed_pct": Kit.SKATE_PERCENT,
		"first_win_envelopes": prizes}


func _assumptions(x: Dictionary) -> Array:
	var stock := Kit.new(true)
	var vacuum := stock.price("vacuum")
	var bag := stock.price("bag")
	var opening := "All routes and grid runs save for the $%d Lobby Vac first." % vacuum
	if stock.requires_vacuum("bag"):
		opening += " The $%d bag requires a vacuum." % bag
	elif bag < vacuum:
		opening += " The shop allows the $%d bag earlier." % bag
	else:
		opening += " The $%d bag does not require a vacuum." % bag
	return [
		"Paper sales and immediate foil only. Purchase timing and margins apply to this model.",
		opening,
		"The grid buys the vacuum first, then the cheapest affordable upgrades within the Luck and Tip Jar caps. "
			+ "Each endpoint sells the entire bag. "
			+ "Best minimizes actual income spending among attained pairs with all other equipment and cash for both aids.",
		"Full venue clears with Sunrise portraits placed. Minimum arms all Works sites and confirms the warning "
			+ "with zero Works pickups. Full sells all Works paper before the fight.",
		("Excludes $%d in hotel clears and finds, the demo, free service and the skate (+%d slots, +%d%% foot speed). "
			+ "Earlier earnings and capacity can change purchase order.")
			% [x.hotel_clears + x.hotel_finds, x.skate_slots, x.skate_speed_pct],
		"Excludes replays, inherited perks, collections, boosts and up to $%d in first-win envelopes. " % x.first_win_envelopes
			+ "Lighthouse pays on first finish even if the SP requires a later win.",
		"No optional spending. Riptide needs a compatible head, Big Sweep and pumps. Legacy Temper needs seals "
			+ "and mastered Shockwave. Foundry arcade completion fits it free. Reset requires spent SP beyond Find.",
		"Cash is cumulative in whole dollars. Carry is millionths of a dollar. Pending is unsold. "
			+ "Rate is nominal pieces per second without travel, unload time or skills.",
	]


func _write(folder: String, report: Dictionary) -> void:
	if not t.check(DirAccess.make_dir_recursive_absolute(folder) == OK, "create isolated report directory"):
		return
	var path := folder.path_join("economy_cash.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not t.check(file != null, "open economy_cash.json"):
		return
	var data := JSON.stringify(report) + "\n"
	file.store_string(data)
	file.close()
	t.check(FileAccess.get_file_as_string(path) == data, "write the complete cash report")
