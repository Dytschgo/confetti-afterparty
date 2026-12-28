extends "res://ui/deco_scope.gd"
## Midnight Express 720p-readable Art Deco brass bezel on CanvasLayer 11.
## Safe-area layout, keycaps and the Deco frame come from ui/deco_scope.gd.
## Leaves the central 3D playfield unobstructed and uses steady, non-flashing
## gilded/aurora accents for status, retry, replay, and exit guidance.

const Trials = preload("res://game/scale/activities/express/trials.gd")
const Metal = preload("res://ui/ui_theme.gd")
const Pictures := preload("res://ui/shows/express.gd")

const GOLD := Color("f5cb69")
const BRASS := Color("c98d3f")
const MINT := Color("5effcf")
const AURORA := Color("4de8cc")
const AMBER := Color("ff9e52")
const CRIMSON := Color("f25c6b")
const IVORY := Color("f8eed8")
const INK := Color("090f1ef0")
const SLOT_BG := Color("1e2c44")

const OBJECTIVES: Array[String] = [
	"Send 3 parcels to their depots",
	"Slide Suitcase 101 out of the open door",
	"Drive the case up to Mountain Station",
]
const CONTROLS: Array[String] = [
	"Click / 1 / 2 / 3  Levers   ·   Space  Send",
	"Drag  Slide   ·   R-Click / Z  Undo",
	"Click / W  Drive   ·   A / D  Steer   ·   R-Click / S  Back   ·   Space  Brake",
]
const WIN_LINES: Array[String] = [
	"All parcels routed   ·   Clocktower Junction cleared!",
	"Suitcase 101 retrieved from The Velvet Limited!",
	"Suitcase 101 delivered to Mountain Station!",
]

var _title_font: Font = Metal.font(700, false, 2)
var _readout_font: Font = Metal.font(600, true)
var _caption_font: Font = Metal.font(500)
var _game: Trials
var _replay := false
var _status := ""
var _detail := ""
var _action := ""
var _fill := 0.0
var _segments := 4
var _accent := GOLD
var _result := ""


func setup(model: Trials, again: bool) -> void:
	_game = model
	_replay = again
	_deco_still = model._slow
	add_to_group(Controls.PROMPTS)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()


func controls_changed() -> void:
	_status = ""
	refresh()


func result(message: String) -> void:
	_result = message
	refresh()


func refresh() -> void:
	if not _game:
		return
	var g := _game
	_accent = GOLD
	var previous_detail := _detail
	_action = CONTROLS[g.site]
	var reading := ""
	match g.site:
		Trials.Site.JUNCTION:
			if Controls.pad_active:
				_action = "1 / 2 / 3  Levers   ·   Space  Send"
			elif Controls.bound("attack") > 0:
				# A keyboard attack clicks the centre of the track, away from the levers.
				_action = "1 / 2 / 3  Levers   ·   Space / Click  Send"
			_segments = Trials.PARCEL_TARGETS.size()
			_fill = float(g.score) / float(_segments)
			var sw_txt := "%s-%s-%s" % [
				"R" if g.switches[0] == 1 else "L",
				"R" if g.switches[1] == 1 else "L",
				"R" if g.switches[2] == 1 else "L",
			]
			var aim_name := Trials.DEPOT_NAMES[g.active_route()]
			_detail = "PARCELS %d / %d   ·   TARGET: %s   ·   SWITCHES %s" % [
				g.score, _segments, g.target_depot_name().to_upper(), sw_txt
			]
			if g.train_phase == Trials.TrainPhase.STAGED:
				reading = "Track points to %s   ·   Space or click to dispatch" % aim_name
				_accent = MINT if g.active_route() == g.target_depot() else GOLD
			elif g.train_phase == Trials.TrainPhase.ROLLING:
				reading = "Express rolling to %s   ·   Hold Space or click for steam" % Trials.DEPOT_NAMES[g.train_route]
				_accent = AURORA
			elif g.train_phase == Trials.TrainPhase.REVERSING:
				reading = "Wrong depot   ·   Reversing back to tunnel portal"
				_accent = AMBER
			else:
				reading = "Parcel delivered   ·   Staging next dispatch"
				_accent = MINT
		Trials.Site.VELVET:
			_segments = 5
			var progress := g.velvet_progress_steps()
			_fill = float(progress) / _segments
			var tr := g.trunks[g.selected_trunk]
			var axis := "left or right" if tr.horiz else "up or down"
			_detail = "%s (%s)   ·   Moves %d" % [tr.name, axis, g.moves]
			if not Pictures.drag_cases():
				_action = "Tab  Select   ·   WASD  Slide   ·   Z  Undo"
			if not Controls.pad_active:
				# The shortcut for the red case is 1, not the 101 on its lid.
				_detail = "Key %s   ·   " % Controls.label(KEY_1 + g.selected_trunk) + _detail
			reading = "Press Space to select " + ("the blocker" if g.selected_trunk == 0 else "Suitcase 101")
			# A clear exit earns one step beyond the case's column.
			if g.selected_trunk == 0 and progress > int(tr.x):
				reading = "The way is clear   ·   Slide right"
			_accent = CRIMSON if g.selected_trunk == 0 else GOLD
		Trials.Site.SUMMIT:
			_segments = Trials.ARCH_STATIONS.size() + 1
			var dist_left := maxf(0.0, (Trials.BAY_S_MIN + Trials.BAY_S_MAX) * 0.5 - g.cart_s)
			_fill = 1.0 if g.won else clampf(g.cart_s / Trials.BAY_S_MIN, 0.0, 0.92)
			var kmh := roundi(absf(g.cart_speed) * 3.6)
			_detail = "STATION %3.0fm   ·   %2d KM/H   ·   MAIL %d / %d" % [
				dist_left, kmh, g.mail_count(), Trials.MAIL_SPECS.size()
			]
			if g.won:
				_detail = "DOCKED   ·   MAIL %d / %d" % [g.mail_count(), Trials.MAIL_SPECS.size()]
			if not g.started:
				reading = "Hold left click or W to drive up the viaduct"
				_accent = GOLD
			elif g.in_delivery_bay():
				reading = "Inside the bay   ·   Release to stop"
				_accent = MINT
			elif g.cart_s >= Trials.BAY_S_MIN and g.cart_s <= Trials.BAY_S_MAX:
				reading = "Steer onto the green pad"
				_accent = AMBER
			elif g.cart_s > Trials.BAY_S_MAX:
				reading = "Past the bay   ·   Hold right click or S to reverse"
				_accent = AMBER
			elif dist_left < 38.0:
				reading = "Mountain Station ahead   ·   Release in the green bay"
				_accent = MINT
			else:
				reading = "Steer against the bends   ·   mail makes the prize bigger"
				_accent = AURORA
	if g.feedback_left > 0.0 and not g.feedback.is_empty():
		reading = g.feedback
		if g.feedback.begins_with("Wrong") or g.feedback.begins_with("Blocked") or g.feedback.begins_with("Overshot") or g.feedback.begins_with("Mountain Express departed"):
			_accent = AMBER
	if g.failed:
		_accent = AMBER
		_action = "Click / R / Space  Retry   ·   R-Click / Esc  Leave"
	elif g.won:
		if g.site == Trials.Site.JUNCTION:
			_detail = "PARCELS %d / %d   ·   ALL DELIVERED" % [g.score, _segments]
		_accent = MINT
		reading = _result if not _result.is_empty() else (("Replay complete   ·   " + WIN_LINES[g.site]) if _replay else WIN_LINES[g.site])
		_action = "Click / E / Enter  Return"
	if _status != reading or (g.site == Trials.Site.VELVET and previous_detail != _detail):
		_status = reading
		var mode := "Replay. " if _replay else ""
		var goal := "" if g.won or g.failed or _case_help() else OBJECTIVES[g.site] + ". "
		var covered := []
		if Controls.pad_active and _case_help():
			covered = ["Select", "Slide"] if g.feedback_slide else ["Select"]
		var instructions := deco_instructions(_action, deco_menu(g.won, g.failed), covered)
		accessibility_name = "%s%s. %s%s. %s. %s" % [mode, Trials.NAMES[g.site], goal, _detail, _spoken().trim_suffix("!"), instructions]
	queue_redraw()


func _case_help() -> bool:
	return _game.feedback_left > 0.0 and _game.feedback_trunk >= 0


## Space returns to 101 or finds its first blocker on the way to the door.
## Otherwise cycle with View or the left shoulder, whichever is shorter.
func _select_key() -> String:
	var g := _game
	if g.feedback_trunk == g.selected_trunk:
		return ""
	if g.feedback_trunk == 0:
		return "Space"
	if not Controls.pad_active:
		return str(g.feedback_trunk + 1)
	if g.selected_trunk == 0 and g.feedback_slide.is_empty() and g.blocked_dir == Vector2.RIGHT:
		return "Space"
	return "Tab" if _select_count("Tab") <= _select_count("Q") else "Q"


func _select_count(key: String) -> int:
	var distance := _game.feedback_trunk - _game.selected_trunk
	match key:
		"Tab": return posmod(distance, _game.trunks.size())
		"Q": return posmod(-distance, _game.trunks.size())
		_: return 1


func _spoken() -> String:
	var g := _game
	if _case_help():
		var key := _select_key()
		var steps := _select_count(key)
		var line := _status + ". "
		if key:
			var repeat := " twice" if steps == 2 else (" %d times" % steps if steps > 2 else "")
			line += ("Use " if key == "Tab" else "Press ") + deco_button(key) + repeat + " to select it"
		if g.feedback_slide:
			var way: String = {"A":"left", "D":"right", "W":"up", "S":"down"}[g.feedback_slide]
			line += (", then slide " if key else "Slide ") + way + " with " + Controls.token(g.feedback_slide)
		return line
	var words := _status.replace("Click the levers, then the track", "Set the levers, then press Space")
	words = words.replace("Let go of W", "Release W")
	if Controls.pad_active:
		words = words.replace("Hold A", "Steer left").replace("Hold D", "Steer right")
	return Controls.say(words)


func _draw() -> void:
	if not _game or size.x < 16.0 or size.y < 16.0:
		return
	var g := _game
	var idx := g.site
	var badge := deco_badge(idx, Trials.NAMES[idx].to_upper(), GOLD, _replay, AURORA)
	var exits := deco_exits(deco_menu(g.won, g.failed), GOLD)
	var extras := []
	var done := roundi(_fill * _segments)
	match idx:
		Trials.Site.JUNCTION:
			done = g.score
		Trials.Site.SUMMIT:
			done = _segments if g.won else g.arch_passed
			extras = [["pips", g.mail_count(), Trials.MAIL_SPECS.size(), GOLD, "mail"]]
	deco_progress(badge.end.x, exits.position.x, ["train", "case", "flag"][idx], mini(done, _segments), _segments, _fill,
		MINT if g.won else GOLD, BRASS, DECO_OPEN, extras)
	var strip := deco_controls(_action, _accent)
	if g.won:
		deco_won(_result, strip.position.y)
	elif g.failed:
		deco_cue([["icon", "cross", AMBER, 26.0]], AMBER, strip.position.y)
	else:
		_cue(strip.position.y)


## The next step, without words.
func _cue(above: float) -> void:
	var g := _game
	var verdict := 0
	if g.feedback_left > 0.0:
		if g.feedback.begins_with("Wrong"):
			verdict = -1
		elif "delivered to" in g.feedback:
			verdict = 1
	match g.site:
		Trials.Site.JUNCTION:
			var goal := g.target_depot()
			var fork := goal / 2
			var branch := goal % 2
			var flip := [g.switches[0] != fork, g.switches[1] != branch if fork == 0 else false, g.switches[2] != branch if fork == 1 else false]
			var set_up := g.active_route() == goal
			var parts := [["draw", 34.0, func(at: Vector2) -> void: Pictures.house(self, goal, at + Vector2(0, 3), 0.9)],
				["text", Trials.DEPOT_NAMES[goal]], ["icon", "arrow", Color(IVORY, 0.6), 18.0]]
			if Controls.pad_active:
				parts.append(["key", "1", not set_up])
			else:
				for i in 3:
					parts.append(["key", str(i + 1), flip[i]])
			parts.append(["key", "Space", set_up])
			if g.train_phase != Trials.TrainPhase.STAGED:
				parts = parts.slice(0, 2) + [["key", "Space", g.train_phase == Trials.TrainPhase.ROLLING]]
			deco_cue(parts, MINT if set_up else GOLD, above, 400.0, verdict)
		Trials.Site.VELVET:
			_case_cue(above)
		Trials.Site.SUMMIT:
			var far := maxf(1.0, Trials.BAY_S_MAX + 12.0)
			var past := g.cart_s > Trials.BAY_S_MAX
			var inside := g.cart_s >= Trials.BAY_S_MIN and not past
			deco_cue([["key", "W", not inside and not past], ["bar", g.cart_s / far, MINT if inside else GOLD, 210.0,
				Trials.BAY_S_MIN / far, Trials.BAY_S_MAX / far], ["key", "S", past]], MINT if inside else (AMBER if past else GOLD), above, 340.0)


func _case_cue(above: float) -> void:
	var g := _game
	var help := _case_help()
	var i := g.feedback_trunk if help else g.selected_trunk
	var tag := ["draw", 46.0, func(at: Vector2) -> void: _case_tag(at, g.trunks[i].tag, i == 0)]
	var parts := [tag]
	var edge := CRIMSON if i == 0 else GOLD
	if help:
		var key := _select_key()
		var steps := _select_count(key)
		edge = MINT if g.feedback_slide else AMBER
		# A matching number key doubles as the tag. Show both when displaced.
		if key and deco_button(key) == g.trunks[i].tag:
			parts.clear()
		parts.push_front(["icon", "find" if g.feedback_slide else "warning", edge, 24.0])
		if key:
			parts.append(["key", key, true])
			if steps > 1:
				parts.append(["text", "×%d" % steps])
		if g.feedback_slide:
			if key:
				parts.append(["icon", "arrow", IVORY, 18.0])
			parts.append(["key", g.feedback_slide, true])
	else:
		var ways := ["A", "D"] if g.trunks[i].horiz else ["W", "S"]
		parts.append_array([["key", ways[0], false], ["key", ways[1], false],
				["mouse", 1, true] if Pictures.drag_cases() else ["key", "Tab", true]])
	deco_cue(parts, edge, above, maxf(260.0 if Controls.pad_active else 230.0, deco_parts_w(parts) + 36.0))


func _case_tag(at: Vector2, said: String, first: bool) -> void:
	Show.block(self, at, Vector2(44, 26), Color("d8433a") if first else Color("3f7fd0"), 5, IVORY, 1)
	Show.words(self, at, said, 16, IVORY, 700)
