extends SceneTree
## Focused case `piles`: layered confetti on a fixed floor.
##   - playable (1,380) and stress (50,000) layouts stay inside the same 25 x 22 m dance floor
##     with a consistent spatial index and surface cache
##   - vacuum passes peel only the top layers under the nozzle, and leave the rest of the room alone
##   - a hand pick removes one exposed piece
##   - a partly swept drift (playable and 50k) saves and reopens to the same layers and surface
##
## godot --headless --path . --script res://verify/focused/piles.gd -- --save-dir=<new dir>

const Fixture = preload("res://verify/focused/fixture.gd")
const Ledger = preload("res://game/ledger.gd")
const Field = preload("res://game/paper_field.gd")
const STRESS := 50_000

var t: Fixture

func _initialize() -> void:
	t = Fixture.new("piles")
	check_fixed_floor(0)
	check_fixed_floor(STRESS)
	var playable := t.work_dir("playable")
	var stress := t.work_dir("stress")
	if not playable.is_empty():
		check_local_peel(playable, 0)
	if not stress.is_empty():
		check_local_peel(stress, STRESS)
	check_hand_pick()
	t.finish(self)

func check_fixed_floor(count: int) -> void:
	var started := Time.get_ticks_msec()
	var field := Field.new()
	field.setup(1, 4819, count)
	var label := "%d pieces" % field.points.size()
	print("  built %s in %d ms" % [label, Time.get_ticks_msec() - started])
	var outside := 0
	var bad_height := 0
	for id in field.points.size():
		var point := field.points[id]
		if not point.is_finite() or absf(point.x) >= 12.5 or absf(point.y) >= 11.0:
			outside += 1
		var h := field.heights[id]
		if not is_finite(h) or h < 0.0 or h > Field.MAX_STACK_HEIGHT + 0.0001:
			bad_height += 1
	t.check(outside == 0, "%s fit the fixed 25 x 22 m dance floor" % label)
	t.check(bad_height == 0, "%s rest between the floor and the stack ceiling" % label)
	t.check(Fixture.index_valid(field), "%s: spatial index lists each ID once in its cell" % label)
	t.check(Fixture.tops_match(field), "%s: cached surface equals the highest live piece per column" % label)
	t.check(field.live_pile == Field.PILE and field.points.size() - field.pile_begin == Field.PILE,
		"%s: fan pile keeps its fixed %d pieces" % [label, Field.PILE])

func tallest(field: Field) -> int:
	var top := 0
	for id in field.remote_begin:
		if field.heights[id] > field.heights[top]:
			top = id
	return top

func check_local_peel(path: String, count: int) -> void:
	var label := "%s layout" % ("stress" if count else "playable")
	var game := Ledger.new()
	game.setup(4819, path, count)
	game.room = 1
	game.cash = Ledger.FIRST_TOOL_COST
	t.check(game.buy("vacuum"), "%s: buy the vacuum" % label)
	var field: Field = game.fields[1]
	var aim := field.points[tallest(field)]
	var radius := game.radius()
	var surface_before := field.surface_height(aim)
	t.check(surface_before > 0.1, "%s: aim at a drift %.2f m tall" % [label, surface_before])
	var before_alive := field.alive.duplicate()
	var before_tops := field.stack_tops.duplicate()
	var under := field.nearby(aim, radius, field.points.size(), true).size()
	var per_pass := 6 + 3 * game.level("speed")
	# Leave pieces under the nozzle so sweeping can resume after reopen.
	var passes := clampi((under - 1) / per_pass, 1, 5)
	t.check(passes >= 2, "%s: %d pieces under the nozzle allow %d full passes" % [label, under, passes])
	var swept := PackedInt32Array()
	var top_down := true
	for pass_index in passes:
		var ids := game.take(aim)
		if ids.is_empty():
			top_down = false
			break
		var lowest_taken := INF
		for id in ids:
			lowest_taken = minf(lowest_taken, field.heights[id])
			swept.append(id)
		# Nothing left under the nozzle may sit above what this pass removed.
		for id in field.nearby(aim, radius, field.points.size(), true):
			if field.heights[id] > lowest_taken + 0.00001:
				top_down = false
	t.check(top_down and swept.size() == passes * per_pass,
		"%s: %d vacuum passes peel %d pieces strictly from the top down" % [label, passes, swept.size()])
	var outside_nozzle := 0
	for id in swept:
		if field.points[id].distance_to(aim) > radius + 0.0001:
			outside_nozzle += 1
	t.check(outside_nozzle == 0, "%s: every removed piece was under the nozzle" % label)
	var untouched := true
	for id in field.points.size():
		if before_alive[id] != field.alive[id] and field.points[id].distance_to(aim) > radius + 0.0001:
			untouched = false
			break
	t.check(untouched, "%s: the rest of the room keeps every piece" % label)
	var far_columns_same := true
	var near := Field.STACK_CELL * 1.5 + radius
	for column: Vector2i in before_tops:
		var center := (Vector2(column) + Vector2(0.5, 0.5)) * Field.STACK_CELL
		if center.distance_to(aim) > near and not is_equal_approx(float(before_tops[column]), float(field.stack_tops.get(column, -1.0))):
			far_columns_same = false
	t.check(far_columns_same, "%s: surface heights change only near the nozzle" % label)
	t.check(field.surface_height(aim) < surface_before, "%s: the visible surface drops where it was swept" % label)
	t.check(Fixture.tops_match(field), "%s: surface cache matches the live pieces after sweeping" % label)
	t.check(game.bag == swept.size() and field.left == field.points.size() - swept.size()
		and game.pending == swept.size() * game.piece_value(), "%s: each piece pays and counts once" % label)
	t.check(game.save_game(), "%s: save the partly swept drift" % label)
	var reopened := Ledger.new()
	reopened.setup(7, path, count)
	var restored: Field = reopened.fields[1]
	t.check(reopened.seed_value == 4819 and restored.points == field.points and restored.heights == field.heights,
		"%s: reopen rebuilds the same layout from the saved seed" % label)
	t.check(restored.alive == field.alive and restored.left == field.left
		and reopened.bag == game.bag and reopened.pending == game.pending,
		"%s: reopen keeps the same swept IDs and bag value" % label)
	t.check(Fixture.tops_match(restored) and is_equal_approx(restored.surface_height(aim), field.surface_height(aim)),
		"%s: reopen restores the visible surface" % label)
	var next := game.take(aim)
	t.check(not next.is_empty() and reopened.take(aim) == next, "%s: sweeping resumes on the same layer after reopen" % label)

func check_hand_pick() -> void:
	var game := Ledger.new()
	game.setup(4819, "")
	game.room = 1
	var field: Field = game.fields[1]
	var aim := field.points[tallest(field)]
	var left_before := field.left
	var ids := game.take(aim)
	t.check(ids.size() == 1 and field.left == left_before - 1, "hand pick removes exactly one piece")
	if ids.size() == 1:
		t.check(field.points[ids[0]].distance_to(aim) <= game.radius() + 0.0001, "hand pick takes a piece within reach")
	t.check(Fixture.tops_match(field), "surface cache stays exact after a hand pick")
