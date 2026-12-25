extends SceneTree
## Nautilus strokes breathe independently of the capped Flow meter.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const View = preload("res://game/scale/view.gd")
var t := Fixture.new("tidal-motion")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _wave(g: Game, phase: float) -> float:
	g.tide_phase = phase
	var tide := 0.5+0.5*sin(phase)
	var radius := g._brush_radius(true)
	var count := g._sweep(true)
	var shots := g.view._flights
	if not t.check(count>0 and shots.size()>6 and shots.size()<=View.CAP,"confirmed Nautilus flights"):
		return -1.0
	t.check(is_equal_approx(g.pull_radius,radius) and is_equal_approx(g.tide_phase,fposmod(phase+0.45,TAU)),"stroke uses current phase before advancing")
	var taken := {}
	var ranges := g.field.taken
	for i in range(0,ranges.size(),3):
		taken[ranges[i+1]+ranges[i+2]-1] = true
	var valid := true
	var motion := true
	var timing := true
	var mouth := g.flight_target()
	var moving := mouth+Vector3(0.15,0.06,-0.03)
	var last_width := 0.0
	var span := 0.0
	for i in shots.size():
		var item := shots[i]
		if item.size()!=View.TIDE_FIELDS:
			valid = false
			continue
		var id: int = item[0]
		var data := View.flight_data(item)
		var decoded := ((int(data.b)&7)<<24)+((int(data.g)+2048)<<12)+int(data.r)+2048
		valid = valid and taken.erase(id) and decoded==id and int(data.a)==item[4]
		valid = valid and (int(data.b)>>3)==20+roundi(16.0*tide) and is_equal_approx(item[16],tide)
		var wing: Vector3 = item[13]
		var lift: Vector3 = item[17]
		span = wing.length()
		var pivot: Vector3 = item[14]
		var side: Vector3 = item[6]
		var open := View.flight_position(item,mouth,0.36)-pivot
		var width := open.dot(side)
		motion = motion and span>0.0 and span<=(0.571 if g.low else 0.921)
		motion = motion and is_equal_approx(lift.length(),span*(0.36+0.29*tide))
		motion = motion and absf(width)>0.22*span
		if i%2==1:
			motion = motion and absf(width+last_width)<0.001
		last_width = width
		# Remove nozzle translation to check a tightening arc, not a straight lerp.
		var curl := View.flight_position(item,pivot,0.72)-pivot
		motion = motion and absf(curl.dot(side))<absf(width)
		timing = timing and is_equal_approx(item[3],0.24+(id%17)*0.006)
		timing = timing and View.flight_position(item,mouth,0.0).is_equal_approx(item[1])
		timing = timing and View.flight_position(item,moving,1.0).is_equal_approx(moving)
	t.check(valid,"sea-glass marks retain ID, dye and exact launch phase")
	t.check(motion,"paired currents open symmetrically then roll inward")
	t.check(timing,"takeoff, lifetime and moving socket retained")
	return radius

func _case(path: String, low: bool) -> int:
	var starter := Tour.new()
	starter.stage = 7
	starter.rank = 5
	starter.skills = [2,2,1]
	starter.medals = 127
	starter.root = path
	if not t.check(starter.save({}),"stage Tidal Observatory"):
		return -1
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.eye.rotation.x = -PI/2.0
	g.chain = 24
	g.eye.position = Vector3(-5.95,5.5,-5.95)
	var trough := _wave(g,1.5*PI)
	g.view.animate(0.70,g.flight_target())
	g.eye.position = Vector3(5.95,5.5,-5.95)
	var middle := _wave(g,0.0)
	g.view.animate(0.70,g.flight_target())
	g.eye.position = Vector3(-5.95,5.5,0.05)
	var crest := _wave(g,0.5*PI)
	t.check(g.chain==24 and trough<middle and middle<crest,"brush keeps breathing at maximum Flow")
	var prior := g.view._flights.duplicate(true)
	var phase := g.tide_phase
	g.eye.position = Vector3(5.95,5.5,0.05)
	var regular := g._sweep(false)
	t.check(regular>0 and g.view.flying>prior.size() and g.view._flights.back().size()<View.VORTEX_FIELDS,"LMB stays ordinary")
	var before_q := g.view.flying
	g.eye.position = Vector3(-5.95,5.5,5.65)
	var burst := g._sweep(false,true)
	t.check(burst>0 and g.view.flying>before_q and g.view._flights.back().size()==View.BURST_FIELDS,"Q retains its own impulse")
	t.check(g.tide_phase==phase and g.view._flights.slice(0,prior.size())==prior,"mode switches preserve existing currents and phase")
	var clean := true
	for item in g.view._flights.slice(prior.size()):
		clean = clean and (int(View.flight_data(item).b)>>3)==0
	t.check(clean and g.view.flying<=View.CAP,"shared budget and no water tint on LMB or Q")
	g.view.animate(0.70,g.flight_target())
	t.check(g.view.flying==0 and g.field.live_count+g.tour.bin==starter.total(),"release drains with exact counts")
	var total := g.tour.bin
	g.free()
	return total

func _run() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("tidal-motion")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	var normal := _case(path.path_join("normal"),false)
	await process_frame
	var low := _case(path.path_join("low"),true)
	t.check(normal>0 and normal==low,"preset-independent collection")
	await create_timer(0.4).timeout
	t.finish(self)
