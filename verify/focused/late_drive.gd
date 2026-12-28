extends "res://verify/focused/harvest_drive.gd"
## Reuse process-local keys and mouse buttons. Staged poses isolate aim from
## walking. All debits come out of the actual stage field, including bag fill.

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("late-drive")
	_late_run.call_deferred()

func _stand(g: Game, p: Vector2) -> void:
	g.eye.position = Vector3(p.x,1.64+g.field.footing(p),p.y)
	g.eye.rotation = Vector3(-0.62,0,0)
	g.fall_speed = 0

func _tide(g: Game) -> void:
	t.check(g.tide_phase>0,"successful assisted Tide has live rhythm")
	_stand(g,START)
	_motion(g,75,Vector2.ZERO,"let the streak expire")
	t.check(g.chain==0 and g.tide_phase==0.0,"grace expiry resets both Flow and tide")
	# A controlled high angle puts the surface inside the extra 1.5 m,
	# while a normal ray cannot touch it. Keep full Flow and Wide Sweep.
	var p := Vector2(-4.95,-4.95)
	g.eye.position = Vector3(p.x,g.field.height(p)+6.9,p.y+1.6)
	g.eye.rotation = Vector3(-atan2(6.9,1.6),0,0)
	g.chain = 24
	var short := g.field.aim(g.eye.position,-g.eye.basis.z,g.tour.reach())
	var long_hit := g.field.aim(g.eye.position,-g.eye.basis.z,g.tour.reach()+1.5)
	t.check(not short.is_finite() and long_hit.is_finite(),"Tide extends beyond base reach")
	var base := (g.tour.radius()+0.4)*1.5 + 0.6
	t.check(g._sweep(true)>0 and g.field.last_hit.is_equal_approx(long_hit)
		and is_equal_approx(g.pull_radius,base) and is_equal_approx(g.tide_phase,0.45),"Tide keeps extended reach and advances after the hit")
	g.eye.position.y += 40
	t.check(g._sweep(true)==0 and is_equal_approx(g.tide_phase,0.45),"miss holds the live beat")
	_stand(g,Vector2(5,-4))
	g.eye.rotation.x = -1.2
	t.check(g._sweep(false)>0 and is_equal_approx(g.tide_phase,0.45),"primary pickup holds the beat")
	g.charge = g._charge_cost()
	g._discharge()
	t.check(g.charge==0 and is_equal_approx(g.tide_phase,0.45),"Q does not advance Tide")
	g._menu()
	g._physics_process(2.0)
	t.check(not g.playing and is_equal_approx(g.tide_phase,0.45),"pause cannot expire the beat")
	g._resume()
	# Two full cycles at capped Flow. Sample the live shader parameter
	# before a pull and while its actual footprint is still being shown.
	for cycle in 2:
		var high := 0.0
		var low := INF
		for beat in range(1,15):
			var n := cycle*14+beat
			_stand(g,Vector2(-6+4*(beat%4),-6+4*(beat/4)))
			g.eye.rotation.x = -1.52
			var expected := base+0.45*sin(n*0.45)
			g._show_target(false,true)
			var preview: Vector4 = g.view.ground_material.get_shader_parameter("brush")
			var taken := g._sweep(true)
			g._show_target(true,true)
			var actual: Vector4 = g.view.ground_material.get_shader_parameter("brush")
			t.check(taken>0 and g.chain==24 and is_equal_approx(g.tide_phase,fposmod((n+1)*0.45,TAU))
				and is_equal_approx(g.pull_radius,expected),"successful Tide advances through beat %d at full Flow" % n)
			t.check(preview.w>0 and actual.w>preview.w and is_equal_approx(preview.z,expected)
				and is_equal_approx(actual.z,g.pull_radius),"preview and held brush match beat %d" % n)
			high = maxf(high,g.pull_radius)
			low = minf(low,g.pull_radius)
			for frame in 6:
				g._physics_process(DT)
		t.check(high>base+0.43 and low<base-0.43,"cycle %d reaches crest and trough at full Flow" % (cycle+1))

func _late_case(path: String, stage: int, low: bool) -> PackedInt32Array:
	var starter := Tour.new()
	starter.stage = stage
	starter.rank = 5
	starter.skills = [2,2,1]
	starter.medals = (1<<stage)-1
	starter.upgrades.wide = 4
	starter.root = path
	if not t.check(starter.save({}),"stage rank-five machine %d, Low %s" % [stage,low]):
		return PackedInt32Array()
	set_meta("tour_settings",{"volume":0.0,"low_graphics":low})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	if not t.check(g.playing and g.tour.machine()==stage and g.low==low and g.tour.upgrade_level("wide")==4,"late machine and fittings restored"):
		g.free()
		return PackedInt32Array()
	g.eye.position.y+=40.0
	t.check(g._sweep(true)==0 and g.boost<=0 and g.tour.bin==0,"out of reach leaves the machine ready")
	_stand(g,START)
	var reach := g.tour.reach() + (1.5 if stage==7 else 0.0)
	var near := g.field.nearest(g.eye.position)
	var target := Vector3.INF
	# Choose an unambiguous reticle ray on each room's different relief.
	for pitch in [-0.42,-0.56,-0.72,-0.88,-1.0]:
		g.eye.rotation.x = pitch
		target = g.field.aim(g.eye.position,-g.eye.basis.z,reach)
		if target.is_finite() and target.distance_to(near)>0.65:
			break
	t.check(target.is_finite() and target.distance_to(near)>0.65 and g.eye.position.distance_to(near)<reach,"aim distinct from reachable assist")
	_key(KEY_W,true)
	_key(KEY_S,true)
	_right(true)
	_motion(g,1,Vector2.ZERO,"opposing keys brake the drive")
	t.check(g.tour.bin>0 and g.field.last_hit.is_equal_approx(target) and g.view.flying>0,"productive RMB follows the reticle")
	if stage==8:
		t.check(g.hud.lane_label.text.contains("Recharge"),"Piston shows spent charge")
		t.check(is_equal_approx(g.boost,0.7) and g.tour.bin==g.tour.power()*8,"first Piston hit spends its full charge")
	if stage==7:
		t.check(is_equal_approx(g.pull_radius,g.tour.radius()*1.5+0.6),"Tide begins above the fitted wide brush")
	_key(KEY_W,false)
	_key(KEY_S,false)
	var manual := 7.0 if stage==8 else (3.4 if stage==7 else 4.2)
	var cruise := 3.85 if stage==8 else (0.0 if stage==7 else 2.31)
	var first := g.tour.bin
	_motion(g,6,Vector2.UP*cruise,"hands-off drive")
	if stage==8:
		t.check(g.tour.bin-first==g.tour.power()*2 and is_equal_approx(g.boost,0.6),"Piston cooldown hit uses ordinary drive power")
	_key(KEY_S,true)
	_motion(g,6,Vector2.DOWN*manual,"reverse without forward bias")
	_key(KEY_S,false)
	# The Express has a parked machine. Walking into its side stops at its
	# body, wherever the bay is. Then run at full speed west.
	var strafe := Vector2.LEFT if stage==8 else Vector2.RIGHT
	if stage==8:
		var step := Vector2.RIGHT*manual*DT
		var from := Game.Plan.park(stage)-Vector2(2,0)
		var at := from
		for i in 60:
			at = g._step_position(at,step)
		t.check(at.x > from.x and not g.parked_collector.blocks(at)
			and g.parked_collector.blocks(at+step)
			and g._step_position(at,step)==at,"walking into the parked collector stops at its side")
	_key(KEY_A if stage==8 else KEY_D,true)
	_motion(g,6,strafe*manual,"pure strafe")
	_key(KEY_D if stage==8 else KEY_A,true)
	_motion(g,4,Vector2.ZERO,"A+D brake while collecting")
	_key(KEY_A,false)
	_key(KEY_D,false)
	_key(KEY_W,true)
	_motion(g,6,Vector2.UP*manual,"manual forward speed")
	_key(KEY_W,false)
	var removed := g.tour.removed
	t.check(g.view.flying>0 and g.sweeping_last_tick,"intake active before release")
	_right(false)
	_motion(g,48,Vector2.ZERO,"released machine stops")
	t.check(g.tour.removed==removed and not g.sweeping_last_tick and g.view.flying==0 and g.boost<=0,"release drains flights and permits recharge")

	if stage==8:
		t.check(g.hud.lane_label.text.contains("Piston ×4"),"Piston readiness returns on release")
	_stand(g,Vector2(-4.0,3.5))
	g.eye.rotation.x = 1.54
	near = g.field.nearest(g.eye.position)
	var assisted := g.field.aim(g.eye.position,g.eye.position.direction_to(near),reach)
	t.check(not g.field.aim(g.eye.position,-g.eye.basis.z,reach).is_finite() and assisted.is_finite(),"upward miss has a reachable fallback")
	t.check(g._sweep(true)>0 and g.field.last_hit.is_equal_approx(assisted),"only a miss redirects to the nearest paper")
	if stage==7:
		_tide(g)
	var distribution := g.field.remaining.duplicate()
	var gap := g.tour.capacity()-g.tour.bin-1
	var live := g.field.nearest(g.eye.position)
	var amount := g.field.pull(live+Vector3.UP*2,Vector3.DOWN,gap,40.0,10.0)
	if t.check(amount==gap and g.tour.collect(amount),"fill all but one slot from real IDs"):
		_stand(g,Vector2(3,4))
		g.eye.rotation.x = -1.15
		_right(true)
		g._physics_process(DT)
		t.check(g.tour.bin==g.tour.capacity(),"normal drive takes the final piece")
		var pulse := g.field.pulse
		_motion(g,30,Vector2.ZERO,"full bag cancels cruise")
		t.check(g.field.pulse==pulse and not g.sweeping_last_tick and g.view.flying==0,"full bag stops intake")
		_key(KEY_S,true)
		_motion(g,6,Vector2.DOWN*3.4,"manual return at ordinary speed")
		_key(KEY_S,false)
		_right(false)
	t.check(g.field.live_count+g.tour.bin==starter.total() and g.tour.cash==0,"no missing paper or free payout")
	if stage==7:
		t.check(g.tide_phase>0,"transition begins mid-cycle")
		g.tour = Tour.new()
		g.tour.root = path.path_join("next")
		g.tour.stage = 8
		g.tour.rank = 5
		g.tour.skills = [2,2,1]
		g.tour.medals = 255
		g._load_stage()
		t.check(g.playing and g.tide_phase==0.0,"new machine clears Tide")
	g.free()
	return distribution

func _late_run() -> void:
	var folder := Fixture.arg("save-dir")
	var base := folder.path_join("late-drive")
	if folder.is_empty() or DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(base)!=OK:
		quit(2)
		return
	for stage in [6,7,8]:
		var normal := _late_case(base.path_join("normal-%d"%stage),stage,false)
		await process_frame
		var low := _late_case(base.path_join("low-%d"%stage),stage,true)
		t.check(not normal.is_empty() and normal==low,"identical live columns across presets for machine %d"%stage)
		await process_frame
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
