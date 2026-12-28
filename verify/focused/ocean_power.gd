extends "res://verify/focused/ocean_route.gd"
## Earn the Ocean mail sale once, then compare the same approach and thirty
## successful primary pulls on either side of the actual Shockwave II debit.
const PROBE := Vector2(-6.2,-4.2)

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("ocean-power")
	_power_route.call_deferred()

func _shop_row(g: Game, id: String) -> bool:
	if g.tour.stage==2 and id=="shock" and not _retain(g,"before-shock"):
		return false
	return super._shop_row(g,id)

func _charge_route(g: Game, tier: int) -> Dictionary:
	var cost := 32-2*tier
	if not t.check(g.tour.stage==2 and g.tour.upgrade_level("shock")==tier and g.charge==0
		and g.tour.bin==0 and g.tour.removed==1200000 and g._charge_cost()==cost,"restore after mail sale"):
		return {}
	ticks = 0
	pulls = 0
	empty = 0
	walked_m = 0.0
	if not _travel(g,PROBE):
		return {}
	var start := ticks
	var ready := -1
	var hits := 0
	_primary(true)
	for frame in 480:
		if hits==30 or not g.playing:
			break
		if moving or g.cooldown<=DT+0.000001:
			var target := g.field.nearest(g.eye.position)
			_look_at(g,target)
			_forward(target.distance_to(g.eye.position)>3.0)
		var previous := g.tour.removed
		_advance_tick(g)
		if g.tour.removed>previous:
			hits += 1
		if g.charge>=cost and ready<0:
			ready = ticks-start
			t.check(hits==cost,"charge only after the expected number of hits")
	_primary(false)
	_forward(false)
	if not t.check(hits==30 and ready>0 and g.charge==cost,"both sides hold thirty successful pulls before Q"):
		return {}
	_tap(KEY_F)
	var before := g.tour.removed
	var hash_before := str(g.field.snapshot().columns).sha256_text()
	var stance := g.eye.transform
	var cap := g.tour.power(g.chain)*(8+4*tier)
	_tap(KEY_Q)
	var taken := g.tour.removed-before
	var radius := 3.6+0.35*tier
	t.check(taken>0 and taken<=cap and g.field.last_take==taken and g.charge==0
		and g.tour.removed+g.field.live_count==g.tour.total(),"Q pickup and charge agree with field")
	t.check(is_equal_approx(g.pull_radius,radius) and is_equal_approx(g.encore.radius,radius),"brush and light match the purchased radius")
	t.check(g.iris.visible and g.iris.mat.get_shader_parameter("tier")==tier
		and is_equal_approx(g.iris.duration,0.66 if tier==1 else 0.76),"correct ring tier and lifetime")
	var clip := g.void_synth.ability.stream
	t.check(g.void_synth.ability.playing and clip==g.void_synth.SHOCKS[tier],"matching seal sound dispatched on Dummy")
	t.check(g.view.flying>0 and g.view.flying<=g.view.CAP,"bounded intake flights")
	var report := {"tier":tier,"cash":g.tour.cash,"ready_tick":ready,"attempts":pulls,"misses":empty,
		"charge_pulls":cost,"q_tick":ticks-start,"hash":hash_before,"stance":str(stance),"taken":taken,"cap":cap,
		"radius":g.pull_radius,"ring_s":g.iris.duration,"flights":g.view.flying,"clip":clip.resource_path if clip else ""}
	_tap(KEY_Q)
	t.check(g.tour.removed==before+taken,"no second payout or collection from an immediate repeat")
	if not _travel(g,START):
		return {}
	var due := g.tour.pending_cash()
	var cash := g.tour.cash
	_tap(KEY_E)
	_tap(KEY_E)
	var disk := Tour.new()
	t.check(due>0 and g.tour.cash==cash+due and disk.restore(g.origin_path) and disk.cash==g.tour.cash and disk.bin==0
		and disk.tip_tenths==g.tour.tip_tenths and disk.upgrade_level("shock")==tier
		and disk.removed==g.tour.removed and disk.saved_field.columns==g.field.snapshot().columns,"one post-cast payout persists with exact columns")
	report.paid = due
	print("OCEAN_POWER ",JSON.stringify(report))
	return report

func _power_route() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("ocean-power")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	set_meta("tour_settings",{"volume":0.75,"low_graphics":false,"sensitivity":1.0})
	var earned := path.path_join("earned")
	if _earn(earned):
		await process_frame
		var g := _open_gallery(earned)
		var ok := _winter_clear(g) and _mail(g)
		g.free()
		if t.check(ok,"fork before and after paid upgrade"):
			await process_frame
			g = _open_gallery(path.path_join("before-shock"))
			var first := _charge_route(g,1)
			g.free()
			await process_frame
			g = _open_gallery(earned)
			var second := _charge_route(g,2)
			g.free()
			if t.check(not first.is_empty() and not second.is_empty(),"complete both routes"):
				t.check(first.cash-second.cash==900 and first.hash==second.hash and first.stance==second.stance and first.q_tick==second.q_tick,
					"matched paper, camera, cadence and exact purchase delta")
				t.check(second.ready_tick<first.ready_tick and second.taken>first.taken and second.clip!=first.clip,
					"the upgrade earns Q sooner, takes more and plays a distinct sound")
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
