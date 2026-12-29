extends SceneTree
## Revisit the Works before winning. Both ways back to the Proprietor must
## carry the paper promised on defeat plus only the new pickups.
const Fixture = preload("res://verify/focused/fixture.gd")
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = Facts.Journey
const Host = preload("res://game/factory/factory_host.tscn")
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const Boss = preload("res://game/factory/boss/boss_scene.gd")
const Sounds = preload("res://game/sounds.gd")
const SHOT := 500_000
const DT := 1.0 / 60.0

var t := Fixture.new("works-reserve")
var path := Fixture.arg("save-dir")
var points := 0
var token := "%d-0123456789abcdef01234567" % OS.get_process_id()
var witness: FileAccess


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):
		quit(2)
		return
	_run.call_deferred()


## No live journey or ammo override. Reconstruct both from the save.
func _open(mode: String) -> void:
	if current_scene:
		current_scene.free()
	set_meta("factory_launch", {"mode": mode, "save_dir": path, "campaign_return": true,
			"volume": 0.0, "low_graphics": true, "reduce_motion": true})
	var host := Host.instantiate()
	root.add_child(host)
	current_scene = host


func _tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)


func _press(menu: Node, id: String) -> bool:
	var button := menu.find_child(id, true, false) as Button
	if not t.check(button and button.is_visible_in_tree() and not button.disabled, "can press " + id):
		return false
	button.pressed.emit()
	return true


func _choose(place: int) -> bool:
	var scene = current_scene._active
	var from_fight := scene is Boss
	if not from_fight:
		_tap(KEY_ESCAPE)
	var menu: Node = scene.hud() if from_fight else scene.hud.menus
	return _press(menu, "PlacesButton" if from_fight else "OtherRoomsButton") and _press(menu, "Visit%d" % place)


func _visit(place: int) -> bool:
	if not _choose(place):
		return false
	return await _arrive(place)


func _arrive(place: int) -> bool:
	for frame in 120:
		await process_frame
		if current_scene and current_scene.get("_active") is Valley and place == Journey.WORKS:
			return true
		if current_scene and current_scene.get("_active") is Boss and place == Journey.FIGHT:
			return true
		if current_scene and place == 0 and current_scene.scene_file_path == "res://main.tscn" and current_scene.mode == "play":
			return true
	return t.check(false, "arrive at place %d" % place)


func _defeat(expected: int) -> void:
	var boss: Boss = current_scene._active
	boss.set_process(false)
	boss.ai_enabled = false
	boss.skip_intro()
	t.check(boss.press_action(&"burst"), "spend a shot before losing")
	boss.apply_test_damage_player(500.0)
	for i in 240:
		boss.step(DT)
		if boss.hud().menu_kind() == &"defeat":
			break
	var words := boss.hud()._menu_body.text
	var offer := ("more shots: %d." % (expected / SHOT)) in words if expected <= 200 * SHOT else not "more shots" in words
	t.check(boss.hud().menu_kind() == &"defeat" and current_scene._campaign_journey.fight_paper == expected and offer,
			"the next attempt offers %d shots from the starting supply" % (expected / SHOT))


## Keep the floor and bag real. Whole hundreds split exactly between floors
## even on builds that round the yard and terrace separately.
func _sweep(pieces: int) -> void:
	var v: Valley = current_scene._active
	var before := v.bag
	var got := v._passive_pulse(v.player_pos, 40.0, pieces)
	t.check(got == pieces and v.bag == before + pieces and v.banks.swept() == v.bag,
			"%d new pieces leave the floor and enter the bag once" % pieces)


## Keep a real writer (and its Windows witness) alive across multiple presses.
func _hold(j: Journey) -> bool:
	var records := j.records
	witness = records._hold(token)
	var marker := records.folder.path_join(records.CLAIM).path_join(token)
	if t.check(witness != null and DirAccess.make_dir_recursive_absolute(marker) == OK and records.publishing(),
			"hold a live writer during the checkpoint"):
		return true
	_release(j)
	return false


func _release(j: Journey) -> void:
	var records := j.records
	records._release(records.folder.path_join(records.CLAIM), token)
	records._close_hold(witness, token)
	witness = null


func _refuse_once(v: Valley, shortcut := false) -> void:
	var j: Journey = current_scene._campaign_journey
	var generation := j.records.generation
	var claim := j.records.folder.path_join(j.records.CLAIM)
	var held := claim.path_join("held")
	if not t.check(DirAccess.make_dir_recursive_absolute(held) == OK, "hold the save slot for one press"):
		return
	if shortcut:
		_choose(Journey.FIGHT)
	else:
		_tap(KEY_E)
	v._physics_process(DT)
	DirAccess.remove_absolute(held)
	DirAccess.remove_absolute(claim)
	var notice := v.hud.panel.notice_panel
	var old := Facts.open(path)
	var swept := 0 if shortcut else 4_000_000
	t.check(old and old.records.generation == generation and old.fight_paper == (0 if shortcut else 120 * SHOT)
			and old.valley_swept == swept and old.kit.count == swept,
			"the previous supply and sweep survive a refused save")
	t.check(v.phase == "explore" and not v._paused and (shortcut or v.armed == 4) and v.factories_destroyed == 0
			and notice.is_visible_in_tree() and "Retry" in notice.accessibility_name and "saved" in notice.accessibility_name,
			"the player can still act and see how to retry: " + notice.accessibility_name)


func _blackout(shots: int, refuse := false) -> bool:
	var v: Valley = current_scene._active
	v.set_physics_process(false)
	# Skip the lock puzzles, then actually press the plunger and run the chain.
	for site in v.world.factories:
		v._arm(site)
	v.player_pos = Valley.Layout.SQUARE + Vector3.BACK * 2.0
	v._physics_process(DT)
	t.check(v.hud.panel.cleaned_value.text == "%d / 200 shots" % shots, "detonator preview: " + v.hud.panel.cleaned_value.text)
	_tap(KEY_E)
	v._physics_process(DT)
	t.check(v.phase == "explore" and ("Fight with %d shots" % shots) in v.hud.prompt, "confirmation: " + v.hud.prompt)
	if refuse:
		_refuse_once(v)
	_tap(KEY_E)
	for i in 800:
		v._physics_process(DT)
		if v.phase == "complete":
			break
	await process_frame
	await process_frame
	return t.check(current_scene._active is Boss, "blackout opens the fight")


func _reserve(shots: int, swept: int, where: String, disk: Journey = null) -> void:
	var b: Boss = current_scene._active
	if disk == null:
		disk = Facts.open(path)
	var paper := shots * SHOT
	t.check(b.get_state().reserve_ammo == paper and current_scene._campaign_journey.fight_paper == paper
			and disk and disk.fight_paper == paper, "%s expects %d shots, live %d / disk %d" % [
			where, shots, b.get_state().reserve_ammo / SHOT, disk.fight_paper / SHOT if disk else -1])
	t.check(disk and disk.valley_cleared and not disk.boss_defeated and disk.valley_swept == swept
			and disk.kit.count == swept and disk.skill_points() == points, where + " keeps one sweep and one Works award")


func _first_blackout() -> bool:
	_open("valley")
	points = current_scene._campaign_journey.skill_points() + 8
	if not await _blackout(20):
		return false
	_reserve(20, 0, "First blackout")
	return true


func _replays() -> void:
	if not await _first_blackout():
		return
	_defeat(50 * SHOT)
	var before: int = current_scene._campaign_journey.records.generation
	if not await _visit(Journey.WORKS) or not await _blackout(50):
		return
	_reserve(50, 0, "No-pickup replay")
	t.check(current_scene._campaign_journey.records.generation == before + 1, "one checkpoint for leaving after a loss")
	_defeat(80 * SHOT)
	if not _press(current_scene._active.hud(), "RetryButton"):
		return
	_reserve(80, 0, "Retry before closing")
	current_scene._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_reserve(80, 0, "Retry and close")
	t.check(current_scene._campaign_journey.records.generation == before + 2, "closing after Retry needs no second save")
	_open("boss")
	_reserve(80, 0, "Cold fight after two losses")

	_open("valley")
	_sweep(4_000_000)
	before = current_scene._campaign_journey.records.generation
	if not await _visit(Journey.FIGHT):
		return
	_reserve(120, 4_000_000, "Direct shortcut")
	t.check(current_scene._campaign_journey.records.generation == before + 1, "the pickup checkpoint also covers the shortcut")
	_open("boss")
	_reserve(120, 4_000_000, "Cold fight after shortcut")

	_open("valley")
	_sweep(7_500_000)
	if not await _blackout(195, true):
		return
	_reserve(195, 11_500_000, "Retrying the detonator")
	_open("boss")
	_reserve(195, 11_500_000, "Cold fight after blackout")
	_defeat(200 * SHOT)
	if not await _visit(Journey.WORKS):
		return
	_sweep(100_100)
	if not await _visit(Journey.FIGHT):
		return
	var paper := 201 * SHOT + 500
	var b: Boss = current_scene._active
	t.check(b.get_state().reserve_ammo == paper and Facts.open(path).fight_paper == paper,
			"the loss bonus stops at 200 shots but new paper still counts, down to the piece")
	_defeat(paper)
	if not _press(b.hud(), "RetryButton"):
		return
	b.skip_intro()
	t.check(b.get_state().reserve_ammo == paper, "a loss above 200 shots neither adds nor takes paper")
	b.apply_test_damage_boss(b.get_state().boss_max_hp * 0.5)
	for i in 140:
		b.step(DT)
	b.apply_test_damage_boss(b.get_state().boss_max_hp * 0.5)
	_open("valley")
	var v: Valley = current_scene._active
	t.check(current_scene._campaign_journey.boss_defeated and v.shots() == 136,
			"after victory the preview counts the floor and blasts again")
	_sweep(100_000)
	if await _visit(Journey.FIGHT):
		var won := Facts.open(path)
		t.check(current_scene._active.get_state().reserve_ammo == Valley.LIMIT and won and won.fight_paper == paper
				and won.skill_points() == points + 2, "a direct rematch has full ammo and preserves the winning reserve and SP")


func _prompt() -> void:
	# A previous, hidden prompt can still be queued for deletion this frame.
	var panel := current_scene.get("_save_prompt") as CanvasLayer if current_scene else null
	if not t.check(panel and panel.visible, "a refused checkpoint opens the save dialog"):
		return
	var retry := panel.find_child("RetrySave", true, false) as Button
	var leave := panel.find_child("LeaveUnsaved", true, false) as Button
	var focus := root.gui_get_focus_owner()
	t.check(retry and retry.is_visible_in_tree() and not retry.disabled and leave and leave.is_visible_in_tree()
			and not leave.disabled and not current_scene._active.can_process()
			and current_scene._save_error.is_visible_in_tree() and Journey.PUBLISHING in current_scene._save_error.text,
			"the save refusal explains why, pauses play and offers an explicit way out")
	t.check(retry and retry.has_focus(), "Retry save has focus, found %s" % (focus.name if focus else "none"))


## Start with the defeat menu, then make a real choice while the slot is held.
func _refused(choice: int, shots: int, close := false) -> bool:
	var boss: Boss = current_scene._active
	var j: Journey = current_scene._campaign_journey
	var before := j.records.generation
	var losses := int(j.proprietor.get("losses", 0))
	_defeat(shots * SHOT)
	if not _hold(j):
		return false
	var pressed := _press(boss.hud(), "RetryButton") if choice == Journey.FIGHT else _choose(choice)
	_prompt()
	await process_frame
	await process_frame
	_prompt()
	_tap(KEY_ENTER)
	t.check(pressed and j.records.busy and j.records.generation == before and j.fight_paper == shots * SHOT
			and j.proprietor.losses == losses + 1, "two refused writes keep exactly one loss and one bonus pending")
	_prompt()
	_release(j)
	var old := Facts.open(path)
	t.check(old and old.records.generation == before and old.fight_paper == (shots - 30) * SHOT
			and int(old.proprietor.get("losses", 0)) == losses, "the previous attempt is intact on disk")
	if close:
		root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		await process_frame
		await process_frame
		t.check(auto_accept_quit and is_instance_valid(boss) and current_scene._active == boss and not has_meta("factory_launch"),
				"window close saves once without starting a trip")
	else:
		_tap(KEY_ENTER)
		if choice != Journey.FIGHT and not await _arrive(choice):
			return false
	var disk := Facts.open(path)
	t.check(disk and disk.fight_paper == shots * SHOT and disk.proprietor.get("losses", 0) == losses + 1
			and disk.skill_points() == points and not disk.boss_defeated and not disk.kit.items.has(Journey.CROWN)
			and not has_meta("factory_notice") and disk.records.generation == before + 1,
			"recovery saves %d shots after loss %d" % [shots, losses + 1])
	if choice == Journey.FIGHT and not close:
		_reserve(shots, 0, "Recovered Try again", disk)
		t.check(is_instance_valid(boss) and current_scene._active == boss and boss.can_process()
				and not boss.hud().menu_open() and boss.get_state().attempts == 2,
				"saving releases the same attempt without restarting it twice")
	return pressed


func _refused_shortcut() -> bool:
	var j: Journey = current_scene._campaign_journey
	var before := j.records.generation
	if not _hold(j):
		return false
	_choose(Journey.FIGHT)
	_prompt()
	t.check(j.records.busy and j.records.generation == before, "the shortcut waits for the Works checkpoint")
	_release(j)
	_tap(KEY_ENTER)
	return await _arrive(Journey.FIGHT) and t.check(j.records.generation == before + 1, "one save for the shortcut")


func _close_and_decline() -> void:
	_open("boss")
	var j: Journey = current_scene._campaign_journey
	var before := j.records.generation
	_defeat(200 * SHOT)
	if not _hold(j):
		return
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_prompt()
	t.check(not auto_accept_quit and j.records.busy, "a first failure on window close gives the player a choice")
	_tap(KEY_DOWN)
	_tap(KEY_ENTER)
	await process_frame
	await process_frame
	_release(j)
	var disk := Facts.open(path)
	t.check(current_scene and current_scene.scene_file_path == "res://main.tscn" and current_scene.mode == "title"
			and not has_meta("journey_session") and disk and disk.records.generation == before
			and disk.fight_paper == 170 * SHOT and disk.proprietor.losses == 5,
			"explicitly leaving without saving keeps the previous attempt")


func _close_with_pickups() -> void:
	_open("valley")
	var v: Valley = current_scene._active
	var j: Journey = current_scene._campaign_journey
	_sweep(100_000)
	if not t.check(v._save_campaign(), "the first new shot is already saved"):
		return
	var before := j.records.generation
	_sweep(100_000)
	if not _hold(j):
		return
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_prompt()
	t.check(not auto_accept_quit and j.records.busy, "a later pickup still needs a checkpoint on close")
	_release(j)
	var prior := Facts.open(path)
	t.check(prior and prior.records.generation == before and prior.fight_paper == 171 * SHOT
			and prior.valley_swept == 100_000, "the first pickup survives the refusal")
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var disk := Facts.open(path)
	t.check(auto_accept_quit and disk and disk.records.generation == before + 1 and disk.fight_paper == 172 * SHOT
			and disk.valley_swept == 200_000 and disk.kit.count == 200_000 and disk.proprietor.losses == 5,
			"closing again saves exactly the outstanding Works pickup")


func _refusals(save: Dictionary) -> void:
	if has_meta("factory_notice"):
		remove_meta("factory_notice")
	path = t.work_dir("departures")
	Facts.place(save, path)
	_open("valley")
	if not await _blackout(20):
		return
	if not await _refused(Journey.WORKS, 50) or not await _blackout(50):
		return
	_reserve(50, 0, "Recovered no-pickup detonator")
	if not await _refused(Journey.WORKS, 80) or not await _refused_shortcut():
		return
	_reserve(80, 0, "Recovered no-pickup shortcut")
	if not await _refused(Journey.FIGHT, 110):
		return
	if not await _refused(Journey.WORKS, 140, true):
		return
	_open("boss")
	_reserve(140, 0, "Cold fight after closing on a refused trip")
	if await _refused(0, 170):
		t.check(current_scene.journey.current == 0 and Facts.open(path).current == 0,
				"retrying the trip to the Lobby reaches the Lobby")
		await _close_and_decline()
		await _close_with_pickups()


func _legacy(save: Dictionary) -> void:
	path = path.path_join("legacy")
	Facts.place(save, path)
	_open("valley")
	var v: Valley = current_scene._active
	# This old kit has Prism on C, still cooling down.
	for i in 600:
		if v.belt.ready("prism_ricochet"):
			break
		v._physics_process(DT)
	var targets := v.banks.crests(v.player_pos, v.player_pos, 12.0, 1)
	if not t.check(not targets.is_empty(), "a pile is in reach"):
		return
	v.camera.look_at(v.to_global(targets.front()))
	_tap(KEY_C)
	var taken := v.bag
	t.check(taken > 0 and v.banks.swept() == taken and "hit" in v._notice, "a full gun still reports Prism hits")
	t.check(v.shots() == 2000 and current_scene._campaign_journey.fight_paper == 0,
			"an old unnumbered supply still means a full gun")
	_refuse_once(v, true)
	if await _visit(Journey.FIGHT):
		var disk := Facts.open(path)
		t.check(current_scene._active.get_state().reserve_ammo == Valley.LIMIT and disk and disk.fight_paper == 0
				and disk.kit.count == taken and disk.valley_swept == taken, "retry saves the sweep once and keeps the legacy zero")


func _cases(saves: Dictionary) -> void:
	await _replays()
	await _legacy(saves["12-proprietor-start"])
	await _refusals(saves["11-works-start"])


func _run() -> void:
	var saves := Facts.unpack()
	if t.check(saves.has("11-works-start"), "read the archived Works start"):
		Facts.place(saves["11-works-start"], path)
		await _cases(saves)
	if current_scene:
		current_scene.free()
	await Sounds.drain(self)
	t.finish(self)
