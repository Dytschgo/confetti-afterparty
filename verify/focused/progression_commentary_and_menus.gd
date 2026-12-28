extends SceneTree
## Hard regression guard covering:
## 1) Fresh Collection 06 Lobby progression baseline (exact 18 starting bag, $0 cash, By hand, $108 vac)
## 2) Opening Cleaner & Narrator commentary + subtitles on a brand-new game
## 3) Opening commentary preserved after New Game restart even when permanent wall items (skate/remote/keys) carry over
## 4) Campaign story-beat subtitles in ShiftSubtitles
## 5) Shared Settings controls and a full Clean Slate through the title confirmation
## 6) Beloved original Lobby hand-pickup, vacuum, and UI menu foley WAV integrity
const Old = preload("res://verify/focused/old_perks.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const MainScene = preload("res://main.tscn")
const Sounds = preload("res://game/sounds.gd")
const Field = preload("res://game/paper_field.gd")
const BagLadder = preload("res://game/campaign/bag_ladder.gd")
const Supplies = preload("res://game/campaign/supplies.gd")
const Trial = preload("res://game/campaign/upgrade_trials.gd")
const CleanerVoice = preload("res://game/cleaner_voice.gd")
const NarratorVoice = preload("res://game/narrator_voice.gd")
const ShiftSubtitles = preload("res://ui/shift_subtitles.gd")
const SettingsPanel = preload("res://ui/settings_panel.gd")
const Journey = preload("res://game/campaign/journey.gd")
const SETTINGS := {
	"Sound": {"VolumeSlider": "volume", "MusicSlider": "music_gain", "EffectsSlider": "effects_gain", "VoiceSlider": "voice_gain",
		"NarratorSlider": "narrator_gain", "CleanerSlider": "cleaner_gain", "SubtitlesToggle": "subtitles"},
	"Picture": {"WindowChoice": "window", "TextChoice": "text_size", "ScaleSlider": "render_scale", "FovSlider": "fov", "VSyncToggle": "vsync",
		"LimitChoice": "max_fps", "LowGraphicsToggle": "low_graphics", "ReduceMotionToggle": "reduce_motion"},
	"Controls": {"SensitivitySlider": "sensitivity", "StickSlider": "stick_speed", "InvertToggle": "invert_y"},
}

const ORIGINAL_FOLEY_SHA256 := {
	"hand_paper.wav": "66f9fc64045359b36fff455bdb93a2ae2058f5263f0a420bddd108b64b1187b3",
	"hand_paper_02.wav": "32100f84c121fdf79391deafd43c0cc88d4c9ae6976120b3e5a1b948b7377915",
	"hand_paper_03.wav": "a02c64b283e67014c3ea2561d325c1671630cab0debe4618d1671ec3d79493a1",
	"vac_start.wav": "ae031a475b023dc7dd9402ca1a1e46ab513e54329aeaaeacfdd3da7631a8baa6",
	"vac_stop.wav": "e981fa11747fecb09a12e755decca3085447d4f6f00c60dd79ae807a9c8242b9",
	"vac_idle.wav": "f6461db5d8df09e0e27655688bf94065ed12a5cde614c7d0bd9d3ec8d4efba79",
	"vac_loaded.wav": "554c7f5fbda4db790bb932519f91cb2d9e42f54a76c0f86a09b0f2c64e803aff",
	"vac_paper.wav": "d269a940c03117ed155703874e9922fcc90b78d77051cd5e94cdbba6e4bee7d0",
	"ui_click.wav": "56f855ccf1a3b9f26d6714f81933b2c4e5533f5eacfdeebe1a580afb2a1bb24e",
	"ui_focus.wav": "b8af1d12ab9c34fb8bb3589ff9cf35e1f2057a3e073a2bfbfd421e5fc01f1798",
	"ui_back.wav": "7d0b109e26edf4561d86d59b3abd565cced60fa4762a1f6fe8f3259b2ecbdaf5",
}

var t := Fixture.new("progression-commentary-and-menus")


func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	_run.call_deferred(path)


func _run(_save_dir: String) -> void:
	_check_foley_integrity()
	_check_story_subtitles()
	await _check_fresh_lobby_and_menus()
	# Clean Slate opens a new, audible Lobby on the last test frame.
	await Sounds.drain(self)
	t.finish(self)


func _check_foley_integrity() -> void:
	for filename: String in ORIGINAL_FOLEY_SHA256:
		var path := "res://assets/audio/foley/" + filename
		var abs_path := ProjectSettings.globalize_path(path)
		var digest := FileAccess.get_sha256(abs_path)
		t.check(digest == ORIGINAL_FOLEY_SHA256[filename],
			"original beloved foley preserved for " + filename)


func _check_story_subtitles() -> void:
	var cleaner := CleanerVoice.new()
	var narrator := NarratorVoice.new()
	var subs := ShiftSubtitles.new()
	root.add_child(cleaner)
	root.add_child(narrator)
	root.add_child(subs)
	cleaner.set_active(true)
	narrator.set_active(true)
	narrator.play_story(&"story_aurora_door")
	subs.update_voices(true, cleaner, narrator)
	t.check(subs.visible and subs.speaker.text == "Narrator"
		and subs.line.text == NarratorVoice.STORY[&"story_aurora_door"],
		"ShiftSubtitles renders Narrator campaign story beat")
	narrator.clear()
	cleaner.play_story(&"story_winter")
	subs.update_voices(true, cleaner, narrator)
	t.check(subs.visible and subs.speaker.text == "Cleaner"
		and subs.line.text == CleanerVoice.STORY[&"story_winter"],
		"ShiftSubtitles renders Cleaner campaign story beat")
	cleaner.queue_free()
	narrator.queue_free()
	subs.queue_free()


func _check_settings(host: Node, settings: Dictionary, context: String) -> void:
	var panel := host.find_child("SettingsPanel", true, false) as SettingsPanel
	if not t.check(panel != null and panel.is_visible_in_tree(), context + " uses the shared SettingsPanel"):
		return
	t.check(root.gui_get_focus_owner() == panel.volume, context + " focuses volume first")
	for page: String in SETTINGS:
		panel.open(page)
		_check_page(host, panel, SETTINGS[page], settings, "%s %s" % [context, page])
	panel.open("Sound")


func _check_page(host: Node, panel: SettingsPanel, ids: Dictionary, settings: Dictionary, context: String) -> void:
	var back := host.find_child("BackButton", true, false) as Control
	var previous := panel._tabs[panel.page] as Control
	t.check(back.get_node_or_null(back.focus_neighbor_bottom) == previous, context + " starts at its tab")
	for id: String in ids:
		var control := panel.find_child(id, true, false) as Control
		if not t.check(control != null and control.is_visible_in_tree() and not control.accessibility_name.is_empty(),
				context + " exposes " + id):
			continue
		var expected: Variant = SettingsPanel.Options.read(settings, ids[id])
		if id.ends_with("Slider"):
			t.check(control is HSlider and is_equal_approx((control as HSlider).value, float(expected)), context + " restores " + id)
		elif id.ends_with("Choice"):
			t.check(control.value() == expected, context + " restores " + id)
		else:
			t.check(control is CheckButton and (control as CheckButton).button_pressed == expected, context + " restores " + id)
		if id in ["NarratorSlider", "CleanerSlider"]:
			var mark := control.get_node_or_null("UnityMark") as Label
			t.check(mark != null and mark.text == "100%", context + " marks unity on " + id)
		t.check(previous != null and previous.get_node_or_null(previous.focus_neighbor_bottom) == control,
			context + " focus reaches " + id)
		previous = control
	# The keys follow the sliders: every one is on the way to Back.
	for i in panel._keys.size() + 1 if panel.page == "Controls" else 0:
		previous = previous.get_node_or_null(previous.focus_neighbor_bottom) as Control
	t.check(previous != null and previous.get_node_or_null(previous.focus_neighbor_bottom) == back,
		context + " focus wraps through Back")


func _check_fresh_lobby_and_menus() -> void:
	t.check(BagLadder.BASE[0] == 18 and BagLadder.BASE[1] == 100, "bag ladder starts at exact 18 -> 100")
	t.check(Supplies.COSTS["vacuum"][0] == 108 and Trial.COSTS["vacuum"][0] == 108, "Lobby Vac costs exact $108")
	var scene := MainScene.instantiate()
	root.add_child(scene)
	for _i in 6:
		await process_frame
	# 1. Title screen + Settings parity check before starting
	t.check(scene.mode == "title" and scene.journey != null, "fresh launch opens on Title with connected Journey")
	t.check(scene.ledger.capacity() == 18 and scene.journey.kit.capacity() == 18,
		"fresh campaign starts with exact 18 bag slots (never 40/42)")
	t.check(scene.ledger.cash == 0 and scene.ledger.bag == 0 and scene.ledger.level("vacuum") == 0,
		"fresh campaign starts with $0 cash, 0 bag, By hand")
	t.check(scene.ledger.fields[0].left == Field.LOBBY, "fresh Lobby starts with full 520 confetti")
	scene._menu_action("settings")
	await process_frame
	t.check(scene.mode == "settings", "Title Settings opens cleanly")
	_check_settings(scene.ui._screens["settings"], scene.ledger.settings, "Title")
	var sensitivity := scene.ui.find_child("SensitivitySlider", true, false) as HSlider
	sensitivity.value = 1.5
	t.check(is_equal_approx(scene.ledger.settings.sensitivity, 1.5), "Title sensitivity reaches the ledger")
	var sub_toggle := scene.ui.find_child("SubtitlesToggle", true, false) as CheckButton
	var rm_toggle := scene.ui.find_child("ReduceMotionToggle", true, false) as CheckButton
	t.check(sub_toggle != null and sub_toggle.button_pressed == true, "Title Settings exposes Subtitles toggle (default On)")
	t.check(rm_toggle != null and rm_toggle.button_pressed == false, "Title Settings exposes Reduce motion toggle (default Off)")
	sub_toggle.button_pressed = false
	t.check(scene.ledger.settings.get("subtitles", true) == false, "Title Settings Subtitles toggle updates ledger")
	sub_toggle.button_pressed = true
	rm_toggle.button_pressed = true
	t.check(scene.ledger.settings.get("reduce_motion", false) == true, "Title Settings Reduce motion toggle updates ledger")
	rm_toggle.button_pressed = false
	scene._menu_action("back")
	await process_frame
	t.check(scene.mode == "title", "Back from Title Settings returns to Title")
	# Confirm New Game dialog copy explicitly explains permanent wall carry-over
	var confirm_body := ""
	for lbl in scene.ui._screens["confirm_new"].find_children("*", "Label", true, false):
		confirm_body += " " + (lbl as Label).text
	var confirm_all := confirm_body
	for key in scene.ui._screens["confirm_new"].find_children("*", "Button", true, false):
		confirm_all += " " + (key as Button).text + " " + (key as Button).accessibility_name
	t.check("Keep my collectibles" in confirm_all and "Erase everything" in confirm_all,
		"Confirm New Game dialog explains carry-over and the full reset")

	# 2. Click New Game -> verify BOTH Cleaner AND Narrator opening commentary + subtitles!
	scene._menu_action("new_game")
	for _i in 3:
		await process_frame
	t.check(scene.mode == "play" and scene.started and scene._greeted, "New Game enters Lobby cleanly")
	t.check(scene.ledger.capacity() == 18, "Lobby play begins at exact 18 bag capacity")
	t.check(scene.cleaner_voice.pending_id == &"start", "Cleaner opening line (&'start') queued")
	t.check(scene.narrator_voice.pending_id == &"hand_pickup", "Narrator opening line (&'hand_pickup') queued")
	t.check(scene.narrator_voice.seen.is_empty(), "No opening narrator lines prematurely marked seen")
	var cleaner_spoke := false
	var cleaner_sub := false
	for _step in 30:
		scene._process(0.05)
		await process_frame
		if scene.cleaner_voice.speaker.playing:
			cleaner_spoke = true
		if scene.pages.subtitles.visible and scene.pages.subtitles.speaker.text == "Cleaner" \
				and scene.pages.subtitles.line.text == ShiftSubtitles.CLEANER[&"start"]:
			cleaner_sub = true
			break
	t.check(cleaner_spoke and cleaner_sub, "Cleaner opening voice plays and renders subtitle on fresh start")
	# Simulate Cleaner clip finishing -> Narrator hand_pickup must immediately follow and show subtitle!
	scene.cleaner_voice.speaker.stop()
	var narrator_spoke := false
	var narrator_sub := false
	for _step in 65:
		scene._process(0.05)
		await process_frame
		if scene.narrator_voice.current_id == &"hand_pickup" and scene.narrator_voice.speaker.playing:
			narrator_spoke = true
		if scene.pages.subtitles.visible and scene.pages.subtitles.speaker.text == "Narrator" \
				and scene.pages.subtitles.line.text == NarratorVoice.LINES[&"hand_pickup"].text:
			narrator_sub = true
			break
	t.check(narrator_spoke and narrator_sub, "Narrator opening voice (&'hand_pickup') plays and renders subtitle after Cleaner")
	_check_first_bag(scene)

	# 3. Restart New Game AFTER permanent wall collectibles (skate + remote + 9 keys) exist:
	#    Bag reflects 18 + 24 = 42, AND Narrator opening commentary MUST NOT be silenced!
	scene.journey.kit.items["skate"] = true
	scene.journey.kit.items["remote"] = true
	for k in BagLadder.KEY_IDS:
		scene.journey.kit.items[k] = true
	var restart_path: String = scene.journey.restart(4819)
	t.check(not restart_path.is_empty(), "restart with permanent wall collectibles succeeds")
	scene.queue_free()
	await process_frame
	await process_frame
	set_meta("start_lobby", restart_path)
	var s2 := MainScene.instantiate()
	root.add_child(s2)
	current_scene = s2
	for _i in 4:
		await process_frame
	t.check(s2.mode == "play" and s2._greeted, "restarted New Game enters Lobby cleanly")
	t.check(s2.ledger.capacity() == 42, "permanent wall skate (+15) + 9 keys (+9) deterministically adds +24 to base 18 (=42)")
	t.check(s2.narrator_voice.seen.is_empty(),
		"carried-over permanent skate/remote wall items MUST NOT silence opening Narrator tutorial lines")
	t.check(s2.cleaner_voice.pending_id == &"start" and s2.narrator_voice.pending_id == &"hand_pickup",
		"restarted Lobby still queues BOTH Cleaner &'start' AND Narrator &'hand_pickup'")
	await _check_clean_slate()
	if current_scene:
		current_scene.queue_free()
	await process_frame


func _check_first_bag(scene) -> void:
	var ledger = scene.ledger
	var kit: Supplies = scene.journey.kit
	var pose: Vector3 = ledger.position
	var pitch: float = ledger.pitch
	t.check(not scene.aim_indicator.visible and "look down" in scene.context_text(),
		"fresh view teaches aiming while the floor is out of reach")
	ledger.pitch = -0.85
	scene.update_pose()
	scene._physics_process(1.0/60.0)
	scene._process(1.0/60.0)
	t.check(scene.pages.hand_aim.visible and "LMB" in scene.context_text(),
		"aiming within reach reveals the hand sight and pickup control")
	scene.collect_wait = 0.4
	scene._process(0.01)
	t.check(scene.pages.hand_aim._progress > 0.0 and scene.pages.hand_aim._progress < 1.0,
		"the sight follows actual hand recovery")
	ledger.settings.reduce_motion = true
	scene._process(0.01)
	t.check(scene.pages.hand_aim._progress == 0.0, "reduced motion keeps a static recovery ring")
	ledger.settings.reduce_motion = false
	scene.collect_wait = 0.0
	kit.levels.vacuum = 1
	kit.count = kit.capacity()
	scene._pickup_pressed = true
	scene._physics_process(1.0/60.0)
	scene._process(0.01)
	t.check(not scene.sound._held and not scene.tool_animation.suction_active and not scene.pages.hand_aim.visible,
		"full bags cannot spin up the motor or show hand feedback")
	t.check(scene.pages.arrow.visible and scene.pages.arrow._direction.x < 0.0,
		"full bag points left to the station from spawn")
	var mat: Vector2 = scene.venue.station_approach()
	ledger.position = Vector3(mat.x, 0.0, mat.y)
	scene.update_pose()
	scene._process(0.01)
	t.check(scene.near_station() and not scene.pages.arrow.visible and "Unload" in scene.context_text(),
		"station prompt replaces the turn cue in reach")
	kit.count = 0
	kit.levels.vacuum = 0
	scene._pickup_pressed = false
	scene.narrator_voice.skip()
	var field = ledger.fields[0]
	for sale in 6:
		for i in field.points.size():
			if ledger.bag_full():
				break
			if field.alive[i]:
				ledger.take(field.points[i])
		scene.interact()
		scene._advance_unload(ledger.unload_duration + 0.05)
	t.check(kit.cash == 108 and "Buy the Lobby Vac" in scene.objective_text(),
		"the sixth hand payout gives the shop hint immediately")
	# An explicit save directory without --collection-06 starts the classic
	# campaign. Its reminder plays sooner, but a quick visit still retires it.
	var collection := Fixture.flag("collection-06")
	t.check(scene.journey.collection == collection and is_equal_approx(
		scene.narrator_voice.delay_left, 2.0 if collection else 0.45),
		"the Lobby Vac reminder uses the requested campaign's delay")
	scene.narrator_voice.update(1.5 if collection else 0.35)
	t.check(scene.narrator_voice.pending_id == &"buy_vacuum" and not scene.narrator_voice.is_speaking(),
		"players following the prompt can open Supplies before the voice starts")
	scene._menu_action("shop")
	t.check(scene.mode == "shop" and scene.narrator_voice.pending_id == &"",
		"fast shoppers retire the reminder without a sentence fragment")
	scene.back()
	ledger.position = pose
	ledger.pitch = pitch
	scene.update_pose()


func _check_clean_slate() -> void:
	var old: Journey = current_scene.journey
	var marks := old.milestone
	t.check(marks.lifetime == 108, "the first six hand sales carry through an ordinary restart")
	t.check(marks.credit(marks.run, 3, 2500000) == 2500000
		and Old.spend(marks, ["bag", "speed"]), "stage two bonuses from an older version")
	old.kit.bonuses(marks)
	old.ship_award = true
	old.tour.medals = 1
	old.tour.feats = 1
	t.check(old.kit.items.size() == 11 and old.kit.capacity() == 51 and marks.lifetime == 2500108,
		"skate, remote, nine keys and bag perk are present before reset")

	current_scene.back()
	current_scene.pages.menus.get_button("SettingsButton").pressed.emit()
	await process_frame
	var menu: Control = current_scene.pages.menus
	_check_settings(menu, old.hotel.settings, "Pause")
	t.check(is_equal_approx(old.hotel.settings.sensitivity, 1.5), "Pause inherited Title sensitivity")
	(menu.find_child("VolumeSlider", true, false) as HSlider).value = 0.5
	(menu.find_child("NarratorSlider", true, false) as HSlider).value = 1.25
	(menu.find_child("CleanerSlider", true, false) as HSlider).value = 1.75
	(menu.find_child("SubtitlesToggle", true, false) as CheckButton).button_pressed = false
	(menu.find_child("ReduceMotionToggle", true, false) as CheckButton).button_pressed = true
	(menu.find_child("VSyncToggle", true, false) as CheckButton).button_pressed = false
	(menu.find_child("LowGraphicsToggle", true, false) as CheckButton).button_pressed = true
	var settings := old.hotel.settings.duplicate()
	t.check(settings.volume == 0.5 and settings.narrator_gain == 1.25 and settings.cleaner_gain == 1.75
		and not settings.subtitles and settings.reduce_motion and not settings.vsync and settings.low_graphics,
		"Pause edits reach the same settings")
	current_scene.pages.menus.get_button("BackButton").pressed.emit()
	current_scene.pages.menus.get_button("TitleButton").pressed.emit()
	current_scene.ui.get_button("SettingsButton").pressed.emit()
	await process_frame
	_check_settings(current_scene.ui._screens["settings"], settings, "Title after Pause")
	current_scene.ui.get_button("BackButton").pressed.emit()
	current_scene.ui.get_button("StartButton").pressed.emit()
	var clean := current_scene.ui.get_button("CleanSlateButton") as Button
	if not t.check(current_scene.mode == "confirm_new" and clean != null
			and root.gui_get_focus_owner() == current_scene.ui.get_button("CancelButton"),
			"Clean Slate is available with Cancel focused"):
		return
	t.check("Erase everything" in clean.text + clean.accessibility_name
		and "Keep my collectibles" in current_scene.ui.get_button("ConfirmButton").text + current_scene.ui.get_button("ConfirmButton").accessibility_name,
		"the two restart choices have distinct labels")
	var expected := old.profile.base.path_join("%08d" % (old.profile.number + 1))
	var prior_slot := old.records.path(old.records.generation % 2)
	var digest := FileAccess.get_sha256(prior_slot)
	clean.pressed.emit()
	if not t.check(current_scene.switching and get_meta("start_lobby", "") == expected,
			"Clean Slate publishes the next numbered Lobby"):
		return
	await scene_changed
	var fresh: Journey = current_scene.journey
	t.check(current_scene.mode == "play" and current_scene.started and current_scene._greeted
		and fresh.current == 0 and fresh.hotel.save_dir == expected and not has_meta("start_lobby"),
		"Clean Slate reloads directly into the new Lobby")
	t.check(fresh.kit.items.is_empty() and fresh.kit.capacity() == 18 and fresh.hotel.capacity() == 18,
		"Clean Slate clears all collectibles and starts with exactly 18 bag slots")
	t.check(fresh.milestone.snapshot() == Journey.Milestones.new().snapshot(),
		"Clean Slate resets perks, lifetime, run and milestone history to zero")
	t.check(not fresh.ship_award and not fresh.boss_defeated and not fresh.valley_cleared
		and fresh.tour.medals == 0 and fresh.tour.feats == 0, "Clean Slate clears campaign awards")
	t.check(fresh.hotel.settings == settings, "Clean Slate preserves all settings")
	t.check(current_scene.cleaner_voice.pending_id == &"start" and current_scene.narrator_voice.pending_id == &"hand_pickup",
		"Clean Slate queues both opening lines even with subtitles off")
	t.check(not digest.is_empty() and FileAccess.get_sha256(prior_slot) == digest and old.kit.capacity() == 51,
		"Clean Slate leaves the previous campaign intact")
