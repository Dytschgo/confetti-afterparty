extends SceneTree

const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Sounds = preload("res://game/sounds.gd")
var t := Fixture.new("tour-engine")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var s := Sounds.new()
	root.add_child(s)
	s.set_process(false)
	s.set_level(1.0)
	s.set_active(true)
	var voices := s.get_child_count()
	s.set_vacuum_intent(true)
	s.vacuum_pickup(9)
	s.shockwave()
	s._process(0.10)
	t.check(s._dip.gain == 1.0 and is_equal_approx(s._load_mix,0.5) and s._idle.pitch_scale == 1.0 and s._loaded.pitch_scale == 1.0,"hotel keeps its 18-piece reference and original pitches")
	s.set_vacuum_intent(false)
	s._process(0.4)
	var signatures := {}
	for machine in 9:
		s.configure_tour_engine(machine,0)
		s.set_vacuum_intent(true)
		s.vacuum_pickup(650,650)
		s._process(0.016)
		t.check(s._load_mix > 0 and s._load_mix < 1 and s._motor_mix < 1,"smooth start %d" % machine)
		s._process(0.084)
		var base := s._idle.pitch_scale
		signatures[Vector2(base,s._loaded.pitch_scale)] = true
		s.vacuum_pickup(65000,65000)
		s._process(0.10)
		t.check(s._load_mix == 1.0,"full pull at either scale %d" % machine)
		s.set_vacuum_intent(false)
		s._process(0.35)
		s.configure_tour_engine(machine,4)
		s.set_vacuum_intent(true)
		s.vacuum_pickup(65000,65000)
		s._process(0.10)
		t.check(is_equal_approx(s._idle.pitch_scale,base*1.14),"motor ramps pitch %d" % machine)
		s.vacuum_pickup(16250,65000)
		s._process(0.12)
		t.check(is_equal_approx(s._load_mix,0.5),"quarter pull stays distinct even at 16k %d" % machine)
		s.vacuum_pickup(65000,65000,true,true)
		s._process(0.05)
		var peak := s._idle.pitch_scale
		var bounded := true
		for i in 24:
			if i%6 == 0:
				s.vacuum_pickup(65000,65000,true)
			s._process(1.0/60)
			bounded = bounded and s._idle.volume_linear <= 0.4201 and s._loaded.volume_linear <= 0.6301
		t.check(peak > s._idle.pitch_scale and s._surge == 0 and bounded,"surge decays under original gain caps %d" % machine)
		s.set_voice_active(true)
		s._process(0.1)
		t.check(s._loaded.volume_linear <= 0.284,"dialogue ducks engine %d" % machine)
		s.set_voice_active(false)
		s.set_vacuum_intent(false)
		s._process(0.025)
		t.check(s._motor_mix > 0 and s._motor_mix < 1,"release envelope %d" % machine)
		s._process(0.4)
		t.check(not s._idle.playing and not s._loaded.playing,"motor stops %d" % machine)
	t.check(signatures.size()==9 and s.get_child_count()==voices and s._world.size()==6,"nine engine signatures on the original player pool")
	s.configure_tour_engine(7,4)
	s.set_vacuum_intent(true)
	s.vacuum_pickup(100,100,true,false,0.0)
	s._process(0.12)
	var trough := s._idle.pitch_scale
	s.vacuum_pickup(100,100,true,false,1.0)
	s._process(0.12)
	t.check(s._idle.pitch_scale > trough*1.14 and s._loaded.volume_linear<=0.6301,"Nautilus pitch tracks the intake without extra gain")
	s.vacuum_pickup(100,100,false)
	s._process(0.12)
	t.check(absf(s._swell)<0.03,"primary returns the Nautilus pitch to neutral")
	s.set_vacuum_intent(false)
	s._process(0.4)
	s.configure_tour_engine(1,2)
	t.check(s._swell==0.0 and s._swell_target==0.0,"no residual tide on a different machine")
	s.set_vacuum_intent(true)
	s.vacuum_pickup(1000,1000)
	s._process(0.1)
	var idle := s._idle.volume_linear
	var loaded := s._loaded.volume_linear
	s.shockwave()
	s._process(0.028)
	t.check(is_equal_approx(s._idle.volume_linear,idle*0.66),"halfway through smooth intake")
	s._process(0.028)
	t.check(is_equal_approx(s._idle.volume_linear,idle*0.32) and is_equal_approx(s._loaded.volume_linear,loaded*0.32),"both motor loops dip by the 56 ms break")
	s.vacuum_pickup(1000,1000)
	s._process(0.16)
	var recovering := s._dip.gain
	s.shockwave()
	t.check(recovering>0.32 and recovering<1 and s._dip.gain==recovering,"retrigger carries current gain")
	s._process(0.056)
	t.check(is_equal_approx(s._dip.gain,0.32),"retrigger does not stack attenuation")
	s._process(0.4)
	t.check(is_equal_approx(s._dip.gain,1.0),"full engine recovery")
	s.shockwave(true)
	s._process(0.316)
	t.check(is_equal_approx(s._dip.gain,0.32),"Void double strike clears the base engine")
	s._process(0.31)
	t.check(is_equal_approx(s._dip.gain,1.0),"Void engine returns after the long tail")
	s.shockwave()
	s._process(0.056)
	s.set_vacuum_intent(false)
	s._process(0.10)
	t.check(s._dip.gain==1.0 and not s._idle.playing,"release cancels the dip at silence")
	s.stop_all()
	s.free()
	var path := t.work_dir("engine")
	if not path.is_empty():
		var g := Game.new()
		g.automated = true
		g.origin_path = path
		root.add_child(g)
		g.tour.stage = 8
		g.tour.rank = 5
		g.tour.skills = [2,1,2]
		g.tour.motor = 4
		g.tour.medals = 255
		g._load_stage()
		g.sound.set_active(true)
		g.sound.set_vacuum_intent(true)
		g.eye.position = Vector3(0,1.64+g.field.footing(Vector2.ZERO),0)
		g.eye.rotation.x = -1.56
		var taken := g._sweep(true)
		t.check(taken > 0 and g.sound._machine == 8 and g.sound._kick == 1,"actual Night piston sweep kicks the motor")
		g.charge = 0
		g._discharge()
		g.sound._process(0.056)
		t.check(g.sound._dip.gain==1.0,"empty Q and piston boost leave gain alone")
		var crest := Vector2(5.95,1.85)
		g.eye.position = Vector3(crest.x,1.64+g.field.footing(crest),crest.y)
		g.charge = g._charge_cost()
		g._discharge()
		g.sound._process(0.056)
		t.check(g.pulse_time>0 and is_equal_approx(g.sound._dip.gain,0.32),"successful Q dips the real engine")
		g.sound.set_level(0.0)
		g.sound._process(0.1)
		t.check(g.sound._dip.gain==1.0,"muting drops a pending dip")
		t.check(g.sound._idle.volume_db <= -79 and g.sound._loaded.volume_db <= -79,"Tour mute silences both loops")
		g.sound.stop_all()
		g.queue_free()
		await process_frame
	await Fixture.drain_audio(self, 0.55)
	t.finish(self)
