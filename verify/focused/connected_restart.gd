extends "res://verify/focused/journey_cycles.gd"
## Stage an earned 5M checkpoint through the existing model fixture. From
## title onward use only keyboard events, real scene swaps and disk reloads.
## New run from the title keeps collectibles and settings and resets the rest.
const HOTEL_SCENE := "res://main.tscn"
const VENUE_SCENE := "res://game/scale/grand_tour.tscn"
const WALL := {"remote":true, "skate":true, "key101":true, "key102":true}
var wallet := 0
var held := 0

func _initialize() -> void:
	t = Fixture.new("connected-restart")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_drive.call_deferred()

func _stage() -> bool:
	if not _open() or not j.begin() or not _hotel():
		return false
	for id in ["wide","walk","sprint","shock","overdrive","magnet"]:
		if not j.kit.buy(id):
			return false
	if not _floor(2,false) or not _floor(3,false):
		return false
	var ocean := Field.new()
	cursor = 0
	if not ocean.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	while lifetime < 5000000:
		if not _lot(ocean,mini(j.kit.capacity(),5000000-lifetime)):
			return false
		if lifetime < 5000000 and j.tour.unload() <= 0:
			return false
	wallet = j.kit.cash
	held = j.kit.count
	j.hotel.settings.sensitivity = 1.35
	j.hotel.settings.low_graphics = true
	return wallet > 0 and held >= 1000 and j.kit.pending() > 0 and j.kit.items == WALL \
		and j.kit.serviced and j.kit.belt.activate("magnet") and j.kit.belt.activate("overdrive") \
		and j.checkpoint(ocean.snapshot()) and _open() and j.current == 4

func _drive() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_stage(),"5M Ocean checkpoint earned with cash, unsold paper, keys, and active abilities"):
		t.check(await _exercise(),"new run keyboard round trip")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func _tap(key: Key) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame

func _choose(panel: Node, id: String) -> bool:
	var button := panel.find_child(id,true,false) as Button
	if not t.check(button and button.is_visible_in_tree() and not button.disabled,"visible and available " + id):
		return false
	for i in 16:
		if root.gui_get_focus_owner() == button:
			await _tap(KEY_ENTER)
			return true
		await _tap(KEY_TAB)
	return t.check(false, "Tab could not reach " + id)

func _arrive(scene: String) -> bool:
	for i in 25:
		await process_frame
		if current_scene and current_scene.scene_file_path == scene:
			await process_frame
			return true
	return t.check(false,"did not arrive at " + scene)

func _title() -> bool:
	if change_scene_to_file(HOTEL_SCENE) != OK or not await _arrive(HOTEL_SCENE):
		return false
	return t.check(current_scene.mode == "title" and root.gui_get_focus_owner() == current_scene.ui.get_button("ResumeButton"),
		"cold title focuses Resume")

func _hashes() -> Array:
	return [FileAccess.get_sha256(path.path_join("journey-0.save")), FileAccess.get_sha256(path.path_join("journey-1.save"))]

func _fresh(label: String) -> bool:
	var active: Journey = current_scene.journey
	var kit := active.kit
	var m := active.milestone
	var ok := t.check(active.profile.number == 1 and active.started and not active.records.damaged
		and active.current == 0 and active.visited == 1 and active.rooms.is_empty() and active.removed() == 0
		and current_scene.mode == "play" and not has_meta("start_lobby") and not has_meta("journey_session"),
		label + " starts in the untouched Lobby")
	ok = t.check(m.run == 1 and m.lifetime == 5000000 and m.new_games == 1
		and m.perks == Journey.Milestones.new().perks,
		label + " keeps the lifetime count and buys nothing with it") and ok
	ok = t.check(kit.cash == 0 and kit.count == 0 and kit.pending() == 0 and kit.carry == 0
		and not kit.serviced and not kit.service_ready(active.hotel_clean()) and not active.hotel.fan
		and kit.levels == Journey.Kit.new().levels and kit.belt.snapshot() == Journey.Kit.new().belt.snapshot(),
		label + " resets wallet, held value, temporary upgrades and active boosts") and ok
	return t.check(kit.items == WALL and active.hotel.relic and active.hotel.remote and kit.capacity() == 35
		and active.hotel.settings.low_graphics and is_equal_approx(active.hotel.settings.sensitivity,1.35),
		label + " keeps two keys, skate, remote, and settings") and ok

# Pause, main menu, New game, New run: by keyboard from any room.
func _new_run() -> bool:
	return await _choose(current_scene.pages.menus,"TitleButton") and await _arrive(HOTEL_SCENE) \
		and await _choose(current_scene.ui,"StartButton") and await _choose(current_scene.ui,"ConfirmButton") \
		and await _arrive(HOTEL_SCENE)

func _exercise() -> bool:
	if not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	var old: Journey = current_scene.journey
	if not t.check(old.current == 4 and old.kit.cash == wallet and old.kit.count == held
		and old.kit.belt.radius_bonus() > 0 and old.kit.belt.pull_limit(10) > 10,
		"original Resume restores Ocean, bag and both active boosts"):
		return false
	await _tap(KEY_ESCAPE)
	var panel = current_scene.pages.menus
	if not t.check(panel and panel.page == "pause" and panel.find_children("Prestige*","Button",true,false).is_empty(),
		"five million pickups add nothing to the pause menu"):
		return false
	var original := old.milestone.snapshot()
	# JSON-normalize integer arrays before comparing the disk round trip.
	var rooms: Dictionary = JSON.parse_string(JSON.stringify(old.rooms))
	var source_generation := old.records.generation
	var hashes := _hashes()
	if not await _choose(panel,"TitleButton") or not await _arrive(HOTEL_SCENE) \
			or not await _choose(current_scene.ui,"StartButton"):
		return false
	var kept := _hashes()
	if not t.check(root.gui_get_focus_owner() == current_scene.ui.get_button("CancelButton"),"safe first focus"):
		return false
	await _tap(KEY_ENTER)
	if not t.check(current_scene.mode == "title" and kept == _hashes() and not DirAccess.dir_exists_absolute(path.path_join("campaigns")),
		"Cancel returns to the title without a write"):
		return false
	if not await _choose(current_scene.ui,"StartButton") or not await _choose(current_scene.ui,"ConfirmButton") or not await _arrive(HOTEL_SCENE):
		return false
	if not _fresh("Confirmed"):
		return false
	# Leaving the room checkpoints the source once. The previous committed
	# generation stays intact and the archived run must still load by itself.
	var archived := _hashes()
	var previous := source_generation % 2
	var archive := Journey.new()
	var prior := Ledger.new()
	if not t.check(old.records.generation == source_generation + 1 and not hashes.has("") and archived[previous] == hashes[previous], "previous committed generation untouched") \
			or not t.check(prior.setup(4819,path) and archive.open(old.profile,prior) and not archive.records.damaged, "old source valid") \
			or not t.check(archive.current == 4 and archive.milestone.snapshot() == original, "original Ocean progress") \
			or not t.check(archive.kit.cash == wallet and archive.kit.count == held and archive.kit.items == WALL,"original wallet, bag and keys") \
			or not t.check(archive.rooms == rooms, "original room snapshots"):
		return false
	if not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not _fresh("Cold Resume"):
		return false
	await _tap(KEY_ESCAPE)
	if not t.check(current_scene.pages.menus.page == "pause","pause after Resume"):
		return false
	await _tap(KEY_ESCAPE)
	return t.check(current_scene.ledger.cash == 0 and current_scene.ledger.pending == 0
		and _hashes() == archived and DirAccess.get_directories_at(path.path_join("campaigns")) == PackedStringArray(["00000001"]),
		"no second profile or payout and no further source writes")
