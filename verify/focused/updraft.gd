extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Updraft = preload("res://game/scale/updraft.gd")
var t := Fixture.new("updraft")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _game(path: String, stage: int, low: bool, towers := true) -> Game:
	var tour := Tour.new()
	tour.stage = stage
	tour.root = path
	t.check(tour.save({}),"fresh contract %d" % stage)
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	g.tower_layout = towers
	root.add_child(g)
	return g

func _room(g: Game) -> void:
	var air := g.updraft
	var field := g.field
	if not t.check(g.playing and air != null and air.source >= 0,"cue attached to active tower"):
		return
	var winner := air.source
	var highest := field.remaining[winner]
	var ok := true
	for amount in field.remaining:
		if amount > highest:
			ok = false
	t.check(ok and is_equal_approx(air.position.y,highest*field.rise),"anchored to highest live column")
	t.check(air.multimesh.mesh == g.view._flight_mesh and air.multimesh.instance_count==(5 if g.low else 9),"shared folded scrap renderer with bounded instance count")
	var snapshot := field.snapshot()
	var ground := g.view.count
	var eye := g.eye.global_position
	var old := air.phase
	var dye := (g.view._accents[winner] << 4) | 1
	# Dummy returns identity, black and zero buffer entries for every instance.
	# Check the exact renderer inputs regardless of readback availability.
	var readback := not air.multimesh.buffer.is_empty()
	print("UPDRAFT renderer readback ",readback," stage ",g.tour.stage)
	var first := air.pose(0)
	for i in 70:
		air.tick(1.0/30.0,eye)
		for j in air.multimesh.instance_count:
			var tr := air.pose(j)
			var custom := air.dye(j)
			ok = ok and air.multimesh.custom_aabb.has_point(tr.origin) and is_equal_approx(tr.basis.determinant(),1.0) and int(custom.a)==dye
			if readback:
				ok = ok and air.multimesh.get_instance_transform(j).is_equal_approx(tr)
				ok = ok and air.multimesh.get_instance_custom_data(j).is_equal_approx(custom)
	t.check(not first.is_equal_approx(air.pose(0)),"scraps rise and tumble")
	t.check(ok and air.phase!=old and air.visible,"bounded unscaled motion and local dye")
	t.check(field.snapshot()==snapshot and g.view.count==ground and g.view.flying==0 and g.tour.removed==0,"cosmetic motion leaves paper and payout alone")
	air.tick(0.1,air.position+Vector3.UP)
	t.check(not air.visible,"hide under the player's nose")
	air.tick(0.1,eye)
	t.check(air.visible,"restore when stepping back")
	g._menu()
	old = air.phase
	first = air.pose(0)
	g.automated = false
	g._physics_process(0.5)
	g.automated = true
	t.check(air.phase==old and first.is_equal_approx(air.pose(0)),"pause freezes animation")
	g._resume()
	# Use a narrow real pull to empty only the current champion.
	var pos := air.position+Vector3.UP*1.64
	var n := field.pull(pos,Vector3.DOWN,highest,0.04,4.5)
	g.view.apply_pull()
	air.refresh()
	t.check(n==highest and field.remaining[winner]==0 and air.source!=winner and air.source>=0,"cue leaves the emptied column")
	t.check(field.live_count+n==field.total and g.view.flying==1,"only the real pull creates intake art")
	var next := air.source
	air.refresh()
	t.check(air.source==next,"ties are stable between pulses")
	# Synthetic exhausted field. No save is taken from this fixture.
	field.remaining.fill(0)
	field.live_count = 0
	air.refresh()
	air.tick(1.0,eye)
	t.check(not air.visible and air.source==-1,"no marker remains above cleared tile")

func _run() -> void:
	var base := t.work_dir("updraft")
	if base.is_empty():
		quit(1)
		return
	for stage in 5:
		var g := _game(base.path_join(str(stage)),stage,stage%2==1)
		_room(g)
		g.free()
		await process_frame
	var legacy := _game(base.path_join("legacy"),0,true,false)
	t.check(legacy.playing and legacy.updraft==null,"no effect on flat legacy layouts")
	legacy.free()
	var finale := _game(base.path_join("finale"),5,false)
	t.check(finale.playing and finale.updraft==null,"no effect on finale or 100M benchmark")
	finale.free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
