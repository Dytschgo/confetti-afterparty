extends SceneTree
## New Game to the open Ballroom door. The pilot reads live targets for aim
## and pathfinding, never writes gameplay state. Use a new absolute --save-dir
## followed by --collection-06 for the live campaign, or alone for classic.
## Headless mouse look follows the real _input path. Buttons use Tab + Enter.
const Hotel = preload("res://verify/focused/hotel_complete.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const Metal = preload("res://ui/ui_theme.gd")


class Pilot extends "res://verify/driver.gd":
	var paid := {}
	var direct_sales := 0
	var tips := 0
	var clears := 0
	var refund := 0
	var awards := []

	# The walkthrough device ID bypasses keyboard-only UI actions such as
	# ui_accept. Keep the default device for real Tab and Enter handling.
	func inject(event: InputEventFromWindow) -> void:
		if event is InputEventKey:
			Input.parse_input_event(event)
		else:
			super.inject(event)

	func choose(panel: Node, id: String) -> bool:
		var button := panel.find_child(id, true, false) as Button
		if not expect(button != null and button.is_visible_in_tree() and not button.disabled, "active " + id):
			return false
		for step in 20:
			if get_viewport().gui_get_focus_owner() == button:
				await tap(KEY_ENTER)
				return true
			await tap(KEY_TAB)
		return expect(false, "keyboard focus never reached " + id)

	func click_button(id: String) -> bool:
		return await choose(game.ui, id)

	func station() -> bool:
		# The Collection club counter faces east, the classic one north.
		return game.near_station() or await walk(game.venue.station_approach(1.31), 0.25)

	func service_offered() -> bool:
		var row := game.pages.shop.find_child("Buy_service", true, false) as Button
		return row != null and row.is_visible_in_tree() and not row.disabled

	func shop_balances() -> bool:
		var j = game.journey
		var cash := game.pages.shop.find_child("ShopCash", true, false) as Label
		var sp := game.pages.shop.find_child("SkillPoints", true, false) as Button
		return expect(cash != null and cash.is_visible_in_tree() and cash.text == Metal.money(j.kit.cash)
				and (not j.collection or (sp != null and sp.is_visible_in_tree() and sp.text == "%d SP" % j.skill_points())),
				"Supplies shows the actual wallet and available points")

	func buy(id: String) -> bool:
		if not expect(await station(), "reach station before buying " + id):
			return false
		await tap(KEY_B)
		if not expect(game.mode == "shop" and game.pages.mode == "shop", "B opens station shop"):
			return false
		var shop = game.pages.shop
		var item: String = Ledger.Supplies.HOTEL.get(id, id)
		if not expect(service_offered() == (item == "service"), "service available only after both clears"):
			return false
		if item == "wide":
			if not await choose(shop, "SkillTreeTab" if game.journey.collection else "AbilitiesTab"):
				return false
			if not expect(not shop.find_child("Buy_wide", true, false).is_visible_in_tree(), "skills hide supplies"):
				return false
			if game.journey.collection:
				await tap(KEY_ESCAPE)
			elif not await choose(shop, "SuppliesTab"):
				return false
		var row := shop.find_child("Buy_" + item, true, false) as Button
		var price := "Free" if item == "service" else Metal.money(game.journey.kit.price(item))
		if not expect(row != null and row.get_node("Price").text == price, item + " displays " + price):
			return false
		return shop_balances() and await choose(shop, row.name) and shop_balances()

	func award(reason: String, amount: int, balance: int) -> void:
		var sheet: Dictionary = game.journey.skill_rewards()
		print("HOTEL_SP ", JSON.stringify({"reason": reason, "amount": amount, "balance": balance,
				"stages": sheet.stages, "sets": sheet.sets}))
		awards.append([reason, amount, balance, sheet.stages, sheet.sets])

	func balance(at: String, stages: int, sets: int, points: int, serviced := false) -> bool:
		var j = game.journey
		var kit = j.kit
		var paper: int = j.clocks[0].cash_paid + j.clocks[1].cash_paid + direct_sales
		var earned := paper + tips + clears
		var spent: int = paid.get("vacuum", 0) + paid.get("wide", 0)
		var fitted := {}
		for id: String in kit.levels:
			if kit.level(id):
				fitted[id] = kit.level(id)
		var expected := {} if at == "new_game" else {"vacuum": 1, "wide": 1}
		var items := {} if j.current == 0 else {"skate": true, "remote": true}
		if serviced:
			expected.motor = 3
		var evidence := {"at": at, "paper": paper, "tips": tips, "clears": clears, "earned": earned,
				"paid": paid, "spent": spent, "refund": refund, "cash": kit.cash, "gear": fitted, "items": kit.items}
		if j.collection:
			var sheet: Dictionary = j.skill_rewards()
			sheet.available = j.skill_points()
			evidence.sp = sheet
			print("HOTEL_ECONOMY ", JSON.stringify(evidence))
			if not expect(sheet.start == 2 and sheet.stages == stages and sheet.sets == sets
					and sheet.games == 0 and sheet.legacy == 0 and sheet.spent == 0
					and sheet.earned == points and sheet.available == points, at + " skill point sheet"):
				return false
		# This run never buys Tip Jar or Luck and carries no fractional change.
		return expect(kit.cash == earned - spent + refund and paper == j.milestone.lifetime
				and j.clocks[0].cash_paid + direct_sales == j.clocks[0].removed and j.clocks[1].cash_paid == j.clocks[1].removed
				and kit.count == 0 and kit.pending() == 0 and kit.carry == 0 and kit.foil_earned == 0
				and fitted == expected and kit.items == items and kit.halves.is_empty() and kit.motor_steps == 0
				and kit.serviced == serviced and kit.service_ready(j.hotel_clean()) == (at == "before_service"),
				at + " settled wallet and equipment " + JSON.stringify(evidence))

	func report_at_door(destination: int) -> bool:
		var j = game.journey
		var door = game.venue.doors.forward
		if not expect(await walk(door.approach(), 0.15), "walk to " + j.title(destination)):
			return false
		look_toward(door.global_position + Vector3.UP * 1.6)
		await ticks(2)
		if not expect(door.unlocked and game.near_door() and door.destination == j.title(destination),
				"aim at unlocked door to " + j.title(destination)):
			return false
		await tap(KEY_E)
		if not expect(game.mode == "door" and game.pages.mode == "door" and game.pages.target == destination,
				"E opens destination report"):
			return false
		var menus = game.pages.menus
		var next := menus.get_button("TravelButton") as Button
		var heading := menus.find_child("PageHeading", true, false) as Label
		var graph := menus.find_child("PaceGraph", true, false) as Control
		var pace = j.pace()
		print("CONNECTED ", door.destination, " door after ", pace.removed, " pieces, $", j.kit.cash)
		return expect(menus.page == "door" and next != null and next.is_visible_in_tree() and not next.disabled
				and heading != null and heading.is_visible_in_tree() and heading.text == "On to " + door.destination
				and next.text == "Continue" and game.pages.target == destination
				and graph != null and graph.is_visible_in_tree()
				and pace.baseline == 0 and pace.seconds > 0 and pace.removed == j.TOTALS[destination-1]
				and not game.dirty and game.campaign_error.is_empty() and j.current == destination-1, "complete measured report before travel")


static func run_hotel(h: Pilot) -> bool:
	var j = h.game.journey
	if j.collection:
		j.skill_points_earned.connect(h.award)
	if not await h.select_campaign(false) or not h.balance("new_game", 0, 0, 2):
		return false
	if not await Hotel.run_lobby(h) or not await h.report_at_door(1) or not h.balance("lobby_exit", 2, 0, 4):
		return false
	# Signal reason, gain and balance, then stages and sets on the live sheet.
	var expected := [[j.title(0) + " cleared", 2, 4, 2, 0]]
	if j.collection and not h.expect(h.awards == expected, "only the Lobby clear paid SP: " + str(h.awards)):
		return false
	var lobby_cash: int = j.kit.cash
	if not await h.choose(h.game.pages.menus, "TravelButton"):
		return false
	if not h.expect(j.current == 1 and j.kit.level("wide") == 1 and j.kit.cash == lobby_cash, "carry Big Sweep and lobby cash"):
		return false
	if not await Hotel.run_club(h):
		return false
	if not h.expect(h.game.mode == "play" and j.hotel_clean() and j.hotel.ending and j.hotel.relic
			and j.hotel.remote and j.hotel.fan and h.marks.has("hotel_last_sweep")
			and j.kit.service_refund() == h.paid.vacuum, "two discoveries, last 37 and only the paid vacuum refundable"):
		return false
	expected.append([j.title(1) + " collection complete", 2, 6, 2, 2])
	expected.append([j.title(1) + " cleared", 2, 8, 4, 2])
	if j.collection and not h.expect(h.awards == expected, "set before clear, one receipt each: " + str(h.awards)):
		return false
	if j.collection:
		# Service is optional. The Ballroom report must already be accessible.
		if not await h.report_at_door(2):
			return false
		await h.tap(KEY_ESCAPE)
	if not h.balance("before_service", 4, 2, 8):
		return false
	var before: int = j.kit.cash
	if not await h.buy("service"):
		return false
	h.refund = j.kit.cash - before
	await h.tap(KEY_ESCAPE)
	if not h.expect(h.game.mode == "play" and h.refund == h.paid.vacuum and j.kit.service_refund() == 0,
			"free service refunds the paid vacuum exactly once"):
		return false
	return await h.report_at_door(2) and h.balance("after_hours_exit", 4, 2, 8, true) \
			and h.expect(not j.collection or h.awards == expected, "no SP on service or opening a door")


func _resume(h: Pilot) -> bool:
	# The report has committed the door checkpoint. Read it back through
	# Main and Continue without passing it the previous journey.
	var previous = h.game.journey
	var receipts := h.awards.duplicate()
	if not h.expect(not has_meta("journey_session") and reload_current_scene() == OK, "reopen from disk"):
		return false
	await scene_changed
	h.game = current_scene
	await h.frames(3)
	var j = h.game.journey
	j.skill_points_earned.connect(h.award)
	if not await h.select_campaign(true):
		return false
	if not h.expect(j != previous and j.collection and j.current == 1 and j.warning.is_empty()
			and j.records.generation == previous.records.generation and j.hotel_clean()
			and j.kit.items == previous.kit.items and j.kit.service_refund() == 0,
			"resume the paid hotel, both discoveries and the used service"):
		return false
	await h.tap(KEY_B)
	if not h.expect(h.game.mode == "shop" and not h.service_offered(), "no second service offered") or not h.shop_balances():
		return false
	await h.tap(KEY_ESCAPE)
	return await h.report_at_door(2) and h.balance("resume", 4, 2, 8, true) \
			and h.expect(h.awards == receipts, "Continue and reopening the report emit no repeat awards")


func _initialize() -> void:
	rehearse.call_deferred()


func rehearse() -> void:
	var dir := Fixture.arg("save-dir")
	var args := OS.get_cmdline_user_args()
	var collection := args == PackedStringArray(["--save-dir=" + dir, "--collection-06"])
	if (not collection and args != PackedStringArray(["--save-dir=" + dir])) \
			or not dir.is_absolute_path() or DirAccess.dir_exists_absolute(dir) or FileAccess.file_exists(dir) \
			or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	Engine.time_scale = 3.0
	Input.use_accumulated_input = false
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var h := Pilot.new()
	root.add_child(h)
	h.game = current_scene
	h.rehearsal = true
	await h.frames(3)
	if not h.expect(h.game.journey.collection == collection, "requested campaign mode") or not await run_hotel(h):
		h.fail("hotel route incomplete")
		return
	if collection:
		if not await _resume(h):
			h.fail("hotel resume incomplete")
			return
		print("FOCUSED connected-route-collection PASS: New Game, 520 + 1380, service, Ballroom door report, Resume")
	else:
		print("FOCUSED connected-route PASS: New Game, 520 + 1380, service, Ballroom door report")
	h.game.shutdown()
