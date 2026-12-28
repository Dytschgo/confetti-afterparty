extends "res://verify/focused/first_routes.gd"
## Station keys, purchase callbacks and live ability input in fresh disposable saves.
## Funds and aiming poses are staged. Every pickup comes from the room's own field.
const START_CASH := 200000
const PRICES := {"motor":50,"wide":85,"speed":95,"bag":75,"tips":120,"empty":65,"shock":150}
const STEPS := [1,6,36,216]

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	t = Fixture.new("workshop-play")
	_run_shop.call_deferred()

func _open_shift(path: String) -> Game:
	var g := Game.new()
	g.origin_path = path
	g.automated = true
	root.add_child(g)
	g.set_physics_process(false)
	g.automated = false
	g.eye.position = Vector3(0,1.64,8)
	t.check(g.playing and g.ready_to_save and g._near_station(),"playable at the station")
	return g

func _aim_patch(g: Game, x: float, z: float) -> void:
	g.eye.position = Vector3(x,1.64+g.field.footing(Vector2(x,z)),z)
	g.eye.rotation = Vector3(-1.12,PI,0)

func _affordability(path: String) -> void:
	var starter := Tour.new()
	starter.root = path
	starter.cash = 150
	if not t.check(starter.save({}),"stage exact-price wallet"):
		return
	var g := _open_shift(path)
	_aim_patch(g,6,-5)
	_tap(KEY_B)
	g._buy_upgrade("shock")
	t.check(not g.shopping and g.playing and g.tour.cash==150,"no purchases away from station")
	g.eye.position = Vector3(0,1.64,8)
	_tap(KEY_B)
	g._buy_upgrade("shock")
	t.check(g.tour.cash==0 and g.tour.upgrade_level("shock")==1 and g.playing,"exact price buys first shockwave")
	_tap(KEY_B)
	var seq := g.tour.generation
	g._buy_upgrade("shock")
	t.check(g.shopping and g.tour.cash==0 and g.tour.generation==seq and g.tour.upgrade_level("shock")==1,"unaffordable purchase cannot debit or save")
	_tap(KEY_ESCAPE)
	t.check(g.playing and not g.shopping,"escape closes workshop")
	g.free()

func _buy_all(path: String) -> void:
	var starter := Tour.new()
	starter.root = path
	starter.cash = START_CASH
	if not t.check(starter.save({}),"stage workshop wallet"):
		return
	var g := _open_shift(path)
	var wallet := START_CASH
	for level in 4:
		for id: String in PRICES:
			_tap(KEY_B)
			if not t.check(g.shopping and not g.playing and g.overlay.visible,"B opens station for %s tier %d" % [id,level+1]):
				g.free()
				return
			var price := int(PRICES[id]) * ((1 << level) if id=="motor" else int(STEPS[level]))
			if id == "tips":
				price = [120,480,1920,7680][level]
			elif id == "shock":
				price = [150,900,5400,24000][level]
			t.check(g.tour.upgrade_cost(id)==price,"posted price matches tier")
			var seq := g.tour.generation
			var button := g.overlay.find_child("Upgrade_"+id,true,false) as Button
			if not t.check(button!=null and button.is_visible_in_tree() and not button.disabled,"live %s purchase row" % id):
				g.free()
				return
			button.pressed.emit()
			wallet -= price
			t.check(g.playing and not g.shopping and g.tour.cash==wallet and g.tour.generation==seq+1 and g.tour.upgrade_level(id)==level+1,"purchase resumes, debits and checkpoints once")
			g._buy_upgrade(id)
			t.check(g.tour.generation==seq+1 and g.tour.cash==wallet,"stale callback cannot double-spend")
	_tap(KEY_B)
	for id: String in PRICES:
		g._buy_upgrade(id)
		t.check(g.shopping and g.tour.cash==wallet and g.tour.upgrade_level(id)==4,"maxed %s leaves cash alone" % id)
	_tap(KEY_ESCAPE)
	g.free()
	g = _open_shift(path)
	t.check(g.tour.cash==wallet and wallet==75720 and g.tour.removed==0,"all 28 purchases persist at the expected total")
	for id: String in PRICES:
		t.check(g.tour.upgrade_level(id)==4,"restored %s" % id)
	t.check(g.tour.capacity()==800000 and is_equal_approx(g.tour.radius(),1.72),"bag and width stack with the installed motor")
	t.check(g.view.shock_tier==4 and is_equal_approx(g.view.pulse_interval,0.06),"moving paper inherits both fittings on reload")
	_live_cast(g)
	_transfer(g)
	_cadence(g)
	g.free()

func _live_cast(g: Game) -> void:
	_aim_patch(g,6,-5)
	t.check(g._charge_cost()==24 and g.tour.shock_multiplier()==24,"tier four charge and multiplier")
	g.charge = 23
	_tap(KEY_Q)
	t.check(g.tour.removed==0 and not g.iris.visible,"one pull short cannot cast")
	g.charge = 24
	_tap(KEY_Q)
	var expected := g.tour.power(0)*24
	t.check(g.charge==0 and g.tour.removed==expected and g.tour.bin==expected and g.field.last_take==expected,"one Q applies the full upgraded power")
	t.check(is_equal_approx(g.pull_radius,5.0) and is_equal_approx(g.encore.radius,5.0),"matching five metre brush and light")
	t.check(g.iris.visible and g.iris.mat.get_shader_parameter("tier")==4 and is_equal_approx(g.iris.duration,0.96),"final enchantment circle")
	t.check(g.void_synth.ability.playing and g.void_synth.ability.stream==g.void_synth.SHOCKS[4],"fourth audio cue selected")
	t.check(g.view.flying>56 and g.view.flying<=g.view.CAP and g.tour.removed+g.field.live_count==g.tour.total(),"animated upgraded cast conserves paper")
	print("WORKSHOP Q ",g.field.last_take," radius ",g.pull_radius," flights ",g.view.flying)

func _motor_dip(path: String) -> void:
	var g := _open_shift(path)
	t.check(not g.void_synth.enabled,"ordinary motor for seal timing")
	for tier in 5:
		g.tour.upgrades.shock = tier
		g._refresh_kit()
		g.charge = g._charge_cost()
		g.pulse_time = 0.0
		_aim_patch(g,-8.0+4.0*tier,-4.5)
		g.sound.set_vacuum_intent(true)
		g.sound._process(0.1)
		_tap(KEY_Q)
		t.check(g.charge==0 and g.void_synth.ability.stream==g.void_synth.SHOCKS[tier],"live cast at tier %d" % tier)
		g.sound._process(0.056)
		t.check(is_equal_approx(g.sound._dip.gain,0.32),"first impact clears the motor")
		g.sound._process(0.244)
		var gain := g.sound._dip.gain
		if tier==4:
			t.check(is_equal_approx(gain,0.32),"motor stays low for the 300 ms crown strike")
		else:
			t.check(gain>0.80 and gain<0.90,"lower tiers keep their faster recovery")
		g.sound._process(0.32)
		t.check(is_equal_approx(g.sound._dip.gain,1.0),"full motor returns by 620 ms")
	g.free()

func _reserve(path: String) -> void:
	var g := _open_shift(path)
	g.tour.elite[2] = 2
	g.tour.upgrades.shock = 2
	_aim_patch(g,-6.0,-4.0)
	var cost := g._charge_cost()
	g.charge = cost - 1
	g._update_hud()
	t.check(g.burst_label.text=="Q %d/%d" % [cost-1,cost],"show earned pulls to the next cast")
	g.charge = 2 * cost
	g._update_hud()
	t.check(g.burst_label.text=="Q ×2" and g.hud._prompt_text.contains("Q "),"two stored shockwaves")
	_tap(KEY_Q)
	g._update_hud()
	var report := g.notice
	var taken := g.tour.removed
	_tap(KEY_Q)
	t.check(taken>0 and g.notice==report and g.charge==cost and g.tour.removed==taken,"recovery preserves receipt and remaining charge")
	t.check(g.burst_label.text=="Q 0.6s" and not g.hud._prompt_text.contains("Q "),"hold ready hint through recovery")
	for tick in 18:
		g._physics_process(DT)
	t.check(g.burst_label.text=="Q 0.3s" and g.charge==cost,"tenths update while the second burst stays banked")
	t.check(g.burst_label.get_minimum_size().x <= 54,"charge countdown fits the existing HUD slot")
	for tick in 19:
		g._physics_process(DT)
	t.check(g.burst_label.text=="Q ×1" and g.hud._prompt_text.contains("Q "),"one remaining shockwave after recovery")
	g.free()

func _transfer(g: Game) -> void:
	g.eye.position = Vector3(0,1.64,8)
	var units := g.tour.bin/1000
	var before := g.tour.cash
	_tap(KEY_E)
	t.check(g.tour.bin==0 and g.tour.cash==before+units*14/10 and g.tour.tip_tenths==(units*14)%10,"Tip Jar pays 40 percent including retained tenths")
	t.check(g.transfer_boost==8.0,"paid unload starts eight seconds")
	g._physics_process(DT)
	t.check(g.hud.lane_panel.visible and g.hud.lane_label.text.contains("Easy Empty") and g.hud.lane_label.text.contains("+50%"),"boost is shown")
	for i in 540:
		g._physics_process(DT)
	t.check(g.transfer_boost==8.0 and g.hud.lane_label.text.contains("Ready"),"walking time preserves boost until first successful pull")
	var left := g.transfer_boost
	_tap(KEY_E)
	t.check(g.transfer_boost==left and g.tour.cash==before+units*14/10,"empty unload cannot extend the timer or pay twice")
	_aim_patch(g,-6,2)
	var base := g.tour.power(g.chain)
	var boosted := g._sweep(false)
	t.check(boosted==base+base/2 and is_equal_approx(g.pull_radius,1.72),"first ordinary pull receives 50 percent and the wider brush")
	for i in 481:
		g._physics_process(DT)
	t.check(g.transfer_boost==0.0 and not g.hud.lane_label.text.contains("Easy Empty"),"play time retires the boost and badge")
	_aim_patch(g,-5,-5)
	var unboosted := g._sweep(false)
	t.check(unboosted==base,"normal pull returns to the original power")
	print("WORKSHOP TRANSFER ",boosted," -> ",unboosted)

func _cadence(g: Game) -> void:
	_primary(true)
	var pulses := g.field.pulse
	var attempts := 0
	for i in 60:
		_aim_patch(g,-7.5+0.23*i,3.25)
		var previous := g.cooldown
		g._physics_process(DT)
		attempts += int(g.cooldown>previous)
	_primary(false)
	var count := g.field.pulse-pulses
	t.check(attempts==17 and count>10 and g.playing,"60 ms cadence delivers 17 attempts and beats base pickup count")
	print("WORKSHOP CADENCE ",count," successful of ",attempts," attempts")

func _run_shop() -> void:
	var folder := Fixture.arg("save-dir")
	var base := folder.path_join("workshop-play")
	if folder.is_empty() or DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(base)!=OK:
		quit(2)
		return
	set_meta("tour_settings",{"volume":0.75,"sensitivity":1.0,"low_graphics":false})
	_affordability(base.path_join("boundary"))
	_motor_dip(base.path_join("dip"))
	_reserve(base.path_join("reserve"))
	_buy_all(base.path_join("all"))
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
