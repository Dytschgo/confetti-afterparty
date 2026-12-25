extends SceneTree

const Bank = preload("res://game/buried/campaign_bank.gd")
const View = preload("res://game/buried/bank_view.gd")
const Ledger = preload("res://game/ledger.gd")
const Paper = preload("res://game/paper_field.gd")
const SEED := 4819
const EYE := 1.64
const RADIUS := 0.28
const VACUUM_REACH := 3.8
const WALK_SPEED := 3.15
const SCORE_ORIGIN := Vector2(-11.75, -8.0)
const SCORE_CELLS := Vector2i(82, 54)

var failures := 0
var save_path := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not _check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy",
			"headless display and dummy audio"):
		quit(1)
		return
	save_path = ProjectSettings.globalize_path("user://bank-proof-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
	for seed in [212, 7401]:
		var seeded := _ledger("", seed)
		var field := _bank(seeded)
		if field != null:
			_audit(field, seeded.fields[1])
	var campaign := _ledger(save_path)
	var bank := _bank(campaign)
	if bank == null:
		_finish({})
		return

	var papers: Paper = campaign.fields[1]
	var initial := _audit(bank, papers)
	var coverage := _coverage(bank, papers)
	_service_paths(bank)
	_check(initial.slots > Bank.ID_COUNT and initial.crest >= 2.0 and initial.crest <= 2.6,
		"first bank has a supported 2.0–2.6 m crest using only existing IDs")
	_check(not bank.can_walk_axis(Bank.APPROACH, Vector2(-3.25, 5.05), RADIUS), "standing clearance stops at the face")

	var view := _view(bank, false)
	var rendered := view.sample_ids().size()
	var eye := _eye(Bank.APPROACH)
	var up := bank.aim(eye, Vector3(0.0, tan(deg_to_rad(30.0)), -1.0), 2.75)
	_check(up.id >= 0 and up.normal == Vector3i.BACK and up.position.y > EYE and up.steps <= Bank.RAY_STEPS,
		"standing +30 degree hand aim reaches the high side")
	var start_z := Bank.CUT.end.y - 1
	var hits := _side_pulse(bank, eye, start_z, 1.51, 2.11)
	var offered := bank.exposed_ids(hits, 6)
	var alternate := _side(bank, eye, Vector2i(Bank.CUT.position.x + 1, start_z), 1.51)
	_check(alternate.id == hits[0].id and alternate.cell != hits[0].cell,
		"adjacent supported columns share one live payout ID")
	hits.append(alternate)
	hits.append(up)
	hits.append(hits[0])
	_check(offered.size() == 4 and bank.exposed_ids(hits, 6) == offered
		and bank.exposed_ids(hits, 1) == PackedInt32Array([offered[0]]),
		"query deduplicates several visible slots of one ID and respects capacity")
	_check(bank.take_hits(hits, 6, func(_ids: PackedInt32Array) -> void: pass).is_empty()
		and bank.live_count == Bank.ID_COUNT, "declined ledger batch leaves the model untouched")
	var trace := _take(bank, campaign, hits)
	_check(trace == offered and trace.size() == 4 and _visible_valid(view, bank),
		"first pulse collects four IDs and hides their folds before remesh")
	_check(_take(bank, campaign, hits).is_empty() and campaign.bag == trace.size(),
		"repeated aim hits cannot add another payout")
	_check(bank.height(Vector2i(Bank.CUT.position.x, start_z)) < 2.0,
		"taking a visible band lowers its supported tile")

	campaign.position = Vector3(-3.25, 0.0, 4.9)
	_check(campaign.save_game(), "save partial bank with held paper through the real ledger")
	var reopened := Ledger.new()
	reopened.setup(-1, save_path)
	var reloaded := _bank(reopened)
	if reloaded == null:
		view.free()
		_finish({})
		return
	_check(_same_snapshot(campaign, reopened) and _same_shape(bank, reloaded),
		"actual reload retains partial shape, IDs, held paper and currency")
	var safe := reloaded.safe_position(Vector2(reopened.position.x, reopened.position.z), RADIUS)
	_check(safe == Bank.APPROACH and reloaded.can_stand_at(safe, RADIUS)
		and reloaded.safe_position(safe, RADIUS) == safe, "obstructed position relocates to clear service waypoint")

	var replay := _finish_strip(reloaded, reopened)
	var finish := _finish_strip(bank, campaign)
	_check(finish.ids == replay.ids and _same_shape(bank, reloaded) and _same_snapshot(campaign, reopened),
		"continuous and reloaded cuts pay identical IDs and finish with identical shapes")
	trace.append_array(finish.ids)
	_check(trace.size() == 48 and _unique(trace) and campaign.bag == 48 and campaign.pending == 96,
		"clean strip delivers 48 unique payable IDs with full value")
	var active_seconds: float = (finish.pulses + 1) * campaign.cadence() + finish.walk_seconds
	_check(active_seconds <= 20.0, "directed strip fits the modeled 20-second movement and cadence budget")
	var low := _view(reloaded, true)
	_drain(view)
	_check(_visible_valid(low, reloaded) and _visible_valid(view, bank) and _mesh_opens_cut(view, bank),
		"both presets expose unique live folds and the solid body leaves the strip clear")
	view.free()
	low.free()

	var expected := PackedByteArray()
	expected.resize(Paper.DANCE)
	expected.fill(1)
	for id in trace:
		expected[id] = 0
	_check(papers.alive == expected and papers.left + trace.size() == Paper.DANCE
		and _audit(bank, papers).ids == Bank.ID_COUNT - trace.size(),
		"live floor, loose pieces and held strip IDs conserve all campaign paper")
	_check(campaign.begin_unload() and campaign.step_unload(3.0, true) == 96 and campaign.cash == 96
		and campaign.bag == 0 and campaign.pending == 0 and papers.alive == expected
		and not campaign.begin_unload(), "real unload credits the recovered strip once")
	_fan_reload(campaign, bank)
	_old_save()
	_finish({"campaign_ids": Paper.DANCE, "bank_ids": Bank.ID_COUNT, "initial_support_slots": initial.slots,
		"above_eye_cells": initial.above_eye, "crest_m": initial.crest, "initial_visible_folds": rendered,
		"strip_ids": trace.size(), "pulses": finish.pulses + 1, "active_seconds_model": active_seconds,
		"loaded_pickups_per_second_model": trace.size() / ((finish.pulses + 1) * campaign.cadence()),
		"fan_ids": Paper.PILE, "coverage_feasibility": coverage})

func _ledger(path: String, seed := SEED) -> Ledger:
	var ledger := Ledger.new()
	ledger.setup(seed, path)
	ledger.room = 1
	ledger.levels = {"vacuum": 1}
	return ledger

func _bank(ledger: Ledger) -> Bank:
	var bank := Bank.new()
	if _check(bank.setup(ledger.fields[1], ledger.seed_value), "build recipe from the shipped campaign field"):
		return bank
	return null

func _take(bank: Bank, ledger: Ledger, hits: Array[Bank.Hit]) -> PackedInt32Array:
	# Mirrors the existing ledger's take transaction with IDs from the bank instead of a flat point.
	return bank.take_hits(hits, mini(6, ledger.capacity() - ledger.bag), func(ids: PackedInt32Array) -> void:
		var removed: PackedInt32Array = ledger.fields[1].remove(ids, ids.size())
		ledger.bag += removed.size()
		ledger.pending += removed.size() * ledger.piece_value())

func _finish_strip(bank: Bank, ledger: Ledger) -> Dictionary:
	var from := Bank.APPROACH
	var trace := PackedInt32Array()
	var pulses := 0
	var walked := 0.0
	for z in range(Bank.CUT.end.y - 1, Bank.CUT.position.y - 1, -2):
		var first := Vector2i(Bank.CUT.position.x, z)
		var front := bank.cell_corner(first).z + Bank.CELL_SIZE
		var stand := Vector2(Bank.APPROACH.x, front + 0.85)
		_check(bank.can_walk_axis(from, stand, RADIUS), "clearance reaches the next face at Z %.2f" % front)
		walked += from.distance_to(stand)
		from = stand
		var eye := _eye(stand)
		var top_height := bank.height(first)
		if z == Bank.CUT.end.y - 1:
			var target := bank.cell_corner(first) + Vector3(0.125, top_height - 0.002, 0.125)
			var top := _look(bank, eye, target)
			var lower := _side_pulse(bank, eye, z, top_height * 0.25, top_height * 0.75)
			_check(top.id >= 0 and top.normal == Vector3i.UP and top.cell == first, "standing aim reaches lowered top")
			lower.push_front(top)
			var removed := _take(bank, ledger, lower)
			_check(removed.size() == 4 and removed[0] == top.id, "one top hit and three side IDs complete the first row")
			trace.append_array(removed)
			pulses += 1
		else:
			for turn in 2:
				var height := bank.height(first)
				var hits: Array[Bank.Hit] = []
				for x in [Bank.CUT.position.x, Bank.CUT.position.x + 2]:
					var cell := Vector2i(x, z)
					var h := bank.height(cell)
					if turn == 0:
						hits.append(_side(bank, eye, cell, h * 0.60))
						hits.append(_side(bank, eye, cell, h * 0.86))
					else:
						hits.append(_side(bank, eye, cell, h * 0.23))
						hits.append(_side(bank, eye, cell, h * 0.77))
				var removed := _take(bank, ledger, hits)
				_check(removed.size() == 4 and bank.height(first) < height, "directed pulse exposes four payable bands and lowers the face")
				trace.append_array(removed)
				pulses += 1
	for z in range(Bank.CUT.position.y, Bank.CUT.end.y):
		for x in range(Bank.CUT.position.x, Bank.CUT.end.x):
			_check(bank.height(Vector2i(x, z)) <= 0.02, "cut reaches tile at %s" % Vector2i(x, z))
	var end := Vector2(Bank.APPROACH.x, 2.80)
	_check(bank.can_walk_axis(from, end, RADIUS) and bank.can_walk_axis(end, Bank.APPROACH, RADIUS),
		"standing player can walk the full strip and return")
	return {"ids": trace, "pulses": pulses, "walk_seconds": (walked + from.distance_to(end)) / WALK_SPEED}

func _side_pulse(bank: Bank, eye: Vector3, z: int, low_y: float, high_y: float) -> Array[Bank.Hit]:
	var hits: Array[Bank.Hit] = []
	for x in [Bank.CUT.position.x, Bank.CUT.position.x + 2]:
		hits.append(_side(bank, eye, Vector2i(x, z), low_y))
		hits.append(_side(bank, eye, Vector2i(x, z), high_y))
	return hits

func _side(bank: Bank, eye: Vector3, cell: Vector2i, y: float) -> Bank.Hit:
	var target := bank.cell_corner(cell) + Vector3(0.125, y, Bank.CELL_SIZE - 0.003)
	var hit := _look(bank, eye, target)
	_check(hit.normal == Vector3i.BACK and hit.cell == cell, "aim reaches the intended front column")
	return hit

func _look(bank: Bank, eye: Vector3, target: Vector3) -> Bank.Hit:
	var direction := target - eye
	var pitch := atan2(direction.y, Vector2(direction.x, direction.z).length())
	var hit := bank.aim(eye, direction, VACUUM_REACH)
	_check(pitch >= -1.51 and pitch <= 0.84 and hit.id >= 0 and hit.steps <= Bank.RAY_STEPS,
		"directed aim respects standing pitch, reach and traversal bounds")
	return hit

func _eye(point: Vector2) -> Vector3:
	return Vector3(point.x, EYE, point.y)

func _audit(bank: Bank, papers: Paper) -> Dictionary:
	var represented := {}
	var slots := 0
	var above_eye := 0
	var crest := 0.0
	var valid := true
	for cell in bank.cells():
		var depth := bank.depth(cell)
		var height := bank.height(cell)
		slots += depth
		above_eye += int(height > EYE)
		crest = maxf(crest, height)
		valid = bank.id_at(cell, depth) == -1 and valid
		for layer in depth:
			var id := bank.id_at(cell, layer)
			valid = bank.is_live(id) and valid
			represented[id] = true
	var owners := 0
	for id in papers.points.size():
		if bank.owns(id):
			owners += 1
			valid = Bank.eligible_donor(papers, id) and ((papers.alive[id] == 1) == represented.has(id)) and valid
		elif Bank.FOOTPRINT.has_point(papers.points[id]):
			valid = false
	_check(valid and owners == Bank.ID_COUNT and bank.live_count == represented.size(),
		"contiguous slots cover exactly the live bank IDs and contain no legacy loose pieces")
	return {"ids": represented.size(), "slots": slots, "crest": crest, "above_eye": above_eye}

func _same_shape(a: Bank, b: Bank) -> bool:
	if a.cells() != b.cells() or a.live_count != b.live_count:
		return false
	for cell in a.cells():
		if a.depth(cell) != b.depth(cell):
			return false
		for layer in a.depth(cell):
			if a.id_at(cell, layer) != b.id_at(cell, layer):
				return false
	return true

func _same_snapshot(a: Ledger, b: Ledger) -> bool:
	# JSON reads untyped numbers in nested dictionaries, such as tool levels, as floats.
	return JSON.parse_string(JSON.stringify(a.snapshot())) == JSON.parse_string(JSON.stringify(b.snapshot()))

func _service_paths(bank: Bank) -> void:
	var route := [Vector2(0.0, 8.7), Bank.ENTRY, Vector2(0.0, 7.0),
		Vector2(Bank.STATION_APRON.x, 7.0), Bank.STATION_APRON]
	for index in range(1, route.size()):
		_check(bank.can_walk_axis(route[index - 1], route[index], RADIUS), "gate to station stays connected")
	for offset in range(-4, 5):
		var z := 7.0 + offset * Bank.CELL_SIZE
		_check(bank.can_walk_axis(Vector2(0.0, z), Vector2(Bank.STATION_APRON.x, z), RADIUS),
			"two-meter station corridor retains clearance")
	_check(bank.can_walk_axis(Vector2(0.0, 7.0), Vector2(Bank.APPROACH.x, 7.0), RADIUS)
		and bank.can_walk_axis(Vector2(Bank.APPROACH.x, 7.0), Bank.APPROACH, RADIUS), "bank approach connects to the gate")
	_check(bank.can_walk_axis(Bank.ENTRY, Vector2(0.0, -8.3), RADIUS)
		and bank.can_walk_axis(Vector2(0.0, -8.3), Vector2(6.1, -8.3), RADIUS),
		"original fan runway and switch approach retain clearance")
	for point in [Paper.RELIC, Paper.REMOTE, Vector2(4.7, 7.4)]:
		_check(bank.can_stand_at(point, RADIUS), "objective and photo anchors stay outside the bank")

func _coverage(bank: Bank, papers: Paper) -> Dictionary:
	# One unclaimed donor can support a square meter of volume. This static proof reserves
	# the shipped lane, fan and objective IDs as well as the first bank's whole footprint.
	var donor_ids := PackedInt32Array()
	for id in papers.points.size():
		if Bank.eligible_donor(papers, id) and not bank.owns(id):
			donor_ids.append(id)
	var occupied := {}
	for cell in bank.cells():
		var corner := bank.cell_corner(cell)
		var score_cell := Vector2i((Vector2(corner.x, corner.z) - SCORE_ORIGIN) / Bank.CELL_SIZE)
		if bank.height(cell) > EYE:
			occupied[score_cell] = bank.id_at(cell, bank.depth(cell) - 1)
	var first_bank_cells := occupied.size()
	var additional_ids := 0
	var reserved := [Bank.FOOTPRINT, Rect2(-1.5, -8.0, 3.0, 13.5),
		Rect2(Paper.RELIC - Vector2.ONE * 1.25, Vector2.ONE * 2.5),
		Rect2(Paper.REMOTE - Vector2.ONE * 1.25, Vector2.ONE * 2.5),
		Rect2(Paper.FAN_PILE - Vector2.ONE * 1.75, Vector2.ONE * 3.5)]
	for z in range(0, SCORE_CELLS.y - 3, 4):
		for x in range(0, SCORE_CELLS.x - 3, 4):
			if occupied.size() > 2214 or additional_ids >= donor_ids.size():
				break
			var square := Rect2(SCORE_ORIGIN + Vector2(x, z) * Bank.CELL_SIZE, Vector2.ONE)
			var available := true
			for area: Rect2 in reserved:
				available = available and not square.intersects(area)
			if not available:
				continue
			for dz in 4:
				for dx in 4:
					occupied[Vector2i(x + dx, z + dz)] = donor_ids[additional_ids]
			additional_ids += 1
	var required_layers := floori(EYE / Bank.LAYER_HEIGHT) + 1
	_check(occupied.size() >= 2215 and required_layers <= Bank.MAX_LAYERS
		and occupied.size() * required_layers >= 31010, "coverage fixture crosses half of the frozen 4,428-cell grid")
	return {"above_eye_cells": occupied.size(), "scored_cells": SCORE_CELLS.x * SCORE_CELLS.y,
		"minimum_supported_slots": occupied.size() * required_layers, "additional_ids": additional_ids,
		"available_unassigned_donors": donor_ids.size(), "first_bank_above_eye": first_bank_cells}

func _fan_reload(ledger: Ledger, bank: Bank) -> void:
	var papers: Paper = ledger.fields[1]
	var before := papers.alive.duplicate()
	ledger.remote = true
	_check(papers.live_pile == 240 and ledger.fan_on(), "all 240 original fan IDs reach the settled lane")
	var valid := papers.alive == before
	for id in range(papers.pile_begin, papers.points.size()):
		valid = valid and not bank.owns(id) and papers.points[id] == papers.lane_destination(id)
	_check(valid and ledger.save_game(), "fan moves its existing IDs and saves the original mask")
	var settled := Ledger.new()
	settled.setup(-1, save_path)
	var restored := _bank(settled)
	_check(restored != null and _same_shape(bank, restored) and settled.fan and settled.lane_left() == 240
		and settled.fields[1].points == papers.points and settled.fields[1].alive == before,
		"settled fan reload preserves positions, count and partially cleared bank")

func _old_save() -> void:
	var old_path := save_path.path_join("legacy")
	var legacy := _ledger(old_path)
	var paper: Paper = legacy.fields[1]
	var full := _bank(legacy)
	if full == null:
		return
	var would_move := full.id_at(Vector2i.ZERO, 0)
	paper.remove(PackedInt32Array([would_move, 0]), 2)
	legacy.bag = 1
	legacy.pending = 2
	legacy.cash = 77
	legacy.position = Vector3(-5.0, 0.0, 1.75)
	_check(legacy.save_game(), "write shipped save with held and spent paper")
	var imported := Ledger.new()
	imported.setup(-1, old_path)
	var bank := _bank(imported)
	_check(bank != null and bank.owns(would_move) and not bank.is_live(would_move) and bank.live_count == Bank.ID_COUNT - 1
		and _same_snapshot(imported, legacy) and imported.fields[1].left == Paper.DANCE - 2,
		"old save hydrates only live IDs and preserves pending cash and upgrades")
	_remove_saves(old_path)

func _view(bank: Bank, low: bool) -> View:
	var view := View.new()
	root.add_child(view)
	view.setup(bank, low)
	_drain(view)
	_check(_visible_valid(view, bank) and not view.sample_ids().is_empty(), "visible folds address unique live IDs")
	return view

func _drain(view: View) -> void:
	for batch in 2:
		view.remesh_pending()
	_check(view.remesh_pending() == 0, "four bank chunks drain at two per batch")

func _visible_valid(view: View, bank: Bank) -> bool:
	var ids := view.sample_ids()
	for id in ids:
		if not bank.is_live(id):
			return false
	return _unique(ids)

func _mesh_opens_cut(view: View, bank: Bank) -> bool:
	var corner := bank.cell_corner(Bank.CUT.position)
	var inside := Rect2(Vector2(corner.x, corner.z), Vector2(Bank.CUT.size) * Bank.CELL_SIZE).grow(-0.001)
	var triangles := 0
	for child in view.get_children():
		if child is not MeshInstance3D or child.mesh == null:
			continue
		var faces: PackedVector3Array = child.mesh.get_faces()
		for index in range(0, faces.size(), 3):
			var center := (faces[index] + faces[index + 1] + faces[index + 2]) / 3.0
			if inside.has_point(Vector2(center.x, center.z)):
				return false
			triangles += 1
	return triangles > 0

func _unique(ids: PackedInt32Array) -> bool:
	var seen := {}
	for id in ids:
		seen[id] = true
	return ids.size() == seen.size()

func _check(condition: bool, detail: String) -> bool:
	if not condition:
		failures += 1
		push_error("FAIL: %s" % detail)
	return condition

func _remove_saves(path: String) -> void:
	for file in ["shift-0.save", "shift-1.save"]:
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)

func _finish(metrics: Dictionary) -> void:
	_remove_saves(save_path)
	metrics.merge({"case": "campaign_bank", "status": "pass" if failures == 0 else "fail", "failures": failures})
	print(JSON.stringify(metrics))
	quit(0 if failures == 0 else 1)
