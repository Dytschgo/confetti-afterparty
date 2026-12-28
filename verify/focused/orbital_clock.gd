extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
var t := Fixture.new("orbital-clock")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _game(path: String, low: bool) -> Game:
	set_meta("tour_settings", {"low_graphics":low, "volume":0.0})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	return g

func _pull(g: Game, at: Vector2) -> int:
	g.eye.position = Vector3(at.x,1.64+g.field.footing(at),at.y)
	g.eye.rotation = Vector3(-1.56,0,0)
	return g._sweep(false)

func _target(g: Game) -> int:
	var best := -1
	for c in g.orbital_clock.cells:
		if g.field.remaining[c] > 0 and (best < 0 or g.field.remaining[c] > g.field.remaining[best]):
			best = c
	return best

func _case(path: String, low: bool) -> int:
	var tour := Tour.new()
	tour.stage = 4
	tour.root = path
	tour.rank = 4
	tour.skills = [2,1,1]
	tour.cash = 18
	t.check(tour.save({}),"legacy checkpoint with no clock data")
	var g := _game(path,low)
	if not t.check(g.playing and g.orbital_clock != null, "load Pavilion"):
		g.free()
		return -1
	var clock := g.orbital_clock
	var marked := PackedInt32Array()
	for cell in g.field.centers.size():
		if g.field.centers[cell].distance_squared_to(Vector2(0,5.65))<=0.52*0.52:
			marked.append(cell)
	t.check(clock.cells==marked and clock.seal.global_position.is_equal_approx(Vector3(0,0.012,5.65)),
			"all and only the marked columns below the Pavilion seal")
	var count := _pull(g,Vector2(6,-3))
	t.check(count > 0 and not clock.awake and clock.progress == 0.0, "unrelated cleanup leaves clock dormant")
	var initial := clock.inner_orbit.transform
	clock.tick(1.0)
	t.check(initial == clock.inner_orbit.transform, "motion starts only after discovery")
	var c := _target(g)
	if not t.check(c >= 0 and clock.cells.size() > 10,"target is real paper"):
		g.free()
		return -1
	count += _pull(g,g.field.centers[c])
	var partial := clock.progress
	t.check(partial > 0 and partial < 1.0 and not clock.awake,"partial sweep cannot wake instrument")
	var snap := g.field.snapshot()
	t.check(g._checkpoint(),"save partial progress")
	g.free()
	g = _game(path,low)
	clock = g.orbital_clock
	t.check(is_equal_approx(clock.progress,partial) and not clock.awake and g.field.snapshot()==snap,"restore exact partial patch")
	for i in 80:
		c = _target(g)
		if c < 0:
			break
		var n := _pull(g,g.field.centers[c])
		count += n
		if not t.check(n > 0 and clock.awake == (_target(g)<0),"wake only after last marked ID, pull %d" % i):
			break
	t.check(clock.awake and clock.progress == 1.0,"clock activated")
	var a := clock.inner_orbit.transform
	var b := clock.outer_orbit.transform
	for i in 90:
		clock.tick(1.0/60.0)
	t.check(a != clock.inner_orbit.transform and b != clock.outer_orbit.transform,"both orbits advance")
	t.check(not clock.refresh(g.field),"no repeat activation")
	t.check(g.tour.cash == 18 and g.tour.bin == count and g.field.live_count + count == tour.total(),"no invented pickup or payment")
	g._menu()
	a = clock.inner_orbit.transform
	g.automated = false
	g._physics_process(0.5)
	g.automated = true
	t.check(a == clock.inner_orbit.transform,"paused clock freezes")
	snap = g.field.snapshot()
	g.free()
	g = _game(path,not low)
	t.check(g.orbital_clock.awake and g.field.snapshot() == snap and g.tour.bin == count,"switch preset and reopen lit")
	g.eye.position = Vector3(0,1.64,8.6)
	g._unload()
	g._unload()
	var saved := Tour.new()
	t.check(saved.restore(path) and saved.cash == 18+int(count/1000.0) and saved.bin == 0 and saved.removed == count,"one station payout")
	g.free()
	return count

func _run() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("orbital-clock")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	var a := _case(path.path_join("normal"),false)
	await process_frame
	var b := _case(path.path_join("low"),true)
	t.check(a > 0 and a == b,"both presets collected %d" % a)
	var g := _game(path.path_join("sunrise"),false)
	t.check(g.orbital_clock == null,"no clock outside Pavilion")
	g.free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
