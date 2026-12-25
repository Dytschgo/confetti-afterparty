extends SceneTree
## How long the Midnight Express takes a steady player: walks to the nearest
## big heap, turns at a human rate, holds the vacuum, unloads when full.
## The same bot on the old floor (--old: everything lies there from the start)
## gives the scale. Uses the hall's own sweep, deliveries, bag and sale.
##   godot --headless --audio-driver Dummy --script res://verify/focused/express_pace.gd -- \
##     --save-dir=<new dir> [--old] [--ride] [--attend] [--motor=11]
## --attend turns to each train and opens the mail wagons, as the game asks.
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Hall = preload("res://game/scale/grand_tour.gd")
const STEP := 1.0/20.0
const TURN := 2.6
var t := Fixture.new("express-pace")
var hall: Hall
var clock := 0.0
var aim := Vector2.INF
var wait := 0.0
var think := 0.0
var marks: Array[String] = []
var steady := 0.0
var dry := 0.0
var shun := {}
var _key := Vector2i.ZERO
var attend := false
var called := 0.0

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
	var motor := int(Fixture.arg("motor")) if Fixture.arg("motor") else 11
	# Everything the shop sells, as in both reviewed saves.
	for item: Array in [["vacuum",1],["motor",motor],["bag",13],["pull",6],["speed",6],["wide",6],["walk",6],
			["sprint",6],["overdrive",6],["magnet",6],["find",6],["empty",6]]:
		for i: int in item[1]:
			j.kit.buy(item[0])
	hotel.settings.low_graphics = true
	hotel.settings.volume = 0.0
	j._select(10)
	set_meta("journey_session",j)
	hall = Hall.new()
	hall.automated = true
	root.add_child(hall)
	hall._resume()
	var field = hall.field
	var opening: int = field.floor_left()
	if "--old" in OS.get_cmdline_user_args():
		field.land_all()
	attend = "--attend" in OS.get_cmdline_user_args()
	if attend:
		hall.deliveries.show_node.attended = true
	var riding := "--ride" in OS.get_cmdline_user_args()
	var released: int = field.released
	var idle := 0.0
	var real := Time.get_ticks_msec()
	while field.live_count > 0 and clock < (float(Fixture.arg("debug")) if Fixture.arg("debug") else 900.0) and Time.get_ticks_msec()-real < 100000:
		clock += STEP
		var before: int = field.live_count
		steady += STEP
		if steady > 45.0:
			marks.append("stuck at %s aiming %s, bag %d" % [hall.eye.position,aim,hall.tour.bin])
			break
		if hall.deliveries:
			hall.deliveries.tick(STEP)
			hall.deliveries.show_node._process(STEP)
		if field.released != released:
			released = field.released
			marks.append("train %d at %.0f s with %.1fM on the floor" % [released,clock,field.floor_left()/1e6])
		hall.link.tick(STEP)
		if j.unloading():
			idle += STEP
			continue
		if hall.tour.bin >= hall.tour.capacity():
			# Walk to the counter and sell.
			if hall._near_station():
				hall._unload()
				marks.append("sale at %.0f s" % clock)
			else:
				_walk(Vector2(0,8.6))
			continue
		if attend and _attend():
			called += STEP
			steady = 0.0
			continue
		think -= STEP
		if think <= 0.0 or not aim.is_finite():
			think = 0.35
			aim = _heap()
		if aim.is_finite():
			_work(riding)
		else:
			idle += STEP
		hall._gather_scraps(STEP,true)
		if field.live_count < before:
			steady = 0.0
	t.check(field.live_count == 0,"the bot clears the hall (%d left)" % field.live_count)
	print("PACE opening=%.1fM total=%.0f s waiting=%.0f s called=%.0f s motor=%d ride=%s | %s" % [opening/1e6,clock,idle,called,motor,riding," | ".join(marks)])
	hall.free()
	await create_timer(0.3).timeout
	t.finish(self)

# Does what the goal line asks of a passenger. False leaves the bot to sweep.
func _attend() -> bool:
	var show = hall.deliveries.show_node
	var place: Vector2 = show.waypoint()
	if show._wave < 0 or not place.is_finite() or (show._seen and show.waiting_wagon() < 0):
		return false
	var here := Vector2(hall.eye.position.x,hall.eye.position.z)
	var ways := here.direction_to(place)
	hall.eye.rotation.y += clampf(wrapf(atan2(-ways.x,-ways.y)-hall.eye.rotation.y,-PI,PI),-TURN*STEP,TURN*STEP)
	hall.eye.rotation.x = move_toward(hall.eye.rotation.x,0.0,TURN*STEP)
	var wagon: bool = show.waiting_wagon() >= 0
	if (wagon and here.distance_to(place) > 5.5) or (not wagon and not show._in_line(show._wave,here)):
		_walk(place+(Vector2(0,4.5) if wagon else Vector2.ZERO))
	elif wagon and (-Vector2(hall.eye.basis.z.x,hall.eye.basis.z.z)).normalized().dot(ways) > 0.9:
		show._pull += 3.0*STEP
	return true

# The nearest square metre that is worth a stop.
func _heap() -> Vector2:
	var field = hall.field
	var here := Vector2(hall.eye.position.x,hall.eye.position.z)
	var bins := {}
	var tops := {}
	for c in field.cell_count:
		var n: int = field.remaining[c]
		if n:
			var key := Vector2i((field.centers[c]/1.2).round())
			bins[key] = bins.get(key,0)+n
			if not tops.has(key) or field.remaining[tops[key]] < n:
				tops[key] = c
	var best := Vector2.INF
	var score := INF
	var facing := Vector2.UP.rotated(-hall.eye.rotation.y)
	for key: Vector2i in bins:
		var p := Vector2(key)*1.2
		var away := here.distance_to(p)
		if shun.get(key,-1.0) > clock:
			continue
		var cost := away-1.2*facing.dot((p-here).normalized())-1.1*log(float(bins[key])+1.0)/log(10.0)
		if cost < score:
			score = cost
			best = field.centers[tops[key]]
			_key = key
	return best

func _walk(target: Vector2) -> void:
	var here := Vector2(hall.eye.position.x,hall.eye.position.z)
	# The hall's own walking map leads around tables, rails and counters.
	var turn: Vector2 = hall.field.paths.next_landmark(here,target) if hall.field.paths and here.distance_to(target) > 1.0 else target
	if not turn.is_finite() or turn.distance_to(here) < 0.05:
		turn = target
	var ways := here.direction_to(turn)
	var speed: float = hall.journey.kit.step(STEP,true,here.distance_to(target) > 5.0)
	var next: Vector2 = hall._step_position(here,ways*speed*STEP)
	if next.distance_to(here) < speed*STEP*0.3:
		# Slide around a table or a balustrade.
		next = hall._step_position(here,ways.rotated(1.2 if fmod(clock,6.0) < 3.0 else -1.2)*speed*STEP*1.4)
	hall.eye.position = Vector3(next.x,1.64+hall.field.footing(next),next.y)

func _work(riding: bool) -> void:
	var field = hall.field
	var here := Vector2(hall.eye.position.x,hall.eye.position.z)
	var away := here.distance_to(aim)
	var point := Vector3(aim.x,field.height(aim)*0.8+0.05,aim.y)
	var want: Vector3 = hall.eye.position.direction_to(point)
	var yaw := atan2(-want.x,-want.z)
	var pitch := clampf(asin(want.y),-1.2,0.6)
	hall.eye.rotation.y += clampf(wrapf(yaw-hall.eye.rotation.y,-PI,PI),-TURN*STEP,TURN*STEP)
	hall.eye.rotation.x = move_toward(hall.eye.rotation.x,pitch,TURN*STEP)
	if away > 2.2:
		_walk(aim)
	wait -= STEP
	while wait <= 0.0:
		wait += hall.tour.sweep_interval()*(0.34 if riding else 1.0)
		if hall.tour.bin >= hall.tour.capacity() or not field.live_count:
			break
		var got: int = hall._sweep(false)
		if got > 0:
			dry = 0.0
		else:
			dry += hall.tour.sweep_interval()
			if dry > 0.8 and away < 4.0:
				# Nothing comes from here. Try the next heap for a while.
				shun[_key] = clock+12.0
				dry = 0.0
				think = 0.0
		if Fixture.arg("debug") and fmod(clock,1.0) < STEP:
			print("%.1f at %s aim %s got %d power %d radius %.2f every %.3f reach %.1f bin %d" % [clock,here,aim,got,hall.tour.power(0),hall.tour.radius(),hall.tour.sweep_interval(),hall.tour.reach(),hall.tour.bin])
