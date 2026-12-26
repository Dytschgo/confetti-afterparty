extends "res://verify/focused/orbital_pace.gd"
## Minutes on the floor of the Ocean Terminal, worked out by the paced player
## of orbital_pace.gd. A model, not a playtest: compare runs.
##   godot --headless --audio-driver Dummy --path . --script res://verify/focused/ocean_pace.gd -- [--gifts] [--hand=0.62] [--seed=7]
## --gifts plays each harbour game after a few bags and lets it clear its stretch.
const Sailing := preload("res://game/scale/maps/ocean/sailing.gd")
const Gift := preload("res://game/scale/maps/ocean/harbour_gift.gd")
const Layout := preload("res://game/scale/maps/ocean/layout.gd")
## Where the player leaves the floor for each game, as a share cleared.
const PLAYED := [0.02,0.24,0.5]


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	old_prices = Fixture.flag("old-prices")
	hand = float(Fixture.arg("hand","0.62"))
	kit = Kit.new(true)
	for total in HALLS.slice(0,4):
		for i in 10:
			kit.cash += total/10*kit.cents_per_piece()/100
			_shop()
	field = Field.new()
	field.setup_hall(2,0,{},true,true)
	print("PACE arrive ",_gear())
	_play()
	print("PACE minutes=%.2f %s" % [t/60.0," ".join(marks)])
	print("PACE leave ",_gear())
	quit()


func _play() -> void:
	seed(int(Fixture.arg("seed","7")))
	var gifts := Fixture.flag("gifts")
	var p := Vector2(0,8)
	var target := Vector2.INF
	var look := 0.0
	var chain := 0
	var ready := {}
	var stamina := kit.sprint_seconds()
	var pulse := 0.0
	var dt := 0.05
	var dry := 0
	var won := 0
	var loaded := 0
	var quarter := 0
	var report_until := 0.0
	while field.live_count and t < 900.0:
		t += dt
		var aboard := int((1.0-float(field.live_count)/field.total)*4.0)
		if aboard > quarter:
			quarter = aboard
			report_until = t+Sailing.REPORT
		var due := Sailing.calls(quarter) if t >= report_until else 0
		var play: bool = gifts and won < 3 and field.live_count <= field.total*(1.0-PLAYED[won])
		if play:
			var stand: Vector2 = Layout.landmarks()["site_%d" % won]
			_skip(p.distance_to(stand)*1.25/kit.sprint_mps()+1.5)
			p = stand
			due |= 1 << won
			won += 1
		for site in 3:
			if not (due & ~loaded & (1 << site)):
				continue
			loaded |= 1 << site
			var columns := PackedInt32Array()
			for c in field.cell_count:
				if Gift.turn(site,field.centers[c]) >= 0.0:
					columns.append(c)
			var pieces := field.lift(columns)
			kit.sell_direct(pieces)
			marks.append("%s%d=%.2f(%dk)" % ["game" if play else "horn",site+1,t/60.0,pieces/1000])
			target = Vector2.INF
		if kit.count >= kit.capacity():
			_skip(maxf(0.0,p.distance_to(Vector2(0,8.6))-Station.RANGE)/kit.sprint_mps()+kit.unload_seconds()+0.8)
			kit.unload()
			var before := kit.levels.duplicate()
			_shop()
			if kit.levels != before:
				_skip(7.0)
			p = Vector2(0,7.0)
			target = Vector2.INF
			chain = 0
		if field.live_count <= field.total/100:
			t += 2.6
			field.gather(Vector3(p.x,1.6,p.y),field.live_count)
			break
		kit.belt.tick(dt)
		look -= dt
		if look <= 0.0 or target == Vector2.INF:
			look = 0.7
			target = _target(p)
			if dry > 5:
				var near := INF
				for c in field.cell_count:
					var d := field.centers[c].distance_to(target)*randf_range(0.6,1.4)
					if field.remaining[c] and d < near:
						near = d
						target = field.centers[c]
		var gap := p.distance_to(target)
		if gap > (1.7 if dry < 6 else 0.7):
			stamina -= dt
			var speed := kit.sprint_mps() if stamina > 0.0 else kit.walk_mps()
			if stamina < -3.0:
				stamina = kit.sprint_seconds()
			p = p.move_toward(field.paths.next_landmark(p,target) if field.paths else target,speed*dt)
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
		for id in DISC:
			if kit.level(id) and t >= ready.get(id,0.0):
				var r := kit.skill_radius(id)
				var got := field.pull(eye,ray,mini(_power(id,chain),space),r,maxf(12.0,r+6.0))
				if got:
					ready[id] = t+_rest(id)
					kit.count += got
					space -= got
					break
		if kit.belt.ready("overdrive"):
			kit.belt.activate("overdrive")
		if space > 0 and t >= ready.get("shock",0.0) and kit.belt.charge >= kit.belt.charge_cost():
			var got := field.pull(eye,ray,mini(kit.shock_power({"chain":chain}),space),kit.shock_reach(),4.5+kit.direct_bonus())
			if got:
				ready["shock"] = t+kit.belt.shock_rest()
				kit.belt.charge = 0
				kit.count += got
				space -= got
		if space <= 0:
			continue
		var n := field.pull(eye,ray,mini(kit.ordinary_limit(kit.power(chain)),space),kit.sweep_radius()+mini(4,chain/6)*0.1,4.5+kit.direct_bonus())
		kit.count += n
		dry = 0 if n else dry+1
		if n:
			chain = mini(24,chain+1)
			kit.record_intake(n,false)
		else:
			chain = maxi(0,chain-2)
	if field.live_count > field.total/100:
		marks.append("STUCK at %s target %s left %d" % [p,target,field.live_count])
