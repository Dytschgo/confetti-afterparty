extends SceneTree
const Belt = preload("res://game/campaign/ability_belt.gd")
const Field = preload("res://game/scale/field.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_garden()
	_charges()
	_bursts()
	_reject()
	_field()
	print("FOCUSED ability-belt %s: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",message)

func _load(b: Belt, levels: Dictionary, elite := 0) -> Belt:
	var copy := Belt.new()
	var state: Dictionary = JSON.parse_string(JSON.stringify(b.snapshot()))
	check(copy.configure(levels,elite) and copy.restore(state), "reopen")
	check(JSON.parse_string(JSON.stringify(copy.snapshot())) == state, "identical saved state")
	return copy

func _garden() -> void:
	var b := Belt.new()
	check(b.configure({"find":1,"speed":2}) and b.slot("find").is_empty(), "Find is separate")
	for id in Belt.IDS:
		check(not b.ready(id) and not b.activate(id) and b.slot(id).fraction == 0, "locked "+id)
	check(not b.record_pull(98) and not b.record_pull(10,true), "locked has no charge")
	check(b.grant_garden() and not b.grant_garden() and b.charge == 0, "reserve first ride")
	b = _load(b,{})
	check(not b.grant_garden() and not b.ready("shock"), "resume while locked")
	var kit := {"shock":1}
	check(b.configure(kit) and b.charge == 30 and b.ready("shock"), "unlock releases one")
	check(b.configure(kit) and b.charge == 30 and not b.activate("shock"), "no activation until paid pull")
	check(not b.record_pull(0,true) and b.charge == 30, "miss or full bin")
	check(b.record_pull(1,true) and b.charge == 0, "take final single scrap")
	b = _load(b,kit)
	check(b.configure(kit) and b.charge == 0 and not b.grant_garden(), "no regrant after spend")
	var old := Belt.new()
	old.garden_claimed = true
	old = _load(old,{})
	check(old.configure(kit) and old.charge == 0 and not old.grant_garden(),"used legacy pass has no reserved reward")
	var c := Belt.new()
	c.configure(kit)
	check(c.grant_garden() and c.charge == 30 and not c.grant_garden(), "first ride with owned Q")
	check(Belt.new().configure({}), "fresh run")

func _charges() -> void:
	for level in range(1,5):
		for elite in 4:
			var b := Belt.new()
			var kit := {"shock":level}
			var cost := (16 if elite else 32) - 2 * level
			check(b.configure(kit,elite) and b.charge_cost() == cost, "Tour charge cost")
			check(b.shock_multiplier() == 8+4*level and is_equal_approx(b.shock_radius(),(5.0 if elite>=3 else 3.6)+level*0.35), "shop matches Q")
			for i in cost - 1:
				b.record_pull(500)
			check(not b.ready("shock") and b.slot("shock").pulls_needed == 1 and not b.record_pull(9,true), "one short")
			check(b.record_pull(1) and b.ready("shock") and b.slot("shock").fraction == 1.0, "one charge")
			check(b.grant_shock() == (elite >= 2) and not b.record_pull(1), "cap")
			check(b.slot("shock").charges == (2 if elite >= 2 else 1), "reservoir")
			check(b.record_pull(999,true) and not b.record_pull(1,true), "recovery blocks repeats")
			b.tick(0.3)
			var first := b.slot("shock")
			check(is_equal_approx(first.seconds,0.3) and is_equal_approx(first.fraction,0.5 if elite>=2 else 0), "both gates")
			b = _load(b,kit,elite)
			for frame in 18:
				b.tick(1.0/60)
			check(b.slot("shock").seconds == 0 and b.ready("shock") == (elite >= 2), "exact cooldown")

func _bursts() -> void:
	for level in range(1,5):
		var kit := {"overdrive":level, "magnet":level, "shock":level}
		var b := Belt.new()
		b.configure(kit)
		check(b.activate("overdrive") and not b.activate("overdrive") and b.activate("magnet"), "independent")
		var before := b.snapshot()
		for delta in [0.0,-1.0,NAN,INF]:
			b.tick(delta)
		check(before == b.snapshot() and not b.charge, "pause and idle grant no pickups")
		check(b.pull_limit(100) == 125+25*level and b.pull_limit(1)>1 and b.pull_limit(0)==0, "ordinary power")
		check(is_equal_approx(b.radius_bonus(),0.35+level*0.25), "brush")
		var duration := 3.0+level
		var cooldown := 20.0-level*2
		b.tick(duration/2)
		var data := b.slot("magnet")
		check(data.active and not data.ready and data.fraction==0.5 and data.seconds==cooldown+duration/2, "live meter")
		kit.overdrive = 4
		kit.magnet = 4
		check(b.configure(kit) and b.snapshot()==before_mid(level,duration/2), "upgrade preserves time")
		b = _load(b,kit)
		check(b.pull_limit(100) == 125+25*level and not b.activate("overdrive"), "resume paid tier")
		for frame in int(duration*30):
			b.tick(1.0/60)
		check(not b.slot("overdrive").active and b.pull_limit(100)==100 and b.radius_bonus()==0, "end of effect")
		b.tick(cooldown / 2)
		b = _load(b,kit)
		check(not b.activate("magnet") and is_equal_approx(b.slot("magnet").fraction,0.5), "reopen cooldown")
		b.tick(cooldown / 2)
		check(b.activate("magnet") and b.slot("magnet").active_seconds==7.0 and b.ready("overdrive"), "new tier after cooldown")
		b.tick(25)
		check(b.ready("magnet"), "single delta crossing both boundaries")

func before_mid(tier: int, delta: float) -> Dictionary:
	var b := Belt.new()
	b.configure({"overdrive":tier,"magnet":tier})
	b.activate("overdrive")
	b.activate("magnet")
	b.tick(delta)
	return b.snapshot()

func _reject() -> void:
	var b := Belt.new()
	b.configure({"overdrive":2,"magnet":1})
	b.activate("magnet")
	var before := b.snapshot()
	for patch in [{"version":true},{"garden":1},{"reserved":true},{"charge":1},{"recovery":-0.6},{"recovery":INF},{"timers":[]},{"fired":{}},
			{"timers":{"overdrive":0,"magnet":-1}},{"fired":{"overdrive":0,"magnet":2}},
			{"timers":{"overdrive":0,"magnet":0}},{"timers":{"overdrive":0,"magnet":NAN}}]:
		var bad := b.snapshot()
		bad.merge(patch,true)
		check(not b.restore(bad) and b.snapshot()==before, "malformed or locked state")
	# A wait saved under older, longer tables is cut to today's, never refused.
	var longer := b.snapshot()
	longer.merge({"recovery":99.0,"timers":{"overdrive":0,"magnet":99.0}},true)
	check(b.restore(longer) and b.snapshot()==before, "longer waits are cut")
	check(not b.configure({"overdrive":2,"magnet":1.5}) and not b.configure({"overdrive":1,"magnet":1}), "reject invalid or decreasing tier")
	check(not b.configure({"overdrive":2,"magnet":5}) and b.snapshot()==before, "no implicit downgrade")

func _sample(state: Dictionary, power: int, radius: float, space: int) -> Vector2i:
	var field := Field.new()
	check(field.setup(state.total,state.seed,state), "same pile")
	var center := Vector2(2.55,-0.45)
	var eye := Vector3(center.x,field.height(center)+1.64,center.y)
	var collected := field.pull(eye,Vector3.DOWN,mini(power,space),radius)
	var span := 0.0
	for k in range(0,field.taken.size(),3):
		span = maxf(span,field.centers[field.taken[k]].distance_to(center))
	check(state.live-field.live_count == collected, "conserved field")
	return Vector2i(collected,roundi(1000*span))

func _field() -> void:
	var field := Field.new()
	field.setup(3000000,4926,{},true,true)
	var state := field.snapshot()
	var stock := _sample(state,600,0.6,20000)
	var b := Belt.new()
	for level in range(1,5):
		b.configure({"shock":level})
		b.grant_shock()
		var got := _sample(state,600*b.shock_multiplier(),b.shock_radius(),20000)
		check(b.record_pull(got.x,true) and got.x == stock.x*(8+4*level), "uncapped Q multiplier")
		print("Q",level," collected ",got.x," vs ",stock.x)
		b.tick(0.6)
	b.configure({"shock":4,"overdrive":4,"magnet":4})
	check(_sample(state,600*b.shock_multiplier(),b.shock_radius(),700).x == 700, "bag limited")
	check(_sample(state,600*b.shock_multiplier(),0.03,20000).x < stock.x, "paper in brush limits take")
	b.activate("overdrive")
	check(_sample(state,b.pull_limit(600),0.6,20000).x == 1350, "overdrive actual")
	b.activate("magnet")
	var wide := _sample(state,b.pull_limit(600),0.6+b.radius_bonus(),20000)
	check(wide.x == 1350 and wide.y > stock.y, "magnet extends ordinary reach without extra credit")
	print("C+X IV ",wide," vs ",stock," [count, furthest mm]")
	# Recreate the reported 11k vs 17k scale at the same reticle. The
	# partially full bag is a controlled constraint, not a playtest replay.
	var aurora := Field.new()
	check(aurora.setup(100000000,5354,{},true,true),"Aurora")
	var snow := aurora.snapshot()
	var q := Belt.new()
	q.configure({"shock":3})
	var ordinary := _sample(snow,11000,0.85,300000)
	var power := 11000*q.shock_multiplier()
	var ample := _sample(snow,power,q.shock_radius(),300000)
	var nearly_full := _sample(snow,power,q.shock_radius(),17000)
	check(ordinary.x==11000 and ample.x==220000 and nearly_full.x==17000,"Q III depends on free space")
	print("Aurora stock / Q III / Q III with 17,000 space ", ordinary.x," / ",ample.x," / ",nearly_full.x)
