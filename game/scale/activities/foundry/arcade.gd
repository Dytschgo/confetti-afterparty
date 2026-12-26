extends Node3D
## Public entry for the three optional Ember Foundry activities.
## The host adds this node, calls setup() once, routes key events to handle()
## and alone ticks advance(). This node owns its Camera3D and a CanvasLayer 11
## overlay, builds everything in local space and changes nothing outside itself:
## no wallet, pickups, saves or hall state. Campaign persistence is the host's.
## Never sample the hall's held keys on entry; E and Esc are edge-triggered.
const Trials = preload("res://game/scale/activities/foundry/trials.gd")
const Stage = preload("res://game/scale/activities/foundry/stage.gd")
const Scope = preload("res://game/scale/activities/foundry/scope.gd")
enum Site { GLASSWORKS, SUN_PRESS, CRANE }
## Optional cue for the host's sound: 1–3 for progress, 4 once on the win.
signal note(tier: int)
signal tool_cue(event: String)
var game: Trials
var screen: Scope
var _view: Stage
var _down := {}
var _reported := false
var _last_score := 0

## site 0 Glassworks, 1 Sun Press, 2 Crane Bay. replay only changes the copy.
func setup(site: int, replay: bool, low: bool, reduced: bool, room: Node3D = null) -> void:
	game = Trials.new(site,reduced)
	_view = Stage.new()
	add_child(_view)
	_view.setup(game, low, reduced, room)
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	screen = Scope.new()
	layer.add_child(screen)
	screen.setup(game,replay,reduced)

## Returns true only to ask the host to close: Escape at any time, or E / Enter
## after the win. Every other key is consumed here or ignored.
func handle(event: InputEvent) -> bool:
	if game == null or not event is InputEventKey:
		return false
	var press := event as InputEventKey
	var key: Key = press.physical_keycode if press.physical_keycode != KEY_NONE else press.keycode
	if press.echo:
		return false
	if not press.pressed:
		_down.erase(key)
		return false
	if key == KEY_ESCAPE:
		return true
	if game.won:
		return key in [KEY_E,KEY_ENTER,KEY_KP_ENTER]
	if _down.has(key):
		return false
	_down[key] = true
	match game.site:
		Trials.Site.GLASS:
			if key in [KEY_LEFT,KEY_A]:
				game.move(Vector2i.LEFT)
			elif key in [KEY_RIGHT,KEY_D]:
				game.move(Vector2i.RIGHT)
			elif key in [KEY_UP,KEY_W]:
				game.move(Vector2i.UP)
			elif key in [KEY_DOWN,KEY_S]:
				game.move(Vector2i.DOWN)
			elif key in [KEY_SPACE,KEY_R]:
				game.turn()
			elif key == KEY_F:
				game.pour()
		Trials.Site.PRESS:
			if key == KEY_SPACE:
				game.hammer()
		Trials.Site.CRANE:
			if key == KEY_SPACE:
				game.magnet()
	return false

func _held(primary: Key, alternate: Key) -> int:
	return 1 if _down.has(primary) or _down.has(alternate) else 0

## Returns true exactly once, on the first tick after the game is won, even
## when the winning move arrived through handle().
func advance(delta: float) -> bool:
	if game == null:
		return false
	var axis := Vector2(_held(KEY_D,KEY_RIGHT)-_held(KEY_A,KEY_LEFT),
		_held(KEY_W,KEY_UP)-_held(KEY_S,KEY_DOWN))
	game.advance(delta,axis)
	_view.present(delta)
	for event in game.cues:
		tool_cue.emit(event)
	game.cues.clear()
	screen.refresh()
	if game.won and not _reported:
		_reported = true
		_last_score = game.score
		note.emit(4)
		return true
	if game.score != _last_score:
		_last_score = game.score
		note.emit(clampi(game.score,1,3))
	return false
