extends SceneTree
## Optional World bus render with --headless --script res://verify/focused/kart_audio.gd -- --demo
const Fixture = preload("res://verify/focused/fixture.gd")
const Sound = preload("res://game/scale/activities/activity_audio.gd")
const Trials = preload("res://game/scale/activities/neon/trials.gd")
const Motor = Sound.KartAudio
const STEP := 1.0 / 60.0

var t := Fixture.new("kart-audio")
var mix := Sound.new()
var game := Trials.new(1, false)

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game.race = Trials.Race.new(false, 5)
	root.add_child(mix)
	mix.setup(Sound.Record.NEON, 1, game)
	mix.advance(game, 0.0, 1.0)
	if Fixture.flag("demo"):
		await _demo()
		await _release_mixer()
		quit()
		return
	var race := game.race
	var me := race.karts[0]
	var voice := mix._kart
	var engine := voice.engine
	for bed in mix._beds:
		var wav := bed.stream as AudioStreamWAV
		t.check(bed.bus == &"World" and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end > 0, "continuous World loop")
	_drive(160, 0.0)
	var idle := engine.rpm
	t.check(mix._beds[0].pitch_scale >= 0.80 and mix._beds[2].volume_linear < 0.001, "grid idle keeps the original block tone")
	_drive(32, 1.0)
	t.check(engine.rpm > idle * 2 and me.pace() == 0.0 and mix._cues.has(Motor.GRID), "pre-launch revs and lights")
	_drive(30, 0.0)
	t.check(mix._cues.has(Motor.GREEN) and not race.boosts, "green without launch assist")
	_drive(28, 1.0)
	var high := engine.rpm
	_drive(8, 1.0)
	t.check(engine.gear == 1 and engine.rpm < high and mix._cues.has(Motor.SHIFT), "shift drops rpm while accelerating")
	_drive(67, 1.0)
	t.check(engine.gear >= 3 and mix._held[&"beat"] == 4, "no repeated start cue after green")
	var power := mix._beds[2].volume_linear
	t.check(absf(mix._beds[2].pitch_scale - 1.0) < 0.10, "cruise stays within ten percent of the exhaust take")
	var cruising := engine.gear
	_drive(9, 0.0)
	t.check(mix._beds[2].volume_linear < power * 0.25 and mix._cues.has(Motor.OVERRUN), "lift unloads headers and pops")
	_drive(10, -1.0)
	t.check(mix._beds[3].volume_linear > 0.05, "braking scrub")
	t.check(engine.gear < cruising, "deceleration selects a lower gear")
	me.velocity = me.forward() * 18.0 + me.forward().orthogonal() * 6.0
	me.pedal = 0.0
	mix.advance(game, 0.2, 1.0)
	t.check(mix._beds[3].volume_linear > 0.15, "side slip without brake input")
	me.flying = true
	mix.advance(game, 0.3, 1.0)
	t.check(mix._beds[3].volume_linear < 0.01, "no tyre scrub in flight")
	var rival := race.karts[1]
	var source := voice.rivals[0]
	var right := Vector2(cos(race.lens.yaw), -sin(race.lens.yaw))
	var center := root.get_visible_rect().size.x * 0.5
	me.velocity = Vector2.ZERO
	rival.velocity = -right * 20.0
	rival.pos = me.pos + right * 4.0
	mix.advance(game, 0.35, 1.0)
	var approaching := source.pitch_scale
	t.check(source.position.x > center and source.volume_linear > 0.01 and source.bus == &"World", "rival on right")
	rival.pos = me.pos - right * 4.0
	mix.advance(game, 0.35, 1.0)
	t.check(source.position.x < center and source.pitch_scale < approaching * 0.85, "pass crosses stereo field and recedes")
	rival.pos = me.pos - right * 45.0
	mix.advance(game, STEP, 1.0)
	t.check(not source.playing and source.volume_linear == 0.0, "distant rivals release their playback")
	rival.pos = me.pos - right * 4.0
	mix.advance(game, 0.25, 1.0)
	mix.advance(game, 0.0, 0.0)
	var muted := true
	for player in mix.get_children():
		if player.playing and player.volume_linear >= 0.0001:
			muted = false
	t.check(muted, "instant mute covers engine, rivals, wind, tyres and cues")
	mix.advance(game, 0.25, 1.0)
	game.won = true
	mix.advance(game, 0.6, 1.0)
	t.check(source.volume_linear < 0.001 and mix._beds[2].volume_linear < 0.001, "results fade")
	game.reset()
	mix.advance(game, 0.0, 1.0)
	t.check(voice.engine.gear == 0 and voice.engine.rpm == Motor.IDLE, "retry returns to idle")
	_drive(216, 1.0)
	_drive(49, 1.0)
	t.check(race.boosts > 0 and voice.engine.gear == Motor.LIMITS.size() - 1, "flying start reaches top gear")
	t.check(voice.engine.rpm <= Motor.REDLINE and mix._cues.has(Motor.VALVE), "boost respects redline and opens the valve")
	t.check(mix._beds[2].pitch_scale <= 1.10, "boost keeps the V10 in its recorded register")
	for car in voice.rivals:
		t.check(car.volume_linear < mix._beds[2].volume_linear * 0.25, "each rival sits behind the driver's V10 at speed")
	race.launches += 1
	race.landings += 1
	race.picked += 1
	race.scrapes += 1
	race.bumps += 1
	mix.advance(game, STEP, 1.0)
	_check_recordings()
	await _release_mixer()
	t.finish(self)


func _release_mixer() -> void:
	# SceneTree timers can expire on a single slow frame before the audio
	# thread has processed a stop. Wait for the real playback references.
	var pending: Array[WeakRef] = []
	for player in mix.get_children():
		if player.has_stream_playback():
			pending.append(weakref(player.get_stream_playback()))
		player.stop()
	mix.free()
	var deadline := Time.get_ticks_msec() + 4000
	while pending.any(func(ref: WeakRef): return ref.get_ref() != null):
		if Time.get_ticks_msec() >= deadline:
			t.check(false, "audio server released all playbacks")
			return
		await process_frame


func _drive(frames: int, gas: float) -> void:
	for frame in frames:
		game.advance(STEP, Vector2(0.0, gas))
		mix.advance(game, STEP, 1.0)


func _demo() -> void:
	var bus := AudioServer.get_bus_index(&"World")
	var record := AudioEffectRecord.new()
	AudioServer.add_bus_effect(bus, record)
	record.set_recording_active(true)
	for frame in 632:
		await physics_frame
		if frame == 462:
			game.trigger_kart_boost()
		var gas := 0.0
		if frame in range(112, 154) or frame in range(217, 352) or frame in range(405, 488):
			gas = 1.0
		elif frame in range(370, 405):
			gas = -1.0
		# Roll through the results fade before the next automatic boost pad.
		if frame == 556:
			game.won = true
		_drive(1, gas)
		if frame % 30 == 0:
			print(frame, " rpm ", roundi(mix._kart.engine.rpm), " gear ", mix._kart.engine.gear + 1, " speed ", game.race.karts[0].pace())
	record.set_recording_active(false)
	var output := record.get_recording()
	AudioServer.remove_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
	print("World bus seconds ", output.get_length())
	var name := Fixture.arg("demo-name", "circuit-drive").get_file().validate_filename()
	print(error_string(output.save_to_wav("res://evidence/" + name + ".wav")))


func _check_recordings() -> void:
	var files := {}
	for source in mix.get_children():
		var wav := source.stream as AudioStreamWAV
		if not t.check(wav != null and wav.resource_path.begins_with("res://assets/audio/circuit/"), "race uses only Circuit recordings"):
			continue
		var path := wav.resource_path
		if files.has(path):
			continue
		files[path] = true
		var raw := AudioStreamWAV.load_from_file(path)
		t.check(raw != null and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.mix_rate == raw.mix_rate and wav.data == raw.data,
			"sample data matches " + path.get_file())
	t.check(files.size() == 11, "all eleven Circuit recordings reached the live mixer")
