extends "res://ui/deco_scope.gd"
## Midnight Express 720p-readable Art Deco brass bezel on CanvasLayer 11.
## Safe-area layout, keycaps and the Deco frame come from ui/deco_scope.gd.
## Leaves the central 3D playfield unobstructed and uses steady, non-flashing
## gilded/aurora accents for status, retry, replay, and exit guidance.

const Trials = preload("res://game/scale/activities/express/trials.gd")
const Metal = preload("res://ui/ui_theme.gd")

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
	"1 / 2 / 3  Switches   ·   Space / Click  Dispatch & steam",
	"WASD  Slide   ·   1-8 / Scroll  Trunk   ·   Click / Space  Blocker and back   ·   R-Click / Z  Undo",
	"W / S  Drive   ·   A / D  Steer   ·   Space / Click  Air brake",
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
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()


func result(message: String) -> void:
	_result = message
	refresh()


func _objective() -> String:
	if _game.won:
		return ["Clocktower Junction complete","Suitcase 101 is out","Delivered to Mountain Station"][_game.site]
	return OBJECTIVES[_game.site]


func refresh() -> void:
	if not _game:
		return
	var g := _game
	_accent = GOLD
	_action = CONTROLS[g.site]
	var reading := ""
	match g.site:
		Trials.Site.JUNCTION:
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
			_fill = 1.0 if g.won else float(g.velvet_progress_steps()) / float(_segments)
			var sel_name := "Suitcase 101"
			# The key, not the number on the lid.
			var sel_tag := "1"
			var sel_axis := "LEFT / RIGHT"
			if g.selected_trunk >= 0 and g.selected_trunk < g.trunks.size():
				var tr: Dictionary = g.trunks[g.selected_trunk]
				sel_name = str(tr["name"])
				if g.selected_trunk > 0:
					sel_tag = str(tr["tag"])
				sel_axis = "LEFT / RIGHT" if bool(tr["horiz"]) else "UP / DOWN"
			_detail = "KEY %s   ·   %s (%s)   ·   MOVES %d" % [sel_tag, sel_name.to_upper(), sel_axis, g.moves]
			reading = "Slide %s along its brass rail   ·   Space %s" % [sel_name,
				"jumps to the blocker" if g.selected_trunk == 0 else "goes back to Suitcase 101"]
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
				reading = "Hold W to drive the Rail Collector up the alpine viaduct"
				_accent = GOLD
			elif g.in_delivery_bay():
				reading = "Inside the bay   ·   Let go of W to stop"
				_accent = MINT
			elif g.cart_s >= Trials.BAY_S_MIN and g.cart_s <= Trials.BAY_S_MAX:
				reading = "Steer onto the green pad"
				_accent = AMBER
			elif g.cart_s > Trials.BAY_S_MAX:
				reading = "Past the bay   ·   Hold S to reverse into the green chevron pad"
				_accent = AMBER
			elif dist_left < 38.0:
				reading = "Mountain Station ahead   ·   Let go of W in the green bay"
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
		_action = "R / Space  Retry   ·   Esc  Leave"
	elif g.won:
		if g.site == Trials.Site.JUNCTION:
			_detail = "PARCELS %d / %d   ·   ALL DELIVERED" % [g.score, _segments]
		_accent = MINT
		reading = _result if not _result.is_empty() else (("Replay complete   ·   " + WIN_LINES[g.site]) if _replay else WIN_LINES[g.site])
		_action = "E / Enter  Return"
	if _status != reading:
		_status = reading
		var mode := "Replay. " if _replay else ""
		accessibility_name = "%s%s. %s. %s. %s. %s. %sEscape to exit." % [mode, Trials.NAMES[g.site], _objective(), _detail, _status, _action, "" if g.won else "R to retry. "]
	queue_redraw()


func _draw() -> void:
	if not _game or size.x < 16.0 or size.y < 16.0:
		return
	var idx := _game.site
	var badge := deco_badge(idx, Trials.NAMES[idx].to_upper(), GOLD, _replay, AURORA)
	var exits := deco_exits("Esc  Leave" if _game.won else "R  Retry   ·   Esc  Leave", _accent)
	deco_header(badge.end.x, exits.position.x, _objective(), _segments, _fill, MINT if _game.won else GOLD,
		_detail, MINT if _game.won else IVORY, BRASS, SLOT_BG)
	var strip := deco_controls(_action, _accent)
	deco_status(_status, _accent, strip.position.y, 19)
