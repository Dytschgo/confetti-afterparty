extends "res://verify/focused/hotel_access.gd"
## Same real floor rays, reach, sales and saved-mask cases as hotel-access,
## now with the fitted doors replacing the original single gate.
const Door = preload("res://game/campaign/passage_doors.gd")
const Doors = preload("res://game/campaign/hotel_doors.gd")

func run() -> void:
	t = Fixture.new("hotel-doors")
	root.add_child(game.finds)
	game.camera = Camera3D.new()
	root.add_child(game.camera)
	for low: bool in [false, true]:
		var path := t.work_dir("low" if low else "normal")
		game.ledger = Ledger.new()
		if path.is_empty() or not t.check(game.ledger.setup(4819, path), "isolate hotel"):
			break
		game.ledger.bank = null
		for room in 2:
			game.ledger.room = room
			var venue := Venue.new()
			game.venue = venue
			root.add_child(venue)
			venue.build(room, true, low)
			walk_grid(room)
			var doors := venue.doors
			var field: Field = game.ledger.fields[room]
			var n := field.left
			t.check(not venue.find_child("*GateSurround", true, false) and not venue.find_child("GateFrame", true, false) \
				and not venue.gate_sign and not venue.gate_panel, "retire old kit and signs")
			var old := Vector2(0, -9.4 if room == 0 else 9.04)
			t.check(not venue.furniture_at(old, 0.0), "no former gate collider")
			t.check(doors.forward.destination == ["The After Hours", "Sunrise Ballroom"][room] \
				and not doors.refresh(n - 1, n) and doors.forward.get_node("SlidingLeaf/Indicator").text == "99% CLEAN",
				"last scrap blocks only the onward door")
			t.check((not doors.back if room == 0 else doors.back.destination == "Hotel Lobby" and doors.back.unlocked),
				"independent return in the club")
			for door: Door in [doors.forward, doors.back]:
				if door:
					check_approach(venue, door)
			for seed_value in [4819, 212, 7401, 9173, 7001, 7004, 7009]:
				var sample := Field.new()
				sample.setup(room, seed_value)
				t.check(geometry_ok(sample) and clear_doors(sample, doors),
					"room %d seed %d Low=%s: door and sightline clearance" % [room, seed_value, low])
			t.check(full_clear(field) and doors.refresh(n - field.left, n), "earned full clear with connected collisions")
			for door: Door in [doors.forward, doors.back]:
				if not door:
					continue
				var nearest := 0
				var p := game.flat(door.position)
				for id in field.points.size():
					if p.distance_squared_to(field.points[id]) < p.distance_squared_to(field.points[nearest]):
						nearest = id
				t.check(last_scrap(room, nearest), "reopened final ID %d nearest %s" % [nearest, door.destination])
			doors.forward.depart()
			t.check((doors.forward._travel == null) == low, "only Normal animates")
			doors.set_low(true)
			t.check(doors.forward._leaf.position == Vector3.ZERO and doors.forward.unlocked, "switch to Low without blocking exit")
			venue.free()
	game.camera.free()
	game.free()
	t.finish(self)

func clear_doors(field: Field, doors: Doors) -> bool:
	for door: Door in [doors.forward, doors.back]:
		if not door:
			continue
		var reserve := door.footprint().grow(0.19)
		for p in field.points:
			if reserve.has_point(p):
				return false
	return true

func check_approach(venue: Venue, door: Door) -> void:
	var at := door.approach()
	var eye := Vector3(at.x, 1.64, at.y)
	var facing := -door.basis.z
	var cell := Vector2i((at / STEP).round())
	var toward := at + Vector2(facing.x, facing.z) * 1.85
	var stopped := venue.slide_axis(at, toward, 1, Game.PLAYER_RADIUS)
	t.check(connected.has(cell) and not venue.furniture_at(at, Game.PLAYER_RADIUS)
		and stopped != toward and not venue.furniture_at(stopped, Game.PLAYER_RADIUS)
		and venue.furniture.has(door.footprint()), door.destination + " accessible, solid sill")
	var pair := venue.doors
	t.check(pair.facing(eye, facing) == door and pair.facing(eye, -facing) == null
		and pair.facing(eye, (facing + Vector3.DOWN * 2).normalized()) == null
		and pair.facing(eye - facing * 1.1, facing) == null
		and pair.facing(Vector3(0, 1.64, 9.7 if venue.room else -7.8), facing) == null,
		door.destination + " on target only, never at arrival or when sweeping down")
	for side: float in [-1,1]:
		var shoulder := door.to_global(Vector3(side*1.40,1.64,0.73))
		var handle := door.to_global(Vector3(0.715,1.026,0.256))
		var plaster := door.to_global(Vector3(side*1.65,1.64,0.01))
		t.check(pair.facing(shoulder,shoulder.direction_to(handle))==door
				and pair.facing(shoulder,shoulder.direction_to(plaster))==null
				and pair.facing(shoulder,Vector3.DOWN)==null,
				door.destination+" angled handle, wall and floor")
		for x: float in [1.226,1.26,1.294]:
			var strip := door.to_global(Vector3(side*x,1.52,0.22))
			var front := door.to_global(Vector3(side*x,1.52,0.73))
			t.check(pair.facing(front,facing)==door and pair.facing(shoulder,shoulder.direction_to(strip))==door,
					door.destination+" complete luminous rail target")
	for label: String in ["Destination", "Indicator"]:
		var text := door.get_node("SlidingLeaf/" + label) as Label3D
		var ray := eye.direction_to(text.global_position)
		t.check(pair.facing(eye, ray) == door and unobstructed(venue, eye, text), door.destination + " readable " + label)

func unobstructed(venue: Venue, eye: Vector3, text: Label3D) -> bool:
	# Trace to the lettering through actual imported wall triangles and joinery.
	var half := text.font.get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, text.font_size) * text.pixel_size * 0.5
	for node: MeshInstance3D in venue.find_children("*", "MeshInstance3D", true, false):
		if node.name not in ["LobbyWallModules", "DanceWallModules", "SlidingLeaf", "Casing"]:
			continue
		var start := node.to_local(eye)
		var faces := node.mesh.get_faces()
		for offset in [Vector2.ZERO, Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var end := node.to_local(text.to_global(Vector3(offset.x * half.x, offset.y * half.y, 0)))
			if node.get_aabb().intersects_segment(start, end) == null:
				continue
			for i in range(0, faces.size(), 3):
				if Geometry3D.segment_intersects_triangle(start, end, faces[i], faces[i + 1], faces[i + 2]) != null:
					return false
	return true
