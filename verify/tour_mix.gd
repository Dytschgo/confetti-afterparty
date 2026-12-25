extends SceneTree
## A short, inaudible mix probe. See docs/tour-mix.md for the companion analysis.
const Sound = preload("res://game/sounds.gd")
const Music = preload("res://game/room_music.gd")
const Cleaner = preload("res://game/cleaner_voice.gd")
const Narrator = preload("res://game/narrator_voice.gd")
const BUSES := ["Master","Music","World","Voice","UI","Ambience"]
var captures := {}
var folder := ""
var rate := 0
var cues := []
var gains := {}
var events := {}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or args.size() != 1:
		quit(2)
		return
	folder = args[0].replace("\\","/").simplify_path()
	var evidence := ProjectSettings.globalize_path("res://evidence/").replace("\\","/").simplify_path()
	if not folder.begins_with(evidence + "/tour-mix-") or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(2)
		return
	probe.call_deferred()

func probe() -> void:
	rate = int(AudioServer.get_mix_rate())
	var sound := Sound.new()
	var music := Music.new()
	var cleaner := Cleaner.new()
	var narrator := Narrator.new()
	for node in [sound, music, cleaner, narrator]:
		root.add_child(node)
		node.set_level(1.0)
	if not narrator.has_all_recordings():
		quit(1)
		return
	for bus in BUSES:
		var i := AudioServer.get_bus_index(bus)
		if i < 0 or AudioServer.get_bus_effect_count(i):
			quit(1)
			return
		var capture := AudioEffectCapture.new()
		capture.buffer_length = 22.0
		captures[bus] = capture
	AudioServer.lock()
	for bus in BUSES:
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), captures[bus])
	AudioServer.unlock()
	var master: AudioEffectCapture = captures.Master
	sound.cue_dispatched.connect(func(id): cues.append(str(id)))
	seed(4819)
	for node in [sound, music, cleaner, narrator]:
		node.set_active(true)
	var start := Time.get_ticks_msec()
	var next_pickup := 1.0
	while true:
		var frames := master.get_frames_available()
		var t := float(frames) / rate
		if Time.get_ticks_msec() - start > 27000:
			printerr("Mix capture stalled at frame ", frames)
			quit(1)
			return
		if t >= 0.2 and not events.has("click"):
			events.click = t
			sound.play_ui(&"ui_click")
		if t >= 0.6 and not events.has("buy"):
			events.buy = t
			sound.play_ui(&"shop_vac_buy")
		if t >= 1 and not events.has("vacuum"):
			events.vacuum = t
			sound.set_vacuum_intent(true)
		if t >= next_pickup and t < 10.78:
			sound.vacuum_pickup(24)
			next_pickup += 0.10
		if t >= 1.7 and not gains.has("normal"):
			gains.normal = [music._players[0].volume_db, sound._loaded.volume_db]
		if t >= 2 and not events.has("narrator"):
			events.narrator = t
			narrator.queue_cue(&"vacuum_sweep",0)
			narrator.update(0)
		if t >= 3 and not gains.has("ducked"):
			gains.ducked = [music._players[0].volume_db, sound._loaded.volume_db]
		if t >= 10.8 and not events.has("stop"):
			events.stop = t
			sound.set_vacuum_intent(false)
		if t >= 11.4 and not events.has("door"):
			events.door = t
			sound.play_door(&"door_latch",0)
			sound.play_door(&"door_open",0)
			music.set_room(1)
			sound.set_room(1)
		if t >= 12.8 and not events.has("cleaner"):
			events.cleaner = t
			cleaner.queue_line(&"dance",0)
			cleaner.update(0)
		if t >= 13.8 and not events.has("fan"):
			events.fan = t
			sound.play_effect("fan")
		if t >= 16.1 and not events.has("cash"):
			events.cash = t
			sound.play_effect("money")
		var speech := narrator.is_audible() or cleaner.speaker.playing
		music.set_ducked(speech)
		sound.set_voice_active(speech)
		if t >= 17:
			break
		await process_frame
	var counts := {}
	# Freeze all captures on the same mixer block before writing their samples.
	AudioServer.lock()
	for bus in BUSES:
		AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(bus),0,false)
	AudioServer.unlock()
	for bus in BUSES:
		var capture: AudioEffectCapture = captures[bus]
		counts[bus] = capture.get_frames_available()
		print(bus," frames ", counts[bus]," lost ",capture.get_discarded_frames())
		if capture.get_discarded_frames() or not counts[bus]:
			quit(1)
			return
		var file := FileAccess.open(folder.path_join(bus + ".f32"),FileAccess.WRITE)
		file.store_buffer(capture.get_buffer(counts[bus]).to_byte_array())
		file.close()
	var report := {"sample_rate":rate,"frames":counts,"gains_db":gains,"events":events,"cues":cues}
	var receipt := FileAccess.open(folder.path_join("capture.json"),FileAccess.WRITE)
	receipt.store_string(JSON.stringify(report,"  "))
	receipt.close()
	for bus in BUSES:
		AudioServer.remove_bus_effect(AudioServer.get_bus_index(bus),0)
	captures.clear()
	for node in [sound, music, cleaner, narrator]:
		node.set_process(false)
		for player in node.get_children():
			if player is AudioStreamPlayer:
				player.stop()
		node.queue_free()
	await create_timer(0.25).timeout
	print("MIX captured ", folder)
	quit(0)
