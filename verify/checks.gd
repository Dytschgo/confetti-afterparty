extends SceneTree

const Ledger = preload("res://game/ledger.gd")
const Field = preload("res://game/paper_field.gd")
const STRESS_PAPERS := 50_000

var failures := 0

func check(condition: bool, detail: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", detail)

func check_field_index(field: Field, expected_count: int) -> void:
	check(field.points.size() == expected_count and field.left == expected_count
		and field.heights.size() == expected_count, "every piece has position and height at count %d" % expected_count)
	var seen := PackedByteArray()
	seen.resize(expected_count)
	var index_valid := true
	for cell: Vector2i in field.bins:
		for id: int in field.bins[cell]:
			if id < 0 or id >= expected_count or seen[id] or field.key(field.points[id]) != cell:
				index_valid = false
				continue
			seen[id] = 1
	check(index_valid and seen.count(1) == expected_count, "spatial index lists each ID once at count %d" % expected_count)
	var outside_room := 0
	for point: Vector2 in field.points:
		if not point.is_finite() or absf(point.x) >= 12.5 or absf(point.y) >= 11.0:
			outside_room += 1
	check(outside_room == 0, "count %d fits the same 25 by 22 meter dance floor" % expected_count)

func check_layered_pickup(work: String) -> void:
	var room := Field.new()
	room.setup(1, 4819)
	check_field_index(room, Field.DANCE)
	var work_dir := work.path_join("layered-pile")
	var game := Ledger.new()
	game.setup(4819, work_dir, STRESS_PAPERS)
	game.room = 1
	game.cash = Ledger.FIRST_TOOL_COST
	check(game.buy("vacuum"), "prepare a vacuum to sweep a layered pile")
	var field: Field = game.fields[1]
	check_field_index(field, STRESS_PAPERS)
	var top := 0
	var valid_heights := true
	for id in field.heights.size():
		if not is_finite(field.heights[id]) or field.heights[id] < 0.0:
			valid_heights = false
		if id < field.remote_begin and field.heights[id] > field.heights[top]:
			top = id
	check(valid_heights and field.heights[top] > 0.35, "dense layout builds drifts well above the floor")
	var aim := field.points[top]
	check(is_equal_approx(field.surface_height(aim), field.heights[top]), "aim sees the visible surface of the drift")
	var overlapping := field.nearby(aim, 0.10, STRESS_PAPERS, true)
	var lowest := field.heights[top]
	for id in overlapping:
		lowest = minf(lowest, field.heights[id])
	check(overlapping.size() >= 3 and field.heights[top] - lowest > 0.08,
		"paper overlaps at several distinct heights within one patch")
	var swept := {}
	var last_height := INF
	var ordered := true
	var picked_each_pass := true
	for _pass_index in 4:
		var ids := game.take(aim)
		picked_each_pass = picked_each_pass and not ids.is_empty()
		for id in ids:
			ordered = ordered and not swept.has(id) and field.heights[id] <= last_height + 0.00001
			swept[id] = true
			last_height = field.heights[id]
	check(picked_each_pass and swept.has(top) and ordered,
		"repeated vacuum passes peel the same footprint from the top down")
	check(field.surface_height(aim) < field.heights[top], "sweeping lowers the visible surface")
	check(game.bag == swept.size() and game.pending == swept.size() * game.piece_value()
		and field.left == STRESS_PAPERS - swept.size(), "every swept layer pays once and reduces the paper count")
	check(game.save_game(), "save a partly swept drift")
	var reopened := Ledger.new()
	reopened.setup(7, work_dir, STRESS_PAPERS)
	var restored: Field = reopened.fields[1]
	check(restored.alive == field.alive and restored.points == field.points and restored.heights == field.heights
		and reopened.pending == game.pending and reopened.bag == game.bag,
		"reopen restores the same partly swept layers, IDs, and bag value")
	check(is_equal_approx(restored.surface_height(aim), field.surface_height(aim)), "reopen restores the visible surface")
	var next := game.take(aim)
	check(not next.is_empty() and reopened.take(aim) == next, "sweeping resumes on the same layer after reopen")

func _initialize() -> void:
	var work := ""
	var negative := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save-dir="):
			work = arg.trim_prefix("--save-dir=")
		negative = negative or arg == "--negative"
	if work.is_empty():
		printerr("Pass a fresh --save-dir")
		quit(2)
		return
	var game := Ledger.new()
	game.setup(4819, work)
	check(game.revision == 0, "isolated save must be empty")
	check(not game.gate_open(), "new lobby gate locked")
	check(not game.buy("vacuum"), "cannot purchase without cash")
	check(game.upgrade_rows()[1].locked_by_tool and not game.upgrade_rows()[1].available, "shop identifies the tool prerequisite")
	var field = game.fields[0]
	var ids := PackedInt32Array([1, 2, 1, 3])
	check(field.remove(ids, 8).size() == 3, "overlapping IDs are counted once")
	check(field.remove(ids, 8).is_empty(), "repeated identifiers remain spent")
	for id in range(4, 180):
		if game.bag == game.capacity():
			break
		if field.alive[id]:
			game.take(field.points[id])
	check(game.bag == 18 and game.pending == 18 and field.left == 499, "hand limit, capacity and accrued value")
	check(game.take(field.points[450]).is_empty(), "overflow blocked")
	check(game.settings.vsync,"new profiles default to synchronized display")
	game.settings.erase("vsync")
	check(game.save_game(), "pre-unload snapshot")
	var legacy := Ledger.new()
	check(legacy.setup(7,work) and legacy.settings.vsync and legacy.bag==18, "pre-VSync checkpoint retains progress and default")
	game.settings.vsync = false
	check(game.begin_unload(), "begin unpaid unload")
	check(game.step_unload(0.8, true) == 0, "partial unload is unsettled")
	check(game.step_unload(0.1, false) == 0 and game.bag == 18 and game.cash == 0, "leaving station cancels unload")
	check(game.begin_unload(), "restart unload")
	game.step_unload(0.9, true)
	check(game.save_game(), "snapshot while unload pending")
	var reopened := Ledger.new()
	reopened.setup(7, work)
	check(not reopened.settings.vsync,"VSync off survives a checkpoint")
	check(reopened.bag == 18 and reopened.pending == 18 and reopened.cash == 0 and reopened.unload_elapsed < 0.0, "reopen during unload preserves paper and credit")
	check(reopened.fields[0].left == field.left and reopened.seed_value == 4819, "reopen restores layout and exact IDs")
	check(reopened.begin_unload() and reopened.step_unload(3.0, true) == 18, "finish unload by injected clock")
	if negative:
		reopened.cash += 18
	check(reopened.cash == 18 and reopened.pending == 0 and reopened.bag == 0, "exact-once payout")
	check(reopened.save_game(), "post-unload snapshot")
	var post := Ledger.new()
	post.setup(4819, work)
	check(post.cash == 18 and post.bag == 0 and not post.begin_unload(), "restart after paid unload cannot double-pay")
	if negative:
		quit(1 if failures else 0)
		return
	var expected_revision := post.revision
	post.cash += 100
	post.save_game()
	var broken := FileAccess.open(work.path_join("shift-%d.save" % (post.revision % 2)), FileAccess.WRITE)
	broken.store_string("torn checkpoint")
	broken.close()
	var recovered := Ledger.new()
	recovered.setup(4819, work)
	check(recovered.revision == expected_revision and recovered.cash == 18, "recover previous complete slot")
	var unwritable := work.path_join("shift-%d.save.writing" % ((expected_revision + 1) % 2))
	check(DirAccess.make_dir_absolute(unwritable) == OK, "prepare unreachable staging destination")
	recovered.cash += 11
	check(not recovered.save_game() and recovered.revision == expected_revision, "failed temporary write keeps latest revision")
	DirAccess.remove_absolute(unwritable)
	check(recovered.save_game(), "failed checkpoint can be retried")
	recovered.cash = 800
	check(recovered.buy("vacuum") and recovered.cash == 800 - Ledger.FIRST_TOOL_COST, "buy tool deducts price")
	check(not recovered.upgrade_rows()[1].locked_by_tool, "equipment purchase opens the stat cards")
	var prior_width := recovered.radius()
	check(recovered.buy("width") and recovered.radius() > prior_width, "width changes real collection radius")
	var prior_capacity := recovered.capacity()
	check(recovered.buy("capacity") and recovered.capacity() > prior_capacity, "capacity changes actual limit")
	check(recovered.buy("unload") and not recovered.buy("unknown"), "unload upgrade and invalid ID")
	var lobby = recovered.fields[0]
	lobby.remove(range(0, recovered.gate_target() - 1), recovered.gate_target() - 1)
	check(not recovered.gate_open(), "gate rejects one piece below threshold")
	for id in lobby.points.size():
		if lobby.alive[id] == 1:
			lobby.remove(PackedInt32Array([id]), 1)
			break
	check(recovered.gate_open(), "gate opens at target")
	lobby.remove(range(lobby.points.size()), lobby.points.size())
	check(recovered.reward_clear() == 150 and recovered.reward_clear() == 0, "full-clear reward paid once")
	recovered.relic = true
	recovered.remote = true
	check(recovered.fan_on() and not recovered.fan_on(), "fan transitions once")
	recovered.save_game()
	var restored := Ledger.new()
	restored.setup(4819, work)
	check(restored.relic and restored.remote and restored.fan and restored.reward_clear() == 0, "relic, fan, and one-time reward persist")
	var dance = restored.fields[1]
	check(dance.points[dance.pile_begin].distance_to(Field.FAN_PILE) > 5.0, "reopened fan keeps lane geometry")
	dance.remove(range(dance.points.size()), dance.points.size())
	restored.room = 1
	check(restored.reward_clear() == 350 and restored.reward_clear() == 0, "dance-floor full-clear reward paid once")
	var overlap := Ledger.new()
	overlap.setup(4819, "")
	overlap.cash = 500
	check(overlap.buy("vacuum") and overlap.buy("width"), "prepare overlapping tool sweeps")
	var overlap_floor = overlap.fields[0]
	var center: Vector2 = overlap_floor.points[0]
	var seen := {}
	for center_offset in [Vector2.ZERO, Vector2(0.12, 0.06), Vector2(-0.07, 0.19)]:
		for picked in overlap.take(center + center_offset):
			check(not seen.has(picked), "overlapping vacuum arcs cannot collect an ID twice")
			seen[picked] = true
	check(seen.size() > 6 and overlap.pending == seen.size(), "overlap exercises multiple sweeps at exact cents per piece")
	for seed_value in range(10):
		var seeded := Field.new()
		seeded.setup(1, seed_value)
		var original: PackedByteArray = seeded.alive.duplicate()
		var peak := 0.0
		for id in range(seeded.pile_begin, seeded.points.size()):
			peak = maxf(peak, seeded.heights[id])
		check(peak > 0.12, "fan starts with a visible drift for seed %d" % seed_value)
		seeded.move_pile()
		check(seeded.alive == original and seeded.live_pile == Field.PILE, "fan conserves all IDs for seed %d" % seed_value)
		var lane_peak := 0.0
		for id in range(seeded.pile_begin, seeded.points.size()):
			var p: Vector2 = seeded.points[id]
			lane_peak = maxf(lane_peak, seeded.heights[id])
			check(absf(p.x) < 1.2 and p.y > -7.8 and p.y < 2.7, "moved piece stays in marked lane")
		check(lane_peak < 0.03, "fan deposits a thin layer in the lane for seed %d" % seed_value)
	check_layered_pickup(work)
	print("Deterministic checks complete. Failures: ", failures)
	quit(0 if failures == 0 else 1)

