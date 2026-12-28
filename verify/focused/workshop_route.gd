extends "res://verify/focused/first_routes.gd"
## Matched, staged field traces. Only the two held-input passes consume simulated
## time. Station returns, shopping, aiming and route placement are instantaneous.
const LEG_TICKS := 240
const WALLET := 200000

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	t = Fixture.new("workshop-route")
	_probe.call_deferred()

func _fit(g: Game, upgraded: bool) -> bool:
	for id: String in Tour.UPGRADE_IDS:
		if id != "motor" and not upgraded:
			continue
		var price := g.tour.upgrade_cost(id)
		var before := g.tour.cash
		_tap(KEY_B)
		var row := g.overlay.find_child("Upgrade_"+id,true,false) as Button
		if not t.check(g.shopping and row!=null and row.is_visible_in_tree() and not row.disabled,"B opens "+id):
			return false
		row.pressed.emit()
		if not t.check(g.playing and not g.shopping and g.tour.upgrade_level(id)==4 and g.tour.cash==before-price,"fit "+id+" IV"):
			return false
	return true

func _trace(path: String, stage: int, upgraded: bool) -> int:
	var a := Tour.new()
	a.root = path
	a.stage = stage
	a.rank = 5
	a.skills = [2,1,2]
	a.medals = (1<<stage)-1
	a.cash = WALLET
	a.motor = 3
	if upgraded:
		for id in a.upgrades:
			a.upgrades[id] = 3
	if not t.check(a.save({}),"seed profile"):
		return 0
	var g := Game.new()
	g.origin_path = path
	g.automated = true
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	g.eye.position = Vector3(0,1.64,8)
	if not t.check(g.playing and g.ready_to_save and g._near_station() and g.charge==0,"start at station without Q credit") or not _fit(g,upgraded):
		g.free()
		return 0
	var wallet := g.tour.cash
	var attempts := 0
	var hits := 0
	var casts := 0
	var burst_taken := 0
	var first_q := -1
	for leg in 2:
		_primary(true)
		for tick in LEG_TICKS:
			var p := Vector2(-4.6 if leg==0 else 6.5,6.0-3.4*tick*DT)
			g.eye.position = Vector3(p.x,1.64+g.field.footing(p),p.y)
			g.eye.rotation = Vector3(-1.12,0,0)
			var before := g.tour.removed
			var cooldown := g.cooldown
			g._physics_process(DT)
			attempts += int(g.cooldown>cooldown)
			hits += int(g.tour.removed>before)
			if g.charge>=g._charge_cost() and g.pulse_time<=0:
				before = g.tour.removed
				_tap(KEY_Q)
				if g.tour.removed>before:
					if not casts:
						first_q = leg*LEG_TICKS+tick+1
					casts += 1
					burst_taken += g.tour.removed-before
		_primary(false)
		t.check(g.playing and not g.finds.current,"uninterrupted pass")
		g.eye.position = Vector3(0,1.64,8)
		var due := g.tour.pending_cash()
		var balance := g.tour.cash
		_tap(KEY_E)
		t.check(due>0 and g.tour.bin==0 and g.tour.cash==balance+due,"E settles the leg")
		t.check(g.transfer_boost==(8.0 if upgraded else 0.0),"transfer bonus matches Easy Empty")
	var taken := g.tour.removed
	var tenths := (taken/1000)*(14 if upgraded else 10)
	t.check((g.tour.cash-wallet)*10+g.tour.tip_tenths==tenths,"exact paid total")
	t.check(g.playing and hits>0 and hits<=attempts and casts>0 and burst_taken<taken and g.field.live_count+taken==a.total(),"held sweep and charged Q conserve paper")
	var resumed := Tour.new()
	t.check(resumed.restore(path) and resumed.cash==g.tour.cash and resumed.removed==taken and resumed.bin==0 and resumed.upgrades==g.tour.upgrades,"settled sales and gear survive reload")
	print("WORKSHOP_ROUTE ",JSON.stringify({"room":Tour.NAMES[stage],"profile":"full_IV" if upgraded else "motor_IV",
		"seed":a.seed_value(),"simulated_s":2*LEG_TICKS*DT,"attempts":attempts,"productive_primary":hits,
		"successful_q":casts,"first_q_tick":first_q,"q_taken":burst_taken,"taken":taken,"clear_fraction":float(taken)/a.total(),
		"paid":g.tour.cash-wallet,"spent":WALLET-wallet}))
	g.sound.stop_all()
	g.free()
	return taken

func _probe() -> void:
	var folder := Fixture.arg("save-dir")
	var base := folder.path_join("workshop-route")
	if folder.is_empty() or DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(base)!=OK:
		quit(2)
		return
	for stage in [5,6,7]:
		var stock := _trace(base.path_join("%d-stock"%stage),stage,false)
		await process_frame
		var full := _trace(base.path_join("%d-full"%stage),stage,true)
		t.check(stock>0 and full>stock,"upgraded yield improves on "+Tour.NAMES[stage])
		await process_frame
	# Drain the final mixer buffers before tearing down the Dummy driver.
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
