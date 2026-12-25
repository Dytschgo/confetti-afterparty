extends SceneTree
## Isolated user-dir fixture for both static furniture layouts.
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/paper_field.gd")
const Main = preload("res://game/main.gd")
const Venue = preload("res://game/venue.gd")
const GRID := 0.25
const SIDES := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
var t := Fixture.new("furniture")

func _initialize() -> void:
	run.call_deferred()

func reachable_grid(venue: Venue) -> Dictionary:
	var limit := Vector2(8.5, 9.4) if venue.room == 0 else Vector2(11.82, 10.18)
	var queue: Array[Vector2i] = [Vector2i(0, roundi(Main.SPAWN_Z[venue.room]/GRID))]
	var seen := {queue[0]: true}
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for side: Vector2i in SIDES:
			var next := cell + side
			if seen.has(next):
				continue
			var p := Vector2(next) * GRID
			if p.clamp(-limit, limit) != p or venue.furniture_at(p, Main.PLAYER_RADIUS):
				continue
			seen[next] = true
			queue.append(next)
	return seen

func in_reach(grid: Dictionary, point: Vector2, reach: float) -> bool:
	var cell := Vector2i((point / GRID).round())
	var extent := ceili(reach / GRID)
	for ring in range(1, extent+1):
		for x in range(-ring, ring+1):
			for z in range(-ring, ring+1):
				if maxi(absi(x), absi(z)) != ring:
					continue
				var next := cell + Vector2i(x,z)
				if grid.has(next) and point.distance_to(Vector2(next)*GRID) < reach:
					return true
	return false

func run() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or Fixture.arg("save-dir").is_empty():
		quit(2)
		return
	var game: Main = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	for room in 2:
		game.ledger.room = room
		game.ledger.position = Vector3(0,0,Main.SPAWN_Z[room])
		game.make_venue()
		var venue: Venue = game.venue
		var grid := reachable_grid(venue)
		t.check(grid.size() > 3000 and in_reach(grid, venue.station(), 2.05) and in_reach(grid, venue.door(), 1.85), "room %d station and gate reachable" % room)
		if room:
			t.check(in_reach(grid, Field.FAN_PILE, 3.0) and in_reach(grid, Field.REMOTE, Main.HAND_REACH) and in_reach(grid, Field.RELIC, Main.HAND_REACH), "fan, remote and skate accessible")
		for seed_value in [4819, 9173, 212, 7401, 7001, 7009]:
			var field := Field.new()
			field.setup(room, seed_value)
			var missing := 0
			for p in field.points:
				if not in_reach(grid, p, Main.HAND_REACH):
					missing += 1
			t.check(missing == 0, "room %d seed %d unreachable loose IDs after bank removal: %d" % [room,seed_value,missing])
		for rect in venue.furniture:
			var mid := rect.get_center()
			t.check(venue.furniture_at(mid, Main.PLAYER_RADIUS), "solid at %s" % mid)
			for axis in 2:
				var segment := Vector2.ZERO
				segment[axis] = rect.size[axis] * 0.5 + 0.50
				var end := venue.slide_axis(mid-segment, mid+segment, axis, Main.PLAYER_RADIUS)
				t.check(end[axis] < rect.position[axis] - Main.PLAYER_RADIUS, "axis %d cannot tunnel through %s" % [axis, mid])
		var table := Vector3(9.36, 0, 0.3) if room else Vector3(5.83, 0, 3.3)
		game.ledger.position = table - Vector3(1.3, 0, 0)
		game.move_player(Vector2(2.5,0.18))
		t.check(game.ledger.position.x < table.x - 0.74 and game.ledger.position.z > table.z, "slide along table without crossing")
		game.ledger.position = table
		game.make_venue()
		t.check(game.ledger.position == Vector3(0,0,Main.SPAWN_Z[room]), "recover an old save inside a booth")
	game.queue_free()
	await process_frame
	t.finish(self)
