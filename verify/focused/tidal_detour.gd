extends "res://verify/focused/journey_cycles.gd"
## Exercise real room state, saves and the pause widget with staged cleanup.
const Menu = preload("res://ui/campaign_menus.gd")
var menu := Menu.new()

func _run() -> void:
	t.case_name = "tidal-detour"
	root.add_child(menu)
	path = t.work_dir("cycles")
	ship.launched.connect(func(): launches += 1)
	var ok := _detour()
	ship.free()
	menu.queue_free()
	await process_frame
	await process_frame
	t.check(ok, "complete hotel detour with a paid Tidal fitting")
	t.finish(self)

func _shortcut(room: int) -> bool:
	menu.open_pause(j)
	var row := menu.get_button("OtherRoomsButton")
	if room == 0:
		return row == null
	menu.open_places(j)
	var b := menu.get_button("Visit%d" % room)
	return row != null and b != null and not b.disabled and b.accessibility_name.contains(j.title(room)) and j.can_travel(room)

func _detour() -> bool:
	if not _open() or not j.begin() or not t.check(_shortcut(0), "no destination on a fresh profile"):
		return false
	if not _hotel():
		return false
	for room in range(2, 9):
		if not _floor(room, false):
			return false
	for id in ["wide", "wide", "wide", "wide", "tips", "overdrive", "magnet", "shock", "empty"]:
		if not j.kit.buy(id):
			return false
	var f := Field.new()
	cursor = 0
	if not f.setup(j.tour.total(), j.tour.seed_value(), {}, true, true) or not _lot(f, 1800):
		return false
	var data := f.snapshot()
	var pumps := PackedInt32Array([0, 0, 496])
	data.service = [0, 0, 496, false]
	lifetime += 1424
	var pre := j.kit.cash
	if not t.check(j.sync(data) and j.tour.fit_riptide(pumps) and j.kit.cash == pre - 24000
			and not j.tour.fit_riptide(pumps), "paid Riptide exactly once"):
		return false
	if not j.kit.belt.activate("magnet") or not j.kit.belt.activate("overdrive"):
		return false
	j.tick(0.25)
	var saved := j.kit.belt.snapshot()
	var balance := j.kit.cash
	if not t.check(j.travel(0, data) and _open() and _shortcut(9), "Tidal shortcut on direct Lobby return"):
		return false
	if not t.check(j.travel(1) and _open() and j.travel(0) and _shortcut(9) and _open() and _shortcut(9),
			"keep Tidal available across a hotel detour and both cold reopens"):
		return false
	# Earlier previews replaced the destination with After Hours on this route.
	j.last_away = 1
	if not t.check(j.checkpoint() and _open() and _shortcut(9) and not j.can_travel(10),
			"recover the lost visit from the old save without opening Express"):
		return false
	if not t.check(j.kit.cash == balance and j.kit.count == 1800 and j.kit.pending() == 3600
			and j.kit.belt.snapshot() == saved and j.kit.items.has("lens") and j.tour.riptide,
			"keep inventory, timer state, Lens and Riptide"):
		return false
	if not t.check(j.hotel.begin_unload() and j.hotel.step_unload(4.0, true) == 3600
			and not j.hotel.begin_unload() and j.checkpoint() and _open() and not j.hotel.begin_unload()
			and j.kit.cash == balance + 3600 and j.kit.transfer_armed, "one $3,600 sale including Tip I"):
		return false
	if not t.check(j.travel(9) and _open() and j.current == 9 and j.tour.removed == 1800
			and PackedInt32Array(j.tour.saved_field.service.slice(0, 3)) == pumps
			and not j.tour.saved_field.service[3] and j.tour.riptide and not j.tour.fit_riptide(pumps)
			and j.kit.transfer_armed and not j.tour.unload() and j.kit.cash == balance + 3600,
			"return directly with partial pumps, paid fitting, armed boost and no duplicate payout"):
		return false
	# An intentional earlier stop supersedes Tidal even though Tidal was reached.
	return t.check(j.travel(8) and j.travel(0) and j.travel(1) and j.travel(0) and _open()
		and _shortcut(8) and not j.can_travel(9), "preserve the chosen earlier destination")
