extends SceneTree
## Silent source check. Drive the game with headless input and stage ledger state at
## transaction boundaries. Step the Foley clock explicitly for envelope and cap checks.

const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/paper_field.gd")
const Sounds = preload("res://game/sounds.gd")
const BANK := "res://assets/audio/foley/"

var t := Fixture.new("foley")
var game: Node
var sound: Sounds
var events: Array[StringName] = []
var seen := {}
var rustle_times: Array[float] = []
var rustle_files: Array[String] = []
var rustle_pitch: Array[float] = []
var trial_start_us := 0
var trial_id: StringName

const Supplies = preload("res://game/campaign/supplies.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	t.check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy",
		"verification uses the headless display and Dummy audio driver")
	check_bank()
	if not t.check(not Fixture.arg("save-dir").is_empty(), "runner passed an isolated --save-dir"):
		t.finish(self)
		return
	root.size = Vector2i(1280, 720)
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	sound = game.sound
	sound.set_process(false)
	sound.cue_dispatched.connect(record)
	await menus()
	check_vacuum()
	check_doors()
	t.check(Sounds.FOLEY.keys().all(func(id: StringName) -> bool: return seen.has(id)),
		"normal game entry points dispatched all 17 manifest cue IDs")
	check_caps()
	sound.stop_all()
	game.queue_free()
	await create_timer(0.5).timeout
	t.finish(self)

func check_bank() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BANK + "manifest.json"))
	var cues: Dictionary = manifest.cues
	t.check(cues.size() == 17 and cues.size() == Sounds.FOLEY.size(), "all 17 manifest cues have runtime resources")
	for id in cues:
		var spec: Dictionary = cues[id]
		var looping: bool = id in ["vac_idle", "vac_loaded", "room_tone"]
		var clip := Sounds.FOLEY.get(StringName(id)) as AudioStreamWAV
		t.check(valid_wav(clip, spec.fallback, looping), "%s decodes with the expected format and loop bounds" % id)
	var variants: Array = cues.vac_paper.fallback_variants
	t.check(Sounds.PAPER_VARIANTS.size() == variants.size() + 1
		and valid_wav(Sounds.PAPER_VARIANTS[1], variants[0], false)
		and valid_wav(Sounds.PAPER_VARIANTS[2], variants[1], false),
		"both additional paper variants decode from the procedural bank")
	t.check([&"UI", &"World", &"Voice", &"Music", &"Ambience"].all(
		func(bus: StringName) -> bool: return AudioServer.get_bus_index(bus) > 0),
		"all five categories route through separate buses")

func valid_wav(clip: AudioStreamWAV, spec: Dictionary, looping: bool) -> bool:
	return (clip != null and clip.resource_path == BANK + spec.file
		and clip.format == AudioStreamWAV.FORMAT_16_BITS and clip.mix_rate == 24000 and not clip.stereo
		and absf(clip.get_length() - float(spec.seconds)) < 0.001
		and (clip.loop_mode == AudioStreamWAV.LOOP_FORWARD and clip.loop_begin == 0 and clip.loop_end == clip.data.size() / 2 - 1
			if looping else clip.loop_mode == AudioStreamWAV.LOOP_DISABLED))

func menus() -> void:
	await layout()
	t.check(game.mode == "title" and not sound._ambience[0].playing, "title screen keeps room tone idle")
	key(KEY_DOWN)
	t.check(events == [&"ui_focus"], "keyboard navigation sounds one deliberate focus change")
	# Resume Game is disabled for a fresh profile. One down selects Settings.
	trial(&"ui_click")
	key(KEY_ENTER)
	t.check(game.mode == "settings" and events == [&"ui_focus", &"ui_click"],
		"settings opens with one ordinary click and silent initial focus")
	events.clear()
	game._menu_action("volume", 0.0)
	t.check(events.is_empty() and sound._ui.volume_db <= -79.9, "saved sound level applies to an active UI voice without slider ticks")
	game._menu_action("volume", 0.75)
	key(KEY_ESCAPE)
	t.check(game.mode == "title" and events == [&"ui_back"], "Escape from Settings emits Back once")
	events.clear()
	key(KEY_UP) # Settings to New Game.
	key(KEY_ENTER)
	t.check(game.mode == "play" and events.has(&"ui_click") and events.has(&"room_tone"),
		"accepting Start begins play and room tone")
	events.clear()
	key(KEY_B)
	await layout()
	t.check(game.mode == "shop" and not game.near_station() and events == [&"ui_click"],
		"B away from the station opens Supplies with a single click")
	key(KEY_DOWN) # Leave initial vacuum focus so a pointer move is meaningful.
	t.check(events == [&"ui_click", &"ui_focus"], "initial shop focus is silent, deliberate keyboard focus sounds once")
	events.clear()
	trial(&"shop_denied")
	await buy("Buy_vacuum")
	t.check(confirmed(&"shop_denied") and game.ledger.cash == 0 and game.ledger.level("vacuum") == 0,
		"an actual disabled-card click emits one shop denial without charging or equipping (%s)" % [events])
	events.clear()
	key(KEY_ENTER)
	t.check(events == [&"shop_denied"] and game.ledger.cash == 0 and game.ledger.level("vacuum") == 0,
		"keyboard activation of the focused disabled card emits the same denial")
	key(KEY_B)
	var station: Vector2 = game.venue.station()
	game.ledger.position = Vector3(station.x, 0.0, station.y)
	game.update_pose()
	check_hand_and_payout()
	events.clear()
	var paid: int = game.ledger.cash
	key(KEY_E)
	t.check(events == [&"ui_denied"] and paid > 0 and game.ledger.cash == paid, "E with an empty bag is denied without duplicate payout")
	game.ledger.cash = 193 # Stage the two exact prices at the transaction boundary.
	key(KEY_B)
	await layout()
	t.check(game.mode == "shop" and game.near_station(), "B at the station opens the same shop")
	events.clear()
	trial(&"shop_vac_buy")
	await buy("Buy_vacuum")
	t.check(confirmed(&"shop_vac_buy") and game.ledger.cash == 85
		and game.ledger.level("vacuum") == 1 and game.cleaner_voice.pending_id == &"vacuum",
		"vacuum purchase commits debit and equipment, queues its story line and suppresses the generic click (%s)" % [events])
	t.check(game.tool_animation.equip_pending, "the purchased vacuum waits to lift until gameplay resumes")
	# Model natural completion before a separate, deliberate navigation.
	sound._ui.stop()
	game.draw_ui()
	events.clear()
	trial(&"shop_upgrade")
	await buy("Buy_wide")
	t.check(confirmed(&"shop_upgrade") and game.ledger.cash == 0 and game.ledger.level("width") == 1,
		"upgrade success emits its distinct confirmation without an ordinary click or payout")
	events.clear()
	key(KEY_B)
	t.check(game.mode == "play" and events == [&"ui_back", &"room_tone"], "B closes the shop with Back and restores room tone")

func check_paid_focus(id: StringName) -> void:
	var playback := sound._ui.get_stream_playback()
	var pitch := sound._ui.pitch_scale
	events.clear()
	for i in 7:
		sound.play_ui(&"ui_focus")
	t.check(sound._ui.playing and events.is_empty() and sound._ui.stream==sound.FOLEY[id]
		and sound._ui.get_stream_playback()==playback and sound._ui.pitch_scale==pitch,
		"rapid navigation preserves "+String(id)+" on the one UI voice")
	sound.play_ui(&"shop_denied")
	t.check(events==[&"shop_denied"] and sound._ui.stream==sound.FOLEY[&"shop_denied"],
		"active purchase never swallows an actual denial")
	sound.play_ui(&"ui_focus")
	t.check(events==[&"shop_denied",&"ui_focus"],"focus resumes on ordinary navigation")
	events.clear()

func check_hand_and_payout() -> void:
	t.check(game.mode == "play" and game.ledger.level("vacuum") == 0, "hand pickup precedes any equipment purchase")
	events.clear()
	game.collect(live_paper())
	# A hand takes a few pieces at once: still one rustle, and all of them are paid.
	var held: int = game.ledger.bag
	t.check(events == [&"paper"] and held >= 1 and held <= Supplies.HANDFUL, "a successful hand pickup emits one legacy paper cue")
	key(KEY_E)
	key(KEY_E)
	game._physics_process(game.ledger.unload_duration + 0.01)
	for index in 3:
		game._physics_process(0.016)
	t.check(events.count(&"money") == 1 and events.count(&"unload") == 1 and game.ledger.cash == held
		and game.ledger.bag == 0 and game.ledger.pending == 0,
		"classic unload pays and emits money exactly once through repeated E and later ticks")

func check_vacuum() -> void:
	game.ledger.pitch = 0.0 # Invalid floor aim separates intent from a confirmed pickup.
	events.clear()
	trial(&"vac_idle")
	hold(true)
	game._physics_process(0.016)
	game._physics_process(0.016)
	t.check(events == [&"vac_start", &"vac_idle"] and sound._idle.playing and not sound._loaded.playing,
		"holding the equipped vacuum starts one idle loop, even with no aim or paper")
	t.check(game.tool_animation.suction_active and game.tool_animation.hose != null,
		"dry suction also engages the equipped nozzle and hose")
	game.collect(Vector2(100.0, 100.0))
	t.check(events == [&"vac_start", &"vac_idle"], "an empty sweep emits no paper or loaded layer")
	game.collect(live_paper())
	step(0.10)
	var loaded := sound._load_mix
	t.check(game.ledger.bag > 0 and events == [&"vac_start", &"vac_idle", &"vac_loaded", &"vac_paper"]
		and sound._loaded.playing and loaded > 0.0, "a confirmed batch raises loaded suction and triggers one rustle")
	step(0.12)
	t.check(is_equal_approx(sound._load_mix, loaded), "the pickup stays in the 250 ms load window")
	step(0.055)
	t.check(sound._load_mix < loaded and sound._load_mix > 0.0, "loaded suction eases out after the rolling window")
	step(0.20)
	t.check(not sound._loaded.playing and sound._idle.playing, "loaded suction fades to idle during a dry hold")
	hold(false)
	game._physics_process(0.016)
	t.check(not game.tool_animation.suction_active, "releasing suction also releases the equipped hose")
	step(0.04)
	t.check(sound._idle.playing and sound._motor_mix < 1.0, "release begins a motor fade")
	step(0.06)
	t.check(events.count(&"vac_stop") == 1 and motor_stopped(), "release plays one wind-down and stops both motor loops")

	hold(true)
	game._physics_process(0.016)
	game.collect(live_paper())
	step(0.10)
	key(KEY_ESCAPE)
	step(0.20)
	t.check(game.mode == "pause" and events.count(&"vac_stop") == 2 and motor_stopped()
		and not sound._ambience[0].playing, "pause winds down the motor and fades out room tone even while held")
	hold(false)
	key(KEY_ESCAPE)
	game._physics_process(0.016)
	t.check(game.mode == "play" and motor_stopped(), "resuming after release leaves the vacuum off")

func check_doors() -> void:
	var door: Node3D = game.venue.doors.forward
	game.ledger.position = Vector3(door.position.x, 0.0, door.position.z + 1.5)
	game.ledger.yaw = 0
	game.ledger.pitch = 0
	game.update_pose()
	events.clear()
	key(KEY_E)
	t.check(events == [&"door_locked"] and game.ledger.room == 0, "E at the locked gate leaves the room unchanged")
	var field: Field = game.ledger.fields[0]
	t.check(game.ledger.gate_target() == field.points.size(), "connected Lobby requires every piece")
	var remove := PackedInt32Array()
	for id in field.alive.size():
		if field.alive[id]:
			remove.append(id)
	field.remove(remove, field.left - 1)
	# Direct removal skips the two find payouts. Restore their flags so the
	# final pickup isolates the room bonus, as it would after a normal sweep.
	game.lobby.restore()
	game.rebuild_paper()
	key(KEY_E)
	t.check(game.mode == "play" and events == [&"door_locked", &"door_locked"] and not game.journey.can_travel(1),
		"the last Lobby scrap still locks travel")
	var last := live_paper()
	var cash: int = game.ledger.cash
	game.collect(last)
	game.collect(last)
	t.check(field.left == 0 and game.ledger.cash == cash + 150 and game.venue.doors.forward.unlocked
		and game.mode == "play" and game.journey.can_travel(1), "100% grants the Lobby bonus once and unlocks the next report")
	t.check(game.ledger.gate_open() and events.count(&"door_latch") == 1,
		"the threshold-crossing pickup emits the unlock once")
	hold(true)
	game._physics_process(0.016)
	step(0.20)
	events.clear()
	key(KEY_E)
	hold(false)
	t.check(game.mode == "door" and game.door_target == 1 and game.ledger.room == 0
		and root.gui_get_focus_owner() == game.pages.menus.get_button("TravelButton")
		and events == [&"vac_stop"], "report releases the motor and waits for explicit travel (%s)" % [events])
	events.clear()
	trial(&"door_open")
	key(KEY_ENTER)
	t.check(game.mode == "play" and game.ledger.room == 1 and events.count(&"door_open") == 1
		and events.count(&"room_tone") == 1 and events.size() == 2,
		"an unlocked crossing starts one door motion and one new room tone (%s)" % [events])
	step(0.60)
	t.check(motor_stopped() and sound._ambience[0].playing and sound._ambience[1].playing
		and is_equal_approx(sound._room_mix, 0.5) and not events.has(&"door_close"),
		"both tones crossfade at mid-transition and the door has not closed yet")
	step(0.20)
	t.check(events.count(&"door_close") == 1, "the transition fires one close at its fixed end")
	step(0.50)
	t.check(not sound._ambience[0].playing and sound._ambience[1].playing and events.count(&"door_close") == 1,
		"the old room tone stops after 1.2 seconds and the close does not repeat")
	var station: Vector2 = game.venue.station()
	game.ledger.position = Vector3(station.x, 0.0, station.y)
	hold(true)
	game._physics_process(0.016)
	step(0.10)
	events.clear()
	key(KEY_E)
	game._physics_process(0.016)
	step(0.10)
	game._physics_process(0.016)
	hold(false)
	t.check(game.ledger.unload_elapsed >= 0.0 and motor_stopped() and events == [&"vac_stop", &"unload"],
		"unloading winds down the vacuum and blocks restart during the held input")

func check_caps() -> void:
	# A keyboard player can move the next highlight before the audio mix
	# even sees this success. A hover must not replace the paid sound.
	sound.play_ui(&"shop_vac_buy")
	check_paid_focus(&"shop_vac_buy")
	for tier in range(1,5):
		sound.play_upgrade(tier)
		check_paid_focus(&"shop_upgrade")
	for index in 30:
		sound.play_ui(&"ui_focus")
		sound.play_door(&"door_locked", 0.0)
	var ui_voices := 0
	var world_voices := 0
	for source: AudioStreamPlayer in sound.get_children():
		if source.playing and source.bus == &"UI":
			ui_voices += source.max_polyphony
		if source.playing and source.bus == &"World":
			world_voices += source.max_polyphony
	t.check(ui_voices == 1 and world_voices == 6, "repeated events cap at one UI voice and six world one-shots")
	sound.set_vacuum_intent(true)
	sound.vacuum_pickup(4)
	t.check(sound._idle.playing and sound._loaded.playing and sound._world.size() == 6,
		"the idle and loaded loops have dedicated players outside the world one-shot cap")
	sound.set_vacuum_intent(false)
	step(0.30)
	rustle_times.clear()
	rustle_files.clear()
	rustle_pitch.clear()
	for index in 98:
		sound.vacuum_pickup(4)
		step(0.01)
	var spaced := true
	for index in range(1, rustle_times.size()):
		spaced = spaced and rustle_times[index] - rustle_times[index - 1] >= 0.249999
	var cycle := rustle_files.slice(0, 3)
	cycle.sort()
	var paths := Sounds.PAPER_VARIANTS.map(func(clip: AudioStreamWAV) -> String: return clip.resource_path)
	paths.sort()
	t.check(rustle_times.size() == 4 and spaced and cycle == paths and rustle_files[0] == rustle_files[3],
		"paper dispatch admits four spaced batches per second and cycles all three local variants")
	t.check(rustle_pitch.all(func(pitch: float) -> bool: return pitch >= 0.929999 and pitch <= 1.070001),
		"paper pitch stays within seven percent")

func motor_stopped() -> bool:
	return not sound._idle.playing and not sound._loaded.playing

func live_paper() -> Vector2:
	var field: Field = game.ledger.fields[game.ledger.room]
	return field.points[field.alive.find(1)]

func trial(id: StringName) -> void:
	trial_id = id
	trial_start_us = Time.get_ticks_usec()

func record(id: StringName) -> void:
	events.append(id)
	seen[id] = true
	if id == trial_id:
		print("TRIAL Dummy dispatch %s: %d us" % [id, Time.get_ticks_usec() - trial_start_us])
		trial_id = &""
	if id == &"vac_paper":
		rustle_times.append(sound._clock)
		rustle_files.append(sound._world.back().stream.resource_path)
		rustle_pitch.append(sound._world.back().pitch_scale)

func step(seconds: float) -> void:
	var elapsed := 0.0
	while elapsed < seconds:
		var delta := minf(0.01, seconds - elapsed)
		sound._process(delta)
		elapsed += delta

func layout() -> void:
	for index in 3:
		await process_frame

func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()

## A row only picks the item, the button beside the list buys it.
func buy(id: String) -> void:
	await click(id)
	await click("BuyButton")

## One answer to a purchase, after nothing but quiet focus changes.
func confirmed(id: StringName) -> bool:
	return events.count(id) == 1 and events.back() == id and events.all(func(e: StringName) -> bool: return e in [id,&"ui_focus"])

func click(id: String) -> void:
	var button: BaseButton = game.pages.shop.find_child(id, true, false)
	if not t.check(button != null, "%s is present for pointer input" % id):
		return
	var at: Vector2 = game.ui.click_position(button)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	hold(true, at)
	hold(false, at)
	await layout()

func hold(down: bool, at := Vector2.ZERO) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	event.global_position = at
	Input.parse_input_event(event)
	Input.flush_buffered_events()
