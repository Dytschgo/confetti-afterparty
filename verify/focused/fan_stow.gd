extends "res://verify/focused/boost_continuity.gd"
## Inherit disposable-profile guards, fixed physics stepping, real door and input helpers.
## Stage the clear masks, earned kit and Q in recovery. Do not alter production clocks.
const ClubField = preload("res://game/paper_field.gd")

func _initialize() -> void:
	super._initialize()
	t = Fixture.new("fan-stow")

## Facing the runway, E starts the gust at once.
func _face_runway(h) -> void:
	var way: Vector3 = Vector3(0,0,-2.6)-h.ledger.position
	h.ledger.yaw = atan2(-way.x,-way.z)
	h.update_pose()
	t.check(h._faces_runway(),"runway ahead")

func _route() -> bool:
	var h = current_scene
	if not _choose(h.ui,"StartButton"):
		return false
	var j = h.journey
	var k = j.kit
	k.cash = 5000
	for id in ["vacuum","empty","shock","overdrive","magnet"]:
		if not t.check(k.buy(id),"fit "+id):
			return false
	if not _cross(h) or not t.check(h.mode=="play" and j.current==1,"club via Lobby door"):
		return false
	var l = h.ledger
	var f = l.fields[1]
	# Leave the ordinary banks and all 240 movable scraps in place.
	f.remove(f.lane_ids,f.lane_ids.size())
	j.earn("remote")
	h.rebuild_paper()
	if not t.check(f.lane_obstructions()==0 and l.remote and not l.fan,"runway staged"):
		return false
	# Stage one sold and two carried from the cleared IDs. One normal pull
	# starts the boost. A spent Q leaves its separate 600 ms recovery running.
	if not t.check(k.deposit_hotel(1,1) and k.unload()>0 and k.transfer_armed
			and k.deposit_hotel(1,1) and k.record_intake(1,false)
			and k.belt.grant_shock() and k.deposit_hotel(1,1) and k.record_intake(1,true),
			"partial bag, Easy Empty running and Q in recovery"):
		return false
	var at := ClubField.FAN_PILE + Vector2(-0.7,0.8)
	l.position = Vector3(at.x,0,at.y)
	_face_runway(h)
	_tap(KEY_C)
	_tap(KEY_X)
	var start: float = j.pace().seconds
	if not t.check(_active(k,0.0) and k.count==2 and not j.intake_blocked()
			and is_equal_approx(k.belt.slot("shock").seconds,0.6),"three active boosts before gust"):
		return false
	_tap(KEY_E)
	if not t.check(h.fan_time>0.0,"E starts gust"):
		return false
	# Stage an unchanged ray on an ordinary, reachable target away from
	# the moving lane. Only the fan lock should prevent a productive lift.
	if not t.check(_ordinary_pose(h),"visible target, bag space and live brush"):
		return false
	var left: int = f.left
	_mouse(true)
	var locked := 0
	var available := 0
	var blocked := true
	var conserved := true
	var recovery := true
	var hud := true
	for i in 180:
		h._physics_process(DT)
		if h.fan_time<=0.0:
			available += 1
			break
		locked += 1
		blocked = blocked and k.count==2 and f.left==left and not h.aim_indicator.visible
		conserved = conserved and _active(k,0.0)
		recovery = recovery and is_equal_approx(k.belt.slot("shock").seconds,maxf(0.0,0.6-locked*DT))
		if locked in [6,60,120,161]:
			h._process(DT)
			h.pages.bar._process(0.06)
			hud = hud and _paused(h,true)
	_mouse(false)
	h._process(DT)
	h.pages.bar._process(0.06)
	print("FAN EDGE blocked=",locked," open=",available," held=",k.count," transfer=",k.transfer_left,
		" C=",k.belt.slot("overdrive").active_seconds," X=",k.belt.slot("magnet").active_seconds)
	t.check(locked>=167 and locked<=168 and available==1 and blocked,"LMB unavailable through all locked ticks")
	t.check(l.fan and k.count>2 and k.count-2==left-f.left,"same held LMB works on the landing tick")
	t.check(recovery and is_equal_approx(j.pace().seconds-start,(locked+available)*DT),
		"room pace and Q cooldown advance even through the gust")
	t.check(hud and _paused(h,false),"both active wells show pause only during the forced lock")
	t.check(conserved,"C, X and unarmed Easy Empty spend no seconds while no suction is possible")
	# A frame that begins locked but finishes unlocked can be counted either way.
	var debit := DT if _active(k,DT) else 0.0
	t.check(_active(k,debit),"at most one usable tick spent by landing")
	for i in 12:
		h._physics_process(DT)
	return t.check(_active(k,debit+12*DT),"all three resume normal countdown on open floor")

func _active(k, seconds: float) -> bool:
	return not k.transfer_armed and is_equal_approx(k.transfer_left,2.0-seconds) \
		and is_equal_approx(k.belt.slot("overdrive").active_seconds,4.0-seconds) \
		and is_equal_approx(k.belt.slot("magnet").active_seconds,4.0-seconds)

func _paused(h, expected: bool) -> bool:
	var slots: Array = h.pages.bar._state
	return slots.size()==3 and slots[1].active and slots[2].active \
		and slots[1].paused==expected and slots[2].paused==expected

func _ordinary_pose(h) -> bool:
	var l = h.ledger
	var f = l.fields[1]
	for id in f.remote_begin:
		var p: Vector2 = f.points[id]
		var foot := p+Vector2.DOWN*1.6
		if not f.alive[id] or absf(p.x)<3.0 or absf(foot.y)>8.0 or h.venue.furniture_at(foot,h.PLAYER_RADIUS):
			continue
		l.position = Vector3(foot.x,0,foot.y)
		l.yaw = 0
		l.pitch = -atan2(1.64,1.6)
		h.update_pose()
		var aim: Vector2 = h.floor_aim()
		if aim.distance_to(p)<0.22 and l.can_lift(aim,h.camera.global_position):
			return true
	return false
