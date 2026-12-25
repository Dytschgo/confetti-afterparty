extends RefCounted
## A plate glows once four fifths of its original paper has been removed.
## The field's own ID spans and live columns are the only saved progress.
const Field = preload("res://game/scale/field.gd")
const SITES: Array[Vector2] = [Vector2(7.05,1.85),Vector2(-5.95,-1.85),Vector2(0.05,-6.45)]
const RADIUS := 1.25
var mask := 0
var available_mask := 0
var _columns: Array[PackedInt32Array] = []
var _threshold := PackedInt32Array()
var _target := PackedInt32Array()

func setup(field: Field) -> void:
	mask = 0
	available_mask = 0
	_columns.clear()
	_threshold.clear()
	_target.clear()
	var span := ceili(RADIUS / Field.PITCH)
	for i in SITES.size():
		var center := field.grid_at(SITES[i].x,SITES[i].y)
		_target.append(center)
		var cells := PackedInt32Array()
		var original := 0
		# All three discs are fully inside the padded grid, including v1.
		for dz in range(-span,span+1):
			for dx in range(-span,span+1):
				var c := center + dz*field.cols + dx
				if field.centers[c].distance_squared_to(SITES[i]) > RADIUS*RADIUS:
					continue
				var depth := field.first[c+1]-field.first[c]
				if depth > 0:
					cells.append(c)
					original += depth
		if original > 0:
			available_mask |= 1 << i
		_columns.append(cells)
		_threshold.append(original/5)
	# Loading an already cleared plate never emits a fresh discovery.
	refresh(field)

func refresh(field: Field) -> bool:
	var previous := mask
	# Columns only shrink. Stop as soon as there is too much paper left.
	for i in _columns.size():
		var bit := 1 << i
		if mask & bit or not (available_mask & bit):
			continue
		var left := 0
		for c in _columns[i]:
			left += field.remaining[c]
			if left > _threshold[i]:
				break
		if left <= _threshold[i]:
			mask |= bit
		elif field.remaining[_target[i]] == 0:
			# The nearest live column stays nearest until it is spent. Scan
			# this disc only when a pull or restore empties the prior target.
			var best := INF
			for c in _columns[i]:
				if field.remaining[c] == 0:
					continue
				var d := field.centers[c].distance_squared_to(SITES[i])
				if d < best:
					best = d
					_target[i] = c
	return mask != previous

func target(field: Field, i: int) -> Vector3:
	var c := _target[i]
	var p := field.centers[c]
	return Vector3(p.x,field.remaining[c]*field.rise,p.y)

func count_lit() -> int:
	return (mask & 1) + ((mask >> 1) & 1) + ((mask >> 2) & 1)
