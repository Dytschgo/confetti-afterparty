extends Node3D
## Public entry for the three optional Midnight Express minigames.
## Owns its local-space Stage (with current Camera3D) and CanvasLayer 11 HUD.
## Host adds this node at y=640, calls setup(site, replay, low, reduced),
## routes handle(event) -> bool (true ONLY for exit), and ticks advance(delta) -> bool
## (true ONCE ONLY upon win, including input-driven wins and delta == 0.0).

const Trials = preload("res://game/scale/activities/express/trials.gd")
const Stage = preload("res://game/scale/activities/express/stage.gd")
const Scope = preload("res://game/scale/activities/express/scope.gd")

signal note(tier: int)

var game: Trials
var screen := Scope.new()
var _view := Stage.new()
var _layer := CanvasLayer.new()
var _down := {}
var _reported_win := false
var _last_score := 0
var _last_pulse := 0
var _pointer := Vector2.ZERO
var _pointer_drive := 0
var _steam := false
var _drag := -1
var _drag_start := Vector2.ZERO
var _drag_steps := 0


func setup(site: int, replay: bool, low: bool, reduced: bool, room: Node3D = null) -> void:
	_release_controls()
	_reported_win = false
	_last_score = 0
	_last_pulse = 0
	game = Trials.new(site, reduced)
	if _view.get_parent() == null:
		add_child(_view)
	_view.setup(game, low, reduced, room)
	_layer.layer = 11
	if _layer.get_parent() == null:
		add_child(_layer)
	if screen.get_parent() == null:
		_layer.add_child(screen)
	screen.setup(game, replay)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_controls()
	elif what == NOTIFICATION_DISABLED:
		# How to disables the attempt but still forwards button releases.
		# Cancel the pickup so releasing cannot finish a tap or drag.
		_drag = -1


func _release_controls() -> void:
	_down.clear()
	_pointer_drive = 0
	_steam = false
	_drag = -1


func _retry() -> void:
	_release_controls()
	game.reset()
	_last_score = game.score
	_last_pulse = game.event_pulse
	_view.present(0.0)
	screen.refresh()


func _slide(point: Vector2, released: bool) -> void:
	if _drag < 0 or game.selected_trunk != _drag or game.won:
		return
	var horizontal := bool(game.trunks[_drag].horiz)
	var axis: Vector2 = _view._velvet.slide_axis(_drag, horizontal)
	var direction := Vector2i.RIGHT if horizontal else Vector2i.DOWN
	var cells := (point - _drag_start).dot(axis) / maxf(1.0, axis.length_squared())
	var target := clampi(roundi(cells), -Trials.BOARD_SIZE, Trials.BOARD_SIZE)
	# A tap on either end moves one space. A drag follows the pointer one
	# legal cell at a time, even when the mouse skips over several cells.
	if released and _drag_steps == 0 and point.distance_to(_drag_start) < 7.0:
		var center: Vector2 = _view._velvet.trunk_center(_drag)
		var side := (point - center).dot(axis.normalized())
		if absf(side) > axis.length() * 0.15:
			target = int(signf(side))
	while target != _drag_steps:
		var step := signi(target - _drag_steps)
		if not game.velvet_direction(direction * step):
			break
		_drag_steps += step


func _mouse(button: InputEventMouseButton) -> bool:
	_pointer = button.position
	var left := button.button_index == MOUSE_BUTTON_LEFT
	var right := button.button_index == MOUSE_BUTTON_RIGHT
	if game.won or game.failed:
		if button.pressed and left and game.failed:
			_retry()
			return false
		return button.pressed and (left or right)
	match game.site:
		Trials.Site.JUNCTION:
			if left:
				_steam = false
				if button.pressed:
					var lever: int = _view._junction.lever_at(_pointer)
					if lever >= 0:
						game.throw_lever(lever)
					else:
						game.dispatch_train()
						_steam = true
		Trials.Site.VELVET:
			if left and button.pressed:
				_drag = _view._velvet.trunk_at(_pointer)
				_drag_start = _pointer
				_drag_steps = 0
				if _drag >= 0:
					game.select_trunk(_drag)
			elif left:
				_slide(_pointer, true)
				_drag = -1
			elif button.pressed:
				_drag = -1
				if right:
					game.undo_velvet_move()
				elif button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
					game.cycle_trunk(-1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		Trials.Site.SUMMIT:
			if left or right:
				var drive := 1 if left else -1
				if button.pressed or _pointer_drive == drive:
					_pointer_drive = drive if button.pressed else 0
	return false


func handle(event: InputEvent) -> bool:
	if not game:
		return false
	if event is InputEventMouseButton:
		return _mouse(event)
	if event is InputEventMouseMotion:
		_pointer = event.position
		if _drag >= 0:
			_slide(_pointer, false)
		return false
	if not event is InputEventKey:
		return false
	var key_event := event as InputEventKey
	if key_event.echo:
		return false
	var key: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
	if not key_event.pressed:
		_down.erase(key)
		return false
	# Exit request: Escape any time, or E / Enter after win.
	if key == KEY_ESCAPE or (game.won and key in [KEY_E, KEY_ENTER, KEY_KP_ENTER]):
		return true
	if _down.has(key) or game.won:
		return false
	_down[key] = true
	_drag = -1
	if key == KEY_R:
		_retry()
		return false
	if game.failed:
		if key == KEY_SPACE:
			_retry()
		return false
	match game.site:
		Trials.Site.JUNCTION:
			if key in [KEY_1, KEY_A, KEY_LEFT]:
				game.throw_lever(0)
			elif key in [KEY_2, KEY_S, KEY_DOWN]:
				game.throw_lever(1)
			elif key in [KEY_3, KEY_D, KEY_RIGHT]:
				game.throw_lever(2)
			elif key in [KEY_SPACE, KEY_W, KEY_UP]:
				game.dispatch_train()
		Trials.Site.VELVET:
			if key in [KEY_W, KEY_UP]:
				game.velvet_direction(Vector2i(0, -1))
			elif key in [KEY_S, KEY_DOWN]:
				game.velvet_direction(Vector2i(0, 1))
			elif key in [KEY_A, KEY_LEFT]:
				game.velvet_direction(Vector2i(-1, 0))
			elif key in [KEY_D, KEY_RIGHT]:
				game.velvet_direction(Vector2i(1, 0))
			elif key == KEY_TAB:
				game.cycle_trunk(-1 if key_event.shift_pressed else 1)
			elif key == KEY_Q:
				game.cycle_trunk(-1)
			elif key == KEY_SPACE:
				game.focus_blocker_or_hero()
			elif key in [KEY_Z, KEY_BACKSPACE]:
				game.undo_velvet_move()
			elif key >= KEY_1 and key <= KEY_8:
				game.select_trunk(int(key) - int(KEY_1))
		Trials.Site.SUMMIT:
			pass
	return false


func _pressed(primary: Key, alternate: Key) -> float:
	return 1.0 if (_down.has(primary) or _down.has(alternate)) else 0.0


## Advances the active minigame and presentation. Returns true ONCE ONLY upon win,
## including input-driven wins followed by advance(0.0).
func advance(delta: float) -> bool:
	if not game:
		return false
	var input := Vector2.ZERO
	var action_hold := false
	match game.site:
		Trials.Site.JUNCTION:
			action_hold = _steam or _down.has(KEY_SPACE) or _down.has(KEY_W) or _down.has(KEY_UP)
		Trials.Site.SUMMIT:
			input = Vector2(
				_pressed(KEY_D, KEY_RIGHT) - _pressed(KEY_A, KEY_LEFT),
				_pressed(KEY_W, KEY_UP) - _pressed(KEY_S, KEY_DOWN)
			)
			action_hold = _down.has(KEY_SPACE)
			if _pointer_drive:
				var offset := _pointer.x / maxf(1.0, get_viewport().get_visible_rect().size.x) - 0.5
				# RT sends a centred click. Leave steering to the stick or keys
				# until the pointer moves out of its dead zone.
				var steer := smoothstep(0.045, 0.34, absf(offset))
				if steer > 0.0:
					input.x = signf(offset) * steer
				input.y = float(_pointer_drive)
	game.advance(delta, input, action_hold)
	_view.present(delta)
	var newly_won := game.won and not _reported_win
	if newly_won:
		_reported_win = true
		note.emit(4)
	elif game.score != _last_score:
		note.emit(clampi(game.score, 1, 3))
	elif game.event_pulse != _last_pulse:
		note.emit(1)
	_last_score = game.score
	_last_pulse = game.event_pulse
	screen.refresh()
	return newly_won
