extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
const STANDS := [Vector2(-10.2,-1.83), Vector2(10.2,1.83)]
var t := Fixture.new("port-dispatch")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _game(path: String, low: bool) -> Game:
	set_meta("tour_settings", {"low_graphics":low, "volume":0.0})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	return g

func _key(g: Game, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	g.automated = false
	g._input(event)
	g.automated = true

func _trip(path: String, side: int) -> void:
	var tour := Tour.new()
	tour.stage = 2
	tour.root = path
	tour.cash = 17
	var field := Field.new()
	if not t.check(field.setup(tour.total(),tour.seed_value(),{},true),"build furnished terminal"):
		return
	# Carry 777 previously unloaded pieces through the next fractional payout.
	var amount := tour.capacity() if side else 223
	var target := field.nearest(Vector3(0,1.64,0))
	var n := field.pull(target+Vector3.UP,Vector3.DOWN,amount+777,6.0)
	if not t.check(n == amount+777, "stage an exact bag from actual paper"):
		return
	tour.removed = n
	tour.bin = amount
	var before := field.snapshot()
	if not t.check(tour.save(before),"stage loaded checkpoint"):
		return
	var g := _game(path,side == 1)
	if not t.check(g.playing and g.port_dispatch != null, "enter Ocean Terminal"):
		g.free()
		return
	_key(g,KEY_G)
	t.check(g.tour.bin == amount and g.tour.cash == 17, "cannot send from spawn")
	var dest: Vector2 = STANDS[side]
	var p := Vector2(0,dest.y)
	g._follow_surface(p,1.0/60.0)
	var mail := g.port_dispatch
	_key(g,KEY_R)
	t.check(mail.guide_side==-1 and not mail._guide_light.visible,"R cancels port guidance")
	for i in 120:
		p = g._step_position(p,(Vector2(signf(dest.x)*6.5,dest.y)-p).limit_length(3.4/60.0))
		g._follow_surface(p,1.0/60.0)
	g._update_hud()
	t.check(g.hud.objective_label.text.contains("Find port mail"),"closer chute offers a shortcut")
	var generation := g.tour.generation
	_key(g,KEY_G)
	g._update_hud()
	t.check(mail.guide_side==side and mail._guide_light.visible and (-g.eye.basis.z).dot(g.eye.position.direction_to(mail.target(side)))>0.999,"G finds the closest slot")
	t.check(g.hud.objective_label.text.ends_with("3.5 m") and g.tour.generation==generation and g.tour.bin==amount,"count down to reach without payment")
	mail.advance_guide(0.65)
	t.check(is_equal_approx(mail._guide_paint.get_shader_parameter("age"),0.65 if not side else 0.0),"Low guide holds still")
	mail.advance_guide(3.35)
	g._update_hud()
	t.check(mail.guide_side==side and g.hud._prompt_text.contains("envelope") and not g.hud._prompt_text.contains("station"),"long walk retains the guide without competing station text")
	mail.advance_guide(2.0)
	t.check(mail.guide_side==-1 and not mail._guide_light.visible,"guide expires")
	_key(g,KEY_G)
	for i in 200:
		p = g._step_position(p,(dest-p).limit_length(3.4/60.0))
		g._follow_surface(p,1.0/60.0)
	t.check(p.is_equal_approx(dest) and g.port_dispatch.endpoint(g.eye.position) == side,"walk up to chute %d" % side)
	g._update_hud()
	t.check(g.hud._prompt_text.contains("Send bag") and not g.hud.objective_label.text.contains(" m"),"send prompt replaces distance")
	t.check(not g._near_station(),"chute is distinct from main station")
	_key(g,KEY_E)
	_key(g,KEY_B)
	t.check(g.tour.bin == amount and not g.shopping, "station controls still require the counter")
	var origin := g.eye.position
	if side:
		var blocked := path.path_join("blocked")
		var f := FileAccess.open(blocked,FileAccess.WRITE)
		f.store_line("fixture")
		f.close()
		g.tour.root = blocked
	_key(g,KEY_G)
	_key(g,KEY_G)
	t.check(mail.guide_side==-1 and not mail._guide_light.visible,"sending clears the direction light")
	t.check(g.port_dispatch.bag.visible and g.port_dispatch.lamps[side].emission == Game.PortDispatch.SENT,"send animation and local lamp")
	t.check(g.port_dispatch.lamps[1-side].emission == Game.PortDispatch.READY,"other chute stays idle")
	var expected := 17+int(n/1000.0)
	t.check(g.eye.position == origin and not g.station.bag.visible,"dispatch stays local")
	t.check(g.tour.cash == expected and g.tour.bin == 0, "credit once including earlier remainder")
	t.check(g.field.snapshot() == before and g.tour.removed == n,"do not change the paper mask")
	if side:
		var old := Tour.new()
		t.check(g.dirty and g.save_failed and old.restore(path) and old.bin == amount and old.cash == 17,"failed checkpoint leaves prior bag recoverable")
		g.tour.root = path
		t.check(g._checkpoint() and not g.save_failed,"retry saves paid state")
	for i in 90:
		g.port_dispatch.tick(1.0/60.0)
	t.check(not g.port_dispatch.bag.visible and g.port_dispatch.lamps[side].emission == Game.PortDispatch.READY,"sack arrives and indicator resets")
	g.free()
	var reopened := _game(path,side != 1)
	t.check(reopened.playing and reopened.tour.cash == expected and reopened.tour.bin == 0 and reopened.field.snapshot() == before,"restored transaction")
	reopened.eye.position = origin
	_key(reopened,KEY_G)
	t.check(reopened.tour.cash == expected, "no second payout on reopen")
	reopened.free()

# Project the actual mesh bounds without opening a viewport. C03 approaches
# from x=±10.44 at 77 degrees vertical FOV, with the vacuum at lower right.
func _trace_bag(bag: Node3D, camera: Camera3D, tag: String, front: bool) -> void:
	var focal := 360.0 / tan(deg_to_rad(camera.fov * 0.5))
	var closest := INF
	var largest := 0.0
	var clear := true
	var shown := 0
	var view := camera.global_transform.affine_inverse()
	var parts: Array[AABB] = []
	for child: MeshInstance3D in bag.get_children():
		parts.append(child.transform * child.get_aabb())
	t.check(parts[0].intersects(parts[2]) and parts[1].intersects(parts[2]) and parts[0].intersects(parts[3]),tag+" connected tie, band and ticket")
	for i in 41:
		if bag.visible:
			shown += 1
			var pose := view * bag.global_transform
			var bounds := Rect2()
			var first := true
			for part in parts:
				# A lower bound on lens clearance, including faces between corners.
				var box := pose * part
				closest = minf(closest,Vector3.ZERO.clamp(box.position,box.end).length())
				for j in 8:
					var v: Vector3 = pose * part.get_endpoint(j)
					if front:
						if -v.z < 0.40:
							clear = false
							continue
						var pixel := Vector2(640,360) + Vector2(v.x,-v.y) * focal / -v.z
						bounds = Rect2(pixel,Vector2.ZERO) if first else bounds.expand(pixel)
						first = false
			if front:
				largest = maxf(largest,bounds.size.x)
				clear = clear and not bounds.intersects(Rect2(720,416,560,304)) and bounds.position.y >= 214.0
		bag.tick(1.0/60.0)
	t.check(closest > 0.18 and shown > 20 and not bag.visible and bag.elapsed < 0,tag+" lens clearance, arrival and drain: %.3f" % closest)
	if front:
		t.check(shown == 41 and clear and largest < 207.0,tag+" clear of tool and mail sign, projected width %.2f" % largest)

func _projections() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 77.0
	var mail := Game.PortDispatch.new()
	root.add_child(mail)
	mail.setup()
	for side in 2:
		var direction := -1.0 if side == 0 else 1.0
		var shots := [Vector2(10.44,0),Vector2(11.45,0),Vector2(11.25,1.45),Vector2(10.44,0)]
		for i in shots.size():
			camera.position = Vector3(direction*shots[i].x,1.64,direction*1.83+shots[i].y)
			camera.look_at(mail.target(side))
			if i == 3:
				camera.rotate_y(PI)
			mail.send(side,camera,true)
			_trace_bag(mail.bag,camera,"chute %d pose %d" % [side,i],i==0)
	mail.free()
	var sack := preload("res://game/unload_sack.gd").new()
	root.add_child(sack)
	var station := preload("res://assets/props/cleanup-station.glb").instantiate() as Node3D
	root.add_child(station)
	sack.setup(station)
	for p: Vector3 in [Vector3(0,1.64,-2.1),Vector3(1.7,1.64,0),Vector3(0,1.64,1.8)]:
		camera.position = p
		camera.look_at(sack.slot)
		sack.toss(camera)
		_trace_bag(sack,camera,"counter "+str(p),false)
	sack.free()
	station.free()
	camera.free()

func _run() -> void:
	_projections()
	var base := Fixture.arg("save-dir")
	var path := base.path_join("port-dispatch")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	for side in 2:
		_trip(path.path_join(str(side)),side)
		await process_frame
	var g := _game(path.path_join("sunrise"),false)
	t.check(g.port_dispatch == null,"no dispatch outside the terminal")
	g.free()
	await create_timer(0.4).timeout
	t.finish(self)
