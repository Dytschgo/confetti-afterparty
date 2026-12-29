extends SceneTree
## Refuse real publications at the two points where the finale can grant SP.
## Run headless with Dummy audio and -- --save-dir=<new, disposable folder>.
const Fixture = preload("res://verify/focused/fixture.gd")
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = Facts.Journey
const Host = preload("res://game/factory/factory_host.tscn")
const Boss = preload("res://game/factory/boss/boss_scene.gd")
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const Notice = preload("res://ui/skill_point_notice.gd")
const Sounds = preload("res://game/sounds.gd")
const DT := 1.0 / 60.0
const WORKS_AWARDS := [[2,8],[2,8],[2,8],[2,8]]
var t := Fixture.new("finale-saves")
var token := "%d-0123456789abcdef01234567" % OS.get_process_id()
var held: FileAccess

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):
		quit(2)
		return
	_run.call_deferred()

# A live writer, including its open Windows witness. Release just our claim.
func _hold(j: Journey) -> bool:
	var records := j.records
	var claim := records.folder.path_join(records.CLAIM)
	held = records._hold(token)
	if held == null:
		return false
	if DirAccess.make_dir_recursive_absolute(claim.path_join(token)) != OK:
		records._close_hold(held,token)
		return false
	if records.publishing():
		return true
	_release(j)
	return false

func _release(j: Journey) -> void:
	var records := j.records
	records._release(records.folder.path_join(records.CLAIM),token)
	records._close_hold(held,token)
	held = null

func _press(code: Key) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		root.push_input(key,true)

func _blackout(v: Valley) -> int:
	v.set_physics_process(false)
	var piles := v.banks.crests(v.player_pos,v.player_pos,24.0,1)
	if not t.check(not piles.is_empty(), "the Works entrance has paper"):
		return 0
	v.player_pos = Vector3(piles[0].x,0,piles[0].z)
	v._look()
	_press(KEY_F)
	var swept := v.banks.swept()
	v.trigger_test_detonate_all()
	var paper := v.collected_confetti
	for i in 180:
		v._physics_process(DT)
		if v.phase == "blackout":
			break
	if not t.check(v.phase == "blackout" and swept > 0 and swept < 25_000_000
			and paper == swept*5+10_000_000, "detonations and Afterglow reserve %d pieces below 25%%" % paper):
		return 0
	return paper

func _prompt(host: Node) -> bool:
	var retry := host.find_child("RetrySave",true,false) as Button
	var leave := host.find_child("LeaveUnsaved",true,false) as Button
	return t.check(retry != null and retry.is_visible_in_tree() and retry.has_focus()
		and leave != null and leave.is_visible_in_tree() and not leave.disabled
		and not host._active.can_process(), "retry has focus, leaving is available and play waits")

func _fight(b: Boss, ticks: int) -> void:
	b.set_process(false)
	b.ai_enabled = false
	b.skip_intro()
	b.apply_test_damage_boss(b.get_state().boss_max_hp * 0.5)
	for i in ticks:
		b.step(DT)
	t.check(b.get_state().phase == 2, "reach the second half")

func _last_blow(b: Boss) -> float:
	var result := {}
	b.victory_reached.connect(func(summary): result.merge(summary),CONNECT_ONE_SHOT)
	b.apply_test_damage_boss(b.get_state().boss_max_hp * 0.5)
	return snappedf(result.get("time_seconds",0.0),0.1)

func _cold_win(path: String, paper: int, seconds: float) -> void:
	var disk := Facts.open(path)
	if not t.check(disk != null, "cold reopen after winning"):
		return
	t.check(disk.valley_cleared and disk.fight_paper == paper and disk.boss_defeated
		and disk.kit.items.has(Journey.CROWN) and disk.skill_points() == 10,
		"cold clear, reserve, Crown and 10 SP, got %s" % [[disk.valley_cleared,disk.fight_paper,disk.boss_defeated,disk.skill_points()]])
	t.check(seconds > 0.0 and is_equal_approx(disk.proprietor.get("win",{}).get("time_seconds",0.0),seconds),
		"the plaque keeps the winning time of %.1f s" % seconds)

func _play(save: Dictionary, scenario: String) -> void:
	var path := t.work_dir(scenario)
	Facts.place(save,path)
	set_meta("factory_launch", {"mode":"valley","save_dir":path,"campaign_return":true,
		"low_graphics":true,"reduce_motion":true,"volume":0.0})
	var host := Host.instantiate()
	root.add_child(host)
	current_scene = host
	var j: Journey = host._campaign_journey
	var v := host._active as Valley
	if not t.check(j != null and v != null and not j.valley_cleared and not j.boss_defeated
			and j.skill_points() == 0, "open an archived pre-blackout campaign"):
		return
	var awards := []
	var publications := []
	var records := j.records
	j.skill_points_earned.connect(func(_reason,amount,balance):
		awards.append([amount,balance])
		publications.append(records.generation))
	var paper := _blackout(v)
	if not paper:
		return
	var retry_clear := scenario in ["blackout","retry"]
	if retry_clear:
		# Let the host prepare the arena behind the portrait, as in play.
		await process_frame
		await process_frame
	var before := j.records.generation
	var reject_clear := retry_clear or scenario == "close"
	if reject_clear and not t.check(_hold(j), "a live publisher blocks the blackout"):
		return
	for i in 260:
		v._physics_process(DT)
		if v.phase == "complete":
			break
	if reject_clear:
		_release(j)
		t.check(j.records.busy and j.records.generation == before and not j.valley_cleared and j.skill_points() == 0
			and awards.is_empty() and j.get_meta(Notice.QUEUE).is_empty(),
			"no Works awards on refusal, got %s" % [awards])
	await process_frame
	await process_frame
	if reject_clear:
		t.check(host._active == v, "a blocked blackout cannot start combat")
		var prior := Facts.open(path)
		t.check(prior and prior.records.generation == before and not prior.valley_cleared
			and prior.fight_paper == 0 and prior.skill_points() == 0,
			"refusal leaves the pre-blackout save playable")
		if not _prompt(host):
			return
		if scenario == "close":
			root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			await process_frame
			await process_frame
			var disk := Facts.open(path)
			t.check(auto_accept_quit and host._active == v and disk and disk.valley_cleared
				and disk.fight_paper == paper and disk.skill_points() == 8 and not disk.boss_defeated
				and disk.records.generation == before+1 and awards == WORKS_AWARDS,
				"closing retries the clear once without entering combat")
			return
		_press(KEY_ENTER)
		await process_frame
		await process_frame
	var b := host._active as Boss
	if not t.check(b != null and b.get_state().reserve_ammo == paper, "boss receives the original reserve"):
		return
	t.check(awards == WORKS_AWARDS and j.records.generation == before+1 and publications.count(before+1) == 4,
		"one published Works clear awards 8 SP")
	var notice := host.find_child("SkillPointNotice",true,false) as Notice
	notice._process(0.1)
	t.check(notice.visible and notice.said.get("title") == "+8 skill points", "Works notice after publication")
	notice._process(3.0)
	_fight(b,180)
	var retry_win := scenario in ["kit","retry"]
	var reject_win := retry_win or scenario == "victory"
	if reject_win and not t.check(_hold(j), "a live publisher blocks the victory"):
		return
	var seconds := _last_blow(b)
	if reject_win:
		_release(j)
		t.check(j.records.busy and j.records.generation == before+1 and not j.boss_defeated
			and not j.kit.items.has(Journey.CROWN) and not j.proprietor.has("win")
			and j.skill_points() == 8 and awards == WORKS_AWARDS
			and j.get_meta(Notice.QUEUE).is_empty() and not has_meta("factory_notice"),
			"no victory award on refusal, got %s" % [awards])
		var prior := Facts.open(path)
		t.check(prior and prior.records.generation == before+1 and prior.valley_cleared
			and prior.fight_paper == paper and prior.skill_points() == 8
			and not prior.boss_defeated and not prior.kit.items.has(Journey.CROWN) and not prior.proprietor.has("win"),
			"the last published save still has the Works paper and no win")
		if not _prompt(host):
			return
		if retry_win:
			_press(KEY_ENTER)
			t.check(b.can_process(), "retry releases the saved victory")
		else:
			# Deliver the engine notification without terminating this test process.
			root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			t.check(auto_accept_quit, "close still exits after retrying the win")
	notice._process(0.1)
	t.check(notice.visible and notice.said.get("title") == "+2 skill points" and has_meta("factory_notice"),
		"victory notice and Crown after publication")
	notice._process(3.0)
	j.refresh_skill_points()
	t.check(awards == WORKS_AWARDS + [[2,10]] and j.get_meta(Notice.QUEUE).is_empty()
		and j.records.generation == before+2 and publications.back() == before+2,
		"two publications and no duplicate awards")
	_cold_win(path,paper,seconds)
	if scenario == "kit":
		await _change_slot(b,j,awards)
	elif not reject_win or scenario == "retry":
		await _rematch(host,seconds,awards,scenario == "normal")

func _change_slot(b: Boss, j: Journey, awards: Array) -> void:
	for tick in 480:
		b.step(DT)
		if b.hud().menu_kind() == &"victory":
			break
	var kit := b.hud().find_child("KitButton",true,false) as Button
	if not t.check(kit != null and kit.is_visible_in_tree(), "the saved victory offers a kit change"):
		return
	kit.pressed.emit()
	var shop := b.hud()._workshop
	if not t.check(shop != null and j.kit.belt.boss_passives()[0] != "magnet" and shop.equip(3,"magnet"),
			"save a new boss passive before Continue"):
		return
	shop.request_close()
	for tick in 240:
		if not b.hud().fitting():
			break
		await process_frame
	var lobby := b.hud().find_child("ContinueButton",true,false) as Button
	if not t.check(lobby != null and lobby.is_visible_in_tree(), "the victory menu returns"):
		return
	lobby.pressed.emit()
	for tick in 600:
		await process_frame
		if current_scene and current_scene.scene_file_path == "res://main.tscn" and current_scene.is_node_ready():
			break
	var disk := Facts.open(j.profile.root)
	t.check(current_scene and current_scene.scene_file_path == "res://main.tscn" and current_scene.mode == "play"
		and disk and disk.current == 0 and disk.valley_cleared and disk.fight_paper == j.fight_paper
		and disk.kit.belt.boss_passives()[0] == "magnet" and disk.boss_defeated and disk.kit.items.has(Journey.CROWN)
		and disk.skill_points() == 10 and awards == WORKS_AWARDS + [[2,10]] and j.get_meta(Notice.QUEUE).is_empty(),
		"changing a slot and returning to the Lobby do not award the Crown again")

func _rematch(host: Node, seconds: float, awards: Array, decline: bool) -> void:
	var b := host._active as Boss
	var j: Journey = host._campaign_journey
	var before := j.records.generation
	var path := j.profile.root
	var paper := j.fight_paper
	# A faster rematch must not replace the plaque until its own save succeeds.
	b.menu_action(&"fight_again")
	_fight(b,140)
	if not t.check(_hold(j), "block a better win"):
		return
	var faster := _last_blow(b)
	t.check(faster < seconds and j.records.busy and is_equal_approx(j.proprietor.get("win",{}).get("time_seconds",0.0),seconds),
		"the earlier win still stands during refusal")
	await process_frame
	await process_frame
	if not _prompt(host):
		_release(j)
		return
	_press(KEY_ENTER)
	t.check(j.records.busy and j.records.generation == before and auto_accept_quit,
		"a second refusal keeps the save intact and window close available")
	if not decline:
		_release(j)
		_press(KEY_ENTER)
		t.check(j.records.generation == before+1 and awards == WORKS_AWARDS + [[2,10]]
			and j.get_meta(Notice.QUEUE).is_empty() and b.can_process(),
			"retry releases the victory screen without paying for the Crown twice")
		_cold_win(path,paper,faster)
	else:
		root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		t.check(auto_accept_quit and j.records.busy, "a still-blocked close returns without trapping the player")
		_press(KEY_DOWN)
		_press(KEY_ENTER)
		await process_frame
		await process_frame
		_release(j)
		t.check(current_scene != null and current_scene.scene_file_path == "res://main.tscn" and current_scene.mode == "title"
			and not has_meta("journey_session"), "declining leaves for the main menu without the unsaved result")
		_cold_win(path,paper,seconds)

func _run_scenarios(scenarios: Array) -> void:
	var save: Dictionary = Facts.unpack().get("11-works-start",{})
	if not t.check(not save.is_empty(), "read the archived Works start"):
		t.finish(self)
		return
	for scenario in scenarios:
		if has_meta("factory_notice"):
			remove_meta("factory_notice")
		await _play(save,scenario)
		if current_scene:
			current_scene.free()
		await Sounds.drain(self)
	t.finish(self)

func _run() -> void:
	await _run_scenarios(["blackout","close","victory","kit","normal"])
