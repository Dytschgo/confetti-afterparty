extends SceneTree
## Only a successful charged fifth-prestige surge earns the two curtains.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const View = preload("res://game/scale/view.gd")
var t := Fixture.new("aurora-motion")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _dye_matches(item: Array, mark: int) -> bool:
	var data := View.flight_data(item)
	var id := ((int(data.b)&7)<<24) + ((int(data.g)+2048)<<12) + int(data.r)+2048
	return id==item[0] and int(data.a)==item[4] and (int(data.b)>>3)==mark

func _case(path: String, low: bool) -> int:
	var starter := Tour.new()
	starter.stage = 5
	starter.rank = 5
	starter.skills = [2,2,1]
	starter.medals = 31
	starter.root = path
	if not t.check(starter.save({}),"stage fifth prestige Aurora contract"):
		return -1
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.eye.rotation.x = -0.76
	var mouth := g.flight_target()
	var amount := g._sweep(true)
	var prior := g.view._flights.duplicate(true)
	if not t.check(amount>0 and g.boost>0 and prior.size()>10 and prior.size()<=View.CAP,"confirmed charged intake"):
		g.free()
		return -1
	var captured := {}
	var ranges := g.field.taken
	for i in range(0,ranges.size(),3):
		captured[ranges[i+1]+ranges[i+2]-1] = true
	var unique := {}
	var positive := 0
	var valid := true
	var wings := true
	var timing := true
	var marked := true
	var wave_min := INF
	var wave_max := -INF
	var travel := 0.0
	var moving := mouth+Vector3(0.16,0.12,-0.09)
	for item in prior:
		if item.size()!=View.AURORA_FIELDS:
			valid = false
			continue
		var id: int = item[0]
		valid = valid and captured.has(id) and not unique.has(id)
		unique[id] = true
		timing = timing and is_equal_approx(item[3],0.24+(id%17)*0.006)
		timing = timing and View.flight_position(item,mouth,0.0).is_equal_approx(item[1])
		timing = timing and View.flight_position(item,moving,1.0).is_equal_approx(moving)
		timing = timing and View.flight_position(item,moving,0.96).distance_to(moving)<0.17
		# Both curtains are open here, before the fold toward the nozzle.
		var lane: float = item[13]
		marked = marked and _dye_matches(item,1 if lane>0 else 2)
		var height: float = item[15]
		var a: Vector3 = View.flight_position(item,mouth,0.34)-item[14]
		var b: Vector3 = View.flight_position(item,mouth,0.40)-item[14]
		if lane>0:
			positive += 1
		wings = wings and absf(lane)<=(0.62 if low else 0.98) and height>0
		wings = wings and a.dot(item[6])*signf(lane)>=0.16*absf(lane)
		wave_min = minf(wave_min,a.dot(item[7]))
		wave_max = maxf(wave_max,a.dot(item[7]))
		travel = maxf(travel,absf((b-a).dot(item[7])))
	t.check(valid and unique.size()==prior.size(),"all flights are unique confirmed top IDs")
	t.check(marked,"charged curtains carry opposing ice marks without changing identity or dye")
	t.check(wings and absi(positive*2-prior.size())<=1,"balanced curtains leave the aim point open")
	t.check(wave_max-wave_min>0.05 and travel>0.006,"the crest moves during the open phase")
	t.check(timing,"original lift, lifetime and moving intake retained")
	g.eye.position = Vector3(5.95,5.35,1.85)
	g.eye.rotation = Vector3(-PI/2.0,0.0,0.0)
	var recharging := g._sweep(true)
	t.check(recharging>0 and g.view.flying>prior.size() and g.view._flights.back().size()<View.VORTEX_FIELDS,"held RMB during recharge stays ordinary")
	for item in g.view._flights.slice(prior.size()):
		marked = marked and _dye_matches(item,0)
	t.check(marked,"recharging scraps have no ice marks")
	t.check(g.view._flights.slice(0,prior.size())==prior,"a follow-up leaves the launched curtains intact")
	g.view.animate(0.70,moving)
	g.eye.position = Vector3(-5.95,5.35,-1.85)
	var burst := g._sweep(false,true)
	t.check(burst>0 and g.view.flying>0 and g.view._flights.back().size()>View.AURORA_FIELDS,"Q retains its independent trajectory")
	for item in g.view._flights:
		marked = marked and _dye_matches(item,0)
	t.check(marked,"shockwave scraps have no ice marks")
	for i in 4:
		g._sweep(false)
	t.check(g.view.flying<=View.CAP,"shared flight budget holds")
	g.view.animate(0.70,moving)
	t.check(g.view.flying==0 and g.field.live_count+g.tour.bin==starter.total(),"release drains with exact counts")
	var total := g.tour.bin
	g.free()
	return total

func _run() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("aurora-motion")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	var normal := _case(path.path_join("normal"),false)
	await process_frame
	var low := _case(path.path_join("low"),true)
	t.check(normal>0 and normal==low,"preset-independent collection")
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
