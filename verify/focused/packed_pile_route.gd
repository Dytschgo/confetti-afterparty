extends RefCounted
## Shared fixtures for the packed pile proof and benchmark: terrain statistics and a scripted
## directed cut that only uses the public aim and take calls.

const Pile = preload("res://game/buried/packed_pile.gd")

const EYE := 1.64
const RADIUS := 0.28
const REACH := 3.8
const PULSE_PERIOD := 0.19
# Frozen scoring rectangle from verify/buried_floor_mask.json, in room cells.
const SCORING := Rect2i(3, 12, 82, 54)
# A 1 m wide, 3 m deep cut straight in from the entry corridor, X -0.5..0.5, Z 5.5..2.5.
const STRIP := Rect2i(48, 54, 4, 12)

static func terrain(pile: Pile) -> Dictionary:
	var occupied := 0
	var above := 0
	var scoring_above := 0
	var crest := 0
	for cell in pile.cell_count():
		var layers := pile.depth(cell)
		if layers == 0:
			continue
		occupied += 1
		crest = maxi(crest, layers)
		if layers * Pile.LAYER_HEIGHT > EYE:
			above += 1
			if SCORING.has_point(pile.cell_coord(cell)):
				scoring_above += 1
	return {"pieces": pile.initial_count, "occupied_cells": occupied, "occupied_m2": occupied * Pile.CELL_SIZE * Pile.CELL_SIZE,
		"above_eye_cells": above, "scoring_above_eye_cells": scoring_above, "scoring_cells": SCORING.get_area(),
		"crest_m": crest * Pile.LAYER_HEIGHT, "mean_height_m": float(pile.initial_count) / maxi(occupied, 1) * Pile.LAYER_HEIGHT}

## Cuts STRIP to bare floor from the front. Each pulse casts rays at the open faces of the
## front-most uncleared row and takes up to `limit` IDs. The player steps in as rows clear.
## `view` may be null. When present, its dirty chunks are rebuilt after every pulse and timed.
static func cut_strip(pile: Pile, view: Node, limit: int, max_pulses := 4000) -> Dictionary:
	var player := Vector2(0.0, 6.4)
	var walked := 0.0
	var pulses := 0
	var taken := PackedInt32Array()
	var take_usec := PackedInt64Array()
	var flush_usec := PackedInt64Array()
	var rebuilt := PackedInt32Array()
	var uploaded := PackedInt64Array()
	var front_cells := pile.initial_count
	var strip_pieces := 0
	for z in range(STRIP.position.y, STRIP.end.y):
		for x in range(STRIP.position.x, STRIP.end.x):
			strip_pieces += pile.depth_at(Vector2i(x, z))
	while pulses < max_pulses:
		var row := _front_row(pile)
		if row < 0:
			break
		var face_z := Pile.ROOM_ORIGIN.z + (row + 1) * Pile.CELL_SIZE
		var stand := Vector2(0.0, minf(6.4, face_z + 0.7))
		if stand.y < player.y and pile.can_walk_axis(player, stand, RADIUS):
			walked += player.y - stand.y
			player = stand
		var eye := Vector3(player.x, EYE, player.y)
		var hits := []
		for x in range(STRIP.position.x, STRIP.end.x):
			var cell := pile.cell_index(Vector2i(x, row))
			var top := pile.depth(cell)
			for layer in range(top - 1, maxi(-1, top - 4), -1):
				var target := Vector3(Pile.ROOM_ORIGIN.x + (x + 0.5) * Pile.CELL_SIZE, (layer + 0.5) * Pile.LAYER_HEIGHT, face_z - 0.01)
				var hit := pile.aim(eye, target - eye, REACH)
				if hit.id >= 0:
					hits.append(hit)
		var started := Time.get_ticks_usec()
		var ids := pile.take_hits(hits, limit)
		take_usec.append(Time.get_ticks_usec() - started)
		pulses += 1
		if view != null:
			var before: int = view.stats.uploaded_bytes
			started = Time.get_ticks_usec()
			rebuilt.append(view.flush())
			flush_usec.append(Time.get_ticks_usec() - started)
			uploaded.append(view.stats.uploaded_bytes - before)
		if ids.is_empty():
			break
		taken.append_array(ids)
	var unique := {}
	for id in taken:
		unique[id] = true
	var cleared := _front_row(pile) < 0
	return {"cleared": cleared, "pulses": pulses, "pulse_limit": limit, "taken": taken.size(), "taken_unique": unique.size(),
		"strip_pieces": strip_pieces, "collect_seconds": pulses * PULSE_PERIOD, "walked_m": walked,
		"standing_clear_at_end": pile.can_stand_at(Vector2(0.0, 3.0), RADIUS),
		"ids": taken, "take_usec": take_usec, "flush_usec": flush_usec, "chunks_rebuilt": rebuilt, "uploaded_bytes": uploaded}

static func _front_row(pile: Pile) -> int:
	for z in range(STRIP.end.y - 1, STRIP.position.y - 1, -1):
		for x in range(STRIP.position.x, STRIP.end.x):
			if pile.depth_at(Vector2i(x, z)) > 0:
				return z
	return -1

## The route without its raw sample arrays, with percentiles in microseconds.
static func summary(route: Dictionary) -> Dictionary:
	var result := {}
	for key: String in route:
		if not route[key] is PackedInt32Array and not route[key] is PackedInt64Array:
			result[key] = route[key]
	for key in ["take_usec", "flush_usec", "chunks_rebuilt", "uploaded_bytes"]:
		var samples: Array = Array(route[key])
		if samples.is_empty():
			continue
		result[key] = {"p50": percentile(samples, 0.5), "p95": percentile(samples, 0.95), "p99": percentile(samples, 0.99),
			"max": percentile(samples, 1.0), "n": samples.size()}
	return result

static func percentile(samples: Array, fraction: float) -> float:
	if samples.is_empty():
		return 0.0
	var sorted := samples.duplicate()
	sorted.sort()
	return float(sorted[mini(sorted.size() - 1, int(ceil(fraction * sorted.size())) - 1)])
