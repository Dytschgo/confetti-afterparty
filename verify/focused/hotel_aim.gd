extends "res://verify/focused/short_press.gd"
## Same isolated scene and real short-click path as short_press. Only fixtures
## reposition player/paper. Cue reads must not select, mutate or steer anything.
const Stock = preload("res://game/ledger.gd")

func _initialize() -> void:
	super._initialize()
	t = Fixture.new("hotel-aim")

func _ready_ring(g) -> bool:
	return g.aim_indicator.visible and g.aim_indicator.material_override == g._ready_ink

func _pose(g, p: Vector2, z := 1.6) -> void:
	g.ledger.position = Vector3(p.x,0,p.y+z)
	g.ledger.pitch = -atan2(1.64,z)
	g.ledger.yaw = 0
	g.update_pose()

func _settle(g) -> void:
	for i in ceili(g.ledger.cadence()/DT)+2:
		_frame(g)

func _trial_lift(g, tag: String, ready_now: bool, held := false) -> bool:
	var before: int = g.ledger.bag
	var ink = g.aim_indicator
	var pose: Transform3D = g.camera.global_transform
	var f = g.ledger.fields[g.ledger.room]
	var mask: PackedByteArray = f.alive.duplicate()
	_frame(g)
	var p: Vector2 = g.floor_aim()
	var lit := _ready_ring(g)
	if not t.check(ready_now==lit and g.camera.global_transform==pose and f.alive==mask
			and g.ledger.bag==before and (not ink.visible or g.flat(ink.position).is_equal_approx(p)),tag+" cue on exact aim ray, no mutation"):
		return false
	if held:
		_mouse(true)
	else:
		_click()
	_frame(g)
	_mouse(false)
	return t.check((g.ledger.bag>before)==lit and (f.alive!=mask)==lit and not _ready_ring(g),
		tag+" actual "+("lift, cue retired" if lit else "miss"))

# Deterministic operation bounds on untouched club paper, not timings.
# Each dry scan examines at most the IDs in its overlapping spatial bins.
func _bounds(l: Stock) -> void:
	var f = l.fields[1]
	l.bank = null
	for vac in [0,1]:
		l.levels.vacuum = vac
		var radius := l.radius()
		var maximum := 0
		var dry := 0
		var count := 0
		var queries := 0
		var ok := true
		for x in range(-11,12):
			for z in range(-9,10):
				var p := Vector2(x,z)
				var eye := Vector3(x,1.64,z+1.5)
				if not f.access.open_floor(p) or not f.clear_sight(eye,Vector3(x,0,z)):
					continue
				queries+=1
				var found := l.can_lift(p,eye)
				var ids: PackedInt32Array = f.exposed(p,radius,l._pickup_limit(),true,vac==0,Callable(),eye)
				ok = ok and found==(not ids.is_empty()) and l.can_lift(p,eye)==found
				if found:
					continue
				var first: Vector2i = f.key(p-Vector2.ONE*radius)
				var last: Vector2i = f.key(p+Vector2.ONE*radius)
				var candidates:=0
				for cx in range(first.x,last.x+1):
					for cy in range(first.y,last.y+1):
						var cell:=Vector2i(cx,cy)
						if f.bins.has(cell):
							candidates+=f.bins[cell].size()
				maximum=maxi(maximum,candidates)
				count+=candidates
				dry+=1
		print("CLUB radius=",radius," samples=",queries," misses=",dry," dry bin IDs total=",count," max=",maximum)
		t.check(ok and dry>0 and dry<queries and f.left==f.points.size(),"cold and repeated probe agree with ranked selection without removal")
	l.levels.vacuum = 0

func _model() -> void:
	# The legacy bank owns distant donor IDs even at a perfectly visible
	# point. The same real stock is selectable when the bank is detached.
	var l := Stock.new()
	if not t.check(l.setup(4819,"") and l.bank!=null,"legacy stock"):
		return
	l.room = 1
	var f = l.fields[1]
	var bank = l.bank
	_bounds(l)
	l.bank = bank
	var donor := -1
	for i in f.pile_begin:
		if l.bank.owns(i):
			donor=i
			break
	if not t.check(donor>=0,"real donor"):
		return
	var mask := PackedByteArray()
	mask.resize(f.points.size())
	mask[donor]=1
	f.restore(mask)
	var p: Vector2 = f.points[donor]
	t.check(not l.can_lift(p,Vector3.INF) and l.take(p).is_empty(),"bank-owned paper excluded")
	l.bank = null
	t.check(l.can_lift(p,Vector3.INF) and l.take(p).size()==1 and not l.can_lift(p,Vector3.INF),"loose legacy scrap appears once")
	mask[donor]=1
	f.restore(mask)
	t.check(l.can_lift(p,Vector3.INF),"restore same aim invalidates miss")
	l.packed_bag = (l.capacity()-l.bag)*l.PACKED_PER_SLOT-1
	t.check(not l.bag_full() and not l.can_lift(p,Vector3.INF) and l.take(p).is_empty(),"fractional space cannot carry one whole scrap")
	l.packed_bag = 0
	mask.fill(0)
	mask[f.pile_begin]=1
	f.restore(mask)
	p=f.points[f.pile_begin]
	t.check(not l.can_lift(p,Vector3.INF) and not l.take(p).size(),"locked fan pile")
	l.remote=true
	l.fan_on()
	p=f.points[f.pile_begin]
	t.check(l.can_lift(p,Vector3.INF) and l.take(p).size()==1,"settled fan target")
	# One surviving paper just beyond the station. Keep the same aim;
	# only the eye changes. A blocked candidate cannot light the ring.
	l.room=0
	f=l.fields[0]
	mask.resize(f.points.size())
	mask.fill(0)
	mask[0]=1
	p=Vector2(-5.7,7.8)
	f.points[0]=p
	f.heights[0]=0
	f.reindex()
	f.restore(mask)
	var clear_eye := Vector3(p.x,1.64,8.4)
	var hidden_eye := Vector3(p.x,1.64,4.25)
	t.check(l.can_lift(p,clear_eye) and not l.can_lift(p,hidden_eye) and not l.take(p,hidden_eye).size()
			and l.can_lift(p,clear_eye) and l.take(p,clear_eye).size()==1,"station clipping and same point eye change")

func _route() -> bool:
	await process_frame
	_model()
	var g=current_scene
	if not _choose(g.ui,"StartButton") or not _aim(g):
		return false
	var f = g.ledger.fields[0]
	for code in [KEY_ESCAPE,KEY_B]:
		_frame(g)
		_tap(code)
		t.check(not g.aim_indicator.visible,"menu removes the ring immediately")
		_tap(code)
		_frame(g)
		t.check(_ready_ring(g),"return recomputes ready ink")
	if not _trial_lift(g,"hand",true) or not _aim(g) or not _trial_lift(g,"hand recovery",false):
		return false
	_settle(g)
	if not _trial_lift(g,"held hand",true,true):
		return false
	_settle(g)
	# One top piece and one distant survivor. The larger real mouth can
	# lift a piece to the side without moving the sight onto it.
	var mask := PackedByteArray()
	mask.resize(f.points.size())
	mask[0]=1
	mask[1]=1
	f.points[0]=Vector2(0.73,4.0)
	f.heights[0]=0
	f.points[1]=Vector2(5,-5)
	f.heights[1]=0
	f.reindex()
	f.restore(mask)
	_pose(g,Vector2(0,4))
	if not _trial_lift(g,"off-paper hand",false) or not t.check(g.aim_indicator.visible and g.aim_indicator.material_override==g._idle_ink,"neutral sight on tile"):
		return false
	g.journey.kit.cash=400
	_tap(KEY_B)
	if not _choose(g.pages.shop,"Buy_vacuum"):
		return false
	_tap(KEY_B)
	if not _trial_lift(g,"wider mouth same ray",true):
		return false
	_settle(g)
	if not _trial_lift(g,"depleted stripe",false,true):
		return false
	_pose(g,Vector2(5,-5),g.VACUUM_REACH+0.5)
	if not _trial_lift(g,"out of range",false) or not t.check(not g.aim_indicator.visible,"no floor mark beyond reach"):
		return false
	_pose(g,Vector2(5,-5))
	var kit=g.journey.kit
	if not t.check(kit.deposit_hotel(kit.capacity()-kit.count,0),"stage full bag") or not _trial_lift(g,"full",false):
		return false
	t.check(not g.aim_indicator.visible,"full bag hidden")
	_pose(g,Vector2(-5.7,2.7))
	_tap(KEY_E)
	_frame(g)
	t.check(g.near_station() and g.floor_aim().is_finite() and g.ledger.unload_elapsed>=0 and not g.aim_indicator.visible,"unload hides mark on valid floor")
	for i in 190:
		_frame(g)
	if not t.check(kit.count==0,"actual sale") or not _cross(g):
		return false
	g.ledger.settings.low_graphics=true
	g.apply_graphics()
	g.journey.earn("remote")
	g.journey.earn("skate")
	if not _aim(g):
		return false
	g.fan_time=0.5
	if not _trial_lift(g,"fan in motion",false):
		return false
	t.check(not g.aim_indicator.visible,"fan lock hidden")
	_settle(g)
	g.fan_time=0
	g.ledger.fan_on()
	return _aim(g) and _trial_lift(g,"settled After Hours Low",true,true)
