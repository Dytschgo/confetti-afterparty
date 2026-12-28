extends SceneTree
## Full-field proof, one disposable contract per run. Default: model only.
## --stage=0..8 --legacy=1|2 (started old recipe) --caller (real 60 Hz input)
## --kit (pre-equipped caller), --last (separate staged singleton control).
## No elapsed-time or human-search claims. Layers are known to the driver.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Field = preload("res://game/scale/field.gd")
const Tour = preload("res://game/scale/tour.gd")
const Room = preload("res://game/scale/rooms.gd")
const Station = preload("res://game/scale/service_station.gd")
const Doors = preload("res://game/campaign/tour_doors.gd")
const Look = preload("res://game/look_motion.gd")
var t := Fixture.new("whole-floor")


class Route:
	## Test oracle reads live cell centres, not the Find ability. Movement,
	## interaction and suction always go through the selected client.
	const DT := 1.0/60.0
	const COUNTER := Vector2(0,8.75)
	const CORDON := Rect2(-1.8,5.1,4.0,3.0)
	const STEP := 3.4*DT
	var game: Game
	var f: Field
	var tour: Tour
	var room: Room
	var eye: Vector3
	var fault := ""
	var walking := 0.0
	var pulses := 0
	var holds := 0
	var deposits := 0
	var bought := 0
	var ticks := 0
	var chain := 0
	var last := {}
	var held := false
	var next_tick := 0
	var jam := 0
	var inspected := 0
	var bought_cost := 0
	var paid := 0

	func drive(g: Game) -> Dictionary:
		if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not g.playing or g.ride.mounted or g.tour.elite[1]>=3:
			return {"ok":false,"fault":"Need an isolated playing on-foot game, without auto-seek"}
		game = g
		tour = g.tour
		room = g.room
		f = g.field
		eye = g.eye.position
		var automated := g.automated
		var physics := g.is_physics_processing()
		g.set_physics_process(false)
		g.automated = false
		var result := _run()
		g.automated = automated
		g.set_physics_process(physics)
		return result

	func model(field: Field, ledger: Tour) -> Dictionary:
		f = field
		tour = ledger
		room = Room.new()
		room._venue = tour.stage
		var doors := Doors.new()
		doors.setup(tour.stage,true)
		eye = doors.arrival(tour.stage+1)
		eye.y = 1.64+f.footing(_pos())
		doors.free()
		var result := _run()
		room.free()
		return result

	func _pos() -> Vector2:
		return Vector2(eye.x,eye.z)

	func _key(code: Key, down: bool) -> void:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()

	func _tap(code: Key) -> void:
		_key(code,true)
		_key(code,false)

	func _hold(value: bool) -> void:
		if value == held:
			return
		held = value
		holds += int(value)
		if game:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = held
			Input.parse_input_event(e)
			Input.flush_buffered_events()
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) != held:
				fault = "mouse state"

	func _turn(ray: Vector3) -> void:
		var motion := InputEventMouseMotion.new()
		var yaw := atan2(-ray.x,-ray.z)
		var pitch := atan2(ray.y,Vector2(ray.x,ray.z).length())
		motion.relative = Vector2(angle_difference(yaw,game.eye.rotation.y),game.eye.rotation.x-pitch)/(Look.RADIANS_PER_PIXEL*game.sensitivity)
		game._input(motion)

	func _tick() -> void:
		game._physics_process(DT)
		ticks += 1
		eye = game.eye.position
		if game.finds.current:
			_tap(KEY_ENTER)
			inspected += 1
		if not game.playing or game.tour != tour or ticks>120000:
			fault = "stopped or tick bound"

	# Central service sign and the parked rail collector. Cross either side
	# via two short waypoints, also for staged starts at the station.
	func _leg(at: Vector2) -> void:
		var ray := at-_pos()
		if fault or ray.length()<STEP:
			return
		var start := _pos()
		var n := roundi(ray.length()/STEP)
		if game:
			_turn(Vector3(ray.x,-ray.length()*0.4,ray.y))
			_key(KEY_W,true)
			for i in n:
				if fault or _pos().distance_to(at)<STEP:
					break
				_tick()
			_key(KEY_W,false)
		else:
			var step := ray.normalized()*STEP
			for i in n:
				var p := _pos()+step
				if not room.contains_player(p) or not Station.accessible(p,f.furnished) or (tour.stage in [4,7,8] and CORDON.has_point(p)):
					fault = "blocked walk "+str(p)
					return
				eye.x = p.x
				eye.z = p.y
			ticks += n
			eye.y = 1.64+f.footing(_pos())
		walking += _pos().distance_to(start)
		if _pos().distance_to(at)>0.10:
			fault = "missed walk %s to %s from %s"%[_pos(),at,start]

	func _walk(at: Vector2) -> void:
		_hold(false)
		chain = 0
		if game and tour.stage == 8:
			_walk_express(at)
			return
		if tour.stage in [4,7,8]:
			if CORDON.has_point(_pos()):
				_leg(COUNTER)
			if CORDON.has_point(at):
				at.y = 4.70 if at.y<6.55 else 8.60
			if CORDON.intersects(Rect2(_pos(),at-_pos()).abs().grow(0.05)):
				var side := -2.25 if at.x<0 else 2.65
				var edge := 4.65 if _pos().y<6.6 else 8.60
				_leg(Vector2(_pos().x,edge))
				_leg(Vector2(side,edge))
				_leg(Vector2(side,4.65 if at.y<6.6 else 8.60))
		_leg(at)

	# The Express keeps its sign and the parked collector on either side of
	# the counter. Pass both along the open floor in front of them.
	const APRON := 6.15
	func _walk_express(at: Vector2) -> void:
		for solid: Rect2 in [Rect2(2.04,6.70,1.16,1.18),Rect2(-4.50,6.70,1.90,2.60)]:
			if solid.has_point(at):
				# Beside it, so the paper behind stays in sight.
				at.x = solid.position.x-0.4 if at.x < solid.get_center().x else solid.end.x+0.4
		var here := _pos()
		var behind := at.y > 7.8 and at.x > 1.8 and at.x < 3.4
		if maxf(here.y,at.y) > APRON and (absf(here.x-at.x) > 0.3 or behind):
			if here.y > APRON:
				# Step back to the middle of the bay before going north.
				if absf(here.x) < 5.0:
					_leg(Vector2(clampf(here.x,-2.3,1.8) if here.x < 3.2 and here.x > -2.6 else here.x,here.y))
				_leg(Vector2(_pos().x,APRON))
			# Paper straight behind the sign: up beside it, then across.
			var lane := 1.8 if behind else at.x
			_leg(Vector2(lane,APRON))
			if lane != at.x:
				_leg(Vector2(lane,at.y))
		_leg(at)

	func _deposit() -> void:
		_walk(COUNTER)
		if fault:
			return
		var before := tour.cash
		var due := tour.pending_cash()
		if game:
			_turn(game.station.slot-eye)
			_tap(KEY_E)
		else:
			tour.unload()
		if tour.bin or tour.cash!=before+due or not Station.in_reach(_pos()):
			fault = "station deposit"
			return
		deposits += 1
		paid += due
		if not game and f.live_count:
			for id in ["motor","wide","bag","speed"]:
				while tour.upgrade_cost(id)>0 and tour.cash>=tour.upgrade_cost(id):
					var price := tour.upgrade_cost(id)
					var cash := tour.cash
					if not tour.buy_upgrade(id) or tour.cash!=cash-price:
						fault = "purchase ledger"
						return
					bought_cost += price
					bought += 1

	func _pulse(c: int) -> void:
		var p := f.centers[c]
		# Aim at the physical centre line. The first surface along this ray
		# may be a different column or the taller half of a displaced pair.
		var ray := eye.direction_to(Vector3(p.x,0,p.y))
		var hit := f.aim(eye,ray,tour.reach())
		if not hit.is_finite() or ray.y<sin(-1.559) or (f.furnished and Field._over_reservation(_pos(),p)):
			var dest := p.clamp(Vector2(-9.45,-9.25),Vector2(9.45,8.75))
			if dest.distance_to(p)<0.2:
				dest.x += 0.45 if p.x<0 else -0.45
			_walk(dest)
			jam += 1
			if jam>3:
				fault = "no sightline to %s from %s"%[p,eye]
			return
		var before := f.live_count
		if game:
			_turn(ray)
			_hold(true)
			for i in 12:
				if fault or before!=f.live_count:
					break
				_tick()
		else:
			_hold(true)
			ticks = maxi(ticks,next_tick)+1
			next_tick = ticks+ceili(60*tour.sweep_interval())-1
			var budget := mini(tour.power(chain),tour.capacity()-tour.bin)
			var radius := tour.radius()+mini(4,int(chain/6.0))*0.10
			var n := f.pull(eye,ray,budget,radius,tour.reach())
			if not tour.collect(n):
				fault = "ledger refused pull"
			chain = mini(chain+1,24)
			eye.y = 1.64+f.footing(_pos())
		if before==f.live_count or tour.removed+f.live_count!=tour.total():
			fault = "miss or conservation at %s eye %s live %s"%[p,eye,f.live_count]
			return
		jam = 0
		pulses += 1
		if not f.live_count:
			if not f.taken.size() or (before==1 and f.taken!=PackedInt32Array([c,f.first[c],1])):
				fault = "no final ID span"
				return
			last = {"target_cell":c,"hit":str(f.last_hit),"count":before,"first_span_id":f.taken[1],"standing":str(eye)}
		if pulses>25000:
			fault = "pulse bound"

	func _run() -> Dictionary:
		var initial := f.live_count
		var start := str(eye)
		var wallet := tour.cash
		var count := tour.total()
		# Sweep ten-cell strips from south to north. No global collection,
		# reticle snapping, F or G, Q, or privileged mutations of the field.
		for band in 20:
			for i in Field.WIDTH:
				var x := i if band%2==0 else Field.WIDTH-1-i
				for j in 10:
					var c := (Field.DEPTH-1-band*10-j)*Field.WIDTH+x
					while f.remaining[c]>0 and not fault:
						if tour.bin==tour.capacity():
							_deposit()
						if not fault:
							_pulse(c)
				if fault:
					break
			if fault:
				break
		_hold(false)
		if not fault and tour.bin:
			_deposit()
		if not game and wallet+paid-bought_cost!=tour.cash:
			fault = "wallet delta"
		var ok := fault.is_empty() and pulses>0 and last and not f.live_count and f.remaining.count(0)==Field.CELLS and tour.removed==count and not tour.bin
		return {"ok":ok,"fault":fault,"mode":"caller" if game else "model","stage":tour.stage,
				"initial":initial,"live":f.live_count,"removed":tour.removed,"pulses":pulses,"holds":holds,
				"walk_m":snappedf(walking,0.01),"start":start,"end_pull":last,"deposits":deposits,
				"station_paid":paid,"spent":bought_cost,"inspections":inspected,"model_upgrades":bought,"motor":tour.motor,"cash":tour.cash}


func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or Fixture.arg("save-dir").is_empty():
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	var stage := int(Fixture.arg("stage","0"))
	var legacy := int(Fixture.arg("legacy","0"))
	var caller := Fixture.flag("caller")
	var path := Fixture.arg("save-dir").path_join("whole-floor")
	if not t.check(stage>=0 and stage<=8 and legacy in [0,1,2] and path.is_absolute_path() and not DirAccess.dir_exists_absolute(path),"fresh isolated profile"):
		t.finish(self)
		return
	var tour := Tour.new()
	tour.root = path
	tour.stage = stage
	tour.rank = mini(stage,5)
	tour.medals = (1<<stage)-1
	tour.skills = [mini(tour.rank,2),clampi(tour.rank-2,0,2),maxi(0,tour.rank-4)]
	if caller and Fixture.flag("kit"):
		tour.motor = 4
		tour.upgrades.wide = 2
		tour.upgrades.bag = 2
		tour.upgrades.speed = 2
	var f := Field.new()
	var singleton := Fixture.flag("last")
	if legacy or singleton:
		f.layout = legacy if legacy else Field.VERSION
		if not t.check(f.setup(tour.total(),tour.seed_value(),{},not legacy,not legacy),"stage recipe"):
			t.finish(self)
			return
		if singleton:
			# Independent fault-prone case at the far south-east edge.
			# Only the setup is staged. The drive still has to recover its ID.
			var c := Field.CELLS-1
			while c>=0 and not f.remaining[c]:
				c -= 1
			if not t.check(c>=0,"singleton eligible column"):
				t.finish(self)
				return
			f.remaining.fill(0)
			f.remaining[c] = 1
			f.live_count = 1
			tour.removed = tour.total()-1
			tour.cash = tour.removed/1000
		else:
			var eye := Vector3(-6,1.64+f.footing(Vector2(-6,-5)),-5)
			if not t.check(tour.collect(f.pull(eye,Vector3.DOWN,1)),"old progress"):
				t.finish(self)
				return
	if not t.check(tour.save(f.snapshot() if legacy or singleton else {}),"stage initial floor"):
		t.finish(self)
		return
	var report: Dictionary
	if caller:
		set_meta("tour_settings",{"volume":0.0,"low_graphics":true})
		var g := Game.new()
		g.automated = true
		g.origin_path = path
		root.add_child(g)
		g.set_physics_process(false)
		report = Route.new().drive(g)
		if report.ok:
			t.check(g._checkpoint(),"live checkpoint")
		g.free()
	else:
		var loaded := Tour.new()
		f = Field.new()
		if not t.check(loaded.restore(path) and f.setup(loaded.total(),loaded.seed_value(),loaded.saved_field,true,true)
				and f.live_count+loaded.removed==tour.total() and f.layout==(legacy if legacy else Field.VERSION),"restore exact starting mask"):
			t.finish(self)
			return
		f.protect_floor(stage)
		report = Route.new().model(f,loaded)
		if report.ok:
			t.check(loaded.save(f.snapshot()),"model checkpoint")
	report["legacy"] = legacy
	report["singleton"] = singleton
	print("WHOLE_FLOOR ",JSON.stringify(report))
	if t.check(report.ok,"no Find full clear"):
		var after := Tour.new()
		var check := Field.new()
		t.check(after.restore(path) and after.removed==tour.total() and after.bin==0
				and check.setup(after.total(),after.seed_value(),after.saved_field) and not check.live_count
				and check.remaining.count(0)==Field.CELLS and not after.unload(),"reloaded empty floor, no second payment")
	t.finish(self)
