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
	"low": "Skip Tip Jar and Luck",
	"bag-only": "Vacuum, then cheapest at full bags",
	"carry": "Vacuum, then cheapest with paper held",
	"checkpoint": "Hold paper with an extra Works stop at 35%",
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
	for id: String in BUILDS:
		var player := Route.new(id)
		var route := player.simulate(t, BUILDS[id])
		if route.is_empty():
			t.finish(self)
			return
		var last: Dictionary = route.stages.back()
		t.check(last.maxed == (player.spent == budget) and last.maxed == (player.purchases == count),
			id + " completion agrees with both the price and number of installments")
		_check_route(player, route, schedule)
		routes[id] = route
	if not t.failures:
		_check_strategies(routes)
	if t.failures:
		t.finish(self)
		return
	var grid := _income_grid(routes, tracks, schedule)
	if not t.failures:
		var excluded := _excluded()
		var report := {"schema_version": 2, "currency": "cash", "equipment_cost": budget,
			"equipment_purchases": count, "tracks": tracks.values(), "optional_costs": OPTIONAL,
			"excluded": excluded, "assumptions": _assumptions(excluded), "routes": routes.values(),
			"income_grid": grid, "installments": schedule, "works_checkpoint": Route.CHECKPOINT}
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
	# Compare selling and carrying at the same voluntary stop. Selling may pay
	# for another part, so compare gross income rather than the two baskets.
	var sold := Route.new("route").simulate(t, "Checkpoint cash-out", Route.CHECKPOINT)
	if sold.is_empty():
		return []
	var held := _checkpoint_visit(routes.checkpoint)
	var settled: Dictionary = sold.stages.back()
	_balance(settled.earned == held.earned + held.pending and settled.purchases == 190 and held.purchases == 189,
		"Selling at 35% should fund a bag installment from the pending paper.")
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
					for step in player.kit.step_index(id):
						investment += schedule[id][step]
				if row.swept != stop.swept or player.kit.count or player.kit.progress("luck") > luck \
						or player.kit.progress("tips") > tips \
						or row.investment != investment or row.balance + row.spent != row.earned \
						or row.other_complete != (row.spent - row.investment == other_cost) \
						or row.other_complete != (row.purchases - row.luck_steps - row.tips_steps == other_parts):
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
		if stop.swept == Route.CHECKPOINT:
			_balance(candidates.is_empty(), "No income pair should cover all other gear and both aids at 35%.")
		else:
			_balance(candidates.size() == 3 and minimum == 27977605,
				"Three income pairs should fund gear and both aids, starting at $27,977,605.")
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
		var parts: Array[int] = []
		for level in kit.max_level(id):
			cost += kit.costs()[id][level]
			parts.append(Kit.Trial.parts(id, level))
			count += parts.back()
		if id == "motor":
			for tune: int in Kit.Trial.TUNE_COST:
				cost += tune
				count += 1
		tracks[id] = {"id": id, "label": Kit.LABELS[id], "tiers": kit.max_level(id),
			"purchases": count, "cost": cost, "parts": parts}
	return tracks


## Catalog only. Never grant a shopper these funds or fill in missing receipts.
func _installments(tracks: Dictionary) -> Dictionary:
	var kit := Kit.new(true)
	var schedule := {}
	for id: String in tracks:
		var prices: Array[int] = []
		var total := 0
		for part in tracks[id].purchases:
			var price := kit.price(id)
			kit.cash = price
			if price <= 0 or kit.step_index(id) != part or not kit.buy(id) or kit.cash != 0:
				t.check(false, "invalid %s quote or debit on installment %d" % [id, part + 1])
				return {}
			total += price
			prices.append(price)
		if not t.check(total == tracks[id].cost and kit.level(id) == tracks[id].tiers and kit.price(id) < 0
				and kit.step_index(id) == kit.step_count(id) and kit.step_count(id) == prices.size(),
				id + " installments match the complete tier cost"):
			return {}
		schedule[id] = prices
	return schedule


func _check_route(player: Route, route: Dictionary, schedule: Dictionary) -> void:
	var last: Dictionary = route.stages.back()
	var entry: Dictionary = route.minimum
	var name: String = route.id
	var expected: Dictionary = Baseline.OUTCOMES[name]
	t.check(player.game.can_enter_factory() and entry.swept == 0 and not entry.maxed
		and entry.net == route.stages[-2].net and entry.pieces == route.stages[-2].pieces,
		name + " reaches Works without counting an optional Works sweep")
	_balance(entry.purchases == expected.entry and entry.earned == expected.gross
		and last.purchases == expected.paid and last.net == expected.cash and last.motor == expected.motor,
		"%s expected %d purchases and $%d earned on entry, %d purchases and $%d left after the full sale."
		% [name, expected.entry, expected.gross, expected.paid, expected.cash])
	var counts := {}
	for event: Dictionary in route.events:
		for item: Dictionary in event.bought:
			var part: int = counts.get(item.id, 0)
			if part >= schedule[item.id].size() or item.cost != schedule[item.id][part]:
				t.check(false, "%s paid an incorrect %s installment" % [name, item.id])
				return
			counts[item.id] = part + 1
	var copy := Kit.new(true)
	if not t.check(copy.restore(player.kit.snapshot()) and copy.cash == last.net and copy.carry == last.carry,
			name + " preserves the wallet and fractional change on reload"):
		return
	var finish := _first_max(route)
	t.check(last.maxed == (not finish.is_empty()) and (player.final_room >= 0) == (last.motor == player.kit.max_level("motor")),
		name + " records only actual final purchases")
	_balance(finish.get("pct", 0) == expected.finish, name + " matches the expected Works completion point")
	for id: String in schedule:
		var parts: int = counts.get(id, 0)
		var complete: bool = parts == schedule[id].size()
		var next: int = -1 if complete else schedule[id][parts]
		t.check(player.kit.price(id) == next and (player.kit.level(id) == player.kit.max_level(id)) == complete
			and copy.price(id) == next and copy.step_index(id) == parts
			and copy.progress(id) == player.kit.progress(id),
			"%s receipts match the installed %s parts and next quote" % [name, id])
	var extras := 0
	for price: int in OPTIONAL.values():
		extras += price
	t.check(last.swept == last.size and not last.held and not last.pending, name + " sells the full Works sweep")
	if last.maxed:
		_balance(last.net >= extras, name + " should also cover optional fittings, both aids and one reset.")


func _first_max(route: Dictionary) -> Dictionary:
	for event: Dictionary in route.events:
		if event.maxed:
			return event
	return {}


func _checkpoint_visit(route: Dictionary) -> Dictionary:
	for event: Dictionary in route.events:
		if event.room == Journey.WORKS and event.swept == Route.CHECKPOINT:
			return event
	return {}


func _check_strategies(routes: Dictionary) -> void:
	var normal: Dictionary = routes.route.minimum
	var held := _checkpoint_visit(routes.checkpoint)
	if not t.check(not held.is_empty(), "extra Works stop at the voluntary 35% checkpoint"):
		return
	var ordinary := _first_max(routes.route)
	var carry := _first_max(routes.carry)
	_balance(not held.maxed and held.held == Route.CHECKPOINT and held.pending == 70000000
		and not held.paid and held.net == 19600435,
		"Paper held at 35% should be quoted separately from spendable cash.")
	if not ordinary.is_empty() and not carry.is_empty():
		_balance(carry.swept > ordinary.swept and carry.net == routes.route.stages.back().net
			and carry.net == routes.checkpoint.stages.back().net,
			"Holding paper should delay the final purchase without changing the final balance.")
	_balance(routes.bank.minimum.earned > routes.eco.minimum.earned and routes.eco.minimum.earned > normal.earned
		and normal.earned > routes.motor.minimum.earned and routes.bank.minimum.purchases < normal.purchases,
		"Banking and early income should beat cheapest, which should beat Motor first at Works entry.")
	for id in ["tips", "luck"]:
		var delayed: Dictionary = routes[id + "-last"]
		t.check(not delayed.minimum.levels[id] and not delayed.minimum.partials.has(id), id + " deferred until Works")
		_balance(delayed.minimum.earned < normal.earned and _first_max(delayed).is_empty(),
			"Delaying %s should reduce entry income and leave some gear unfinished." % id)
	var low: Dictionary = routes.low.stages.back()
	t.check(not low.tips and not low.foil and not low.levels.tips and not low.levels.luck
		and not low.partials.has("tips") and low.earned == low.base, "skipping both income tracks pays only base cash")
	var bag := _first_max(routes["bag-only"])
	if not ordinary.is_empty() and not bag.is_empty():
		_balance(routes["bag-only"].minimum.sales < normal.sales and bag.swept > ordinary.swept,
			"Waiting for full bags should trade fewer sales for later completion.")
	var orbit := Journey.Identity.position(Journey.Activities.ORBIT)
	var reference: Dictionary = routes.route.stages[orbit]
	var neon := Journey.Identity.position(Journey.Identity.room_for("neon"))
	_balance(routes.eco.stages[neon].cents_per_piece > routes.route.stages[neon].cents_per_piece
		and routes.motor.stages[orbit].rate > reference.rate and reference.rate > routes.bank.stages[orbit].rate,
		"Income first should pay more in Neon and Motor first pull faster through Orbital.")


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
		"The 35% Works stop is a comparison point only. Equipment is available wherever the cash and vacuum requirements are met.",
		"The grid buys the vacuum first, then the cheapest affordable upgrades within the Luck and Tip Jar caps. "
			+ "Caps count full tiers. Half a Tip Jar tier pays another five cents per piece. Each endpoint sells the entire bag. "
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
