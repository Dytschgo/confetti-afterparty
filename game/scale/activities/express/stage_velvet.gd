extends Node3D
## The Velvet Limited. Each numbered mesh owns its travel accessories and
## pivots on the felt. Only Trials owns board occupancy, undo and completion.

const Trials = preload("res://game/scale/activities/express/trials.gd")
const CABIN = preload("res://assets/props/minigames/express_velvet.glb")

const CELL := 1.05
const BOARD_HALF := 3.0 * CELL
const DECK := 0.20
const TROLLEY_X := 4.74
const LIFT := 0.115
const TILT := 0.038
const BUMP := 0.023

var _stage
var _quiet := false
var _trunk_nodes: Array[Node3D] = []
var _selector := Node3D.new()
var _sel_bars: Array[MeshInstance3D] = []
var _sel_arrows: Array[Node3D] = []
var _heights: Array[float] = []
var _trees: Node3D
var _door_north: Node3D
var _door_south: Node3D
var _exit_pad_mat: StandardMaterial3D

# The undo stack records each legal step's starting cell. Replay that path
# instead of interpolating through a corner when two moves share a cell.
var _played: Array[Dictionary] = []
var _cells: Array[Vector2] = []
var _lift: Array[float] = []
var _moving := -1
var _focus := -1
var _held := false
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _progress := 0.0
var _exit := 0.0
var _bumped := -1
var _last_bump := 0.0


## Raycast in the moving luggage's own space. The miniature in the hall
## and the full-size travelling carriage use different scales and rotations.
func trunk_at(point: Vector2) -> int:
	var camera: Camera3D = _stage.camera
	var origin := camera.project_ray_origin(point)
	var ray := camera.project_ray_normal(point)
	var nearest := INF
	var picked := -1
	for i in _trunk_nodes.size():
		var piece := _trunk_nodes[i] as MeshInstance3D
		var hit: Variant = piece.get_aabb().grow(0.025).intersects_segment(piece.to_local(origin), piece.to_local(origin + ray * camera.far))
		if hit != null:
			var depth := origin.distance_squared_to(piece.to_global(hit))
			if depth < nearest:
				nearest = depth
				picked = i
	return picked


func slide_axis(index: int, horizontal: bool) -> Vector2:
	var camera: Camera3D = _stage.camera
	var center := _trunk_nodes[index].global_position
	var step := global_basis * (Vector3.RIGHT if horizontal else Vector3.BACK) * CELL
	return camera.unproject_position(center + step) - camera.unproject_position(center)


func trunk_center(index: int) -> Vector2:
	return _stage.camera.unproject_position(_trunk_nodes[index].to_global(Vector3.UP * _heights[index]))


func setup(stage, trial: Trials, low: bool, reduced: bool) -> void:
	_stage = stage
	_quiet = reduced
	stage.aim_camera(Vector3(0.46, 9.74, 5.35), Vector3(0.46, 0.35, 0.26))
	var cabin := CABIN.instantiate()
	add_child(cabin)
	for mesh: MeshInstance3D in cabin.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if low:
			mesh.lod_bias = 0.5
	_trees = cabin.find_child("PassingPines", true, false) as Node3D
	_door_north = cabin.find_child("DoorNorth", true, false) as Node3D
	_door_south = cabin.find_child("DoorSouth", true, false) as Node3D
	for tr: Dictionary in trial.trunks:
		var key := str(tr["name"]).replace(" ", "")
		var piece := cabin.find_child(key, true, false) as MeshInstance3D
		assert(piece != null, "Missing Velvet Limited piece " + key)
		_trunk_nodes.append(piece)
		var height := piece.get_aabb().end.y
		for prop: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
			height = maxf(height, prop.get_aabb().end.y)
		_heights.append(height)
		_cells.append(_cell(tr))
		_lift.append(0.0)
	_exit_pad_mat = stage.unique_paint(stage.MINT, true)
	# Signal on the fixed outer handrail, outside the suitcase's swept path.
	var signal_pos := Vector3(5.819, 1.165, (Trials.EXIT_ROW - 2.5) * CELL)
	stage.box(self, Vector3(0.055, 0.06, 0.74), signal_pos, _exit_pad_mat)
	_build_selector()
	present(trial, 0.0, 0.0)


func _cell_to_local(gx: float, gy: float) -> Vector3:
	return Vector3((gx + 0.5) * CELL - BOARD_HALF, 0.0, (gy + 0.5) * CELL - BOARD_HALF)


func _cell(entry: Dictionary) -> Vector2:
	return Vector2(float(entry["x"]), float(entry["y"]))


func _begin_step(trial: Trials) -> bool:
	var history := trial.undo_stack
	var count := _played.size()
	# Identity distinguishes opposite moves from the same cell after undo.
	if count > history.size() or (count > 0 and not is_same(_played.back(), history[count - 1])):
		var previous: Dictionary = _played.pop_back()
		_moving = int(previous["id"])
		_to = _cell(previous)
	elif count < history.size():
		var step: Dictionary = history[count]
		_moving = int(step["id"])
		_played.append(step)
		_to = _cell(trial.trunks[_moving])
		# Several key events can arrive before the next presentation tick.
		for j in range(count + 1, history.size()):
			if int(history[j]["id"]) == _moving:
				_to = _cell(history[j])
				break
	else:
		return false
	_from = _cells[_moving]
	_progress = 0.0
	return true


func _advance_steps(trial: Trials, delta: float) -> void:
	if _quiet or (trial.age == 0.0 and not trial.started and trial.event_pulse == 0):
		_focus = -1
		_held = false
		_played.clear()
		_moving = -1
		_exit = trial.suitcase_exit_slide
		_bumped = -1
		for i in _cells.size():
			_cells[i] = _cell(trial.trunks[i])
			_lift[i] = 0.0
		return
	if trial.selected_trunk != _focus:
		_focus = trial.selected_trunk
		_held = true
	var remaining := delta
	while remaining > 0.0:
		if _moving < 0 and not _begin_step(trial):
			break
		# Catch up on rapid input while retaining every legal waypoint.
		if _moving == _focus:
			_held = false
		var backlog := absi(trial.moves - _played.size())
		var rate := 7.5 + 3.0 * minf(float(backlog), 12.0)
		var dt := minf(remaining, (1.0 - _progress) / rate)
		remaining -= dt
		_progress = minf(1.0, _progress + dt * rate)
		_cells[_moving] = _from.lerp(_to, smoothstep(0.0, 1.0, _progress))
		if _progress >= 0.99999:
			_cells[_moving] = _to
			_moving = -1
	if trial.won and _moving < 0 and _played.size() == trial.moves:
		_exit = move_toward(_exit, trial.suitcase_exit_slide, remaining * 1.9)


func _pose_pieces(trial: Trials, delta: float) -> void:
	if trial.blocked_bump > _last_bump:
		_bumped = trial.selected_trunk
	_last_bump = trial.blocked_bump
	for i in _trunk_nodes.size():
		var tr: Dictionary = trial.trunks[i]
		var horiz := bool(tr["horiz"])
		var axis := Vector2.RIGHT if horiz else Vector2.DOWN
		var center := _cells[i] + axis * (float(tr["len"]) - 1.0) * 0.5
		var pos := _cell_to_local(center.x, center.y)
		var picked := i == _moving or (i == _focus and _held and not trial.won)
		_lift[i] = move_toward(_lift[i], 1.0 if picked else 0.0, delta * 8.0)
		var amount := smoothstep(0.0, 1.0, _lift[i])
		pos.y = DECK + amount * LIFT
		# Roll around the long axis. Even a 0.77 m tall fitting moves less
		# than 30 mm sideways, leaving room for a 23 mm blocked nudge.
		var roll_axis := Vector3.RIGHT if horiz else Vector3.FORWARD
		_trunk_nodes[i].rotation = roll_axis * (amount * TILT)
		if i == _bumped and not _quiet and not trial.won:
			var kick := sin(trial.blocked_bump * PI) * BUMP
			pos += Vector3(trial.blocked_dir.x, 0.0, trial.blocked_dir.y) * kick
		if i == 0 and trial.won:
			pos.x = lerpf(pos.x, TROLLEY_X, smoothstep(0.0, 1.0, _exit))
			if not _quiet:
				pos.y += sin(_exit * PI) * 0.075
		_trunk_nodes[i].position = pos


func _build_selector() -> void:
	add_child(_selector)
	var gold: StandardMaterial3D = _stage.paint(_stage.GOLD, true)
	var mint: StandardMaterial3D = _stage.paint(_stage.MINT, true)
	for i in 4:
		_sel_bars.append(_stage.box(_selector, Vector3(1.0, 0.021, 0.028), Vector3.ZERO, gold))
	# Each arrow is a V built in the XZ plane, pointing along local +X.
	for side: float in [-1.0, 1.0]:
		var tip := Node3D.new()
		tip.rotation.y = PI if side < 0.0 else 0.0
		_selector.add_child(tip)
		_sel_arrows.append(tip)
		for s: float in [-1.0, 1.0]:
			var stroke: MeshInstance3D = _stage.box(tip, Vector3(0.043, 0.023, 0.17),
				Vector3(-0.041, 0.0, s * 0.065), mint)
			stroke.rotation.y = -s * 0.55


func _show_selection(trial: Trials) -> void:
	var index := trial.selected_trunk
	_selector.visible = not trial.won and index >= 0 and index < _trunk_nodes.size()
	if not _selector.visible:
		return
	var tr: Dictionary = trial.trunks[index]
	var half := float(tr["len"]) * CELL * 0.5
	var angle := 0.0 if bool(tr["horiz"]) else -PI * 0.5
	_selector.basis = _trunk_nodes[index].basis * Basis(Vector3.UP, angle)
	_selector.position = _trunk_nodes[index].position + _selector.basis.y * 0.035
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_sel_bars[i].scale.x = 2.0 * half - 0.084
		_sel_bars[i].position.z = side * (CELL * 0.5 - 0.045)
		_sel_bars[i + 2].rotation.y = PI * 0.5
		_sel_bars[i + 2].scale.x = CELL - 0.084
		_sel_bars[i + 2].position.x = side * (half - 0.045)
		_sel_arrows[i].position = Vector3(side * (half - 0.06), _heights[index] + 0.008, 0.0)


func present(trial: Trials, clock: float, delta: float) -> void:
	if _trees and not _quiet:
		_trees.position.x = -fposmod(clock * 1.25, 2.3)
	var dt := clampf(delta, 0.0, 0.1)
	_advance_steps(trial, dt)
	_pose_pieces(trial, dt)
	_show_selection(trial)
	var exit_z := (float(Trials.EXIT_ROW) - 2.5) * CELL
	var open_amt := smoothstep(0.0, float(Trials.EXIT_X), _cells[0].x)
	if _door_north and _door_south:
		var distance := lerpf(0.48, 0.884, open_amt)
		_door_north.position.z = exit_z - distance
		_door_south.position.z = exit_z + distance
	_exit_pad_mat.albedo_color = _stage.MINT.darkened(0.42 * (1.0 - open_amt))
