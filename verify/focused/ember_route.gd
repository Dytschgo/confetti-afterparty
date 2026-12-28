extends "res://verify/focused/harvest_route.gd"
## Fresh Tour through the final promotion, optional Mastery, then ordinary
## room transfers. Real station sales, W movement, assisted aim and Q casts.

var tracked: Game
var seals := []
var key_casts := []
var key_attempts := 0
var partial_casts := []
var lit := 0
var station_tick := -1
var gated := false
var moving_casts := false
var comparison := []
var openings := []

func _record_opening() -> void:
	var boundary := tracked.field.open_min_z
	if boundary==0.0 or (not openings.is_empty() and openings.back().boundary==boundary):
		return
	openings.append({"tick":ticks,"boundary":boundary,"left":tracked.field.live_count})

func _record_seals(source: String) -> void:
	var mask := tracked.forge.mask
	if mask==lit:
		return
	seals.append({"tick":ticks,"mask":mask,"left":tracked.field.live_count,"source":source,"charge":tracked.charge})
	if gated and mask==7:
		t.check(tracked.charge>=tracked._charge_cost(),"a Night Key shot is ready after the final seal")
	lit = mask

func _tap(code: Key) -> void:
	if code!=KEY_Q or tracked==null:
		super._tap(code)
		return
	var lights := tracked.forge.count_lit()
	var ready := lights==3
	var before := tracked.field.live_count
	super._tap(code)
	_record_seals("Q")
	if ready:
		key_attempts += 1
	if ready and before>tracked.field.live_count:
		t.check(is_equal_approx(tracked.pull_radius,6.0),"confirmed Night Key radius")
		key_casts.append({"tick":ticks,"taken":before-tracked.field.live_count,"walking":Input.is_physical_key_pressed(KEY_W)})
	elif gated and lights>0 and before>tracked.field.live_count:
		t.check(is_equal_approx(tracked.pull_radius,5.0+lights/3.0),"partial radius earned before the cast")
		partial_casts.append({"tick":ticks,"lights":lights,"radius":tracked.pull_radius,"taken":before-tracked.field.live_count})

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("ember-route")
	_ember_route.call_deferred()

func _advance_tick(g: Game) -> void:
	# The inherited sweep aims and presses W before advancing the tick.
	# Only add a cast on those moving ticks. Stationary Q, walking and
	# primary cadence stay exactly the same as in the control runs.
	if (moving_casts and tracked!=null and moving and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			and g.charge>=g._charge_cost() and g.pulse_time<=0):
		var distance := g.field.nearest(g.eye.position).distance_to(g.eye.position)
		if distance<=g.tour.reach():
			var before := g.tour.removed
			var mask := g.forge.mask
			_tap(KEY_Q)
			bursts += int(g.tour.removed>before)
			print("MOVING_Q ",JSON.stringify({"gated":gated,"tick":ticks,"mask_before":mask,
				"distance":distance,"taken":g.tour.removed-before,"left":g.field.live_count}))
	# Aurora requires the last scrap. Its quota and clear occur together.
	if not g.tour.full_clear_only():
		super._advance_tick(g)
		if tracked!=null:
			_record_seals("primary")
			if gated:
				_record_opening()
			# A small bay can run out of targets while the partition is
			# still lifting. Do not hand an infinite target to mouse look.
			if gated and g.field.live_count and lit!=7 and not g.field.nearest(g.eye.position).is_finite():
				_forward(false)
				for frame in 70:
					super._advance_tick(g)
					_record_opening()
					if g.field.nearest(g.eye.position).is_finite():
						break
				t.check(g.field.nearest(g.eye.position).is_finite(),"a target opens after the lift")
		return
	_step(g)
	if g.finds.current:
		_inspect(g)
	if clear_tick<0 and not g.field.live_count:
		clear_tick = ticks
		quota_tick = ticks

func _mastery_button(g: Game, method: StringName, args: Array) -> bool:
	for b: Button in g.overlay.find_children("*","Button",true,false):
		if b.disabled or not b.is_visible_in_tree():
			continue
		for link in b.pressed.get_connections():
			var fn: Callable = link.callable
			if fn.get_object()==g and fn.get_method()==method and fn.get_bound_arguments()==args:
				b.pressed.emit()
				return true
	return false

func _spend_stars(g: Game, branches: Array) -> bool:
	_tap(KEY_ESCAPE)
	if not t.check(_mastery_button(g,&"_mastery",[]),"enter mastery from pause"):
		return false
	for branch: int in branches:
		var stars := g.tour.stars()
		var prev := int(g.tour.elite[branch])
		var disk := Tour.new()
		if not t.check(stars>0 and _mastery_button(g,&"_learn",[branch]) and g.tour.stars()==stars-1
			and g.tour.elite[branch]==prev+1 and disk.restore(g.origin_path) and disk.elite==g.tour.elite,
			"spend and save one earned point in "+Tour.ELITE[branch]):
			return false
	_tap(KEY_ESCAPE)
	_tap(KEY_ESCAPE)
	return t.check(g.playing and g.tour.stars()==0,"return with all earned points invested")

func _retain_late(g: Game, label: String) -> bool:
	var path := g.origin_path.get_base_dir().path_join(label)
	if not g._checkpoint() or not _fork(g.origin_path,path):
		return false
	var d := Tour.new()
	print("EMBER_SAVE ",label," ",[ticks,g.tour.stage,g.tour.removed,g.tour.cash,g.tour.motor,g.tour.medals,g.tour.elite,g.tour.upgrades])
	return t.check(d.restore(path) and d.generation==g.tour.generation and d.stage==g.tour.stage and d.rank==5
		and d.removed==g.tour.removed and d.bin==0 and d.cash==g.tour.cash and d.tip_tenths==g.tour.tip_tenths
		and d.upgrades==g.tour.upgrades and d.motor==g.tour.motor and d.medals==g.tour.medals
		and d.skills==[2,2,1] and d.elite==g.tour.elite and (d.saved_field.is_empty() if d.removed==0 else d.saved_field.columns==g.field.snapshot().columns),
		"retained earned "+label)

func _late_sale(g: Game) -> bool:
	if not _travel(g,START) or not g._near_station():
		return false
	station_tick = ticks
	var before := g.tour.cash
	var due := g.tour.pending_cash()
	var units := g.tour.removed/1000 - (g.tour.removed-g.tour.bin)/1000
	var tenths := units*(10+int(g.tour.upgrades.tips))+g.tour.tip_tenths
	_tap(KEY_E)
	_advance_tick(g)
	_tap(KEY_E)
	deposited += due
	trips += 1
	return t.check(due>0 and due==tenths/10 and g.tour.cash==before+due and g.tour.tip_tenths==tenths%10 and g.tour.bin==0,
		"sale %d applies current Tip Jar once"%trips)

func _late_clear(g: Game, stage: int) -> bool:
	_reset_trace()
	deposited = 0
	trips = 0
	spent = 0
	var initial := g.tour.cash
	var aurora := stage==5
	if not t.check(g.playing and g.tour.stage==stage and g.tour.rank==5 and g.tour.skills==[2,2,1]
		and g.tour.medals==(1<<stage)-1 and g.tour.machine()==stage and g.field.live_count==Tour.TOTALS[stage]
		and g.tour.bin==0 and g.tour.removed==0 and g.tour.upgrades.shock==4,"fresh earned "+Tour.NAMES[stage]):
		return false
	if aurora:
		if not t.check(initial==0 and g.tour.motor==0 and g.aurora_show.tier==0 and g.tour.stars()==5,"earned Aurora reload") or not _spend_stars(g,[1,1,1,2,2]):
			return false
	else:
		if not t.check(g.tour.elite==[1,3,2] and g.tour.motor==4 and g.tour.upgrades.values().min()==4
			and g.forge.mask==0 and is_equal_approx(g._shock_radius(),5.0),"keep cash, kit and mastery into Foundry"):
			return false
		if not t.check((g.foundry_bays!=null)==gated,"Foundry layout matches isolated opt-in"):
			return false
		tracked = g
		seals = []
		openings = []
		key_casts = []
		key_attempts = 0
		partial_casts = []
		lit = 0
	var orders := ["motor","motor","motor","motor","tips","tips","wide","empty"] if aurora else []
	for i in 8:
		if not g.field.live_count:
			break
		if not _sweep_bag(g) or not _late_sale(g):
			return false
		while not orders.is_empty() and g.tour.cash>=g.tour.upgrade_cost(orders.front()):
			var id: String = orders.pop_front()
			spent += g.tour.upgrade_cost(id)
			if not _shop_row(g,id):
				return false
		if aurora and i==0 and not _retain_late(g,"aurora-workshop"):
			return false
	var bonus := g.lost_key.value if g.field.lost_key else 0
	if not t.check(orders.is_empty() and g.tour.upgrades.values().min()==4 and g.tour.cash==initial+deposited+bonus-spent
		and g.tour.bin==0 and g.tour.removed==g.tour.total() and g.tour.medals==(2<<stage)-1 and g.tour.stars()==1
		and bursts>0 and quota_tick>0 and clear_tick>=quota_tick,"full clear, earned purchases, new medal and exact balance"):
		return false
	if aurora:
		if not t.check(g.aurora_show.tier==5 and quota_tick==clear_tick,"all five aurora bands and full-clear gate"):
			return false
	elif not t.check(g.forge.mask==7 and is_equal_approx(g._shock_radius(),6.0) and clear_tick>quota_tick,"all brass seals and one extra metre"):
		return false
	if not _spend_stars(g,[0]) or not _retain_late(g,"aurora-perfect" if aurora else "ember-perfect"):
		return false
	if not _travel(g,Vector2(0,-8.5)) or not g._at_gate():
		return false
	var balance := g.tour.cash
	var elite := g.tour.elite.duplicate()
	if not aurora:
		tracked = null
		var volume := 0
		var walking_volume := 0
		for cast in key_casts:
			volume += cast.taken
			if cast.walking:
				walking_volume += cast.taken
		t.check(deposited==56000 and trips==1,"one exact 40M sale with Tip Jar IV")
		if moving_casts:
			t.check(walking_volume>0,"productive 6 m Night Key cast while walking")
		else:
			t.check(walking_volume==0,"stationary control casts only while stopped")
		var partial := 0
		for cast in partial_casts:
			partial += cast.taken
		if gated:
			t.check(seals.size()==3 and seals[0].mask==1 and seals[1].mask==3 and seals[2].mask==7,
				"open the east and west partitions before the north seal")
			t.check(openings.size()==2 and openings[0].boundary==-4.0 and openings[1].boundary==Field.MIN_Z
				and seals.size()==3 and seals[0].tick<openings[0].tick and openings[0].tick<=seals[1].tick
				and seals[1].tick<openings[1].tick and openings[1].tick<=seals[2].tick,
				"each shutter opens after its seal and before the next seal")
		var report := {"gated":gated,"moving_casts":moving_casts,"walking_volume":walking_volume,
			"seals":seals,"key_attempts":key_attempts,"casts":key_casts,"volume":volume,
			"partial_casts":partial_casts,"partial_volume":partial,
			"openings":openings,"quota":quota_tick,"clear":clear_tick,"station":station_tick,"exit":ticks,
			"q":bursts,"walk_m":walked_m,"paid":deposited,"spent":spent,"cash":balance,"guest_key":bonus}
		comparison.append(report)
		print("EMBER_SEALS ",JSON.stringify(report))
	_tap(KEY_E)
	if not _continue_button(g,&"_confirm") or not _continue_button(g,&"_advance"):
		return false
	print("EMBER_CLEAR ",JSON.stringify({"room":stage,"quota":quota_tick,"clear":clear_tick,"exit":ticks,"q":bursts,"sales":trips,
		"paid":deposited,"spent":spent,"key":bonus,"cash":balance,"pulls":pulls,"misses":empty,"walk_m":walked_m}))
	return t.check(g.playing and g.tour.stage==stage+1 and g.tour.motor==4 and g.tour.cash==balance and g.tour.elite==elite
		and g.tour.upgrades.values().min()==4 and g.field.live_count==Tour.TOTALS[stage+1],"transfer intact without another prestige"
		) and _retain_late(g,"ember-start" if aurora else "tidal-start")

func _foundry_copy(base: String, label: String, use_bays: bool) -> bool:
	var fork := base.path_join(label)
	var path := fork.path_join("earned")
	if not t.check(DirAccess.make_dir_absolute(fork)==OK,"separate Foundry route "+label) or not _fork(base.path_join("ember-start"),path):
		return false
	gated = use_bays
	if gated:
		var marker := FileAccess.open(path.path_join("foundry-bays.opt-in"),FileAccess.WRITE)
		if not t.check(marker!=null,"opt in before loading the copied profile"):
			return false
		marker.close()
	var g := _open_gallery(path)
	var ok := _late_clear(g,6) and g.tour.stage==7 and g.foundry_bays==null
	g.free()
	return ok

func _bay_copy(base: String) -> bool:
	var ok := _foundry_copy(base,"moving-bays" if moving_casts else "bays",true)
	if not ok or comparison.size()!=2:
		return false
	var a: Dictionary = comparison[0]
	var b: Dictionary = comparison[1]
	print("EMBER_COMPARE ",JSON.stringify({"moving_casts":moving_casts,"clear_delta":b.clear-a.clear,"station_delta":b.station-a.station,
		"exit_delta":b.exit-a.exit,"walk_delta_m":b.walk_m-a.walk_m,"night_key_cast_delta":b.casts.size()-a.casts.size(),
		"night_key_volume_delta":b.volume-a.volume}))
	# Different walks can find a guest key on only one route. Its inspection
	# bonus is separate from the 40M paper sale in both ledgers.
	return t.check(a.paid==b.paid and a.spent==b.spent and a.cash-a.guest_key==b.cash-b.guest_key,
		"same full paper payout across both layouts")

func _ember_route() -> void:
	var folder := Fixture.arg("save-dir")
	var base := folder.path_join("ember-route")
	if folder.is_empty() or DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(base)!=OK:
		quit(2)
		return
	var path := base.path_join("earned")
	if not _earn(path):
		t.finish(self)
		return
	var balance := 0
	for step in 7:
		await process_frame
		var g := _open_gallery(path)
		var ok := false
		match step:
			0: ok = _winter_clear(g) and _mail(g) and _retain(g,"ocean-540")
			1: ok = _to_arena(g) and _stash(g,"arena-start") and _fund(g)
			2: ok = _finish_arena(g) and _wake(g)
			3: ok = _pavilion(g)
			4,5:
				ok = g.tour.cash==balance and _late_clear(g,step+1)
				balance = g.tour.cash
			6:
				ok = (g.playing and g.tour.stage==7 and g.tour.machine()==7 and g.tour.medals==127 and g.tour.elite==[2,3,2]
					and g.tour.skills==[2,2,1] and g.tour.motor==4 and g.tour.upgrades.values().min()==4 and g.tour.cash==balance
					and g.forge==null and is_equal_approx(g._shock_radius(),5.0) and g.field.live_count==70000000)
		g.free()
		if not t.check(ok,["Ocean earned","Arena earned","Orbital earned","Aurora earned","Ember earned","Tidal earned","Tidal reload and local seal bonus reset"][step]):
			break
	if t.failures==0:
		await process_frame
		t.check(_bay_copy(base),"repeat earned Foundry through Tidal in gated bays")
	if t.failures==0:
		await process_frame
		moving_casts = true
		comparison = []
		if t.check(_foundry_copy(base,"moving",false),"moving Q through original Foundry"):
			await process_frame
			t.check(_bay_copy(base),"moving Q through gated Foundry")
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
