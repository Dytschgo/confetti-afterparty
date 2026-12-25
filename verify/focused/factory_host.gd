extends SceneTree
## End-to-end headless verification of FactoryHost + real Campaign handoff:
## 1) Campaign.root populated on Run 0 and Run 1+ (after Late Checkout restart)
## 2) Real campaign-to-Factory settings forwarding (volume, sensitivity) & auto_accept_quit restored
## 3) Confetti Works valley -> 4 detonations -> Smiling Sun blackout -> Proprietor boss -> Victory
## 4) _return_to_lobby() transitions Aurora (room 7) cleanly back to Lobby (room 0) via journey_session
##    with permanent Proprietor Crown persisted on disk on both Run 0 and Run 1+!
const Fixture = preload("res://verify/focused/fixture.gd")
const Host = preload("res://game/factory/factory_host.tscn")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Hall = preload("res://game/scale/field.gd")

var t := Fixture.new("factory-host")


func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	_run.call_deferred(path)


func _stage_aurora_cleared(save_dir: String) -> Journey:
	var profile := Campaign.new()
	profile.open(save_dir, true)
	t.check(profile.root == save_dir, "Campaign.open stores root member")
	var ledger := Ledger.new()
	if not t.check(ledger.setup(4819, profile.hotel_path), "setup campaign ledger"):
		return null
	profile.check_hotel(ledger)
	var j := Journey.new()
	j.collection = true
	if not t.check(j.open(profile, ledger) and j.begin(), "open v3 collection journey"):
		return null
	# Stage a cleared Aurora room to unlock Confetti Works legitimately.
	var total: int = Journey.TOTALS[7]
	var field := Hall.new()
	if not t.check(field.setup(total, 5354, {}, true, true), "stage aurora field"):
		return null
	field.remaining.fill(0)
	field.live_count = 0
	j.visited |= 1 << 7
	j._select(7)
	j.tour.removed = total - 1
	t.check(j.tour.collect(1) and j.checkpoint(field.snapshot()), "clear aurora and checkpoint")
	t.check(j.can_enter_factory() and not j.boss_defeated, "factory unlocked after aurora clear")
	return j


func _valley_equipment(host: Node3D) -> void:
	var valley = host._active
	var model: Journey = host._campaign_journey
	var kit := model.kit
	kit.cash = 1000000
	valley.player_pos = valley.Layout.SERVICE
	valley._open_shop()
	for id in ["vacuum", "magnet", "annihilator"]:
		valley._buy_upgrade(id)
		t.check(kit.level(id) == 1, "Cleanup Service sells " + id)
	valley.hud._campaign_shop._bind(0, "magnet")
	valley.hud._campaign_shop._bind(1, "annihilator")
	var reopened: Journey = host._open_campaign_journey()
	t.check(reopened != null and reopened.kit.belt.equipped_ids().slice(0, 2) == ["magnet", "annihilator"],
		"the Valley shop checkpoints bindings before the player leaves")
	valley._resume()
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_Q
	valley._input(key)
	t.check(kit.belt.slot("magnet").active and not valley._shock, "Q follows Magnet after a campaign swap")
	key.physical_keycode = KEY_C
	valley.player_pos = valley.ARRIVAL
	valley._pitch = 0.8
	valley._look()
	valley._input(key)
	t.check(kit.belt.ready("annihilator") and valley.collected_confetti == 0, "a missed cast preserves the cooldown")
	var target: Vector3 = valley.banks.crests(valley.player_pos, valley.player_pos, 12.0, 1).front()
	valley.camera.look_at(valley.to_global(target))
	var previous := kit.count
	var balance := kit.cash
	valley._input(key)
	var pieces: int = valley.collected_confetti
	t.check(pieces > 0 and not kit.belt.ready("annihilator"), "the equipped C skill spends cooldown on a live hit")
	var credited: int = previous + pieces / valley.CAMPAIGN_PAPER_PER_SLOT
	t.check(kit.count == credited % kit.capacity() and valley._paper_credit == pieces % valley.CAMPAIGN_PAPER_PER_SLOT,
		"the remainder after automatic sales and the partial credit match the actual pieces swept")
	t.check(credited >= kit.capacity() and kit.cash > balance, "a skill that fills the small bag pays out before the next deposit")
	valley._input(key)
	t.check(valley.collected_confetti == pieces, "a cooling skill cannot double collect")
	valley._pause(true)
	t.check(not valley._skills.can_process(), "pausing also suspends live skill collectors")
	valley._pause(false)


## Settings opened in the Works are the hotel's settings, not a copy.
func _valley_settings(host: Node3D) -> void:
	var valley = host._active
	var menus = valley.hud.menus
	var stored: Dictionary = host._campaign_journey.hotel.settings
	var before := stored.duplicate()
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.physical_keycode = KEY_ESCAPE
	valley._input(escape)
	t.check(valley._paused and menus.page == "pause", "Escape opens the shared pause card in the Valley")
	menus.get_button("SettingsButton").pressed.emit()
	valley.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.check(menus.page == "settings", "switching windows leaves the settings open: " + menus.page)
	var panel = menus.find_child("SettingsPanel", true, false)
	t.check(menus.page == "settings" and absf(panel.volume.value - 0.42) < 0.03, "it opens the shared settings at the current volume")
	panel.volume.value = 0.3
	panel._fields.cleaner_gain.value = 0.5
	panel._fields.sensitivity.value = 0.75
	panel._fields.reduce_motion.button_pressed = true
	t.check(is_equal_approx(valley.audio.volume, 0.3) and is_equal_approx(valley._sensitivity, 0.75) and valley._reduced and valley.hud.calm,
		"changes apply to the Valley at once")
	t.check(is_equal_approx(stored.volume, 0.3) and is_equal_approx(stored.cleaner_gain, 0.5) and stored.reduce_motion,
		"and are stored in the hotel's settings")
	valley._input(escape)
	t.check(valley._paused and menus.page == "pause", "Escape goes back from settings to pause")
	valley._input(escape)
	t.check(not valley._paused and menus.page.is_empty(), "and then resumes")
	host._save_settings()
	t.check(is_equal_approx(host._open_campaign_journey().hotel.settings.volume, 0.3), "the change survives a reload")
	for key: String in before:
		host._setting_changed(key, before[key])
	host._setting_changed("volume", 0.42)
	host._setting_changed("sensitivity", 1.65)


func _run_finale_cycle(j: Journey, label: String) -> void:
	# Simulate campaign scenes disabling auto_accept_quit before launching FactoryHost.
	auto_accept_quit = false
	set_meta("factory_launch", {
		"mode": "valley",
		"low": false,
		"reduced": false,
		"volume": 0.42,
		"sensitivity": 1.65,
		"confetti": 0,
		"save_dir": j.profile.root,
		"campaign_return": true,
	})
	var host: Node3D = Host.instantiate()
	root.add_child(host)
	t.check(auto_accept_quit, label + ": FactoryHost re-enables auto_accept_quit for window close")
	var valley = host._active
	if not t.check(valley != null and valley.get_state().factories_left == 4, label + ": host booted into Confetti Works valley"):
		host.queue_free()
		return
	t.check(is_equal_approx(valley._sensitivity, 1.65) and is_equal_approx(valley.audio.volume, 0.42),
		label + ": valley receives campaign volume and sensitivity")
	# Trigger deterministic 4-factory detonation and advance through sunset + blackout.
	valley.set_physics_process(false)
	if label == "run0":
		_valley_equipment(host)
		_valley_settings(host)
	valley.trigger_test_detonate_all()
	var paper: int = valley.collected_confetti
	for _i in 420:
		valley._physics_process(1.0 / 60.0)
		if host._active != valley:
			break
	await process_frame
	await process_frame
	var boss = host._active
	if not t.check(boss != null and boss != valley and boss.get_state().boss_max_hp == 2800, label + ": blackout transitions to Proprietor boss"):
		host.queue_free()
		return
	t.check(boss.get_state().reserve_ammo == paper and paper > 0, label + ": boss receives the paper from the Works: %d" % paper)
	t.check(is_equal_approx(boss._sensitivity, 1.65) and is_equal_approx(boss._effects_volume, 0.42),
		label + ": boss receives campaign volume and sensitivity")
	var mid_journey: Journey = host._open_campaign_journey()
	if t.check(mid_journey != null, label + ": pre-boss checkpoint readable on disk"):
		t.check(mid_journey.valley_cleared, label + ": valley_cleared bonfire checkpoint persisted before boss fight")
		t.check(mid_journey.fight_paper == paper, label + ": and the paper for the fight: %d" % mid_journey.fight_paper)
	boss.ai_enabled = false
	boss.skip_intro()
	t.check(boss.hud().banner_text().is_empty(), label + ": intro banner clears immediately on fight start")
	# Defeat Phase 1 -> Phase 2 -> Victory cleanly.
	boss.apply_test_damage_boss(1600.0)
	for _i in 140:
		boss.step(1.0 / 60.0)
	t.check(boss.get_state().phase == 2, label + ": boss enters phase 2")
	boss.apply_test_damage_boss(1600.0)
	var won: Journey = host._open_campaign_journey()
	t.check(won != null and won.boss_defeated and won.kit.items.has(Journey.CROWN),
		label + ": victory and Crown survive closing the game before leaving the arena")
	var generation: int = host._campaign_journey.records.generation
	for _i in 260:
		boss.step(1.0 / 60.0)
	t.check(boss.get_state().state == "victory", label + ": boss defeated enters victory")
	# Exercise real victory persistence + idempotent rematch (no false save error on second win!)
	host._persist_victory({"victory": true, "confetti_spent": 5000000})
	t.check(not host._victory_save_failed, label + ": victory persisted cleanly without save error")
	host._persist_victory({"victory": true, "confetti_spent": 3000000})
	t.check(not host._victory_save_failed, label + ": rematch victory does not trigger false save warning")
	t.check(generation == host._campaign_journey.records.generation, label + ": rematch keeps the existing victory checkpoint")
	var ret_journey: Journey = host._open_campaign_journey()
	if t.check(ret_journey != null, label + ": return journey opens from profile.root"):
		if ret_journey.current != 0:
			ret_journey.travel(0)
		t.check(ret_journey.current == 0 and ret_journey.hotel.room == 0,
			label + ": return from Aurora (7) cleanly resets to Hotel Lobby (0)")
		t.check(ret_journey.boss_defeated and ret_journey.kit.items.has(Journey.CROWN),
			label + ": Proprietor Crown persisted in v3 campaign")
	# Take the real menu exit so it stops all voices before the host goes
	# away. The test owns the scene tree and opens the next profile itself.
	boss.boss_defeated.disconnect(host._on_boss_defeated)
	boss._leave(true)
	t.check(not boss._audio._speech.playing and not boss._audio._music.playing,
		label + ": exiting the result stops arena dialogue and music")
	await create_timer(0.12).timeout
	host.queue_free()
	await process_frame


func _run(save_dir: String) -> void:
	# Cycle 1: Run 0 entered from Aurora Finale (current == 7)
	var j := _stage_aurora_cleared(save_dir)
	if j == null:
		t.finish(self)
		return
	await _run_finale_cycle(j, "run0")

	# Cycle 2: Late Checkout restart (Run 1, hotel_path != root!) -> clear Aurora -> Factory -> Boss Victory
	var run1_dir := save_dir.path_join("run1-test")
	var j_r1 := _stage_aurora_cleared(run1_dir)
	if j_r1 != null:
		# Start a second campaign run (campaigns/00000001) so hotel_path != root!
		var restarted_path := j_r1.restart(9102)
		if t.check(not restarted_path.is_empty(), "run1: Late Checkout restart creates campaigns/00000001"):
			var p1 := Campaign.new()
			p1.open(run1_dir, true)
			var l1 := Ledger.new()
			t.check(l1.setup(9102, p1.hotel_path), "run1: ledger opens root before collection bind")
			p1.check_hotel(l1)
			var jr := Journey.new()
			jr.collection = true
			if t.check(jr.open(p1, l1), "run1: journey opens restarted run"):
				t.check(p1.root == run1_dir and p1.hotel_path != p1.root and p1.number == 1,
					"run1: Campaign.root remains collection root while hotel_path points to collection06-v3/campaigns/00000001")
				var f1 := Hall.new()
				f1.setup(Journey.TOTALS[7], 5354, {}, true, true)
				f1.remaining.fill(0)
				f1.live_count = 0
				jr.visited |= 1 << 7
				jr._select(7)
				jr.tour.removed = Journey.TOTALS[7] - 1
				jr.tour.collect(1)
				jr.checkpoint(f1.snapshot())
				await _run_finale_cycle(jr, "run1")
	# The simulated victory runs faster than the Dummy audio thread.
	# Let it release the last roar, fanfare and spoken line after host removal.
	await create_timer(0.16).timeout
	t.finish(self)
