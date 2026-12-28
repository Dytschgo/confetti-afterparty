extends Node
## Representative UI harness: a mock game that follows the gameplay UI contract (and the
## integrated game's Escape/B/E rules), plus an automated walkthrough that drives the
## interface with real mouse and keyboard events.
##
## Interactive:  godot --path . res://ui/tests/harness.tscn
## Automated:    godot --path . --resolution 1280x720 res://ui/tests/harness.tscn -- --ui-test --out=<dir>
## (or ui/tests/run_ui_harness.ps1). Exit code 0 means every check passed.

const Assets = preload("res://ui/ui_assets.gd")
const PartyTitle = preload("res://ui/party_title.gd")
const Settings = preload("res://ui/settings_panel.gd")
const UPGRADES := {
	"vacuum": ["Lobby Vac", "Aim and sweep several pieces at once.", [72]],
	"width": ["Big Sweep", "Sweep a wider path each pass.", [85, 210, 420]],
	"speed": ["Fast Motor", "Slurp paper in faster.", [95, 220, 430]],
	"capacity": ["Roomy Bag", "More room between unload trips.", [75, 185, 360]],
	"value": ["Tip Jar", "Better pay for every pickup.", [120, 240, 520]],
	"unload": ["Easy Empty", "Unload the bag in a flash.", [65, 160, 320]],
}

var ui: CanvasLayer
var s := {}
var levels := {}
var back_mode := "pause"
var actions: Array = []
var quits := 0
var auto_sim := false
var long_names := false

var out_dir := ""
var checks: Array = []
var failures := 0
var last_mouse := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1280, 720)
	for id in UPGRADES:
		levels[id] = 0
	s = {
		"mode": "title", "room": "Hotel Lobby", "room_index": 0, "bag": 0, "capacity": 40,
		"pending": 0, "cash": 0, "cleaned": 0, "total": 1800, "gate_target": 1200,
		"tool": "By hand", "prompt": "Hold LMB on paper • WASD to move",
		"objective": "Earn $72 for the Lobby Vac", "notice": "", "unload_progress": -1.0,
		"relic": false, "remote": false, "fan": false, "lane_left": 0, "volume": 0.8,
		"sensitivity": 1.0, "low_graphics": false, "has_save": false,
		"upgrades": [],
	}
	var interface: Script = load("res://ui/interface.gd")
	ui = interface.new()
	add_child(ui)
	ui.connect("action", _on_action)
	publish()
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	if "--ui-test" in args:
		if out_dir == "":
			out_dir = ProjectSettings.globalize_path("user://ui-harness")
		DirAccess.make_dir_recursive_absolute(out_dir)
		# Watchdog: a hung walkthrough must fail rather than block CI.
		get_tree().create_timer(150.0, true, false, true).timeout.connect(func() -> void:
			print("FAIL: walkthrough watchdog expired")
			get_tree().quit(3))
		_walkthrough.call_deferred()
	else:
		auto_sim = true


# -- Mock game -------------------------------------------------------------------

func rows() -> Array:
	var out := []
	for id in UPGRADES:
		var item: Array = UPGRADES[id]
		var count: int = levels[id]
		var maxed: bool = count >= item[2].size()
		var cost: int = 0 if maxed else item[2][count]
		var label: String = item[0]
		var detail: String = item[1]
		if long_names:
			label = "Extra-long industrial %s attachment" % label
			detail = detail + " Twice as satisfying, and recommended by the night manager for every shift."
		out.append({"id": id, "name": label, "detail": detail, "cost": cost, "owned": maxed,
			"available": not maxed and int(s.cash) >= cost and (id == "vacuum" or levels.vacuum > 0), "level": count,
			"locked_by_tool": id != "vacuum" and levels.vacuum == 0})
	return out


func publish() -> void:
	s.upgrades = rows()
	s.tool = "Lobby Vac" if levels.vacuum > 0 else "By hand"
	get_tree().paused = s.mode != "play"
	ui.render(s.duplicate())


func set_mode(next: String) -> void:
	s.mode = next
	publish()


func _on_action(name: String, value: Variant) -> void:
	actions.append([name, value])
	# Re-entrant on purpose: the real game renders synchronously inside the callback.
	match name:
		"new_game":
			set_mode("confirm_new" if s.has_save else "play")
		"cancel_new":
			set_mode("title")
		"confirm_new", "confirm_clean_slate", "resume_game", "resume":
			set_mode("play")
		"settings":
			back_mode = s.mode
			set_mode("settings")
		"back":
			back()
		"buy":
			var id := str(value)
			var prices: Array = UPGRADES[id][2]
			var n: int = levels[id]
			if s.mode == "shop" and n < prices.size() and int(s.cash) >= prices[n] and (id == "vacuum" or levels.vacuum > 0):
				s.cash -= prices[n]
				levels[id] = n + 1
				s.notice = "%s upgraded" % UPGRADES[id][0]
			publish()
		"volume":
			s.volume = clampf(float(value), 0.0, 1.0)
			publish()
		"sensitivity":
			s.sensitivity = clampf(float(value), 0.25, 2.0)
			publish()
		"low_graphics":
			s.low_graphics = bool(value)
			publish()
		"vsync":
			s.vsync = bool(value)
			publish()
		"quit":
			quits += 1


func back() -> void:
	match s.mode:
		"play":
			set_mode("pause")
		"settings":
			set_mode(back_mode)
		"shop", "pause":
			set_mode("play")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				back()
				get_viewport().set_input_as_handled()
			KEY_B:
				if s.mode == "play":
					set_mode("shop")
					get_viewport().set_input_as_handled()
				elif s.mode == "shop":
					set_mode("play")
					get_viewport().set_input_as_handled()
			KEY_E:
				if s.mode == "play":
					s.unload_progress = 0.0
					get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not auto_sim or s.mode != "play":
		return
	if float(s.unload_progress) >= 0.0:
		s.unload_progress = float(s.unload_progress) + delta / 2.0
		if s.unload_progress >= 1.0:
			s.unload_progress = -1.0
			s.cash += s.pending
			s.pending = 0
			s.bag = 0
			s.notice = "Bag unloaded"
	elif int(s.bag) < int(s.capacity):
		s.bag += 1
		s.pending += 2
		s.cleaned = mini(int(s.cleaned) + 3, int(s.total))
	publish()


# -- Automated walkthrough -----------------------------------------------------------

func check(ok: bool, what: String) -> bool:
	checks.append({"ok": ok, "check": what})
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		failures += 1
	return ok


func frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


func settle() -> void:
	await get_tree().create_timer(0.35, true, false, true).timeout


func focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func focus_name() -> String:
	var f := focus()
	return "<none>" if f == null else String(f.name)


func key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)


func click(id: String) -> bool:
	var b := ui.find_child(id, true, false) as BaseButton
	if b == null or not b.is_visible_in_tree():
		check(false, "button %s present and visible for click" % id)
		return false
	var at: Vector2 = ui.click_position(b)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.relative = at - last_mouse
	last_mouse = at
	Input.parse_input_event(motion)
	await frames(2)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
	await frames(2)
	return true


func shot(shot_name: String) -> void:
	await settle()
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var win := DisplayServer.window_get_size()
	var path := out_dir.path_join("%s-%dx%d.png" % [shot_name, win.x, win.y])
	check(img != null and not img.is_empty() and img.get_size() == win and img.save_png(path) == OK,
			"saved %s at the window resolution" % shot_name)
	var size := get_viewport().get_visible_rect().size
	if size != Vector2(1280, 720):
		push_warning("viewport size %s" % size)


func layout(where: String) -> void:
	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(1.0)
	var bad: Array = []
	var clipped: Array = []
	_walk(ui.root, view, bad, clipped)
	check(bad.is_empty(), "%s: every visible control inside 1280x720 %s" % [where, "" if bad.is_empty() else str(bad)])
	check(clipped.is_empty(), "%s: no wrapped label exceeds its visible lines %s" % [where, "" if clipped.is_empty() else str(clipped)])


func _walk(node: Node, view: Rect2, bad: Array, clipped: Array) -> void:
	for child in node.get_children():
		var c := child as Control
		if c == null or not c.is_visible_in_tree():
			continue
		var r := c.get_global_rect()
		if r.size.x > 0 and r.size.y > 0 and not view.encloses(r) and c.name != "CashDelta":
			bad.append("%s %s" % [c.name, r])
		var l := c as Label
		# Labels with an overrun behaviour truncate on purpose (with an ellipsis); others must fit.
		if l and l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.max_lines_visible > 0 and l.get_line_count() > l.max_lines_visible and l.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
			clipped.append("%s (%d lines)" % [l.text.left(24), l.get_line_count()])
		_walk(c, view, bad, clipped)


func _room_anchor() -> void:
	var room := ui.hud.find_child("RoomPanel", true, false) as Control
	var badge := ui.hud.find_child("RoomNumber", true, false) as Label
	var title := ui.hud.find_child("RoomLabel", true, false) as Label
	var goal := ui.hud.find_child("ObjectivePanel", true, false) as Control
	var initial := s.duplicate()
	for location in ["Hotel Lobby", "The After Hours", "Aurora Grand Finale"]:
		s.room = location
		s.objective = ""
		publish()
		await frames(2)
		var anchor := room.get_global_rect()
		var number := badge.get_global_rect()
		var width := title.get_theme_font("font").get_string_size(location, HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x
		check(title.text == location and title.size.x >= width and anchor.encloses(number), "%s fits its room plate" % location)
		for hint in ["Sell first  ·  Find $45", "E  ·  Sell, then Find $45", "B  ·  Find $45 in Skills", "F  ·  Mark remaining paper", ""]:
			s.objective = hint
			publish()
			await frames(2)
			check(anchor.is_equal_approx(room.get_global_rect()) and number.is_equal_approx(badge.get_global_rect()), "%s stable room number with '%s'" % [location, hint])
			check(goal.visible == (hint != "") and (hint == "" or not anchor.intersects(goal.get_global_rect())), "hint has its own row")
	s = initial
	publish()
	await frames(2)


func hud_overlaps(where: String) -> void:
	var names := ["RoomPanel", "ObjectivePanel", "ProgressPanel", "NoticePanel", "CashPanel", "BagPanel", "RelicPanel", "UnloadPanel", "PromptPanel"]
	var rects := {}
	for n in names:
		var c := ui.hud.find_child(n, true, false) as Control
		if c and c.is_visible_in_tree():
			rects[n] = c.get_global_rect()
	var hits: Array = []
	var keys := rects.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var a: Rect2 = rects[keys[i]]
			var b: Rect2 = rects[keys[j]]
			# Panels that share a column (stacked by a container) never overlap by construction.
			if a.intersects(b.grow(-1.0)):
				hits.append("%s x %s" % [keys[i], keys[j]])
	check(hits.is_empty(), "%s: HUD clusters do not overlap %s" % [where, "" if hits.is_empty() else str(hits)])


func _walkthrough() -> void:
	var t0 := Time.get_ticks_msec()
	await settle()
	var win := DisplayServer.window_get_size()
	print("Window %s, viewport %s" % [win, get_viewport().get_visible_rect().size])

	# Title ---------------------------------------------------------------------
	check(focus_name() == "StartButton", "fresh title defaults to New game (got %s)" % focus_name())
	var start := ui.find_child("StartButton", true, false) as Button
	var saved := ui.get_button("ResumeButton") as Button
	var normal := start.get_theme_stylebox("normal") as Assets.Glass
	var selected := start.get_theme_stylebox("focus") as Assets.Glass
	check(normal != null and selected != null and normal.bar.a == 0 and selected.bar.a > 0,
			"the selected Afterglow row has a lit edge")
	check(start.text=="New game" and saved.text=="Continue" and saved.disabled and saved.focus_mode==Control.FOCUS_NONE, "Continue stays visible but unavailable without a save")
	check(ui.get_button("TourButton")==null, "the campaign has one entry point")
	check(ui.find_child("StartButton", true, true) != null, "StartButton reachable with owned=true find_child")
	var title := ui.find_child("GameTitle", true, false) as PartyTitle
	# Each letter takes half a second to land after its own entrance delay.
	var landed := float(title._letters.back().wait) + 0.5
	while not title.still and title._time < landed:
		await get_tree().process_frame
	check(title.is_visible_in_tree() and title.accessibility_name == "Confetti Afterparty", "full game title is on screen")
	await shot("00-title")
	layout("title")
	await key(KEY_DOWN)
	check(focus_name() == "SettingsButton", "Down skips unavailable Continue")
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	check(focus_name() == "StartButton", "title menu wraps from Quit to New game")
	await key(KEY_UP)
	check(focus_name() == "QuitButton", "Up wraps from Start to Quit")
	await key(KEY_UP)
	await key(KEY_ENTER)
	check(s.mode == "settings", "Enter on SettingsButton opens settings (mode %s)" % s.mode)
	check(focus_name() == "VolumeSlider", "settings rests focus on VolumeSlider (got %s)" % focus_name())
	var vol_before := float(s.volume)
	await key(KEY_RIGHT)
	check(is_equal_approx(float(s.volume), minf(vol_before + 0.05, 1.0)), "Right on slider emits volume %.2f -> %.2f" % [vol_before, s.volume])
	await key(KEY_LEFT)
	await key(KEY_LEFT)
	check(is_equal_approx(float(s.volume), vol_before - 0.05), "Left on slider lowers volume to %.2f" % s.volume)
	var settings := ui.find_child("SettingsPanel", true, false) as Settings
	check(settings.page == "Sound", "settings opens on Sound")
	for id in ["MusicSlider", "EffectsSlider", "VoiceSlider", "NarratorSlider", "CleanerSlider", "SubtitlesToggle", "BackButton"]:
		await key(KEY_DOWN)
		check(focus_name() == id, "Down reaches " + id)
	await key(KEY_UP)
	check(focus_name() == "SubtitlesToggle", "Up from Back reaches the last sound control")
	await shot("01-settings-sound")
	layout("sound settings")
	await key(KEY_PAGEUP)
	check(settings.page == "Controls" and focus_name() == "SensitivitySlider", "Page Up wraps to mouse sensitivity on Controls")
	await key(KEY_RIGHT)
	check(is_equal_approx(float(s.sensitivity), 1.05), "sensitivity emitted as %.2f" % s.sensitivity)
	await shot("01-settings-controls")
	await key(KEY_PAGEUP)
	check(settings.page == "Picture" and focus_name() == "WindowChoice", "Page Up reaches Display on Picture")
	for id in ["TextChoice", "ScaleSlider", "FovSlider", "VSyncToggle"]:
		await key(KEY_DOWN)
		check(focus_name() == id, "Down reaches " + id)
	var sync_button := ui.find_child("VSyncToggle", true, false) as CheckButton
	var sync_value := settings._readouts.vsync as Label
	check(not s.has("vsync") and sync_button.button_pressed and sync_value.text == "On", "legacy settings default to VSync on without publishing an action")
	var before_sync := actions.size()
	await key(KEY_SPACE)
	check(actions.size() == before_sync + 1 and actions.back() == ["vsync", false], "Space dispatches VSync off exactly once")
	check(not sync_button.button_pressed and sync_value.text == "Off" and not s.low_graphics, "VSync readout updates independently of Low graphics")
	await key(KEY_DOWN)
	check(focus_name() == "LimitChoice", "Down from VSync reaches the frame limit")
	await key(KEY_DOWN)
	check(focus_name() == "LowGraphicsToggle", "Down reaches Low graphics")
	await key(KEY_SPACE)
	check(s.low_graphics and not sync_button.button_pressed and sync_value.text == "Off", "Space toggles Low graphics without changing VSync")
	await key(KEY_DOWN)
	check(focus_name() == "ReduceMotionToggle", "Down from Low graphics reaches Reduce motion")
	await key(KEY_DOWN)
	check(focus_name() == "BackButton", "Down from Reduce motion reaches Back")
	await key(KEY_UP)
	check(focus_name() == "ReduceMotionToggle", "Up from Back reaches Reduce motion")
	await key(KEY_UP)
	check(focus_name() == "LowGraphicsToggle", "Up from Reduce motion reaches Low graphics")
	await shot("01-settings-title")
	layout("settings")
	if await click("LowGraphicsToggle"):
		check(s.low_graphics == false, "mouse click toggles low graphics off")
	await key(KEY_ESCAPE)
	check(s.mode == "title", "Escape (game) returns settings to title")
	check(focus_name() == "SettingsButton", "returning from settings restores focus to SettingsButton (got %s)" % focus_name())

	# Start via mouse -------------------------------------------------------------
	if await click("StartButton"):
		check(s.mode == "play", "mouse click on StartButton starts play")
	await frames(2)
	check(focus() == null, "play mode has no UI focus (got %s)" % focus_name())
	check(ui.find_child("StartButton", true, false) == null, "title buttons detached during play")
	check(not get_tree().paused, "tree unpaused in play")
	var catchers: Array = []
	for n in ui.hud.find_children("*", "Control", true, false):
		# Hidden internals (RichTextLabel's scrollbar) cannot receive input.
		if (n as Control).is_visible_in_tree() and (n as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			catchers.append("%s:%s" % [n.name, n.get_class()])
	check(catchers.is_empty() and ui.hud.mouse_filter == Control.MOUSE_FILTER_IGNORE, "HUD never intercepts mouse %s" % str(catchers))
	var n_actions := actions.size()
	await key(KEY_SPACE)
	await key(KEY_ENTER)
	check(actions.size() == n_actions and s.mode == "play", "Space/Enter in play trigger no UI action")
	s.cash = 46
	s.pending = 18
	s.bag = 23
	s.cleaned = 412
	s.prompt = "E  Unload $18    B  Supplies"
	publish()
	await shot("02-hud-lobby")
	await _room_anchor()
	layout("hud")
	hud_overlaps("hud")
	var caption := ui.hud.find_child("ProgressCaption",true,false) as Label
	var chip := ui.hud.find_child("GatePanel",true,false) as Control
	var tally := ui.hud.find_child("CleanedLabel",true,false) as Label
	check(not chip.visible and caption.text == "788 TO GATE" and tally.text == "412 / 1,800","hotel gate countdown stays on the progress strip")
	s.cleaned = 1200
	publish()
	check(not chip.visible and caption.text == "GATE OPEN","unlocked gate is explicit without a second panel")
	s.gate_target = s.total
	s.cleaned = 1230
	publish()
	await settle()
	check(not chip.visible and caption.text == "570 LEFT" and tally.text == "1,230 / 1,800","remaining pieces leave the hotel sign unobstructed")
	check(caption.get_global_rect().end.x < tally.get_global_rect().position.x,"countdown and collected count do not overlap")
	s.gate_target = 1200
	s.cleaned = 412
	publish()

	# Pause / settings / resume ---------------------------------------------------
	await key(KEY_ESCAPE)
	check(s.mode == "pause" and get_tree().paused, "Escape pauses (tree paused)")
	check(focus_name() == "ResumeButton", "pause rests focus on ResumeButton (got %s)" % focus_name())
	await shot("03-pause")
	layout("pause")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(s.mode == "settings", "keyboard opens settings from pause")
	check(settings.page == "Picture" and focus_name() == "WindowChoice", "settings remembers Picture and focuses its first control")
	check(not sync_button.button_pressed and sync_value.text == "Off", "VSync stays off when settings reopen from pause")
	if await click("VSyncToggle"):
		check(s.get("vsync") == true and sync_button.button_pressed and sync_value.text == "On", "mouse restores VSync and updates the readout")
	await shot("04-settings-pause")
	await key(KEY_ESCAPE)
	check(s.mode == "pause" and focus_name() == "SettingsButton", "back to pause restores SettingsButton focus (got %s)" % focus_name())
	if await click("SettingsButton"):
		check(s.mode == "settings", "mouse opens settings from pause")
	if await click("BackButton"):
		check(s.mode == "pause", "mouse BackButton returns to pause")
	if await click("ResumeButton"):
		check(s.mode == "play" and not get_tree().paused, "mouse ResumeButton returns to unpaused play")
	await frames(2)
	check(focus() == null, "focus released after resume (got %s)" % focus_name())
	await key(KEY_ESCAPE)
	check(focus_name() == "ResumeButton", "re-pausing rests on ResumeButton, not stale memory (got %s)" % focus_name())
	await key(KEY_ENTER)
	check(s.mode == "play", "Enter on ResumeButton resumes")

	# Shop --------------------------------------------------------------------------
	s.cash = 100
	publish()
	await key(KEY_B)
	check(s.mode == "shop", "B opens shop")
	check(focus_name() == "Upgrade_vacuum", "shop rests on first buyable upgrade (got %s)" % focus_name())
	var vacuum_card := ui.find_child("Upgrade_vacuum", true, false)
	if not check(vacuum_card != null, "supplies shop has a vacuum card"):
		return
	var vac_icon: Node = vacuum_card.find_children("*", "Control", true, false).filter(func(n: Node) -> bool: return n.has_method("has_art")).front()
	check(vac_icon != null and vac_icon.has_art(), "supplies shop shows the Lobby Vac sprite")
	await shot("05-shop")
	layout("shop")
	if await click("Upgrade_vacuum"):
		check(levels.vacuum == 1 and s.cash == 28, "mouse buy vacuum ($100 -> $%d)" % s.cash)
	check(focus_name() == "Upgrade_vacuum", "focus stays on the bought card (got %s)" % focus_name())
	await key(KEY_RIGHT)
	check(focus_name() == "Upgrade_width", "Right moves to Upgrade_width (got %s)" % focus_name())
	await key(KEY_ENTER)
	check(levels.width == 0, "Enter on an unaffordable card buys nothing")
	s.cash = 500
	publish()
	await frames(2)
	await key(KEY_ENTER)
	check(levels.width == 1 and s.cash == 415, "Enter buys width once affordable (cash $%d)" % s.cash)
	await shot("06-shop-after")
	await key(KEY_DOWN)
	check(focus_name().begins_with("Upgrade_"), "Down stays inside the upgrade grid (got %s)" % focus_name())
	if await click("BackButton"):
		check(s.mode == "play", "shop BackButton returns to play")
	s.cash = 0
	publish()
	await key(KEY_B)
	check(focus_name() == "BackButton", "with nothing affordable shop rests on BackButton (got %s)" % focus_name())
	await key(KEY_B)
	check(s.mode == "play", "B closes shop")

	# Busy HUD: unload, notice, relics, lane -----------------------------------------
	s.room = "The After Hours"
	s.room_index = 1
	s.objective = "Sweep the marked fan lane"
	s.total = 2400
	s.gate_target = 2400
	s.cleaned = 1730
	s.bag = 55
	s.capacity = 55
	s.pending = 96
	s.cash = 1240
	s.unload_progress = 0.42
	s.timed_unload = true
	s.prompt = "Unloading"
	s.notice = "Disco Skate   ·   +10% speed, +15 bag"
	s.relic = true
	s.remote = true
	s.fan = true
	s.lane_left = 132
	publish()
	await shot("07-hud-busy")
	layout("busy hud")
	hud_overlaps("busy hud")
	check((ui.hud.find_child("UnloadPanel", true, false) as Control).visible, "unload progress visible while active")
	var instruction: Label = ui.hud.unload_caption
	var progress_readout: Label = ui.hud.unload_value
	var plate_rect: Rect2 = ui.hud.unload_panel.get_global_rect()
	check(instruction.is_visible_in_tree() and instruction.text == s.prompt and not ui.hud.prompt_panel.visible, "timed sale uses one panel")
	for amount in [0.0, 0.47, 0.9999]:
		s.unload_progress = amount
		publish()
		await frames(2)
		# The labels occupy the top strip. Allow one pixel for snapping the fractional anchors.
		var interior := Rect2(plate_rect.position + plate_rect.size * Vector2(0.05, 0.14), plate_rect.size * Vector2(0.9, 0.36)).grow(1)
		check(interior.encloses(instruction.get_global_rect()) and interior.encloses(progress_readout.get_global_rect())
				and not instruction.get_global_rect().intersects(progress_readout.get_global_rect())
				and progress_readout.text == "%d%%" % mini(99, roundi(amount * 100)),
				"the instruction and sale percentage fit the glass plate above the meter")
	s.timed_unload = false
	s.prompt = "B  Supplies"
	publish()
	await frames(2)
	check(ui.hud.prompt_panel.visible and ui.hud._prompt_text == s.prompt and instruction.text == "Unloading", "an unrelated action stays visible during a throw")
	var percent := ui.hud.find_child("ProgressPercent",true,false) as Label
	var saved_count: int = s.cleaned
	var saved_total: int = s.total
	var fits := true
	s.total = 100
	for value in 101:
		s.cleaned = value
		publish()
		var font := percent.get_theme_font("font")
		var glyphs := font.get_string_size(percent.text,HORIZONTAL_ALIGNMENT_LEFT,-1,percent.get_theme_font_size("font_size"))
		fits = fits and percent.text == "%d%%" % value and glyphs.x+8 <= percent.size.x and glyphs.y <= percent.size.y
	check(fits,"all 101 percentage labels fit their tab without truncation")
	var icon := ui.hud.find_child("CashIcon",true,false) as Control
	check(icon != null and icon.size.y >= 26 and ui.hud.find_child("CashLabel",true,false).text=="$1,240","cash icon and formatted balance")
	s.cleaned = saved_count
	s.total = saved_total
	publish()
	# Modern metallic art: full bag reveals the whole fixed green-to-red strip, relics use sprites.
	var bag_meter: Control = ui.hud.find_child("BagMeter", true, false)
	check(bag_meter != null and bag_meter.get("reveal") != null and is_equal_approx(float(bag_meter.get("target")), 1.0), "full bag reveals the whole confetti strip")
	var sprites := true
	for key in ["relic", "remote", "fan"]:
		var slot: Dictionary = ui.hud.relic_slots[key]
		sprites = sprites and slot.icon.has_art() and slot.icon.owned and (slot.panel as Control).visible
	check(sprites, "owned relics show their metallic sprites on lit shelf wells")
	check((ui.hud.find_child("LanePanel", true, false) as Control).visible, "fan lane readout visible once the fan runs")
	s.unload_progress = -1.0
	s.notice = ""
	publish()
	await frames(2)
	check(not (ui.hud.find_child("UnloadPanel", true, false) as Control).visible, "unload progress hidden at -1")

	# Stop the transfer without a debit, then commit the payment.
	var before_sale := s.duplicate()
	ui.hud.bag_meter.set_value(1.0, true)
	publish()
	check(ui.hud.bag_meter.shown == 1.0 and ui.hud.bag_value.text.begins_with("FULL"), "leaving range retains loaded bag")
	s.bag = 0
	s.cash += s.pending
	s.pending = 0
	publish()
	check(ui.hud.bag_meter.shown == 0.0 and ui.hud.bag_meter.target == 0.0 and ui.hud.bag_value.text == "0 / 55", "cash and empty bag share a draw")
	s.bag = 1
	publish()
	check(ui.hud.bag_meter.shown == 0.0 and ui.hud.bag_meter.target > 0.0, "first pickup still animates")
	s.bag = 0
	publish()
	check(ui.hud.bag_meter.shown == 0.0 and ui.hud.bag_meter.target == 0.0, "an immediate sale clears even a queued pickup")
	s = before_sale
	publish()

	# Quit buttons emit quit ----------------------------------------------------------
	await key(KEY_ESCAPE)
	var q := quits
	if await click("QuitButton"):
		check(quits == q + 1, "pause QuitButton emits quit")
	await key(KEY_ESCAPE)

	# Stress: long strings and big numbers at 720p ---------------------------------------
	long_names = true
	s.room = "The After Hours Grand Mirror Ballroom (East Wing)"
	s.objective = "Clear around the stage steps, then the coat check, then the long hallway to find the remote control for the stage fan"
	s.notice = "Room 100% clear • +$1,250 bonus."
	s.prompt = "E  Enter The After Hours Grand Mirror Ballroom    B  Supplies"
	s.cash = 1234567
	s.pending = 98765
	s.cleaned = 123456
	s.total = 250000
	s.gate_target = 200000
	s.bag = 1200
	s.capacity = 1500
	s.unload_progress = 0.9
	s.tool = "Lobby Vac with wide nozzle"
	publish()
	await shot("11-hud-stress")
	layout("stress hud")
	hud_overlaps("stress hud")
	await key(KEY_ESCAPE)
	await shot("12-pause-stress")
	layout("stress pause")
	await key(KEY_ESCAPE)
	await key(KEY_B)
	await shot("13-shop-stress")
	layout("stress shop")
	await key(KEY_B)
	long_names = false

	# Campaign continuation and safe restart --------------------------------------
	s.has_save = true
	set_mode("title")
	await frames(2)
	check(focus()==saved and not saved.disabled, "saved campaign defaults to Continue")
	await shot("14-resume")
	await key(KEY_UP)
	publish()
	check(focus()==start, "a redraw preserves a deliberate New game selection")
	await key(KEY_ENTER)
	check(s.mode=="confirm_new" and focus_name()=="CancelButton" and not ui.hud.visible, "restart confirmation protects existing progress")
	await shot("15-confirm")
	layout("restart")
	await key(KEY_ESCAPE)
	check(s.mode=="title" and focus()==saved and actions.back()==["cancel_new",null], "Escape cancels restart and highlights Continue")
	await key(KEY_UP)
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	check(s.mode=="title" and focus()==saved, "default Cancel button returns safely")
	await key(KEY_ENTER)
	check(s.mode=="play" and actions.back()==["resume_game",null], "Continue dispatches the campaign action")
	set_mode("title")
	await frames(2)
	await key(KEY_UP)
	await key(KEY_ENTER)
	await key(KEY_DOWN)
	check(focus_name()=="ConfirmButton", "restart requires an explicit move to Confirm")
	await key(KEY_ENTER)
	check(s.mode=="play" and actions.back()==["confirm_new",null], "explicit confirmation starts the new campaign")
	set_mode("title")
	await frames(2)
	await key(KEY_UP)
	await key(KEY_ENTER)
	check(focus_name()=="CancelButton", "restart still defaults to Cancel on the next visit")
	await key(KEY_UP)
	check(focus_name()=="CleanSlateButton", "erasing collectibles takes a separate deliberate selection")
	await key(KEY_ENTER)
	check(s.mode=="play" and actions.back()==["confirm_clean_slate",null], "only Erase everything requests a clean slate")
	set_mode("title")
	s.campaign_error = "Could not back up your progress. Your current game is still available."
	publish()
	await frames(3)
	var warning := ui.find_child("CampaignError",true,false) as Label
	check(warning.is_visible_in_tree() and warning.text==s.campaign_error and focus()==saved, "save error leaves Continue available")
	layout("title save error")
	s.erase("campaign_error")
	s.has_save = false
	publish()
	check(not warning.visible and saved.disabled and focus()==start, "refresh removes stale warning and disabled focus")
	s.has_save = true
	publish()
	check(not saved.disabled and focus()==saved, "newly detected save makes Continue the default")

	# Driver compatibility: find_child(id, true, false) resolves the active control -------
	var ok := true
	for pair in [["title", ["StartButton", "ResumeButton", "SettingsButton", "QuitButton"]], ["confirm_new", ["CancelButton", "ConfirmButton", "CleanSlateButton"]],
			["pause", ["ResumeButton", "SettingsButton", "QuitButton"]],
			["settings", ["BackButton", "SoundTab", "PictureTab", "ControlsTab"]], ["shop", ["BackButton", "Upgrade_vacuum", "Upgrade_unload"]],
			]:
		set_mode(pair[0])
		await frames(1)
		for id in pair[1]:
			var c := ui.find_child(id, true, false) as Control
			if c == null or not c.is_visible_in_tree():
				ok = false
				print("  missing visible %s in %s" % [id, pair[0]])
	check(ok, "the active screen exposes its stable control names")
	set_mode("settings")
	await frames(2)
	var fields := {"Sound":["VolumeSlider"], "Controls":["SensitivitySlider"], "Picture":["LowGraphicsToggle","VSyncToggle"]}
	for tab in fields:
		await click(tab + "Tab")
		check(settings.page == tab, "mouse opens the " + tab + " tab")
		for id in fields[tab]:
			var control := ui.find_child(id, true, false) as Control
			check(control != null and control.is_visible_in_tree(), id + " is visible on " + tab)
	set_mode("play")
	await frames(2)

	var result := {"status": "pass" if failures == 0 else "fail", "failures": failures, "checks": checks,
		"window": [win.x, win.y], "seconds": (Time.get_ticks_msec() - t0) / 1000.0}
	var f := FileAccess.open(out_dir.path_join("ui-result-%dx%d.json" % [win.x, win.y]), FileAccess.WRITE)
	f.store_string(JSON.stringify(result, "  "))
	f.close()
	print("UI HARNESS %s: %d checks, %d failures" % [result.status.to_upper(), checks.size(), failures])
	get_tree().quit(0 if failures == 0 else 1)
