extends SceneTree
## Headless geometry and pickup proof. Poses are staged on a connected walking
## grid. Aiming, reach, ranking, money, masks and the fan use the game code.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/main.gd")
const Field = preload("res://game/paper_field.gd")
const Ledger = preload("res://game/ledger.gd")
const Venue = preload("res://game/venue.gd")
const Bank = preload("res://game/buried/campaign_bank.gd")
const STEP := 0.4

var t := Fixture.new("hotel-access")
var game: Game
var connected := {}

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if not Fixture.isolated_path(path) or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path) \
			or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run_case.call_deferred()

func _run_case() -> void:
	# Keep Main off-tree to skip campaign startup in _ready(). Only the
	# camera and venues need live transforms for the pickup rays.
	game = Game.new()
	game.camera = Camera3D.new()
	root.add_child(game.camera)
	run()
	game.camera.free()
	game.free()
	t.finish(self)

func run() -> void:
	var path := t.work_dir("hotel")
	if path.is_empty() or not t.check(game.ledger.setup(4819, path), "isolated shift"):
		return
	game.ledger.bank = null # playable one-to-one hills as in Main._ready
	for room in 2:
		game.ledger.room = room
		game.venue = Venue.new()
		root.add_child(game.venue)
		game.venue.build(room)
		walk_grid(room)
		var field: Field = game.ledger.fields[room]
		t.check(geometry_ok(field), "room %d full playable layout clears imported furniture and reachable from entry" % room)
		for seed_value in [212, 7401, 9173, 7001, 7004, 7009]:
			var other := Field.new()
			other.setup(room, seed_value)
			t.check(geometry_ok(other), "room %d seed %d geometry and reach" % [room, seed_value])
		if room == 1:
			var donors := PackedInt32Array()
			for id in field.points.size():
				if Bank.FOOTPRINT.has_point(field.points[id]):
					donors.append(id)
			# Pinned on ed822b2 before paper relocation.
			t.check(hash(field.lane_ids) == 2154975507 and hash(donors) == 3106538906 \
				and hash(PackedInt32Array(field.bank_papers.keys())) == 804221215, "legacy runway and both bank memberships unchanged")
		t.check(sight_check(room), "station blocks distant sweep candidates, visible side still collects")
		t.check(full_clear(field), "room %d earned all %d pickups including last ID without Find" % [room, field.points.size()])
		t.check(game.ledger.reward_clear() == [150, 350][room] and game.ledger.reward_clear() == 0, "single clear reward")
		# Pre-fix stranded IDs from seed 4819: station mats, booth and stage.
		for id in ([12, 360, 432, 489] if room == 0 else [419, 641, 742, 1063]):
			t.check(last_scrap(room, id), "reopened last id %d available from a valid stance" % id)
		game.venue.free()
	t.check(game.ledger.cash == 520 + 1380 * 2 + 500 - Ledger.FIRST_TOOL_COST, "all cash and clear rewards net Lobby Vac")
	t.check(game.ledger.save_game(), "save clear")
	var reloaded := Ledger.new()
	t.check(reloaded.setup(17, path) and reloaded.fields[0].left == 0 and reloaded.fields[1].left == 0 \
		and reloaded.fan and reloaded.cleared == [true, true] and reloaded.cash == game.ledger.cash, "both clears and paid fan persist")

func walk_grid(room: int) -> void:
	var bounds := Vector2(8.5, 9.4) if room == 0 else Vector2(11.82, 10.18)
	var start := Vector2i(0, roundi(Game.SPAWN_Z[room] / STEP))
	var queue: Array[Vector2i] = [start]
	connected = {start: true}
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + d
			var p := Vector2(next) * STEP
			if connected.has(next) or p != p.clamp(-bounds, bounds):
				continue
			if game.venue.slide_axis(Vector2(cell) * STEP, p, 0 if d.x else 1, Game.PLAYER_RADIUS) == p:
				queue.append(next)
				connected[next] = true

func stance(point: Vector2) -> Vector2:
	var cell := Vector2i((point / STEP).round())
	for delta in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var p := Vector2(cell + delta) * STEP
		if connected.has(cell + delta) and point.distance_to(p) >= 0.15:
			return p
	return Vector2.INF

func geometry_ok(field: Field) -> bool:
	var volumes: Array[Rect2] = []
	for mesh: MeshInstance3D in game.venue.find_children("*", "MeshInstance3D", true, false):
		if mesh.name not in ["StationCabinet", "BoothFurniture", "PottedPalm", "HotelReception", "PartyDebris",
				"StageSpeaker", "FanHousing", "DanceStage", "GateFrame"]:
			continue
		var size: AABB = mesh.global_transform * mesh.get_aabb()
		volumes.append(Rect2(game.flat(size.position), game.flat(size.size)))
	if volumes.size() < 7:
		printerr("missing geometry ", volumes.size())
		return false
	for id in field.points.size():
		var p := field.points[id]
		var at := stance(p)
		if not field.access.open_floor(p) or not at.is_finite() or at.distance_to(p) > Game.HAND_REACH \
				or not field.clear_sight(Vector3(at.x, 1.64, at.y), Vector3(p.x, 0.016, p.y)):
			printerr("unreachable ", id, " at ", p)
			return false
		for volume in volumes:
			if volume.grow(0.19 if field.bank_papers.has(id) else 0.12).has_point(p):
				printerr("paper ", id, " at ", p, " touches ", volume)
				return false
	return Fixture.index_valid(field) and Fixture.tops_match(field)

func collect_at(field: Field, id: int) -> bool:
	var p := field.points[id]
	var pos := stance(p)
	if not pos.is_finite():
		return false
	var eye := Vector3(pos.x, 1.64, pos.y)
	game.ledger.position = Vector3(pos.x, 0, pos.y)
	game.camera.global_position = eye
	game.camera.look_at(Vector3(p.x, 0, p.y))
	var aim := game.floor_aim()
	var ledger := game.ledger
	if not aim.is_finite() or not field.clear_sight(eye, Vector3(aim.x, 0.016, aim.y)):
		return false
	var ids := field.exposed(aim, ledger.radius(), ledger._pickup_limit(), ledger.room == 1 and not ledger.fan,
		not ledger.level("vacuum"), ledger.loose_exclusion(), eye)
	return not ids.is_empty() and ledger.take(aim, eye) == ids

func sell() -> bool:
	var ledger := game.ledger
	var p: Vector2 = game.venue.station() - Vector2(0, 1.2)
	game.ledger.position = Vector3(p.x, 0, p.y)
	var expected := ledger.pending
	if not game.near_station() or not ledger.begin_unload() or ledger.step_unload(3.0, true) != expected:
		return false
	if not ledger.level("vacuum") and ledger.cash >= Ledger.FIRST_TOOL_COST:
		return ledger.buy("vacuum")
	return true

func sight_check(room: int) -> bool:
	# A test ray may aim beyond the station if the centre of a wide sweep
	# passes to one side. Test the candidate itself independently of the aim.
	var sample := Field.new()
	sample.setup(room, 4819)
	var station: Vector2 = game.venue.station()
	var eye := Vector3(station.x, 1.64, station.y - 1.3)
	var target := Vector3(station.x, 0.016, station.y + 1.8)
	sample.points[0] = game.flat(target)
	sample.heights[0] = 0.0
	sample.reindex()
	var aim := game.flat(target)
	var visible := target + Vector3(0, 1.624, 0.6)
	return sample.access.open_floor(aim) and not sample.clear_sight(eye, target) and sample.clear_sight(visible, target) \
		and 0 not in sample.exposed(aim, 0.5, 128, false, false, Callable(), eye) \
		and 0 in sample.exposed(aim, 0.5, 128, false, false, Callable(), visible)

func full_clear(field: Field) -> bool:
	var ledger := game.ledger
	for id in field.points.size():
		if id == field.pile_begin:
			if field.lane_obstructions() or field.live_pile != 240 or field.remaining(field.remote_begin, field.relic_begin):
				return false
			ledger.remote = true
			if not ledger.fan_on() or not geometry_ok(field):
				return false
		while field.alive[id]:
			if ledger.bag_full() and not sell():
				return false
			if not collect_at(field, id):
				printerr("pickup stalled ", id, " at ", field.points[id])
				return false
	return field.left == 0 and sell()

func last_scrap(room: int, id: int) -> bool:
	var previous := game.ledger
	var data := previous.snapshot()
	var mask: PackedByteArray = previous.fields[room].alive.duplicate()
	mask[id] = 1
	data.masks[room] = Marshalls.raw_to_base64(mask)
	data.cleared = previous.cleared.duplicate()
	data.cleared[room] = false
	var temp := Ledger.new()
	var folder := previous.save_dir.path_join("legacy-%d-%d" % [room, id])
	if not temp.setup(4819, folder):
		return false
	temp.restore(data)
	if not temp.save_game():
		return false
	var restored := Ledger.new()
	if not restored.setup(212, folder):
		return false
	restored.bank = null
	game.ledger = restored
	var field: Field = restored.fields[room]
	var ok: bool = field.alive == mask and field.left == 1 and collect_at(field, id) and field.left == 0 \
		and restored.reward_clear() == [150, 350][room] and restored.reward_clear() == 0
	game.ledger = previous
	return ok
