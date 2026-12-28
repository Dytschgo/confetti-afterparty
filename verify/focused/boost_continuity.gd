extends "res://verify/focused/connected_effects.gd"
## Isolated paid kit, staged archive and clear masks. Exercise live controls,
## door saves, a cold title Resume and the same still-active belt in both hosts.
const HALL := "res://game/scale/grand_tour.tscn"
const HOTEL := "res://main.tscn"
const DT := 1.0/60.0
var active_ticks := 0

func _initialize() -> void:
	t = Fixture.new("boost-continuity")
	# Freeze automatic gameplay steps across scene loads. Advance by explicit ticks.
	scene_changed.connect(func(): current_scene.set_physics_process(false))
	super._initialize()

func _run() -> void:
	change_scene_to_file(HOTEL)
	await scene_changed
	await process_frame
	t.check(await _route(),"complete boost round trip")
	_mouse(false)
	_physical(KEY_W,false)
	_physical(KEY_SHIFT,false)
	if current_scene:
		current_scene.process_mode = Node.PROCESS_MODE_DISABLED
		for player: AudioStreamPlayer in current_scene.find_children("*","AudioStreamPlayer",true,false):
			player.stop()
		current_scene.queue_free()
	await process_frame
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)

func _physical(code: Key, down: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = down
	Input.parse_input_event(key)
	Input.flush_buffered_events()

func _position(g) -> Vector2:
	var pos: Vector3 = g.ledger.position if g.journey.current<2 else g.eye.position
	return Vector2(pos.x,pos.z)

func _walk(g, label: String) -> void:
	var k = g.journey.kit
	var initial: float = k.stride.stamina
	_physical(KEY_W,true)
	var start := _position(g)
	g._physics_process(DT)
	var at := _position(g)
	_physical(KEY_SHIFT,true)
	for i in 6:
		g._physics_process(DT)
	_physical(KEY_SHIFT,false)
	_physical(KEY_W,false)
	active_ticks += 7
	_clock(k,label)
	var walk := start.distance_to(at)/DT
	var sprint := at.distance_to(_position(g))/(6*DT)
	t.check(absf(walk-4.73)<0.001 and absf(sprint-6.93)<0.001,
			label+" Quick Step II / Second Wind II m/s: %.3f, %.3f"%[walk,sprint])
	t.check(k.stride.active and is_equal_approx(k.stride.stamina,initial-0.025),
			label+" sprint draws 100 ms from a four-second tank")

func _clock(k, label: String) -> void:
	for id in ["overdrive","magnet"]:
		var seconds := 21.0 if id=="overdrive" else 22.0
		var duration := 5.0 if id=="overdrive" else 4.0
		var slot: Dictionary = k.belt.slot(id)
		t.check(is_equal_approx(slot.seconds,maxf(0.0,seconds-active_ticks*DT))
				and is_equal_approx(slot.active_seconds,maxf(0.0,duration-active_ticks*DT)),
				label+" "+id+" uses gameplay time only")

func _gear(g, label: String) -> void:
	var k = g.journey.kit
	var hotel: bool = g.journey.current<2
	var stats = g.ledger if hotel else g.tour
	var cadence: float = stats.cadence() if hotel else stats.sweep_interval()
	var radius: float = stats.radius() if hotel else g._brush_radius(false)
	var shock_radius: float
	if hotel:
		stats.shock_active = true
		shock_radius = stats.radius()
		t.check(stats._pickup_limit()==7800,label+" Q limit excludes C")
		stats.shock_active = false
		t.check(stats._pickup_limit()==1138,label+" C II hotel brush")
	else:
		shock_radius = g._shock_radius()
	t.check(stats.kit==k and k.power()==650 and k.machine()==0 and stats.capacity()==125015
			and is_equal_approx(cadence,0.19/2.66),label+" Motor III, Fast Motor IV and Skate capacity")
	t.check(is_equal_approx(radius,0.74+0.32+0.45+0.8+0.6) and is_equal_approx(shock_radius,4.95),
			label+" Impeller, Magnet I and Gravity Lens apply once")
	var belt: Dictionary = k.belt.snapshot()
	_tap(KEY_C)
	_tap(KEY_X)
	t.check(belt==k.belt.snapshot(),label+" repeated activations cannot refresh")

func _cadence(h) -> void:
	# Retarget between productive draws so the sparse hotel never limits rate.
	var l = h.ledger
	var field = l.fields[0]
	var events := []
	_mouse(true)
	for tick in 19:
		var before: int = l.bag
		for i in field.points.size():
			var p: Vector2 = field.points[i]
			if field.alive[i] and absf(p.x)<6 and absf(p.y)<6 and not h.venue.furniture_at(p+Vector2.DOWN*1.6,h.PLAYER_RADIUS):
				l.position = Vector3(p.x,0,p.y+1.6)
				l.yaw = 0
				l.pitch = -atan2(1.64,1.6)
				h.update_pose()
				if h.floor_aim().distance_to(p)<0.12:
					break
		h._physics_process(DT)
		if l.bag>before:
			events.append(tick)
	_mouse(false)
	t.check(events==[0,5,9,13,18],"Fast Motor IV holds fractional hotel cadence "+str(events))

func _same(g, saved: Dictionary, label: String) -> void:
	var k = g.journey.kit
	var state: Dictionary = k.belt.snapshot()
	t.check(k.count==saved.count and k.levels==saved.levels and state.charge==saved.belt.charge
			and is_equal_approx(state.recovery,saved.belt.recovery),label+" same bag, levels, Q charge and recovery")
	for id in ["overdrive","magnet"]:
		t.check(state.fired[id]==saved.belt.fired[id] and is_equal_approx(state.timers[id],saved.belt.timers[id]),
				label+" unchanged "+id+" tier and timer")

func _route() -> bool:
	var h = current_scene
	if not _choose(h.ui,"StartButton"):
		return false
	var j = h.journey
	var k = j.kit
	k.cash = 100000
	for id in ["vacuum","motor","motor","motor","wide","speed","speed","speed","speed","bag",
			"walk","walk","sprint","sprint","shock","overdrive","overdrive","magnet"]:
		if not t.check(k.buy(id),"fit "+id):
			return false
	for id in ["skate","impeller","lens"]:
		if not t.check(j.earn(id),"stage archive "+id):
			return false
	_cadence(h)
	_tap(KEY_C)
	_tap(KEY_X)
	_gear(h,"Lobby")
	h.ledger.position = Vector3(0,0,5)
	h.ledger.yaw = 0
	_walk(h,"Lobby")
	var saved: Dictionary = k.snapshot()
	var stamina: float = k.stride.stamina
	if not _cross(h):
		return false
	_same(h,saved,"club door")
	t.check(is_equal_approx(stamina,k.stride.stamina),"no stamina refill into club")
	_gear(h,"club")
	_walk(h,"club")
	# Stage a charged shot after the cadence check. Travel with it still stored.
	k.belt.grant_shock()
	saved = k.snapshot()
	stamina = k.stride.stamina
	if not _cross(h) or not await _arrive(HALL):
		return false
	var g = current_scene
	_same(g,saved,"Ballroom door")
	t.check(is_equal_approx(stamina,g.journey.kit.stride.stamina),"no stamina refill into Ballroom")
	_gear(g,"Ballroom")
	_walk(g,"Ballroom")
	g.eye.position = Vector3(-3,1.64+g.field.footing(Vector2(-3,-3)),-3)
	g.eye.rotation = Vector3(-1.1,0,0)
	var live: int = g.field.live_count
	var bag: int = k.count
	_tap(KEY_Q)
	t.check(g.cast.requested==7800 and k.count-bag==7800 and live-g.field.live_count==7800,
			"dense Q excludes active C and honors 650 × 12, requested "+str(g.cast.requested))
	t.check(k.belt.charge==0 and is_equal_approx(k.belt.slot("shock").seconds,0.6),"one cast starts Q recovery")
	_mouse(true)
	var events := []
	for tick in 19:
		var previous: int = k.count
		g._physics_process(DT)
		if k.count>previous:
			events.append(tick)
	active_ticks += 19
	_clock(k,"held sweep")
	_mouse(false)
	t.check(events==[0,5,9,13,18] and k.belt.charge==5,"Ballroom cadence and charges "+str(events))
	saved = k.snapshot()
	stamina = k.stride.stamina
	_tap(KEY_ESCAPE)
	if not _choose(g.pages.menus,"TitleButton") or not await _arrive(HOTEL):
		return false
	if not _choose(current_scene.ui,"ResumeButton") or not await _arrive(HALL):
		return false
	g = current_scene
	t.check(g.journey!=j and g.journey.current==2,"cold Resume recreates connected Ballroom")
	_same(g,saved,"cold Resume")
	var resumed = g.journey.kit.stride
	t.check(not resumed.active and is_equal_approx(stamina,resumed.stamina),
			"Second Wind cold Resume %.6f -> %.6f, input released"%[stamina,resumed.stamina])
	t.check(is_equal_approx(resumed.snapshot().delay,11*DT) and not resumed.exhausted,
			"19 of 30 recovery-delay ticks elapsed before saving")
	_gear(g,"cold Resume")
	_walk(g,"cold Resume")
	k = g.journey.kit
	saved = k.snapshot()
	stamina = k.stride.stamina
	_tap(KEY_ESCAPE)
	if not _choose(g.pages.menus,"OtherRoomsButton") or not _choose(g.pages.menus,"Visit0") or not await _arrive(HOTEL):
		return false
	h = current_scene
	_same(h,saved,"Lobby shortcut")
	t.check(is_equal_approx(stamina,h.journey.kit.stride.stamina),"no stamina refill via shortcut")
	_gear(h,"Lobby shortcut")
	_walk(h,"Lobby shortcut")
	# Advance the two active edges and their different cooldowns on the real
	# gameplay clock, in 100ms steps with a final partial step at each edge.
	k = h.journey.kit
	for edge in [240,300,1260,1320]:
		while active_ticks < edge:
			var steps := mini(6,edge-active_ticks)
			h._physics_process(steps*DT)
			active_ticks += steps
		_clock(k,"Lobby tick "+str(edge))
		t.check(k.belt.ready("overdrive")==(edge>=1260) and k.belt.ready("magnet")==(edge>=1320)
				and k.belt.charge==5 and not k.belt.ready("shock"),"only the elapsed cooldown rearms at "+str(edge))
		if edge==240:
			t.check(is_zero_approx(k.belt.radius_bonus()) and k.belt.pull_limit(650)==1138,"X expires before C")
		if edge==300:
			t.check(k.belt.pull_limit(650)==650,"C expires at five active seconds")
	_tap(KEY_C)
	_tap(KEY_X)
	_gear(h,"rearmed")
	if h.journey.current!=0:
		return false
	# Spend the full four-second tank, then rest for 200 ms. A second
	# cold Resume from the Lobby must honour the remaining lockout.
	for i in 240:
		k.step(DT,true,true)
	for i in 12:
		k.step(DT,false,false)
	t.check(k.stride.exhausted and k.stride.stamina==0.0,"stage exhausted Second Wind")
	_tap(KEY_ESCAPE)
	if not _choose(h.pages.menus,"TitleButton") or reload_current_scene()!=OK:
		return false
	await scene_changed
	await process_frame
	h = current_scene
	if not _choose(h.ui,"ResumeButton"):
		return false
	k = h.journey.kit
	t.check(k.stride.exhausted and k.stride.visible and not k.stride.active
			and is_equal_approx(k.stride.snapshot().delay,0.3),"cold Lobby Resume keeps 300ms recovery delay")
	for i in 107:
		k.step(DT,true,true)
	t.check(k.stride.exhausted and not k.stride.active,"still locked one tick before half")
	k.step(DT,true,true)
	t.check(not k.stride.exhausted and is_equal_approx(k.stride.stamina,0.5),"rearms at the original half-tank tick")
	k.step(DT,true,true)
	t.check(k.stride.active,"new sprint input works after recovery")
	# The real restart transaction publishes a clean new run with no Second Wind or fatigue.
	var run = h.journey
	var folder: String = run.restart(4819)
	if not t.check(not folder.is_empty(),"restart with spent stamina"):
		return false
	var records := preload("res://game/campaign/profile_records.gd").new()
	records.folder = folder
	var fresh := records._read(records.path(1))
	return t.check(fresh.kit.levels.sprint==0 and fresh.kit.stride.stamina==1
			and fresh.kit.stride.delay==0 and not fresh.kit.stride.exhausted,"new run resets sprint and fatigue")
