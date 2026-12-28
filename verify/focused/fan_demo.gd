extends Node
## Staged stage-fan scene shared by the headless `fan` case and the opt-in watch scene.
## It drives the real game scene (res://main.tscn) from a staged save: sweep the last runway
## obstructions, start the fan through the normal interaction, let the pile settle into the
## lane, then collect the lane without forcing a room transition.
##
## The demo never takes the player's controls: it switches off the game's own input and
## physics handlers (live keys and mouse buttons cannot move or sweep), enters play mode
## without the mouse capture the real menu applies, and keeps the cursor visible.

const Field = preload("res://game/paper_field.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")

signal milestone(name: String)

var game: Node
var check: Callable
var pace := 0.0          ## Seconds between demo actions. 0 means one frame (headless).
var voice_lines: Array[StringName] = []
var duck_seen := false
var duck_gain_seen := 1.0
var counting_fan := false

func _process(delta: float) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		# Defensive: nothing in the demo should capture or confine the cursor.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		check.call(false, "the demo never leaves the cursor captured or confined")
	if not is_instance_valid(game):
		return
	if game.room_music._ducked:
		duck_seen = true
		duck_gain_seen = minf(duck_gain_seen, game.room_music._gain / maxf(0.0001, game.room_music.MAX_GAIN * game.room_music._level))
	if counting_fan and game.fan_time > 0.0:
		# The game's physics handler is off; run the same countdown it uses.
		game.fan_time -= delta
		if game.fan_time <= 0.0:
			counting_fan = false
			game.finish_fan()

func play(main: Node, checker: Callable, seconds_between_actions: float) -> bool:
	game = main
	check = checker
	pace = seconds_between_actions
	game.cleaner_voice.line_started.connect(func(id: StringName): voice_lines.append(id))
	game.set_physics_process(false)
	game.set_process_input(false)
	game.set_process_unhandled_input(false)
	var ledger: Ledger = game.ledger
	var field: Field = ledger.fields[1]
	if not check.call(ledger.room == 1 and ledger.remote and not ledger.fan, "staged save opens on the dance floor with the fan remote"):
		return false
	# Enter play the way the Start button does, minus the cursor capture.
	game.started = true
	game.mode = "play"
	# set_mode() does this for a real start.
	game.room_music.front = false
	game.sound.set_active(true)
	game.cleaner_voice.set_active(true)
	game.room_music.set_active(true)
	game.draw_ui()
	await wait(1.0)
	check.call(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the cursor stays visible and free while the demo plays")
	check.call(game.room_music._room == 1 and game.room_music._gain > 0.0, "dance-floor music fades in on play")
	milestone.emit("01-runway")

	# 1. Sweep the last runway obstructions.
	var guard := 0
	while field.lane_obstructions() > 0 and guard < 80:
		guard += 1
		var target := first_alive(field.lane_ids, field)
		await stand_and_sweep(target, Vector2(0.0, 1.5))
	if not check.call(field.lane_obstructions() == 0, "sweeping clears every runway obstruction"):
		return false
	if not check.call(ledger.fan == false and field.live_pile == Field.PILE, "the fan pile is untouched while the fan is off"):
		return false

	# 2. Start the fan through the normal interaction at the pile.
	await move_to(Field.FAN_PILE + Vector2(-1.2, 1.6))
	look_at_point(Field.FAN_PILE)
	await wait(0.4)
	var revision: int = ledger.revision
	duck_seen = false
	duck_gain_seen = 1.0
	interact()
	check.call(game.fan_time > 0.0 or game.fan_windup > 0.0, "the motor runs up while the runway is behind you")
	# This demo steps the clocks itself, see counting_fan.
	for i in 200:
		if game.fan_time > 0.0:
			break
		game._physics_process(1.0/60.0)
	if not check.call(game.fan_time > 0.0, "E at the pile starts the stage fan"):
		return false
	counting_fan = true
	milestone.emit("02-fan")
	await wait(1.2)
	milestone.emit("03-gust")
	var waited := 0.0
	while not ledger.fan and waited < 12.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	check.call(ledger.fan, "the fan finishes and moves the pile")
	check.call(duck_seen and duck_gain_seen < 0.5, "room music ducks while the fan runs (lowest %.2f of full level)" % duck_gain_seen)
	check.call(field.live_pile == Field.PILE and ledger.lane_left() == Field.PILE, "all %d pile pieces land in the lane" % Field.PILE)
	var in_lane := true
	for id in range(field.pile_begin, field.points.size()):
		if not field.in_lane(field.points[id]) or field.heights[id] != 0.0:
			in_lane = false
	check.call(in_lane, "the pile lies flat inside the marked lane")
	check.call(field.surface_height(Field.FAN_PILE) == 0.0, "no drift surface remains where the pile stood")
	check.call(ledger.revision > revision, "fan completion checkpoints the shift")
	var saved := reopen()
	check.call(saved and saved.hotel.fan and saved.hotel.lane_left() == Field.PILE and not saved.hotel.ending,
		"a reopened journey has the fan on and the full lane")
	await wait(0.8)
	check.call(&"fan" in voice_lines or game.cleaner_voice.pending_id == &"fan", "the cleaner's fan line is queued after the gust")
	milestone.emit("04-lane")

	# 3. A lane clear is a milestone. Loose floor scraps still lock the next room.
	guard = 0
	while ledger.lane_left() > 0 and guard < 200:
		guard += 1
		if ledger.bag >= ledger.capacity():
			await unload_at_station()
		var target := first_alive(PackedInt32Array(range(field.pile_begin, field.points.size())), field)
		await stand_and_sweep(target, Vector2(0.0, 1.7))
	check.call(ledger.lane_left() == 0, "sweeping the lane collects every moved piece")
	check.call(ledger.ending and game.mode == "play" and game.pages.mode.is_empty(),
		"a clean lane completes the fan objective without opening a modal")
	check.call(field.left > 0 and not ledger.cleared[1] and not game.journey.can_travel(2)
		and not game.venue.doors.forward.unlocked and game.journey.can_travel(0),
		"remaining floor scraps still lock the Ballroom but allow the Lobby return")
	check.call(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the cursor is still visible at the ending")
	milestone.emit("05-ending")
	await wait(1.5)
	var final := reopen()
	check.call(final and final.hotel.fan and final.hotel.ending and final.hotel.lane_left() == 0
		and not final.can_travel(2) and final.hotel.fields[1].left == field.left,
		"lane milestone and remaining work persist together")
	check.call(not &"ending" in voice_lines and game.cleaner_voice.pending_id != &"ending",
		"the full-room voice line waits for all loose scraps")
	return true

func interact() -> void:
	# Pass E through the real handler. The watch demo still ignores live devices.
	for down in [true, false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.physical_keycode = KEY_E
		event.keycode = KEY_E
		game._input(event)

func reopen() -> Journey:
	# The original split shift is a migration input. Read the currently
	# committed unified record via the same path as a fresh title screen.
	var profile := Campaign.new()
	profile.open(game.ledger.save_dir, true)
	var prior := Ledger.new()
	var restored := Journey.new()
	if not check.call(prior.setup(1, profile.hotel_path) and restored.open(profile, prior)
		and restored.current == 1 and not restored.records.damaged
		and restored.records.generation > 0 and restored.records.generation == game.journey.records.generation
		and restored.hotel.bag == game.ledger.bag and restored.hotel.cash == game.ledger.cash,
		"latest campaign checkpoint reopens with matching room, bag and balance"):
		return null
	return restored

func unload_at_station() -> void:
	var station: Vector2 = game.venue.station()
	await move_to(station + Vector2(1.0, -1.2))
	look_at_point(station)
	var bag: int = game.ledger.bag
	interact()
	if not check.call(game.ledger.unload_elapsed >= 0.0, "E at the cleanup station starts unloading %d pieces" % bag):
		return
	var waited := 0.0
	while game.ledger.unload_elapsed >= 0.0 and waited < 10.0:
		await get_tree().process_frame
		var delta := get_process_delta_time()
		waited += delta
		# Same settlement the game's physics handler performs.
		var amount: int = game.ledger.step_unload(delta, game.near_station())
		if amount > 0:
			game.sound.play_effect("money")
			game.message("+$%d • bag empty" % amount)
			game.checkpoint()
	check.call(game.ledger.bag == 0 and game.ledger.pending == 0, "unloading empties the bag into cash")

func first_alive(ids: PackedInt32Array, field: Field) -> Vector2:
	for id in ids:
		if field.alive[id]:
			return field.points[id]
	return Vector2.INF

func stand_and_sweep(target: Vector2, offset: Vector2) -> void:
	if target == Vector2.INF:
		return
	var spot: Vector2 = target + offset
	if game.flat(game.ledger.position).distance_to(spot) > 1.2:
		await move_to(spot)
	look_at_point(target)
	game.collect(target)
	await wait(maxf(pace, game.ledger.cadence()) if pace > 0.0 else 0.0)

func move_to(spot: Vector2) -> void:
	var start: Vector2 = game.flat(game.ledger.position)
	var seconds := clampf(start.distance_to(spot) / 4.0, 0.15, 1.4) if pace > 0.0 else 0.0
	var elapsed := 0.0
	while elapsed < seconds:
		elapsed += get_process_delta_time()
		var at := start.lerp(spot, smoothstep(0.0, 1.0, elapsed / seconds))
		game.ledger.position = Vector3(at.x, 0.0, at.y)
		game.update_pose()
		await get_tree().process_frame
	game.ledger.position = Vector3(spot.x, 0.0, spot.y)
	game.update_pose()

func look_at_point(point: Vector2) -> void:
	var difference: Vector2 = point - game.flat(game.ledger.position)
	var surface: float = game.ledger.fields[1].surface_height(point)
	game.ledger.yaw = atan2(-difference.x, -difference.y)
	game.ledger.pitch = -atan2(1.64 - surface, difference.length())
	game.update_pose()

func wait(seconds: float) -> void:
	if pace <= 0.0:
		seconds = minf(seconds, 0.25)
	var elapsed := 0.0
	while true:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		if elapsed >= seconds:
			return
