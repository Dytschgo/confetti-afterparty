extends SceneTree
## The end fight's help and its reward: a start at the second half after three
## losses, the bought tonic and second try, the ending, and what the save keeps
## of a win, through the real host and a real save folder.
const Fixture = preload("res://verify/focused/fixture.gd")
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const Book = preload("res://game/factory/boss/boss_book.gd")
const Host = preload("res://game/factory/factory_host.tscn")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Hall = preload("res://game/scale/field.gd")
const Wall = preload("res://game/campaign/item_wall.gd")
const Options = preload("res://game/options.gd")
const DT := 1.0 / 60.0
var t := Fixture.new("boss-second-half")


func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	_run.call_deferred(path)


func _make(help := {}, losses := 0) -> BossScene:
	var b := BossScene.new()
	b.help = help
	b.losses = losses
	b.configure(0, true, false)
	b.set_effects_volume(0.0)
	b.ai_enabled = false
	root.add_child(b)
	b.set_process(false)
	b.skip_intro()
	return b


func _go(b: BossScene, seconds: float) -> void:
	for i in ceili(seconds / DT):
		b.step(DT)


func _lose(b: BossScene) -> void:
	_go(b, 3.0)
	b.apply_test_damage_player(500.0)
	_go(b, 3.5)


func _button(b: BossScene, words: String) -> Button:
	for button: Button in b.hud().find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and words in button.text:
			return button
	return null


func _half() -> void:
	const OFFER := "second half"
	var b := _make()
	var lost := [0]
	b.fight_lost.connect(func() -> void: lost[0] += 1)
	for i in 3:
		_lose(b)
		t.check((_button(b, OFFER) != null) == (i == 2), "loss %d: the second half is %s" % [i + 1, "offered" if i == 2 else "not offered"])
		if i < 2:
			b.menu_action(&"retry")
	t.check(lost[0] == 3 and b.losses == 3, "every loss is told once")
	b.menu_action(&"half")
	t.check(b._state == BossScene.TRANSITION and b._boss_hp == BossScene.PHASE_TWO_HP, "he opens his wings at once, at half health")
	t.check(b._flasks == BossScene.FLASKS and b._player_hp == BossScene.PLAYER_MAX_HP, "with full health and every tonic")
	_go(b, 2.5)
	t.check(b._state == BossScene.FIGHT and b._phase == 2 and b.rig().is_phase_two(), "the second half begins")
	t.check(b.press_action(&"pause") and _button(b, OFFER) != null, "the pause menu offers it too")
	b.menu_action(&"resume")
	var reports: Array[Dictionary] = []
	b.victory_reached.connect(func(summary: Dictionary) -> void: reports.append(summary.duplicate(true)))
	b._on_boss_hit(37.0, false, Vector3.ZERO, 0.0)
	b._on_boss_hit(9999.0, true, Vector3.ZERO, 0.0)
	t.check(b._state == BossScene.VICTORY and b._victory_summary.half and b._victory_summary.tries == 4,
		"a win from the second half counts, and says so")
	t.check(reports.size() == 1 and reports[0].damage_by == {"gun": BossScene.PHASE_TWO_HP}
		and reports[0].damage_dealt == BossScene.PHASE_TWO_HP,
		"the victory report includes the finishing shot and excludes overkill")
	b.menu_action(&"retry")
	b.skip_intro()
	t.check(not b._half and b._phase == 1, "Fight again begins at the beginning")
	t.check(b._summary(false).damage_by.is_empty(), "a retry starts with no damage from the last fight")
	b.queue_free()


func _help() -> void:
	var b := _make({"tonic": true, "second_try": true})
	t.check(b._flasks == BossScene.FLASKS + 1, "a bought tonic is a sixth tonic")
	var boss_hp: float = b._boss_hp
	_go(b, 1.0)
	b.apply_test_damage_player(500.0)
	t.check(b._state == BossScene.FIGHT and b._player_hp == BossScene.SECOND_TRY_HP and b._boss_hp == boss_hp,
		"a second try puts Nick back on his feet, and heals nobody else")
	b.apply_test_damage_player(20.0)
	t.check(b._player_hp == BossScene.SECOND_TRY_HP, "nothing hits him while he gets up")
	_go(b, 3.0)
	b.apply_test_damage_player(500.0)
	t.check(b._state == BossScene.DEFEAT and b.losses == 1, "it works once in a fight")
	b.queue_free()
	for odd: Dictionary in [{}, {"tonic": 1, "second_try": "yes"}]:
		b = _make(odd)
		t.check(b._flasks == BossScene.FLASKS and not b._second_try, "no help from %s" % odd)
		b.queue_free()


func _ending() -> void:
	var b := _make()
	_go(b, 1.0)
	b._phase = 2
	# At the very edge of the plaza the mask still lands on it.
	b._player.position = Vector3(0, 0, -21)
	b.apply_test_damage_boss(9999.0)
	b.apply_test_damage_boss(9999.0)
	if b._state != BossScene.VICTORY:
		_go(b, 3.0)
		b.apply_test_damage_boss(9999.0)
	t.check(b._state == BossScene.VICTORY, "he falls")
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_W
	_go(b, 1.0)
	b._unhandled_input(key)
	t.check(not b._menu_shown, "a key still held from the fight does not skip the ending")
	_go(b, 2.2)
	var mask: Node3D = b._ending.mask()
	t.check(mask.visible and mask.position.length() < BossScene.Arena.WALK_RADIUS, "his mask lands on the plaza")
	var at := mask.position
	b._unhandled_input(key)
	t.check(b._menu_shown, "a key press opens the result early")
	_go(b, 3.0)
	t.check(mask.position.distance_to(at) < 0.1, "and the mask stays where it fell")
	b.menu_action(&"retry")
	t.check(b._ending.mask() == null and b._ending.time < 0.0, "a new fight clears it away")
	b.queue_free()


func _book() -> void:
	var whole := {"time_seconds": 300.0, "tries": 3}
	var half := {"time_seconds": 100.0, "tries": 1, "half": true}
	t.check(Book.words(Book.win(whole)) == "Won in 5:00, at try 3.", "a win in plain words")
	t.check(Book.words(Book.win(half)) == "Won in 1:40, at the first try, from the second half.", "a half win names itself")
	t.check(Book.rank(Book.win(whole)) < Book.rank(Book.win(half)), "a whole fight is the better win, however long")
	for bad: Variant in [null, 7, [], {"losses": NAN, "win": 3}, {"losses": "x", "win": {"time_seconds": -4}},
			{"win": {"time_seconds": INF}}, {"win": {"time_seconds": "5"}}]:
		t.check(Book.read(bad).is_empty(), "an unreadable page is dropped: %s" % str(bad))
	t.check(not Book.read({"win": {"time_seconds": 5.0, "half": "yes", "second_try": []}}).win.half, "an odd mark is no mark")


func _open(path: String) -> Journey:
	var profile := Campaign.new()
	profile.open(path, true)
	var ledger := Ledger.new()
	ledger.setup(4819, profile.hotel_path)
	profile.check_hotel(ledger)
	var j := Journey.new()
	j.collection = true
	return j if j.open(profile, ledger) else null


## A journey with the Aurora cleared, as it stands before the Confetti Works.
func _stage(path: String, cleared := true) -> bool:
	var j := _open(path)
	if j == null or not j.begin():
		return false
	var field := Hall.new()
	field.setup(Journey.TOTALS[7], 5354, {}, true, true)
	field.remaining.fill(0)
	field.live_count = 0
	j.visited |= 1 << 7
	j._select(7)
	j.tour.removed = Journey.TOTALS[7] - 1
	return j.tour.collect(1) and j.checkpoint(field.snapshot()) and (not cleared or j.record_valley_cleared())


func _host(path: String) -> Node3D:
	set_meta("factory_launch", {"mode": "boss", "low": true, "reduced": false, "volume": 0.0, "confetti": 0,
		"save_dir": path, "campaign_return": true})
	var host: Node3D = Host.instantiate()
	root.add_child(host)
	while host._active == null:
		await process_frame
	host._active.set_process(false)
	host._active.ai_enabled = false
	host._active.skip_intro()
	return host


func _close(host: Node3D) -> void:
	host._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	host._active._audio.stop_all()
	await create_timer(0.1).timeout
	host.queue_free()
	await process_frame


func _saved(path: String) -> void:
	if not t.check(_stage(path), "stage a journey that has reached the Proprietor"):
		return
	var host: Node3D = await _host(path)
	var b: BossScene = host._active
	t.check(b.crown_waits and b.losses == 0 and b.help.is_empty(), "a first visit has no losses, no help and no Crown")
	_go(b, 1.0)
	t.check(b._hud_view().teach_switch, "the weapon hint shows at first")
	b.press_action(&"switch")
	t.check(not b._hud_view().teach_switch, "and goes once used")
	host._campaign_journey.fight_paper = 20 * BossScene.TICKET_PIECES
	for i in 3:
		_lose(b)
		b.menu_action(&"retry")
		b.skip_intro()
	await _close(host)

	# The game was closed and opened again.
	host = await _host(path)
	b = host._active
	t.check(b.losses == 3 and b.half_offered(), "three losses are remembered after closing the game")
	t.check(b._reserve == 110 * BossScene.TICKET_PIECES, "and so are the thirty shots each of them brought: %d" % (b._reserve / BossScene.TICKET_PIECES))
	_go(b, 1.0)
	t.check(Options.learned(host._settings, "switch") and not b._hud_view().teach_switch, "the weapon hint is gone for good")
	b.menu_action(&"half")
	_go(b, 2.5)
	b.apply_test_damage_boss(9999.0)
	var j := _open(path)
	t.check(j.boss_defeated and j.kit.items.has(Journey.CROWN) and j.proprietor.win.half and j.proprietor.win.tries == 4,
		"a win from the second half is saved at the last blow, with the Crown")
	await _close(host)

	host = await _host(path)
	b = host._active
	t.check(not b.crown_waits, "the Crown is won once")
	_go(b, 1.0)
	b.apply_test_damage_boss(9999.0)
	_go(b, 2.5)
	b.apply_test_damage_boss(9999.0)
	j = _open(path)
	t.check(not j.proprietor.win.half, "a whole win takes its place")
	var kept: Dictionary = j.proprietor.win
	host._persist_victory({"victory": true, "time_seconds": 1.0, "tries": 1, "half": true})
	t.check(_open(path).proprietor.win == kept, "a later half win does not")
	await _close(host)
	j = _open(path) # Closing saves the place visited last.

	var wall := Wall.new()
	root.add_child(wall)
	wall.setup(true)
	wall.refresh(j.kit.items)
	wall.crown_words = Book.words(kept)
	t.check(Book.words(kept) in String(wall.inspect(Wall.CROWN).detail), "the Crown's plaque tells how he was beaten")
	wall.queue_free()
	var restarted := j.restart(77)
	t.check(not restarted.is_empty() and _open(path).proprietor.win == kept, "a new run keeps the page")


## From the counter in the Works to the last fall, through a closed game.
## The promise on the cards: "One more drink in the fight" and "Fall once, and
## get up to fight on". Both come back with every new attempt.
func _bought(path: String) -> void:
	if not t.check(_stage(path, false), "stage a journey that has reached the Works"):
		return
	set_meta("factory_launch", {"mode": "valley", "low": true, "reduced": false, "volume": 0.0, "confetti": 0,
		"save_dir": path, "campaign_return": true})
	var host: Node3D = Host.instantiate()
	root.add_child(host)
	while host._active == null:
		await process_frame
	var valley: Node3D = host._active
	valley.set_physics_process(false)
	valley.player_pos = valley.Layout.STAND + Vector3(0, 0, 2.2)
	valley._update_hud()
	var open := InputEventKey.new()
	open.pressed = true
	open.physical_keycode = KEY_E
	open.keycode = KEY_E
	valley._input(open)
	valley._journey.kit.cash = 60_000_000 # Opening the stand sold the bag.
	for id: String in ["tonic", "second_try"]:
		(valley.hud._shop_panel.find_child("Buy_" + id, true, false) as Button).pressed.emit()
	t.check(valley._journey.kit.boss_help == {"tonic": true, "second_try": true} and valley._journey.kit.cash == 5_000_000,
		"the Works sell both")
	valley._resume()
	valley.trigger_test_detonate_all()
	for i in 600:
		valley._physics_process(DT)
		if host._active != valley:
			break
	await process_frame
	await process_frame
	var b := host._active as BossScene
	if not t.check(b != null, "the blackout leads to the Proprietor"):
		host.queue_free()
		return
	b.set_process(false)
	b.ai_enabled = false
	b.skip_intro()
	await _fight_with_help(b, "first attempt")
	b.menu_action(&"retry")
	b.skip_intro()
	await _fight_with_help(b, "after a loss")
	await _close(host)
	t.check(_open(path).kit.boss_help == {"tonic": true, "second_try": true}, "the help is still in the save")
	host = await _host(path)
	b = host._active
	await _fight_with_help(b, "after closing the game")
	b.menu_action(&"half")
	_go(b, 2.5)
	t.check(b._flasks == BossScene.FLASKS + 1 and b._second_try, "and from the second half")
	b.apply_test_damage_boss(9999.0)
	t.check(b._state == BossScene.VICTORY and not b._victory_summary.second_try, "a second try he never needed is not held against him")
	await _close(host)


## Drinks every tonic, the bought one last, falls, gets up, and falls for good.
func _fight_with_help(b: BossScene, when: String) -> void:
	_go(b, 1.0)
	var drunk := 0
	while drunk < 9:
		b._player_hp = 30.0
		_go(b, 0.6)
		if not b.press_action(&"flask"):
			break
		_go(b, 2.0)
		if b._player_hp < 30.0 + BossScene.FLASK_HEAL:
			break
		drunk += 1
	t.check(drunk == BossScene.FLASKS + 1, "%s: one more drink in the fight (%d)" % [when, drunk])
	b.apply_test_damage_player(500.0)
	t.check(b._state == BossScene.FIGHT and b._player_hp == BossScene.SECOND_TRY_HP, when + ": falls once")
	_go(b, 3.0)
	b.press_action(&"light")
	_go(b, 0.1)
	t.check(b._melee.busy(), when + ": and gets up to fight on")
	_go(b, 1.0)
	b.apply_test_damage_player(500.0)
	t.check(b._state == BossScene.DEFEAT, when + ": the second fall is the last")
	_go(b, 3.5)


func _run(path: String) -> void:
	_half()
	_help()
	_ending()
	_book()
	await _saved(path)
	await _bought(path + "-works")
	await Fixture.drain_audio(self, 0.2)
	t.finish(self)
