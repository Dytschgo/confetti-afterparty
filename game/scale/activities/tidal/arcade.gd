extends Node3D
## Public entry for the three optional Tidal Observatory activities.
## Owns its local-space stage (with the current Camera3D) and a CanvasLayer 11
## HUD; nothing else is touched. The host positions this node, routes input
## to handle(event), ticks advance(delta) and owns rewards, pumps and replay.
##   site 0  Whale Gallery     frame moving creatures and snap a field journal
##   site 1  Pearl Current     steer a pearl into three shells with a water jet
##   site 2  The Sunken Grand  pilot a mini sub, recover the hotel bell

const Trials = preload("res://game/scale/activities/tidal/trials.gd")
const Scope = preload("res://game/scale/activities/tidal/scope.gd")
const MODELS := [
	preload("res://game/scale/activities/tidal/whale_gallery.gd"),
	preload("res://game/scale/activities/tidal/pearl_current.gd"),
	preload("res://game/scale/activities/tidal/sunken_grand.gd"),
]
const VIEWS := [
	preload("res://game/scale/activities/tidal/stage_whale.gd"),
	preload("res://game/scale/activities/tidal/stage_pearl.gd"),
	preload("res://game/scale/activities/tidal/stage_wreck.gd"),
]

signal note(tier: int)

var game
var screen := Scope.new()
var _view
var _layer := CanvasLayer.new()
var _down := {}
var _reported_win := false
var _last_score := 0
var _last_pulse := 0
## Left mouse held: acts exactly like holding Space (snap, spray, claw).
var _click_hold := false
## Right or middle mouse held: drag-to-pan when the pointer is not captured.
var _drag := false


func setup(site: int, replay: bool, low: bool, reduced: bool, room: Node3D = null) -> void:
	var which := clampi(site, 0, MODELS.size() - 1)
	_down.clear()
	_reported_win = false
	game = MODELS[which].new(which, reduced)
	_last_score = game.score
	_last_pulse = game.pulse
	_view = VIEWS[which].new()
	add_child(_view)
	_view.setup(game, low, reduced, room, which)
	_layer.layer = 11
	add_child(_layer)
	_layer.add_child(screen)
	screen.setup(game, replay)


func _retry() -> void:
	_down.clear()
	_click_hold = false
	game.reset()
	_reported_win = false
	_last_score = game.score
	_last_pulse = game.pulse
	_view.present(0.0)
	screen.refresh()


## Returns true only when the player asks to leave: Esc any time, or
## E / Enter once the activity is complete. Mouse input never leaves:
## left click mirrors Space, the wheel zooms the Whale Gallery lens and
## pointer motion pans it (always while captured, or with a right/middle drag).
func handle(event: InputEvent) -> bool:
	if game == null:
		return false
	if event is InputEventMouseButton:
		_mouse_button(event as InputEventMouseButton)
		return false
	if event is InputEventMouseMotion:
		_mouse_motion(event as InputEventMouseMotion)
		return false
	if not event is InputEventKey:
		return false
	var key_event := event as InputEventKey
	if key_event.echo:
		return false
	var key: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
	if not key_event.pressed:
		var was_down := _down.has(key)
		_down.erase(key)
		if was_down and key == KEY_SPACE and not game.won:
			game.release()
		return false
	if key == KEY_ESCAPE:
		return true
	if game.won:
		return key in [KEY_E, KEY_ENTER, KEY_KP_ENTER]
	if _down.has(key):
		return false
	_down[key] = true
	if key == KEY_R:
		_retry()
		return false
	if game.failed:
		if key == KEY_SPACE:
			_retry()
		return false
	if key == KEY_SPACE:
		game.press()
	elif key == KEY_F and game.site == Trials.Site.PEARL:
		game.fetch_pearl()
	screen.refresh()
	return false


func _mouse_button(press: InputEventMouseButton) -> void:
	match press.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not press.pressed or game.site != Trials.Site.WHALES:
				return
			var notches := press.factor if press.factor > 0.0 else 1.0
			game.zoom_step(notches if press.button_index == MOUSE_BUTTON_WHEEL_UP else -notches)
		MOUSE_BUTTON_LEFT:
			if not press.pressed:
				if _click_hold:
					_click_hold = false
					if not game.won:
						game.release()
				return
			if game.won or _click_hold:
				return
			if game.failed:
				_retry()
				return
			_click_hold = true
			game.press()
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			_drag = press.pressed
			return
		_:
			return
	screen.refresh()


func _mouse_motion(motion: InputEventMouseMotion) -> void:
	if game.site != Trials.Site.WHALES or game.won or game.failed:
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _drag:
		game.aim(motion.relative)


func _held(keys: Array) -> float:
	for k in keys:
		if _down.has(k):
			return 1.0
	return 0.0


## Advances the activity and its presentation. Returns true exactly once on
## the frame the win is first observed, including a win caused inside
## handle(event) and with delta == 0.
func advance(delta: float) -> bool:
	if game == null:
		return false
	var axis := Vector2(
		_held([KEY_D, KEY_RIGHT]) - _held([KEY_A, KEY_LEFT]),
		_held([KEY_W, KEY_UP]) - _held([KEY_S, KEY_DOWN]))
	var twist := _held([KEY_E]) - _held([KEY_Q])
	var hold := _down.has(KEY_SPACE) or _click_hold
	game.advance(maxf(0.0, delta), axis, twist, hold)
	_view.present(maxf(0.0, delta))
	var newly_won: bool = game.won and not _reported_win
	if newly_won:
		_reported_win = true
		note.emit(4)
	elif game.score != _last_score and game.score > 0:
		note.emit(clampi(game.score, 1, 3))
	elif game.pulse != _last_pulse:
		note.emit(1)
	_last_score = game.score
	_last_pulse = game.pulse
	screen.refresh()
	return newly_won
