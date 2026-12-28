extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
var t := Fixture.new("polar-expedition")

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


func key(g: Game, k: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = k
	g.automated = false
	g._input(event)
	g.automated = true

func walk(g: Game, target: Vector2) -> bool:
	for i in 800:
		var eye := g.eye.position
		var offset: Vector2 = target - g.polar.point(eye)
		if offset.length() < 0.08:
			return true
		var next := g.polar.move(Vector2(eye.x,eye.z),offset.limit_length(0.09))
		g.eye.position = Vector3(next.x,eye.y,next.y)
	return false

func _case(path: String, low: bool) -> void:
	var tour := Tour.new()
	tour.stage = 5
	tour.root = path
	tour.rank = 5
	tour.skills = [2,2,1]
	t.check(tour.save({}),"old Aurora checkpoint")
	var g := _game(path,low)
	if not t.check(g.playing and g.polar != null,"Aurora loaded"):
		g.free()
		return
	var p = g.polar
	var original_far := g.eye.far
	key(g,KEY_G)
	t.check(not p.outside and p.shelf == null,"guidance only at distance")
	var dest := Vector2(3.71,8.9)
	t.check(g.room.contains_player(dest),"gate reachable in venue")
	g.eye.position = Vector3(dest.x,1.64+g.field.footing(dest),dest.y)
	key(g,KEY_G)
	if not t.check(p.outside and p.shelf.visible,"G reaches shelf"):
		g.free()
		return
	t.check(g.eye.far >= 190.0 and g._sweep(false)==0,"horizon present and no remote collection")
	for k in [KEY_Q,KEY_E,KEY_B,KEY_F]:
		key(g,k)
	t.check(g.playing and not p.charged and g.tour.removed==0,"no premature station or shop")
	t.check(walk(g,Vector2(8,-16.5)),"walk to station")
	p.position_sign(g.eye)
	t.check(not p.station_label.visible and not p.wind.visible,"near mast, use HUD instead of clipped sign")
	key(g,KEY_E)
	var start_wind: Transform3D = p.wind.transform
	p.tick(0.2)
	t.check(p.wind.visible and (start_wind == p.wind.transform)==low,"stored wind spirals on Normal and stays still on Low")
	t.check(p.charged and not p.collect(g.eye.position),"one wind charge")
	t.check(walk(g,Vector2(0,25.5)),"walk back to portal")
	key(g,KEY_G)
	t.check(not p.outside and not p.shelf.visible and g.eye.far==original_far,"portal restores camera")
	t.check(p.seconds==60.0 and g.tour.cash==0,"no money for walking")
	g._menu()
	g._physics_process(2.0)
	t.check(p.seconds==60.0,"menu keeps wind")
	g._resume()
	g.eye.position = Vector3(1.0,1.64+g.field.footing(Vector2(1,3)),3)
	g.eye.rotation = Vector3(-1.52,0,0)
	var base := g.tour.power()
	var n := g._sweep(false)
	t.check(n>base and n<=int(base*1.5) and g.tour.bin==n,"boosted pulse %d vs base %d" % [n,base])
	p.tick(61)
	t.check(p.seconds==0.0 and g._checkpoint(),"wind expires, progress saved")
	g.free()
	g = _game(path,not low)
	t.check(g.tour.bin==n and g.tour.removed==n and g.polar.seconds==0.0 and not g.polar.outside,"reopen in hall")
	g.free()

func _run() -> void:
	var root_dir := Fixture.arg("save-dir")
	var path := root_dir.path_join("polar-expedition")
	if root_dir.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	for low in [false,true]:
		_case(path.path_join("low" if low else "normal"),low)
		await process_frame
	var g := _game(path.path_join("sunrise"),false)
	t.check(g.polar == null,"shelf only in Aurora")
	g.free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
