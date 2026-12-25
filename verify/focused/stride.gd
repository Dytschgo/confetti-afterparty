extends SceneTree
const Stride = preload("res://game/campaign/stride.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	for hz in [30, 60, 83]:
		_distance(hz)
		_recovery(hz)
		_reopen(hz)
	_bounds()
	_invalid()
	print("FOCUSED stride %s: %d checks, %d failures" % ["PASS" if not failures else "FAIL", checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func close(actual: float, expected: float, label: String) -> void:
	check(absf(actual - expected) < 0.00001, "%s: %f expected %f" % [label, actual, expected])

func travel(s: Stride, hz: int, seconds: float, held: bool, moving := true, percent := 100) -> float:
	var meters := 0.0
	var frames := floori(seconds * hz)
	for i in frames:
		meters += s.step(1.0 / hz, moving, held, percent) / hz
	var tail := seconds - frames / float(hz)
	if tail > 1e-8:
		meters += s.step(tail, moving, held, percent) * tail
	return meters

func _distance(hz: int) -> void:
	var s := Stride.new()
	close(travel(s, hz, 5, true), 18.5, "fresh lobby Shift is ordinary walking")
	check(not s.active and not s.visible and s.stamina == 1.0, "no locked skill HUD")
	for level in range(1, 5):
		s.walk_level = level
		close(travel(s, hz, 2, false), 2 * (3.7 + level * 0.3), "walk tier")
		s.sprint_level = level
		var duration := 2.0 + level
		close(travel(s, hz, duration, true), duration * (5.1 + level * 0.6), "full burst distance")
		check(s.exhausted and not s.active and s.visible and s.stamina == 0.0, "exhausted")
		s.reset()
	close(travel(s, hz, 6.5, true, true, 130), (7.5 * 6 + 4.9 * 0.5) * 1.3, "max gear plus lifetime perk")
	s.reset()
	s.walk_level = 0
	s.sprint_level = 1
	# Off-grid release then restart splits both depletion and rearm ticks.
	close(travel(s, hz, 0.713, true), 0.713 * 5.4, "first gear")
	close(travel(s, hz, 0.2, false), 0.2 * 3.7, "release walks")
	close(travel(s, hz, 5.787, true), 3.787 * 5.4 + 2 * 3.7, "held Shift auto rearm")
	check(s.exhausted, "second depletion")
	close(travel(s, hz, 35, true), (15 * 5.4 + 20 * 3.7), "ten recovery cycles without extra input")

func _recovery(hz: int) -> void:
	var s := Stride.new()
	s.sprint_level = 1
	close(travel(s, hz, 3, true, false), 0, "stationary Shift")
	check(not s.visible and not s.active, "rest stays full")
	travel(s, hz, 1.5, true)
	check(s.visible and s.active and not s.exhausted, "meter visible")
	for i in hz:
		s.step(0, true, true)
	close(s.stamina, 0.5, "menu freeze mid run")
	travel(s, hz, 0.5, true, false)
	close(s.stamina, 0.5, "cooldown while standing")
	travel(s, hz, 1.5, true, false)
	check(not s.active and not s.visible and s.stamina == 1.0, "meter hides on refill")
	travel(s, hz, 3, true)
	travel(s, hz, 1.99, false)
	check(s.exhausted, "lock before half")
	travel(s, hz, 0.01, false)
	check(not s.exhausted and s.visible, "unlock at half")
	travel(s, hz, 1.5, false)
	check(not s.visible and s.stamina == 1.0, "full recovery during walk")

func _bounds() -> void:
	var s := Stride.new()
	s.walk_level = 10
	s.sprint_level = 5
	check(s.walk_level == 4 and s.sprint_level == 4, "max tiers")
	close(s.step(5, true, true, 130) * 5, 0.975, "late frame displacement bound")
	close(s.stamina, 1 - 0.1 / 6.0, "late frame drain bound")
	close(s.step(-1, true, true), 0, "negative delta")
	close(s.step(NAN, true, true), 0, "bad delta")
	s.walk_level = -1
	s.sprint_level = -5
	check(s.walk_level == 0 and s.sprint_level == 0 and not s.visible, "reset levels")
	close(Stride.sprint_duration(0), 0, "locked duration")
	close(Stride.sprint_speed(0, 0, 115), 3.7 * 1.15, "locked speed")


func _reopen(hz: int) -> void:
	var a := Stride.new()
	a.sprint_level = 2
	for phase in [[1.55,true],[0.24,false],[2.55,true],[0.87,false],[1.01,true]]:
		travel(a,hz,phase[0],phase[1])
		var b := Stride.new()
		b.sprint_level = a.sprint_level
		var data = JSON.parse_string(JSON.stringify(a.snapshot(),"",false,true))
		check(b.restore(data) and not b.active and b.visible==a.visible and b.exhausted==a.exhausted,
				"restore fatigue without motion")
		close(b.stamina,a.stamina,"fractional tank")
		close(travel(b,hz,6.35,true),travel(a,hz,6.35,true),"same distance across resume and rearm")
		a = b

func _invalid() -> void:
	var k := preload("res://game/campaign/supplies.gd").new()
	k.cash = 500
	check(k.buy("sprint"),"learn Second Wind")
	k.step(0.1,true,true)
	var data := k.snapshot()
	data.erase("stride")
	check(k.restore(data) and not k.stride.active and not k.stride.visible and k.stride.stamina==1.0,
			"older saves have no recorded fatigue")
	for bad in [null,{},{"stamina":0.5,"exhausted":false},false,"full"]:
		data.stride = bad
		check(not k.restore(data),"reject malformed kit fatigue")
	var s := k.stride
	s.step(0.1,true,true)
	var before := s.snapshot()
	for invalid in [[NAN,0,false],[1,INF,false],[0.2,-1,false],[-1,0.1,true],[1.1,0,false],
			[0.7,0,1],[true,0,false],[0.5,0,true],[0,0,false],[0.2,0.1,true],[1,0.4,false],[0,0.501,true]]:
		check(not s.restore({"stamina":invalid[0],"delay":invalid[1],"exhausted":invalid[2]})
				and s.active and s.snapshot()==before,"reject impossible state atomically")
	check(not Stride.new().restore(before),"locked tier must start full")
