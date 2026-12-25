extends "res://verify/focused/boost_continuity.gd"
## Real held input on isolated synthetic kit levels. Reposition the hotel
## camera over surviving paper, so density cannot set the measured rate.

func _initialize() -> void:
	super._initialize()
	t = Fixture.new("held-rate")

func _point(g, hotel: bool) -> bool:
	if not hotel:
		g.eye.position = Vector3(-3,1.64+g.field.footing(Vector2(-3,-3)),-3)
		g.eye.rotation = Vector3(-1.1,0,0)
		return true
	var l = g.ledger
	var field = l.fields[0]
	for i in field.points.size():
		var p: Vector2 = field.points[i]
		if not field.alive[i] or absf(p.x)>=8:
			continue
		# From the south, or from the north where furniture stands in the way.
		for side in [1.0,-1.0]:
			var stand := p+Vector2(0,1.6*side)
			if stand.y < -7.2 or stand.y > 8.9 or g.venue.furniture_at(stand,g.PLAYER_RADIUS):
				continue
			l.position = Vector3(stand.x,0,stand.y)
			l.yaw = 0.0 if side > 0.0 else PI
			l.pitch = -atan2(1.64,1.6)
			g.update_pose()
			if g.floor_aim().distance_to(p)<0.12:
				return true
	return false

func _hold(g, hotel: bool, motor: int, speed: int) -> void:
	var k = g.journey.kit
	k.levels.motor = motor
	k.levels.speed = speed
	for tick in 14:
		g._physics_process(DT)
	var expected: float = k.cadence()/DT
	var displayed := roundi(k.cadence()*1000)
	var events := []
	var exact := true
	var label := "%s %d/%d %d ms"%["Lobby" if hotel else "Hall",motor,speed,displayed]
	_mouse(true)
	for tick in 270:
		if not _point(g,hotel):
			break
		var before: int = k.count
		g._physics_process(DT)
		if k.count>before:
			exact = exact and absf(tick-events.size()*expected)<1.0
			events.append(tick)
			if events.size()==21:
				break
	_mouse(false)
	print("CADENCE ",label," ",events)
	t.check(events.size()==21 and events[0]==0 and exact and absf(events[20]-20*displayed*0.06)<=1.0,
			label+" held within one tick over 20 intervals")

func _interrupt(g, hotel: bool, kind: String) -> void:
	var k = g.journey.kit
	k.levels.motor = 2
	k.levels.speed = 2
	for tick in 14:
		g._physics_process(DT)
	_mouse(true)
	var before: int = k.count
	_point(g,hotel)
	g._physics_process(DT)
	var first: int = k.count
	if kind=="edge":
		# Release + re-press between two physics ticks.
		_mouse(false)
		_mouse(true)
	elif kind=="menu":
		_tap(KEY_ESCAPE)
		t.check(g.mode!="play" if hotel else not g.playing,"opened menu during hold")
		_tap(KEY_ESCAPE)
		t.check(g.mode=="play" if hotel else g.playing,"resumed from menu")
	if kind=="miss":
		if hotel:
			g.ledger.pitch = 0.7
			g.update_pose()
		else:
			g.eye.rotation.x = 0.7
		for tick in 8:
			g._physics_process(DT)
		t.check(k.count==first,"no intake while looking up")
	var full := false
	for tick in 10:
		_point(g,hotel)
		g._physics_process(DT)
		if k.count>first:
			full = is_equal_approx(g.collect_wait if hotel else g.cooldown,k.cadence())
			break
	_mouse(false)
	t.check(first>before and full,("Lobby " if hotel else "Hall ")+kind+" leaves a full interval after first new pickup")

func _route() -> bool:
	var h = current_scene
	if not _choose(h.ui,"StartButton"):
		return false
	var k = h.journey.kit
	k.cash = 100000
	if not k.buy("vacuum"):
		return false
	for hotel in [true,false]:
		if not hotel and (not _cross(h) or not _cross(h) or not await _arrive(HALL)):
			return false
		var g = current_scene
		if not hotel:
			g.journey.kit.former_capacity = 100000
		_hold(g,hotel,2,0)
		_hold(g,hotel,2,2)
		_hold(g,hotel,3,4)
		for kind in ["edge","miss","menu"]:
			_interrupt(g,hotel,kind)
	return true
