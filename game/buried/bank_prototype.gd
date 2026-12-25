extends Node3D

const Field = preload("res://game/buried/layer_field.gd")
const BankView = preload("res://game/buried/bank_view.gd")

const BANK_ORIGIN := Vector3(-3.0, 0.0, 0.0)
const BANK_SIZE := 24
const CREST := 2.30
const CUT := Rect2i(10, 0, 4, 12)
const START := Vector2(0.0, -0.92)
const CAMERA_HEIGHT := 1.64
const PLAYER_RADIUS := 0.28
const HAND_REACH := 2.75
const VACUUM_REACH := 3.8
const PITCH_MIN := -1.51
const PITCH_MAX := 0.84
const PULSE_COUNT := 6
const PULSE_PERIOD := 0.19
const FLOOR := Rect2(Vector2(-4.5, -3.25), Vector2(9.0, 11.0))
const CUT_PROFILE := [20, 18, 14, 11, 9, 7, 6, 5, 4, 4, 4, 4]

@export var low := false

var field := Field.new()
var bank := BankView.new()
var camera := Camera3D.new()
var _player := START
var _yaw := PI
var _pitch := 0.0
var _pulse_wait := 0.0

func _ready() -> void:
	if not field.setup(_layout(), BANK_ORIGIN, 0, CREST):
		push_error("Invalid buried bank recipe")
		return
	add_child(bank)
	bank.setup(field, low)
	_build_tiles()
	_light_room()
	add_child(camera)
	_update_camera()
	camera.make_current()
	if DisplayServer.get_name() == "headless":
		set_physics_process(false)
		set_process_unhandled_input(false)
	else:
		_add_controls()

func _layout() -> Dictionary:
	var columns := {}
	for z in BANK_SIZE:
		for x in BANK_SIZE:
			var side := mini(x, BANK_SIZE - 1 - x)
			var rim := mini(side, BANK_SIZE - 1 - z)
			var depth := mini(20, 5 + rim * 4 + posmod(x * 19 + z * 23, 5))
			# A high front hides a shallower seam within the cut. Its edges blend into the bank.
			if z < CUT.size.y:
				var from_cut := maxi(CUT.position.x - x, x - (CUT.end.x - 1))
				if from_cut <= 0:
					depth = CUT_PROFILE[z]
				elif from_cut <= 2:
					depth = mini(depth, CUT_PROFILE[z] + 4 * from_cut)
			columns[Vector2i(x, z)] = depth
	return columns

func player_position() -> Vector2:
	return _player

func move_player(displacement: Vector2) -> void:
	# The preview uses a flat floor and a swept clearance circle. It can only move in short increments.
	var remaining := displacement.limit_length(Field.CELL_SIZE * 0.25)
	var x_step := _player + Vector2(remaining.x, 0.0)
	if _can_move_to(x_step):
		_player = x_step
	var z_step := _player + Vector2(0.0, remaining.y)
	if _can_move_to(z_step):
		_player = z_step
	_update_camera()

func _can_move_to(point: Vector2) -> bool:
	return FLOOR.grow(-PLAYER_RADIUS).has_point(point) and field.can_walk_axis(_player, point, PLAYER_RADIUS)

func set_look(yaw: float, pitch: float) -> void:
	_yaw = wrapf(yaw, -PI, PI)
	_pitch = clampf(pitch, PITCH_MIN, PITCH_MAX)
	_update_camera()

func inspect_in_view(reach := HAND_REACH) -> Field.Hit:
	return field.aim(camera.global_position, -camera.global_basis.z, reach)

func strip_in_view(limit := PULSE_COUNT) -> PackedInt32Array:
	var removed := PackedInt32Array()
	for piece in clampi(limit, 0, PULSE_COUNT):
		var id := field.take(inspect_in_view(VACUUM_REACH))
		if id < 0:
			break
		removed.append(id)
	return removed

func _update_camera() -> void:
	camera.position = Vector3(_player.x, CAMERA_HEIGHT, _player.y)
	camera.rotation = Vector3(_pitch, _yaw, 0.0)

func _physics_process(delta: float) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var direction := Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	move_player(direction.limit_length().rotated(-_yaw) * 3.0 * delta)
	_pulse_wait = maxf(0.0, _pulse_wait - delta)
	if _pulse_wait == 0.0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		strip_in_view()
		_pulse_wait = PULSE_PERIOD

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		set_look(_yaw - event.relative.x * 0.002, _pitch - event.relative.y * 0.002)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_tiles() -> void:
	var grout_material := StandardMaterial3D.new()
	grout_material.albedo_color = Color("#292d3c")
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(FLOOR.size.x, 0.10, FLOOR.size.y)
	floor_mesh.material = grout_material
	var slab := MeshInstance3D.new()
	slab.mesh = floor_mesh
	slab.position = Vector3(FLOOR.get_center().x, -0.06, FLOOR.get_center().y)
	add_child(slab)
	var tile_material := StandardMaterial3D.new()
	tile_material.vertex_color_use_as_albedo = true
	tile_material.roughness = 0.78
	var tile := BoxMesh.new()
	tile.size = Vector3(0.486, 0.015, 0.486)
	tile.material = tile_material
	var tiles := MultiMesh.new()
	tiles.transform_format = MultiMesh.TRANSFORM_3D
	tiles.use_colors = true
	tiles.mesh = tile
	var grid := Vector2i(FLOOR.size * 2.0)
	tiles.instance_count = grid.x * grid.y
	for z in grid.y:
		for x in grid.x:
			var point := FLOOR.position + Vector2(x + 0.5, z + 0.5) * 0.5
			var slot := z * grid.x + x
			var color := Color("#5a6f81") if posmod(x + z, 2) == 0 else Color("#667787")
			tiles.set_instance_transform(slot, Transform3D(Basis.IDENTITY, Vector3(point.x, -0.0075, point.y)))
			tiles.set_instance_color(slot, color.lightened(float(posmod(x * 13 + z * 17, 4)) * 0.013))
	var tile_node := MultiMeshInstance3D.new()
	tile_node.name = "TileFloor"
	tile_node.multimesh = tiles
	add_child(tile_node)

func _light_room() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#242a3d")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#e6e4fa")
	environment.environment.ambient_light_energy = 0.68
	add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-61.0, -25.0, 0.0)
	light.light_color = Color("#fff1da")
	light.light_energy = 0.87
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 16.0
	add_child(light)

func _add_controls() -> void:
	var overlay := CanvasLayer.new()
	add_child(overlay)
	var crosshair := Label.new()
	crosshair.text = "+"
	overlay.add_child(crosshair)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var controls := Label.new()
	controls.text = "WASD  Move     Mouse  Aim     Hold click  Strip paper     Esc  Release pointer"
	controls.position = Vector2(18.0, 16.0)
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(controls)
