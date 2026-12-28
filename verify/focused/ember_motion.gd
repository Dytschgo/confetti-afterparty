extends SceneTree
## Confirm each Foundry flow band with the real sweep and uploaded flight data.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const View = preload("res://game/scale/view.gd")
var t := Fixture.new("ember-motion")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _draft(g: Game, band: int) -> void:
	g.chain = band*6
	var count := g._sweep(true)
	var shots := g.view._flights
	if not t.check(count>0 and shots.size()>5 and shots.size()<=View.CAP,"Bellows issued confirmed flights at Flow %d" % (band*6)):
		return
	var taken := {}
	var ranges := g.field.taken
	for i in range(0,ranges.size(),3):
		taken[ranges[i+1]+ranges[i+2]-1] = true
	var valid := true
	var folds := true
	var timing := true
	var pleats := {}
	var mouth := g.flight_target()
	var moving := mouth+Vector3(0.15,0.06,-0.03)
	for item in shots:
		if item.size()!=View.BELLOWS_FIELDS:
			valid = false
			continue
		var id: int = item[0]
		var data := View.flight_data(item)
		var decoded := ((int(data.b)&7)<<24)+((int(data.g)+2048)<<12)+int(data.r)+2048
		valid = valid and taken.erase(id) and decoded==id and int(data.a)==item[4]
		valid = valid and (int(data.b)>>3)==3+4*band and is_equal_approx(item[16],(band+1)*0.2)
		pleats[item[15]] = true
		var span: float = absf(item[13])
		var open: Vector3 = View.flight_position(item,mouth,0.37)-item[14]
		# Measure relative to the draft pivot without nozzle travel.
		var closed: Vector3 = View.flight_position(item,item[14],0.74)-item[14]
		folds = folds and span>0.0 and span<=(0.55 if g.low else 0.84)
		folds = folds and absf(open.dot(item[6]))>0.21*span and absf(closed.dot(item[6]))<0.001
		timing = timing and is_equal_approx(item[3],0.24+(id%17)*0.006)
		timing = timing and View.flight_position(item,mouth,0.0).is_equal_approx(item[1])
		timing = timing and View.flight_position(item,moving,1.0).is_equal_approx(moving)
	t.check(valid,"heat rises without corrupting confirmed IDs or dye")
	t.check(folds and pleats.size()==3,"three folds open and converge")
	t.check(timing,"takeoff pose, lifetime and moving nozzle retained")

func _case(path: String, low: bool) -> int:
	var starter := Tour.new()
	starter.stage = 6
	starter.rank = 5
	starter.skills = [2,2,1]
	starter.medals = 63
	starter.root = path
	if not t.check(starter.save({}),"stage fifth prestige Foundry contract"):
		return -1
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.eye.rotation.x = -PI/2.0
	# Separate fresh faces isolate the pressure change from depletion.
	for band in 5:
		g.eye.position = Vector3(5.95 if band%2 else -5.95,5.5,-5.95+5.8*(band>>1))
		_draft(g,band)
		if band<4:
			g.view.animate(0.7,g.flight_target())
	var prior := g.view._flights.duplicate(true)
	g.eye.position = Vector3(5.95,5.5,5.65)
	var regular := g._sweep(false)
	t.check(regular>0 and g.view.flying>prior.size() and g.view._flights.back().size()<View.VORTEX_FIELDS,"LMB stays ordinary")
	var before_q := g.view.flying
	g.eye.position = Vector3(0.05,5.5,0.05)
	var burst := g._sweep(false,true)
	t.check(burst>0 and g.view.flying>before_q and g.view._flights.back().size()>View.BELLOWS_FIELDS,"Q keeps independent impulse")
	t.check(g.view._flights.slice(0,prior.size())==prior,"switches preserve existing Bellows paths")
	var clean := true
	for item in g.view._flights.slice(prior.size()):
		clean = clean and (int(View.flight_data(item).b)>>3)==0
	t.check(clean and g.view.flying<=View.CAP,"no heat on LMB or Q and shared cap holds")
	g.view.animate(0.7,g.flight_target())
	t.check(g.view.flying==0 and g.field.live_count+g.tour.bin==starter.total(),"release drains with exact counts")
	var total := g.tour.bin
	g.free()
	return total

func _run() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("ember-motion")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	var normal := _case(path.path_join("normal"),false)
	await process_frame
	var low := _case(path.path_join("low"),true)
	t.check(normal>0 and normal==low,"preset-independent collection")
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
