extends SceneTree
## Focused case `narrator`: hotel-duty tutorial narrator triggers, priority, reload, pause, and mute.
## Runs headlessly with Godot's Dummy audio driver (silent, no windows).
##
## godot --headless --audio-driver Dummy --path . --script res://verify/focused/narrator.gd -- --save-dir=<new dir>

const Fixture = preload("res://verify/focused/fixture.gd")
const Scene = preload("res://main.tscn")
const Main = preload("res://game/main.gd")
const Ledger = preload("res://game/ledger.gd")
const Field = preload("res://game/paper_field.gd")
const NarratorVoice = preload("res://game/narrator_voice.gd")
const CleanerVoice = preload("res://game/cleaner_voice.gd")
const STEP := 1.0 / 60.0

var t := Fixture.new("narrator")
var base_dir := ""
var run_index := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	t.check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy",
		"verification uses the headless display and Dummy audio driver")
	base_dir = Fixture.arg("save-dir")
	if not t.check(not base_dir.is_empty(), "runner passed an isolated --save-dir"):
		t.finish(self)
		return
	check_script_and_assets()
	root.size = Vector2i(1280,720)
	check_missing_asset_graceful()
	await process_frame # Release the previous scene's input handlers before sending keys.
	await check_fresh_triggers_and_priority()
	await check_skip_and_interrupts()
	await check_shift_ending(false)
	await check_shift_ending(true)
	await check_reload_and_stage_guards()
	await check_pause_and_resume()
	await check_mute_controls()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func silent_wav(seconds := 2.0) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 11025
	var samples := int(seconds * wav.mix_rate)
	var data := PackedByteArray()
	data.resize(samples * 2)
	wav.data = data
	return wav

func install_test_streams(voice: NarratorVoice, seconds := 2.0) -> void:
	for id in NarratorVoice.ORDER:
		voice.set_stream(id, silent_wav(seconds))

func fresh_save(label: String) -> String:
	run_index += 1
	var dir := base_dir.path_join("%02d-%s" % [run_index, label])
	DirAccess.make_dir_recursive_absolute(dir)
	return dir

func spawn_game(save_path: String, with_test_streams := true) -> Main:
	# Main._ready loads from --save-dir; to isolate multiple sub-cases inside one process,
	# clear the shared CLI save directory before spawning, or copy staged files into it.
	clear_dir(base_dir)
	if save_path != base_dir and DirAccess.dir_exists_absolute(save_path):
		copy_saves(save_path, base_dir)
	var game := Scene.instantiate() as Main
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.room_music.set_process(false)
	game.sound.set_process(false)
	if with_test_streams:
		install_test_streams(game.narrator_voice)
	return game

func save_snapshot_to(dest: String) -> void:
	DirAccess.make_dir_recursive_absolute(dest)
	clear_dir(dest)
	copy_saves(base_dir, dest)

func clear_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file in dir.get_files():
		if file.ends_with(".save") or file.ends_with(".writing"):
			DirAccess.remove_absolute(path.path_join(file))

func copy_saves(from_dir: String, to_dir: String) -> void:
	var dir := DirAccess.open(from_dir)
	if dir == null:
		return
	for file in dir.get_files():
		if file.ends_with(".save"):
			var bytes := FileAccess.get_file_as_bytes(from_dir.path_join(file))
			var out := FileAccess.open(to_dir.path_join(file), FileAccess.WRITE)
			out.store_buffer(bytes)
			out.close()

func teardown(game: Main) -> void:
	game.narrator_voice.clear()
	game.cleaner_voice.clear()
	game.sound.stop_all()
	for player: AudioStreamPlayer in game.room_music._players:
		player.stop()
	game.queue_free()

func step_game(game: Main, seconds: float) -> void:
	var frames := maxi(1, roundi(seconds / STEP))
	for _i in frames:
		game._process(STEP)
		game.room_music._process(STEP)
		game.sound._process(STEP)

func check_script_and_assets() -> void:
	t.check(NarratorVoice.ORDER.size() == 5 and NarratorVoice.LINES.size() == 5,
		"narrator defines all five tutorial cues in stage order")
	var valid_meta := true
	for id in NarratorVoice.ORDER:
		var spec: Dictionary = NarratorVoice.LINES.get(id, {})
		var text := str(spec.get("text", ""))
		var direction := str(spec.get("direction", ""))
		var path := NarratorVoice.asset_path(id)
		if text.is_empty() or direction.is_empty() or not path.begins_with("res://assets/audio/narrator/") or not path.ends_with(".mp3"):
			valid_meta = false
	t.check(valid_meta, "every narrator cue has verified dialogue, delivery direction, and MP3 asset path")
	t.check(str(NarratorVoice.LINES[&"hand_pickup"].text).to_lower().contains("left click")
		and str(NarratorVoice.LINES[&"station_unload"].text).contains("E")
		and str(NarratorVoice.LINES[&"buy_vacuum"].text).contains("B")
		and str(NarratorVoice.LINES[&"buy_vacuum"].text).contains("Lobby Vac")
		and str(NarratorVoice.LINES[&"vacuum_sweep"].text).to_lower().contains("sweep wide")
		and str(NarratorVoice.LINES[&"dance_aside"].text).contains("The After Hours"),
		"script matches actual game controls, $108 Lobby Vac, and room name")
	var probe := NarratorVoice.new()
	root.add_child(probe)
	t.check(probe.speaker.bus == &"Voice" and AudioServer.get_bus_index(&"Voice") > 0,
		"narrator routes through the shared Voice bus")
	check_voice_scripts_ship()
	if probe.has_all_recordings():
		t.check(true, "all five local ElevenLabs MP3 narrator recordings are present and valid")
	else:
		print("INFO: narrator MP3 recordings pending external ElevenLabs generation; testing runtime with silent Dummy streams")
		t.check(FileAccess.file_exists("res://assets/audio/narrator/PROVENANCE.md"),
			"narrator provenance and recording spec is checked in")
	probe.free()

## The scripts once sat in a folder the build leaves out, so most lines never played.
func check_voice_scripts_ship() -> void:
	var presets := ConfigFile.new()
	t.check(presets.load("res://export_presets.cfg") == OK, "export settings can be read")
	var excluded := str(presets.get_value("preset.0", "exclude_filter", "")).split(",", false)
	var included := str(presets.get_value("preset.0", "include_filter", "")).split(",", false)
	for file: String in NarratorVoice.SCRIPT_FILES:
		var local := file.trim_prefix("res://")
		t.check(FileAccess.file_exists(file)
			and Array(included).any(func(rule): return local.match(rule.strip_edges()))
			and not Array(excluded).any(func(rule): return local.match(rule.strip_edges())),
			"%s ships with the build" % local)
	var cleaner := CleanerVoice.new()
	root.add_child(cleaner)
	var silent: Array = cleaner.CAPTIONS.keys().filter(func(id): return not cleaner._has_audio(id))
	t.check(cleaner.ROOM_BARKS.size() == 11 and silent.is_empty(),
		"every room has its own cleaner lines and every line has a recording")
	cleaner.free()

func check_missing_asset_graceful() -> void:
	var game := spawn_game(fresh_save("missing"), false)
	# Explicitly remove any loaded streams to test graceful missing-asset behavior.
	for id in NarratorVoice.ORDER:
		game.narrator_voice.set_stream(id, null)
	var cleaner_started: Array[StringName] = []
	game.cleaner_voice.line_started.connect(func(id: StringName): cleaner_started.append(id))
	game._menu_action("new_game")
	step_game(game, 0.9)
	t.check(cleaner_started == [&"start"], "missing narrator assets never block the cleaner's opening line")
	game.cleaner_voice.speaker.stop()
	step_game(game, 0.6)
	t.check(not game.narrator_voice.is_speaking() and not game.room_music._ducked,
		"missing narrator asset does not stall or leave music ducked")
	# Also verify vacuum purchase still plays Nick's vacuum line immediately if narrator MP3 is absent.
	game.ledger.cash = Ledger.FIRST_TOOL_COST
	var station: Vector2 = game.venue.station()
	game.ledger.position = Vector3(station.x, 0.0, station.y)
	game._menu_action("shop")
	game._menu_action("buy", "vacuum")
	t.check(game.cleaner_voice.pending_id == &"vacuum", "missing narrator asset keeps cleaner vacuum line queued")
	game.back()
	step_game(game, 2.2)
	t.check(cleaner_started.back() == &"vacuum", "missing narrator asset never blocks Nick's vacuum reaction")
	teardown(game)

func check_fresh_triggers_and_priority() -> void:
	var game := spawn_game(fresh_save("fresh"), true)
	var narrator_started: Array[StringName] = []
	var cleaner_started: Array[StringName] = []
	var timeline: Array[String] = []
	game.narrator_voice.line_started.connect(func(id: StringName):
		narrator_started.append(id)
		timeline.append("N:" + str(id)))
	game.cleaner_voice.line_started.connect(func(id: StringName):
		cleaner_started.append(id)
		timeline.append("C:" + str(id)))

	# 1. Fresh shift start: Nick speaks first at 0.8s, narrator follows after Nick finishes (zero overlap).
	game._menu_action("new_game")
	t.check(game.cleaner_voice.pending_id == &"start" and game.narrator_voice.pending_id == &"hand_pickup",
		"fresh start queues Nick's opening line and the hand-pickup tutorial")
	step_game(game, 0.85)
	t.check(cleaner_started == [&"start"] and narrator_started.is_empty() and not game.narrator_voice.is_speaking(),
		"Nick's start line fires on time without narrator overlap")
	step_game(game, 1.0)
	t.check(narrator_started.is_empty(), "narrator holds while Nick is still speaking")
	game.cleaner_voice.speaker.stop()
	step_game(game, 1.95)
	t.check(narrator_started.is_empty(), "two seconds to breathe before the welcome answer")
	step_game(game, 0.65)
	t.check(narrator_started == [&"hand_pickup"] and game.narrator_voice.is_speaking(),
		"narrator plays hand_pickup after Nick finishes")
	t.check(game.room_music._ducked and game.sound._voice_active,
		"narrator speech gently ducks room music and world foley")
	t.check(game.ledger.narrator_seen.has("hand_pickup"),
		"started narrator cue records itself in ledger persistence")
	game.narrator_voice.speaker.stop()
	step_game(game, 0.5)
	t.check(not game.room_music._ducked and not game.sound._voice_active,
		"room music and foley recover when narrator finishes")

	# 2. First full bag triggers station_unload; controls are never gated.
	var lobby: Field = game.ledger.fields[0]
	for id in lobby.points.size():
		if game.ledger.bag_full():
			break
		if lobby.alive[id] == 1:
			game.collect(lobby.points[id])
	t.check(game.ledger.bag_full() and game.narrator_voice.pending_id == &"station_unload",
		"filling the starting hand bag queues the station_unload cue")
	step_game(game, 8.1)
	t.check(narrator_started.back() == &"station_unload" and game.narrator_voice.is_speaking(),
		"station_unload plays when the bag fills")

	# Pressing E at the station immediately starts unloading (never gated) without cutting the active tip.
	var unloading := game.narrator_voice.speaker.get_stream_playback()
	var station: Vector2 = game.venue.station()
	game.ledger.position = Vector3(station.x, 0.0, station.y)
	game.interact()
	t.check(game.ledger.unload_elapsed >= 0.0 and game.narrator_voice.is_speaking()
		and game.narrator_voice.speaker.get_stream_playback() == unloading,
		"pressing E immediately starts unloading and preserves the active unload sentence")

	# 3. Completing an unload that reaches $108 triggers buy_vacuum.
	game.ledger.cash = Ledger.FIRST_TOOL_COST - game.ledger.pending
	game._physics_process(game.ledger.unload_duration + 0.05)
	t.check(game.ledger.cash == Ledger.FIRST_TOOL_COST and game.narrator_voice.pending_id == &"buy_vacuum",
		"reaching $108 banked cash queues the buy_vacuum cue")
	step_game(game, 0.5)
	t.check(game.narrator_voice.speaker.get_stream_playback() == unloading
		and game.narrator_voice.current_id == &"station_unload" and not game.cleaner_voice.speaker.playing,
		"successful payout and the next cue both wait for the same playback to finish")
	game.narrator_voice.speaker.stop()
	step_game(game, 2.6)
	t.check(narrator_started.back() == &"buy_vacuum" and game.narrator_voice.is_speaking(),
		"buy_vacuum plays after the payout chime")

	# Opening Supplies pauses an in-flight tip, and cancels an unstarted one.
	game.ledger.settings.subtitles = true
	var advice := game.narrator_voice.speaker.get_stream_playback()
	var retired: Array[StringName] = []
	game.narrator_voice.line_skipped.connect(func(id: StringName): retired.append(id))
	game._menu_action("shop")
	t.check(game.mode == "shop" and not game.narrator_voice.is_speaking(),
		"opening Supplies with B pauses the buy_vacuum cue")

	# Backing out must preserve both the voice and its caption.
	game.back()
	step_game(game, 0.05)
	t.check(retired.is_empty() and game.narrator_voice.speaker.get_stream_playback() == advice
		and game.narrator_voice.is_speaking() and game.pages.subtitles.visible
		and game.pages.subtitles.line.text == NarratorVoice.LINES[&"buy_vacuum"].text,
		"browsing without fitting resumes the original buying instruction")
	game._menu_action("shop")
	# 4. Buying Lobby Vac: bossy delight FIRST, then Nick's dry reaction (zero overlap!).
	game._menu_action("buy", "vacuum")
	t.check(game.ledger.level("vacuum") == 1 and game.cleaner_voice.pending_id == &"vacuum"
		and game.narrator_voice.pending_id == &"vacuum_sweep",
		"buying Lobby Vac queues both vacuum_sweep and Nick's vacuum reaction while still in shop")
	step_game(game, 1.0)
	t.check(narrator_started.back() != &"vacuum_sweep" and not game.cleaner_voice.speaker.playing,
		"neither narrator nor cleaner starts speaking while inside the shop")
	game.back() # Return to play.
	step_game(game, 0.10)
	t.check(retired == [&"buy_vacuum"] and game.narrator_voice.current_id == &""
		and not game.narrator_voice.speaker.playing and not game.cleaner_voice.speaker.playing
		and not game.pages.subtitles.visible and game.pages.subtitles.line.text.is_empty(),
		"fitting the vacuum never resumes a paused order to buy it")
	step_game(game, 8.4)
	t.check(game.pages.subtitles.visible and game.pages.subtitles.line.text == NarratorVoice.LINES[&"vacuum_sweep"].text,
		"the first caption after fitting teaches the sweep")
	t.check(narrator_started.back() == &"vacuum_sweep" and game.narrator_voice.is_speaking()
		and not game.cleaner_voice.speaker.playing and game.cleaner_voice.pending_id == &"vacuum",
		"bossy delight (vacuum_sweep) speaks first while holding Nick's reaction without overlap")
	# Ambient cleaner bark must stay suppressed while narrator is speaking.
	game.cleaner_voice.quiet_left = 0.0
	game.cleaner_voice.on_collection(game.narrator_voice.suppresses_ambient())
	t.check(not game.cleaner_voice.speaker.playing,
		"ambient cleaner barks cannot overlap active narrator speech")
	game.narrator_voice.speaker.stop()
	step_game(game, 0.15)
	t.check(not game.cleaner_voice.speaker.playing,
		"Nick respects the post-narrator turn gap before reacting")
	step_game(game, 2.1)
	t.check(cleaner_started.back() == &"vacuum" and game.cleaner_voice.speaker.playing,
		"Nick's dry reaction plays right after the narrator's turn gap")
	game.cleaner_voice.speaker.stop()

	# 5. Dance floor reveal: Nick's "What happened in here?" lands first, then narrator aside.
	var needed := game.ledger.gate_target()
	var cleaned := lobby.points.size() - lobby.left
	for id in lobby.points.size():
		if cleaned >= needed:
			break
		if lobby.alive[id] == 1:
			lobby.remove(PackedInt32Array([id]), 1)
			cleaned += 1
	var door: Node3D = game.venue.doors.forward
	game.ledger.position = Vector3(door.position.x, 0, door.position.z + 1.5)
	game.ledger.yaw = 0
	game.ledger.pitch = 0
	game.update_pose()
	key(KEY_E)
	t.check(game.mode == "door" and game.door_target == 1 and game.ledger.room == 0
		and root.gui_get_focus_owner() == game.pages.menus.get_button("TravelButton")
		and game.cleaner_voice.pending_id != &"dance" and game.narrator_voice.pending_id != &"dance_aside",
		"opening the report waits for travel confirmation before the reveal")
	key(KEY_ENTER)
	t.check(game.mode == "play" and game.journey.current == 1, "accepting report enters club (%s, room %d, %s)" % [game.mode,game.journey.current,game.campaign_error])
	t.check(game.ledger.room == 1 and game.cleaner_voice.pending_id == &"dance"
		and game.narrator_voice.pending_id == &"",
		"entering The After Hours leaves the reveal to Nick")
	step_game(game, 8.2)
	t.check(cleaner_started.back() == &"dance" and not game.narrator_voice.is_speaking(),
		"Nick gets full space for his dance-floor reveal beat")
	game.cleaner_voice.speaker.stop()
	step_game(game, 0.40)
	t.check(not game.narrator_voice.is_speaking(),
		"narrator leaves breathing room after Nick's dance line")
	t.check(timeline == [
		"C:start", "N:hand_pickup", "N:station_unload", "N:buy_vacuum",
		"N:vacuum_sweep", "C:vacuum", "C:dance"
	], "complete narrator/cleaner turn order matches exact intended sequence (%s)" % [timeline])

	# Save snapshot of completed narrator progression for reload verification.
	game.checkpoint()
	save_snapshot_to(fresh_save("completed-narrator"))
	teardown(game)
	await process_frame

func check_skip_and_interrupts() -> void:
	var game := spawn_game(fresh_save("skip"), true)
	var skipped: Array[StringName] = []
	var cleaner_started: Array[StringName] = []
	game.narrator_voice.line_skipped.connect(func(id: StringName): skipped.append(id))
	game.cleaner_voice.line_started.connect(func(id: StringName): cleaner_started.append(id))
	game._menu_action("new_game")
	game.cleaner_voice.clear()
	step_game(game, 0.5)
	t.check(game.narrator_voice.is_speaking() and game.narrator_voice.current_id == &"hand_pickup",
		"hand_pickup is actively speaking before manual skip")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	game._input(tab)
	t.check(not game.narrator_voice.is_speaking() and skipped == [&"hand_pickup"],
		"pressing Tab in play skips the active narrator line cleanly")

	# Active bark finishes before the narrator takes a turn.
	step_game(game, 100.0)
	game.ledger.levels.vacuum = 1
	game.cleaner_voice.quiet_left = 0.0
	game.cleaner_voice.on_collection(false)
	t.check(game.cleaner_voice.speaker.playing and game.cleaner_voice.talking_ambient,
		"an ambient cleaner bark is in flight")
	game.narrator_voice.seen.erase(&"vacuum_sweep")
	game.narrator_voice.queue_cue(&"vacuum_sweep", 0.0, false, true)
	step_game(game, 0.05)
	t.check(not game.narrator_voice.is_speaking() and game.cleaner_voice.speaker.playing,
		"priority narrator waits for the active cleaner bark")
	game.cleaner_voice.speaker.stop()
	step_game(game, game.cleaner_voice.story_left + 2.2)
	t.check(game.narrator_voice.is_speaking() and not game.cleaner_voice.speaker.playing,
		"narrator takes the next available turn with zero overlap")

	# Stage fan discards queued lines only.
	game.change_room(1)
	game.cleaner_voice.clear()
	game.narrator_voice.clear()
	game.ledger.remote = true
	game.narrator_voice.seen.erase(&"dance_aside")
	game.narrator_voice.queue_cue(&"dance_aside", 0.0, false, false)
	step_game(game, 8.2)
	t.check(game.narrator_voice.is_speaking(), "dance_aside is speaking before stage fan starts")
	game.cleaner_voice.queue_line(&"remote", 0.5)
	game.start_fan()
	t.check(game.narrator_voice.is_speaking() and game.cleaner_voice.pending_id == &"",
		"starting the stage fan preserves speech but cancels obsolete pending lines")
	teardown(game)
	await process_frame

	# Early player mastery cancels pending hand_pickup, and approaching station with paper triggers station_unload.
	var quick := spawn_game(fresh_save("early-mastery"), true)
	var quick_started: Array[StringName] = []
	quick.narrator_voice.line_started.connect(func(id: StringName): quick_started.append(id))
	quick._menu_action("new_game")
	var lobby: Field = quick.ledger.fields[0]
	var picked := 0
	for id in lobby.points.size():
		if picked >= 2:
			break
		if lobby.alive[id] == 1:
			quick.collect(lobby.points[id])
			picked += 1
	t.check(quick.narrator_voice.pending_id == &"" and quick.narrator_voice.is_seen(&"hand_pickup"),
		"picking up confetti right away suppresses the pending hand_pickup cue")
	quick.cleaner_voice.clear()
	var station: Vector2 = quick.venue.station()
	quick.ledger.position = Vector3(station.x, 0.0, station.y)
	quick._physics_process(STEP)
	t.check(quick.narrator_voice.pending_id == &"station_unload",
		"approaching the station with confetti in the bag queues station_unload")
	step_game(quick, 0.30)
	t.check(quick_started == [&"station_unload"],
		"station_unload plays on station approach before first cash-in")
	quick.narrator_voice.clear()
	quick.narrator_voice.seen.erase(&"station_unload")
	quick.narrator_voice.queue_cue(&"station_unload", 0.25)
	quick.interact()
	step_game(quick, 0.5)
	t.check(quick.narrator_voice.pending_id == &"" and quick_started == [&"station_unload"],
		"unloading before the tip starts discards it")
	teardown(quick)
	await process_frame

func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.physical_keycode = code
		event.keycode = code
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func check_shift_ending(lane_first: bool) -> void:
	var path := fresh_save("lane-first" if lane_first else "last-sweep")
	var staged := Fixture.stage_fan_shift(path, 0)
	staged.fan_on()
	var field: Field = staged.fields[1]
	var last := field.pile_begin + 120
	var target := field.lane_destination(last)
	var loose := -1
	var ids := PackedInt32Array()
	for id in field.points.size():
		if id == last or not field.alive[id]:
			continue
		if lane_first and loose < 0 and id < field.pile_begin and field.points[id].distance_to(target) > 4.0:
			loose = id
			continue
		ids.append(id)
	field.remove(ids, ids.size())
	t.check(field.left == (2 if lane_first else 1) and staged.save_game(), "stage the last lane pickup and optional loose scrap")
	var game := spawn_game(path)
	var voice := game.cleaner_voice
	var heard: Array[StringName] = []
	voice.line_started.connect(func(id: StringName): heard.append(id))
	game._menu_action("resume_game")
	voice.play_line(&"bark_overtime", CleanerVoice.BARKS[&"bark_overtime"], true)
	var overtime := voice.speaker.get_stream_playback()
	var cash := game.ledger.cash
	game.collect(target)
	if lane_first:
		t.check(game.mode == "play" and game.ledger.ending and not game.journey.can_travel(2)
			and game.ledger.cash == cash and voice.pending_id != &"ending",
			"one loose scrap prevents room bonus, Ballroom access and premature ending dialogue")
		game.collect(field.points[loose])
	step_game(game, 1.1)
	t.check(game.mode == "play" and game.ledger.ending and game.ledger.cleared[1]
		and game.ledger.cash == cash + 350 and game.journey.can_travel(2) and game.venue.doors.forward.unlocked,
		"100% opens the Ballroom and pays once without a modal")
	t.check(voice.pending_id == &"" and voice.speaker.playing and voice.speaker.get_stream_playback() == overtime
		and not game.narrator_voice.is_speaking(), "final sweep preserves overtime through the ending delay")
	voice.speaker.stop()
	step_game(game, 4.0)
	t.check(heard == [&"bark_overtime"] and voice.pending_id == &"", "a busy finish drops the stale ending reaction")
	var revision := game.journey.records.generation
	save_snapshot_to(path)
	teardown(game)
	await process_frame
	var reopened := spawn_game(path)
	reopened._menu_action("resume_game")
	reopened.collect(target)
	step_game(reopened, 1.3)
	t.check(revision > 0 and reopened.journey.records.generation == revision and not reopened.journey.records.damaged
		and reopened.journey.current == 1 and reopened.journey.can_travel(2) and reopened.ledger.ending
		and reopened.ledger.cash == cash + 350 and reopened.cleaner_voice.pending_id != &"ending"
		and not reopened.cleaner_voice.speaker.playing, "reopened journey retains full clear without repaying or repeating the ending")
	teardown(reopened)
	await process_frame

func check_reload_and_stage_guards() -> void:
	# A. Reload after hearing hand_pickup: must NOT repeat on reopen.
	var save_a := fresh_save("reload-hand")
	var game_a := spawn_game(save_a, true)
	var started_a: Array[StringName] = []
	game_a.narrator_voice.line_started.connect(func(id: StringName): started_a.append(id))
	game_a._menu_action("new_game")
	game_a.cleaner_voice.clear()
	step_game(game_a, 0.5)
	t.check(started_a == [&"hand_pickup"] and game_a.ledger.narrator_seen.has("hand_pickup"),
		"fresh shift plays and persists hand_pickup")
	save_snapshot_to(save_a)
	teardown(game_a)
	await process_frame

	var reopened_a := spawn_game(save_a, true)
	var started_reopen: Array[StringName] = []
	reopened_a.narrator_voice.line_started.connect(func(id: StringName): started_reopen.append(id))
	reopened_a._menu_action("resume_game")
	reopened_a.cleaner_voice.clear()
	step_game(reopened_a, 2.0)
	t.check(started_reopen.is_empty() and reopened_a.narrator_voice.is_seen(&"hand_pickup"),
		"reloading after hand_pickup does not repeat the cue")
	teardown(reopened_a)
	await process_frame

	# B. Legacy/staged save already past vacuum & in dance floor (no narrator_seen key): zero premature tutorials.
	var save_b := fresh_save("past-stage")
	Fixture.stage_fan_shift(save_b, 0)
	var game_b := spawn_game(save_b, true)
	var started_b: Array[StringName] = []
	game_b.narrator_voice.line_started.connect(func(id: StringName): started_b.append(id))
	game_b._menu_action("resume_game")
	step_game(game_b, 3.0)
	t.check(started_b.is_empty() and NarratorVoice.ORDER.all(func(id: StringName) -> bool:
			return game_b.narrator_voice.is_seen(id)),
		"a save already past the lobby and dance-floor reveal fires zero premature tutorials")
	teardown(game_b)
	await process_frame

	# C. Mid-lobby save with cash already banked (no vacuum yet): hand_pickup and station_unload suppressed.
	var save_c := fresh_save("mid-lobby")
	var staged := Ledger.new()
	staged.setup(4819, save_c)
	staged.cash = 36
	staged.fields[0].remove(PackedInt32Array(range(36)), 36)
	staged.save_game()
	var game_c := spawn_game(save_c, true)
	t.check(game_c.narrator_voice.is_seen(&"hand_pickup") and game_c.narrator_voice.is_seen(&"station_unload")
		and not game_c.narrator_voice.is_seen(&"buy_vacuum") and not game_c.narrator_voice.is_seen(&"vacuum_sweep"),
		"a mid-lobby save skips already-passed hand/unload tips while keeping upcoming Lobby Vac cues eligible")
	teardown(game_c)
	await process_frame

func check_pause_and_resume() -> void:
	var game := spawn_game(fresh_save("pause"), true)
	var started: Array[StringName] = []
	game.narrator_voice.line_started.connect(func(id: StringName): started.append(id))
	game._menu_action("new_game")
	game.cleaner_voice.clear()
	game.narrator_voice.clear()
	game.narrator_voice.queue_cue(&"hand_pickup", 1.0, false, false)
	step_game(game, 0.25)
	game.set_mode("pause")
	step_game(game, 60.0)
	t.check(started.is_empty() and game.narrator_voice.pending_id == &"hand_pickup",
		"pausing freezes a pending narrator cue delay")
	game.set_mode("play")
	step_game(game, 0.50)
	t.check(started.is_empty(), "resuming preserves the unspent narrator delay")
	step_game(game, 0.30)
	t.check(started == [&"hand_pickup"] and game.narrator_voice.is_speaking(),
		"narrator cue starts after the remainder of its delay on resume")
	await process_frame
	var playback := game.narrator_voice.speaker.get_stream_playback() if game.narrator_voice.speaker.has_stream_playback() else null
	game.set_mode("pause")
	step_game(game, 10.0)
	t.check(playback != null and game.narrator_voice.speaker.stream_paused
		and game.narrator_voice.speaker.has_stream_playback()
		and game.narrator_voice.speaker.get_stream_playback() == playback
		and not game.narrator_voice.is_speaking(),
		"pausing mid-line retains the in-flight narrator playback")
	game.set_mode("play")
	t.check(not game.narrator_voice.speaker.stream_paused and game.narrator_voice.is_speaking()
		and game.narrator_voice.speaker.get_stream_playback() == playback and started == [&"hand_pickup"],
		"resuming continues the exact same narrator playback once")
	teardown(game)
	await process_frame

func check_mute_controls() -> void:
	var game := spawn_game(fresh_save("mute"), true)
	var cleaner_started: Array[StringName] = []
	game.cleaner_voice.line_started.connect(func(id: StringName): cleaner_started.append(id))
	game._menu_action("new_game")
	game.cleaner_voice.clear()
	step_game(game, 0.5)
	t.check(game.narrator_voice.is_speaking() and game.narrator_voice.is_audible() and game.room_music._ducked,
		"unmuted narrator is audible and ducks music")
	# Mute via the existing Settings Volume control (VolumeSlider -> _menu_action("volume", 0.0)).
	game._menu_action("volume", 0.0)
	step_game(game, 0.1)
	t.check(game.narrator_voice.speaker.volume_db <= -79.9 and game.narrator_voice.is_muted()
		and not game.narrator_voice.is_audible() and not game.room_music._ducked,
		"setting existing Volume control to 0% mutes the narrator to silence and stops ducking")
	game._menu_action("volume", 0.75)
	step_game(game, 0.1)
	t.check(game.narrator_voice.speaker.volume_db > -10.0 and game.narrator_voice.is_audible(),
		"raising Volume restores narrator audibility")
	# Explicit narrator mute stops playback and never blocks cleaner voice.
	game.narrator_voice.set_muted(true)
	step_game(game, 0.1)
	t.check(not game.narrator_voice.is_speaking() and not game.narrator_voice.blocks_cleaner()
		and not game.room_music._ducked,
		"explicit narrator mute stops playback and releases ducking immediately")
	game.cleaner_voice.queue_line(&"vacuum", 0.1)
	game.narrator_voice.queue_cue(&"vacuum_sweep", 0.0, false, true)
	step_game(game, 2.3)
	t.check(cleaner_started == [&"vacuum"] and not game.narrator_voice.is_speaking(),
		"muted narrator ignores new cues and lets cleaner voice play unblocked")
	teardown(game)
	await process_frame
