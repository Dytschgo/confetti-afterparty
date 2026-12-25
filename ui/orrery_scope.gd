extends "res://ui/deco_scope.gd"
## A thin instrument bezel around the flight view. Leave the middle clear.
## Layout, keycaps and safe-area padding come from ui/deco_scope.gd.
const Trial = preload("res://game/scale/orrery_trials.gd")
const Metal = preload("res://ui/ui_theme.gd")
const TEAL := Color("71ffe9")
const GOLD := Color("ffc36a")
const WHITE := Color("fff6e3")
const INK := Color("071123ec")
const OBJECTIVES := [
	"Fly through five rings",
	"Cover the sun and hold the eclipse",
	"Curve the comet into both beacons"
]
const CONTROLS := [
	"A / D  Switch lanes",
	"WASD  Move the moon",
	"A / D  Aim   ·   Space  Launch"
]
var _name_font := Metal.font(700,false,2)
var _readout := Metal.font(600,true)
var _caption := Metal.font(500)
var _game: Trial
var _replay := false
var _status := ""
var _action := ""
var _fill := 0.0
var _lit := false
var _result := ""

func setup(model: Trial, again: bool) -> void:
	_game = model
	_replay = again
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()

func refresh() -> void:
	var g := _game
	_lit = false
	_action = CONTROLS[g.site]
	var reading := ""
	match g.site:
		Trial.Lab.ICE:
			_fill = float(g.score)/Trial.LANES.size()
			if not g.won:
				var need: int = Trial.LANES[g.score]-g.lane
				_lit = need==0
				reading = "On course" if _lit else ("Move left" if need<0 else "Move right")
				reading += "   ·   %d / 5"%g.score
		Trial.Lab.ECLIPSE:
			_fill = g.exposure/Trial.EXPOSURE
			_lit = g.moon.distance_to(g.sun)<=Trial.ALIGN
			reading = "Hold steady" if _lit else "Line up the discs"
			reading += "   ·   %d%%"%int(100*_fill)
		Trial.Lab.TWINS:
			_fill = float(g.score)/2.0
			_lit = g.hit
			reading = "On target" if g.hit else "Aim the dotted path"
			if g.flight>=0.0:
				reading = "In flight"
			reading += "   ·   %d / 2"%g.score
	if g.feedback_left>0.0:
		reading = g.feedback
	if g.won:
		reading = "Replay complete" if _replay else _result
		_action = "E  Return to the hall"
		_lit = true
	if _status!=reading:
		_status = reading
		accessibility_name = "%s. %s. %s. %s. Escape to leave." % [Trial.NAMES[g.site],OBJECTIVES[g.site],_status,_action]
	queue_redraw()

func result(message: String) -> void:
	_result = message
	refresh()

## Kept for subclasses: a centred plate in the shared Deco style.
func _plate(centre: Vector2, width: float, h: float, edge: Color) -> void:
	deco_plate(Rect2(centre-Vector2(width,h)*0.5,Vector2(width,h)),edge)

## Kept for subclasses: centred text clipped to the safe width.
func _line(at: Vector2, text: String, face: Font, px: int, color: Color) -> void:
	deco_text(at.x,at.y,text,face,px,color,deco_safe().size.x)

## Heading shown in the top-centre plate; subclasses may override.
func _heading() -> String:
	return OBJECTIVES[_game.site]

func _marks() -> int:
	return 2 if _game.site==Trial.Lab.TWINS else 5

func _draw() -> void:
	if not _game or size.x < 16.0 or size.y < 16.0:
		return
	var index := _game.site
	var accent := TEAL if _lit else GOLD
	var rim := Color("c9a066")
	var badge := deco_badge(index,String(Trial.NAMES[index]).to_upper(),rim,_replay,TEAL)
	var exits := deco_exits("E  Return   ·   Esc  Leave" if _game.won else "Esc  Leave",rim)
	deco_header(badge.end.x,exits.position.x,_heading(),_marks(),_fill,accent,"",WHITE,rim)
	var strip := deco_controls(_action,accent)
	deco_status(_status,accent,strip.position.y)
