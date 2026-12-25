extends SceneTree
## Silent proof and offline export for the experimental dense paper pilot.
## godot --headless --audio-driver Dummy --path . --script res://verify/focused/dense_pilot.gd -- [<out-dir>] [--seed=N]
##
## Builds the pilot bank at the packed pile's current pitch and at three dense pitches with FLOOR
## paper, then cuts a passage to the floor through each. Checks repeatable seeds, stable
## addresses, FLOOR shape and size parity, exact ID conservation through the cut and a save mask,
## that the cut opens a walkable passage while the rest of the bank still blocks, and that the
## MultiMesh upload carries exactly the live IDs. With an out-dir it writes logical records, live
## column depths, removed IDs and camera poses for scripts/dense_pilot_audit.py. Draws nothing.

const Pilot = preload("res://game/buried/dense_pilot.gd")
const PilotView = preload("res://game/buried/dense_pilot_view.gd")
const PileView = preload("res://game/buried/packed_pile_view.gd")

const DEFAULT_SEED := 4819
const FOV := 77.0
const PLAYER_RADIUS := 0.28
const PITCHES := {"p1x": Pilot.BASELINE, "p8x": Pilot.PITCH_8X, "p12x": Pilot.PITCH_12X, "p15x": Pilot.PITCH_15X}
# Standing eye height 1.64 m, as packed_paper_scale.gd. The bank front face is at z = 2.5.
const CAMERAS := {
	"doorway": [Vector3(0.0, 1.64, 6.0), 0.0, -0.14],
	"front": [Vector3(0.0, 1.64, 3.6), 0.0, -0.32],
	"oblique": [Vector3(1.9, 1.64, 3.7), 0.5, -0.3],
	"incut": [Vector3(0.0, 1.64, 3.0), 0.0, -0.55],
}

var failures := 0
var checks := 0
var out_dir := ""
var run_seed := DEFAULT_SEED

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy", "headless display and dummy audio")
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--seed="):
			run_seed = int(arg.trim_prefix("--seed="))
		elif out_dir.is_empty():
			out_dir = arg
	if not out_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(out_dir)
	var report := {"seed": run_seed, "version": Pilot.VERSION, "cut": [Pilot.CUT.position.x, Pilot.CUT.position.y,
		Pilot.CUT.size.x, Pilot.CUT.size.y], "cameras": {}, "pitches": {}}
	for name: String in CAMERAS:
		var pose: Array = CAMERAS[name]
		report.cameras[name] = {"position": [pose[0].x, pose[0].y, pose[0].z], "yaw": pose[1], "pitch": pose[2], "fov_v": FOV}
	var scenario := RenderingServer.scenario_create()
	for label: String in PITCHES:
		report.pitches[label] = _trial(label, PITCHES[label], scenario)
	RenderingServer.free_rid(scenario)
	report["checks"] = checks
	report["failures"] = failures
	report["status"] = "pass" if failures == 0 else "fail"
	if not out_dir.is_empty():
		var file := FileAccess.open(out_dir.path_join("pilot.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	print(JSON.stringify(report.pitches))
	print("DENSE_PILOT %s checks=%d failures=%d" % [report.status, checks, failures])
	quit(0 if failures == 0 else 1)

func _trial(label: String, lattice: Vector2, scenario: RID) -> Dictionary:
	var started := Time.get_ticks_usec()
	var pilot := _pilot(run_seed, lattice)
	_check(pilot != null, "%s builds" % label)
	var build_usec := Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	var before := pilot.records()
	var pose_usec := Time.get_ticks_usec() - started
	var total := pilot.initial_count
	var density := (Pilot.BASELINE.x * Pilot.BASELINE.x * Pilot.BASELINE.y) / (lattice.x * lattice.x * lattice.y)

	# Repeatable seeds: the same seed and pitch rebuild identical records; another seed does not.
	var again := _pilot(run_seed, lattice)
	_check(again.records() == before, "%s rebuilds identical records from seed %d" % [label, run_seed])
	var other := _pilot(run_seed + 1, lattice)
	_check(other.records() != before, "%s draws different poses for another seed" % label)

	# Stable addresses: every ID maps to one (x, z, layer) and back.
	var round_trip := 0
	for id in total:
		if pilot.id_at_address(pilot.address(id)) == id:
			round_trip += 1
	_check(round_trip == total, "%s addresses every ID one to one (%d/%d)" % [label, round_trip, total])
	var ids := _ids(before)
	_check(ids.size() == total and _unique(ids) == total, "%s draws each of its %d IDs exactly once" % [label, total])

	# FLOOR parity: every drawn size is a floor recipe step for its shape, and every step appears.
	var sizes := _sizes(before)
	var parity := _parity(before, false)
	_check(parity.off == 0, "%s draws only FLOOR sizes for each shape (%d off)" % [label, parity.off])
	if lattice != Pilot.BASELINE:
		_check(parity.missing == 0, "%s covers every FLOOR size step for each shape (%d missing)" % [label, parity.missing])
	var low_records := pilot.records(true)
	_check(_parity(low_records, true).off == 0, "%s Low draws the Low FLOOR sizes" % label)

	# The bank blocks the walk through its middle and at its side.
	var through := [Vector2(0.0, 3.6), Vector2(0.0, 0.4)]
	var beside := [Vector2(0.8, 3.6), Vector2(0.8, 0.4)]
	_check(not pilot.can_walk_axis(through[0], through[1], PLAYER_RADIUS), "%s blocks the walk before the cut" % label)
	var depths_before := pilot.live_depths().duplicate()

	# Drawn poses agree with collision: every piece's center lies over its own column and below its
	# live height.
	var stray := _stray(before, pilot)
	_check(stray == 0, "%s draws every piece over its own column below its live height (%d outside)" % [label, stray])

	# A peel re-poses only the column it peels: every other ID keeps its exact record.
	var peeled := _pilot(run_seed, lattice)
	var probe := peeled.cell_index(Vector2i(0, peeled.columns.y / 2))
	var peeled_id := peeled.take_top(probe)
	var changed := _changed_cells(before, peeled.records(), peeled)
	_check(peeled_id >= 0 and changed.size() <= 1 and (changed.is_empty() or changed.has(probe)),
		"%s peel of one column re-poses only that column (%s)" % [label, changed.keys()])

	# The cut: real pieces leave through the pilot's own peel, and only those.
	var expected := 0
	for cell in pilot.cell_count():
		if Pilot.CUT.has_point(pilot.column_center(cell)):
			expected += pilot.initial_depth(cell)
	started = Time.get_ticks_usec()
	var removed := pilot.cut(Pilot.CUT)
	var cut_usec := Time.get_ticks_usec() - started
	var after := pilot.records()
	var after_ids := _ids(after)
	_check(removed.size() == expected and removed.size() > 0, "%s cut removes the %d IDs addressed in the passage" % [label, removed.size()])
	var outside := 0
	for id in removed:
		var at := pilot.address(id)
		if not Pilot.CUT.has_point(pilot.column_center(pilot.cell_index(Vector2i(at.x, at.y)))) or pilot.is_live(id):
			outside += 1
	_check(outside == 0, "%s cut takes only passage IDs and marks them spent (%d wrong)" % [label, outside])
	var union := {}
	for id in after_ids:
		union[id] = 1
	var overlap := 0
	for id in removed:
		if union.has(id):
			overlap += 1
		union[id] = 1
	_check(overlap == 0 and union.size() == total and pilot.live_count + removed.size() == total
		and after_ids.size() == pilot.live_count and _unique(after_ids) == after_ids.size(),
		"%s conserves IDs: %d live + %d removed = %d, none drawn twice or after removal" % [label, pilot.live_count, removed.size(), total])
	_check(pilot.can_walk_axis(through[0], through[1], PLAYER_RADIUS), "%s cut opens a walkable passage at %.2f m radius" % [label, PLAYER_RADIUS])
	_check(not pilot.can_walk_axis(beside[0], beside[1], PLAYER_RADIUS), "%s keeps the bank solid beside the passage" % label)
	var untouched := 0
	for cell in pilot.cell_count():
		if not Pilot.CUT.has_point(pilot.column_center(cell)) and pilot.depth(cell) == depths_before[cell]:
			untouched += 1
	var passage_cells := 0
	for cell in pilot.cell_count():
		passage_cells += int(Pilot.CUT.has_point(pilot.column_center(cell)))
	_check(untouched == pilot.cell_count() - passage_cells, "%s leaves every column outside the passage at its height" % label)
	var cut_changed := _changed_cells(before, after, pilot)
	var off_cut := 0
	for cell: int in cut_changed:
		off_cut += int(not Pilot.CUT.has_point(pilot.column_center(cell)))
	_check(off_cut == 0, "%s cut re-poses no piece outside the passage (%d columns)" % [label, off_cut])

	# Save and resume: the spent mask alone rebuilds the cut bank.
	var resumed := _pilot(run_seed, lattice)
	_check(resumed.restore(pilot.spent_mask()) and resumed.records() == after, "%s spent mask restores the identical cut bank" % label)

	# The MultiMesh upload carries exactly the live IDs before and after the cut.
	var fresh := _pilot(run_seed, lattice)
	var view := PilotView.new()
	started = Time.get_ticks_usec()
	view.setup(fresh, scenario)
	var upload_usec := Time.get_ticks_usec() - started
	var uploaded_before := view.uploaded_ids()
	uploaded_before.sort()
	ids.sort()
	_check(uploaded_before == ids, "%s MultiMesh uploads the %d live IDs" % [label, ids.size()])
	fresh.cut(Pilot.CUT)
	started = Time.get_ticks_usec()
	view.refresh()
	var refresh_usec := Time.get_ticks_usec() - started
	var uploaded_after := view.uploaded_ids()
	uploaded_after.sort()
	var sorted_after := after_ids.duplicate()
	sorted_after.sort()
	_check(uploaded_after == sorted_after, "%s MultiMesh drops the cut IDs after refresh" % label)
	view.release()

	var overhang := _overhang(after, pilot)
	if not out_dir.is_empty():
		_write("%s-before.depths" % label, depths_before)
		_write("%s-after.depths" % label, pilot.live_depths())
		_write("%s-before-normal.f32" % label, before.to_byte_array())
		_write("%s-after-normal.f32" % label, after.to_byte_array())
		_write("%s-before-low.f32" % label, low_records.to_byte_array())
		_write("%s-after-low.f32" % label, resumed.records(true).to_byte_array())
		_write("%s-removed.i32" % label, removed.to_byte_array())
	var memory := pilot.memory_report()
	return {"pitch_m": [lattice.x, lattice.y], "density_x": snappedf(density, 0.01), "columns": [pilot.columns.x, pilot.columns.y],
		"origin": [pilot.origin.x, pilot.origin.z], "pieces": total, "removed": removed.size(), "live_after": pilot.live_count,
		"build_usec": build_usec, "records_usec": pose_usec, "cut_usec": cut_usec,
		"upload_usec": upload_usec, "refresh_after_cut_usec": refresh_usec, "memory": memory,
		"passage_overhang_m": overhang, "sizes_mm": sizes}

func _pilot(seed_input: int, lattice: Vector2) -> Pilot:
	var pilot := Pilot.new()
	return pilot if pilot.setup(seed_input, lattice) else null

## Pieces whose center leaves its column footprint or rises above the live column.
func _stray(records: PackedFloat32Array, pilot: Pilot) -> int:
	var outside := 0
	for at in range(0, records.size(), PileView.STRIDE):
		var id := int(records[at + PileView.CUSTOM_X])
		var address := pilot.address(id)
		var cell := pilot.cell_index(Vector2i(address.x, address.y))
		var center := pilot.column_center(cell)
		var offset := Vector2(records[at + 3], records[at + 11]) - center
		var half := pilot.pitch.x * 0.5 + 1e-5
		if absf(offset.x) > half or absf(offset.y) > half or records[at + 7] < 0.0 \
				or records[at + 7] > pilot.depth(cell) * pilot.pitch.y:
			outside += 1
	return outside

## Columns holding a still-drawn ID whose record differs between two record sets.
func _changed_cells(a: PackedFloat32Array, b: PackedFloat32Array, pilot: Pilot) -> Dictionary:
	var by_id := {}
	for at in range(0, a.size(), PileView.STRIDE):
		by_id[int(a[at + PileView.CUSTOM_X])] = a.slice(at, at + PileView.STRIDE)
	var cells := {}
	for at in range(0, b.size(), PileView.STRIDE):
		var id := int(b[at + PileView.CUSTOM_X])
		if by_id.get(id) != b.slice(at, at + PileView.STRIDE):
			var address := pilot.address(id)
			cells[pilot.cell_index(Vector2i(address.x, address.y))] = 1
	return cells

## Largest horizontal reach of a remaining piece's center plus half size into the passage, in meters.
func _overhang(records: PackedFloat32Array, pilot: Pilot) -> float:
	var reach := 0.0
	for at in range(0, records.size(), PileView.STRIDE):
		var x := records[at + 3]
		var half := Vector3(records[at], records[at + 4], records[at + 8]).length()
		var edge := Pilot.CUT.position.x if x < Pilot.CENTER.x else Pilot.CUT.end.x
		reach = maxf(reach, (x + half - edge) if x < Pilot.CENTER.x else (edge - (x - half)))
	return snappedf(reach, 0.001)

func _parity(records: PackedFloat32Array, low: bool) -> Dictionary:
	var allowed := {}
	for shape in PileView.SHAPE_COUNT:
		for step in PileView.FLOOR_STEPS:
			var draw := (float(step) + 0.5) / PileView.FLOOR_STEPS
			allowed["%d:%d" % [shape, roundi(PileView.matched_half_size(shape, draw, PileView.PaperScale.FLOOR, low) * 1e5)]] = 0
	var off := 0
	for at in range(0, records.size(), PileView.STRIDE):
		var shape := int(records[at + PileView.CUSTOM_Y]) / 8
		var key := "%d:%d" % [shape, roundi(Vector3(records[at], records[at + 4], records[at + 8]).length() * 1e5)]
		if allowed.has(key):
			allowed[key] += 1
		else:
			off += 1
	var missing := 0
	for key: String in allowed:
		missing += int(allowed[key] == 0)
	return {"off": off, "missing": missing}

func _sizes(records: PackedFloat32Array) -> Dictionary:
	var shapes := {}
	for at in range(0, records.size(), PileView.STRIDE):
		var shape := str(int(records[at + PileView.CUSTOM_Y]) / 8)
		var half := Vector3(records[at], records[at + 4], records[at + 8]).length() * 1000.0
		if not shapes.has(shape):
			shapes[shape] = {"half_min_mm": half, "half_max_mm": half, "count": 0}
		shapes[shape].half_min_mm = snappedf(minf(shapes[shape].half_min_mm, half), 0.01)
		shapes[shape].half_max_mm = snappedf(maxf(shapes[shape].half_max_mm, half), 0.01)
		shapes[shape].count += 1
	return shapes

func _ids(records: PackedFloat32Array) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for at in range(0, records.size(), PileView.STRIDE):
		ids.append(int(records[at + PileView.CUSTOM_X]))
	return ids

func _unique(ids: PackedInt32Array) -> int:
	var seen := {}
	for id in ids:
		seen[id] = 1
	return seen.size()

func _write(name: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(out_dir.path_join(name), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)
