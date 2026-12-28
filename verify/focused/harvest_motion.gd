extends SceneTree
## Rank-four RMB should change only the path of each confirmed scrap.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const View = preload("res://game/scale/view.gd")
var t := Fixture.new("harvest-motion")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _orbit(item: Array, mouth: Vector3, progress: float) -> Vector2:
	var delta: Vector3 = View.flight_position(item,mouth,progress)-item[14]
	return Vector2(delta.dot(item[6]),delta.dot(item[7]))

func _case(path: String, low: bool) -> int:
	var starter := Tour.new()
	starter.stage = 4
	starter.rank = 4
	starter.skills = [2,1,1]
	starter.medals = 15
	starter.root = path
	if not t.check(starter.save({}),"stage orbital contract"):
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
	if not t.check(amount>0 and prior.size()>10 and prior.size()<=View.CAP,"confirmed Harvest intake"):
		g.free()
		return -1
	var captured := {}
	var ranges := g.field.taken
	for i in range(0,ranges.size(),3):
		captured[ranges[i+1]+ranges[i+2]-1] = true
	var unique := {}
	var positive := 0
	var valid := true
	var arcs := true
	var timing := true
	var moving := mouth+Vector3(0.16,0.12,-0.09)
	for item in prior:
		if item.size() != View.HARVEST_FIELDS:
			valid = false
			continue
		var id: int = item[0]
		valid = valid and captured.has(id) and not unique.has(id)
		unique[id] = true
		timing = timing and is_equal_approx(item[3],0.24+(id%17)*0.006)
		timing = timing and View.flight_position(item,mouth,0.0).is_equal_approx(item[1])
		timing = timing and View.flight_position(item,moving,1.0).is_equal_approx(moving)
		timing = timing and View.flight_position(item,moving,0.96).distance_to(moving)<0.17
		# Undo the small per-ID lag to sample the same open part of the
		# orbit without any interpolation toward the socket.
		var lag: float = item[10]
		var a := _orbit(item,mouth,0.35+0.49*lag)
		var b := _orbit(item,mouth,0.41+0.49*lag)
		var lane: float = item[13]
		if lane > 0.0:
			positive += 1
		arcs = arcs and a.cross(b)*lane > 0 and b.length() > absf(lane)*0.39
		arcs = arcs and absf(lane) <= (0.43 if low else 0.67)
	t.check(valid and unique.size()==prior.size(),"every flight represents a unique confirmed top ID")
	t.check(arcs and absi(positive*2-prior.size())<=1,"balanced opposing orbits leave the centre open")
	t.check(timing,"launch, duration, closing distance and moving intake retained")
	# Move to fresh, dense faces so the switch checks do not depend on the
	# remaining depth in the thin carpet directly in front of spawn.
	g.eye.position = Vector3(5.95,4.7,1.85)
	g.eye.rotation = Vector3(-PI/2.0,0.0,0.0)
	var regular := g._sweep(false)
	var last_regular := g.view.flying
	t.check(regular>0 and last_regular>prior.size() and g.view._flights.back().size() < View.VORTEX_FIELDS,"LMB stays ordinary")
	g.eye.position = Vector3(-5.95,4.7,-1.85)
	var burst := g._sweep(false,true)
	t.check(burst>0 and g.view.flying>last_regular and g.view._flights.back().size()>View.HARVEST_FIELDS,"Q keeps its own trajectory")
	t.check(g.view._flights.slice(0,prior.size())==prior,"input switches leave launched paths intact")
	for i in 4:
		g._sweep(true)
	t.check(g.view.flying <= View.CAP,"all tools share the original flight budget")
	g.view.animate(0.70,moving)
	t.check(g.view.flying==0 and g.field.live_count+g.tour.bin==starter.total(),"release drains while preserving exact counts")
	var total := g.tour.bin
	g.free()
	return total

func _run() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("harvest-motion")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	var normal := _case(path.path_join("normal"),false)
	await process_frame
	var low := _case(path.path_join("low"),true)
	t.check(normal>0 and normal==low,"preset-independent collection")
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
