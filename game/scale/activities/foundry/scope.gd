extends "res://ui/deco_scope.gd"
## A thin basalt-and-brass bezel around the Foundry views. It keeps the middle of
## the screen clear, names the goal, teaches the controls and says plainly what
## a replay or leaving early means. Nothing here blinks; accents change softly.
## Safe-area layout, keycaps and the Deco frame come from ui/deco_scope.gd.
const Trials = preload("res://game/scale/activities/foundry/trials.gd")
const Metal = preload("res://ui/ui_theme.gd")
const EMBER := Color("ff8a4a")
const GOLD := Color("ffd27a")
const IVORY := Color("fff1dc")
const MUTED := Color("efe0cc")
const INK := Color("140d0bea")
const BACKDROP := Color("120b09d8")
const EDGE := Color("b98a4e")
const SLOT := Color("4a3328")
const CONTROLS := [
	"WASD  Choose tile   ·   Space  Turn   ·   F  Pour",
	"Space  Strike",
	"A / D  Trolley   ·   W / S  Hoist   ·   Space  Magnet",
]
const NEXT := [
	"Next   ·   forge its golden frame at the Sun Press",
	"Next   ·   carry the finished disc to the Sunfire",
	"The Sunfire burns over the harbour",
]
const FIRST_VISIT := "An unfinished game starts over next visit"
const REPLAY := "Replay   ·   no new reward item"

var _name_font := Metal.font(700,false,2)
var _readout := Metal.font(600,true)
var _caption := Metal.font(500)
var _game: Trials
var _replay := false
var _quiet := false
var _status := ""
var _action := ""
var _lit := false
var _result := ""
var _glow := 0.0

func setup(model: Trials, again: bool, reduced := false) -> void:
	_game = model
	_replay = again
	_quiet = reduced
	_deco_still = reduced
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()

## The host may replace the win line, for example with the campaign's own award.
func result(message: String) -> void:
	_result = message
	refresh()

func status_text() -> String:
	return _status

func action_text() -> String:
	return _action

func refresh() -> void:
	var g := _game
	if g == null:
		return
	_action = CONTROLS[g.site]
	var reading := ""
	match g.site:
		Trials.Site.GLASS:
			reading = _glass(g)
		Trials.Site.PRESS:
			reading = _press(g)
		Trials.Site.CRANE:
			reading = _crane(g)
	if g.feedback_left > 0.0:
		reading = g.feedback
	if g.won:
		if not _result.is_empty():
			reading = _result
		elif _replay:
			reading = "Replay complete   ·   %s" % Trials.REWARDS[g.site]
		else:
			reading = "%s   ·   %s" % [Trials.REWARDS[g.site],NEXT[g.site]]
		_action = "E  Return"
		_lit = true
	_glow = lerpf(_glow,1.0 if _lit else 0.0,0.35 if _quiet else 0.18)
	if _status != reading:
		_status = reading
		accessibility_name = "%s. %s. %s. %s. %s" % [Trials.NAMES[g.site],Trials.OBJECTIVES[g.site],
			_status,_action,REPLAY if _replay else FIRST_VISIT]
	queue_redraw()

func _glass(g: Trials) -> String:
	_lit = g.open
	if g.cooling > 0.0:
		return "Glass cooling   ·   it drains in a moment"
	if g.flow >= 0.0:
		return "Casting   ·   %d%%" % int(100*g.cast) if g.open and g.flow >= g.channel.size() else "Glass flowing"
	if g.open:
		return "Channel open to the mould   ·   F to pour"
	if g.channel.is_empty():
		return "Turn the marked tile under the pot"
	return "Turn the marked tile   ·   the glass stops there"

func _press(g: Trials) -> String:
	_lit = g.in_window()
	if g.strike > 0.0:
		return "Seam %d of %d forged" % [g.score,Trials.SEAMS]
	var reading := "Strike now" if _lit else ("Seam approaching" if g.closeness() > 0.55 else "Watch the glowing seams")
	return reading+"   ·   %d / %d" % [g.score,Trials.SEAMS]

func _crane(g: Trials) -> String:
	var h := g.hook()
	_lit = false
	if not g.carrying:
		if absf(h.x-g.disc.x) > Trials.GRAB_REACH:
			return "Move over the disc   ·   A / D"
		if g.magnet_gap() > Trials.GRAB_GAP:
			return "Lower the magnet onto it   ·   S"
		_lit = true
		return "Magnet ready   ·   Space to lift"
	var dx := h.x-Trials.SEAT.x
	if absf(dx) > Trials.SEAT.y:
		return "Carry it to the ring   ·   %s" % ("D" if dx < 0.0 else "A")
	if absf(dx) > Trials.SEAT_TOLERANCE:
		return "Centre it over the ring mark"
	if g.tip_speed() > Trials.SETTLED:
		return "Let the swing settle"
	if g.drop_height() > Trials.RELEASE_HEIGHT:
		return "Lower it closer   ·   S"
	_lit = true
	return "Steady   ·   Space to release"

func _draw() -> void:
	if _game == null or size.x < 16.0 or size.y < 16.0:
		return
	var g := _game
	var index := g.site
	var accent := EMBER.lerp(GOLD,_glow)
	var badge := deco_badge(index,String(Trials.NAMES[index]).to_upper(),EDGE,_replay,GOLD)
	var exits := deco_exits("Esc  Leave" if g.won else "H  How to   ·   Esc  Leave",EDGE)
	var n: int = Trials.SLOTS[index]
	var share := g.progress()
	deco_progress(badge.end.x,exits.position.x,["glass","hammer","magnet"][index],floori(share*n+0.001),n,share,GOLD,EDGE)
	var strip := deco_controls(_action,accent)
	if g.won:
		deco_won(_result,strip.position.y)
	else:
		_cue(strip.position.y,accent)

## The next step, without words: the key that helps now is lit.
func _cue(above: float, accent: Color) -> void:
	var g := _game
	var verdict := 0
	if g.feedback_left > 0.0:
		var said := g.feedback
		if "forged" in said or said.begins_with("Disc held"):
			verdict = 1
		elif said.begins_with("The glass") or said.begins_with("It skidded") or said.begins_with("Off the ring") or said.begins_with("A touch"):
			verdict = -1
	match g.site:
		Trials.Site.GLASS:
			if g.busy():
				deco_cue([["icon","flame",GOLD],["bar",g.cast if g.open and g.flow >= g.channel.size() else clampf(g.flow/maxf(1.0,g.channel.size()),0.0,1.0),EMBER,190.0]],GOLD,above,300.0,verdict)
				return
			var goal := Vector2i(g.blocked%Trials.COLS,g.blocked/Trials.COLS) if g.blocked >= 0 else g.cursor
			var way := goal-g.cursor
			deco_cue([["key","A",way.x < 0],["key","D",way.x > 0],["key","W",way.y < 0],["key","S",way.y > 0],
				["key","Space",not g.open and way == Vector2i.ZERO],["key","F",g.open]],accent,above,300.0,verdict)
		Trials.Site.PRESS:
			deco_cue([["bar",g.closeness(),GOLD if _lit else EMBER,190.0,1.0-g.window()/0.9,1.0],["key","Space",_lit]],accent,above,300.0,verdict)
		Trials.Site.CRANE:
			var h := g.hook()
			var side := 0.0
			var low := 0.0
			var act := false
			var hang := false
			if not g.carrying:
				if absf(h.x-g.disc.x) > Trials.GRAB_REACH:
					side = signf(g.disc.x-h.x)
				elif g.magnet_gap() > Trials.GRAB_GAP:
					low = 1.0
				else:
					act = true
			else:
				var dx := h.x-Trials.SEAT.x
				if absf(dx) > Trials.SEAT_TOLERANCE:
					side = -signf(dx)
				elif g.tip_speed() > Trials.SETTLED:
					hang = true
				elif g.drop_height() > Trials.RELEASE_HEIGHT:
					low = 1.0
				else:
					act = true
			deco_cue([["key","A",side < 0.0],["key","D",side > 0.0],["key","W",false],["key","S",low > 0.0],
				["icon","swing",GOLD if hang else Color(IVORY,0.25),26.0],["key","Space",act]],accent,above,330.0,verdict)
