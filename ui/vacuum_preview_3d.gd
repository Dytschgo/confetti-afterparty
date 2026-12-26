extends Control
## Live 3D turntable of a vacuum tier, for shop cards and any other menu.
## Its own world and transparent background: a warm gold key, a cool teal
## rim and a soft ivory fill light the in-game Lobby Vac, dressed by
## BoostArt exactly as the machine will look at that rank and motor.
##
## Turns slowly by itself (not with reduce motion). Left-drag past a few
## pixels rotates it in yaw and a little pitch; a short click emits
## clicked, so a host card can treat it as an ordinary press.

signal clicked

const BoostArt := preload("res://game/scale/boost_art.gd")
const P := preload("ui_theme.gd")
const MODEL := "res://assets/props/lobby-vac-equipped.glb"
const SPIN := 0.5
const DRAG_PX := 6.0
const YAW_PER_PX := 0.012
const PITCH_PER_PX := 0.006
const PITCH_MIN := -0.3
const PITCH_MAX := 0.45
const RESUME_SECONDS := 1.6
const HINT_SECONDS := 2.6
## Enough for a sharp machine on a 4K screen, and a limit for the card.
const SHARP := 1100.0
const FOV := 30.0

var reduced_motion := false
var low := false
## Small caption drawn at the top, e.g. "NEXT  ·  Turbo Vac". Empty hides it.
var caption := "":
	set(value):
		if caption != value:
			caption = value
			queue_redraw()

var _view: SubViewport
var _turntable: Node3D
var _tilt: Node3D
var _model: Node3D
var _art: BoostArt
var _camera: Camera3D
var _ok := false
var _yaw := -0.65
var _pitch := 0.0
var _press := false
var _dragging := false
var _press_at := Vector2.ZERO
var _idle := RESUME_SECONDS
var _hover := false
var _hint := HINT_SECONDS
var _font: Font
var _key := ""
var _star := false


func _init() -> void:
	name = "MachinePreview"
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	_font = P.font(600, false, 1)
	_view = SubViewport.new()
	_view.name = "Stage"
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_view.size = Vector2i(180, 180)
	add_child(_view)
	_ok = _build()
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


func _set_hover(on: bool) -> void:
	_hover = on
	queue_redraw()


## Fill the viewport before the rest of the page gets its first picture.
func warm() -> void:
	if not is_visible_in_tree():
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## False when the model could not load; the host keeps its flat icon then.
func available() -> bool:
	return _ok


## Dress the turntable for a machine rank (0..8), motor (0..4) and the three
## skill branches. Repeated calls with the same look do nothing.
func show_machine(rank: int, motor: int, skills: Array = [0, 0, 0], star := false) -> void:
	if not _ok:
		return
	var key := str([rank, motor, skills])
	if key != _key:
		_key = key
		var branches := skills.duplicate()
		while branches.size() < 3:
			branches.append(0)
		_art.configure(rank, motor, branches)
	if star != _star:
		_star = star
		_art.star_finish(star)


func _build() -> bool:
	if not ResourceLoader.exists(MODEL):
		return false
	var scene = load(MODEL)
	if not scene is PackedScene:
		return false
	var model = (scene as PackedScene).instantiate()
	if not model is Node3D or (model as Node3D).get_node_or_null("Nozzle") == null:
		if model:
			model.free()
		return false
	_model = model
	var stage := Node3D.new()
	stage.name = "Showroom"
	_view.add_child(stage)
	var env := WorldEnvironment.new()
	var sky := Environment.new()
	sky.background_mode = Environment.BG_CLEAR_COLOR
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("2b4149")
	sky.ambient_light_energy = 0.75
	sky.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = sky
	stage.add_child(env)
	# Warm gold key from the upper left front, cool teal rim from behind,
	# soft ivory fill from the right (Euler pitch, yaw; lights face -Z).
	_light(stage, Color("ffd28a"), 1.55, Vector3(-0.75, -0.6, 0.0))
	_light(stage, Color("43d1c1"), 1.2, Vector3(-0.45, PI - 0.5, 0.0))
	_light(stage, Color("fff3ce"), 0.4, Vector3(-0.15, 0.9, 0.0))
	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	stage.add_child(_turntable)
	_tilt = Node3D.new()
	_tilt.name = "Tilt"
	_turntable.add_child(_tilt)
	_tilt.add_child(_model)
	for part in _model.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_art = BoostArt.new()
	_art.name = "Upgrades"
	stage.add_child(_art)
	_art.setup(_model)
	_art.configure(0, 0, [0, 0, 0])
	_key = str([0, 0, [0, 0, 0]])
	# Centre the bare machine on the pivot and frame its bounding sphere.
	var boxes: Array[AABB] = []
	_bounds(_model, Transform3D.IDENTITY, boxes)
	var box := AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 0.6, 0.6))
	if not boxes.is_empty():
		box = boxes[0]
		for other in boxes:
			box = box.merge(other)
	var centre := box.get_center()
	_model.position = -centre
	var radius := maxf(0.05, box.size.length() * 0.5)
	# The stand turns and tilts with the machine, so the wheels stay seated.
	_plinth(_tilt, box.position.y - centre.y, radius)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.near = 0.01
	_camera.far = radius * 20.0
	var distance := radius / sin(deg_to_rad(FOV * 0.5)) * 1.02
	var lift := 0.26
	var eye := Vector3(0.0, sin(lift) * distance, cos(lift) * distance)
	_camera.transform = Transform3D(Basis.IDENTITY, eye).looking_at(Vector3.ZERO, Vector3.UP)
	stage.add_child(_camera)
	_camera.current = true
	_pose()
	return true


func _light(parent: Node3D, tint: Color, energy: float, angles: Vector3) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.rotation = angles
	lamp.shadow_enabled = false
	parent.add_child(lamp)


# A thin brass and teal disc under the wheels: the art deco showroom stand.
func _plinth(parent: Node3D, floor_y: float, radius: float) -> void:
	var base := Node3D.new()
	base.name = "Plinth"
	parent.add_child(base)
	base.position.y = floor_y - 0.012
	for ring in [[radius * 0.78, 0.016, Color("dfac5d"), 0.65], [radius * 0.7, 0.02, Color("0b7a70"), 0.15]]:
		var disc := CylinderMesh.new()
		disc.top_radius = ring[0]
		disc.bottom_radius = ring[0]
		disc.height = ring[1]
		disc.radial_segments = 48
		disc.rings = 1
		var mat := StandardMaterial3D.new()
		mat.albedo_color = ring[2]
		mat.metallic = ring[3]
		mat.roughness = 0.35
		var mesh := MeshInstance3D.new()
		mesh.mesh = disc
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base.add_child(mesh)


func _bounds(node: Node, xf: Transform3D, boxes: Array[AABB]) -> void:
	if node is VisualInstance3D:
		boxes.append(xf * (node as VisualInstance3D).get_aabb())
	for child in node.get_children():
		if child is Node3D:
			_bounds(child, xf * (child as Node3D).transform, boxes)


func _pose() -> void:
	if _turntable:
		_turntable.rotation.y = _yaw
		_tilt.rotation.x = _pitch


func _process(delta: float) -> void:
	if not _ok or not is_visible_in_tree():
		return
	_fit()
	if not _press:
		_idle += delta
	if not reduced_motion and not _dragging and _idle >= RESUME_SECONDS:
		_yaw = fmod(_yaw + SPIN * delta, TAU)
	if not _dragging and not reduced_motion:
		# Settle a dragged tilt back to the showroom angle.
		_pitch = move_toward(_pitch, 0.0, delta * 0.35) if _idle >= RESUME_SECONDS else _pitch
	_pose()
	_art.animate(delta, not reduced_motion, false)
	if _hint > 0.0:
		_hint = maxf(0.0, _hint - delta)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not _ok:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			clicked.emit()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press = true
			_dragging = false
			_press_at = event.position
		elif _press:
			var was_drag := _dragging
			_press = false
			_dragging = false
			_idle = 0.0
			queue_redraw()
			if not was_drag:
				clicked.emit()
		accept_event()
	elif event is InputEventMouseMotion and _press:
		if not _dragging and event.position.distance_to(_press_at) > DRAG_PX:
			_dragging = true
			_hint = 0.0
		if _dragging:
			_yaw = fmod(_yaw + event.relative.x * YAW_PER_PX, TAU)
			_pitch = clampf(_pitch + event.relative.y * PITCH_PER_PX, PITCH_MIN, PITCH_MAX)
			_idle = 0.0
			_pose()
		accept_event()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_RESIZED, NOTIFICATION_VISIBILITY_CHANGED]:
		_fit()
	if what in [NOTIFICATION_ENTER_TREE, NOTIFICATION_VISIBILITY_CHANGED]:
		# "When visible" starts a picture late: one of stale memory, or of nothing.
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
		_hint = HINT_SECONDS
		_press = false
		_dragging = false


## The menu is laid out in its own units and scaled to the window. Render the
## machine in real pixels, or its edges look coarse beside the lettering.
func _fit() -> void:
	if _view == null or not is_inside_tree() or size.x < 2.0 or size.y < 2.0:
		return
	var zoom := 1.0 if low else maxf(1.0, (get_viewport().get_final_transform() * get_global_transform_with_canvas()).get_scale().x)
	var pixels := size * minf(zoom, maxf(1.0, SHARP / size.x))
	if _view.size != Vector2i(pixels):
		_view.size = Vector2i(pixels)


# Captions are drawn, not Labels, so the card's text-fit rules never see them.
func _draw() -> void:
	if not _ok or _font == null:
		return
	draw_texture_rect(_view.get_texture(), Rect2(Vector2.ZERO, size), false)
	var px := 11
	if not caption.is_empty():
		var w := _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at := Vector2((size.x - w) * 0.5, 13.0)
		draw_rect(Rect2(at.x - 8.0, 1.0, w + 16.0, 17.0), Color(0.06, 0.11, 0.13, 0.72))
		draw_string(_font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color("f1b23c"))
	var fade := 1.0 if _hover and not _dragging else clampf(_hint / 0.6, 0.0, 1.0)
	if fade <= 0.0:
		return
	var text := "DRAG TO ROTATE"
	var w2 := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	# On the left: the next motor's button stands at the bottom right.
	var base := Vector2(36.0, size.y - 8.0)
	draw_rect(Rect2(base.x - 10.0, base.y - 12.0, w2 + 20.0, 16.0), Color(0.06, 0.11, 0.13, 0.55 * fade))
	draw_string(_font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.94, 0.89, 0.83, 0.85 * fade))
	# Two small arcs either side read as "turn".
	var mid := base.y - 4.0
	for side in [-1.0, 1.0]:
		var c := Vector2(base.x + w2 * 0.5 + side * (w2 * 0.5 + 16.0), mid)
		draw_arc(c, 4.0, 0.3 if side > 0 else PI + 0.3, (0.3 if side > 0 else PI + 0.3) + PI * 1.3, 10,
			Color(0.26, 0.82, 0.76, 0.85 * fade), 1.4, true)
