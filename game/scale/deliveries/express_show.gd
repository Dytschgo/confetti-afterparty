extends "res://game/scale/deliveries/show.gd"
## The timetable. His train leaves as the cleaner arrives. Then three trains
## bring paper, and each asks for something else: the midnight train unloads by
## itself, the goods train on the west track fills the lane of the Rail
## Collector, and the mail train opens one wagon and leaves the other three to
## the player's vacuum. An empty last train waits beside the exit until the hall is
## clean. No train comes in before the player has turned to its platform.
const Record = preload("res://game/campaign/activity_record.gd")
const Carriage = preload("res://game/scale/express_passage.gd")
const Trains = preload("res://game/scale/deliveries/express_trains.gd")
const Foley = preload("res://game/scale/deliveries/express_foley.gd")
const Recipe = preload("res://game/scale/deliveries/express_recipe.gd")
const Terminal = preload("res://game/scale/maps/express/terminal.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const WARNING := [8.4,8.0,8.4]
const SECONDS := [11.0,10.0,12.0]
const POUR := [5.2,6.4,2.4]
const BEAT := [2.1,1.8,3.0]
const PLATFORM := [1,2,1]
const MAIL := 2
## The train waits in the tunnel, with its lamp lit and the bell going, until
## the player looks. The longest wait keeps a player who will not from losing it.
const HELD := 1.85
const PATIENCE := 16.0
const VIEW := 0.76              # cosine of 40 degrees
## Where the eye should be for each arrival, and where to stand for the west one.
const SIGHTS := [Vector2(3.0,-15.0),Vector2(-24.0,-3.5),Vector2(3.0,-15.0)]
const WEST_SPOT := Vector2(-9.0,-0.5)
## A mail wagon opens after this much vacuuming at its door.
const PULL := 0.45
const PULL_REACH := 7.0
## The last scrap of a wagon has landed this long after its doors shut.
const TAIL := 3.2
const DOOR_WAIT := 20.0
## Share of the hall on the floor right after each load has landed.
const LOADS := [0.288,0.331,0.243,0.279]
const APART := 20.0
const Train = Trains.Train
const MIDNIGHT := 1440.0
const CLOCK_X := -7.43
const CALL_SECONDS := 45.0
var trains: Trains
var foley: Foley
var _map: Node3D
var _all: Array[Train] = []
var _released := 0
var _wave := -1
var _elapsed := 0.0
var _rung := 0
var _rolled := false
var _plans: Array = []      # [seconds left, Callable]
var _first := false
var _clean := false
var _time := MIDNIGHT-APART
var _shown := -1.0
var _board := ""
var _velvet_call := 0.0
var _collector_call := 0.0
var _passing := 0.0
var _waited := 0.0              # in the tunnel, or at the shut wagon
var _seen := false
var _opened := 0
var _pull := 0.0
## Seconds since the doors of each wagon opened, below 0 while they are shut.
## The clock of the delivery can wait for the player. Paper in the air cannot,
## so every open wagon runs on its own time until its last scrap is down.
var _open := PackedFloat32Array()
var _pouring: Train
var _pour := 0.0
## Off for the bots of the checks: nobody is there to look or to pull.
var attended := true

func setup(tour_host: Node3D, low_graphics: bool, reduced_motion: bool, started: int) -> void:
	super(tour_host,low_graphics,reduced_motion,started)
	name = "Timetable"
	var map: Node3D = host.room.map_view
	if not map or not map.has_method("lend_trains"):
		return
	_map = map
	_released = started
	attended = not host.automated
	trains = Trains.new()
	add_child(trains)
	trains.setup(map,low,calm)
	foley = Foley.new()
	add_child(foley)
	foley.setup(host)
	_all = [trains.north,trains.freight,trains.goods]
	_all.append_array(trains.stock)
	_clean = host.field.live_count == 0
	_gone = _clean
	if _clean:
		_passing = 14.0
	elif started == 0:
		_first = true
		trains.show_train(trains.north)
	else:
		trains.hide_train(trains.stock[0])
		if started >= 3:
			trains.show_train(trains.north)
	_time = _due()
	_signal(false)
	_tell()

func seconds(wave: int) -> float:
	return SECONDS[wave]

func warning(wave: int) -> float:
	return WARNING[wave]

func line(wave: int) -> String:
	return ["The midnight train brings 28 million pieces","The goods train brings 20 million pieces",
		"The mail train brings 24 million pieces"][wave]

func _coming(wave: int) -> Train:
	return trains.goods if wave == 1 else trains.freight

# ------------------------------------------------------------- The arrivals
func begin(wave: int) -> void:
	if not trains:
		return
	_wave = wave
	_released = wave+1
	_elapsed = 0.0
	_rung = 0
	_rolled = false
	_first = false
	_plans.clear()
	_velvet_call = 0.0
	_collector_call = 0.0
	_waited = 0.0
	_seen = false
	_opened = 0
	_pull = 0.0
	_signal(true)
	_see_off(_coming(wave))
	# A very quick cleaner can catch the train before it still in the station.
	trains.hide_train(trains.stock[0] if wave == 1 else trains.north)
	trains.hide_train(_coming(wave))
	if _pouring:
		trains.empty(_pouring)
	_pouring = _coming(wave)
	_pour = POUR[wave]
	_open.resize(_pouring.wagons.size())
	_open.fill(-1.0)
	trains.full(_pouring)

func advance(wave: int, t: float, _delta: float) -> void:
	if not trains:
		return
	var now := _held(wave,t*SECONDS[wave],_delta)
	_elapsed = now+WARNING[wave]
	_tell()
	if _rung < 4 and _elapsed > 0.15+_rung*0.62:
		_rung += 1
		foley.cue("bell",Vector3(CLOCK_X,7.9,-10.4),0.46)
	var train := _coming(wave)
	var mouth := Vector3(-26.0,4,-11.0) if wave == 1 else Vector3(12.0,4,-15.0)
	if not _rolled:
		trains.shine(train,smoothstep(0.5,1.9,_elapsed)*0.8)
	if _elapsed > HELD and not _rolled:
		_rolled = true
		foley.cue("whistle",mouth,0.74)
		train.visible = true
		train.roll(-15.0 if wave == 1 else -33.0,0.0,WARNING[wave]-1.0-1.9,true)
	for i in train.wagons.size():
		var open: float = now+1.0-i*BEAT[wave]
		if wave == MAIL:
			# From the far end towards the exit, each one by hand.
			var turn: int = train.wagons.size()-1-i
			open = now-turn*BEAT[MAIL] if turn < _opened else -1.0
		if open > 0.0 and _open[i] < 0.0:
			_open[i] = 0.0
			_door_sound(train,i)

# The open wagons, whatever the delivery waits for and also after its end.
func _spill(delta: float) -> void:
	if not _pouring:
		return
	var busy := _wave >= 0
	for i in _open.size():
		if _open[i] >= 0.0 and _open[i] < _pour+TAIL:
			_open[i] += delta
			trains.unload(_pouring,i,_open[i],_pour)
			busy = true
	if not busy:
		trains.empty(_pouring)
		_pouring = null

# Stops the clock of the delivery while it waits for the player. Returns the
# time to show: below 0 during the warning, then the seconds of unloading.
func _held(wave: int, now: float, delta: float) -> float:
	var gate := INF
	if not _seen:
		_waited += delta
		if not attended or _waited > PATIENCE or looks_at(wave):
			_seen = true
			_waited = 0.0
		else:
			gate = HELD-WARNING[wave]
	elif wave == MAIL and _opened < 4 and now >= _opened*BEAT[MAIL]:
		gate = _opened*BEAT[MAIL]
		_waited += delta
		_pull = minf(PULL,_pull+delta) if _pulling() else maxf(0.0,_pull-delta*2.0)
		# The first wagon stands behind the kiosk and shows how it works.
		# Nobody is asked for the next one while the goal line leads elsewhere.
		if not attended or _opened == 0 or _pull >= PULL or _waited > DOOR_WAIT or _led_away():
			_opened += 1
			_pull = 0.0
			_waited = 0.0
	if now <= gate:
		return now
	host.deliveries.clock -= now-gate
	# One stroke of the bell every few seconds until the player has looked.
	if not _seen and fmod(_waited,3.6) < delta and _rung >= 3:
		foley.cue("bell",Vector3(CLOCK_X,7.9,-10.4),0.7,0.31)
	return gate

func _led_away() -> bool:
	return host.arcade != null and host.arcade.guiding()

## The player faces this platform and nothing solid is in between.
func looks_at(wave: int) -> bool:
	var eye: Node3D = host.eye
	var here := Vector2(eye.global_position.x,eye.global_position.z)
	var ahead := -eye.global_basis.z
	return _in_line(wave,here) and Vector2(ahead.x,ahead.z).normalized().dot(here.direction_to(SIGHTS[wave])) > VIEW

# The west track shows through the opening of the west wing only.
static func _in_line(wave: int, here: Vector2) -> bool:
	if wave != 1:
		return absf(here.x) < 12.4
	if here.x < -12.4:
		return true
	if here.x > 9.0:
		return false
	var to: Vector2 = SIGHTS[1]
	var z := lerpf(here.y,to.y,(here.x+12.4)/(here.x-to.x))
	return z > -4.2 and z < 3.2

func _door(turn: int) -> Vector2:
	return Vector2(Recipe.DOORS[3-turn],-10.0)

func _pulling() -> bool:
	return host._suction_down() and _at_door()

## Near enough to pull the lit door open, and looking at it. The arrow over the
## door goes out where the vacuum begins to work.
func _at_door() -> bool:
	var eye: Node3D = host.eye
	var here := Vector2(eye.global_position.x,eye.global_position.z)
	var ahead := -eye.global_basis.z
	var door := _door(_opened)
	return here.distance_to(door) < PULL_REACH \
		and Vector2(ahead.x,ahead.z).normalized().dot(here.direction_to(door+Vector2(0,-3.0))) > 0.86

## The mail wagon that waits for the vacuum now, or -1.
func waiting_wagon() -> int:
	return _opened if _wave == MAIL and _seen and _opened > 0 and _opened < 4 and _elapsed-WARNING[MAIL] >= _opened*BEAT[MAIL]-0.05 else -1

## The wagon the goal line names, for the board: 1 to 3.
func _wagon() -> int:
	var next := waiting_wagon()
	return clampi(next if next > 0 else _opened-1,1,3)

func _door_sound(train: Train, index: int) -> void:
	var x: float = train.engine_x()-train.heading*train.offsets[index+1]*train.size
	var at: Vector3 = train.transform*Vector3(x,2.0,1.0)
	foley.cue("couple",at,0.5,1.15)
	foley.cue("paper",at,0.9,0.62)

func finish(wave: int) -> void:
	if not trains:
		return
	_wave = -1
	_tell()
	_signal(false)
	trains.lure(-1,0.0)
	if wave == 0:
		_plan(2.6,_leave.bind(trains.freight,28.0,7.5))
		_plan(3.4,_call_velvet)
		_plan(9.0,_clear_sidings)
	else:
		_plan(3.0,_leave.bind(_coming(wave),-15.0 if wave == 1 else 28.0,7.0))
		if wave == 1:
			_collector_call = CALL_SECONDS
		elif host.field.live_count:
			_plan(11.0,_last_train)

func _leave(train: Train, distance: float, time: float) -> void:
	if not train.visible:
		return
	train.roll(train.at,distance,time,false)
	foley.cue("steam",train.transform*Vector3(train.engine_x(),3.0,0),0.55,0.9)

func _clear_sidings() -> void:
	# Platform 2 has to be free. The Velvet Limited stays where it is.
	_leave(trains.stock[0],-15.0,7.0)

func _last_train() -> void:
	trains.north.visible = true
	trains.north.roll(-33.0,0.0,7.0,true)
	_signal(true)

func _call_velvet() -> void:
	if host.service and not host.service.claimed:
		_velvet_call = CALL_SECONDS
		foley.cue("whistle",Vector3(Plan.EXPRESS_SERVICE.x,2.5,Plan.EXPRESS_SERVICE.y),0.40,1.08)

# Empty goods trains still at a platform pull out before anything else moves.
func _see_off(except: Train = null) -> void:
	for train: Train in [trains.freight,trains.goods]:
		if train != except and train.visible and not train.moving():
			_leave(train,28.0 if train == trains.freight else -15.0,7.5)

## The last train has cleared the platform.
var _gone := false

func _farewell() -> void:
	foley.cue("whistle",Vector3(-6,4,-15),0.74)
	_signal(true)
	_leave(trains.north,33.0,9.0)
	_plan(5.5,func() -> void:
		_gone = true
		_tell())
	_see_off()
	# The last scrap can go before the empty train is in. Then it runs through.
	_passing = 40.0 if trains.north.visible else 0.5

func _plan(delay: float, act: Callable) -> void:
	_plans.append([delay,act])

# ---------------------------------------------------------- Between arrivals
func _process(delta: float) -> void:
	if not trains or not is_instance_valid(host):
		return
	foley.tick(delta)
	if not host.playing:
		# A game of the hall pauses the floor in plain sight. What is in the air lands.
		if host.arcade and host.arcade.active():
			_spill(delta)
		return
	if _first:
		_passing += delta
		if _passing > 4.5 or (host.tour.removed > 0 and _passing > 1.5):
			_first = false
			foley.cue("whistle",Vector3(-8,4,-15),0.66,0.97)
			_leave(trains.north,33.0,10.0)
	if not _clean and host.field.live_count == 0:
		_clean = true
		_plans.clear()
		_velvet_call = 0.0
		_collector_call = 0.0
		_plan(1.6,_farewell)
	elif _clean and _plans.is_empty() and not trains.north.moving():
		# A clean station keeps one night train passing now and then.
		_passing -= delta
		if _passing <= 0.0:
			_passing = 55.0
			trains.north.visible = true
			trains.north.roll(-33.0,33.0,17.0,false)
			trains.north.steady = true
	for i in range(_plans.size()-1,-1,-1):
		_plans[i][0] -= delta
		if _plans[i][0] <= 0.0:
			var act: Callable = _plans[i][1]
			_plans.remove_at(i)
			act.call()
	_velvet_call = maxf(0.0,_velvet_call-delta)
	_collector_call = 0.0 if host.ride.mounted else maxf(0.0,_collector_call-delta)
	if host.service and host.service.claimed:
		_velvet_call = 0.0
	_run(delta)
	_spill(delta)
	if _wave == MAIL:
		var next := waiting_wagon()
		trains.lure(3-next if next >= 0 else -1,_waited,_pull/PULL,next >= 0 and _at_door())
	_time = lerpf(_time,_due(),1.0-exp(-delta*2.2))
	if absf(_time-_shown) > 0.04:
		_shown = _time
		Terminal.set_clock(_map.station.hour_hand,_map.station.minute_hand,_time)
		_tell()

func _run(delta: float) -> void:
	var loudest := 0.0
	var where := Vector3.ZERO
	for train: Train in _all:
		if not train.visible:
			continue
		var was: float = train.speed
		var arrived: bool = train.tick(delta)
		if train.speed > loudest:
			loudest = train.speed
			where = train.transform*Vector3(clampf(train.engine_x(),-14.0,14.0),1.0,0.0)
		if arrived:
			if absf(train.at) > 12.0:
				trains.hide_train(train)
				_signal(false)
			else:
				_signal(_wave >= 0)
				foley.cue("steam",train.transform*Vector3(train.stop,2.5,0),0.6)
		elif train.moving() and train.braking() and was > 3.4 and train.speed <= 3.4:
			foley.cue("brake",train.transform*Vector3(train.stop,1.0,0),0.5,0.8)
		if train.halo and (train.moving() or train == trains.north):
			trains.shine(train,1.0 if train.moving() else 0.55)
	foley.roll(where,loudest)
	var north: Node3D = trains.north
	if north.visible:
		var tail: float = north.engine_x()+5.2
		_map.reflect_coaches(fposmod(north.engine_x(),10.3),Vector2(tail,tail+20.6))
	else:
		_map.reflect_coaches(0.0,Vector2.ZERO)

func _signal(go: bool) -> void:
	for lens in _map.station.stops:
		lens.visible = not go
	for lens in _map.station.clears:
		lens.visible = go

# ---------------------------------------------------- Clock, board and goals
## Pieces to clear before the next train, or the last scrap once all are in.
func _left() -> int:
	var field = host.field
	if _released < field.waves:
		return maxi(0,field.floor_left()-int(field.total*field.recipe.trigger(_released)))
	return field.live_count

# The first train is due at midnight, the next ones twenty minutes apart, and
# the last one leaves at one. The hands move with the cleaning, never back.
func _due() -> float:
	if _wave >= 0:
		return MIDNIGHT+APART*_wave
	if _clean:
		return MIDNIGHT+60.0
	var field = host.field
	var floor_after: float = field.total*LOADS[_released]
	if _released < field.waves:
		floor_after -= field.total*field.recipe.trigger(_released)
	return MIDNIGHT+APART*_released-(APART-1.0)*clampf(_left()/maxf(1.0,floor_after),0.0,1.0)-0.4

# The board gives the hour each train is due, and when the last one leaves. The clock
# beside it gets there with the cleaning. What is left to do stands on the HUD.
func _tell() -> void:
	var words := ""
	if _clean:
		words = "LAST TRAIN   ·   DEPARTED" if _gone else "LAST TRAIN   ·   DEPARTING"
	elif _wave >= 0:
		var stopped: bool = _elapsed >= WARNING[_wave]-1.0
		words = "PLATFORM %d   ·   ARRIVING" % PLATFORM[_wave]
		if stopped and _wave == MAIL:
			words = "PLATFORM %d   ·   WAGON %d OF 3" % [PLATFORM[_wave],_wagon()]
		elif stopped:
			words = "PLATFORM %d   ·   UNLOADING" % PLATFORM[_wave]
	else:
		words = ["PLATFORM 1   ·   DUE 12:00","PLATFORM 2   ·   DUE 12:20",
			"PLATFORM 1   ·   DUE 12:40","LAST TRAIN   ·   DEPARTS 1:00"][_released]
	if words != _board:
		_board = words
		_map.station.board.text = words

## Once all three games are won, the arcade owns the prize and its route.
## A lingering call would send the player back after they put it off.
func _calling_velvet() -> bool:
	return _velvet_call > 0.0 and (not host.arcade or host.arcade._mask != Record.ALL)

## One job at a time for the goal line. Empty leaves the usual text.
func goal() -> String:
	if not trains or _clean:
		return ""
	if _wave >= 0:
		return _arrival_goal()
	if _calling_velvet():
		var won: int = Record.count_done(host.arcade._mask) if host.arcade else 0
		return "Velvet Limited: 3 games, %s   %d/3" % [REWARD,won]
	if _collector_call > 0.0:
		return COLLECT
	var left := _left()
	var count: String = "%dM" % ceili(left/1e6) if left >= 1000000 else host.short_count(left).replace(".0k","k")
	return ["Clear %s: the midnight train comes","Clear %s: the goods train comes",
		"Clear %s: the mail train comes","Clear the last %s"][_released] % count

func _arrival_goal() -> String:
	if not _seen:
		return "Go and look at Platform 2: train coming" if _wave == 1 else "Turn to Platform 1: train coming"
	if _elapsed < WARNING[_wave]-1.0:
		return ["Get ready to sweep: the midnight train","Goods train: be ready for the Rail Collector",
			"Mail train: vacuum its 3 wagon doors"][_wave]
	if _wave == 0:
		return "Sweep up the midnight train's load"
	if _wave == 1:
		return COLLECT
	var next := waiting_wagon()
	if next > 0:
		return "Vacuum the lit wagon door: %d of 3" % next
	return "The mail train opens its first wagon" if _opened < 2 else "Wagon %d of 3 is unloading" % (_opened-1)

const REWARD := "+50% suction"
const COLLECT := "Board the Rail Collector: 3x suction"
## For the goal line once all three games are won and the prize waits.
const PRIZE := "Take the "+Carriage.REWARD_NAME+": "+REWARD

## The driver of the Rail Collector gets the jobs of an arrival too, except
## the one to climb aboard.
func riding_goal() -> String:
	if not trains or _clean or _wave < 0:
		return ""
	var job := _arrival_goal()
	return "" if job == COLLECT else job

## Where the goal line points, or infinity when it has no single place.
func waypoint() -> Vector2:
	if not trains or _clean:
		return Vector2.INF
	if _wave >= 0:
		if not _seen:
			var here := Vector2(host.eye.global_position.x,host.eye.global_position.z)
			return SIGHTS[_wave] if _in_line(_wave,here) else WEST_SPOT if _wave == 1 else Vector2(0,-6)
		if waiting_wagon() >= 0:
			return Vector2.INF if _at_door() else _door(_opened)
		if _wave == 1 and _elapsed >= WARNING[1]-1.0 and not host.ride.mounted:
			return host.ride.pos
	elif _calling_velvet():
		return host.arcade.next_game_waypoint() if host.arcade else Plan.EXPRESS_SERVICE
	elif _collector_call > 0.0:
		return host.ride.pos
	return Vector2.INF
