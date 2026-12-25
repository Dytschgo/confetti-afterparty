extends SceneTree
## Counterfactual left-click routes, not a player study or a hardware benchmark.
## All time is modeled. Real Tour actions decide bag limits, prices, resets and medals.
const Fixture = preload("res://verify/focused/fixture.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
const PULSE_S := 0.10
const PROMOTIONS := [0,2,1,0,2]
const TOTAL_ROUTE := 414_000_000
var t := Fixture.new("tour-pacing")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	print("PACING assumptions ",JSON.stringify({
		"unit":"modeled seconds, no wall-clock samples", "tool":"primary only",
		"pulse_s":PULSE_S,"branch_order":PROMOTIONS,"flow":"six hits per step, reset on travel or reposition",
		"fill":"fraction of pulse power yielding scraps, before bag and target clamp",
		"tail":"last 3% of full room only", "travel":"20 m per manual deposit or workshop visit at walk speed, movement during sweeps overlaps",
		"transfer_s":2.0,"motor_selection_s":7.0,"door_walk_m":18.0,
		"upgrades":"buy all affordable tiers at bag-full boundaries, visit after automatic transfers only to buy",
		"excluded":"secondary, shockwave, optional detours, found keys, mastery spending, loading, breaks and non-tour modes"}))
	_sample()
	var regular := {"hits":26,"reposition_s":2.1,"fill":0.68,"tail":0.18,"search_s":55.0,"decision_s":25.0}
	var casual := {"hits":15,"reposition_s":2.8,"fill":0.50,"tail":0.10,"search_s":100.0,"decision_s":45.0}
	var fluent := {"hits":65,"reposition_s":1.5,"fill":0.90,"tail":0.34,"search_s":25.0,"decision_s":12.0}
	var regular_s := _route("five_promotions",regular,true,false)
	var perfect_s := _route("all_medals",regular,true,true)
	var slow_s := _route("leisurely",casual,true,false)
	var fast_s := _route("fluent",fluent,true,false)
	var skip_s := _route("skip_all_promotions",regular,false,false)
	t.check(perfect_s >= regular_s and slow_s > regular_s and regular_s > fast_s,"model separates effort and duty cycles")
	t.check(skip_s > regular_s,"retaining motor without promotions costs time")
	t.finish(self)

func _sample() -> void:
	# Independent spatial sanity check. Dense opening sweeps cannot predict the last scrap.
	var tour := Tour.new()
	for stage in Tour.LAST+1:
		var field := Field.new()
		if not t.check(field.setup(tour.total(),tour.seed_value(),{},true,true),"build actual opening field %d" % stage):
			return
		var power := 0
		var removed := 0
		var chain := 0
		for i in 24:
			var p := Vector2(4.6*sin(i*0.12),5.4-i*0.18)
			var eye := Vector3(p.x,1.64+field.footing(p),p.y)
			var direction := -Basis.from_euler(Vector3(-1.04,0.12*cos(i*0.1),0)).z
			var budget := tour.power(chain)
			var count := field.pull(eye,direction,budget,tour.radius()+floori(chain/6.0)*0.10,tour.reach())
			if count > 0:
				chain += 1
			power += budget
			removed += count
		t.check(removed > 0 and removed <= power and field.live_count+removed == tour.total(),"opening sample conservation %d" % stage)
		print("PACING field_sample ",JSON.stringify({"room":Tour.NAMES[stage],"motor":0,"rank":tour.rank,"hits_or_misses":24,"taken":removed,"offered":power,"yield_fraction":float(removed)/power}))
		# Advance the sample fixture independently of the economic routes below.
		tour.stage += 1
		if stage < PROMOTIONS.size():
			tour.rank += 1
			tour.skills[PROMOTIONS[stage]] += 1

func _route(label: String, policy: Dictionary, promote: bool, perfect: bool) -> float:
	print("PACING policy ",label," ",JSON.stringify(policy))
	var tour := Tour.new()
	var elapsed := 0.0
	var active_total := 0.0
	var taken_total := 0
	var longest := 0.0
	var bottleneck := ""
	for stage in Tour.LAST+1:
		var branch: int = PROMOTIONS[stage] if promote and stage < PROMOTIONS.size() else -1
		var target := tour.total() if perfect else (tour.prestige_target() if branch >= 0 else tour.quota())
		var wallet := tour.cash
		var spent := 0
		var purchases: Array[int] = []
		var pulses := 0
		var chain := 0
		var streak := 0
		var stops := 0
		var travel := 0.0
		var reposition := 0.0
		var deposits := 0
		while tour.removed < target:
			var fill: float = policy.tail if tour.removed >= tour.total()*0.97 else policy.fill
			var amount := mini(maxi(1,floori(tour.power(chain)*fill)),mini(target-tour.removed,tour.capacity()-tour.bin))
			if not tour.collect(amount) or pulses > 2_000_000:
				t.check(false,"stalled %s stage %d" % [label,stage])
				return -1.0
			chain = mini(chain+1,24)
			pulses += 1
			streak += 1
			var arrived := tour.removed == target
			if arrived or tour.bin == tour.capacity():
				deposits += 1
				tour.unload()
				var visit: bool = tour.skills[2] != 2
				while not arrived and tour.motor < 4 and tour.cash >= tour.cost():
					var price := tour.cost()
					if not tour.upgrade():
						t.check(false,"affordable motor refused")
						return -1.0
					purchases.append(tour.removed)
					spent += price
					visit = true
				if visit:
					stops += 1
					travel += 20.0/3.4+2.0
					chain = 0
					streak = 0
					continue
			if not arrived and streak >= int(policy.hits):
				reposition += float(policy.reposition_s)
				chain = 0
				streak = 0
		var active := pulses*PULSE_S
		var search := float(policy.search_s) if target == tour.total() else 0.0
		var decisions := float(policy.decision_s)+purchases.size()*7.0
		var seconds := active+travel+reposition+search+decisions+18.0/3.4
		if seconds > longest:
			longest = seconds
			bottleneck = Tour.NAMES[stage]
		elapsed += seconds
		active_total += active
		taken_total += target
		print("PACING room ",JSON.stringify({"route":label,"room":Tour.NAMES[stage],"rank":tour.rank,"taken":target,"pulses":pulses,
			"active_s":active,"move_s":travel+reposition+18.0/3.4,"search_s":search,"decision_s":decisions,"modeled_s":seconds,
			"station_visits":stops,"deposits":deposits,"bought_at":purchases,"spent":spent,"exit_cash":tour.cash}))
		t.check(tour.removed == target and tour.bin == 0 and tour.cash+spent-wallet == floori(target/1000.0),"%s totals in %s" % [label,Tour.NAMES[stage]])
		if stage < Tour.LAST and not t.check(tour.advance(branch),"%s travel after %s" % [label,Tour.NAMES[stage]]):
			return -1.0
	t.check(tour.rank == (5 if promote else 0) and tour.removed == tour.total(),"complete %s" % label)
	if perfect:
		t.check(taken_total == TOTAL_ROUTE and tour.stars() == 9,"all nine medals and full piece count")
	var verdict := "under" if elapsed < 7200 else ("over" if elapsed > 10800 else "within")
	print("PACING estimate ",JSON.stringify({"route":label,"minutes":elapsed/60.0,"target_120_180_min":verdict,
		"longest_room":bottleneck,"longest_min":longest/60.0,"active_fraction":active_total/elapsed,"removed":taken_total}))
	return elapsed
