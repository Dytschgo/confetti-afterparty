extends "res://verify/focused/room_gallery.gd"
## Real-time, silent listening passes. Use a fresh save and output directory.
## --headless --audio-driver Dummy --script res://verify/focused/room_mix.gd --
## --collection-06 --save-dir=<new> --out=<new> --room=0..12 [--part=1]
## Part 1 selects the next load, Neon prizes, Ocean departure or held fire.
## --beds records 18 s at rest, then portraits, a delivery or workshop locks.
## --event-voice stages a full quiet interval before the Winter or Neon event.
## --audition-tide swaps only the wave and gate for a local Tidal audition.
const Fixture = preload("res://verify/focused/fixture.gd")
const BUSES := [&"Master", &"World", &"Music", &"Voice", &"Ambience"]
var tapes := {}
var players := []
var previous := {}
var start := 0
var marks := PackedStringArray()
var part := 0
var audition_tide := false

func _initialize() -> void:
	save = Fixture.arg("save-dir")
	out = Fixture.arg("out")
	room = int(Fixture.arg("room"))
	part = int(Fixture.arg("part","0"))
	audition_tide = room == 9 and Fixture.flag("audition-tide")
	if not save.is_absolute_path() or DirAccess.dir_exists_absolute(save) or not out.is_absolute_path() \
			or DirAccess.dir_exists_absolute(out) or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	set_meta("record_room_mix",true)
	Engine.max_fps = 90
	node_added.connect(func(p: Node) -> void:
		if p is AudioStreamPlayer or p is AudioStreamPlayer3D or p is AudioStreamPlayer2D:
			players.append(p))
	for bus in BUSES:
		var tape := AudioEffectRecord.new()
		tape.format = AudioStreamWAV.FORMAT_16_BITS
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), tape)
		tapes[bus] = tape
	_run.call_deferred()

func _mark(label: String) -> void:
	marks.append("%.3f %s" % [(Time.get_ticks_msec()-start)*0.001,label])

func _trace() -> void:
	var now := {}
	var voices := 0
	for p in players:
		if not is_instance_valid(p) or not p.playing or p.stream_paused or not p.stream:
			continue
		var pos: float = p.get_playback_position()
		var id: int = p.get_instance_id()
		var file: String = p.stream.resource_path.get_file()
		if not previous.has(id) or previous[id][0] != file or pos+0.005 < previous[id][1]:
			_mark("%s %s %.2fx %.1fdB" % [p.bus, file, p.pitch_scale, p.volume_db])
			if room == 5 and file == "blast.wav":
				var show = game.deliveries.show_node
				_mark("beat %.3f" % wrapf(show._until_beat(0.0),-show.BEAT/2,show.BEAT/2))
		now[id] = [file,pos]
		if p.bus == &"Voice" and p.volume_db > -50.0:
			voices += 1
	previous = now
	if voices > 1:
		_mark("OVERLAP")
	if room == 1 and game.club:
		var music = game.room_music
		var slot: int = music._slots.find(1)
		if slot >= 0 and game.club._beat_at < 0.012:
			var at: float = music._players[slot].get_playback_position()+AudioServer.get_time_since_last_mix()-AudioServer.get_output_latency()
			_mark("light %.3f" % wrapf(at-game.club._beat_at,-0.2459,0.2459))

func _run() -> void:
	if audition_tide:
		# Substitute the two takes only inside this isolated listening process.
		preload("res://assets/audio/tidal/swell.wav").take_over_path("res://assets/audio/arcade/wake.wav")
		preload("res://assets/audio/tidal/sluice.wav").take_over_path("res://assets/audio/forge/shutter.wav")
	if room < 11:
		journey = _prepare()
		set_meta("journey_session", journey)
		game = load("res://main.tscn" if room < 2 else "res://game/scale/grand_tour.tscn").instantiate()
	else:
		set_meta("factory_launch",{"mode":"valley" if room == 11 else "boss","save_dir":save,"confetti":1000000000})
		game = load("res://game/factory/factory_host.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.0)
	if room >= 2 and room < 11:
		_unpause()
	start = Time.get_ticks_msec()
	for tape in tapes.values():
		tape.set_recording_active(true)
	process_frame.connect(_trace)
	await _wait(1.0)
	if Fixture.flag("beds"):
		# Keep real audio time comparable even on loaded machines where the
		# Dummy mixer lags behind scene time. Leave event timing to the scene.
		if room in [2,5,6,7,10]:
			var music = game.music
			var slot: int = music._slots.find(room)
			var bed: AudioStreamPlayer = music._players[slot]
			while bed.playing and bed.get_playback_position() < 18.0 and Time.get_ticks_msec() - start < 30000:
				await process_frame
		else:
			await _wait(17.0)
		if room == 2:
			var show = game.find_child("SunriseShow", true, false)
			for portrait in 3:
				_mark("portrait %d" % portrait)
				show.hang(portrait)
				await _wait(4.0)
			await _wait(5.0)
		elif room == 11:
			await _locks()
		elif room in [5,6,7,10]:
			await _load_show()
	else:
		await _events()
	await _finish()

func _events() -> void:
	match room:
		0,1: await _hotel()
		2:
			_mark("intake")
			game.sound.set_vacuum_intent(true)
			await _wait(2.0)
			game.sound.set_vacuum_intent(false)
			await _wait(8.0)
		3: await _garden()
		4: await _ocean()
		8: await _foundry()
		11: await _locks()
		12: await _fight()
		_: await _load_show()

func _finish() -> void:
	await _wait(1.0)
	process_frame.disconnect(_trace)
	_mark("end")
	for tape in tapes.values():
		tape.set_recording_active(false)
	for bus in BUSES:
		var wav: AudioStreamWAV = tapes[bus].get_recording()
		if not wav or wav.save_to_wav(out.path_join(str(bus)+".wav")) != OK:
			quit(1)
			return
	var log_file := FileAccess.open(out.path_join("events.txt"),FileAccess.WRITE)
	log_file.store_string("\n".join(marks))
	log_file.close()
	print("MIX ",room," ",marks[-1])
	game.process_mode = Node.PROCESS_MODE_DISABLED
	for p in players:
		if is_instance_valid(p):
			p.stop()
	await _wait(0.35)
	game.free()
	if has_meta("journey_session"):
		remove_meta("journey_session")
	await _wait(0.4)
	quit()

func _load_show() -> void:
	if room == 5 and part == 1:
		for site in [1,2,0]:
			_mark("prize %d" % site)
			game.arena_show.won(site,game)
			await _wait(10.0)
		return
	if room == 5 and Fixture.flag("event-voice"):
		await _wait(12.0)
		game._audio.pace.observe(91.0,false)
	var d = game.deliveries
	if audition_tide:
		d.show_node._loop.max_db = -5.0
		_mark("preview wave %.2f gate %.2f" % [d.show_node._loop.stream.get_length(),game.tidal_crossing.GATE_SOUND.get_length()])
	if part == 1:
		game.field.release_wave()
		game.field.land(2.0)
	_mark("delivery %d" % part)
	d.start()
	var length: float = d.show_node.seconds(part)-d.clock
	await _wait(10.0 if room == 5 and (Fixture.flag("event-voice") or Fixture.flag("beds")) else minf(41.0,length+0.4))
	if room == 9:
		var c = game.tidal_crossing
		game.eye.position = c.to_global(Vector3(0,1.6,-5.5))
		game.eye.look_at(c.to_global(c._lid.position))
		await _wait(2.0)
		_mark("clam %s" % c.interact(game.eye))
		await _wait(2.0)

func _foundry() -> void:
	for i in 3:
		_mark("seal %d" % i)
		for c in game.forge._columns[i]:
			game.field.live_count -= game.field.remaining[c]
			game.field.remaining[c] = 0
		game.tour.removed = game.field.total-game.field.live_count
		game.forge.refresh(game.field)
		game._reveal_seals(false)
		await _wait(2.6)
	if part == 0:
		for i in 3:
			_mark("glass %d" % i)
			game.arcade._mask |= 1 << i
			await _wait(1.6)
	await _load_show()

func _fight() -> void:
	var b = game._active
	b.ai_enabled = false
	b.skip_intro()
	b._player.position = Vector3(0,0,2.6)
	b._iframes = 30.0
	b.attacks().cue.connect(func(cue: StringName, _at: Vector3) -> void: _mark(str(cue)))
	await _wait(1.65)
	b._gun_form = true
	b._trigger_held = part == 1
	await _wait(0.35)
	_mark("claw")
	b.force_attack(&"claw")
	await _wait(0.7)
	b._trigger_held = false
	await _wait(2.0)
	_mark("ring")
	b._phase = 2
	b.force_attack(&"overhead")
	await _wait(1.35)
	b._magazine = b.MAGAZINE_SIZE
	b._trigger_held = part == 1
	await _wait(0.9)
	b._trigger_held = false
	await _wait(1.75)
	_mark("dry")
	b._magazine = 2
	b._spare = 0
	b._trigger_held = true
	await _wait(1.5)
	b._trigger_held = false
	await _wait(1.0)
	_mark("ending")
	b._damage_boss(9999.0,false,0.0)
	await _wait(11.0)

func _locks() -> void:
	var v = game._active
	for i in 4:
		var site = v.world.factories[i]
		v.player_pos = site.position+site.trunk_at
		v._interact()
		v.player_pos = site.position+site.core_at
		v._interact()
		var hand = preload("res://verify/focused/lock_hand.gd").new()
		_mark("lock %d" % i)
		var limit := Time.get_ticks_msec() + 15000
		while v._dial == i and Time.get_ticks_msec() < limit:
			await physics_frame
			var was: bool = hand.down
			if hand.wants(v._lock, 1.0/60.0) != was:
				v._keys[KEY_E] = hand.down
				if hand.down: v._press_lock()
				else: v._release_lock()
		await _wait(2.4)
	_mark("armed %d" % v.armed)

func _garden() -> void:
	var w = game.press.works
	game.eye.position = Vector3(0,1.6,4.7)
	_mark("thaw")
	w._wake(0)
	await _wait(7.5)
	game.eye.position = Vector3(-3.1,1.6,1.2)
	for i in 3:
		_mark("press %d" % i)
		game.link.interact()
		await _wait(0.8)
	await _wait(2.0)
	game.eye.position = Vector3(6.5,1.6,-9.0)
	_mark("falls")
	w._wake(3)
	await _wait(10.0)
	if Fixture.flag("event-voice"):
		game._audio.pace.observe(91.0,false)
	_mark("bloom")
	w._bloom()
	await _wait(6.5)

func _ocean() -> void:
	if part == 0:
		for i in 3:
			_mark("gift %d" % i)
			game.arcade._mask |= 1 << i
			await _wait(10.0)
	else:
		_mark("ropeway")
		game.field.gather(game.eye.position,game.field.floor_left()/3)
		game.tour.removed = game.field.total-game.field.live_count
		await _wait(8.0)
		_mark("departure")
		game.field.gather(game.eye.position,game.field.floor_left())
		game.tour.removed = game.field.total-game.field.live_count
		await _wait(29.0)

func _hotel() -> void:
	if room == 0:
		_mark("bell")
		game.lobby.ring(game.sound)
		await _wait(2.6)
		for i in 5:
			_mark("light %d" % i)
			game.lobby.step = i+1
			await _wait(1.6)
		await _wait(2.0)
	else:
		game.ledger.remote = true
		_mark("fan")
		game.start_fan()
		await _wait(5.0)
		_mark("runway")
		game.club._due_notes = game.club.PAIRS
		await _wait(3.0)
		_mark("closing")
		game.club.done.fill(true)
		game.club.show_left = game.club.SHOW_SECONDS
		game.club.celebrate(&"runway",game.sound)
		await _wait(7.0)
