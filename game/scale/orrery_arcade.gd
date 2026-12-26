extends Node3D
## Own the attempt's camera, input and overlay together. Never sample the
## hall's held keys when entering a lab. E and Esc are edge-triggered.
const Trials = preload("res://game/scale/orrery_trials.gd")
const Stage = preload("res://game/scale/orrery_space.gd")
const Scope = preload("res://game/scale/activities/orbital_scope.gd")
const EclipseMesh = preload("res://game/scale/activities/orbital_mesh_eclipse.gd")
const ORRERY = preload("res://assets/props/rebuild/orbital_orrery.glb")
signal note(tier: int)
var game: Trials
var screen := Scope.new()
var _view := Stage.new()
var _eclipse := EclipseMesh.new()
var _down := {}
var _repeat_delay := 0.0
var _reported := false
var _record_path := ""

func setup(site: int, replay: bool, low: bool, reduced: bool, room: Node3D = null) -> void:
	game = Trials.new(site,reduced)
	add_child(_view)
	_view.setup(game,low,reduced)
	_view.position = Vector3.ZERO
	if is_instance_valid(room) and site == Trials.Lab.ICE:
		# Use the flight stage's own planet, stars and camera. The pavilion's
		# arch and a live paper drift otherwise cover the entire left lane.
		_view.position = Vector3.UP * 640.0
	elif is_instance_valid(room):
		_bind_room(room)
	elif site != Trials.Lab.ICE:
		var art := ORRERY.instantiate() as Node3D
		_view.add_child(art)
		art.position = Vector3(-5.1,-3.15,-13.5)
		art.scale = Vector3.ONE*0.46
	if site == Trials.Lab.ECLIPSE:
		_eclipse.setup(_view,game)
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	layer.add_child(screen)
	screen.setup(game,replay)


func _bind_room(room: Node3D) -> void:
	const ORIGINS := [Vector3(-8.9,3.4,-1.1),Vector3(4.34,5.24,-7.86),Vector3(18.5,4.55,-7.2)]
	const YAW := [1.01,0.0,-PI/2]
	const ZOOM := [0.51,0.43,0.48]
	_view.transform = Transform3D(Basis(Vector3.UP,YAW[game.site]).scaled(Vector3.ONE*ZOOM[game.site]),ORIGINS[game.site])
	for child in _view.get_children():
		if child is MeshInstance3D and child.material_override == _view._sky:
			child.hide()
	# Keep the 3D lectern nameplate from overlapping the bottom-center TWINS HUD prompt.
	if game.site == Trials.Lab.TWINS:
		for child in room.get_children():
			if child is Label3D and (child as Label3D).text == "TWINS" and child.visible:
				child.hide()
				tree_exiting.connect(func() -> void:
					if is_instance_valid(child):
						child.show()
				, CONNECT_ONE_SHOT)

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

func handle(event: InputEvent) -> bool:
	if not event is InputEventKey:
		return false
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if event.echo:
		return false
	if not event.pressed:
		_down.erase(key)
		return false
	if key==KEY_ESCAPE or (game.won and key in [KEY_E,KEY_ENTER,KEY_KP_ENTER]):
		return true
	if _down.has(key) or (game.won and game.site != Trials.Lab.ICE) or game.crashed:
		return false
	_down[key] = true
	if game.site == Trials.Lab.ECLIPSE:
		if key in [KEY_Q,KEY_E]:
			game.turn_outer(-1 if key == KEY_Q else 1)
		elif key in [KEY_Z,KEY_X]:
			game.turn_inner(-1 if key == KEY_Z else 1)
	elif key in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]:
		game.steer(-1 if key in [KEY_LEFT,KEY_A] else 1)
		_repeat_delay = 0.18
	elif key==KEY_SPACE:
		game.launch()
	return false

func _pressed(primary: Key, alternate: Key) -> int:
	return 1 if _down.has(primary) or _down.has(alternate) else 0

## Returns true once on the frame that actually completes the game.
func advance(delta: float) -> bool:
	var before := game.score
	var input := Vector2(_pressed(KEY_D,KEY_RIGHT)-_pressed(KEY_A,KEY_LEFT),
		_pressed(KEY_W,KEY_UP)-_pressed(KEY_S,KEY_DOWN))
	if game.site==Trials.Lab.TWINS and _repeat_delay>0.0:
		_repeat_delay -= delta
		input.x = 0.0
	game.advance(delta,input)
	_view.present(delta)
	if game.site == Trials.Lab.ECLIPSE:
		_eclipse.present(game)
	if game.won and not _reported:
		_reported = true
		screen.refresh()
		note.emit(4)
		return true
	if game.score!=before:
		note.emit(mini(3,game.score))
	screen.refresh()
	return false
