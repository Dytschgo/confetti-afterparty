extends SceneTree
## godot --headless --audio-driver Dummy --script res://verify/focused/room_pace.gd

const Pace = preload("res://game/campaign/room_pace.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("room-pace")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not t.check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy",
			"headless display and dummy audio"):
		quit(1)
		return
	_route()
	_legacy()
	_bad_data()
	_long_route()
	await _graph()
	t.finish(self)


func _route() -> void:
	var lobby := Pace.new()
	var club := Pace.new()
	t.check(lobby.setup(20) and club.setup(15), "two independent main rooms")
	for frame in 60:
		lobby.advance(1.0 / 60.0, 2 if frame < 59 else 6)
	lobby.advance(1.0, 6)
	lobby.advance(0.25, 8)
	var paused := lobby.snapshot()
	t.check(paused.counts == [6, 0, 2] and paused.usec == 2250000, "frame-end deltas and idle play")
	club.advance(4.0, 10)
	t.check(lobby.snapshot() == paused and club.snapshot().counts == [0, 0, 0, 10],
		"unvisited time is excluded and a long frame does not spread pickups into past bins")
	var resumed := Pace.new()
	var saved: Variant = JSON.parse_string(JSON.stringify(paused))
	t.check(Pace.valid(saved, 20, 8) and resumed.restore(saved) and resumed.snapshot() == paused,
		"JSON resume mid-interval without another pickup")
	paused.counts[0] = 0
	saved.counts[1] = 3
	t.check(lobby.snapshot().counts == [6, 0, 2] and resumed.snapshot() == lobby.snapshot(),
		"neither snapshot nor restore retains caller-owned counts")
	resumed.advance(0.75, 19)
	resumed.advance(0.01, 20)
	t.check(resumed.snapshot().counts == [6, 0, 13, 1] and is_equal_approx(resumed.average(), 20 / 3.01)
		and is_equal_approx(resumed.peak(), 14 / 1.01), "weighted pace and no one-frame tail spike")
	var cleared := resumed.snapshot()
	resumed.advance(100, 20)
	t.check(resumed.snapshot() == cleared and lobby.restore(cleared), "last scrap freezes active time")
	lobby.advance(1, 20)
	t.check(lobby.snapshot() == cleared, "return to a cleared room after reload stays frozen")


func _legacy() -> void:
	var room := Pace.new()
	room.setup(100, 80)
	t.check(room.snapshot().counts.is_empty() and room.average() == 0 and room.peak() == 0,
		"no invented history on a partial legacy floor")
	room.advance(2.5, 85)
	var copy := Pace.new()
	t.check(copy.restore(JSON.parse_string(JSON.stringify(room.snapshot()))) and copy.average() == 2.0
		and copy.baseline == 80 and copy.snapshot().counts == [0, 0, 5], "only five observed pickups timed")
	copy.advance(1.5, 100)
	t.check(copy.average() == 5 and copy.peak() == 15, "resumed pace excludes the legacy baseline")
	room.setup(100, 100)
	room.advance(80, 100)
	t.check(copy.restore(room.snapshot()) and copy.seconds == 0 and copy.snapshot().counts.is_empty(),
		"legacy clear survives reload with no graph")


func _bad_data() -> void:
	var room := Pace.new()
	t.check(not room.setup(0) and not room.setup(5, 6) and not room.setup(1, -1), "reject bad floor bounds")
	room.setup(9, 1)
	room.advance(1, 5)
	var good := room.snapshot()
	for delta in [0, -1, INF, NAN]:
		room.advance(delta, 6)
	room.advance(1, 4)
	room.advance(1, 10)
	t.check(room.snapshot() == good, "invalid deltas, rollback and foreign totals have no effect")
	t.check(not Pace.valid(good, 9, 4) and not Pace.valid(good, 10, 5), "field counters must agree")
	var rejected := not room.restore(null) and not room.restore([]) and not room.restore({})
	for patch in [{"version": 2}, {"version": true}, {"total": "9"}, {"baseline": false}, {"removed": 5.1},
			{"usec": -1}, {"usec": INF}, {"usec": NAN}, {"usec": 0}, {"usec": 1e20},
			{"counts": 4}, {"counts": [-1]}, {"counts": [4.5]}, {"counts": [3]}, {"counts": ["4"]},
			{"counts": [4, 0]}, {"total": 5, "counts": [4, 0], "usec": 2000000}]:
		if room.restore(good.merged(patch, true)):
			rejected = false
	t.check(rejected and room.snapshot() == good, "malformed restores fail atomically")


func _long_route() -> void:
	var room := Pace.new()
	room.setup(1000000, 2000)
	var count := 2000
	var consistent := true
	for second in range(1, 43201):
		count += second % 17
		room.advance(1, count)
		if second % 997 == 0 or second == 43200:
			var saved := room.snapshot()
			var replay := Pace.new()
			if saved.counts.size() > Pace.MAX_BINS or not replay.restore(JSON.parse_string(JSON.stringify(saved))) \
					or replay.snapshot() != saved:
				consistent = false
				break
			room = replay
	t.check(consistent and room.seconds == 43200 and room.removed == count,
		"12 hours of active play with repeated bounded JSON resumes")
	var expected: Array[int] = []
	for second in range(1, 43201):
		if (second - 1) % 512 == 0:
			expected.append(0)
		expected[-1] += second % 17
	t.check(room.snapshot().counts == expected, "all 43,200 observations conserved in the correct windows")
	var previous := 0.0
	var area := 0.0
	for bar in room._bars():
		area += (bar.x - previous) * room.seconds * bar.y
		previous = bar.x
	t.check(previous == 1.0 and absf(area - (count - room.baseline)) < 0.1,
		"drawn rates integrate to observed pickups including the partial final interval")
	room.advance(86400 * 7, 1000000)
	t.check(room.snapshot().counts.size() <= Pace.MAX_BINS and Pace.valid(room.snapshot(), 1000000, 1000000)
		and room.snapshot().counts.back() == 1000000 - count, "large time jump skips empty spans in bounded space")


func _graph() -> void:
	var graph := Pace.Graph.new()
	var room := Pace.new()
	room.setup(1000, 5)
	graph.setup(room)
	root.add_child(graph)
	await process_frame
	t.check(graph._data.is_empty(), "old saves without timing show an empty state")
	room.advance(1, 5)
	graph.setup(room)
	await process_frame
	t.check(graph._data == [Vector2(1, 0)] and graph._partial, "idle play is recorded as zero with partial history")
	for second in 127:
		room.advance(1, 6 + second)
	graph.setup(room)
	await process_frame
	room.advance(1, 1000)
	t.check(graph.mouse_filter == Control.MOUSE_FILTER_IGNORE and not graph.is_processing()
		and graph.size == Vector2(360, 150) and graph._data.size() == Pace.MAX_BINS
		and graph._seconds == 128 and graph._peak == 1, "door graph is a non-interactive static reading")
	graph.free()
