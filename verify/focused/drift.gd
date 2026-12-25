extends SceneTree
const Drift = preload("res://game/buried/drift.gd")
const View = preload("res://game/buried/drift_view.gd")
const Paper = preload("res://game/buried/packed_pile_view.gd")
const CAMERAS := {
	"doorway": [Vector3(0, 1.64, 6), 0.0, -0.14],
	"front": [Vector3(0, 1.64, 3.6), 0.0, -0.32],
	"oblique": [Vector3(1.9, 1.64, 3.7), 0.5, -0.3],
	"incut": [Vector3(0, 1.64, 3), 0.0, -0.55],
	"wide": [Vector3(3.8, 1.64, 6.6), 0.66, -0.18],
}
var folder := ""
var removed := PackedInt32Array()

var failures: Array[String] = []
var checks := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		print("FAIL ", label)

func supported(d: Drift) -> bool:
	for a in d.cell_count():
		for b in d._links[a]:
			if abs(d.depth(a) - d.depth(b)) > d.limit_between(a, b):
				return false
	return true

func conserved(d: Drift, spent: PackedInt32Array) -> bool:
	var seen := PackedByteArray()
	seen.resize(d.initial_count)
	for id in spent:
		if d.is_live(id) or seen[id]:
			return false
		seen[id] = 1
	for cell in d.cell_count():
		for layer in d.depth(cell):
			var id := d.piece(cell, layer)
			if not d.is_live(id) or seen[id]:
				return false
			seen[id] = 1
	return not seen.has(0) and d.live_count + spent.size() == d.initial_count

func valid_records(d: Drift, records: PackedFloat32Array, low: bool) -> bool:
	var allowed := {}
	for shape in Paper.SHAPE_COUNT:
		for step in Paper.FLOOR_STEPS:
			var size := Paper.matched_half_size(shape, (step+0.5)/Paper.FLOOR_STEPS, Paper.PaperScale.FLOOR, low)
			allowed[Vector2i(shape, roundi(size*1e5))] = true
	var i := 0
	for cell in d.cell_count():
		for layer in d.depth(cell):
			var axis := Vector3(records[i], records[i+4], records[i+8])
			var key := Vector2i(int(records[i+13])/8, roundi(axis.length()*1e5))
			var pos := Vector2(records[i+3], records[i+11])
			if not allowed.has(key) or d.piece(cell, layer) != int(records[i+12]):
				return false
			var delta := (pos - d.column_center(cell)).abs()
			if maxf(delta.x, delta.y) >= d.pitch.x/2 or int(records[i+7]/d.pitch.y) != layer:
				return false
			i += 16
	return i == records.size()

func view_matches(v: View, d: Drift) -> bool:
	var records := d.records()
	var ids := v.visible_ids()
	if ids.size() != d.live_count or v.flying:
		return false
	for at in range(0, records.size(), 16):
		var id := int(records[at+12])
		if v._slot[id] < 0 or ids[v._slot[id]] != id or v._poses[id] != v._transform(records, at):
			return false
		var style := int(records[at+13])
		var encoded := Paper._encode_custom(id, style/8, style%8)
		if v._styles[id] != Color(encoded.x, encoded.y, records[at+14], records[at+15]):
			return false
	return true

func save_stage(d: Drift, stage: String) -> void:
	check(supported(d), stage + " stable slopes")
	check(conserved(d, removed), stage + " ownership")
	var resumed := Drift.new()
	check(resumed.setup(d.seed_value, d.pitch) and resumed.restore(d.spent_mask(), d.placements())
		and resumed.records() == d.records(), stage + " exact mask and slide restore")
	var base := folder.path_join("drift-" + stage)
	FileAccess.open(base + ".depths", FileAccess.WRITE).store_buffer(d.live_depths())
	FileAccess.open(base + "-removed.i32", FileAccess.WRITE).store_buffer(removed.to_byte_array())
	for preset in ["normal", "low"]:
		var data := d.records(preset == "low")
		check(valid_records(d, data, preset == "low"), stage + " FLOOR and support " + preset)
		FileAccess.open(base + "-" + preset + ".f32", FileAccess.WRITE).store_buffer(data.to_byte_array())

func probe_toe(d: Drift) -> bool:
	for cell in d.cell_count():
		if d.depth(cell) != 1:
			continue
		var center := d.column_center(cell)
		var eye := Vector3(center.x, 1.64, center.y)
		var id := d.piece(cell, 0)
		var ids := d.pull(eye, Vector3.DOWN)
		return ids.has(id) and not d.is_live(id) and not d.pull(eye, Vector3.DOWN).has(id)
	return false

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or OS.get_cmdline_user_args().size() not in [2, 3]:
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	folder = args[0].trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(folder)
	var d := Drift.new()
	if args.size() == 3 and args[2] != "--edge":
		quit(2)
		return
	if not d.setup(int(args[1]), Drift.EDGE_PITCH if args.size() == 3 else Drift.PITCH_15X):
		quit(1)
		return
	var meta := {"seed": d.seed_value, "cameras": {}, "pitches": {"drift": {
		"pieces": d.initial_count, "pitch_m": [d.pitch.x, d.pitch.y], "columns": [d.columns.x, d.columns.y],
		"origin": [d.origin.x, d.origin.z]}}}
	for name: String in CAMERAS:
		var pose: Array = CAMERAS[name]
		meta.cameras[name] = {"position": [pose[0].x,pose[0].y,pose[0].z], "yaw": pose[1], "pitch": pose[2], "fov_v": 77}
	var scenario := RenderingServer.scenario_create()
	var view := View.new()
	view.setup(d, scenario)
	var again := Drift.new()
	check(again.setup(d.seed_value, d.pitch) and again.records() == d.records(), "same seed")
	check(not d.can_walk_axis(Vector2(0,5),Vector2(0,-1),0.28), "blocked before")
	check(d.pull(Vector3(0,1.64,5), Vector3.BACK).is_empty(), "aim away")
	var peak := 0
	for n in d.live_depths():
		peak = maxi(peak, n)
	meta.peak_m = peak*d.pitch.y
	check(meta.peak_m > 1.64, "above eye")
	check(view_matches(view, d), "initial draw")
	save_stage(d, "before")
	var z := 5.0
	var partial := false
	for tick in 500:
		var eye := Vector3(0, 1.64, z)
		var dir := Vector3(0.14 * sin(tick*0.25), -1.64, -0.62)
		var ids := d.pull(eye, dir)
		check(ids == again.pull(eye, dir) and again.live_depths() == d.live_depths(), "repeat tick %d" % tick)
		view.apply_pull(ids)
		var nozzle := eye + Vector3(0.3,-0.6,-0.9)
		view.animate(0.05, nozzle)
		check(view.count == d.live_count + view.flying, "flight accounting %d" % tick)
		if removed.is_empty() and not ids.is_empty():
			var id := ids[0]
			var start: Transform3D = view._motion[id][0]
			check(view._poses[id].origin != start.origin and view.flying == ids.size(), "pieces moving")
		removed.append_array(ids)
		if d.can_walk_axis(Vector2(0,z), Vector2(0,z-0.045),0.28):
			z -= 0.045

		if z < 2.65 and not partial:
			meta.partial_tick = tick
			meta.partial_removed = removed.size()
			save_stage(d, "partial")
			partial = true
		if z < -0.25:
			break
	save_stage(d, "after")
	view.animate(1, Vector3.ZERO)
	check(view_matches(view, d), "settled draw matches export")
	view.release()
	RenderingServer.free_rid(scenario)
	check(again.records() == d.records() and d.slides > 0, "replayed slides")
	check(partial and z < 0 and d.can_walk_axis(Vector2(0,5), Vector2(0,-1), 0.28), "swept walkable strip")
	check(not d.can_walk_axis(Vector2(-0.8,5), Vector2(-0.8,-1), 0.28), "shoulder still blocks")
	var mask_only := Drift.new()
	check(mask_only.setup(d.seed_value, d.pitch) and mask_only.restore(d.spent_mask()) and conserved(mask_only, removed)
		and supported(mask_only), "mask alone restores ownership and stability")
	check(probe_toe(mask_only), "individual toe pickup and no repeat credit")
	var probe := Drift.new()
	check(probe.setup(d.seed_value, d.pitch) and not probe.restore(PackedByteArray())
		and not probe.restore(d.spent_mask(), PackedInt32Array([0, -1])), "invalid restores rejected")
	var left := probe.pull(Vector3(0, 1.64, 4), Vector3(-0.9, -1.2, -1.9))
	var right := probe.pull(Vector3(0, 1.64, 4), Vector3(0.9, -1.2, -1.9))
	check(not left.is_empty() and not right.is_empty() and probe.address(left[0]).x < probe.address(right[0]).x,
		"aim chooses different shoulders")
	meta.removed = removed.size()
	meta.slides = d.slides
	meta.live = d.live_count
	meta.checks = checks
	meta.failures = failures
	meta.status = "pass" if failures.is_empty() else "fail"
	print("DRIFT ", meta.status, " checks ", checks, " removed ", removed.size(), " slides ", d.slides)
	FileAccess.open(folder.path_join("pilot.json"), FileAccess.WRITE).store_string(JSON.stringify(meta, "  "))
	quit(0 if failures.is_empty() else 1)
