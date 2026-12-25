extends RefCounted
## Paper on a steep cut slides down into the lane beside it. Only whole pieces
## move, from one column to a lower neighbour that has room for them, so the
## count of the hall never changes. Low banks keep their crisp edge and the
## lane behind the player stays clean.
## A strong skill thins a wide disc by a few centimetres. Its blow then throws
## the paper in front of the player into the room this left on both sides: a
## lane cut into the pile, down to the tile.
const Field := preload("res://game/scale/field.gd")
## Metres. A bank lower than TALL stands by itself.
const TALL := 0.24
const STEP := 0.115
## Between gulps. While the vacuum works, paper slides with each gulp instead:
## that frame redraws the pile anyway.
const PERIOD := 0.11
const LIMIT := 170
## Columns in one pull. Only a skill reaches this far, never the brush.
const BLOW := 1100
## Seconds until the blade is down. Half the bare lane, and half the whole cut.
const FALL := 0.30
const LANE := 0.30
const WIDE := 1.20

## Where the player stands: the lane opens towards them.
var eye := Vector2.INF
var moved := 0 # Pieces in the last step.
var _field: Field
var _active := {}
var _pulse := -1
var _wait := 0.0
var _fall := 0.0
var _struck := PackedInt32Array()


func setup(field: Field) -> void:
	_field = field
	_pulse = field.pulse


func busy() -> bool:
	return not _active.is_empty() or not _struck.is_empty()


## keep: places in the room where nothing may slide, such as a portrait that
## the player has just uncovered. Returns the columns that changed.
func advance(delta: float, keep: Array[Vector2]) -> PackedInt32Array:
	moved = 0
	notice()
	if not _struck.is_empty():
		_fall -= delta
		if _fall > 0.0:
			return PackedInt32Array()
		return _cleft(keep)
	if _active.is_empty():
		_wait = 0.0
		return PackedInt32Array()
	_wait += delta
	if _wait < PERIOD:
		return PackedInt32Array()
	_wait = minf(_wait-PERIOD, PERIOD)
	return _step(keep)


## The banks around every column of the last pull. Call it right after a skill:
## the vacuum may write its own pull before the next step.
func notice() -> void:
	if _pulse == _field.pulse:
		return
	_pulse = _field.pulse
	_wait = PERIOD
	var cols := _field.cols
	var tall := ceili(TALL/_field.rise)
	if _field.taken.size() >= BLOW*3:
		_fall = FALL
		# One pull may name a column twice.
		var once := {}
		for i in range(0, _field.taken.size(), 3):
			once[_field.taken[i]] = true
		_struck = PackedInt32Array(once.keys())
	for i in range(0, _field.taken.size(), 3):
		var c := _field.taken[i]
		for near: int in [c, c-1, c+1, c-cols, c+cols]:
			if near >= 0 and near < _field.cell_count and _field.remaining[near] > tall:
				_active[near] = true


func _cleft(keep: Array[Vector2]) -> PackedInt32Array:
	var field := _field
	var struck := _struck
	_struck = PackedInt32Array()
	var middle := Vector2.ZERO
	for c in struck:
		middle += field.centers[c]
	middle /= struck.size()
	var along := eye.direction_to(middle) if eye.is_finite() else Vector2.UP
	if along == Vector2.ZERO:
		along = Vector2.UP
	var lane: Array[Vector2] = []
	var bank: Array[Vector2] = []
	var room := 0
	for c in struck:
		if field.links[c] != 0 or field.remaining[c] == 0:
			continue
		var at := field.centers[c]
		var b := absf((at-middle).dot(along.orthogonal()))
		# The banks stand no steeper than paper lies by itself.
		if field.remaining[c]*field.rise > maxf(0.0, b-LANE)*STEP/Field.PITCH:
			if b < WIDE:
				lane.append(Vector2((at-middle).dot(along), c))
				continue
		var barred := at.y < field.open_min_z
		for place in keep:
			barred = barred or at.distance_squared_to(place) < 0.75*0.75
		if not barred:
			bank.append(Vector2(b, c))
			room += field.first[c+1]-field.first[c]-field.remaining[c]
	lane.sort()
	bank.sort()
	var changed := PackedInt32Array()
	var lifted := 0
	for item in lane:
		if lifted >= room:
			break
		var c := int(item.y)
		var b := absf((field.centers[c]-middle).dot(along.orthogonal()))
		var n := field.remaining[c]-floori(maxf(0.0, b-LANE)*STEP/Field.PITCH/field.rise)
		n = mini(n, room-lifted)
		if n > 0:
			field.remaining[c] -= n
			lifted += n
			changed.append(c)
	var left := lifted
	for item in bank:
		if left <= 0:
			break
		var c := int(item.y)
		var n := mini(left, field.first[c+1]-field.first[c]-field.remaining[c])
		if n > 0:
			field.remaining[c] += n
			left -= n
			changed.append(c)
	moved = lifted
	return changed


func _step(keep: Array[Vector2]) -> PackedInt32Array:
	var field := _field
	var cols := field.cols
	var tall := ceili(TALL/field.rise)
	var step := ceili(STEP/field.rise)
	var changed := {}
	var again := {}
	var left := LIMIT
	for c: int in _active:
		if left <= 0:
			again[c] = true
			continue
		left -= 1
		var high := field.remaining[c]
		if high <= tall or field.links[c] != 0:
			continue
		var x := c % cols
		var best := -1
		var low := high-step
		for turn in 4:
			# Start at another side each time, or every slide leans one way.
			var side := (turn+c+_pulse) & 3
			var near := c
			match side:
				0: near = c-1 if x > 0 else -1
				1: near = c+1 if x+1 < cols else -1
				2: near = c-cols
				_: near = c+cols
			if near < 0 or near >= field.cell_count or field.links[near] != 0:
				continue
			var there := field.remaining[near]
			if there < low and field.first[near+1]-field.first[near] > there:
				low = there
				best = near
		if best < 0:
			continue
		var at := field.centers[best]
		var barred := at.y < field.open_min_z
		for place in keep:
			barred = barred or at.distance_squared_to(place) < 0.75*0.75
		if barred:
			continue
		var n := mini(ceili((high-low-step)*0.5)+1, field.first[best+1]-field.first[best]-low)
		n = mini(n, high-tall)
		if n <= 0:
			continue
		field.remaining[c] -= n
		field.remaining[best] += n
		moved += n
		changed[c] = true
		changed[best] = true
		again[c] = true
		again[best] = true
		for near: int in [c-1, c+1, c-cols, c+cols]:
			if near >= 0 and near < field.cell_count and field.remaining[near] > tall:
				again[near] = true
	_active = again
	return PackedInt32Array(changed.keys())
