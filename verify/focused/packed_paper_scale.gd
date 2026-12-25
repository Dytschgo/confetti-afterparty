extends SceneTree
## Silent proof and offline export for the opt-in packed paper size profiles.
## godot --headless --audio-driver Dummy --path . --script res://verify/focused/packed_paper_scale.gd -- [<out-dir>]
## Without an out-dir it only runs the checks. The full export is about 110 MB.
##
## Builds the same piles with PaperScale LEGACY, BANK and FLOOR in Normal and Low and checks that
## only the drawn size changes: the uploaded IDs, positions, shapes, palette entries, folds, cover and
## pickup flight origins are identical. Writes logical instance records, the live column depths and
## camera poses for scripts/packed_paper_scale_audit.py. Draws nothing.

const Pile = preload("res://game/buried/packed_pile.gd")
const PileView = preload("res://game/buried/packed_pile_view.gd")
const Chokepoint = preload("res://game/buried/packed_chokepoint.gd")

const SEED := 4819
const FOV := 77.0
const PROFILES := {"legacy": PileView.PaperScale.LEGACY, "bank": PileView.PaperScale.BANK, "floor": PileView.PaperScale.FLOOR}
# Position, yaw, pitch. Doorway, close-up and cut match packed_pile_bench.gd. Overview matches the
# packed chokepoint benchmark's look_at from (0, 2.6, 6.4) to (0, 0.2, 2.9). Strip is a standing
# view of the recipe 4 barrier from the station side of the runway.
const CAMERAS := {
	"doorway": [Vector3(0.0, 1.64, 7.9), 0.0, -0.08],
	"closeup": [Vector3(-2.6, 1.64, 5.85), 0.35, -0.22],
	"cut": [Vector3(0.0, 1.64, 6.0), 0.0, -0.18],
	"overview": [Vector3(0.0, 2.6, 6.4), 0.0, -0.6012],
	"strip": [Vector3(0.0, 1.64, 4.6), 0.0, -0.62],
	"campaign-cut": [Vector3(3.0, 1.64, 6.4), 0.0, -0.2],
}
# The 1 × 3 m cut beside the runway from verify/focused/packed_campaign.gd.
const CAMPAIGN_CUT := Rect2i(60, 54, 4, 12)

var failures := 0
var checks := 0
var out_dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy", "headless display and dummy audio")
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if not args.is_empty() else ""
	if not out_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(out_dir)
	# The headless shader parser rejects a broken shader with zero uniforms.
	var uniforms: Array = PileView.PAPER_SHADER.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name)
	_check(uniforms.has("floor_silhouettes") and uniforms.has("palette"), "the packed paper shader compiles with its floor silhouettes")
	var scenario := RenderingServer.scenario_create()
	var report := {"seed": SEED, "cameras": {}, "scenes": {}, "grid": {"x": Pile.GRID.x, "z": Pile.GRID.y,
		"cell": Pile.CELL_SIZE, "layer": Pile.LAYER_HEIGHT, "origin": [Pile.ROOM_ORIGIN.x, Pile.ROOM_ORIGIN.z]}}
	for name: String in CAMERAS:
		var pose: Array = CAMERAS[name]
		report.cameras[name] = {"position": [pose[0].x, pose[0].y, pose[0].z], "yaw": pose[1], "pitch": pose[2], "fov_v": FOV}

	var r4 := Chokepoint.new()
	_check(r4.setup_experiment(SEED), "recipe 4 builds")
	report.scenes["r4-before"] = _scene(r4, "r4-before", scenario)
	r4.settle()
	report.scenes["r4-settled"] = _scene(r4, "r4-settled", scenario)
	var r2 := Pile.new()
	_check(r2.setup(SEED, 50000, Pile.CAMPAIGN_RECIPE_VERSION), "recipe 2 builds")
	report.scenes["r2-50k"] = _scene(r2, "r2-50k", scenario)
	_cut(r2, CAMPAIGN_CUT)
	_check(r2.live_count < 50000, "the campaign cut removes real IDs (%d left)" % r2.live_count)
	report.scenes["r2-50k-cut"] = _scene(r2, "r2-50k-cut", scenario)
	RenderingServer.free_rid(scenario)

	report["checks"] = checks
	report["failures"] = failures
	report["status"] = "pass" if failures == 0 else "fail"
	if not out_dir.is_empty():
		var file := FileAccess.open(out_dir.path_join("scale.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	print("PACKED_PAPER_SCALE %s checks=%d failures=%d" % [report.status, checks, failures])
	quit(0 if failures == 0 else 1)

func _scene(pile: Pile, label: String, scenario: RID) -> Dictionary:
	if not out_dir.is_empty():
		var depths := FileAccess.open(out_dir.path_join(label + ".depths"), FileAccess.WRITE)
		depths.store_buffer(pile.live_depths())
		depths.close()
	var result := {"live": pile.live_count, "profiles": {}}
	var reference := {}
	for preset in ["normal", "low"]:
		for profile: String in PROFILES:
			var view := PileView.new()
			view.keep_uploads = true
			view.paper_scale = PROFILES[profile]
			view.setup(pile, scenario, PileView.Layout.ALL_LIVE, preset == "low")
			var records := view.uploaded_records()
			var name := "%s-%s-%s" % [label, profile, preset]
			if not out_dir.is_empty():
				var file := FileAccess.open(out_dir.path_join(name + ".f32"), FileAccess.WRITE)
				file.store_buffer(records.to_byte_array())
				file.close()
			var by_id := _index(records)
			_check(by_id.size() == pile.live_count and records.size() == pile.live_count * PileView.STRIDE,
				"%s uploads exactly the live set" % name)
			if profile == "legacy" and preset == "normal":
				reference = {"records": records, "by_id": by_id}
			else:
				_compare(name, records, by_id, reference)
			_check_flight(name, view, pile, records, by_id)
			result.profiles["%s-%s" % [profile, preset]] = _sizes(records)
			view.free()
	return result

## Takes every piece in `rect` from the top down through the pile's own validated pickup.
func _cut(pile: Pile, rect: Rect2i) -> void:
	for z in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := pile.cell_index(Vector2i(x, z))
			while pile.depth(cell) > 0:
				var hit := Pile.Hit.new()
				hit.cell = cell
				hit.layer = pile.depth(cell) - 1
				hit.id = pile.id_at(cell, hit.layer)
				hit.normal = Vector3i.UP
				if pile.take_hits([hit], 1).size() != 1:
					return

func _index(records: PackedFloat32Array) -> Dictionary:
	var by_id := {}
	for at in range(0, records.size(), PileView.STRIDE):
		by_id[int(records[at + PileView.CUSTOM_X])] = at
	return by_id

## Every record keeps the reference ID, style, position, fold, cover and orientation. Only scale differs.
func _compare(name: String, records: PackedFloat32Array, by_id: Dictionary, reference: Dictionary) -> void:
	var ref: PackedFloat32Array = reference.records
	var mismatched := 0
	if by_id.size() != reference.by_id.size():
		mismatched = absi(by_id.size() - reference.by_id.size())
	for id: int in by_id:
		var at: int = by_id[id]
		if not reference.by_id.has(id):
			mismatched += 1
			continue
		var base: int = reference.by_id[id]
		var same := true
		for offset in [3, 7, 11, 12, 13, 14, 15]:
			same = same and is_equal_approx(records[at + offset], ref[base + offset])
		var scale := Vector3(records[at], records[at + 4], records[at + 8]).length()
		var ref_scale := Vector3(ref[base], ref[base + 4], ref[base + 8]).length()
		for column in 3:
			var a := Vector3(records[at + column], records[at + 4 + column], records[at + 8 + column]) / scale
			var b := Vector3(ref[base + column], ref[base + 4 + column], ref[base + 8 + column]) / ref_scale
			same = same and a.is_equal_approx(b)
		if not same:
			mismatched += 1
	_check(mismatched == 0, "%s keeps every ID, style, position, fold, cover and orientation (%d differ)" % [name, mismatched])

## A pickup flight starts from the drawn pose, so the airborne piece is the size of the resting one.
func _check_flight(name: String, view: PileView, pile: Pile, records: PackedFloat32Array, by_id: Dictionary) -> void:
	var tested := 0
	var matched := 0
	for cell in pile.cell_count():
		var layers := pile.depth(cell)
		if layers == 0:
			continue
		var hit := Pile.Hit.new()
		hit.id = pile.id_at(cell, layers - 1)
		hit.cell = cell
		hit.layer = layers - 1
		var art: Dictionary = view.flight_art(hit)
		var at: int = by_id[hit.id]
		var drawn := Basis(Vector3(records[at], records[at + 4], records[at + 8]),
			Vector3(records[at + 1], records[at + 5], records[at + 9]), Vector3(records[at + 2], records[at + 6], records[at + 10]))
		var origin := Vector3(records[at + 3], records[at + 7], records[at + 11])
		tested += 1
		if art.basis.is_equal_approx(drawn) and art.origin.is_equal_approx(origin):
			matched += 1
		if tested == 200:
			break
	_check(tested == 200 and matched == tested, "%s top-piece flights start at the drawn size and pose (%d/%d)" % [name, matched, tested])

## Half the floor quad (or the legacy radius) per shape, in millimetres.
func _sizes(records: PackedFloat32Array) -> Dictionary:
	var lows := PackedFloat32Array([INF, INF, INF, INF, INF, INF])
	var highs := PackedFloat32Array([0, 0, 0, 0, 0, 0])
	var counts := PackedInt32Array([0, 0, 0, 0, 0, 0])
	for at in range(0, records.size(), PileView.STRIDE):
		var shape := int(records[at + PileView.CUSTOM_Y]) / 8
		var half := Vector3(records[at], records[at + 4], records[at + 8]).length() * 1000.0
		lows[shape] = minf(lows[shape], half)
		highs[shape] = maxf(highs[shape], half)
		counts[shape] += 1
	var shapes := {}
	for shape in 6:
		shapes[str(shape)] = {"half_min_mm": snappedf(lows[shape], 0.01), "half_max_mm": snappedf(highs[shape], 0.01), "count": counts[shape]}
	return shapes

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)
