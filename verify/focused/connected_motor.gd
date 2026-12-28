extends "res://verify/focused/connected_restart.gd"
## Aggregate lots and approach positions are staged. The title, equipment,
## service entry and purchases use the real connected game and keyboard.
var g

func _initialize() -> void:
	t = Fixture.new("connected-motor")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]) \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_run_motor.call_deferred()

func _run_motor() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	ship.launched.connect(func(): launches += 1)
	if t.check(_open() and j.begin() and _hotel(),"earn launch kit"):
		t.check(await _motors(),"equipment follows connected run")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)

func _resume_motor(level: int) -> bool:
	if not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	g = current_scene
	g.set_physics_process(false)
	j = g.journey
	lifetime = j.milestone.lifetime
	return _equipment_check(level)

func _equipment_check(level: int) -> bool:
	g._update_hud()
	var machine := maxi(0,level-3)
	var active := level == 11
	var line := "%s   ·   Motor %d/11" % ["Rail Collector" if g.ride.mounted else j.kit.title(),level]
	return t.check(g.playing and j.kit.level("motor")==level and g.tour.machine()==machine
		and g.upgrades._level==machine and g.sound._machine==machine and g.void_synth.enabled==active
		and g.void_ring.active==active and g.hud.tool_label.text==line and not g.save_failed,
		j.title(j.current)+" · "+line+" and matching drive, ring and synth")

# Reserve Motor XI for the shop at Express. No fake cash or room IDs.
func _fund() -> bool:
	for room in range(2,5):
		if not _floor(room,false,10):
			return false
	while j.current < 10:
		var f := Field.new()
		cursor = 0
		if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
			return false
		while f.live_count:
			if not _lot(f,mini(f.live_count,j.kit.capacity())):
				return false
			j.tour.unload()
			while j.kit.level("motor")<10 and j.kit.affordable("motor"):
				if not j.kit.buy("motor"):
					return false
		if not j.travel(j.current+1,f.snapshot()):
			return false
	return j.kit.level("motor")==10 and j.kit.affordable("motor")

func _service_check(active: bool) -> bool:
	g.eye.position = Vector3(0,1.64,8)
	g.eye.look_at(g.service_beacon.aim_point())
	var keys := []
	for sign: Label3D in g.service_beacon.find_children("*","Label3D",true,false):
		keys.append(sign.text)
	if not t.check("E" in keys and "G" not in keys and g.link.prompt().begins_with("E  "),"service sign and prompt use E"):
		return false
	await _tap(KEY_E)
	if not t.check(g.service.inside and g.service.clue in g.notice and "F to track" not in g.notice,"E enters without legacy tracking hint"):
		return false
	var entry: Transform3D = g.eye.transform
	var goal: Vector2 = g.service.sites[0]
	g.eye.position = g.service.OFFSET+Vector3(goal.x,1.64,goal.y+0.3)
	g.eye.look_at(g.service.point(0))
	var hit: int = g._sweep(true)
	var ok := t.check(hit==(256 if active else 128) and (g.boost>0)==active and (g.upgrades.piston_time>0)==active
		and (g.void_synth._peak>0)==active, "service RMB uses actual equipment, took %d" % hit)
	g.eye.transform = entry
	await _tap(KEY_E)
	return ok and not g.service.inside and g.link.checkpoint()

func _motors() -> bool:
	if not await _resume_motor(3) or not t.check(_fund(),"earned Motor X with XI affordable"):
		return false
	if not await _resume_motor(10) or not await _service_check(false):
		return false
	g.void_synth.tick(0.05,true,false)
	if not t.check(not g.void_synth.core.playing and not g.void_synth.ability.playing,"no Void ignition on Express with Nautilus"):
		return false
	var original := j.kit.cash
	await _tap(KEY_B)
	if not await _choose(g.pages.shop,"Buy_motor"):
		return false
	await _tap(KEY_ESCAPE)
	if not t.check(j.kit.cash==original-86500 and g.service.reward=="Suction +50%","buy XI once, refresh service card") or not _equipment_check(11):
		return false
	if not await _resume_motor(11):
		return false
	g.eye.position = Vector3(g.ride.pos.x,1.64,g.ride.pos.y)
	await _tap(KEY_V)
	if not t.check(g.ride.mounted,"board the Rail Collector") or not _equipment_check(11):
		return false
	await _tap(KEY_V)
	if not t.check(not g.ride.mounted,"step down") or not _equipment_check(11):
		return false
	if not j.travel(9,g._room_snapshot()) or not await _resume_motor(11) or not await _service_check(true):
		return false
	g.void_synth.tick(0.05,true,false)
	if not t.check(g.void_synth.core.playing and g.void_synth.lift.playing and g.void_synth.ability.stream==g.void_synth.IGNITION,
		"Tidal starts Void ignition and both load loops on Dummy"):
		return false
	await _tap(KEY_ESCAPE)
	if not t.check(not g.void_synth.core.playing and not g.void_synth.lift.playing and not g.void_synth.ability.playing,
		"pause clears all Void channels"):
		return false
	await _tap(KEY_ESCAPE)
	while j.current>2:
		if not j.travel(j.current-1):
			return false
	if not await _resume_motor(11):
		return false
	g.void_synth.tick(0.05,true,false)
	if not t.check(g.void_synth.core.playing and g.void_synth.ability.stream==g.void_synth.IGNITION,"Void travels back to Sunrise"):
		return false
	await _tap(KEY_ESCAPE)
	if not await _new_run():
		return false
	j = current_scene.journey
	return t.check(j.current==0 and j.kit.level("motor")==0 and j.kit.title()=="By hand" and not j.kit.cash
		and j.milestone.run==1,"a new run resets the motor in the Lobby")
