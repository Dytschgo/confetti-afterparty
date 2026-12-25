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
const TIPS := [
	"The warm groove shows how far the glass will run. Turn the tile where it ends.",
	"The turntable brings each seam round. Strike as it meets the hammer's marker.",
	"The load swings with the trolley. Ease off and let it settle before setting down.",
]
const NEXT := [
	"Next   ·   forge its golden frame at the Sun Press",
	"Next   ·   carry the finished disc to the Sunfire",
	"The Sunfire burns over the harbour",
]
const FIRST_VISIT := "Esc leaves at any time   ·   an unfinished game starts over next visit"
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
		_action = "E  Return to the foundry   ·   Esc  Leave"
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
	return "Channel runs %d %s   ·   turn the marked tile" % [g.channel.size(),"tile" if g.channel.size() == 1 else "tiles"]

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
	var index := _game.site
	var accent := EMBER.lerp(GOLD,_glow)
	var badge := deco_badge(index,String(Trials.NAMES[index]).to_upper(),EDGE,_replay,GOLD)
	var exits := deco_exits("E  Return   ·   Esc  Leave" if _game.won else "Esc  Leave",EDGE)
	var n: int = Trials.SLOTS[index]
	var tip: String = "" if _game.won else TIPS[index]
	deco_header(badge.end.x,exits.position.x,Trials.OBJECTIVES[index],n,_game.progress(),GOLD,
		tip,MUTED,EDGE,SLOT)
	var strip := deco_controls(_action,accent)
	var hint := deco_caption(REPLAY if _replay else FIRST_VISIT,MUTED,strip.position.y)
	deco_status(_status,accent.lightened(0.18),hint.position.y,21)
