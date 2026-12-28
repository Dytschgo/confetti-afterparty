extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Synth = preload("res://game/scale/void_synth.gd")
var t := Fixture.new("void-synth")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _audit(player: AudioStreamPlayer) -> float:
	var stream := player.stream as AudioStreamWAV
	t.check(player.bus == &"World" and player.max_polyphony == 1,"one world voice")
	t.check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_begin == 0 and stream.loop_end == 128000,"four-second forward loop")
	var pcm := stream.data
	if not t.check(stream.stereo and stream.mix_rate == 32000 and stream.format == AudioStreamWAV.FORMAT_16_BITS and pcm.size() == 512000,"stereo PCM"):
		return 1.0
	var peak := 0
	var width := 0
	for i in range(0,pcm.size(),4):
		var l := pcm.decode_s16(i)
		var r := pcm.decode_s16(i+2)
		peak = maxi(peak,maxi(absi(l),absi(r)))
		width += absi(l-r)
	t.check(width > 0 and peak > 18400 and peak < 23000,"non-silent stereo with sample headroom")
	for channel in [0,2]:
		var last := pcm.size()-4+int(channel)
		var step := pcm.decode_s16(channel)-pcm.decode_s16(last)
		t.check(absi(step)<650 and absi(step-(pcm.decode_s16(last)-pcm.decode_s16(last-4)))<160,"smooth loop boundary")
	return peak/32768.0

func _overlap(s: Synth) -> void:
	const STEP := 1.0/60.0
	# A key event can precede a held-button physics tick or interrupt the
	# ignition in progress. Probe both sides of the 64 ms ignition strike.
	for lead: int in [-3,-1,0,1,3,4,5,19,28,38,41]:
		s.configure(8,5,4,1.0)
		for i in maxi(0,lead):
			s.collect(100,100)
			s.tick(STEP,true,false)
		var core := s.core.volume_linear
		var lift := s.lift.volume_linear
		s.blast()
		var shot := s.ability.get_stream_playback()
		t.check(is_equal_approx(core,s.core.volume_linear) and is_equal_approx(lift,s.lift.volume_linear),"Q takes over without rotor jump at %d ticks" % lead)
		for i in 40:
			var held := i >= -lead
			if held:
				s.collect(100,100)
			s.tick(STEP,held,false)
			if i == 8:
				t.check(s.ability.stream==Synth.BLAST and s.ability.get_stream_playback()==shot and is_equal_approx(s.ability.volume_linear,0.72),"Q keeps single playback and full impact at %d ticks" % lead)
				t.check(is_equal_approx(s.core.volume_linear,0.52*0.32) and is_equal_approx(s.lift.volume_linear,0.39*0.32),"Q keeps rotor pocket at %d ticks" % lead)
		t.check(is_equal_approx(s.core.volume_linear,0.52) and is_equal_approx(s.lift.volume_linear,0.39),"rotors recover once at %d ticks" % lead)

func _sustained(s: Synth) -> void:
	for hz: int in [30,60,120]:
		s.configure(8,5,4,1.0)
		var dt := 1.0/hz
		var steady := true
		var previous := 1.0
		for i in 4*hz:
			s.collect(100,100)
			s.tick(dt,true,false)
			if i>=hz:
				var value := s.core.volume_linear/Synth.BODY_GAIN
				steady = steady and value<=previous+.00001 and previous-value<.02
				if i<floori(hz*1.4):
					steady = steady and is_equal_approx(value,1.0)
				previous = value
		t.check(steady and is_equal_approx(s.core.volume_linear,.52*.47) and is_equal_approx(s.lift.volume_linear,.39*.60),
			"untrimmed attack to soft plateau %d Hz"%hz)
		s.tick(.16,false,false)
		s.collect(100,100)
		s.tick(.1,true,false)
		t.check(is_equal_approx(s.core.volume_linear,.52*.47),"short release preserves bed")
		for i in 3:
			s.blast(4,i==2)
			var good := true
			for k in roundi(hz*.60):
				s.collect(100,100)
				s.tick(dt,true,false)
				good = good and is_equal_approx(s.ability.volume_linear,.765)
				if (k+1)*dt>=.08 and (k+1)*dt<=.31:
					good = good and is_equal_approx(s.core.volume_linear,.52*.32)
			t.check(good and is_equal_approx(s.ability.volume_linear,.765),
				"IV pocket and full accent including shimmer %d, %d Hz"%[i,hz])
		s.tick(.5,false,false)
		s.blast(4)
		s.tick(.60,true,false)
		t.check(is_equal_approx(s.ability.volume_linear,.765) and s._draw_age<1.0,"spaced cast and fresh draw restored")
		s.pause()
		t.check(s._draw_age==0 and not s.core.playing,"pause clears sustained response")

func _entry_ignition(s: Synth) -> void:
	# No recording or timing assumptions. Compare volume envelopes in lockstep.
	var plain := Synth.new()
	root.add_child(plain)
	for early_stop in [false,true]:
		for motor: Synth in [plain,s]:
			motor.equip(true,1.0)
			motor.tick(0.1,false,true)
		for i in 24:
			var speech: bool = not early_stop or i < 6
			plain.collect(100,100)
			s.collect(100,100)
			plain.tick(1.0/60.0,true,speech)
			s.tick(1.0/60.0,true,speech,speech)
			var elapsed := maxi(0,i - (5 if early_stop else 15))
			var expected := minf(1.0,0.5 + elapsed / 12.0)
			t.check(s.ability.stream==Synth.IGNITION and s.ability.playing and is_equal_approx(s.ability.volume_linear,plain.ability.volume_linear * expected),"entry ignition gain at tick %d" % i)
			t.check(is_equal_approx(s.core.volume_linear,plain.core.volume_linear) and is_equal_approx(s.lift.volume_linear,plain.lift.volume_linear),"entry leaves both motors unchanged")
	for motor: Synth in [plain,s]:
		motor.equip(true,1.0)
		motor.tick(0.1,true,true,motor==s)
		motor.blast(4)
		motor.tick(0.06,true,true,motor==s)
	t.check(s.ability.stream==Synth.SHOCKS[4] and is_equal_approx(s.ability.volume_linear,plain.ability.volume_linear),"fresh IV immediately replaces intro trim")
	s.pause()
	s.tick(0.05,true,false)
	t.check(is_equal_approx(s.ability.volume_linear,Synth.IGNITION_GAIN),"post-pause start has full gain")
	s.pause()
	plain.free()

func _run() -> void:
	var s := Synth.new()
	root.add_child(s)
	_entry_ignition(s)
	_sustained(s)
	_overlap(s)
	var bound := _audit(s.core)*Synth.BODY_GAIN + _audit(s.lift)*Synth.LIFT_GAIN
	t.check(bound > 0.53 and bound < 0.59,"worst-case combined sample bound %.4f" % bound)
	for stage in 9:
		for rank in [4,5]:
			for motor in [2,3,4]:
				s.configure(stage,rank,motor,1.0)
				s.collect(100,100)
				s.tick(0.1,true,false)
				var expected: bool = stage == 8 and rank == 5 and motor >= 3
				t.check(s.ability.playing == expected,"ignition follows Void gate")
				t.check(s.core.playing == expected and s.lift.playing == expected,"gate %d %d %d" % [stage,rank,motor])
	s.configure(8,5,3,1.0)
	s.tick(0.05,true,false)
	t.check(s.ability.stream==Synth.IGNITION and s.ability.playing and Synth.IGNITION.loop_mode==0,"one-shot ignition")
	s.tick(0.24,false,false)
	t.check(not s.ability.playing,"release silences ignition")
	s.tick(0.08,true,false)
	t.check(not s.ability.playing and is_equal_approx(s.core.volume_linear,0.52),"fast taps do not stack impacts or leave a stale dip")
	s.tick(1.1,false,false)
	s.tick(0.08,true,false)
	t.check(s.ability.playing,"re-armed on a fresh pull")
	s.blast()
	t.check(s.ability.stream==Synth.BLAST and is_equal_approx(s.core.volume_linear,0.52*0.38),"shockwave supersedes ignition at its current gain")
	s.configure(8,5,3,1.0)
	s.collect(100,100)
	s.tick(0.08,true,false)
	t.check(is_equal_approx(s.ability.volume_linear,0.88) and is_equal_approx(s.core.volume_linear,0.52*0.38) and is_equal_approx(s.lift.volume_linear,0.39*0.38),"full ignition with both rotors tucked under impact")
	var previous := s.core.volume_linear
	for i in 42:
		s.collect(100,100)
		s.tick(1.0/60.0,true,false)
		var current := s.core.volume_linear
		t.check(current >= previous and current-previous < 0.026 and is_equal_approx(current/0.52,s.lift.volume_linear/0.39),"smooth full-load recovery %d" % i)
		previous = current
		if i == 18:
			t.check(is_equal_approx(current,0.52*0.38),"hold through pressure peak")
		if i == 39:
			t.check(is_equal_approx(current,0.52),"full sustain before ignition ends")
	s.configure(8,5,3,1.0)
	s.collect(0,50)
	s.tick(0.02,true,false)
	t.check(s.body > 0 and s.body < 1 and s.core.playing and not s.lift.playing,"attack without false pickup")
	s.collect(25,100)
	s.tick(0.08,true,false)
	t.check(s.body == 1 and s.pressure == 0.5,"partial load")
	s.collect(120,100)
	s.tick(0.05,true,true)
	t.check(s.pressure == 1 and is_equal_approx(s.lift.volume_linear,0.39*0.22*0.38) and is_equal_approx(s.core.volume_linear,0.52*0.22*0.38) and is_equal_approx(s.ability.volume_linear,0.88*0.22),"speech ducks ignition and both tones")
	for i in 24:
		s.tick(1.0/60.0,true,false)
	t.check(s.duck == 1 and s.core.playing and not s.lift.playing,"miss drains the rise alone")
	s.collect(100,100)
	s.tick(0.1,true,false)
	s.tick(0.03,false,false)
	var before := s.body
	var playback := s.core.get_stream_playback()
	s.collect(100,100)
	s.tick(0.01,true,false)
	t.check(before > 0 and before < 1 and s.body > before and s.core.get_stream_playback()==playback,"rapid restart preserves oscillator")
	s.tick(0.3,false,false)
	t.check(not s.core.playing and not s.lift.playing,"release finishes")
	s.collect(100,100)
	s.tick(0.1,true,false)
	s.pause()
	t.check(not s.core.playing and not s.lift.playing and s.pressure == 0,"pause clears load")
	s.set_level(0)
	s.collect(100,100)
	s.tick(0.2,true,false)
	s.wind()
	s.blast()
	t.check(not s.core.playing and not s.lift.playing and not s.ability.playing and s.get_child_count() == 3,"muted, fixed voice count")
	s.set_level(0.1)
	s.tick(0.1,true,false)
	t.check(is_equal_approx(s.core.volume_linear,0.052*0.38) and not s.lift.playing,"quiet resume without stale accent")
	t.check(s.ability.bus == &"World" and s.ability.max_polyphony == 1,"single ability channel")
	s.configure(8,5,4,1.0)
	s.collect(100,100)
	s.tick(0.1,true,false)
	s.wind()
	s.tick(0.056,true,false)
	t.check(s._dip.gain==1.0,"wind leaves sustain alone")
	s.collect(100,100)
	s.blast()
	s.tick(0.056,true,false)
	t.check(is_equal_approx(s.core.volume_linear,0.52*0.32) and is_equal_approx(s.lift.volume_linear,0.39*0.32)
		and is_equal_approx(s.ability.volume_linear,0.72),"56 ms pressure break clears only the two sustained loops")
	s.tick(0.26,true,false)
	t.check(is_equal_approx(s._dip.gain,0.32),"double strike stays clear through 316 ms")
	s.tick(0.12,true,false)
	var gain := s._dip.gain
	s.blast()
	t.check(gain > 0.32 and gain < 1 and gain == s._dip.gain,"retrigger enters smoothly during recovery")
	s.tick(0.056,true,true)
	t.check(is_equal_approx(s.core.volume_linear,0.52*0.32*0.22),"speech and blast ducking multiply")
	s.tick(0.6,true,false)
	t.check(is_equal_approx(s.core.volume_linear,0.52),"no sustain overshoot")
	s.blast()
	s.tick(0.056,true,false)
	s.tick(0.20,false,false)
	t.check(not s.core.playing and not s.lift.playing and s.ability.playing,"release stops rotors while Q continues")
	s.blast()
	s.tick(0.056,true,false)
	s.set_level(0.0)
	t.check(s._dip.gain==1.0 and not s.ability.playing,"mute cancels dip and accent")
	for stage in 9:
		s.configure(stage,0,0,1.0)
		s.blast()
		t.check(not s.enabled and s.ability.playing and s.ability.stream == Synth.BLAST and absf(Synth.BLAST.get_length()-1.55)<0.01 and Synth.BLAST.loop_mode == AudioStreamWAV.LOOP_DISABLED,"single blast in stage %d" % stage)
		s.wind()
		t.check(s.ability.playing and s.ability.stream == Synth.WIND and absf(Synth.WIND.get_length()-1.8)<0.01 and Synth.WIND.loop_mode == AudioStreamWAV.LOOP_DISABLED,"single wind in stage %d" % stage)
		s.tick(0.1,false,true)
		t.check(s.ability.volume_linear < 0.102,"all tools duck accents during dialogue")
		s.pause()
		t.check(not s.ability.playing,"pause stops ability")
	s.pause()
	playback = null
	s.free()
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
