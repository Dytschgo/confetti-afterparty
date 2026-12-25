extends SceneTree

const Fixture = preload("res://verify/focused/fixture.gd")
const Sounds = preload("res://game/sounds.gd")
const Field = preload("res://game/paper_field.gd")
const BANK := "res://assets/audio/foley/"

var t := Fixture.new("foley_wave_two")
var sound: Sounds
var events: Array[StringName] = []
var streams: Array[String] = []
var pitches: Array[float] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var save_dir := Fixture.arg("save-dir")
	if not t.check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy",
		"headless display and Dummy audio driver") or not t.check(not save_dir.is_empty(), "isolated --save-dir supplied"):
		t.finish(self)
		return
	if not t.check(not FileAccess.file_exists(save_dir.path_join("shift-0.save"))
		and not FileAccess.file_exists(save_dir.path_join("shift-1.save")), "isolated save directory starts empty"):
		t.finish(self)
		return
	check_bank()
	var game := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._menu_action("start")
	sound = game.sound
	sound.set_process(false)
	sound.cue_dispatched.connect(record)
	check_pickups_and_payout(game)
	check_progress()
	check_fan()
	game.queue_free()
	await create_timer(0.5).timeout
	t.finish(self)

func check_bank() -> void:
	for clip: AudioStream in Sounds.HAND_VARIANTS+Sounds.PROGRESS_FOLEY.values():
		t.check(valid_one_shot(clip), "%s can be heard and ends by itself" % clip.resource_path.get_file())

## Sounds get replaced. Whatever is in the bank must sound once and stop.
func valid_one_shot(clip: AudioStream) -> bool:
	if clip.get_length() < 0.02 or clip.get_length() > 8.0:
		return false
	if clip is not AudioStreamWAV:
		return clip.get("loop") != true
	if clip.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		return false
	var peak := 0
	if clip.format == AudioStreamWAV.FORMAT_16_BITS:
		for index in range(0, clip.data.size(), 2):
			peak = maxi(peak, absi(clip.data.decode_s16(index)))
	return peak > 300 or clip.format != AudioStreamWAV.FORMAT_16_BITS

func check_pickups_and_payout(game: Node) -> void:
	var field: Field = game.ledger.fields[0]
	game.collect(Vector2(100.0, 100.0))
	t.check(events.is_empty(), "a miss dispatches no hand cue")
	for index in 2:
		game.collect(field.points[field.alive.find(1)])
	# The connected ledger reads the shared supplies bag. Stage through its
	# real pickup path without dispatching extra sounds or inventing a payout.
	var target: int = game.ledger.capacity() - 1
	for i in field.points.size():
		if game.ledger.bag >= target:
			break
		if field.alive[i]:
			game.ledger.take(field.points[i])
	t.check(game.ledger.bag == target, "the shared bag has one remaining slot")
	var expected_payout: int = game.ledger.pending + game.ledger.piece_value()
	game.collect(field.points[field.alive.find(1)])
	game.collect(field.points[field.alive.find(1)])
	t.check(events == [&"paper", &"paper", &"paper", &"full"]
		and streams[3].ends_with("/bag_full.wav"), "three successes dispatch paper, crossing capacity thunks once")
	var expected: Array = Sounds.HAND_VARIANTS.map(func(clip: AudioStreamWAV) -> String: return clip.resource_path)
	t.check(streams.slice(0, 3) == expected and pitches.slice(0, 3).all(
		func(pitch: float) -> bool: return pitch >= 0.929999 and pitch <= 1.070001),
		"the three different hand files play in order with pitch within seven percent")
	var station: Vector2 = game.venue.station()
	var docked := Vector3(station.x, 0.0, station.y)
	game.ledger.position = docked
	game.interact()
	game.interact()
	game.ledger.position = Vector3(0.0, 0.0, 0.0)
	game._physics_process(0.016)
	t.check(events.count(&"unload") == 1 and streams[4].ends_with("/station_dock.wav")
		and events.count(&"money") == 0 and game.ledger.cash == 0 and game.ledger.pending == expected_payout,
		"the dock latches once, and leaving the station cancels with the full payout still pending")
	game.ledger.position = docked
	game.interact()
	game._physics_process(game.ledger.unload_duration + 0.01)
	game._physics_process(0.016)
	t.check(events.count(&"unload") == 2 and events.count(&"money") == 1
		and streams.back().ends_with("/cash_commit.wav") and game.ledger.cash == expected_payout
		and game.ledger.pending == 0 and game.ledger.bag == 0,
		"a fresh dock pays once and selects committed-cash PCM")
	# After docking, the lowest remaining ID can be behind furniture.
	for i in field.points.size():
		if field.alive[i] and not field.exposed(field.points[i], game.ledger.radius(), 1,
				false, true, game.ledger.loose_exclusion(), game.camera.global_position).is_empty():
			game.collect(field.points[i])
			break
	t.check(events.back() == &"paper" and streams.back() == expected[0], "hand rotation wraps on the next pickup")

func check_progress() -> void:
	for cue in [&"relic_found", &"photo_complete"]:
		sound.play_effect(cue)
		t.check(events.count(cue) == 1 and streams.back() == Sounds.PROGRESS_FOLEY[cue].resource_path,
			"%s dispatches its own one-shot when called" % cue)

func check_fan() -> void:
	sound.stop_all()
	sound.set_active(true)
	sound.play_effect("fan", 3.0)
	sound.play_effect("fan", 1.0)
	var first: AudioStreamPlayer = sound._world.back()
	var base := db_to_linear(first.volume_db)
	t.check(events.count(&"fan") == 1 and streams.back().ends_with("/fan_blast.wav")
		and is_equal_approx(base, 1.35 * sound._level), "one bounded fan start selects the original from the world pool")
	sound.set_voice_active(true)
	sound._process(0.08)
	t.check(is_equal_approx(db_to_linear(first.volume_db), base * 0.10), "fan reaches 10 percent under dialogue in 80 ms")
	sound.set_voice_active(false)
	sound._process(0.35)
	t.check(is_equal_approx(db_to_linear(first.volume_db), base), "fan recovers from dialogue duck in 350 ms")
	sound.set_active(false)
	sound._process(0.04)
	t.check(first.playing and is_equal_approx(db_to_linear(first.volume_db), base * 0.5), "leaving play halves fan gain by 40 ms")
	sound._process(0.04)
	t.check(not first.playing and events.count(&"fan") == 1, "fan stops by 80 ms without another dispatch")
	sound.set_active(true)
	sound.play_effect("fan", 0.0)
	var far: AudioStreamPlayer = sound._world.back()
	t.check(is_equal_approx(db_to_linear(far.volume_db), base * 0.32), "fan clamps attenuation to a 32 percent minimum")
	sound.set_room(1)
	sound._process(0.08)
	t.check(not far.playing, "changing rooms stops the fan within 80 ms")
	sound.play_effect("fan")
	var reclaimed: AudioStreamPlayer = sound._world.back()
	for index in 12:
		sound.play_effect("full")
		sound.play_ui(&"ui_focus")
	sound.set_active(false)
	sound._process(0.08)
	t.check(sound._world.size() == 6 and sound._world.all(
		func(source: AudioStreamPlayer) -> bool: return source.playing and source.max_polyphony == 1)
		and sound._ui.playing and sound._ui.max_polyphony == 1,
		"mixed bursts stay at six world voices and one UI voice, including after fan eviction")
	t.check(reclaimed.playing and reclaimed.stream == Sounds.PROGRESS_FOLEY[&"full"],
		"fan cleanup leaves its reclaimed player alone")
	sound.stop_all()

func record(id: StringName) -> void:
	if id == &"room_tone" or id == &"ui_denied" or id == &"ui_focus":
		return
	events.append(id)
	streams.append(sound._world.back().stream.resource_path)
	pitches.append(sound._world.back().pitch_scale)
