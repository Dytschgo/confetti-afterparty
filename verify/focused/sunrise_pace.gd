extends "res://verify/focused/orbital_pace.gd"
## Minutes in the Sunrise Ballroom, worked out by a paced player on the real
## floor, kit, bag, prices, skills and portraits. A model, not a playtest: its
## first job is to compare the hall before and after a change.
##   godot --headless --audio-driver Dummy --path . --script res://verify/focused/sunrise_pace.gd -- [--seed=7] [--hand=0.62] [--before]
## --before plays the hall as it was until 24 December 2026.
const Hunt = preload("res://game/campaign/portrait_hunt.gd")
const DOOR := Vector2(-7.4,9.2)
const HANG := Vector2(16.25,0)
const Slide = preload("res://game/scale/paper_slide.gd")
var slide: Slide
var slid := 0
var cuts := []
const TICK := 0.05
var before := false
var hung := 0
var found := 0
var trips := 0
var sites: Array = []

func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	before = Fixture.flag("before")
	old_prices = Fixture.flag("old-prices")
	hand = float(Fixture.arg("hand","0.62"))
	kit = Kit.new(true)
	for total in [520,1500]:
		for i in 10:
			kit.cash += total/10*kit.cents_per_piece()/100
			_shop()
	field = Field.new()
	if not field.setup_hall(0,0,_first_save(),true,true):
		printerr("FAIL field")
		quit(1)
		return
	_fill()
	if not before:
		slide = Slide.new()
		slide.setup(field)
		t += 3.0 # A look at the sun on the way in.
	sites = _sites()
	print("PACE arrive ",_gear())
	_ballroom()
	for i in 3:
		# The door also wants the pictures the last scraps lay on.
		if not hung & (1 << i):
			_skip(9.0/kit.walk_mps()+_gallery_trip(sites[i])*0.5+_hang_seconds())
			hung |= 1 << i
			marks.append("late%s" % "ABC"[i])
	print("PACE cuts ",cuts)
	print("PACE minutes=%.2f trips=%d %s" % [t/60.0,trips," ".join(marks)])
	print("PACE leave ",_gear()," slides=",slid)
	quit()

## Before the change: every column full, laid out by recipe 2.
func _first_save() -> Dictionary:
	if not before:
		return {}
	var fresh = Field.new()
	fresh.setup_hall(0,0,{},true,true)
	var save: Dictionary = fresh.snapshot()
	var bare := PackedByteArray()
	bare.resize(fresh.cell_count*2)
	save.columns = Marshalls.raw_to_base64(bare)
	save.live = 0
	save.fringe = Field.FRINGE
	return save

func _fill() -> void:
	for c in field.cell_count:
		field.remaining[c] = field.first[c+1]-field.first[c]
	field.live_count = field.total

func _sites() -> Array:
	return Hunt.SITES

func _bare(at: Vector2) -> bool:
	for row in range(-4,5):
		for col in range(-4,5):
			if field.height(at+Vector2(col,row)*Field.PITCH) > 0.0:
				return false
	return true

## Out through the nearer arch, along the runner, and back.
func _gallery_trip(p: Vector2) -> float:
	var arch := Vector2(12.0,8.8 if p.y >= 0.0 else -8.8)
	return 2.0*(p.distance_to(arch)+4.3+6.5)/kit.walk_mps()

func _sale(p: Vector2) -> void:
	trips += 1
	_skip(maxf(0.0,p.distance_to(Vector2(0,8.6))-Station.RANGE)/kit.sprint_mps()+kit.unload_seconds()+0.8)
	kit.unload()
	var had := kit.levels.duplicate()
	var skills := DISC.map(func(id): return kit.level(id))
	_shop()
	if kit.levels != had or skills != DISC.map(func(id): return kit.level(id)):
		_skip(7.0)
	for i in DISC.size():
		if kit.level(DISC[i]) > skills[i]:
			marks.append("%s%d=%.2f(%d%%)" % [DISC[i],kit.level(DISC[i]),t/60.0,100-100*field.live_count/field.total])

func _reach() -> float:
	return 4.5+kit.direct_bonus()

func _ballroom() -> void:
	seed(int(Fixture.arg("seed","7")))
	var p := DOOR
	var target := Vector2.INF
	var look := 0.0
	var chain := 0
	var ready := {}
	var stamina := kit.sprint_seconds()
	var pulse := 0.0
	var dry := 0
	var tick := 0
	while field.live_count and t < 900.0:
		t += TICK
		tick += 1
		kit.belt.tick(TICK)
		if slide:
			var keep: Array[Vector2] = []
			for i in 3:
				if found & ~hung & (1 << i):
					keep.append(sites[i])
			slide.eye = p
			slid += 1 if slide.advance(TICK,keep) else 0
		if tick%10 == 0:
			for i in 3:
				if not found & (1 << i) and _bare(sites[i]):
					found |= 1 << i
					marks.append("found%s=%.2f" % ["ABC"[i],t/60.0])
			# Most players take a print to its wall when they see it.
			var carried := found & ~hung
			if carried:
				_skip(p.distance_to(sites[int(log(carried)/log(2.0)+0.01)])/kit.walk_mps()+0.6+_gallery_trip(p)+_hang_seconds())
				hung |= carried
				marks.append("hung%d=%.2f" % [hung,t/60.0])
		if kit.count >= kit.capacity():
			_sale(p)
			p = Vector2(0,7.0)
			target = Vector2.INF
			chain = 0
		if field.live_count <= field.total/100:
			t += 2.6
			field.gather(Vector3(p.x,1.6,p.y),field.live_count)
			break
		look -= TICK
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
			stamina -= TICK
			var speed := kit.sprint_mps() if stamina > 0.0 else kit.walk_mps()
			if stamina < -3.0:
				stamina = kit.sprint_seconds()
			p = p.move_toward(target,speed*TICK)
		pulse -= TICK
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
					if cuts.size() < 4: cuts.append("%s %d of a %d bag, power %d" % [id,got,kit.capacity(),_power(id,chain)])
					if slide: slide.notice()
					kit.count += got
					space -= got
					_after_pull()
					break
		if kit.belt.ready("overdrive"):
			kit.belt.activate("overdrive")
		if space > 0 and t >= ready.get("shock",0.0) and kit.belt.charge >= kit.belt.charge_cost():
			var got := field.pull(eye,ray,mini(kit.shock_power({"chain":chain}),space),kit.shock_reach(),_reach())
			if got:
				ready["shock"] = t+kit.belt.shock_rest()
				kit.belt.charge = 0
				kit.count += got
				space -= got
				_after_pull()
		if space <= 0:
			continue
		var n := field.pull(eye,ray,mini(kit.ordinary_limit(kit.power(chain)),space),kit.sweep_radius()+mini(4,chain/6)*0.1,_reach())
		kit.count += n
		dry = 0 if n else dry+1
		if n:
			chain = mini(24,chain+1)
			kit.record_intake(n,false)
			_after_pull()
		else:
			chain = maxi(0,chain-2)

## Two turns, the key, and a look at the picture while the line is spoken.
func _hang_seconds() -> float:
	return 3.0 if before else 5.0

func _after_pull() -> void:
	pass
