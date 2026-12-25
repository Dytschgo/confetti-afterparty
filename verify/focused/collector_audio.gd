extends SceneTree
## Run with headless Dummy audio only. No saved game or input device needed.
const Fixture = preload("res://verify/focused/fixture.gd")
const Motor = preload("res://game/scale/collector_audio.gd")
var t := Fixture.new("collector-audio")
const STEP := 1.0/60.0

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	run.call_deferred()

func run() -> void:
	var m := Motor.new()
	root.add_child(m)
	var bus := AudioServer.get_bus_index(&"World")
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(bus,capture)
	var ceiling := 0.0
	for player: AudioStreamPlayer in [m.drive,m.rollers,m.vent]:
		var clip := player.stream as AudioStreamWAV
		t.check(player.bus==&"World" and player.max_polyphony==1 and clip.mix_rate==32000
			and not clip.stereo and clip.format==AudioStreamWAV.FORMAT_16_BITS,"one bounded mono World voice")
		var data := clip.data
		var peak := 0.0
		var energy := 0.0
		for sample in data.size()/2:
			var value := data.decode_s16(2*sample)/32768.0
			peak = maxf(peak,absf(value))
			energy += value*value
		t.check(peak<0.5 and sqrt(energy*2/data.size())>0.08,"audible PCM with headroom")
		if player != m.vent:
			t.check(clip.loop_mode==AudioStreamWAV.LOOP_FORWARD and clip.loop_end==data.size()/2
				and absi(data.decode_s16(0)-data.decode_s16(data.size()-2))<4000,"complete loop and bounded seam")
		else:
			t.check(clip.loop_mode==AudioStreamWAV.LOOP_DISABLED,"air brake cannot loop")
		ceiling += peak*(0.32 if player==m.drive else (0.43 if player==m.rollers else 0.40))
	t.check(ceiling<0.53,"combined machine sample ceiling below 0.53 before master")
	m.set_level(1.0)
	m.tick(STEP,0,0,true,false,false,false)
	t.check(not m.vent.playing and not m.drive.playing and not m.rollers.playing,"parked brake is quiet")
	m.tick(STEP,-1,-1,false,false,false,false)
	var reverse := m.drive.pitch_scale
	t.check(m.drive.playing and not m.rollers.playing,"reverse has traction without brushes")
	for i in 12:
		m.tick(STEP,6.8,1,false,true,false,false)
	var idle := m.rollers.volume_linear
	var pitch := m.rollers.pitch_scale
	t.check(m.drive.pitch_scale>reverse and m.rollers.playing,"speed raises inverter pitch and held suction engages brushes")
	m.collect(0,1000)
	m.tick(STEP,6.8,1,false,true,false,false)
	t.check(is_equal_approx(idle,m.rollers.volume_linear),"miss gives no load accent")
	m.collect(1000,1000)
	m.tick(STEP,6.8,1,false,true,false,false)
	var loaded := m.rollers.volume_linear
	t.check(loaded>idle*1.8 and m.rollers.pitch_scale<pitch,"actual pickup deepens the rollers")
	m.tick(STEP,5,0,true,true,false,false)
	t.check(m.vent.playing,"braking from speed vents once")
	var playback := m.vent.get_stream_playback()
	m.tick(STEP,4,0,true,true,true,false)
	m.tick(STEP,3,0,true,true,true,false)
	t.check(m.vent.get_stream_playback()==playback and m.rollers.volume_linear<loaded*0.25
		and m.vent.volume_linear<0.09,"brake hold keeps the same voice and dialogue ducks both sounds")
	for i in 20:
		m.tick(STEP,6.8,1,false,true,false,true)
	t.check(m.drive.volume_linear<0.10 and m.rollers.volume_linear<idle*0.30,"Q leaves the accent mix clear")
	for i in 20:
		m.tick(STEP,6.8,1,false,true,false,false)
	m.collect(1000,1000)
	m.tick(STEP,6.8,1,false,true,false,false)
	m.tick(STEP,6.5,0,true,true,false,false)
	capture.clear_buffer()
	for i in 12:
		await create_timer(0.06).timeout
		if capture.get_frames_available() >= 0.20*AudioServer.get_mix_rate():
			break
	var frames := capture.get_frames_available()
	var peak := 0.0
	for value in capture.get_buffer(frames):
		peak = maxf(peak,value.abs().x)
	print("COLLECTOR WORLD peak=",peak," frames=",frames," PCM upper bound=",ceiling)
	t.check(frames>0.10*AudioServer.get_mix_rate() and peak>0.07 and peak<0.56,"non-silent summed Dummy World capture")
	for i in 30:
		m.tick(STEP,0,0,true,false,false,false)
	t.check(not m.rollers.playing and not m.drive.playing,"release and parking drain both loops")
	m.tick(STEP,4,1,false,true,false,false)
	m.pause()
	t.check(not m.drive.playing and not m.rollers.playing and not m.vent.playing,"pause cuts all machine voices")
	m.set_level(0.0)
	m.collect(500,500)
	m.tick(STEP,4,-1,true,true,false,false)
	t.check(not m.drive.playing and not m.rollers.playing and not m.vent.playing,"mute suppresses drive, pickup and release")
	m.set_level(0.5)
	for i in 15:
		m.tick(STEP,2,1,false,true,false,false)
	t.check(is_equal_approx(m.rollers.volume_linear,idle*0.5),"resume honors volume without resurrecting a muted load")
	m.pause()
	AudioServer.remove_bus_effect(bus,AudioServer.get_bus_effect_count(bus)-1)
	m.free()
	await create_timer(0.25).timeout
	t.finish(self)
