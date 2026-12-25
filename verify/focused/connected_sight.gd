extends SceneTree
## Connected prize prompt and E share one predicate. Legacy service routes use
## the old distance check. Stage one local scrap and use the actual moving art.
const Fixture = preload("res://verify/focused/fixture.gd")
const Service = preload("res://game/scale/service_passage.gd")
var t := Fixture.new("connected-sight")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or Fixture.arg("save-dir").is_empty():
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var eye := Camera3D.new()
	eye.fov = 77
	root.add_child(eye)
	for low in [false,true]:
		for stage: int in Service.ROOMS:
			_check_prize(eye,stage,low)
	eye.free()
	t.finish(self)

func _check_prize(eye: Camera3D, stage: int, low: bool) -> void:
	var s := Service.new()
	root.add_child(s)
	s.setup(stage,{"service":[0,0,1,false]})
	var label := "%s Low=%s " % [s.prize,low]
	eye.position = Vector3(0,1.64,8)
	var arrival := eye.transform
	s.enter(eye,low)
	var site: Vector2 = s.space.discovery()
	var center := s.OFFSET+Vector3(site.x,1,site.y)
	eye.position = center+Vector3(0,0.64,1.23)
	eye.look_at(center)
	t.check(not s.facing_prize(eye) and not s.can_claim(eye.position),label+"last site still occupied")
	t.check(s.pull(2,40)==1 and s.walkable(s.local_point(eye.position)),label+"last pickup opens approach")
	var art := s.space.get_node("Discovery") as Node3D
	var tracked := true
	for i in 15:
		s.tick(0.1,eye.position)
		eye.look_at(art.global_position)
		tracked = tracked and s.facing_prize(eye)
	t.check(tracked,label+"track the animated reward")
	eye.look_at(center)
	var before := eye.transform
	t.check(s.facing_prize(eye) and not s.claimed and eye.transform==before,label+"observer sightline is read-only")
	eye.rotate_y(PI)
	t.check(not s.facing_prize(eye) and s.can_claim(eye.position),label+"facing away, old proximity remains available")
	eye.transform = before
	eye.rotation.x = 1.1
	t.check(not s.facing_prize(eye),label+"overhead aim denied")
	eye.transform = before
	eye.rotate_y(0.27)
	t.check(s.facing_prize(eye),label+"slightly off-center allowed")
	eye.position.z += 0.5
	eye.look_at(center)
	t.check(not s.facing_prize(eye),label+"cannot acquire from outside original reach")
	eye.transform = before
	s.collect()
	t.check(not s.facing_prize(eye) and not art.visible,label+"one claim")
	s.leave(eye)
	t.check(not s.facing_prize(eye) and eye.transform==arrival,label+"exit restores hall")
	var saved := {}
	s.save_to(saved)
	s.free()
	var restored := Service.new()
	root.add_child(restored)
	restored.setup(stage,saved)
	restored.enter(eye,low)
	eye.transform = before
	t.check(not restored.facing_prize(eye) and restored.claimed,label+"no duplicate after restore")
	restored.free()
