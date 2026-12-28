extends "res://ui/deco_scope.gd"
## A thin instrument bezel around the flight view. Leave the middle clear.
## Layout, keycaps and safe-area padding come from ui/deco_scope.gd.
const Trial = preload("res://game/scale/orrery_trials.gd")
const Metal = preload("res://ui/ui_theme.gd")
const TEAL := Metal.TEAL_LIGHT
const GOLD := Metal.AMBER
const WHITE := Metal.IVORY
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
	_deco_still = model._slow
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()

## The host may replace the win line with its own award.
func result(message: String) -> void:
	_result = message
	refresh()

func refresh() -> void:
	pass
