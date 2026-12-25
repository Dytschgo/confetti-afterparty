extends SceneTree
## The stand in the Works: money and help change hands once, together, and
## survive the save. Also the order of messages, what a finished workshop
## changes, the sound steps, and that no pile of paper is a trap.
##   --headless --audio-driver Dummy --script res://verify/focused/works_help.gd -- --save-dir=<new>
const Tests = preload("res://verify/focused/fixture.gd")
const Host = preload("res://game/factory/factory_host.tscn")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Hall = preload("res://game/scale/field.gd")
const Kit = preload("res://game/campaign/supplies.gd")
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const DT := 1.0 / 60.0
var t := Tests.new("works-help")
var save := Tests.arg("save-dir")
var host: Node
var v: Valley


func _initialize() -> void:
	if not save.is_absolute_path() or DirAccess.dir_exists_absolute(save):
		quit(2)
		return
	_run.call_deferred()


func _aurora_done() -> Journey:
	var profile := Campaign.new()
	profile.open(save, true)
	var ledger := Ledger.new()
	ledger.setup(4819, profile.hotel_path)
	profile.check_hotel(ledger)
	var j := Journey.new()
	j.collection = true
	j.open(profile, ledger)
	j.begin()
	var total: int = Journey.TOTALS[7]
	var field := Hall.new()
	field.setup(total, 5354, {}, true, true)
	field.remaining.fill(0)
	field.live_count = 0
	j.visited |= 1 << 7
	j._select(7)
	for id in ["vacuum", "motor", "motor", "bag", "pull"]:
		j.kit.cash = 100_000_000
		j.kit.buy(id)
	j.kit.cash = 60_000_000
	j.tour.removed = total - 1
	t.check(j.tour.collect(1) and j.checkpoint(field.snapshot()), "Aurora cleaned and saved")
	return j


func _ticks(n: int) -> void:
	for i in n:
		v._physics_process(DT)


func _tap(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.keycode = code
		key.pressed = down
		v._input(key)


func _button(id: String) -> Button:
	return v.hud._shop_panel.find_child(id, true, false) as Button


func _saved() -> Journey:
	return host._open_campaign_journey()


func _run() -> void:
	var j := _aurora_done()
	set_meta("factory_launch", {"mode": "valley", "save_dir": save, "confetti": 0, "journey": j, "campaign_return": true})
	host = Host.instantiate()
	root.add_child(host)
	current_scene = host
	v = host._active
	v.set_physics_process(false)
	t.check(v._journey == j, "the Works carry on the open campaign")
	_vacuum(j)
	_buying(j)
	_messages()
	_hints()
	_workshops()
	_steps()
	_dunes()
	host.queue_free()
	await process_frame
	_old_saves()
	await _coming_back(j)
	t.finish(self)


## Quitting before the fight and coming back does not fill up the paper.
func _coming_back(j: Journey) -> void:
	t.check(j.record_valley_cleared(35_000_000), "the Works are saved with the paper")
	set_meta("factory_launch", {"mode": "boss", "save_dir": save, "confetti": 0, "low": true, "journey": _saved_again(), "campaign_return": true})
	host = Host.instantiate()
	root.add_child(host)
	current_scene = host
	for i in 600:
		await process_frame
		if host._active:
			break
	t.check(host._active != null and host._active.get_state().reserve_ammo == 35_000_000,
		"coming back to the fight brings the same paper")
	host.queue_free()
	await process_frame


func _saved_again() -> Journey:
	var profile := Campaign.new()
	profile.open(save, true)
	var ledger := Ledger.new()
	ledger.setup(4819, profile.hotel_path)
	profile.check_hotel(ledger)
	var j := Journey.new()
	j.collection = true
	j.open(profile, ledger)
	return j


func _vacuum(j: Journey) -> void:
	t.check(v.tour.kit == j.kit and v.tour.kit.level("motor") == 2 and v.tour.kit.level("vacuum") == 1
		and v.tour.capacity() == j.tour.capacity() and v.tour.power() == j.tour.power(),
		"the vacuum comes along from the last hall, with its upgrades")


func _buying(j: Journey) -> void:
	var kit := j.kit
	t.check(kit.boss_help.is_empty(), "nothing bought yet")
	v.player_pos = Valley.Layout.STAND + Vector3(0, 0, 2.2)
	v._update_hud()
	t.check(v.hud.prompt == "E  Help for the fight", "the stand names itself: " + v.hud.prompt)
	for other: Vector3 in [Valley.Layout.SQUARE, Valley.Layout.SERVICE]:
		v.player_pos = other
		t.check(not v._at_stand(), "the stand keeps clear of the detonator and the Service")
	v.player_pos = Valley.Layout.STAND + Vector3(0, 0, 2.2)
	_tap(KEY_E)
	t.check(v.shopping and _button("Buy_tonic") != null, "E opens the card")
	t.check(root.gui_get_focus_owner() == _button("Buy_tonic"), "a controller starts on the first offer")
	_tap(KEY_E)
	t.check(not v.shopping, "E closes it")
	_tap(KEY_E)
	_tap(KEY_ESCAPE)
	t.check(not v.shopping and not v._paused, "Esc closes it without the pause menu")
	_tap(KEY_E)
	kit.cash = 60_000_000 # The bag was sold on the way in.
	# A save that fails: nothing is paid, nothing handed over.
	j.blocked = true
	_button("Buy_tonic").pressed.emit()
	t.check(kit.cash == 60_000_000 and kit.boss_help.is_empty(), "a failed save takes no money")
	j.blocked = false
	_button("Buy_tonic").pressed.emit()
	t.check(kit.cash == 45_000_000 and kit.boss_help == {"tonic": true}, "the tonic costs $15M: %d %s" % [kit.cash, kit.boss_help])
	t.check(_button("Buy_tonic").disabled and not v.world.offers.Bottle.visible, "bought: the key is spent and the bottle is off the counter")
	v._buy_help("tonic")
	t.check(kit.cash == 45_000_000, "a second press takes nothing")
	var again := _saved()
	t.check(again != null and again.kit.cash == 45_000_000 and again.kit.boss_help == {"tonic": true}, "money and tonic are saved at once")
	v._buy_help("second_try")
	t.check(kit.cash == 5_000_000 and kit.boss_help == {"tonic": true, "second_try": true}, "the second try costs $40M")
	again = _saved()
	t.check(again != null and again.kit.cash == 5_000_000 and again.kit.boss_help == kit.boss_help, "both survive quitting and loading")
	v._buy_help("second_try")
	v._buy_help("nonsense")
	t.check(kit.cash == 5_000_000 and kit.boss_help.size() == 2, "nothing more to buy")
	kit.boss_help = {}
	v.hud.open_help(kit.cash, Valley.HELP, {})
	t.check(_button("Buy_tonic").disabled and _button("Buy_tonic").text == "$10,000,000 short", "too poor: " + _button("Buy_tonic").text)
	v._buy_help("tonic")
	t.check(kit.cash == 5_000_000 and kit.boss_help.is_empty(), "too poor buys nothing")
	v._resume()
	v._buy_help("tonic")
	kit.cash = 60_000_000
	v._buy_help("tonic")
	t.check(kit.boss_help.is_empty(), "no buying with the card closed")


func _messages() -> void:
	v._notice_next = []
	v._notice_end = 0.0
	v._message("receipt", Valley.Say.RECEIPT)
	v._message("step", Valley.Say.STEP)
	t.check(v._notice == "step", "a step replaces a receipt")
	v._message("receipt", Valley.Say.RECEIPT)
	v._message("hint", Valley.Say.HINT)
	t.check(v._notice == "step", "small talk never covers a step")
	v._message("save failed", Valley.Say.URGENT)
	t.check(v._notice == "save failed", "trouble comes first")
	v._message("second step", Valley.Say.STEP)
	t.check(v._notice == "save failed", "a step waits behind trouble")
	v._clock = v._notice_end
	v._next_message()
	t.check(v._notice == "second step", "and follows it: " + v._notice)
	v._clock = v._notice_end
	v._next_message()
	t.check(v._clock >= v._notice_end, "then it is quiet")


func _hints() -> void:
	v.player_pos = Valley.ARRIVAL + Vector3(1.5, 0, -14)
	v._hint_left = {"LMB": 14.0, "RMB": 14.0}
	v.spoken = true
	v._update_hud()
	t.check(v.hud.prompt.is_empty() and v.hud.hinting == "LMB", "the hint waits while somebody speaks")
	v._hint(5.0)
	t.check(v._hint_left.LMB == 14.0, "and its time does not run")
	v.spoken = false
	v._update_hud()
	t.check(v.hud.prompt == "LMB  Hold to vacuum", "then it shows")
	v._suction = true
	v._hint(DT)
	v._suction = false
	v._update_hud()
	t.check(v.hud.hinting != "LMB", "once done, it is gone for good")


func _workshops() -> void:
	for i in 4:
		var site: Valley.Mill = v.world.factories[i]
		v.player_pos = site.position + Vector3(0, 0, 0)
		v._arm(site)
		_ticks(2)
		t.check(site.quiet == 0.0, "workshop %d runs on while the player is inside" % i)
		v.player_pos = Valley.Layout.SQUARE + Vector3(0, 0, 4)
		_ticks(int((Valley.Mill.QUIET_TIME + 1.5) / DT))
		t.check(site.quiet >= Valley.Mill.QUIET_TIME and v.armed == i + 1, "outside, it stops")
		var lit := 0
		for k in 4:
			lit += int(v.world.sun._locks[k].emission_energy_multiplier > 1.5)
		t.check(lit == i + 1, "the citadel shows %d of 4: %d" % [i + 1, lit])
		t.check(v.world.canals._clear[i] > 0.99 and (i == 3 or v.world.canals._clear[i + 1] < 0.01), "its canal runs clear, the next one does not")


func _steps() -> void:
	var audio := v.audio
	var last := 0.0
	for i in 4:
		var pitch: float = audio.lock_pitch(i, 0)
		t.check(pitch > last, "lock %d sounds higher: %.2f" % [i + 1, pitch])
		last = pitch
	audio._later.clear()
	audio.armed(2)
	t.check(is_equal_approx(audio._later[0][0], 0.12) and audio._later[0][1] == "latch", "the latch falls 120 ms after the last tap")
	audio._later.clear()


## Walks and drives into every tall pile: a player never ends up in a place
## without a way out, and no road or door is under a wall of paper.
func _dunes() -> void:
	var banks := v.banks
	var stuck := 0
	var tall := 0
	for bank in banks.banks:
		if bank.tall < v.Banks.WALL_WALKING:
			continue
		tall += 1
		v.player_pos = bank.view.position
		var free := false
		for k in 12:
			var step: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 12.0) * 0.3
			free = free or not v._walled(v.player_pos + step)
		stuck += int(not free)
	t.check(tall > 100 and stuck == 0, "%d tall parts of the drifts, a way out of all but %d" % [tall, stuck])
	var worst := 0.0
	for x: float in Valley.Layout.BRIDGES:
		for i in 90:
			worst = maxf(worst, banks.depth_at(Vector3(x, 0, 74.0 - i * 0.8)))
	for site in v.world.factories:
		worst = maxf(worst, banks.depth_at(site.threshold() + site.outward() * 2.0))
	for place: Vector3 in [Valley.ARRIVAL, Valley.Layout.STAND, Valley.Layout.SERVICE, Valley.Layout.SQUARE]:
		worst = maxf(worst, banks.depth_at(place))
	t.check(worst < v.Banks.WALL_WALKING, "roads, doors and stands are never walled in: %.2f m" % worst)


func _old_saves() -> void:
	var kit := Kit.new()
	var state := kit.snapshot()
	t.check(not state.has("boss_help"), "a save without help looks as before")
	t.check(Kit.new().restore(state), "a save from before the stand opens")
	state.boss_help = {"tonic": true, "second_try": false}
	var other := Kit.new()
	t.check(other.restore(state) and other.boss_help == {"tonic": true, "second_try": false}, "help is read back")
	for bad in [{"tonic": 1}, {"cannon": true}, [], "tonic"]:
		state.boss_help = bad
		t.check(not Kit.new().restore(state), "a broken entry is refused: %s" % [bad])
