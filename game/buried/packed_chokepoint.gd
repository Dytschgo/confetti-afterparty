extends "res://game/buried/packed_pile.gd"
## Headless Level 5 experiment. The committed fan flag selects one of two fixed layouts.

const VERSION := 4
const BARRIER := Rect2i(44, 54, 12, 3) # X -1.5..1.5, Z 2.5..3.25.
const DROP := Vector2i(0, 3) # 0.75 m toward the station, beyond the loose fan landings.
const BARRIER_LAYERS := 5

var settlement_cells := PackedInt32Array()
var _recipe_ids := PackedInt32Array()
var _recipe_index_for_id := PackedInt32Array()

func setup_experiment(seed_input: int) -> bool:
	if not setup(seed_input, COVERAGE_EXPERIMENT_COUNT, COVERAGE_EXPERIMENT_VERSION):
		return false
	recipe_version = VERSION
	return true

func _recipe_depths(seed_input: int, count: int) -> PackedByteArray:
	var depths := super._recipe_depths(seed_input, count)
	if depths.is_empty():
		return depths
	var needed := BARRIER.get_area() * BARRIER_LAYERS
	# Borrow from the tall bank without changing the crest or any above-eye classification.
	var crest := 0
	for depth in depths:
		crest = maxi(crest, depth)
	for cell in depths.size():
		if depths[cell] >= 25 and depths[cell] < crest:
			var borrowed := mini(needed, mini(2, depths[cell] - 24))
			depths[cell] -= borrowed
			needed -= borrowed
			if needed == 0:
				break
	if needed != 0:
		return PackedByteArray()
	for z in range(BARRIER.position.y, BARRIER.end.y):
		for x in range(BARRIER.position.x, BARRIER.end.x):
			var source := Vector2i(x, z)
			if depths[cell_index(source)] != 0 or depths[cell_index(source + DROP)] != 0:
				return PackedByteArray()
			depths[cell_index(source)] = BARRIER_LAYERS
	return depths

func settle() -> void:
	if not _recipe_ids.is_empty():
		return
	var spent := spent_mask()
	var depths := initial_depths().duplicate()
	var before := offsets()
	var arrivals := {}
	for z in range(BARRIER.position.y, BARRIER.end.y):
		for x in range(BARRIER.position.x, BARRIER.end.x):
			var source := Vector2i(x, z)
			var cell := cell_index(source)
			var destination := cell_index(source + DROP)
			arrivals[destination] = before[cell] + BARRIER_LAYERS - 1
			depths[cell] -= 1
			depths[destination] += 1
			settlement_cells.append(cell)
			settlement_cells.append(destination)
	_recipe_ids.resize(initial_count)
	_recipe_index_for_id.resize(initial_count)
	var slot := 0
	for cell in depths.size():
		for layer in depths[cell]:
			var id: int = arrivals.get(cell, before[cell] + layer)
			_recipe_ids[slot] = id
			_recipe_index_for_id[id] = slot
			slot += 1
	_initialize_columns(depths)
	restore(spent)

func recipe_slots() -> PackedInt32Array:
	return _recipe_ids

func recipe_layer(id: int, cell: int) -> int:
	return super.recipe_layer(id if _recipe_index_for_id.is_empty() else _recipe_index_for_id[id], cell)

func cell_of(id: int) -> int:
	if id < 0 or id >= initial_count:
		return -1
	return super.cell_of(id if _recipe_index_for_id.is_empty() else _recipe_index_for_id[id])
