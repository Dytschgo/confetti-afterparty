extends Node3D
## One wall bay. Campaign IDs 0 and 1 are the hotel, then Tour.stage + 2.
## The caller owns input, snapshots, sound and travel. All positions are room-local.
const Lettering = preload("res://game/lettering.gd")
const Tour = preload("res://game/scale/tour.gd")
const Kit = preload("res://ui/ui_theme.gd")
const Joinery = preload("res://game/campaign/passage_door_mesh.gd")
const FINISH = preload("res://game/campaign/passage_door.gdshader")
const HOTEL := ["Hotel Lobby", "The After Hours"]
const OPEN := Color("80ffe2")
const WAIT := Color("ffce89")
const DEPTH := 0.27

var destination: String
var unlocked := false
var _returning: bool
var _gallery: bool
var _reduced: bool
var _reach := 2.42
var _hotel_wall := false
var _percent := -1
var _started := false
var _finish := ShaderMaterial.new()
var _leaf: MeshInstance3D
var _sill := 3.0
var _status: Label3D
var _portraits: Label3D
var _hung := -1
var _release: Tween
var _travel: Tween


func setup(room_id: int, returning := false, reduced := false) -> void:
	assert(room_id >= int(returning) and room_id <= Tour.LAST + 2)
	var target := room_id + (-1 if returning else 1)
	if target < 2:
		destination = HOTEL[target]
	elif target == Tour.LAST + 3:
		destination = "Last Stop"
	else:
		destination = Tour.NAMES[target - 2]
	name = "ReturnDoor" if returning else "ExitDoor"
	_returning = returning
	_gallery = room_id == 2
	_reduced = reduced
	# The club wall is at 10.84, with cyan rails projecting to 10.708
	# between the two posts at +/-4.35. Keep the central arrival lane clear.
	if room_id == 0:
		position = Vector3(0, 0, -9.83)
		_reach = 1.95 # The return landing at -7.8 must not reactivate this door.
	elif room_id == 1:
		position = Vector3(2.15 if returning else -2.15, 0, 10.68)
	else:
		# The west bay clears the south station, Garden line and Arctic arch.
		# Keep the centre of the Express platform open to the train.
		var west := returning or room_id == Tour.LAST + 2
		position = Vector3(-7.43 if west else 0.0, 0, 10.69 if returning else -10.69)
	# Hotel perimeter stone is 5 mm lower than the Tour paving.
	if room_id < 2:
		position.y = -0.005
	rotation.y = PI if position.z > 0 else 0.0
	_finish.shader = FINISH
	_mount("Casing")
	_leaf = _mount("SlidingLeaf")
	fit(room_id, target, target < room_id)
	var font := Kit.font(680, true, 2)
	var title := _lettering("Destination", font, 1.895, 0.22)
	title.text = destination.to_upper()
	title.modulate = Color("fff0cb")
	Lettering.fit(title, func() -> void:
		var width := font.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title.font_size).x
		title.pixel_size = minf(title.pixel_size, 1.68 / maxf(width, 1.0)))
	if _gallery and not returning:
		# Two lines fit between the gilt rule at 1.758 and the lower rim.
		_status = _lettering("Indicator", font, 1.699, 0.097)
		_portraits = _lettering("Portraits", font, 1.593, 0.097)
	else:
		_status = _lettering("Indicator", font, 1.665, 0.115)
	refresh(0, 0)


## Dress the doorway for the wall it stands in and the place it leads to.
func fit(room_id: int, target: int, south: bool) -> void:
	(get_node("Casing") as MeshInstance3D).mesh = Joinery.casing(room_id, south)
	_leaf.mesh = Joinery.leaf(target)
	Joinery.dye(_finish, room_id, target)
	_sill = Joinery.sill(room_id)


func _mount(node_name: String) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.name = node_name
	model.material_override = _finish
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(model)
	return model


func _lettering(node_name: String, font: Font, y: float, size: float) -> Label3D:
	var label := Label3D.new()
	label.name = node_name
	label.font = font
	label.font_size = 80
	label.pixel_size = size / label.font_size
	label.outline_size = 0
	label.double_sided = false
	label.position = Vector3(0, y, 0.155)
	_leaf.add_child(label)
	return label


## Reserve the entire threshold up to the wall, including the sliding pocket.
func footprint() -> Rect2:
	var bounds := (get_node("Casing") as MeshInstance3D).get_aabb()
	var z := position.z - DEPTH if position.z > 0 else position.z + bounds.position.z
	return Rect2(position.x - _sill * 0.5, z, _sill, DEPTH - bounds.position.z)


func approach() -> Vector2:
	return Vector2(position.x, position.z - signf(position.z) * 1.75)


# Physical room determines shoulder room. A Lobby return fitted in a
# Tour bay must keep the narrower approach so its landing stays clear.
func hotel_wall() -> void:
	_hotel_wall = true


## Local-space ray from the room side. The handle protrudes beyond the
## lettering, so a grazing ray can cross it and miss the leaf entirely.
const GRIP := AABB(Vector3(0.6865,0.771,0.209),Vector3(0.057,0.51,0.047))

func aimed(origin: Vector3, ray: Vector3) -> bool:
	if ray.z >= -0.001 or origin.z <= DEPTH:
		return false
	var face := origin + ray * ((0.155-origin.z)/ray.z)
	if absf(face.x) <= (1.25 if _hotel_wall else 1.02) and face.y >= 0.04 and face.y <= 2.88:
		return true
	if GRIP.intersects_ray(origin,ray)!=null:
		return true
	var rail := origin + ray * ((0.220-origin.z)/ray.z)
	return absf(rail.x) >= 1.189 and absf(rail.x) <= 1.331 and rail.y >= 0.365 and rail.y <= 2.675


func near(eye: Vector3) -> bool:
	var depth := (position.z - eye.z) * signf(position.z)
	return depth > DEPTH and depth <= _reach and absf(eye.x - position.x) <= (1.50 if _hotel_wall else 1.25)


## Guidance only. E still requires near(), including the Lobby landing exclusion.
func approaching(eye: Vector3, direction: Vector3) -> bool:
	if not unlocked or near(eye) or Vector2(eye.x-position.x,eye.z-position.z).length_squared() > 5.5 * 5.5:
		return false
	var inverse := basis.transposed()
	return aimed(inverse * (eye-position), inverse * direction)


## Never round the last remaining piece up to a full clear. The caller supplies
## the placed-exhibit condition separately, and only the Ballroom exit needs it.
func refresh(cleaned: int, total: int, gallery_ready := false, hung := -1) -> bool:
	var complete := total > 0 and cleaned == total
	# A bool-only caller can still report the finished gate. Intermediate
	# placements must refresh the plaque even when no more paper is taken.
	if hung == -1:
		hung = 3 if gallery_ready else 0
	var ready := _returning or (complete and (not _gallery or (gallery_ready and hung == 3)))
	@warning_ignore("integer_division")
	var percent := 100 if _returning or complete else clampi(100 * cleaned / maxi(total, 1), 0, 99)
	var started := cleaned > 0 and total > 0
	if percent == _percent and started == _started and ready == unlocked and (not _portraits or _hung == hung):
		return unlocked
	var celebrate := _percent >= 0 and ready and not unlocked and not _reduced and is_inside_tree()
	_percent = percent
	unlocked = ready
	_started = started
	var progress := "<1%" if started and percent==0 else "%d%%" % percent
	# The name above is the next hall, so an open door does not say how clean.
	_status.text = "RETURN" if _returning else ("OPEN" if ready else progress+" CLEAN")
	if _portraits:
		_hung = hung
		_portraits.text = "%d/3 PORTRAITS" % hung
		_portraits.modulate = OPEN if ready else WAIT
	_status.modulate = OPEN if ready else WAIT
	_finish.set_shader_parameter("progress", percent * 0.01)
	_finish.set_shader_parameter("signal_color", _status.modulate)
	if _release and _release.is_valid():
		_release.kill()
	if celebrate:
		_release = create_tween()
		_release.tween_method(_sweep, -0.4, 3.8, 0.74).set_trans(Tween.TRANS_SINE)
	else:
		_sweep(-1.0)
	if not ready:
		reset()
	return unlocked


func _sweep(height: float) -> void:
	_finish.set_shader_parameter("sweep", height)


## Retract into the left pocket, exposing the backlit reveal without sweeping
## a leaf through the player. Safe to call before the caller's stats overlay.
func depart() -> void:
	if not unlocked or _reduced or not is_inside_tree() or (_travel and _travel.is_valid()):
		return
	_travel = create_tween()
	_travel.tween_property(_leaf, "position:x", -0.17, 0.42).set_trans(Tween.TRANS_SINE)


func reset() -> void:
	if _travel and _travel.is_valid():
		_travel.kill()
	_leaf.position.x = 0.0

## Heading relative to the camera on the walking plane. A target behind
## points down even when the player is looking steeply at the floor.
static func bearing(eye: Camera3D, target: Vector2) -> Vector2:
	var pos := eye.global_position
	var offset := target - Vector2(pos.x,pos.z)
	var right := Vector2(eye.global_basis.x.x,eye.global_basis.x.z).normalized()
	return Vector2(right.dot(offset),right.cross(offset)).normalized()
