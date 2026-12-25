extends "res://game/buried/volume_field.gd"

var first_id := 0
var _spent := PackedByteArray()
var _offsets := PackedInt32Array()
var _slots := PackedInt32Array()

func setup(depth_by_cell: Dictionary, world_origin: Vector3, id_base := 0, height_limit := MAX_HEIGHT) -> bool:
	if not _offsets.is_empty() or not world_origin.is_finite() or not is_finite(height_limit):
		return false
	if height_limit <= 0.0 or height_limit > MAX_HEIGHT or id_base < 0 or id_base > 0x7fffffff:
		return false
	var max_depth := ceili(height_limit / LAYER_HEIGHT)
	var count := 0
	for cell in depth_by_cell:
		var depth = depth_by_cell[cell]
		if not cell is Vector2i or not depth is int or depth < 0 or depth > max_depth:
			return false
		count += depth
	if count > 0x7fffffff or id_base + count - 1 > 0x7fffffff:
		return false
	_set_columns(depth_by_cell, world_origin, height_limit)
	first_id = id_base
	initial_count = count
	live_count = count
	_spent.resize((count + 7) >> 3)
	_slots.resize(count)
	var offset := 0
	for depth in _depths:
		_offsets.append(offset)
		for layer in depth:
			_slots[offset + layer] = id_base + offset + layer
		offset += depth
	_offsets.append(count)
	return true

func id_at(cell: Vector2i, layer: int) -> int:
	var index: int = _index.get(cell, -1)
	if index < 0 or layer < 0 or layer >= _live_depths[index]:
		return -1
	return _slots[_offsets[index] + layer]

func is_live(id: int) -> bool:
	var index := id - first_id
	return index >= 0 and index < initial_count and (_spent[index >> 3] & (1 << (index & 7))) == 0

func spent_mask() -> PackedByteArray:
	return _spent.duplicate()

func recipe_bytes() -> int:
	return _coordinates.size() * 4 + _depths.size() + _spent.size()

func take(hit: Hit) -> int:
	if hit == null or hit.id < 0 or id_at(hit.cell, hit.layer) != hit.id:
		return -1
	if not exposed(hit.cell, hit.layer, hit.normal):
		return -1
	var index: int = _index[hit.cell]
	var base := _offsets[index]
	var new_depth := _live_depths[index] - 1
	for layer in range(hit.layer, new_depth):
		_slots[base + layer] = _slots[base + layer + 1]
	_slots[base + new_depth] = -1
	_live_depths[index] = new_depth
	var id := hit.id
	var spent_index := id - first_id
	_spent[spent_index >> 3] |= 1 << (spent_index & 7)
	live_count -= 1
	pieces_taken.emit(PackedInt32Array([id]))
	column_changed.emit(hit.cell)
	return id
