extends SceneTree
## Optional, separate campaign save for Windows testers. Generate into a new
## path. --check drives a disposable copy from Resume through a rematch.
## This test spends skill points and saves a win in that copy.
## godot --headless --audio-driver Dummy --script res://scripts/make_fight_pretest.gd -- --collection-06 --save-dir=<absolute path> [--check]
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = Facts.Journey
const Card = preload("res://ui/room_card.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const AMMO := 22500000
const SLOTS := ["annihilator", "chrono_singularity", ""]
const BOSS_SLOTS := ["overdrive","shock"]


func _initialize() -> void:
	var save := Fixture.arg("save-dir")
	if not save.is_absolute_path() or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or "--collection-06" not in OS.get_cmdline_user_args():
		quit(2)
		return
	if "--check" in OS.get_cmdline_user_args():
		_check.call_deferred(save)
	elif FileAccess.file_exists(save) or DirAccess.dir_exists_absolute(save):
		quit(2)
	else:
		quit(0 if _stage(save) else 1)


func _stage(save: String) -> bool:
	var j := Facts.open(save)
	if not j or not j.begin():
		return false
	# Use ordinary campaign records, purchases and stage stamps. No save is
	# read from the machine where the download is built.
	j.kit.cash = 250000000
	if not j.buy("vacuum"):
		return false
	for room in Journey.Identity.ORDER:
		if j.current != room and not j.travel(room):
			printerr("Failed to reach ", room)
			return false
		for k in 2:
			for id in ["motor", "pull", "reach", "bag", "wide", "walk", "sprint", "speed", "empty"]:
				j.buy(id)
		if not Facts.clean(j, room, 1.0) or not j.checkpoint():
			printerr("Failed to clear ", room)
			return false
		j.kit.unload()
	if not j.record_valley_cleared(AMMO):
		return false
	j.kit.cash = 130000000
	var levels := {"find":1,"annihilator":3,"chrono_singularity":2,"phantom_express":3,"typhoon_drones":3,"overdrive":2}
	for id: String in levels:
		while j.kit.level(id)<levels[id]:
			if not j.train_skill(id):
				printerr("Failed to train ",id)
				return false
	var loadout := SLOTS+BOSS_SLOTS
	for slot in loadout.size():
		if not j.fit_skill(loadout[slot],slot):
			return false
	if not j.travel(0, {}, false, Journey.FIGHT):
		return false
	j.hotel.position = Vector3(0, 0, -8.3)
	j.hotel.yaw = 0
	j.hotel.pitch = 0
	if not j.checkpoint():
		return false
	var disk := Facts.open(save)
	if not _matches(disk):
		return false
	print("PASS practice save, ", disk.kit.cash, " cash, ", disk.skill_points(), " SP, ", disk.fight_paper, " paper, ", disk.kit.belt.equipped_ids())
	return true


func _matches(j: Journey) -> bool:
	return j != null and j.current == 0 and j.last_place() == Journey.FIGHT and j.can_reach(Journey.FIGHT) \
			and j.fight_paper == AMMO and j.kit.belt.equipped_ids() == SLOTS and j.kit.level("annihilator") == 3 \
			and j.kit.level("chrono_singularity") == 2 and j.kit.level("overdrive") == 2 \
			and j.kit.belt.boss_passives() == BOSS_SLOTS and j.kit.level("shock") == 1


func _tap(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		Input.parse_input_event(key)
		await process_frame
	await process_frame


func _check(save: String) -> void:
	if not _matches(Facts.open(save)):
		quit(2)
		return
	var test := Fixture.new("fight-pretest")
	change_scene_to_file("res://main.tscn")
	await scene_changed
	while Card.busy():
		await process_frame
	var g = current_scene
	var resume: Button = g.ui.get_button("ResumeButton")
	if not test.check(resume and not resume.disabled, "sample campaign offers Resume"):
		test.finish(self)
		return
	resume.pressed.emit()
	await process_frame
	await process_frame
	if not test.check(g.mode == "play" and g.context_text() == "E  Choose a room", "Resume faces the room selector, " + g.mode + " " + g.context_text()):
		test.finish(self)
		return
	await _tap(KEY_E)
	if not test.check(g.mode == "places" and root.gui_get_focus_owner() == g.pages.menus.get_button("Visit12"), "the Proprietor is already selected"):
		test.finish(self)
		return
	await _tap(KEY_ENTER)
	var stop := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < stop and (not current_scene or current_scene.scene_file_path != Card.FACTORY or not current_scene._active or Card.busy()):
		await process_frame
	if test.check(current_scene and current_scene.scene_file_path == Card.FACTORY and current_scene._active != null, "the saved campaign enters the arena"):
		var boss = current_scene._active
		boss.skip_intro()
		var view: Dictionary = boss._hud_view()
		test.check(view.ultra_list == SLOTS.slice(0, 2) and view.ultra_build.power == 76 and view.ultra_build.rank == 1
				and view.passives == BOSS_SLOTS, "two earned Ultras and two boss passives")
		test.check(boss.cycle_ultra() == SLOTS[1] and boss._hud_view().ultra_build.power == 68, "second active retains its SP level")
		boss.press_action(&"pause")
		boss.hud().press(&"kit")
		test.check(boss.hud().fitting(), "the fight kit opens in this save")
		if boss.hud().fitting():
			boss.hud()._workshop.request_close()
		boss.hud().press(&"resume")
		boss.set_process(false)
		boss.ai_enabled = false
		boss.apply_test_damage_boss(boss.get_state().boss_max_hp * 0.5)
		for i in 150:
			boss.step(1.0 / 60)
		boss.apply_test_damage_boss(boss.get_state().boss_max_hp * 0.5)
		for i in 460:
			boss.step(1.0 / 60)
		await process_frame
		var hud = boss.hud()
		if test.check(hud.menu_kind() == &"victory" and hud._menu_buttons.has_node("KitButton"), "victory offers a kit change"):
			hud._menu_buttons.get_node("KitButton").pressed.emit()
			var shop = hud._workshop
			var earned := Facts.open(save)
			shop.open_tree("annihilator")
			shop._tree.train_button.pressed.emit()
			shop.request_close()
			for i in 240:
				if not hud.fitting():
					break
				await process_frame
			var reopened := Facts.open(save)
			test.check(reopened != null and reopened.boss_defeated and reopened.kit.items.has(Journey.CROWN)
					and reopened.kit.level("annihilator") == 4 and reopened.kit.cash == earned.kit.cash
					and reopened.skill_points()==earned.skill_points()-4, "the fourth SP level and Crown both survive reopening")
			hud._menu_buttons.get_node("FightAgainButton").pressed.emit()
			boss.skip_intro()
			view = boss._hud_view()
			test.check(boss._state == boss.FIGHT and view.ultra_id == SLOTS[0] and view.ultra_build.power == 84, "rematch applies the new tier")
		boss._close_encounter()
		current_scene.queue_free()
		await process_frame
		await create_timer(0.12).timeout
	test.finish(self)
