extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Synth = preload("res://game/scale/void_synth.gd")
var t := Fixture.new("arcane-sound")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var s := Synth.new()
	root.add_child(s)
	var durations := [1.55,1.1,1.3,1.55,1.8]
	for tier in range(1,5):
		var clip: AudioStreamWAV = Synth.SHOCKS[tier]
		t.check(clip.resource_path == "res://assets/audio/arcane/seal_%d.wav" % tier,"unique seal %d" % tier)
		t.check(clip.stereo and clip.mix_rate == 32000 and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED,"stereo one-shot")
		t.check(absf(clip.get_length()-durations[tier]) < 0.003,"complete tail")
	t.check(Synth.SUNFIRE.stereo and Synth.SUNFIRE.mix_rate==32000 and Synth.SUNFIRE.loop_mode==AudioStreamWAV.LOOP_DISABLED and absf(Synth.SUNFIRE.get_length()-1.80)<0.003,"one-shot Sunfire master")
	for stage in 9:
		s.configure(stage,5,4,1.0)
		var last := 0.0
		for tier in 5:
			s.collect(100,100)
			s.tick(0.08,true,false)
			s.blast(tier)
			t.check(s.ability.playing and s.ability.stream==Synth.SHOCKS[tier],"room %d tier %d" % [stage,tier])
			t.check(s.ability.volume_linear >= last-0.00001 and s.ability.volume_linear<=0.766,"bounded tier gain")
			last = s.ability.volume_linear
			s.tick(0.056,true,false)
			t.check(is_equal_approx(s.ability.volume_linear,last),"strike stays full through the pressure break")
			if stage == 8:
				t.check(is_equal_approx(s.core.volume_linear,0.52*0.32),"Void rotors clear the first inscription")
			s.tick(0.05,true,true)
			t.check(is_equal_approx(s.ability.volume_linear,last*0.22),"speech ducks the seal")
			s.tick(0.4,true,false)
		s.blast(3,true)
		t.check(s.ability.stream==Synth.SHOCKS[3],"no Sunfire before IV")
		s.blast(4,true)
		t.check(s.ability.playing and s.ability.stream==Synth.SUNFIRE and is_equal_approx(s.ability.volume_linear,last),"Sunfire reuses IV gain and player")
		s.tick(0.05,true,true)
		t.check(is_equal_approx(s.ability.volume_linear,last*0.22),"speech ducks Sunfire")
		s.pause()
		t.check(not s.ability.playing,"pause stops Sunfire")
		s.tick(0.4,false,false)
		s.wind()
		t.check(s.ability.stream==Synth.WIND and is_equal_approx(s.ability.volume_linear,Synth.WIND_GAIN),"no boost leaks to wind")
		s.blast(4)
		s.pause()
		t.check(not s.ability.playing and s.get_child_count()==3 and s.ability.max_polyphony==1,"pause and fixed voice cap")
		s.set_level(0)
		s.blast(3)
		t.check(not s.ability.playing,"muted")
		s.blast(4,true)
		t.check(not s.ability.playing,"muted Sunfire")
	s.free()
	await create_timer(0.45).timeout
	t.finish(self)
