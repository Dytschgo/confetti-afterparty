extends Node3D
## Real reflections for the Lobby's wall mirrors. Behind each mirror stands a
## camera at the mirrored place of the player's eye. Its frustum is exactly the
## glass, so the picture lies on the glass as it is, whatever the angle, and not
## a pixel of it is wasted. Only a mirror in view is drawn, and never more than
## one in a frame. Low graphics gets plain clouded silver, with no picture.
const SILVER := preload("res://game/campaign/lobby_mirror.gdshader")
## The open glass inside its frame, from mirror() in scripts/blender/lobby_morning.py.
const GLASS := Vector2(1.412, 2.512)
const PIXELS := Vector2i(360, 640)
## What the glass must not show: itself, and the hands and the vacuum that float
## in front of the player's own eye.
const UNSEEN := 1 << 12
## As far as the skyline behind the windows opposite.
const FAR := 90.0

var _panes: Array[Dictionary] = []
var _room: Environment
var _view: Environment
var _low := false
var _turn := 0


func setup(room: Environment, low: bool) -> void:
	process_priority = 100 # After the player's own camera has moved.
	_room = room
	_view = Environment.new()
	# Straight light: the picture is toned together with the wall it hangs on.
	_view.background_mode = Environment.BG_COLOR
	_view.background_color = room.background_color
	_view.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_view.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	set_quality(low)


func hang(glass: MeshInstance3D) -> void:
	var silver := ShaderMaterial.new()
	silver.shader = SILVER
	silver.set_shader_parameter(&"glass", GLASS)
	glass.material_override = silver
	glass.layers = UNSEEN
	_panes.append({"glass": glass, "silver": silver, "port": null, "eye": null, "drawn": false})


func set_light(whole: float) -> void:
	for pane in _panes:
		pane.silver.set_shader_parameter(&"light", whole)


func set_quality(low: bool) -> void:
	_low = low or DisplayServer.get_name() == "headless"
	set_process(not _low)
	if _low:
		for pane in _panes:
			pane.silver.set_shader_parameter(&"live", 0.0)
			if pane.port:
				pane.port.queue_free()
			pane.port = null
			pane.drawn = false


func _open(pane: Dictionary) -> void:
	var port := SubViewport.new()
	port.size = PIXELS
	port.use_hdr_2d = true
	port.msaa_3d = Viewport.MSAA_2X
	port.mesh_lod_threshold = 3.0
	port.positional_shadow_atlas_size = 0
	port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var eye := Camera3D.new()
	eye.environment = _view
	eye.cull_mask = 0xFFFFF & ~UNSEEN
	port.add_child(eye)
	add_child(port)
	eye.current = true
	pane.port = port
	pane.eye = eye
	pane.silver.set_shader_parameter(&"seen", port.get_texture())


## Where the player stands before the glass: x to its right, y up, z off the wall.
static func before(glass: Transform3D, eye: Vector3) -> Vector3:
	return glass.affine_inverse() * eye


func _process(_delta: float) -> void:
	var player := get_viewport().get_camera_3d()
	if player == null:
		return
	# Made one a frame under the title, not when a player first turns to them.
	for pane in _panes:
		if pane.port == null:
			_open(pane)
			pane.eye.global_transform = pane.glass.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, 0.1))
			pane.port.render_target_update_mode = SubViewport.UPDATE_ONCE
			return
	var seen: Array[int] = []
	for i in _panes.size():
		var glass: MeshInstance3D = _panes[i].glass
		if before(glass.global_transform, player.global_position).z > 0.03 and _in_view(player, glass):
			seen.append(i)
		else:
			_panes[i].drawn = false
	if seen.is_empty():
		return
	_view.ambient_light_color = _room.ambient_light_color
	_view.ambient_light_energy = _room.ambient_light_energy
	# One a frame, in turn. A mirror that has just come into view goes first, so
	# that nobody meets an old picture.
	_turn += 1
	var next := seen[_turn % seen.size()]
	for i in seen:
		if not _panes[i].drawn:
			next = i
			_hide_hands(player)
			break
	_draw_pane(_panes[next], player)


## Everything the player's camera carries is for that camera alone.
func _hide_hands(player: Camera3D) -> void:
	for part: GeometryInstance3D in player.find_children("*", "GeometryInstance3D", true, false):
		if part.layers == 1:
			part.layers = UNSEEN


static func _in_view(player: Camera3D, glass: MeshInstance3D) -> bool:
	var box := glass.global_transform * AABB(Vector3(-GLASS.x, -GLASS.y, 0.0) * 0.5, Vector3(GLASS.x, GLASS.y, 0.02))
	for plane: Plane in player.get_frustum():
		var inner := box.position
		for axis in 3:
			if plane.normal[axis] < 0.0:
				inner[axis] += box.size[axis]
		if plane.is_point_over(inner):
			return false
	return true


func _draw_pane(pane: Dictionary, player: Camera3D) -> void:
	if pane.port == null:
		_open(pane)
	var glass: Transform3D = pane.glass.global_transform
	var at := before(glass, player.global_position)
	var eye: Camera3D = pane.eye
	# The mirrored eye looks out of the wall, straight ahead, so its right is
	# the glass's left. The shader turns the picture round.
	eye.global_transform = glass * Transform3D(Basis(Vector3.UP, PI), Vector3(at.x, at.y, -at.z))
	eye.set_frustum(GLASS.y, Vector2(at.x, -at.y), at.z, at.z + FAR)
	pane.port.render_target_update_mode = SubViewport.UPDATE_ONCE
	pane.drawn = true
	pane.silver.set_shader_parameter(&"live", 1.0)
