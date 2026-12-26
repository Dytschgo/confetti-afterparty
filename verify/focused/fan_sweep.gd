extends "res://verify/focused/boost_continuity.gd"
## Same disposable profile and physical input helpers as fan_stow. Stage the
## Lobby clear and a bare runway. Do not change the gust, fan IDs or landing.
const Stock = preload("res://game/ledger.gd")
const Club = preload("res://game/paper_field.gd")

func _initialize() -> void:
	super._initialize()
	t = Fixture.new("fan-sweep")

func _route() -> bool:
	_old_slot()
	var h = current_scene
	if not _choose(h.ui,"StartButton") or not _cross(h):
		return false
	var f = h.ledger.fields[1]
	if not t.check(f.fan_wake and not h.ledger.fan,"fresh connected run selected the wake"):
		return false
	var mask := PackedByteArray()
	mask.resize(f.points.size())
	mask.fill(0)
	for id in range(f.pile_begin,f.points.size()):
		mask[id] = 1
	f.restore(mask)
	h.journey.earn("remote")
	h.journey.earn("skate")
	h.rebuild_paper()
	var at := Club.FAN_PILE+Vector2(-0.7,0.8)
	h.ledger.position = Vector3(at.x,0,at.y)
	h.update_pose()
	_tap(KEY_E)
	# The pile is ahead and the runway behind, so the motor runs up first.
	t.check(h.fan_windup>0.0 and h.fan_time<=0.0,"motor runs up while the runway is out of view")
	for step in 160:
		if h.fan_time>0.0:
			break
		h._physics_process(DT)
	if not t.check(h.fan_time>0.0,"actual E starts fan"):
		return false
	var targets := {}
	for flight in h.paper.flies:
		targets[flight.id] = flight.target
	var flights := 80 if h.ledger.settings.low_graphics else 240
	for step in 172:
		if h.fan_time<=0.0:
			break
		h.paper.animate(DT)
		h._physics_process(DT)
	var landed: bool = targets.size()==flights and h.ledger.fan and h.paper.flies.is_empty() and f.left==240
	for id in targets:
		landed = landed and targets[id]==f.points[id]
	if not t.check(landed and Fixture.index_valid(f) and Fixture.tops_match(f),"flight endpoints and resting index agree"):
		return false
	var phase := Vector2.ZERO
	var spacing := INF
	for i in range(f.pile_begin,f.points.size()):
		var p: Vector2 = f.points[i]
		phase += Vector2.from_angle(p.y*TAU/0.69)
		for j in range(f.pile_begin,i):
			spacing = minf(spacing,p.distance_to(f.points[j]))
	t.check(phase.length()/240.0<0.1 and spacing>0.17,"no old 69 cm stripes or near-duplicates")
	var first: int = f.pile_begin
	if not _aim_hand(h,first):
		return false
	_mouse(true)
	h._physics_process(DT)
	_mouse(false)
	if not t.check(not f.alive[first] and f.left>=237 and h.ledger.bag==240-f.left,"one hand click at the natural slot"):
		return false
	var layout: PackedVector2Array = f.points.duplicate()
	var spent: PackedByteArray = f.alive.duplicate()
	var kept: int = f.left
	change_scene_to_file(HOTEL)
	await scene_changed
	await process_frame
	h = current_scene
	if not _choose(h.ui,"ResumeButton"):
		return false
	f = h.ledger.fields[1]
	if not t.check(h.ledger.room==1 and f.fan_wake and f.points==layout and f.alive==spent
			and h.ledger.bag==240-kept and f.left==kept,"cold Resume retains exactly the first cut and every remaining target"):
		return false
	# Staged poses, not a timed walk. Use actual hand radius, sight test,
	# nearest ID and bag, including the final single remaining scrap.
	var paid := 0
	for id in range(first+1,f.points.size()):
		if not f.alive[id]:
			continue # an earlier handful had it
		if h.ledger.bag_full():
			paid += h.journey.kit.unload()
		if not _aim_hand(h,id):
			return false
		if not id in h.ledger.take(h.floor_aim(),h.camera.global_position):
			return t.check(false,"hand failed to lift "+str(id))
	return t.check(f.left==0 and not h.ledger.lane_left() and paid+h.journey.kit.pending()==240,
			"all 240 worth one fresh dollar each before bonus, no Find")

func _aim_hand(h,id: int) -> bool:
	var l = h.ledger
	var f = l.fields[1]
	var point: Vector2 = f.points[id]
	var stance := point+Vector2.DOWN*1.6
	l.position = Vector3(stance.x,0,stance.y)
	l.yaw = 0
	l.pitch = -atan2(1.64,1.6)
	h.update_pose()
	var target: Vector2 = h.floor_aim()
	if l.level("vacuum") or not f.in_lane(point) or not f.access.open_floor(point) \
			or h.venue.furniture_at(stance,h.PLAYER_RADIUS) or target.distance_to(point)>0.001 \
			or not l.can_lift(target,h.camera.global_position):
		return t.check(false,"no clear standing hand shot "+str(id))
	return true

func _old_slot() -> void:
	var l := Stock.new()
	if not t.check(l.setup(4819,""),"classic ledger setup"):
		return
	l.room = 1
	l.remote = true
	var old := l.snapshot()
	old.erase("fan_wake")
	var f = l.fields[1]
	f.fan_wake = true
	l.restore(old)
	if not t.check(not f.fan_wake and l.fan_on(),"old pre-gust slots keep classic layout"):
		return
	f.remove(PackedInt32Array([f.pile_begin+40]),1)
	var partial := l.snapshot()
	var reopened := Stock.new()
	reopened.setup(4819,"")
	reopened.restore(partial)
	var other = reopened.fields[1]
	var same: bool = not partial.has("fan_wake") and not other.fan_wake and other.alive==f.alive
	for id in range(f.pile_begin,f.points.size()):
		var k: int = id-f.pile_begin
		var p := Vector2(-0.9+(k%16)*0.118,-7.5+floori(k/16.0)*0.69)+Vector2(sin(id*2.15),cos(id*6.31))*0.13
		same = same and other.points[id]==p
	t.check(same,"classic partial reopen keeps every original landing even under a removed ID")
