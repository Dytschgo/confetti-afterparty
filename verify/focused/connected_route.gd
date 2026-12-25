extends SceneTree
## New Game to the open Ballroom door. The pilot reads live targets for aim
## and pathfinding, never writes gameplay state. Use a new absolute --save-dir.
## Headless mouse look follows the real _input path. Buttons use Tab + Enter.
const Hotel = preload("res://verify/focused/hotel_complete.gd")
const Fixture = preload("res://verify/focused/fixture.gd")


class Pilot extends "res://verify/driver.gd":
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
		if game.mode == "ending":
			return expect(false, "fan cleared into a modal instead of continued play")
		return await choose(game.ui, id)

	func buy(id: String) -> bool:
		if not expect(await station(), "reach station before buying " + id):
			return false
		await tap(KEY_B)
		if not expect(game.mode == "shop" and game.pages.mode == "shop", "B opens station shop"):
			return false
		var shop = game.pages.shop
		if id == "width":
			if not await choose(shop, "AbilitiesTab"):
				return false
			if not expect(not shop.find_child("Buy_wide", true, false).is_visible_in_tree(), "abilities hide supplies"):
				return false
			if not await choose(shop, "SuppliesTab"):
				return false
		return await choose(shop, "Buy_wide" if id == "width" else "Buy_" + id)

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
	if not await h.select_campaign(false) or not await Hotel.run_lobby(h):
		return false
	if not await h.report_at_door(1) or not await h.choose(h.game.pages.menus, "TravelButton"):
		return false
	var j = h.game.journey
	if not h.expect(j.current == 1 and j.kit.level("wide") == 1 and j.kit.cash == 477 + Hotel.LOBBY_TIPS, "carry Big Sweep and lobby cash"):
		return false
	if not await Hotel.run_club(h):
		return false
	if not h.expect(h.game.mode == "play" and j.hotel_clean() and j.hotel.ending and j.hotel.relic
			and j.hotel.remote and j.hotel.fan and j.kit.items.has("remote") and j.kit.items.has("skate")
			and h.marks.has("hotel_last_sweep") and not j.kit.serviced
			and j.kit.level("motor") == 0 and j.kit.cash == 2207 + Hotel.LOBBY_TIPS + Hotel.CLUB_TIPS, "two discoveries, last 37 and no auto-service"):
		return false
	if not await h.buy("service"):
		return false
	await h.tap(KEY_ESCAPE)
	if not h.expect(h.game.mode == "play" and j.kit.serviced and j.kit.level("motor") == 3
			and j.kit.level("wide") == 1 and j.kit.cash == 2315 + Hotel.LOBBY_TIPS + Hotel.CLUB_TIPS and j.kit.count == 0,
			"B service fits Motor III and refunds exactly $108"):
		return false
	return await h.report_at_door(2)


func _initialize() -> void:
	rehearse.call_deferred()


func rehearse() -> void:
	var dir := Fixture.arg("save-dir")
	if OS.get_cmdline_user_args() != PackedStringArray(["--save-dir=" + dir]) \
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
	if not await run_hotel(h):
		h.fail("hotel route incomplete")
		return
	print("FOCUSED connected-route PASS: New Game, 520 + 1380, service, Ballroom door report")
	h.game.shutdown()
