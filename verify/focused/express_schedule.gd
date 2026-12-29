extends SceneTree
## The timetable of the Midnight Express, played through without a renderer:
## every train stays off the walking floor, unloads, and leaves empty, the clock
## only runs forward, and each goal fits its plate and names one job.
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Staged = preload("res://verify/fixtures/staged_skills.gd")
const Hall = preload("res://game/scale/grand_tour.gd")
const STEP := 0.1
var t := Fixture.new("express-schedule")
var hall: Hall
var show
var latest := 0.0
var backwards := 0.0
var trespass := ""
var goals := {}
var boards := {}

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var profile = load("res://game/campaign.gd").new()
	profile.open(Fixture.arg("save-dir"),true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819,profile.hotel_path)
	profile.check_hotel(hotel)
	var j := Journey.new()
	j.collection = true
	j.open(profile,hotel)
	j.begin()
	j.visited = 2047
	j.kit.cash = 475000000
	if not t.check(Staged.equipment(j,{"vacuum":1,"motor":9,"bag":12}),"fit Motor IX and Bag XII"):
		t.finish(self)
		return
	hotel.settings.low_graphics = true
	hotel.settings.volume = 0.0
	j._select(10)
	set_meta("journey_session",j)
	hall = Hall.new()
	hall.automated = true
	root.add_child(hall)
	hall._resume()
	show = hall.deliveries.show_node
	latest = show._time
	var field = hall.field
	t.check(show.trains.north.visible and not show.trains.freight.visible,"his train stands at Platform 1 on arrival")
	_play(20.0)
	t.check(not show.trains.north.visible,"his train leaves, the track is empty")
	var live: int = field.live_count
	for wave in 3:
		# Look at the counter while the bell rings: the train must wait.
		show.attended = true
		_stand(Vector2(0,2),Vector2(0,9))
		t.check(_lamps(false),"signals at stop before train %d" % wave)
		hall.deliveries.start()
		_play(6.0)
		t.check(_lamps(true),"signals clear for train %d" % wave)
		var train = show._coming(wave)
		t.check(not train.visible and hall.deliveries.active(),"train %d waits until the player looks" % wave)
		t.check(show.waypoint().is_finite() and "Platform" in show.goal(),"the arrow leads to train %d: %s" % [wave,show.goal()])
		if wave == 1:
			t.check(not show.looks_at(1),"nobody sees Platform 2 from the counter")
			_stand(Vector2(-7,-0.5),show.SIGHTS[1])
		else:
			_stand(Vector2(0,2),show.SIGHTS[wave])
		t.check(show.looks_at(wave),"train %d is in view" % wave)
		_play(1.0)
		t.check(train.visible and train.moving(),"train %d comes in before the player's eyes" % wave)
		_play(show.warning(wave)-show.HELD-1.7)
		t.check(train.visible and train.at == 0.0,"train %d stands before the first paper lands" % wave)
		if wave == 2:
			_mail(train)
		else:
			_play(show.seconds(wave)+0.8)
		t.check(not hall.deliveries.active() and field.released == wave+1,"train %d has unloaded" % wave)
		t.check(train.wagons.all(func(w: Dictionary) -> bool: return not w.load.visible),"every wagon of train %d is empty" % wave)
		if wave == 0:
			_play(4.0)
			t.check("Velvet Limited" in show.goal() and show.waypoint().is_finite(),"one whistle sends the player to the Velvet Limited")
			_play(show.CALL_SECONDS+1.0)
			t.check(not "Velvet" in show.goal(),"the call ends by itself")
		elif wave == 1:
			t.check("Rail Collector" in show.goal() and show.waypoint() == hall.ride.pos,"the second load points to the Rail Collector")
			_play(show.CALL_SECONDS+1.0)
		else:
			_play(20.0)
		t.check(not train.visible,"train %d has left" % wave)
	t.check(field.live_count == live and field.held_count == 0,"no piece lost or added")
	t.check(show.trains.north.visible and show.goal().begins_with("Clear the last"),"an empty train waits for the last scrap")
	# Sweep the whole floor away, as the last pull would.
	field.gather(hall.eye.position,field.live_count)
	hall.tour.removed = field.total
	_play(3.0)
	t.check(show.trains.north.moving() and show.goal().is_empty(),"the last train leaves when the hall is clean")
	_play(10.0)
	t.check(not show.trains.north.visible,"and is gone")
	t.check(trespass.is_empty(),"no train ever touches the walking floor %s" % trespass)
	t.check(backwards < 0.05,"the clock never runs backwards (%.2f min)" % backwards)
	var longest := ""
	for goal: String in goals:
		if goal.length() > longest.length():
			longest = goal
	t.check(goals.size() > 5 and longest.length() <= 45,"goals stay short: '%s'" % longest)
	for line: String in boards:
		t.check(line.length() <= 34,"board line fits: %s" % line)
	print("SCHEDULE goals ",goals.keys().filter(func(g: String) -> bool: return not g.begins_with("Clear") or g.contains("24M")))
	hall.free()
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

func _stand(at: Vector2, target: Vector2) -> void:
	hall.eye.position = Vector3(at.x,1.64,at.y)
	hall.eye.look_at(Vector3(target.x,1.64,target.y))

## The first mail wagon opens alone. The other three stay shut until vacuumed.
func _mail(train) -> void:
	_play(1.5)
	t.check(show.waiting_wagon() == -1 and show._opened == 1,"the first mail wagon opens by itself")
	_play(5.0)
	for turn: int in [1,2,3]:
		var wagon: Dictionary = train.wagons[3-turn]
		t.check(show.waiting_wagon() == turn and wagon.load.visible and hall.deliveries.active(),"mail wagon %d waits shut" % (turn+1))
		t.check(show.goal() == "Vacuum the lit wagon door: %d of 3" % turn,"the goal names wagon %d" % (turn+1))
		var door: Vector2 = show.waypoint()
		_stand(Vector2(door.x,-5.5),door)
		var lying: int = hall.field.floor_left()
		_play(1.0)
		t.check(show.waiting_wagon() == turn,"looking at wagon %d does not open it" % (turn+1))
		_press(true)
		_play(0.8)
		_press(false)
		t.check(show.waiting_wagon() == -1,"the vacuum opens wagon %d" % (turn+1))
		_play(3.2)
		t.check(hall.field.floor_left() > lying+3000000,"wagon %d pours out" % (turn+1))

func _press(down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	Input.parse_input_event(click)
	Input.flush_buffered_events()

func _lamps(go: bool) -> bool:
	var station = hall.room.map_view.station
	return station.clears.size() == 4 and station.clears.all(func(l: Node3D) -> bool: return l.visible == go) \
		and station.stops.all(func(l: Node3D) -> bool: return l.visible != go)

func _play(seconds: float) -> void:
	for i in roundi(seconds/STEP):
		if hall.field.live_count:
			hall.deliveries.tick(STEP)
		show._process(STEP)
		backwards = maxf(backwards,latest-show._time)
		latest = show._time
		goals[show.goal()] = true
		boards[hall.room.map_view.station.board.text] = true
		for train in show._all:
			for car: Node3D in train.cars:
				if not car.visible or not train.visible:
					continue
				for x: float in [-5.2,-2.6,0.0,2.6,5.2]:
					for z: float in [-1.45,1.45]:
						var reach := 1.0 if car.find_child("Load",true,false) == null else 0.49
						var p: Vector3 = car.global_transform*Vector3(x*reach,0,z)
						if hall.room.contains_player(Vector2(p.x,p.z)):
							trespass = "%s at %s" % [car.name,p]
