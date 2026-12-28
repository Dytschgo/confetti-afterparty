extends SceneTree
## Cross both Sunrise passages with the gameplay stepper. Separately query the
## actual imported triangles so that a clear collision map cannot hide a wall.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
const LOOP := [Vector2(0, 8.9), Vector2(16.25, 8.9), Vector2(16.25, -8.9), Vector2(0, -8.9)]
var t := Fixture.new("tour-gallery")
var folder := ""

func _initialize() -> void:
	folder = Fixture.arg("save-dir").path_join("gallery")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or Fixture.arg("save-dir").is_empty() or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	for layout in [0, 1, 2]:
		set_meta("tour_settings", {"low_graphics": layout == 1})
		var path := folder.path_join("layout-%d" % layout)
		if layout and not t.check(_legacy(path, layout), "stage old %d save" % layout):
			break
		var g := Game.new()
		g.origin_path = path
		g.automated = true
		root.add_child(g)
		if not t.check(g.playing and g.ready_to_save and g.station.furnished == (layout == 0), "load Sunrise layout %d" % layout):
			g.free()
			break
		if layout == 0:
			await _geometry(g)
			_bounds(g)
		_route(g, layout)
		_portraits(g)
		g.free()
		await process_frame
	# The neighboring room must not inherit Sunrise's east-wall openings.
	var winter := Game.Rooms.new()
	root.add_child(winter)
	winter.build(1, true)
	t.check(not winter.contains_player(Vector2(12, 8.9)) and not winter.contains_player(Vector2(16.25, 0)),
		"gallery footprint belongs only to Sunrise")
	winter.free()
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

func _legacy(path: String, version: int) -> bool:
	var tour := Tour.new()
	tour.root = path
	var field := Field.new()
	field.layout = version
	if not field.setup(tour.total(), tour.seed_value()):
		return false
	var target := field.nearest(Vector3(0, 1.64, 0))
	return tour.collect(field.pull(target + Vector3.UP, Vector3.DOWN, 1)) and tour.save(field.snapshot())

func _bounds(g: Game) -> void:
	for side: float in [-1.0, 1.0]:
		var arch := 3.275 * side
		t.check(not g.room.contains_player(Vector2(14.7, arch)) and g.room.contains_player(Vector2(16.25, arch))
			and not g.room.contains_player(Vector2(17.8, arch)), "cross arch leaves its center open")
		t.check(not g.room.contains_player(Vector2(12, 7.65 * side)) and g.room.contains_player(Vector2(12, 8.9 * side))
			and not g.room.contains_player(Vector2(12, 10 * side)), "passage respects both jambs")
	for p in [Vector2(12, 0), Vector2(-12, 8.9), Vector2(19, 0), Vector2(16.25, 10), Vector2(16.25, -10)]:
		t.check(not g.room.contains_player(p), "solid wall at %s" % p)
	var wall := Vector2(11.44, 0)
	t.check(g._step_position(wall, Vector2(0.07, 0)) == wall, "gameplay cannot step through the balustrade")

func _key(g: Game, key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	g.automated = false
	g._input(event)
	g.automated = true

func _route(g: Game, layout: int) -> void:
	var before := g.field.snapshot()
	var p := Vector2(g.eye.position.x, g.eye.position.z)
	var path := LOOP.duplicate()
	if layout == 1:
		path.reverse()
	for goal: Vector2 in path:
		var clear := true
		for step in 400:
			if p.distance_to(goal) < 0.001:
				break
			p = g._step_position(p, (goal-p).limit_length(0.06))
			g._follow_surface(p, 1.0 / 60.0)
			clear = clear and g.eye.position.is_finite() and g.eye.position.y >= 1.63
			if p.x > 13.65:
				clear = clear and absf(g.eye.position.y-1.64) < 0.05
		if not t.check(p.distance_to(goal) < 0.001 and clear, "standing camera and free route to %s, reached %s" % [goal, p]):
			return
		if goal.x > 12:
			t.check(g._in_gallery(), "east wing entered")
			g.eye.look_at(g.field.nearest(g.eye.position))
			t.check(g._sweep(false, true) == 0, "no pull through gallery wall")
			for key in [KEY_F, KEY_R]:
				_key(g, key)
				t.check(g.eye.basis.z.x > 0.7, "navigation key %d points back through the passage" % key)
			g.dirty = true
			var restored := Tour.new()
			var field := Field.new()
			t.check(g._checkpoint() and restored.restore(g.origin_path)
				and field.setup(restored.total(), restored.seed_value(), restored.saved_field, true)
				and field.snapshot() == before,
				"checkpoint in gallery preserves paper, layout and key")
	t.check(not g._in_gallery() and g.field.snapshot() == before, "return to main room without collecting through walls")
	_key(g, KEY_F)
	var target := g.field.nearest(g.eye.position)
	t.check(target.is_finite() and -g.eye.basis.z.dot(g.eye.position.direction_to(target)) > 0.99,
		"F targets the nearest live column again")

func _portraits(g: Game) -> void:
	for i in [2, 1, 0]:
		var portrait: Vector3 = g.gallery.panels[i].global_position
		g.eye.position = Vector3(16.25, 1.64, portrait.z)
		g.eye.look_at(portrait)
		t.check(g.gallery.facing(g.eye) == i, "portrait %d is addressable from the aisle" % i)
		_key(g, KEY_E)
		t.check(g.charge == (g._charge_cost() if i == 0 else 0), "all three distinct portraits earn a shockwave")
		if i == 0:
			g._update_hud()
			t.check("Q ready" in g.hud.objective_label.text, "case completion shows the available charge")
		g.charge = 0
		_key(g, KEY_E)
		t.check(g.charge == 0, "re-inspection alone cannot recharge the tool")
	g._update_hud()
	t.check("Q ready" not in g.hud.objective_label.text, "returning with a spent charge keeps the solved case without a false prompt")

func _geometry(g: Game) -> void:
	var body := StaticBody3D.new()
	g.room.add_child(body)
	for item: MeshInstance3D in g.room.find_children("*", "MeshInstance3D", true, false):
		if not item.mesh or item.get_parent() is Light3D: # Translucent light shafts have no physical surface.
			continue
		var bounds := item.global_transform * item.get_aabb()
		if bounds.end.x < 10 or bounds.position.y > 2:
			continue
		var shape := item.mesh.create_trimesh_shape()
		shape.backface_collision = true
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		collider.global_transform = item.global_transform
	await physics_frame
	await physics_frame
	var world := g.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.84
	query.shape = capsule
	var p := Vector2(10, LOOP[0].y)
	for goal: Vector2 in [LOOP[1], LOOP[2], Vector2(10, LOOP[3].y)]:
		var valid := true
		for i in 200:
			p = p.move_toward(goal, 0.12)
			query.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, 0.98, p.y))
			var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, 0.25, p.y), Vector3(p.x, -0.25, p.y))
			var floor_hit := world.intersect_ray(ray)
			if floor_hit.is_empty() or absf(floor_hit.position.y) > 0.035 or not world.intersect_shape(query, 1).is_empty():
				print("mesh failure ", p, " floor=", floor_hit, " collision=", world.intersect_shape(query, 1))
				valid = false
				break
			if p == goal:
				break
		t.check(valid and p == goal, "mesh floor and player capsule toward %s, reached %s" % [goal, p])
	body.free()
