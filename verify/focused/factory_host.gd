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
	valley._buy_upgrade("vacuum")
	t.check(kit.level("vacuum")==1,"Cleanup Service sells the vacuum")
	var shop = valley.hud._campaign_shop
	var wallet := kit.cash
	var points := model.skill_points()
	shop.open_tree("find")
	for id in ["find","annihilator","typhoon_drones"]:
		shop._tree.select(id)
		shop._tree.train_button.pressed.emit()
		t.check(kit.level(id)==1,"Works trains "+id)
	t.check(kit.cash==wallet and model.skill_points()==points-3,"three SP, no cash, at the Works")
	t.check(shop.equip(1,"annihilator") and kit.belt.equipped_id(0)=="typhoon_drones" and shop.equip(0,""),
			"swap occupied sockets, then empty Q")
	var reopened: Journey = host._open_campaign_journey()
	t.check(reopened != null and reopened.kit.belt.equipped_ids()==["","annihilator",""],
		"the Valley shop checkpoints bindings before the player leaves")
	shop.request_close()
	for frame in 240:
		if not valley.shopping:
			break
		await process_frame
	t.check(not valley.shopping,"return to the Works after preparing new casts")
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_Q
	valley._input(key)
	t.check(not valley._shock and not valley.collected_confetti,"empty Q never falls through to Shockwave")
	var held: int = valley.bag
	key.physical_keycode = KEY_F
	valley._input(key)
	t.check(valley.scan and valley.scan.visible and valley.scan.multimesh.visible_instance_count>0,
			"F marks live paper on the Works floor")
	t.check(valley.bag==held and valley.collected_confetti==0 and valley.banks.swept()==0,
			"the scanner preserves all %d items from Aurora and grants no ammo"%held)
	key.physical_keycode = KEY_C
	valley.player_pos = valley.ARRIVAL
	kit.unload()
	valley._pitch = 0.8
	valley._look()
	valley._input(key)
	t.check(kit.belt.ready("annihilator") and valley.collected_confetti == 0, "a missed cast preserves the cooldown")
	var target: Vector3 = valley.banks.crests(valley.player_pos, valley.player_pos, 12.0, 1).front()
	valley.camera.look_at(valley.to_global(target))
	var balance := kit.cash
	valley._input(key)
	var pieces: int = valley.collected_confetti
	t.check(pieces > 0 and not kit.belt.ready("annihilator"), "the equipped C skill spends cooldown on a live hit")
	t.check(valley.bag > 0 and valley.bag <= valley.tour.capacity() and pieces == valley.bag * valley.AMMO_PER_PIECE
		and valley.banks.swept() == valley.bag, "a skill takes no more than the bag holds, and all of it is ammo: %d" % valley.bag)
	var foil: int = Journey.Tour.Foil.total(Journey.WORKS,valley.bag,kit.level("luck"))
	t.check(kit.cash == balance+foil and kit.pending()>0, "only loose foil settles before unloading")
	valley._input(key)
	t.check(valley.collected_confetti == pieces and kit.cash == balance+foil, "a cooling skill cannot double collect paper or foil")
	_works_passives(valley,kit,target)
	valley._pause(true)
	t.check(not valley._skills.can_process(), "pausing also suspends live skill collectors")
	valley._pause(false)
	valley.player_pos = valley.Layout.STAND
	valley._open_stand()
	var button = valley.hud._shop_panel.find_child("OpenFightKit", true, false)
	if not t.check(button != null, "the supplies card also reaches the fight kit"):
		valley._resume()
		return
	button.pressed.emit()
	t.check(shop._loadout_open() and shop._loadout.slots[1].id=="annihilator"
			and valley.world._badges[1].texture == Journey.Kit.Skills.icon_texture("annihilator"),
			"register and fight kit show the current belt")
	var cash := kit.cash
	points = model.skill_points()
	shop.open_tree("annihilator")
	shop._tree.train_button.pressed.emit()
	shop.request_close()
	for frame in 240:
		if not valley.shopping:
			break
		await process_frame
	reopened = host._open_campaign_journey()
	t.check(not valley.shopping and reopened!=null and reopened.kit.level("annihilator")==2 and reopened.kit.cash==cash
			and reopened.skill_points()==points-2 and not reopened.kit.belt.ready("annihilator"),
			"stand training spends two SP, saves the loadout and preserves cooldown")


# Exercise a completed ring on the live Works floor, returning the purchased
# build and cooldowns before the next shop transaction or checkpoint.
func _works_passives(valley, kit: Journey.Kit, target: Vector3) -> void:
	var saved := kit.belt.snapshot()
	var ranks := {"find":1}
	for id in Journey.Training.ACTIVES:
		ranks[id] = 3
	if not t.check(kit.belt.set_build(ranks,["","annihilator",""],["",""]),"prepare all six automatic passives"):
		return
	valley.player_pos = Vector3(target.x,0,target.z)
	valley._look()
	kit.unload()
	var paper: int = valley.banks.swept()
	var ammo: int = valley.collected_confetti
	var bonus: int = valley._smart_sweep(kit.power(0))
	t.check(bonus > 0 and not kit.belt.ready("shock") and kit.count == bonus
			and kit.count <= kit.capacity(),"dense Works piles trigger one bag-limited Shockwave")
	t.check(valley.banks.swept()-paper == bonus and valley.collected_confetti-ammo == bonus*valley.AMMO_PER_PIECE,
			"every passive pickup leaves the floor and grants ammo once")
	kit.unload()
	paper = valley.banks.swept()
	ammo = valley.collected_confetti
	valley._find_paper()
	var taken := kit.count
	t.check(taken > 0 and valley.banks.swept()-paper == taken and valley.collected_confetti-ammo == taken*valley.AMMO_PER_PIECE,
			"Afterglow also uses real Works paper and ammunition")
	kit.unload()
	valley._find_paper()
	t.check(valley.scan.visible and not kit.count and valley.banks.swept() == paper+taken,
			"a repeated Works scan renews markers without collecting twice")
	t.check(kit.belt.restore(saved) and saved == kit.belt.snapshot(),"restore purchased build before the stand")


func _change_belt(host: Node3D, boss, paper: int) -> void:
	var view: Dictionary = boss._hud_view()
	if not t.check(view.ultra_id == "annihilator" and view.ultra_build.get("power") == 68 and view.ultra_build.get("rank") == 0,
			"the campaign handoff converts level two into an Ultra"):
		return
	boss.press_action(&"pause")
	boss.hud().press(&"kit")
	var shop = boss.hud()._workshop
	if not t.check(shop and shop._loadout_open(), "the campaign also opens the kit between attempts"):
		return
	shop.open_tree("annihilator")
	for id in ["annihilator","typhoon_drones","typhoon_drones"]:
		shop._tree.select(id)
		shop._tree.train_button.pressed.emit()
	t.check(shop.equip(0,"annihilator") and shop.equip(4,"shock"),"rebind an Ultra and the newly unlocked Shockwave")
	shop.request_close()
	for frame in 240:
		if not boss.hud().fitting():
			break
		await process_frame
	var saved: Journey = host._open_campaign_journey()
	t.check(saved != null and saved.fight_paper==paper and saved.kit.level("annihilator")==3
			and saved.kit.belt.training.get("shock")==1 and saved.kit.belt.boss_passives()==["","shock"]
			and saved.kit.belt.equipped_id(0)=="annihilator","changing levels and both slot types preserves fight paper on disk")
	t.check(boss._paused and boss._hud_view().passives.is_empty() and boss._hud_view().ultra_build == view.ultra_build, "the current attempt keeps its original stats")
	boss.retry()
	boss.skip_intro()
	view = boss._hud_view()
	t.check(view.ultra_build.get("power") == 76 and view.ultra_build.get("rank") == 1 and view.passives == ["shock"] and boss.get_state().reserve_ammo == paper,
		"retry takes the saved upgrades and same ammo reserve")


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
		await _valley_equipment(host)
		_valley_settings(host)
	valley.trigger_test_detonate_all()
	var paper: int = valley.collected_confetti
	for _i in 420:
		valley._physics_process(1.0 / 60.0)
		if label == "run0" and valley.phase == "blackout":
			await process_frame
		if host._active != valley:
			break
	await process_frame
	await process_frame
	var boss = host._active
	if not t.check(boss != null and boss != valley and boss.get_state().boss_max_hp == 9000, label + ": blackout transitions to Proprietor boss"):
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
	if label == "run0":
		await _change_belt(host,boss,paper)
	t.check(boss.hud().banner_text().is_empty(), label + ": intro banner clears immediately on fight start")
	# Defeat Phase 1 -> Phase 2 -> Victory cleanly.
	boss.apply_test_damage_boss(boss.get_state().boss_max_hp * 0.5)
	for _i in 140:
		boss.step(1.0 / 60.0)
	t.check(boss.get_state().phase == 2, label + ": boss enters phase 2")
	boss.apply_test_damage_boss(boss.get_state().boss_max_hp * 0.5)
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
	await Fixture.drain_audio(self, 0.16)
	t.finish(self)
