extends Node3D
signal note(tier: int)
## One visit to a terminal attraction. The host owns time, input routing,
## the return camera and any persistent effect of the victory edge.
const Trials = preload("trials.gd")
const Stage = preload("stage.gd")
const Scope = preload("scope.gd")
const STAGES := [preload("departures.gd"), preload("freight.gd"), preload("island.gd")]

var game: Trials
var screen := Scope.new()
var _view: Stage
var _down := {}
var _mouse_lane := 0.0
var _reported := false
var _last_score := 0

func setup(site: int, replay: bool, low: bool, reduced: bool, room: Node3D = null) -> void:
	game = Trials.new(site, reduced, replay)
	_view = STAGES[site].new()
	add_child(_view)
	_view.setup(game, low, room)
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	layer.add_child(screen)
	screen.setup(game, replay)

func handle(event: InputEvent) -> bool:
	if game.site == Trials.Site.ISLAND and not game.won:
		if event is InputEventMouseButton:
			# Separate holds so releasing the mouse never lifts a held key.
			if event.pressed:
				if event.button_index == MOUSE_BUTTON_MIDDLE:
					game.boost()
				elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
					_down[-event.button_index] = true
					if event.button_index == MOUSE_BUTTON_LEFT:
						_mouse_lane = game.boat_x
			else:
				_down.erase(-event.button_index)
		elif event is InputEventMouseMotion and _down.has(-MOUSE_BUTTON_LEFT):
			_mouse_lane = clampf(_mouse_lane + event.relative.x * 0.04, -Trials.CHANNEL, Trials.CHANNEL)
	if not event is InputEventKey:
		return false
	if event.echo:
		return false
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if not event.pressed:
		_down.erase(key)
		return false
	if key == KEY_ESCAPE:
		return true
	if _down.has(key):
		return false
	_down[key] = true
	if game.won:
		return key in [KEY_E, KEY_ENTER, KEY_KP_ENTER]
	if key == KEY_R:
		_down.clear()
		game.retry()
	elif game.site == Trials.Site.DEPARTURES:
		if key in [KEY_A, KEY_LEFT]:
			game.throw_lever(0)
		elif key in [KEY_W, KEY_UP]:
			game.throw_lever(1)
		elif key in [KEY_D, KEY_RIGHT]:
			game.throw_lever(2)
	elif key == KEY_SPACE and game.site == Trials.Site.FREIGHT:
		game.lower()
	elif game.site == Trials.Site.ISLAND and key in [KEY_SPACE, KEY_SHIFT]:
		game.boost()
	return false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_down.clear()

func _held(primary: Key, alternate: Key) -> int:
	return 1 if _down.has(primary) or _down.has(alternate) else 0

func advance(delta: float) -> bool:
	var axis := Vector2(_held(KEY_D, KEY_RIGHT) - _held(KEY_A, KEY_LEFT),
		_held(KEY_W, KEY_UP) - _held(KEY_S, KEY_DOWN))
	if _down.has(-MOUSE_BUTTON_LEFT):
		if axis.x == 0.0:
			axis.x = clampf((_mouse_lane - game.boat_x) / 2.4, -1.0, 1.0)
		else:
			_mouse_lane = game.boat_x
		axis.y = 1.0
	if game.site == Trials.Site.ISLAND and (_down.has(-MOUSE_BUTTON_RIGHT) or _held(KEY_S, KEY_DOWN)):
		axis.y = -1.0
	var misses := game.misses
	game.advance(delta, axis)
	if game.site == Trials.Site.ISLAND and game.misses != misses:
		# A held throttle must not take off again after a grounding.
		_down.clear()
	_view.present(delta)
	screen.refresh()
	# A case waiting at the fork can finish in handle(), between ticks.
	if game.won and not _reported:
		_reported = true
		note.emit(4)
		return true
	if game.score>_last_score and not game.won:
		note.emit(clampi(game.score,1,3))
	_last_score = game.score
	return false
