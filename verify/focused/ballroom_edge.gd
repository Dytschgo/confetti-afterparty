extends "res://verify/focused/hand_only.gd"
## Two staged approaches on a fresh real Sunrise field. No Find, no guidance,
## no direct pickup or reward call. Requires a fresh save folder and Dummy audio.
func _initialize() -> void:
	t = Fixture.new("ballroom-edge")
	var folder := Fixture.arg("save-dir")
	var args := PackedStringArray(["--save-dir="+folder])
	if "--low" in OS.get_cmdline_user_args():
		args.append("--low")
	if OS.get_cmdline_user_args()!=args or not folder.is_absolute_path() \
			or DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(folder) \
			or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	scene_changed.connect(func(): current_scene.set_physics_process(false))
	_run.call_deferred()

func _at(g, x: float, z: float, pitch: float, yaw: float) -> void:
	var p := Vector2(x,z)
	t.check(g.room.contains_player(p) and g.station.can_walk(p),"legal start "+str(p))
	g.eye.position = Vector3(x,1.64+g.field.footing(p),z)
	g.eye.rotation = Vector3(pitch,yaw,0)
	for i in 18:
		_frame(g)

func _hold(g, key: Key, ticks: int, suction: bool) -> void:
	if key:
		_physical(key,true)
	if suction:
		_mouse(true)
	var ok := true
	var before := _position(g)
	for i in ticks:
		_frame(g)
		var p := _position(g)
		ok = ok and g.room.contains_player(p) and before.distance_to(p)<=(g.journey.kit.walk_mps()+0.01)*DT
		before = p
	if suction:
		_mouse(false)
	if key:
		_physical(key,false)
	t.check(ok,"walking within legal bounds and stock speed")

func _edge_case(g, side: float) -> void:
	var k = g.journey.kit
	var count: int = k.count
	t.check(k.capacity()-count>=10,"available bag space at entry")
	var money: int = k.cash
	# Aim from the velvet at real paper, then from beyond the balustrade.
	for z in [8.75*side,0.0]:
		_at(g,12.72 if z else 13.80,z,-0.63,PI/2)
		g._message("Recent placement")
		_hold(g,KEY_NONE,2,true)
		t.check(g.notice=="Recent placement","sweeping does not interrupt a live notice")
		g.notice_time = 0.0
		_hold(g,KEY_NONE,22,true)
		t.check(g.notice=="Gallery   ·   Sweep on the Ballroom floor" and g.notice_time>1.7 and g.notice_time<3.0,"one press explains the quiet gallery without repeating on hold")
		t.check(g._in_gallery() and k.count==count and not g.tool.suction_active,"runner and railing protected")
	# The 40 cm lip against the glazing previously swallowed an entire strafe.
	# From either side face down the room, then strafe west at a shallow pitch.
	var yaw := 0.0 if side>0 else PI
	_at(g,11.59,side*9.81,-0.08,yaw)
	t.check(g.notice_time<=0.0,"quieten the hint on leaving the carpet")
	_hold(g,KEY_A if side>0 else KEY_D,24,true)
	t.check(g.eye.position.x<11 and absf(g.eye.position.z)<=9.45 and k.count==count,
			"escape glazing with west strafe and no horizon vacuum")
	# Walk from glazing along the lit tile to the mouth. North stops earlier
	# because the north booth reserves the strip immediately behind its arch.
	_at(g,11.59,side*9.81,-0.08,yaw)
	_hold(g,KEY_W,60 if side>0 else 10,true)
	var p := _position(g)
	t.check(p.x>11.45 and absf(p.y)>=7.96 and absf(p.y)<9.45 and k.count==count,
			"level pass has no floor contact "+str(p))
	var ev := InputEventMouseMotion.new()
	ev.screen_relative = Vector2(0,400)
	ev.relative = ev.screen_relative
	g._input(ev)
	var ray: Vector3 = g.field.aim(g.eye.position,-g.eye.basis.z,g._base_reach(false))
	t.check(ray.is_finite() and ray.x>11.45 and ray.x<11.9 and not g._in_gallery(),"real outer tile under aim "+str(ray))
	var aim: Basis = g.eye.basis
	var live: int = g.field.live_count
	var quote: int = k.pending()
	_hold(g,KEY_NONE,220 if side>0 else 23,true)
	var n: int = live-g.field.live_count
	t.check(n>0 and n==k.count-count and k.cash==money and k.pending()-quote==n and g.eye.basis.is_equal_approx(aim)
			and g.hunt.found==0 and g.hunt.placed==0,"productive aimed LMB, exact bag and unpaid quote, no redirect")
	print("BALLROOM EDGE side=",side," eye=",p," hit=",ray," taken=",n)

func _route() -> bool:
	var h = current_scene
	var reduced := "--low" in OS.get_cmdline_user_args()
	if reduced:
		h._menu_action("low_graphics",true)
	if not _choose(h.ui,"StartButton") or not _cross(h):
		return false
	h.journey.earn("remote")
	h.journey.earn("skate")
	if not h.ledger.fan_on() or not _cross(h) or not await _arrive(HALL):
		return false
	var g = current_scene
	t.check(g.low==reduced,"chosen graphics in Ballroom")
	_tap(KEY_B)
	if not _choose(g.pages.shop,"Buy_vacuum"):
		return false
	_tap(KEY_B)
	if not t.check(g.playing and g.journey.kit.count==0 and not g.journey.kit.level("find"),"stock vac, no Find"):
		return false
	_edge_case(g,-1.0)
	_edge_case(g,1.0)
	return true
