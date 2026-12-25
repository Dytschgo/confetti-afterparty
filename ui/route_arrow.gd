extends Control
## Direction only. An interaction prompt takes priority and keeps its own plate.
const INK := Color("10191ef7")
const CLEAR := 14.0
var _direction := Vector2.ZERO
var _turn := 0.0
var _side := 1.0
## Plates the arrow stays clear of: messages and captions.
var plates: Array[Control] = []
var _taken: Array[Rect2] = []

func _ready() -> void:
	name = "RouteArrow"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()

func indicate(value: Vector2, horizontal_turn := false) -> void:
	visible = value != Vector2.ZERO
	# A down arrow during the portrait search can be mistaken for an
	# item underfoot. Show the shortest horizontal turn instead.
	var turn := smoothstep(0.32,0.5,value.y) if horizontal_turn else 0.0
	var side := _side
	if not horizontal_turn or not visible:
		side = 1.0
	elif absf(value.x)>0.065:
		# Keep the previous side when aiming almost directly away.
		side = signf(value.x)
	var taken: Array[Rect2] = []
	if visible:
		for plate in plates:
			if plate.is_visible_in_tree():
				taken.append(plate.get_global_rect().grow(CLEAR))
	if _direction.distance_squared_to(value)>0.00001 or _turn!=turn or _side!=side or taken!=_taken:
		_taken = taken
		_direction = value
		_turn = turn
		_side = side
		queue_redraw()

func _tip() -> Vector2:
	var extent := size * 0.5 - Vector2(50,147)
	var radius := minf(extent.x/maxf(0.001,absf(_direction.x)),extent.y/maxf(0.001,absf(_direction.y)))
	var edge := size*0.5 + (_direction*radius).lerp(Vector2(_side*extent.x,extent.y),_turn)
	# The machine in the hand fills the lower right corner, with stripes of the
	# same colour. Stop at its edge: above it for a turn, beside it for a way back.
	if edge.x > size.x*0.60 and edge.y > size.y*0.55:
		var way := _heading()
		if absf(way.x)*size.y > absf(way.y)*size.x:
			edge.y = size.y*0.55
		else:
			edge.x = size.x*0.60
	# Slide towards the middle until the plates are clear.
	var middle := size*0.5
	for i in 60:
		if not _taken.any(func(plate: Rect2) -> bool: return plate.has_point(edge)):
			break
		edge = edge.move_toward(middle,4.0)
	return edge

func _heading() -> Vector2:
	return _direction.lerp(Vector2(_side,0),_turn).normalized()

func _draw() -> void:
	if _direction == Vector2.ZERO:
		return
	var tip := _tip()
	var heading := _heading()
	var flank := heading.orthogonal()*9.0
	var spine := tip-heading*10
	var points := PackedVector2Array([spine-flank,tip,spine+flank])
	draw_polyline(points,INK,8.0,true)
	draw_polyline(points,Color("65f8d9"),4.0,true)
