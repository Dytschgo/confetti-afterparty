extends "res://verify/focused/late_drive.gd"

var strikes := 0

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("piston-strike")
	_cases.call_deferred()

func _cases() -> void:
	var base := t.work_dir("piston-strike")
	if base.is_empty():
		quit(2)
		return
	var normal := _piston_case(base.path_join("normal"),false)
	await process_frame
	var low := _piston_case(base.path_join("low"),true)
	t.check(normal>low and low>0.0,"reduced rail flash in Low")
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)

func _heard(id: StringName) -> void:
	if id==&"piston_strike":
		strikes += 1

func _linkage(g: Game) -> bool:
	var art := g.upgrades
	var crank := Vector2.from_angle(art._engines[0].rotation.z)*0.028
	var bearing := Vector2(art._coupler.position.x+0.062,art._coupler.position.y)
	var pin := Vector2(art._crosshead.position.x+0.062,0)
	return crank.distance_to(bearing)<0.00001 and is_equal_approx(pin.distance_to(bearing),0.114)

func _piston_case(path: String, low: bool) -> float:
	var starter := Tour.new()
	starter.stage = 8
	starter.rank = 5
	starter.skills = [2,2,1]
	starter.medals = 255
	starter.upgrades.wide = 4
	starter.root = path
	if not t.check(starter.save({}),"stage Night Piston"):
		return 0.0
	set_meta("tour_settings",{"volume":0.6,"low_graphics":low})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	strikes = 0
	g.sound.cue_dispatched.connect(_heard)
	var art := g.upgrades
	t.check(g.playing and g.tour.machine()==8 and g.low==low,"loaded correct machine and preset")
	g.eye.position.y += 40
	t.check(g._sweep(true)==0 and g.boost==0 and art.piston_time==0 and strikes==0,"dry trigger keeps charge")
	_stand(g,START)
	_key(KEY_W,true)
	_key(KEY_S,true)
	_right(true)
	_motion(g,1,Vector2.ZERO,"braked RMB")
	t.check(g.tour.bin==g.tour.power()*8 and is_equal_approx(g.boost,0.7)
		and is_equal_approx(art.piston_time,0.32) and strikes==1,"one strike on first charged take")
	var hit := g.sound._piston
	t.check(hit!=null and hit in g.sound._world and g.sound._world.size()==6 and hit.bus==&"World"
		and hit.stream==preload("res://assets/audio/void/piston_strike.wav"),"strike uses existing World pool and dedicated sound")
	_motion(g,5,Vector2.ZERO,"power stroke")
	var lamp := art._lamps[0].material_override as StandardMaterial3D
	var glow := lamp.albedo_color.b-lamp.albedo_color.r
	var angle := art._engines[0].rotation.z
	t.check(glow>0.4 and absf(angle_difference(angle,art._drive))>1.0 and _linkage(g),"bright rail and linked extra turn")
	var first := g.tour.bin
	_motion(g,1,Vector2.ZERO,"ordinary held pulse")
	_right(false)
	_key(KEY_W,false)
	_key(KEY_S,false)
	t.check(g.tour.bin-first==g.tour.power()*2 and is_equal_approx(art.piston_time,0.22)
		and strikes==1,"cooldown pickup leaves strike running without retrigger")
	var remaining := art.piston_time
	g._menu()
	g._physics_process(2.0)
	t.check(not g.playing and remaining==art.piston_time and strikes==1 and g.sound._piston==null,"pause freezes strike and silences accent")
	g._resume()
	_motion(g,78,Vector2.ZERO,"coast to rest")
	t.check(art.piston_time==0 and g.boost==0 and strikes==1 and _linkage(g)
		and absf(angle_difference(art._engines[0].rotation.z,art._drive))<0.00001
		and is_equal_approx(lamp.albedo_color.b,lamp.albedo_color.r) and art._last_light.x==0,"idle has no crank offset or residual light")
	_stand(g,Vector2(5.95,1.85))
	g.eye.rotation.x = -1.56
	g.charge = g._charge_cost()
	g._discharge()
	t.check(g.pulse_time>0 and strikes==1 and art.piston_time==0 and g.boost==0,"productive Q cannot fake a charged RMB")
	_stand(g,Vector2(-5,-4))
	g.eye.rotation.x = -1.56
	t.check(g._sweep(false)>0 and strikes==1 and art.piston_time==0,"ordinary primary cannot strike")
	var gap := g.tour.capacity()-g.tour.bin
	var live := g.field.nearest(g.eye.position)
	var amount := g.field.pull(live+Vector3.UP*2,Vector3.DOWN,gap,40.0,10.0)
	if t.check(gap>0 and amount==gap and g.tour.collect(amount),"fill to capacity from live paper"):
		_right(true)
		_motion(g,45,Vector2.ZERO,"full bin cancels drive")
		_right(false)
		t.check(g.boost==0 and art.piston_time==0 and strikes==1 and g.field.live_count+g.tour.bin==starter.total(),"no strike or extra debit at capacity")
	g.sound.stop_all()
	g.free()
	return glow
