extends "res://verify/focused/orbital_pace.gd"
## Minutes in the Winter Garden, worked out by the paced player of
## orbital_pace.gd on the real floor, kit, bag, prices and skills.
##   godot --headless --audio-driver Dummy --path . --script res://verify/focused/winter_pace.gd -- [--seed=7] [--old] [--hand=0.62]
## --old plays the hall without springs and juices.
const Works = preload("res://game/scale/maps/winter/works.gd")
const Layout = preload("res://game/scale/maps/winter/layout.gd")
const Boosts = preload("res://game/campaign/boost_manager.gd")
var boosts := Boosts.new()
var works: Works

func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	hand = float(Fixture.arg("hand","0.62"))
	kit = Kit.new(true)
	for total in [520,1500,1000000]:
		for i in 10:
			kit.cash += total/10*kit.cents_per_piece()/100
			_shop()
	field = Field.new()
	if not field.setup_hall(1,0,{},true,true):
		printerr("FAIL field")
		quit(1)
		return
	print("PACE arrive ",_gear())
	if Fixture.flag("old"):
		_play()
	else:
		_garden()
	print("PACE minutes=%.2f %s" % [t/60.0," ".join(marks)])
	print("PACE leave ",_gear())
	quit()

# Paper that still covers the wanted spring.
func _cover(i: int, p: Vector2) -> Vector2:
	var best := INF
	var at := Vector2.INF
	for c in works._cells[i]:
		if field.remaining[c]:
			var d := field.centers[c].distance_to(p)*randf_range(0.7,1.3)
			if d < best:
				best = d
				at = field.centers[c]
	return at

# The paper that dams the sap, or a step further when it flows.
func _ahead(i: int, p: Vector2) -> Vector2:
	var way: PackedVector2Array = works._ways[i]
	for k in range(roundi(works._flow[i]*(way.size()-1)),way.size()):
		if field.height(way[k]) > Works.DAM:
			return way[k]
	return _target(p)

# The juice runs on while the player walks or pumps, as in the game.
func _skip(seconds: float) -> void:
	t += seconds
	boosts.tick(seconds)

func _boost(id: StringName) -> void:
	boosts.grant(id)

func _garden() -> void:
	seed(int(Fixture.arg("seed","7")))
	works = Works.new()
	works._field = field
	Works.register()
	works._map()
	works._build_channels()
	works._player = Vector3(0,1.6,8)
	var p := Vector2(0,8)
	var target := Vector2.INF
	var look := 0.0
	var chain := 0
	var ready := {}
	var stamina := kit.sprint_seconds()
	var pulse := 0.0
	var dt := 0.05
	var dry := 0
	var tick := 0
	var trips := 0
	while field.live_count > field.total/100 and t < 600.0:
		t += dt
		tick += 1
		boosts.tick(dt)
		kit.belt.tick(dt)
		if tick%4 == 0:
			works._turn = (works._turn+1)%4
			var i := works._turn
			if not works.open & (1 << i):
				works._count(i)
				if works._uncovered(i):
					works.open |= 1 << i
					marks.append("%s=%.2f" % [Works.NAMES[i],t/60.0])
			works._aim(p)
			for k in 4:
				if works.open & (1 << k):
					works._unfold[k] = 1.0
		if not works.bloomed and works.open == 15 and field.live_count <= field.total*(1.0-Works.BLOOM_AT):
			works.bloomed = true
			marks.append("bloom=%.2f" % (t/60.0))
			_boost(Works.FULL_BLOOM)
		if kit.count >= kit.capacity():
			trips += 1
			var home := p.distance_to(Vector2(0,8.6))
			if p.y < -4.0:
				home = minf(home,p.distance_to(Vector2(-7.43,-9.0))+2.0)
			_skip(maxf(0.0,home-Station.RANGE)/kit.sprint_mps()+kit.unload_seconds()+0.8)
			kit.unload()
			var before := kit.levels.duplicate()
			_shop()
			if kit.levels != before:
				_skip(7.0)
			p = Vector2(0,7.0)
			target = Vector2.INF
			chain = 0
		var run := works.running()
		if run >= 0:
			if works._flow[run] < 1.0:
				works._run_sap(run,dt)
			else:
				works._jar[run] = minf(1.0,works._jar[run]+dt/0.9)
		var jar := works.ready_jar()
		if jar >= 0:
			# Walk over, press it the way it wants, look up again.
			_skip(p.distance_to(Layout.PRESS)/kit.sprint_mps()+[2.2,2.9,4.2,2.4][jar]+1.0)
			works.pressed |= 1 << jar
			_boost(Works.BOOSTS[jar])
			p = Layout.PRESS+Vector2(0,1.2)
			target = Vector2.INF
		look -= dt
		if look <= 0.0 or target == Vector2.INF:
			look = 0.7
			target = _ahead(works.running(),p) if works.running() >= 0 and works._flow[works.running()] < 1.0 else _cover(works._target,p) if works._target >= 0 else _target(p)
			if dry > 5:
				var near := INF
				for c in field.cell_count:
					var d := field.centers[c].distance_to(target)*randf_range(0.6,1.4)
					if field.remaining[c] and d < near:
						near = d
						target = field.centers[c]
		if target == Vector2.INF:
			continue
		var gap := p.distance_to(target)
		if gap > (1.7 if dry < 6 else 0.7):
			stamina -= dt
			var speed := (kit.sprint_mps() if stamina > 0.0 else kit.walk_mps())*(1.0+boosts.total_speed_pct()/100.0)
			if stamina < -3.0:
				stamina = kit.sprint_seconds()
			p = p.move_toward(field.paths.next_landmark(p,target),speed*dt)
		pulse -= dt
		if pulse > 0.0:
			continue
		pulse += kit.cadence()
		if randf() > hand:
			continue
		var eye := Vector3(p.x,1.64+field.footing(p),p.y)
		var ahead := target if gap < 2.6 else p.move_toward(target,2.4)
		var ray := (Vector3(ahead.x,field.height(ahead)*0.6,ahead.y)-eye).normalized()
		var space := kit.capacity()-kit.count
		var might := 1.0+boosts.total_power_pct()/100.0
		for id in DISC:
			if kit.level(id) and t >= ready.get(id,0.0):
				var r := kit.skill_radius(id)
				var got := field.pull(eye,ray,mini(int(_power(id,chain)*might),space),r,maxf(12.0,r+6.0))
				if got:
					ready[id] = t+_rest(id)
					kit.count += got
					space -= got
					break
		if kit.belt.ready("overdrive"):
			kit.belt.activate("overdrive")
		if space > 0 and t >= ready.get("shock",0.0) and kit.belt.charge >= kit.belt.charge_cost():
			var got := field.pull(eye,ray,mini(int(kit.shock_power({"chain":chain})*might),space),kit.shock_reach(),4.5+kit.direct_bonus())
			if got:
				ready["shock"] = t+kit.belt.shock_rest()
				kit.belt.charge = 0
				kit.count += got
				space -= got
		if space <= 0:
			continue
		var n := field.pull(eye,ray,mini(int(kit.ordinary_limit(kit.power(chain))*might),space),
				kit.sweep_radius()+mini(4,chain/6)*0.1+boosts.reach_bonus(),4.5+kit.direct_bonus())
		kit.count += n
		dry = 0 if n else dry+1
		if n:
			chain = mini(24,chain+1)
			kit.record_intake(n,false)
		else:
			chain = maxi(0,chain-2)
	t += 2.6
	marks.append("trips=%d left=%d" % [trips,field.live_count])
	works.free()
