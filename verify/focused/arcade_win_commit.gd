extends "res://verify/focused/controls.gd"
## Stage access to Midnight Express and the first two parcels. The controller
## finishes Clocktower Junction once on a new floor and once after a cold load.
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = Facts.Journey
const Record = Journey.Activities


func _initialize() -> void:
	if not headless or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	super._initialize() # Refuses missing, relative and pre-existing save paths.


func _run() -> void:
	t.case_name = "arcade-win-commit"
	await _case(Fixture.arg("save-dir"))
	if current_scene:
		current_scene.free()
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)


func _case(path: String) -> void:
	var j := Facts.open(path)
	if not t.check(j != null and j.begin(), "start a fresh Collection"):
		return
	j.visited |= 1 << Record.EXPRESS
	j.hotel.settings.low_graphics = true
	if not t.check(j.travel(Record.EXPRESS), "return to Midnight Express"):
		return
	var cash := j.kit.cash
	var points := j.skill_points()
	for replay: bool in [false, true]:
		var label := "Replay" if replay else "First win"
		var awards := []
		j.skill_points_earned.connect(func(_reason, amount, _balance): awards.append(amount))
		set_meta("journey_session", j)
		var hall := await _open("res://game/scale/grand_tour.tscn")
		if not t.check(hall.playing and not hall.save_failed and hall.arcade and hall.arcade._mapped()
				and hall.service and hall.arcade._mask == int(replay) and hall.service.solved == int(replay)
				and hall.arcade._locked(2), label + " loads the recorded games and keeps Summit Run locked"):
			return
		hall.set_physics_process(false)
		if not await _win(hall, replay):
			return
		t.check(awards == ([] if replay else [3]), "%s emitted SP awards %s" % [label, awards])
		_paid(j, cash, points, label)
		# No exit, pause or manual save to cover for a missed win checkpoint.
		var generation := j.records.generation
		hall.free()
		j = Facts.open(path)
		if not t.check(j != null and j.current == Record.EXPRESS and not j.records.damaged
				and j.records.generation == generation, label + " reopens the winning checkpoint from disk"):
			return
		_paid(j, cash, points, label + " on disk")


func _paid(j: Journey, cash: int, points: int, label: String) -> void:
	t.check(Record.bits(Record.EXPRESS, j.tour.saved_field) == 1 and j.skill_rewards().games == 3
			and j.skill_points() == points + 3 and j.kit.cash == cash + 600_000,
			"%s keeps one win, +3 SP and +$600,000 (got %d SP, $%d)" % [label, j.skill_points() - points, j.kit.cash - cash])


func _use(hall: Node, site: int) -> void:
	var floor_area = hall.arcade._floor
	var stand: Vector2 = floor_area.landmarks["site_%d" % site]
	hall.eye.position = Vector3(stand.x, 1.64 + hall.field.footing(stand), stand.y)
	hall.eye.look_at(floor_area.targets[site])
	await _press(JOY_BUTTON_A)


func _win(hall: Node, replay: bool) -> bool:
	var arcade = hall.arcade
	var j: Journey = hall.journey
	var cash := j.kit.cash
	var points := j.skill_points()
	await _use(hall, 1)
	if replay:
		if not t.check(arcade._attempt != null and arcade._site == 1 and not arcade._replay,
				"the saved Junction win opens Suitcase 101 for its first play"):
			return false
		await _press(JOY_BUTTON_START)
	elif not t.check(hall.playing and arcade.guiding(), "locked Suitcase 101 directs the player to Junction"):
		return false
	await _use(hall, 0)
	if not t.check(arcade._attempt != null and arcade._site == 0 and arcade._replay == replay
			and Controls.scope == "arcade", "A opens Clocktower Junction with the expected replay status"):
		return false
	var game = arcade._attempt.game
	# Route to Clock and Annex using the simulation. The third parcel needs Aurora.
	for levers in [[1], [0, 2]]:
		for lever in levers:
			game.throw_lever(lever)
		game.dispatch_train()
		for step in 30:
			game.advance(0.1, Vector2.ZERO, true)
	if not t.check(game.score == 2 and not game.won and game.active_route() != game.target_depot()
			and j.kit.cash == cash and j.skill_points() == points, "two parcels leave cash and SP unchanged"):
		return false
	var generation := j.records.generation
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _press(JOY_BUTTON_A)
	for step in 30:
		hall._physics_process(0.1)
		if arcade._won:
			break
	return t.check(game.won and arcade._won and not hall.save_failed and (replay or j.records.generation > generation)
			and arcade._mask == 1 and hall.service.solved == 1 and not arcade._locked(1) and arcade._locked(2),
			"Right then A completes Junction with only Suitcase 101 unlocked next")
