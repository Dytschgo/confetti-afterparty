extends SceneTree
## Focused case `fan`: the stage fan turns the drift into a flat collection lane.
##   - field: for several seeds the fan conserves every ID, empties the drift surface,
##     keeps the index exact, and lays a thin layer inside the marked lane
##   - ledger: the fan needs the remote, runs once, persists, and a partly swept lane reopens
##   - scene: the real game scene starts from a staged save at the fan (no progression replay),
##     then the shared demo sweeps the runway, fires the fan and sweeps the lane to the ending
##
## godot --headless --path . --script res://verify/focused/fan.gd -- --save-dir=<new dir>

const Fixture = preload("res://verify/focused/fixture.gd")
const FanDemo = preload("res://verify/focused/fan_demo.gd")
const Ledger = preload("res://game/ledger.gd")
const Field = preload("res://game/paper_field.gd")

# Dummy rendering does not provide reliable MultiMesh readback. Record the actual
# transforms passed to the batch, including each ID's normal size and tumble.
class FlightProbe extends "res://game/paper_view.gd":
	var poses := {}

	func paper_transform(id: int, point: Vector2, height := FLOOR_HEIGHT, tilt := 0.0) -> Transform3D:
		var pose := super.paper_transform(id, point, height, tilt)
		poses[id] = pose
		return pose

var t: Fixture

func _initialize() -> void:
	t = Fixture.new("fan")
	run.call_deferred()

func run() -> void:
	check_flight()
	for seed_value in [0, 1, 2, 4819]:
		check_field(seed_value)
	var ledger_dir := t.work_dir("ledger")
	if not ledger_dir.is_empty():
		check_ledger(ledger_dir)
	# The game scene reads --save-dir itself, so the staged scene save lives at its root.
	var scene_dir := Fixture.arg("save-dir")
	if not scene_dir.is_empty() and t.check(not FileAccess.file_exists(scene_dir.path_join("shift-1.save")), "scene save directory starts empty"):
		await check_scene(scene_dir)
	t.finish(self)

func check_flight() -> void:
	var field := Field.new()
	field.setup(1, 4819)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var view := FlightProbe.new()
	root.add_child(view)
	view.setup(field, false)
	for offset: Vector2 in [Vector2(-0.7, 0.8), Vector2(-2.5, 1.2), Vector2(-0.2, 0.13)]:
		var player := Field.FAN_PILE + offset
		camera.position = Vector3(player.x, 1.616, player.y)
		view.gust()
		view.poses.clear()
		var closest := INF
		var peak := 0.0
		for frame in 169:
			view.animate(0.0 if frame == 0 else 1.0 / 60.0)
			for pose: Transform3D in view.poses.values():
				closest = minf(closest, camera.position.distance_to(pose.origin))
				peak = maxf(peak, pose.origin.y)
		t.check(closest > 0.95 and peak > 1.0, "offset %s: clearance near player and visible lift downstream" % offset)
		var landed := view.poses.size() == Field.PILE
		for id in range(field.pile_begin, field.points.size()):
			var point := field.lane_destination(id)
			var expected := Vector3(point.x, view.FLOOR_HEIGHT + (id % 7) * 0.001, point.y)
			landed = landed and view.poses.has(id) and view.poses[id].origin.is_equal_approx(expected)
		t.check(landed, "offset %s: all 240 flight transforms reach their own lane positions" % offset)
		view.settle_pile()
	view.free()
	camera.free()

func check_field(seed_value: int) -> void:
	var field := Field.new()
	field.setup(1, seed_value)
	var alive := field.alive.duplicate()
	var peak := 0.0
	for id in range(field.pile_begin, field.points.size()):
		peak = maxf(peak, field.heights[id])
	t.check(peak > 0.12 and field.surface_height(Field.FAN_PILE) > 0.0, "seed %d: the fan pile starts as a visible drift" % seed_value)
	var stationary := {}
	for id in field.pile_begin:
		stationary[id] = field.points[id]
	field.move_pile()
	t.check(field.alive == alive and field.live_pile == Field.PILE, "seed %d: the fan conserves every ID" % seed_value)
	var flat := true
	var inside := true
	for id in range(field.pile_begin, field.points.size()):
		flat = flat and field.heights[id] == 0.0
		inside = inside and field.in_lane(field.points[id])
	t.check(flat and inside, "seed %d: moved pieces lie flat inside the lane" % seed_value)
	var unmoved := true
	for id: int in stationary:
		unmoved = unmoved and field.points[id] == stationary[id]
	t.check(unmoved, "seed %d: the fan moves only the pile" % seed_value)
	t.check(Fixture.index_valid(field) and Fixture.tops_match(field), "seed %d: index and surface stay exact after the move" % seed_value)
	t.check(field.surface_height(Field.FAN_PILE) == 0.0, "seed %d: the drift surface is gone" % seed_value)

func check_ledger(path: String) -> void:
	var game := Ledger.new()
	game.setup(4819, path)
	game.room = 1
	game.levels = {"vacuum": 1, "width": 1}
	t.check(not game.fan_on(), "the fan refuses to run before the remote is found")
	game.remote = true
	t.check(game.fan_on() and not game.fan_on(), "the fan runs exactly once")
	var field: Field = game.fields[1]
	field.remove(field.lane_ids, field.lane_ids.size())
	var aim := field.lane_destination(field.pile_begin + 16 * 7 + 8)  # middle of the lane
	var swept := game.take(aim)
	var pile_swept := 0
	for id in swept:
		pile_swept += int(id >= field.pile_begin)
	t.check(pile_swept > 0 and game.lane_left() == Field.PILE - pile_swept, "the vacuum collects from the flat lane")
	t.check(game.save_game(), "save a partly swept lane")
	var reopened := Ledger.new()
	reopened.setup(1, path)
	var restored: Field = reopened.fields[1]
	t.check(reopened.fan and restored.points == field.points and restored.alive == field.alive
		and reopened.lane_left() == game.lane_left(), "reopen restores the lane layout and swept pieces")

func check_rotor(main: Node) -> void:
	var original: bool = main.ledger.settings.low_graphics
	var rotor: Node3D = main.venue.fan_rotor
	var rest := rotor.basis
	var remaining: float = main.fan_time
	for low in [false, true]:
		main.ledger.settings.low_graphics = low
		var speeds: Array[float] = []
		for elapsed in [0.01, 0.324, 1.4, 2.26, 2.51, 2.72, 2.78]:
			main.fan_time = main.FAN_BLAST_DURATION - elapsed
			rotor.basis = rest
			main._process(1.0/60.0)
			# The rotor turns about local Z. The angle between its X axes
			# uses atan2, stable at rest even when a quaternion self-dot rounds below 1.
			speeds.append(60.0*rest.x.angle_to(rotor.basis.x))
		t.check(speeds[0] < 0.01 and absf(speeds[1]-7.5)<0.05 and absf(speeds[2]-15.0)<0.05,
			"low=%s: relay and acceleration follow the motor onset %s" % [low,speeds])
		t.check(absf(speeds[3]-15.0)<0.05 and absf(speeds[4]-7.5)<0.05
			and speeds[5] < 0.5 and speeds[6] < 0.01,
			"low=%s: rotor eases to rest inside the sound tail %s" % [low,speeds])
	rotor.basis = rest
	main.fan_time = remaining
	main.ledger.settings.low_graphics = original

func check_scene(path: String) -> void:
	Engine.time_scale = 3.0
	Engine.max_fps = 240
	var staged := Fixture.stage_fan_shift(path, 8)
	t.check(staged.revision == 1 and staged.fields[1].lane_obstructions() == 8, "stage a save with 8 runway pieces left")
	var started := Time.get_ticks_msec()
	var main := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	t.check(main.ledger.save_dir == path and main.ledger.revision == 1, "the game scene opens the staged save (--save-dir)")
	var demo := FanDemo.new()
	root.add_child(demo)
	demo.milestone.connect(func(name: String): print("  milestone ", name, " at ", Time.get_ticks_msec() - started, " ms"))
	demo.milestone.connect(func(name: String):
		if name == "03-gust":
			t.check(main.venue.stage_status.text.ends_with("RUNNING") and main.context_text() == "" and main.objective_text().contains("runway"),
				"fan sign and prompt agree during the blast")
			var still: Basis = main.venue.fan_rotor.basis
			var remaining: float = main.fan_time
			var flights: Array = main.paper.flies.duplicate(true)
			main.mode = "pause"
			main._physics_process(1.0)
			main._process(1.0)
			t.check(remaining > 0.0 and not flights.is_empty() and main.fan_time == remaining
				and main.venue.fan_rotor.basis == still and main.paper.flies == flights, "pause freezes rotor and every paper clock")
			main.mode = "play"
			check_rotor(main)
		if name == "04-lane":
			var still: Basis = main.venue.fan_rotor.basis
			for low in [false, true]:
				var original: bool = main.ledger.settings.low_graphics
				main.ledger.settings.low_graphics = low
				main._process(1.0/60.0)
				main.ledger.settings.low_graphics = original
				t.check(main.ledger.fan and main.venue.stage_status.text.ends_with("OFF")
					and main.venue.fan_rotor.basis == still, "low=%s: settled fan is off and stationary" % low)
	)
	await demo.play(main, t.check, 0.0)
	Engine.time_scale = 1.0
	main.cleaner_voice.clear()
	main.sound.stop_all()
	for player: AudioStreamPlayer in main.room_music._players:
		player.stop()
	main.queue_free()
	demo.queue_free()
	await process_frame
	var reopened := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(reopened)
	reopened.mode = "play"
	var stopped: Basis = reopened.venue.fan_rotor.basis
	reopened._process(1.0/60.0)
	t.check(reopened.ledger.fan and reopened.venue.stage_status.text.ends_with("READY" if reopened.club.aiming() else "OFF")
		and reopened.venue.fan_rotor.basis == stopped, "reopened ending keeps the stage fan off")
	reopened.queue_free()
	# Let the headless audio server release the stopped streams before quitting.
	await Fixture.drain_audio(self, 0.5)
