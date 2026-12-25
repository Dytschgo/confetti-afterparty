extends SceneTree

const Fixture = preload("res://verify/focused/fixture.gd")
const Door = preload("res://game/campaign/passage_doors.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/paper_field.gd")
var t := Fixture.new("passage-doors")


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()


func _eye(at: Vector2) -> Vector3:
	return Vector3(at.x, 1.64, at.y)


func _door(room: int, back: bool, low: bool) -> Door:
	var door := Door.new()
	root.add_child(door)
	door.setup(room, back, low)
	var context := "%d to %s (low %s)" % [room, door.destination, low]
	var title := door.get_node("SlidingLeaf/Destination") as Label3D
	var face := door.get_node("SlidingLeaf") as MeshInstance3D
	var casing := door.get_node("Casing") as MeshInstance3D
	var width := title.font.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title.font_size).x
	t.check(title.text == door.destination.to_upper() and title.get_parent() == face
			and width * title.pixel_size <= 1.681 and not title.no_depth_test
			and title.billboard == BaseMaterial3D.BILLBOARD_DISABLED, context + " inset title fits")
	# The ink field is 1.89 m. Check both sides, including the brass
	# cutbacks of 68 mm, at rest and throughout leaf-relative travel.
	var pad := 0.945 - 0.068 - absf(title.position.x) - width * title.pixel_size * 0.5
	t.check(pad > 0.035 and title.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
			and title.position.z > 0.142 and title.position.z < 0.16,
			context + " centered title clears clipped corners and stands above plate")
	var bounds := door.footprint()
	var approach := door.approach()
	var spawn := Vector2(0, 8) if room >= 2 else Vector2(0, 6.7 if room == 0 else 7.9)
	var local := door.to_local(_eye(approach))
	t.check(local.z > 1.5 and absf(local.x) < 0.001 and door.near(_eye(approach))
			and not door.near(_eye(spawn)) and not door.near(door.position - door.basis.z)
			and not bounds.grow(0.28).has_point(approach), context + " accessible on room side only")
	var frame := casing.get_aabb()
	var expected := 3.0 if room < 2 else (3.56 if room == 9 else 3.26)
	t.check(is_equal_approx(bounds.size.x, expected) and is_equal_approx(bounds.get_center().x, door.position.x)
			and (room >= 2 or is_equal_approx(frame.end.y, 3.436)), context + " preserved sill and hotel lintel")
	var floor_y := -0.005 if room < 2 else 0.0
	t.check(is_equal_approx(frame.position.y + door.position.y, floor_y) and frame.end.z <= Door.DEPTH
			and face.get_aabb().end.z < frame.end.z and frame.position.z < 0
			and casing.mesh.get_surface_count() == 1 and face.mesh.get_surface_count() == 1,
			context + " grounded casing encloses recessed leaf")
	if room < 2:
		if room == 0:
			t.check(not door.near(Vector3(0, 1.64, -7.8)), "lobby return landing clears the exit prompt")
		else:
			t.check(not door.near(Vector3(0, 1.64, 9.8)), "club centre aisle has no conflicting prompt")
		var field := Field.new()
		field.setup(room, 4819)
		var clear := true
		for p in field.points:
			if bounds.grow(0.08).has_point(p):
				clear = false
		var wall := -9.84 if room == 0 else 10.84
		t.check(clear and bounds.has_point(Vector2(door.position.x, wall))
				and absf(door.position.x) + bounds.size.x / 2 < (1.72 if room == 0 else 4.12),
				context + " clears paper, pilasters and seats into plaster")
	else:
		var wall := signf(door.position.z) * 11.0
		t.check(not bounds.intersects(Rect2(-12, -10, 24, 20)) and absf(approach.y) <= 9.45
				and absf(approach.x) < 9.81 and bounds.has_point(Vector2(door.position.x, wall))
				and not bounds.intersects(Rect2(-1.6, 9.1, 3.2, 2.0))
				and not bounds.has_point(Vector2(-3.71, 10.52)) and not bounds.has_point(Vector2(3.71, 10.2)),
				context + " facade outside paper and service fixtures")
	return door


func _run() -> void:
	var names := ["Hotel Lobby", "The After Hours"] + Tour.NAMES + ["Last Stop"]
	for low: bool in [false, true]:
		for room in range(Tour.LAST + 3):
			var door := _door(room, false, low)
			var leaf := door.get_node("SlidingLeaf") as MeshInstance3D
			var status := leaf.get_node("Indicator") as Label3D
			t.check(door.destination == names[room + 1] and not door.refresh(0, 0, true)
					and not door.refresh(99_999_999, 100_000_000, true) and status.text == "99% CLEAN",
					"room %d stays locked for the last scrap" % room)
			t.check(not door.refresh(0,520) and status.text=="0% CLEAN"
					and not door.refresh(1,520) and status.text=="<1% CLEAN"
					and not door.refresh(5,520) and status.text=="<1% CLEAN"
					and not door.refresh(6,520) and status.text=="1% CLEAN"
					and not door.refresh(0,520) and status.text=="0% CLEAN",
					"plaque and HUD agree before reaching one percent")
			door.depart()
			t.check(door._travel == null, "locked leaf cannot depart")
			if room == 2:
				var portraits := leaf.get_node("Portraits") as Label3D
				for n in 3:
					t.check(not door.refresh(100,100,false,n) and status.text=="100% CLEAN"
							and portraits.text=="%d/3 PORTRAITS"%n and portraits.modulate==Door.WAIT,
							"clean Ballroom still needs %d portraits"%(3-n))
				t.check(not door.refresh(100,100,true,2) and not door.refresh(99,100,true,3),
						"both gates independently necessary")
				var width := portraits.font.get_string_size(portraits.text,HORIZONTAL_ALIGNMENT_LEFT,-1,portraits.font_size).x
				t.check(width*portraits.pixel_size<1.62 and portraits.position.y-0.05>1.53
						and portraits.position.y+0.10<status.position.y and status.position.y+0.05<1.754,
						"portrait progress fits below rule and above gilt rim")
			t.check(door.refresh(100, 100, room == 2) and door.unlocked and status.text == "100% CLEAN",
					"room %d complete" % room)
			if room==2:
				var hung := leaf.get_node("Portraits") as Label3D
				t.check(hung.text=="3/3 PORTRAITS" and hung.modulate==Door.OPEN,"open door retains cyan portrait condition")
			door.depart()
			if low:
				t.check(door._travel == null and door._release == null, "reduced motion")
			else:
				door._travel.custom_step(0.24)
				t.check(leaf.position.x < 0 and leaf.position.x > -0.17 and leaf.position.z == 0,
						"leaf retracts inside casing")
			door.reset()
			t.check(leaf.position == Vector3.ZERO and not door.refresh(1, 2, true), "cancel and relock")
			if room > 0:
				var back := _door(room, true, low)
				t.check(back.destination == names[room - 1] and back.refresh(0, 100)
						and not door.footprint().intersects(back.footprint())
						and not back.near(_eye(door.approach())) and not door.near(_eye(back.approach())),
						"room %d has a separate, always available return" % room)
				back.free()
			door.free()
	t.finish(self)
