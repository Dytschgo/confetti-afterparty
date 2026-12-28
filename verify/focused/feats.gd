extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Feats = preload("res://game/scale/feats.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
var t := Fixture.new("feats")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _rules() -> void:
	var f := Feats.new()
	t.check(Feats.ALL == 7 and Feats.NAMES.size() == 3 and Feats.DESCRIPTIONS.size() == 3,"three local feats")
	for i in 9:
		t.check(f.collect(0,true,4,false)==0,"partial charge %d" % i)
		f.tick(true,false)
	f.tick(false,false)
	t.check(f.wind_hits==0,"expired wind cannot carry progress")
	for i in 9:
		t.check(f.collect(0,true,4,false)==0,"second charge %d" % i)
	t.check(f.collect(0,true,5,false)==3,"ten sweeps and final Aurora tier together")
	t.check(f.collect(3,true,5,false)==0,"no repeat unlock at final tier")
	for i in 11:
		f.tick(false,true)
		t.check(f.collect(3,false,0,true)==0,"incomplete hold %d" % i)
	f.tick(false,false)
	t.check(f.void_hits==0,"release breaks the hold")
	for i in 11:
		f.tick(false,true)
		t.check(f.collect(3,false,0,true)==0,"second hold %d" % i)
	for i in 45:
		f.tick(false,true)
	t.check(f.collect(3,false,0,false)==0 and f.void_hits==11,"elapsed ticks and shockwave do not count")
	t.check(f.collect(3,false,0,true)==4,"twelfth Void pull")
	t.check(f.collect(7,false,5,true)==0,"no duplicate Void reward")
	f.reset()
	t.check(f.void_hits==0 and f.wind_hits==0,"no streak across contract changes")

func _persistence(path: String) -> void:
	var tour := Tour.new()
	tour.root = path
	tour.feats = Feats.ALL
	t.check(tour.save({}),"write mask")
	var saved := Tour.new()
	t.check(saved.restore(path) and saved.feats==7 and saved.stars()==0,"no mastery currency")
	var file := path.path_join("tour-1.save")
	var src := FileAccess.open(file,FileAccess.READ)
	src.get_line()
	var data: Dictionary = JSON.parse_string(src.get_line())
	src.close()
	for value in [-1,8,1.5,true,"1",null]:
		if value == null:
			data.erase("feats")
		else:
			data["feats"] = value
		var text := JSON.stringify(data)
		var dst := FileAccess.open(file,FileAccess.WRITE)
		dst.store_line(text.sha256_text())
		dst.store_line(text)
		dst.close()
		saved = Tour.new()
		var ok := saved.restore(path)
		t.check((ok and saved.feats==0) if value==null else not ok,"legacy default or invalid mask %s" % str(value))

func _play(path: String, is_void: bool) -> void:
	var tour := Tour.new()
	tour.stage = 8 if is_void else 5
	tour.rank = 5
	tour.skills = [2,2,1]
	tour.medals = 32 if is_void else 0
	tour.motor = 3 if is_void else 0
	tour.feats = 3 if is_void else 0
	tour.root = path
	t.check(tour.save({}),"stage contract")
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	if not t.check(g.playing and g.void_ring.active==is_void,"stage equipment"):
		g.free()
		return
	if not is_void:
		g.polar.seconds = 60.0
	var target := 12 if is_void else 10
	for i in target:
		var p := Vector2(4.6*sin(i*0.25),5.4-i*0.56)
		g.eye.position = Vector3(p.x,1.64+g.field.footing(p),p.y)
		g.eye.rotation = Vector3(-1.52,0,0)
		g.tap_button = MOUSE_BUTTON_LEFT
		g.cooldown = 0.0
		var before := g.tour.removed
		g.automated = false
		g._physics_process(1.0/60.0)
		g.automated = true
		t.check(g.tour.removed>before,"accepted gameplay pulse %d" % i)
		if i+1<target:
			t.check(g.tour.feats==tour.feats,"no early award %d" % i)
	var expected := 7 if is_void else 1
	t.check(g.tour.feats==expected and g.tour.cash==0 and g.tour.bin==g.tour.removed and g.tour.medals==tour.medals,"only feat bit changed alongside ordinary pickups")
	var loaded := Tour.new()
	t.check(g._checkpoint() and loaded.restore(path) and loaded.feats==expected and loaded.removed==g.tour.removed,"unlock persists with exact collection count")
	g.free()

func _run() -> void:
	var base := t.work_dir("local-feats")
	if base.is_empty():
		quit(1)
		return
	set_meta("tour_settings",{"low_graphics":true,"volume":0.0})
	_rules()
	_persistence(base.path_join("save"))
	_play(base.path_join("wind"),false)
	await process_frame
	_play(base.path_join("void"),true)
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
