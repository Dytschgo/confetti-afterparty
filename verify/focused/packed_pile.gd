extends SceneTree
## Silent proof for the one-to-one packed pile. Run headless with Dummy audio:
## godot --headless --audio-driver Dummy --path . --script res://verify/focused/packed_pile.gd

const Pile = preload("res://game/buried/packed_pile.gd")
const PileView = preload("res://game/buried/packed_pile_view.gd")
const Route = preload("res://verify/focused/packed_pile_route.gd")

const SEED := 4819
const EYE := 1.64
const RADIUS := 0.28

var failures := 0
var checks := 0
var report := {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy", "headless display and dummy audio")
	var scenario := RenderingServer.scenario_create()
	_custom_data_checks()
	_recipe_checks()
	for count in [50000, 100000]:
		report[str(count)] = _workload(count, scenario)
	RenderingServer.free_rid(scenario)
	report["checks"] = checks
	report["failures"] = failures
	report["status"] = "pass" if failures == 0 else "fail"
	print(JSON.stringify(report))
	quit(0 if failures == 0 else 1)

func _custom_data_checks() -> void:
	var max_id := Pile.GRID.x * Pile.GRID.y * Pile.MAX_LAYERS - 1
	var boundary_ids := [0, 1, 2047, 2048, 2049, 4095, 4096, 65504, 65505, 65519, 65520,
		65535, 65536, max_id]
	var half := PackedByteArray([0, 0, 0, 0])
	var record := PackedFloat32Array()
	record.resize(16)
	var shader_exact := true
	var audit_exact := true
	for id: int in boundary_ids:
		for shape in 6:
			for color in 7:
				var custom := PileView._encode_custom(id, shape, color)
				half.encode_half(0, custom.x)
				half.encode_half(2, custom.y)
				var low := half.decode_half(0)
				var upper := int(half.decode_half(2)) + 2048
				# Mirror the shader's integer decode after a real binary16 conversion.
				var high_id := upper / 42
				var style := upper - high_id * 42
				var decoded_shape := style / 7
				shader_exact = shader_exact and high_id * 4096 + int(low) + 2048 == id \
					and decoded_shape == shape and style - decoded_shape * 7 == color
				record[12] = low
				record[13] = half.decode_half(2)
				PileView.decode_upload_records(record)
				audit_exact = audit_exact and record[12] == id and record[13] == shape * 8 + color
	_check(shader_exact, "binary16 shader decode preserves ID and style at all packing boundaries")
	_check(audit_exact, "logical audit records retain the full ID and shape * 8 + palette")

func _recipe_checks() -> void:
	var first := Pile.new()
	var second := Pile.new()
	_check(first.setup(SEED, 100000) and second.setup(SEED, 100000), "100k recipe builds")
	_check(first.initial_depths() == second.initial_depths() and first.initial_count == 100000, "same seed and count rebuild identical columns")
	var other := Pile.new()
	_check(other.setup(212, 100000) and other.initial_depths() != first.initial_depths() and other.initial_count == 100000,
		"another seed builds a different exact-count pile")
	_check(not Pile.new().setup(SEED, 100000, 999), "unknown recipe version is refused")
	for waypoint in Pile.SERVICE_WAYPOINTS:
		_check(first.can_stand_at(waypoint, RADIUS), "service waypoint %s is clear" % waypoint)
	_check(first.can_walk_axis(Vector2(0.0, 7.9), Vector2(0.0, 6.6), RADIUS)
		and first.can_walk_axis(Vector2(0.0, 6.6), Vector2(-7.05, 6.6), RADIUS)
		and first.can_walk_axis(Vector2(0.0, 6.6), Vector2(4.0, 6.6), RADIUS), "entry corridor reaches the station apron")
	var reserved_clear := true
	for cell in first.cell_count():
		if first.depth(cell) == 0:
			continue
		var corner := first.cell_corner(cell)
		var center := Vector2(corner.x, corner.z) + Vector2.ONE * Pile.CELL_SIZE * 0.5
		if not Pile.in_footprint(center):
			reserved_clear = false
	_check(reserved_clear, "no paper on the stage apron, booths, fan, remote or entry corridor")

func _workload(count: int, scenario: RID) -> Dictionary:
	var result := {}
	var pile := Pile.new()
	_check(pile.setup(SEED, count), "%d recipe builds" % count)
	result.terrain = Route.terrain(pile)
	# The 100k room is the target density. The 50k room spends half the pieces on the same floor.
	var lowest_crest := 2.4 if count >= 100000 else 2.2
	_check(result.terrain.crest_m >= lowest_crest and result.terrain.crest_m <= 2.6,
		"%d crest is %.1f–2.6 m" % [count, lowest_crest])
	_check(count < 100000 or result.terrain.scoring_above_eye_cells * 3 >= result.terrain.scoring_cells,
		"%d at least a third of the scoring floor starts above eye height" % count)
	_audit_model(pile, "%d initial" % count)

	var shell := PileView.new()
	shell.keep_uploads = true
	shell.setup(pile, scenario, PileView.Layout.SHELL)
	var dense := PileView.new()
	dense.keep_uploads = true
	dense.setup(pile, scenario, PileView.Layout.ALL_LIVE)
	var low := PileView.new()
	low.keep_uploads = true
	low.setup(pile, scenario, PileView.Layout.SHELL, true)
	result.initial = _audit_views(pile, shell, dense, low, "%d initial" % count)

	# Offering the same hit twice yields one ID. A partial ledger acceptance removes only accepted IDs.
	var probe := pile.aim(Vector3(0.0, EYE, 7.0), Vector3(0.0, -0.35, -1.0), 3.8)
	_check(probe.id >= 0 and pile.exposed_ids([probe, probe], 6).size() == 1, "%d duplicate hits offer one ID" % count)
	var refused := pile.take_hits([probe], 6, func(_ids: PackedInt32Array) -> PackedInt32Array: return PackedInt32Array())
	_check(refused.is_empty() and pile.is_live(probe.id), "%d a refused commit leaves the piece live" % count)

	var open_before := _open_ids(pile)
	var route := Route.cut_strip(pile, shell, 6)
	dense.flush()
	low.flush()
	result.cut = Route.summary(route)
	# Standing in the cut, a +30 degree side aim strips the channel wall above eye height.
	var up := pile.aim(Vector3(0.0, EYE, 3.4), Vector3(1.0, tan(deg_to_rad(30.0)), 0.0), 3.8)
	_check(up.id >= 0 and up.normal == Vector3i(-1, 0, 0) and up.position.y > EYE,
		"%d +30 degree side aim inside the cut reaches the wall above eye height" % count)
	_check(route.cleared, "%d 1 × 3 m strip cuts to bare floor" % count)
	_check(route.taken_unique == route.taken and route.taken == count - pile.live_count, "%d every pickup took a distinct live ID" % count)
	var stale := pile.take_hits([probe], 6)
	_check(stale.is_empty() or not route.ids.has(stale[0]), "%d a stale hit never pays twice" % count)
	_audit_model(pile, "%d after cut" % count)
	result.after_cut = _audit_views(pile, shell, dense, low, "%d after cut" % count)
	# Every piece the cut opened to the air is now drawn.
	var revealed := 0
	var uploaded := {}
	for id in shell.uploaded_ids():
		uploaded[id] = true
	var missing := 0
	for id: int in _open_ids(pile):
		if not open_before.has(id):
			revealed += 1
			if not uploaded.has(id):
				missing += 1
	result.revealed_after_cut = revealed
	_check(revealed > 0 and missing == 0, "%d all %d pieces revealed by the cut are instanced" % [count, revealed])

	# Reload from the spent mask alone.
	var reloaded := Pile.new()
	_check(reloaded.setup(SEED, count) and reloaded.restore(pile.spent_mask()), "%d spent mask restores" % count)
	_check(reloaded.live_depths() == pile.live_depths() and reloaded.live_count == pile.live_count, "%d reload rebuilds the same settled columns" % count)
	var same_slots := true
	for cell in pile.cell_count():
		for layer in pile.depth(cell):
			if reloaded.id_at(cell, layer) != pile.id_at(cell, layer):
				same_slots = false
	_check(same_slots, "%d reload puts every live ID in the same slot" % count)
	var reloaded_view := PileView.new()
	reloaded_view.keep_uploads = true
	reloaded_view.setup(reloaded, scenario, PileView.Layout.SHELL)
	var a := shell.uploaded_ids()
	var b := reloaded_view.uploaded_ids()
	a.sort()
	b.sort()
	_check(a == b, "%d reload draws exactly the same pieces" % count)
	result.spent_mask_bytes = pile.spent_mask().size()
	for view in [shell, dense, low, reloaded_view]:
		view.free()
	return result

func _audit_model(pile: Pile, label: String) -> void:
	var seen := {}
	var ok := true
	var live := 0
	for cell in pile.cell_count():
		var previous := -1
		for layer in pile.depth(cell):
			var id := pile.id_at(cell, layer)
			# Settled IDs stay in their own column, in recipe order, with no gaps beneath them.
			if not pile.is_live(id) or seen.has(id) or id <= previous or pile.cell_of(id) != cell or pile.layer_of(id) != layer:
				ok = false
			seen[id] = true
			previous = id
			live += 1
	_check(ok and live == pile.live_count, "%s: %d live IDs are unique, supported and addressable" % [label, live])

func _audit_views(pile: Pile, shell: PileView, dense: PileView, low: PileView, label: String) -> Dictionary:
	var shell_ids := shell.uploaded_ids()
	var dense_ids := dense.uploaded_ids()
	var low_ids := low.uploaded_ids()
	var unique := {}
	var dead := 0
	for id in shell_ids:
		unique[id] = true
		dead += int(not pile.is_live(id))
	_check(unique.size() == shell_ids.size() and dead == 0, "%s: shell instances %d distinct live IDs" % [label, shell_ids.size()])
	_check(dense_ids.size() == pile.live_count, "%s: dense layout instances all %d live IDs" % [label, pile.live_count])
	var sorted_shell := shell_ids.duplicate()
	var sorted_low := low_ids.duplicate()
	sorted_shell.sort()
	sorted_low.sort()
	_check(sorted_shell == sorted_low, "%s: Low draws the same pieces as Normal" % label)
	var open := _open_ids(pile)
	var missing := 0
	for id: int in open:
		if not unique.has(id):
			missing += 1
	_check(missing == 0, "%s: every one of %d open pieces is instanced" % [label, open.size()])
	# Every record sits at its piece's current settled layer.
	var misplaced := 0
	for chunk in shell.chunk_count():
		for slot in shell.uploaded_count(chunk):
			var record := shell.uploaded_record(chunk, slot)
			var id := int(record[12])
			var layer := pile.layer_of(id)
			var floor_y := layer * Pile.LAYER_HEIGHT
			if record[7] < floor_y - 0.0001 or record[7] > floor_y + Pile.LAYER_HEIGHT + 0.0001 \
					or int(record[15]) != pile.depth(pile.cell_of(id)) - 1 - layer:
				misplaced += 1
	_check(misplaced == 0, "%s: every drawn piece sits in its settled slot" % label)
	return {"live": pile.live_count, "shell_instanced": shell_ids.size(), "dense_instanced": dense_ids.size(),
		"open": open.size(), "enclosed_not_drawn": pile.live_count - shell_ids.size()}

func _open_ids(pile: Pile) -> Dictionary:
	var open := {}
	for cell in pile.cell_count():
		for layer in pile.depth(cell):
			if pile.open_slot(cell, layer):
				open[pile.id_at(cell, layer)] = true
	return open

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL %s" % label)
