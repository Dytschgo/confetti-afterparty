extends "res://verify/focused/harvest_drive.gd"
## No playback device. Measure the World bus with the actual suction loops on.
var _surges := 0

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("aurora-sound")
	_audio_route.call_deferred()

func _heard(cue: StringName) -> void:
	if cue==&"aurora_surge":
		_surges+=1

func _stage_drive(path: String, rank: int) -> Game:
	var starter := Tour.new()
	starter.root = path
	starter.stage = rank
	starter.rank = rank
	starter.skills = [2,rank-3,1]
	starter.medals = (1<<rank)-1
	if not t.check(starter.save({}),"stage drive %d" % rank):
		return null
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.commentator.stop()
	g.cleaner.set_active(false)
	g.automated = false
	g.eye.position.y = 1.64+g.field.footing(_position(g))
	g.eye.rotation = Vector3(-0.62,0,0)
	g.sound.cue_dispatched.connect(_heard)
	return g

func _check_signal(capture: AudioEffectCapture) -> void:
	var count := capture.get_frames_available()
	t.check(capture.get_discarded_frames()==0 and count>AudioServer.get_mix_rate()*0.45,"uninterrupted Dummy capture")
	var peak := 0.0
	for frame in capture.get_buffer(count):
		peak = maxf(peak,maxf(absf(frame.x),absf(frame.y)))
	# The surge is a recording now, so it has no fixed notes to look for.
	t.check(peak>0.05 and peak<0.95,"motor and surge play together without clipping")

func _audio_route() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("aurora-sound")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	set_meta("tour_settings",{"volume":0.75,"low_graphics":false})
	var g := _stage_drive(path.path_join("ice"),5)
	if g==null:
		quit(1)
		return
	var spawn := g.eye.position
	g.eye.position+=Vector3.UP*40
	t.check(g._sweep(true)==0 and g.boost<=0 and _surges==0,"failed assist keeps Surge ready and silent")
	g.eye.position=spawn
	var index := AudioServer.get_bus_index(&"World")
	if index<0:
		quit(1)
		return
	var slot := AudioServer.get_bus_effect_count(index)
	var cap := AudioEffectCapture.new()
	cap.buffer_length=2.0
	AudioServer.add_bus_effect(index,cap)
	await create_timer(.10).timeout
	cap.clear_buffer()
	_right(true)
	g._physics_process(DT)
	t.check(g.tour.removed>0 and _surges==1 and is_equal_approx(g.boost,1.2),"one ready held pull dispatches")
	t.check(g.sound._aurora!=null and g.sound._aurora.playing and g.sound._aurora.stream==g.sound.AURORA_SURGE,"live icy cue")
	var first := g.tour.removed
	# Leave time for the mixer rather than advancing every pull in one frame.
	for i in 36:
		await create_timer(DT).timeout
		g._physics_process(DT)
	_check_signal(cap)
	AudioServer.remove_bus_effect(index,slot)
	t.check(g.tour.removed>first and _surges==1 and g.boost>0,"cooldown collects without retriggering")
	for i in 50:
		g._physics_process(DT)
	_right(false)
	t.check(_surges==2 and g.boost>0,"next productive recharge sounds once")
	t.check(g.sound._world.size()==g.sound.WORLD_VOICE_CAP,"no extra World slots")
	g.sound.set_voice_active(true)
	g.sound._process(.12)
	t.check(g.sound._aurora!=null and g.sound._aurora.volume_linear<0.12,"dialogue ducks the swoop")
	g.sound.set_level(0.0)
	t.check(g.sound._aurora==null,"mute drains the pending accent")
	g.sound.set_level(0.75)
	for i in 75:
		g._physics_process(DT)
	g.eye.position = Vector3(-5,1.64+g.field.footing(Vector2(-5,-4)),-4)
	g.eye.rotation = Vector3(-1.12,PI,0)
	t.check(g.boost<=0 and g._sweep(false)>0 and _surges==2,"ready LMB does not trigger Surge")
	g.charge = g._charge_cost()
	g._discharge()
	t.check(g.charge==0 and _surges==2,"successful Q uses its own accent")
	var live := g.field.nearest(g.eye.position)
	var gap := g.tour.capacity()-g.tour.bin
	var fill := g.field.pull(live+Vector3.UP*2,Vector3.DOWN,gap,40.0,10.0)
	t.check(fill==gap and g.tour.collect(fill),"fill bag with actual paper")
	_right(true)
	g._physics_process(DT)
	_right(false)
	t.check(not g.sweeping_last_tick and g.boost<=0 and _surges==2,"full bag stays silent")
	g.free()
	g = _stage_drive(path.path_join("harvest"),4)
	if g==null:
		quit(1)
		return
	_right(true)
	g._physics_process(DT)
	_right(false)
	t.check(g.tour.removed>0 and _surges==2,"Harvest keeps the continuous pulse")
	g.free()
	await create_timer(.45).timeout
	t.finish(self)
