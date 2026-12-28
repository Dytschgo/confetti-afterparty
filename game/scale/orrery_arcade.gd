extends Node3D
## The hall forwards both pointer and keyboard events. Own their held state
## here so an input used to enter the instrument cannot launch a round.
const Controls = preload("res://game/controls.gd")
const Trials = preload("res://game/scale/orrery_trials.gd")
const Stage = preload("res://game/scale/orrery_space.gd")
const Scope = preload("res://game/scale/activities/orbital_scope.gd")
const EclipseMesh = preload("res://game/scale/activities/orbital_mesh_eclipse.gd")
signal note(tier: int)
var game: Trials
var screen := Scope.new()
var _view := Stage.new()
var _eclipse := EclipseMesh.new()
var _down := {}
var _mouse_down := false
var _reported := false
var _last_score := 0
var _record_path := ""

func setup(site: int, replay: bool, low: bool, reduced: bool, room: Node3D = null) -> void:
	game = Trials.new(site, reduced, replay)
	add_child(_view)
	_view.setup(game, low, reduced)
	# A mapped venue sits in the real hall. Keep even the outermost aiming
	# points clear of its lecterns and drifting paper, without hiding props.
	_view.position = Vector3.UP * 640.0 if is_instance_valid(room) else Vector3.ZERO
	if site == Trials.Lab.ECLIPSE:
		_eclipse.setup(_view, game)
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	layer.add_child(screen)
	screen.setup(game, replay)

func set_record_path(path: String) -> void:
	if game.site != Trials.Lab.ICE or path.is_empty():
		return
	_record_path = path
	var record := ConfigFile.new()
	if record.load(path) == OK:
		game.best_gates = maxi(0,int(record.get_value("ice_belt","gates",0)))
		game.best_speed = clampf(float(record.get_value("ice_belt","speed",0.0)),0.0,62.0)
	screen.refresh()

func save_record() -> bool:
	if _record_path.is_empty() or not game.won:
		return true
	if game.score <= game.best_gates and game.peak_speed <= game.best_speed:
		return true
	# A new collection profile writes its whole campaign into one slot.
	# Its separate Tour directory may not exist before the first record.
	if DirAccess.make_dir_recursive_absolute(_record_path.get_base_dir()) != OK:
		return false
	var record := ConfigFile.new()
	record.set_value("ice_belt","gates",maxi(game.score,game.best_gates))
	record.set_value("ice_belt","speed",maxf(game.peak_speed,game.best_speed))
	return record.save(_record_path) == OK

func _aim_from_pointer(event: InputEventMouse) -> void:
	if game.site == Trials.Lab.ICE and not event.has_meta(Controls.SYNTHETIC_POINTER):
		game.point_at(_view.sight(event.position))

func handle(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		_aim_from_pointer(event)
		return false
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			return event.pressed and _reported
		if event.button_index != MOUSE_BUTTON_LEFT:
			return false
		if event.pressed and not _mouse_down:
			_aim_from_pointer(event)
			game.launch()
		_mouse_down = event.pressed
		_sync_thrust()
		return false
	if not event is InputEventKey or event.echo:
		return false
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if not event.pressed:
		_down.erase(key)
		_sync_thrust()
		return false
	if key == KEY_ESCAPE or (_reported and key in [KEY_E, KEY_ENTER, KEY_KP_ENTER]):
		return true
	if _down.has(key):
		return false
	_down[key] = true
	if key in [KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D]:
		game.steer(-1 if key in [KEY_LEFT, KEY_A] else 1)
	elif key == KEY_SPACE:
		game.launch()
	return false

func _sync_thrust() -> void:
	if game.site == Trials.Lab.TWINS:
		game.thrust = game.flight >= 0.0 and (_mouse_down or _down.has(KEY_SPACE))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and game:
		_down.clear()
		_mouse_down = false
		_sync_thrust()

## Report each award once, even when a press scores before the next tick.
func advance(delta: float) -> bool:
	game.advance(delta)
	_view.present(delta)
	if game.site == Trials.Lab.ECLIPSE:
		_eclipse.present(game)
	screen.refresh()
	var finished := game.won and not _reported
	if finished:
		_reported = true
		note.emit(4)
	elif game.score > _last_score:
		note.emit(mini(3, game.score))
	_last_score = game.score
	return finished
