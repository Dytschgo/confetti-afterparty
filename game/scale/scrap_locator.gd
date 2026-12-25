extends Node2D
## A short-lived paper ticket on one column. The F handler owns the search
## and the turn. This display never steers, sweeps or seeks another column.
const Field = preload("res://game/scale/field.gd")
const DURATION := 3.25
const INK := Color("09202b")
const HONEY := Color("ffce63")
const MINT := Color("61ffea")
const IVORY := Color("fffae0")
var column := -1
var _field_id := 0
var _elapsed := 0.0
var _low := false
var _near := false
const LEFT := 1
const RIGHT := 2
const FOLD := 4
var parts := 0
var _radius := 32.0

func _init() -> void:
	show_behind_parent = true
	hide()

func clear() -> void:
	column = -1
	parts = 0
	hide()

func focus(field: Field, target: Vector3, low: bool) -> void:
	clear()
	if not target.is_finite():
		return
	var c := field.column_at(target.x,target.z)
	if c < 0 or c >= field.remaining.size() or field.remaining[c] == 0 or target.z < field.open_min_z:
		return
	column = c
	_field_id = field.get_instance_id()
	_elapsed = 0.0
	_low = low

func advance(delta: float, field: Field, eye: Camera3D, reach: float,
		marker: MeshInstance3D = null, seals: Array = [], pickup: Label = null) -> void:
	if column < 0:
		return
	parts = 0
	_elapsed += delta
	if _elapsed >= DURATION or field == null or _field_id != field.get_instance_id() \
			or column >= field.remaining.size() or field.remaining[column] == 0:
		clear()
		return
	var p := field.centers[column]
	if p.y < field.open_min_z:
		clear()
		return
	# Match nearest(): track the exposed face on towers and follow the
	# shrinking column down. Distance indicates proximity, never a guaranteed hit.
	var world := Vector3(p.x,minf(eye.global_position.y,field.remaining[column]*field.rise),p.y)
	if eye.is_position_behind(world):
		hide()
		return
	var rect := eye.get_viewport().get_visible_rect()
	var screen := eye.unproject_position(world)
	var unit := rect.size.y/720.0
	# Stay below the notice, above the bottom shelf and inside both sides.
	# Never clamp a marker onto empty tile when the player turns away.
	if unit <= 0 or not rect.grow_individual(-62*unit,-240*unit,-62*unit,-205*unit).has_point(screen):
		hide()
		return
	position = screen
	scale = Vector2.ONE*unit
	_near = eye.global_position.distance_squared_to(world) <= reach*reach
	var settle := 0.0 if _low else 1.0-smoothstep(0.0,0.26,_elapsed)
	_radius = (28.0 if _near else 32.0)+12.0*settle
	# Signed offsets in 720p artwork units. Keep the real hit and fixed
	# pip unobstructed even when a held sweep lands away from the pip.
	var centre := (rect.get_center()-screen)/unit
	var hit := centre
	var safe := 21.0
	if is_instance_valid(marker) and marker.is_visible_in_tree():
		var point := marker.global_position
		if not eye.is_position_behind(point):
			hit = (eye.unproject_position(point)-screen)/unit
			# Bound the projected annulus with a sphere. Its screen-space
			# radius grows at oblique angles as well as near the eye.
			var z := -eye.to_local(point).z
			var radius := 0.043*marker.global_transform.basis.x.length()
			var focal := 360.0/tan(deg_to_rad(eye.fov)*0.5)
			safe = Vector2(focal,hit.distance_to(centre)).length()*radius/maxf(z-radius,0.001)+1.5
	parts = LEFT|RIGHT|FOLD
	_protect(centre,21.0)
	_protect(hit,safe)
	# ForgeShow.NEEDLE is centred 55 units above its origin, with
	# a 24-unit diamond and a downward point ending 21 units above it.
	for seal: MeshInstance3D in seals:
		if seal.is_visible_in_tree() and not eye.is_position_behind(seal.global_position):
			var anchor := (eye.unproject_position(seal.global_position)-screen)/unit
			_protect_box(Rect2(anchor-Vector2(26,81),Vector2(52,62)))
	if pickup and pickup.is_visible_in_tree() and pickup.modulate.a > 0.0 and not pickup.text.is_empty():
		# The centered number occupies only a fraction of its wide label.
		# Reserve the glyphs, outline and four pixels of breathing room.
		var box := pickup.get_global_rect()
		var width := pickup.get_minimum_size().x
		box.position.x = box.get_center().x - width*0.5
		box.size.x = width
		box = box.grow(pickup.get_theme_constant("outline_size")+4)
		_protect_box(Rect2((box.position-screen)/unit,box.size/unit))
	modulate.a = 1.0-smoothstep(DURATION-0.38,DURATION,_elapsed)
	visible = parts != 0
	queue_redraw()

# Include the antialiased outline. These boxes also leave room for the
# moving ticket to fold down as the tool approaches.
func _bounds(flag: int) -> Rect2:
	if flag == FOLD:
		return Rect2(-14,-_radius-25,28,26)
	return Rect2(-_radius-14 if flag == LEFT else _radius-5,-17,19,34)

func _protect_box(keep: Rect2) -> void:
	for flag: int in [LEFT,RIGHT,FOLD]:
		if keep.intersects(_bounds(flag),true):
			parts &= ~flag

func _protect(point: Vector2, radius: float) -> void:
	for flag: int in [LEFT,RIGHT,FOLD]:
		var box := _bounds(flag)
		if point.distance_squared_to(point.clamp(box.position,box.end)) <= radius*radius:
			parts &= ~flag

func _draw() -> void:
	var color := MINT if _near else HONEY
	for side in [-1.0,1.0]:
		var flag := LEFT if side < 0 else RIGHT
		if (parts & flag) == 0:
			continue
		var tip := Vector2(side*_radius,0)
		var jaw := PackedVector2Array([tip+Vector2(side*9,-12),tip+Vector2(0,-3),tip+Vector2(0,3),tip+Vector2(side*9,12)])
		draw_polyline(jaw,INK,7,true)
		draw_polyline(jaw,color,3,true)
	if (parts & FOLD) == 0:
		return
	var fold := Vector2(0,-_radius-13.0)
	var a := fold+Vector2(-11,-5)
	var b := fold+Vector2(10,-9)
	var c := fold+Vector2(0,11)
	var d := fold+Vector2(-2,0)
	draw_colored_polygon(PackedVector2Array([a,b,c]),INK)
	draw_polyline(PackedVector2Array([a,b,c,a]),INK,5,true)
	draw_colored_polygon(PackedVector2Array([a,b,d]),IVORY)
	draw_colored_polygon(PackedVector2Array([d,b,c]),color)
	draw_colored_polygon(PackedVector2Array([a,d,c]),HONEY.darkened(0.24))
