extends SceneTree
## Focused case `music`: room music transitions and dialogue ducking.
##   - both room tracks are local looping streams
##   - activation fades in only the current room; pausing fades out and pauses
##   - a room change crossfades over the documented time and stops the old track
##   - ducking drops the level quickly and recovers gently; the volume setting scales it
##   - in the real game scene, dialogue and the fan duck the music and a room change
##     switches the track (driven on a staged save, not a replayed progression)
## The headless audio driver is silent; the case checks the mixer state it would play.
##
## godot --headless --path . --script res://verify/focused/music.gd -- --save-dir=<new dir>

const Fixture = preload("res://verify/focused/fixture.gd")
const RoomMusic = preload("res://game/room_music.gd")
const STEP := 1.0 / 60.0

var t: Fixture
var music: RoomMusic

func _initialize() -> void:
	t = Fixture.new("music")
	run.call_deferred()

func run() -> void:
	check_tracks()
	music = RoomMusic.new()
	root.add_child(music)
	music.set_process(false) # Step the mixer with a fixed clock.
	check_fade_in()
	check_crossfade()
	check_ducking()
	check_pause()
	music.queue_free()
	var path := Fixture.arg("save-dir")
	if t.check(not path.is_empty(), "runner passed an isolated --save-dir"):
		await check_game_wiring(path)
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)

func step(seconds: float) -> void:
	for frame in roundi(seconds / STEP):
		music._process(STEP)

func near(a: float, b: float) -> bool:
	return absf(a - b) <= 0.001 * maxf(absf(a), absf(b)) + 0.000001

func level(index: int) -> float:
	var player: AudioStreamPlayer = music._players[index]
	return db_to_linear(player.volume_db) if player.playing else 0.0

func check_tracks() -> void:
	t.check(RoomMusic.TRIM_DB.size() == RoomMusic.FILES.size(), "each room has a loudness trim")
	for index in RoomMusic.FILES.size():
		var track := RoomMusic.track_for(index) as AudioStreamOggVorbis
		t.check(track != null and track.loop and track.get_length() > 20.0
			and track.resource_path == RoomMusic.track_path(index),
			"room %d track is a local looping Ogg (%.1f s)" % [index, track.get_length() if track else 0.0])

func check_fade_in() -> void:
	music.set_level(1.0)
	step(0.5)
	t.check(level(0) == 0.0 and level(1) == 0.0, "music stays silent until the game is in play")
	music.set_active(true)
	step(0.1)
	var early := level(0)
	step(0.5)
	t.check(early > 0.0 and early < RoomMusic.MAX_GAIN, "lobby track fades in rather than starting at full level")
	t.check(near(level(0), RoomMusic.MAX_GAIN) and level(1) == 0.0, "only the lobby track plays at full level")

func check_crossfade() -> void:
	music.set_room(1)
	step(RoomMusic.CROSSFADE_SECONDS * 0.5)
	var lobby := level(0)
	var dance := level(1)
	t.check(lobby > 0.0 and dance > 0.0 and absf(lobby - dance) < RoomMusic.MAX_GAIN * 0.1,
		"half-way through a room change both tracks play at similar levels")
	step(RoomMusic.CROSSFADE_SECONDS * 0.5 + 0.1)
	t.check(not music._players[0].playing and near(level(1), RoomMusic.MAX_GAIN),
		"after %.1f s the lobby track stops and the dance track is at full level" % RoomMusic.CROSSFADE_SECONDS)
	music.set_room(12)
	step(0.2)
	t.check(music._room == 1 and near(level(1), RoomMusic.MAX_GAIN), "an unknown room index keeps the current track")

func check_ducking() -> void:
	var full := level(1)
	music.set_ducked(true)
	step(0.1)
	# Dialogue must stay clearly audible: at most a third of the music level remains.
	t.check(near(level(1), full * RoomMusic.DUCK_GAIN) and level(1) <= full * 0.34,
		"dialogue ducks the music to %d%% within 0.1 s" % roundi(level(1) / full * 100.0))
	music.set_ducked(false)
	step(0.1)
	var recovering := level(1)
	step(0.4)
	t.check(recovering < full * 0.6 and near(level(1), full), "music recovers gently after dialogue")
	music.set_level(0.5)
	step(0.5)
	t.check(near(level(1), RoomMusic.MAX_GAIN * 0.5), "the volume setting scales the music")
	music.set_level(1.0)
	step(0.5)

func check_pause() -> void:
	music.set_active(false)
	step(0.05)
	t.check(level(1) > 0.0, "pausing fades rather than cutting the music")
	step(0.5)
	var player: AudioStreamPlayer = music._players[1]
	t.check(music._gain == 0.0 and player.stream_paused, "paused music reaches silence and pauses its stream")
	music.set_active(true)
	step(0.5)
	t.check(not player.stream_paused and near(level(1), RoomMusic.MAX_GAIN), "resuming play brings the music back")

func check_game_wiring(path: String) -> void:
	Fixture.stage_fan_shift(path, 0)
	var main := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var game_music: RoomMusic = main.room_music
	t.check(game_music._room == 1 and game_music._active, "the title screen plays the music of the room to come")
	main.native_proof = true # Suppress mouse capture even in this isolated headless scene.
	main._menu_action("resume_game")
	t.check(main.mode == "play" and main.journey.current == 1, "Resume enters the imported club shift")
	await frames_for(0.6)
	t.check(game_music._gain > RoomMusic.MAX_GAIN * main.ledger.settings.volume * 0.9, "play fades the room music in")
	main.cleaner_voice.queue_line(&"remote", 0.0)
	await frames_for(0.25)
	t.check(main.cleaner_voice.speaker.playing and game_music._ducked, "a dialogue line ducks the music")
	main.cleaner_voice.clear()
	await frames_for(0.6)
	t.check(not game_music._ducked and game_music._gain > RoomMusic.MAX_GAIN * main.ledger.settings.volume * 0.9,
		"the music returns when the line ends")
	var door: Node3D = main.venue.doors.back
	main.ledger.position = Vector3(door.position.x, 0, door.position.z - 1.6)
	main.ledger.yaw = PI
	main.ledger.pitch = 0.0
	main.update_pose()
	var club_track: AudioStreamPlayer = game_music._players[1]
	var playback := club_track.get_stream_playback() if club_track.has_stream_playback() else null
	var track_before := club_track.get_playback_position()
	press(KEY_E)
	var at_exit: float = main.journey.pace().seconds
	t.check(main.mode == "door" and main.door_target == 0 and game_music._active
		and game_music._room == 1 and root.gui_get_focus_owner() == main.pages.menus.get_button("TravelButton"),
		"E presents the Lobby report while the club mix stays active")
	await frames_for(1.45)
	t.check(main.journey.pace().seconds == at_exit, "the graph animation cannot advance the play clock")
	# Fixed frames can finish the graph between Dummy mixer callbacks.
	# Yield to the mixer without stepping the report or the play clock again.
	var deadline := Time.get_ticks_msec() + 750
	var track_after := club_track.get_playback_position()
	while track_after == track_before and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		track_after = club_track.get_playback_position()
	t.check(main.mode == "door" and main.room_music == game_music and game_music._room == 1
		and game_music._active and game_music._gain > 0.0 and game_music._players[1] == club_track
		and club_track.playing and not club_track.stream_paused and playback != null
		and club_track.get_stream_playback() == playback and track_after > track_before,
		"the same club track advances through the whole report")
	press(KEY_ENTER)
	t.check(main.ledger.room == 0 and game_music._room == 0, "walking through the door switches to the lobby track")
	t.check(main.mode == "play" and main.journey.current == 0 and game_music._active,
		"accepting the door report resumes the music in the Lobby")
	main.cleaner_voice.clear()
	main.sound.stop_all()
	for player: AudioStreamPlayer in game_music._players:
		player.stop()
	main.queue_free()

func frames_for(seconds: float) -> void:
	var elapsed := 0.0
	while elapsed < seconds:
		await process_frame
		elapsed += root.get_process_delta_time()


func press(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
