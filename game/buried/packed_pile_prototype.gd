extends Node3D
## Standalone dance floor buried in one-to-one packed paper. Open packed_pile_prototype.tscn to
## walk the room with WASD and mouse, and hold the left button to vacuum the face in view.
## It does not touch the campaign ledger or the game scene.

const Pile = preload("res://game/buried/packed_pile.gd")
const PileView = preload("res://game/buried/packed_pile_view.gd")
const Venue = preload("res://game/venue.gd")

const EYE := 1.64
const RADIUS := 0.28
const REACH := 3.8
const PITCH := Vector2(-1.51, 0.84)
const PULSE_PERIOD := 0.19
const NOZZLE := [Vector2(0.0, 0.0), Vector2(-0.12, 0.0), Vector2(0.12, 0.0), Vector2(0.0, -0.1),
	Vector2(0.0, 0.1), Vector2(-0.12, -0.1), Vector2(0.12, -0.1), Vector2(-0.12, 0.1), Vector2(0.12, 0.1)]

@export var piece_count := 100000
@export var seed_value := 4819
@export var low := false
## Off draws every live piece. On skips pieces more than a meter from open air (measured, not exact).
@export var shell_layout := false
## The basic Lobby Vac takes six IDs per pulse. Raise it here to feel a bulk-rate nozzle.
@export var pulse_limit := 6

var pile := Pile.new()
var view := PileView.new()
var camera := Camera3D.new()
var _player := Pile.ENTRY
var _yaw := 0.0
var _pitch := -0.08
var _wait := 0.0

func _ready() -> void:
	var venue := Venue.new()
	add_child(venue)
	venue.build(1)
	_environment()
	if not pile.setup(seed_value, piece_count):
		push_error("Invalid packed pile recipe")
		return
	add_child(view)
	view.setup(pile, get_world_3d().scenario, PileView.Layout.SHELL if shell_layout else PileView.Layout.ALL_LIVE, low)
	camera.fov = 77.0
	camera.near = 0.05
	add_child(camera)
	camera.make_current()
	_update_camera()
	if DisplayServer.get_name() == "headless":
		set_physics_process(false)
		set_process_unhandled_input(false)
	else:
		_overlay()

func _environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#183134")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#f5e0c9")
	environment.ambient_light_energy = 0.58
	world.environment = environment
	add_child(world)

func eye() -> Vector3:
	return Vector3(_player.x, EYE, _player.y)

func set_pose(point: Vector2, yaw: float, pitch: float) -> void:
	_player = point
	_yaw = wrapf(yaw, -PI, PI)
	_pitch = clampf(pitch, PITCH.x, PITCH.y)
	_update_camera()

## One vacuum pulse: a small grid of rays across the nozzle mouth, deduplicated by ID.
func pulse(limit := pulse_limit) -> PackedInt32Array:
	var hits := []
	var basis := camera.global_basis
	for offset: Vector2 in NOZZLE:
		var direction := -basis.z + basis.x * offset.x + basis.y * offset.y
		var hit := pile.aim(camera.global_position, direction, REACH)
		if hit.id >= 0:
			hits.append(hit)
	return pile.take_hits(hits, limit)

func move(displacement: Vector2) -> void:
	var remaining := displacement.limit_length(Pile.CELL_SIZE * 0.25)
	var x_step := _player + Vector2(remaining.x, 0.0)
	if pile.can_walk_axis(_player, x_step, RADIUS) and absf(x_step.x) < 12.0:
		_player = x_step
	var z_step := _player + Vector2(0.0, remaining.y)
	if pile.can_walk_axis(_player, z_step, RADIUS) and z_step.y > -10.6 and z_step.y < 8.4:
		_player = z_step
	_update_camera()

func _update_camera() -> void:
	camera.position = eye()
	camera.rotation = Vector3(_pitch, _yaw, 0.0)

func _physics_process(delta: float) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var direction := Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	move(direction.limit_length().rotated(-_yaw) * 3.15 * delta)
	_wait = maxf(0.0, _wait - delta)
	if _wait == 0.0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		pulse()
		_wait = PULSE_PERIOD

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		set_pose(_player, _yaw - event.relative.x * 0.002, _pitch - event.relative.y * 0.002)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _overlay() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	layer.add_child(crosshair)
	var help := Label.new()
	help.text = "WASD  Move     Mouse  Aim     Hold click  Vacuum     Esc  Release pointer"
	help.position = Vector2(18.0, 16.0)
	layer.add_child(help)
