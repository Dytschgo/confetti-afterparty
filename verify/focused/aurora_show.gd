extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const MILESTONES := [1_000_000,15_000_000,35_000_000,65_000_000,100_000_000]
var t := Fixture.new("aurora-show")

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

func _pull(g: Game, i: int) -> int:
	var p := Vector2(4.6*sin(i*0.12),5.4-i*0.18)
	g.eye.position = Vector3(p.x,1.64+g.field.footing(p),p.y)
	g.eye.rotation = Vector3(-1.04,0.12*cos(i*0.1),0)
	return g._sweep(false)

func _case(path: String, low: bool) -> int:
	var tour := Tour.new()
	tour.stage = 5
	tour.root = path
	tour.rank = 5
	tour.skills = [2,2,1]
	tour.cash = 13
	t.check(tour.save({}),"legacy Aurora save without lighting state")
	var g := _game(path,low)
	if not t.check(g.playing and g.aurora_show != null,"Aurora loaded"):
		g.free()
		return -1
	var show = g.aurora_show
	t.check(show.tier == 0 and not show.curtain.visible and not show.echo.visible,"dormant at entry")
	g.eye.rotation.x = 1.5
	t.check(g._sweep(false) == 0 and show.tier == 0,"miss does not charge lights")
	var n := 0
	for i in 50:
		n += _pull(g,i)
		if n >= MILESTONES[0]:
			break
		t.check(show.tier == 0 and not show.curtain.visible and not show.echo.visible,"dark at %d scraps" % n)
	if not t.check(n >= MILESTONES[0] and show.tier == 1 and show.curtain.visible and show.echo.visible,"first million reveals the sky and floor"):
		g.free()
		return -1
	var snap := g.field.snapshot()
	var saved := Tour.new()
	t.check(saved.restore(path) and saved.removed == n and saved.bin == n and saved.cash == 13,"milestone auto-checkpoints before pause")
	t.check(g.field.live_count+n == tour.total() and g.tour.medals == 0,"lights cannot grant a clear")
	g._menu()
	var phase: float = show.phase
	g.automated = false
	g._physics_process(2.0)
	g.automated = true
	t.check(show.phase == phase and show.echo.visible,"pause freezes curtain and echo")
	g._resume()
	for i in 120:
		show.tick(1.0/60.0)
	t.check((show.phase == phase) == low,"only Normal moves the curtain")
	t.check(not show.echo.visible and show.curtain.visible,"floor echo expires without losing the sky")
	g.free()
	g = _game(path,not low)
	show = g.aurora_show
	t.check(show.tier == 1 and show.curtain.visible and not show.echo.visible,"preset change restores sky without transient echo")
	t.check(g.field.snapshot() == snap and g.tour.bin == n and g.tour.cash == 13,"restore exact paper and unpaid bag")
	g.eye.position = Vector3(0,1.64,8.6)
	g._unload()
	g._unload()
	saved = Tour.new()
	t.check(saved.restore(path) and saved.cash == 13+int(n/1000.0) and saved.bin == 0 and saved.removed == n,"station pays exactly once")
	t.check(show.tier == 1 and show.curtain.visible,"unloading keeps the milestone")
	var extra := _pull(g,45)
	t.check(extra > 0 and show.echo.visible and show.tier == 1,"new sweep repeats echo within tier")
	# Check upper boundaries on the effect alone, without manufacturing gameplay progress.
	for i in range(1,MILESTONES.size()):
		var target: int = MILESTONES[i]
		t.check(not show.collect(target-1,g.field.last_hit) and show.tier == i,"one scrap short of %d" % target)
		t.check(show.collect(target,g.field.last_hit) and show.tier == i+1,"exact boundary %d" % target)
		t.check(not show.collect(target,g.field.last_hit),"no repeat at %d" % target)
	t.check(g.tour.removed == n+extra and g.tour.medals == 0 and g.tour.bin == extra,"visual milestones do not affect ledger")
	g.free()
	return n

func _run() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("aurora-show")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	var a := _case(path.path_join("normal"),false)
	await process_frame
	var b := _case(path.path_join("low"),true)
	t.check(a > 0 and a == b,"both presets collected %d" % a)
	var g := _game(path.path_join("sunrise"),false)
	t.check(g.aurora_show == null,"no Aurora in Sunrise Ballroom")
	g.free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
