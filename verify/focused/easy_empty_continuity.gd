extends "res://verify/focused/boost_continuity.gd"
## Reuse the isolated-godot guard, deterministic scene clock and real menu
## events. Stage only equipment funds, Q charges, fan layout and door clears.
## All tested pulls, sales, pauses, transitions and reloads use gameplay input.

func _initialize() -> void:
	super._initialize()
	t = Fixture.new("easy-empty-continuity")

func _state(k, armed: bool, seconds: float, label: String) -> void:
	var actual = k.get("transfer_left")
	var ready = k.get("transfer_armed")
	t.check(actual is float and ready is bool and ready==armed and is_equal_approx(actual,seconds),
			"%s expects armed=%s %.4fs, got %s %s"%[label,armed,seconds,ready,actual])

func _idle(g, ticks: int) -> void:
	for i in ticks:
		g._physics_process(DT)

func _primary(g) -> int:
	var before: int = g.journey.kit.count
	_mouse(true)
	g._physics_process(DT)
	_mouse(false)
	return g.journey.kit.count-before

func _aim(g, x: float, z: float) -> void:
	if g.journey.current<2:
		g.ledger.position = Vector3(x,0,z)
		g.ledger.yaw = 0
		g.ledger.pitch = -0.82
		g.update_pose()
	else:
		g.eye.position = Vector3(x,1.64+g.field.footing(Vector2(x,z)),z)
		g.eye.rotation = Vector3(-1.1,0,0)

func _reload(g) -> bool:
	var j = g.journey
	var snapshot: Dictionary = j.kit.snapshot()
	_tap(KEY_ESCAPE)
	_idle(g,30)
	if not _choose(g.pages.menus,"TitleButton") or not await _arrive(HOTEL):
		return false
	if not _choose(current_scene.ui,"ResumeButton") or not await _arrive(HALL):
		return false
	var next = current_scene.journey
	t.check(next!=j and next.current==2 and not next.warning and next.kit.count==snapshot.count
			and next.kit.cash==snapshot.cash and next.kit.belt.charge==snapshot.belt.charge
			and is_equal_approx(next.kit.belt.slot("shock").seconds,snapshot.belt.recovery),
			"cold Resume restores wallet and Q without playback or a fallback slot")
	return next!=j and next.current==2

func _route() -> bool:
	var h = current_scene
	if not _choose(h.ui,"StartButton"):
		return false
	var j = h.journey
	var k = j.kit
	k.cash = 5000
	for id in ["vacuum","wide","empty","empty","shock","magnet"]:
		if not t.check(k.buy(id),"buy "+id):
			return false
	_aim(h,-3,4.5)
	var n := _primary(h)
	if not t.check(n>0 and n<=6,"ordinary Lobby intake before sale "+str(n)):
		return false
	_aim(h,-4.3,6)
	_tap(KEY_E)
	_idle(h,3)
	_aim(h,0,0)
	_idle(h,1)
	t.check(k.count==n and h.ledger.unload_elapsed<0,"leaving the station cancels sale")
	_state(k,false,0,"cancel")
	var due: int = k.pending()
	var cash: int = k.cash
	_aim(h,-4.3,6)
	_tap(KEY_E)
	_idle(h,74)
	t.check(k.cash==cash+due and not k.count and j.pace().cash_paid==due,"one real Lobby sale")
	_state(k,true,4,"Easy Empty II sale")
	h.pages.update_strip(true)
	t.check(h.ui.hud.lane_panel.visible and h.ui.hud.lane_label.text.contains("Ready") and h.notice_time<=0.0,
			"Lobby advertises reserved boost without a second sale receipt")
	for change in [{"transfer_armed":"false"},{"transfer_left":5.0},{"transfer_left":3.5},{"transfer_left":0},{"transfer_left":-1}]:
		var corrupted: Dictionary = k.snapshot()
		corrupted.merge(change,true)
		t.check(not k.get_script().new().restore(corrupted),"refuse impossible saved timer "+str(change))
	var old: Dictionary = k.snapshot()
	old.erase("transfer_armed")
	old.erase("transfer_left")
	var migrated = k.get_script().new()
	t.check(migrated.restore(old),"prior campaign snapshot opens")
	_state(migrated,false,0.0,"prior saves do not invent rewards")
	_idle(h,260)
	h.ledger.pitch = 0.25
	h.update_pose()
	t.check(_primary(h)==0,"empty sky is a miss")
	_state(k,true,4,"more than four seconds idle and miss")
	if not _cross(h):
		return false
	_state(k,true,4,"club door")
	j.earn("skate")
	j.earn("remote")
	if not t.check(h.ledger.fan_on(),"stage the dense fan lane"):
		return false
	_aim(h,0,3)
	k.belt.grant_shock()
	_tap(KEY_Q)
	t.check(k.count==72 and not k.belt.charge,"armed club Q pays only 6 × 12, got "+str(k.count))
	_state(k,true,4,"Q before ordinary pull")
	_idle(h,40)
	_aim(h,0,-4.5)
	var club := _primary(h)
	t.check(club==9 and k.belt.charge==1,"club intake draws 6 × 1.5 and earns one Q pulse, got "+str(club))
	_state(k,false,4,"first ordinary club pickup")
	_idle(h,30)
	_state(k,false,3.5,"half a second spent")
	if not _cross(h) or not await _arrive(HALL):
		return false
	var g = current_scene
	_state(g.journey.kit,false,3.5,"Ballroom door")
	_aim(g,4,-2)
	var hall := _primary(g)
	t.check(hall==9 and k.belt.charge==2,"same Ballroom intake + one charge, got "+str(hall))
	_state(k,false,3.5-DT,"second success does not restart timer")
	_aim(g,0,8.2)
	cash = k.cash
	due = k.pending()
	_tap(KEY_E)
	_tap(KEY_E)
	t.check(k.cash==cash+due and not k.count and g.journey.pace().cash_paid==due,"real Ballroom sale pays once")
	_state(k,true,4,"Ballroom sale rearms")
	g.pages.update_strip(true)
	t.check(g.hud.lane_panel.visible and g.hud.lane_label.text.contains("Ready") and not g.notice.contains("+$"),
			"Ballroom uses the same boost and single sale receipt")
	t.check(g.hud.lane_label.text=="Easy Empty   +50%   ·   Ready","sale reserves the boost without a paused countdown")
	if not await _reload(g):
		return false
	g = current_scene
	k = g.journey.kit
	_state(k,true,4,"armed cold Resume")
	_tap(KEY_X)
	_idle(g,60)
	t.check(is_equal_approx(k.belt.slot("magnet").active_seconds,3.0),"X runs independently of reserved boost")
	_state(k,true,4,"reserved while Magnet runs")
	t.check(g.hud.lane_label.text=="Easy Empty   +50%   ·   Ready","rearmed chip survives cold Resume")
	_aim(g,-3,-3)
	k.belt.grant_shock()
	_tap(KEY_Q)
	t.check(g.cast.requested==72 and g.cast.taken==72 and k.count==72,"armed Ballroom Q pays only 72, requested "+str(g.cast.requested))
	_state(k,true,4,"Ballroom Q before ordinary pull")
	_aim(g,4,-2)
	t.check(_primary(g)==9,"freshly armed ordinary intake gets nine")
	_idle(g,18)
	if not await _reload(g):
		return false
	g = current_scene
	k = g.journey.kit
	_state(k,false,3.7,"spent time preserved through pause and cold Resume")
	t.check(is_equal_approx(k.belt.slot("magnet").active_seconds,3.0-19*DT),"active Magnet survives without refresh")
	_idle(g,221)
	_state(k,false,DT,"one active tick remains")
	_idle(g,1)
	_state(k,false,0,"four active seconds exhausted")
	g.pages.update_strip(true)
	t.check(not g.hud.lane_panel.visible,"no stale Easy Empty chip")
	_aim(g,-3,-3)
	var expired := _primary(g)
	t.check(expired==6,"unboosted intake restored, got "+str(expired))
	return true
