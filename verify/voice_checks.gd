extends SceneTree

const CleanerVoice = preload("res://game/cleaner_voice.gd")
const Sounds = preload("res://game/sounds.gd")
const AUDIO_DIR := "res://assets/audio/night_shift/"

var failures := 0
var voice: CleanerVoice
var started: Array[StringName] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	check_local_audio()
	reset_voice()
	await check_pause()
	reset_voice()
	check_barks()
	reset_voice()
	check_queued_event()
	voice.free()
	# Let the headless audio server release the streams stopped during the checks.
	await create_timer(0.5).timeout
	if failures == 0:
		print("Voice checks passed: local MP3s, pause/resume, barks, and event priority")
	quit(1 if failures else 0)

func reset_voice() -> void:
	if is_instance_valid(voice):
		voice.free()
	started.clear()
	voice = CleanerVoice.new()
	root.add_child(voice)
	voice.rng.seed = 4819
	voice.line_started.connect(func(id: StringName): started.append(id))

func check_local_audio() -> void:
	for bank: Dictionary in [CleanerVoice.EVENTS, CleanerVoice.BARKS]:
		for id: StringName in bank:
			check_mp3(bank[id], str(id) + ".mp3")
	var sounds := Sounds.new()
	root.add_child(sounds)
	var fan := sounds.clips["fan"] as AudioStreamSynchronized
	check(fan != null and fan.stream_count == 2, "fan mixes two layers")
	if fan != null and fan.stream_count == 2:
		check(fan.get_sync_stream(0) is AudioStreamWAV, "fan keeps the synthesized layer")
		check_mp3(fan.get_sync_stream(1), "fan-mechanical.mp3")
	sounds.free()

func check_mp3(stream: AudioStream, filename: String) -> void:
	var mp3 := stream as AudioStreamMP3
	check(mp3 != null and mp3.resource_path == AUDIO_DIR + filename and mp3.get_length() > 0.0 and not mp3.loop,
		"%s is a playable one-shot local MP3" % filename)

func check_pause() -> void:
	voice.set_active(true)
	voice.queue_line(&"start", 1.0)
	voice.update(0.25)
	var quiet_before := voice.quiet_left
	voice.set_active(false)
	voice.update(60.0)
	voice.on_collection()
	check(started.is_empty() and voice.pending_id == &"start", "pause keeps delayed dialogue queued")
	check(is_equal_approx(voice.quiet_left, quiet_before), "pause freezes the cooldown")
	voice.set_active(true)
	voice.update(0.5)
	check(started.is_empty(), "resume preserves the unspent dialogue delay")
	check(is_equal_approx(voice.quiet_left, quiet_before - 0.5), "resume advances the preserved cooldown")
	voice.update(0.25)
	check(started == [&"start"] and voice.speaker.playing, "queued dialogue starts after the rest of its delay")
	await process_frame
	var playback := voice.speaker.get_stream_playback() if voice.speaker.has_stream_playback() else null
	quiet_before = voice.quiet_left
	voice.set_active(false)
	voice.update(60.0)
	check(playback != null and voice.speaker.stream_paused and voice.speaker.has_stream_playback()
		and voice.speaker.get_stream_playback() == playback,
		"pause retains the in-flight playback")
	check(is_equal_approx(voice.quiet_left, quiet_before), "pause preserves the cooldown during dialogue")
	voice.set_active(true)
	check(not voice.speaker.stream_paused and voice.speaker.playing and voice.speaker.get_stream_playback() == playback
		and started == [&"start"], "resume continues the same dialogue once")

func check_barks() -> void:
	voice.quiet_left = 0.0
	voice.on_collection()
	check(started.is_empty(), "inactive collection cannot start an ambient bark")
	voice.set_active(true)
	var heard := {}
	for attempt in range(16):
		voice.on_collection()
		if started.size() != attempt + 1:
			check(false, "eligible active collection starts exactly one bark")
			return
		var id := started[attempt]
		check(voice._has_audio(id), "collection selects a line that has a recording")
		heard[id] = true
		if attempt > 0:
			check(id != started[attempt - 1], "consecutive barks have different IDs")
		check(voice.quiet_left >= CleanerVoice.BARK_QUIET_MIN and voice.quiet_left <= CleanerVoice.BARK_QUIET_MAX, "bark resets the cooldown")
		voice.stop_ambient()
		voice.update(voice.quiet_left - 0.25)
		voice.on_collection()
		check(started.size() == attempt + 1, "collection respects the remaining cooldown")
		voice.update(0.25)
	check(heard.size() > 2, "bark selection varies beyond two alternating IDs")

func check_queued_event() -> void:
	voice.set_active(true)
	voice.update(voice.quiet_left)
	voice.on_collection()
	check(started.size() == 1 and voice.speaker.playing, "an ambient bark is in flight")
	var bark := voice.speaker.get_stream_playback()
	voice.queue_line(&"vacuum", 0.5)
	check(voice.speaker.playing and voice.speaker.get_stream_playback() == bark, "queuing dialogue preserves the active bark")
	voice.quiet_left = 0.0
	voice.update(0.25)
	voice.on_collection()
	check(started.size() == 1, "a queued event suppresses an eligible bark while waiting")
	voice.update(0.25)
	check(started.size() == 1 and voice.pending_id == &"vacuum", "a due event waits for the bark")
	voice.speaker.stop()
	voice.story_left = 0.0 # A recording also holds the next line for its own length.
	voice.update(0.0)
	check(started.size() == 2 and started.back() == &"vacuum", "queued dialogue plays next")
	voice.queue_line(&"remote", 0.0)
	voice.update(0.0)
	check(started.size() == 2 and voice.speaker.playing, "queued dialogue waits for in-flight dialogue")
	voice.speaker.stop() # Simulate the end of the clip without a wall-clock wait.
	voice.story_left = 0.0
	voice.update(0.0)
	check(started.size() == 3 and started.back() == &"remote", "waiting dialogue starts when the speaker is free")

func check(condition: bool, detail: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", detail)
