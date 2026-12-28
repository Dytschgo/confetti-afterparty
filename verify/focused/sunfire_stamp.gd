extends "res://verify/focused/connected_excursions.gd"
## Reopen a fully cleaned Ember with Shockwave III and no stamped receipt.
## Only the floor quantities and approach poses are staged. Use E and the real
## shop to earn the stamp, take a cold trip through title and fit it once.
const TourModel = preload("res://game/scale/tour.gd")
const DIE := Vector3(0.05,0.025,-6.45)

func _initialize() -> void:
	super._initialize()
	t = Fixture.new("sunfire-stamp")

func _excursions() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	t.check(await _test(),"complete bare Foundry route")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)

func _visit() -> bool:
	if not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	g = current_scene
	j = g.journey
	g.set_physics_process(false)
	g._physics_process(1.0/60.0)
	return t.check(g.playing and not g.save_failed and j.current==8 and g.forge.mask==7 and not g.field.live_count
			and j.can_travel(9) and g.doors.forward.unlocked,"40M full clear opens Tidal independently of Sunfire")

func _aim_seal() -> void:
	g.eye.position=Vector3(DIE.x,1.64,-4.6)
	g.eye.look_at(DIE)
	g._physics_process(1.0/60.0)

func _select_offer(id: String) -> bool:
	await _tap(KEY_B)
	var shop = g.pages.shop
	if g.pages.mode!="shop":
		return false
	for name in ["AbilitiesTab",id]:
		var b := shop.find_child(name,true,false) as Button
		if not t.check(b and b.is_visible_in_tree() and not b.disabled,"visible "+name):
			return false
		b.grab_focus()
		await _tap(KEY_ENTER)
	await _tap(KEY_B)
	return g.playing

func _test() -> bool:
	if not t.check(_open() and j.begin(),"fresh disposable campaign"):
		return false
	# Visiting Ember makes all earlier drives available on the paced route.
	j.previous=7
	j.visited |= 1<<8
	j._select(8)
	j.kit.cash=300000
	for id in ["vacuum","motor","motor","motor","motor","motor","motor","motor","motor","motor","shock","shock","shock"]:
		if not t.check(j.kit.buy(id),id):
			return false
	var f := Field.new()
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	while f.live_count:
		var n:=mini(f.live_count,j.kit.capacity())
		if not _lot(f,n) or j.tour.unload()!=n:
			return false
	if not j.checkpoint(f.snapshot()) or not await _visit():
		return false
	_aim_seal()
	t.check(g.link.prompt().contains("Shockwave IV") and g.link.prompt().contains("Optional gold rings"),"seal explains locked optional finish")
	await _tap(KEY_E)
	if not t.check(j.tour.temper==TourModel.Temper.NONE,"no stamp before Q IV") or not await _select_offer("Buy_shock"):
		return false
	g.eye.look_at(g.eye.position+Vector3.BACK)
	g._physics_process(1.0/60)
	await _tap(KEY_E)
	t.check(not g.link.prompt().contains("Stamp") and j.tour.temper==TourModel.Temper.NONE and g.link.goal()=="Stamp Shockwave at III: gold rings",
			"facing away leaves the stamp available")
	g.eye.position.z=0
	g.eye.look_at(DIE)
	await _tap(KEY_E)
	t.check(j.tour.temper==TourModel.Temper.NONE,"no long distance stamp")
	_aim_seal()
	if not t.check(g.link.prompt().contains("E  Stamp Sunfire") and g.link.guidance()==Vector2.ZERO,"in reach and facing seal III"):
		return false
	var look: Basis=g.eye.basis
	var balance: int=j.kit.cash
	var pulses: int=j.pace().shock_uses
	var charges: int=j.kit.belt.charge
	await _tap(KEY_E)
	t.check(j.tour.temper==TourModel.Temper.STAMPED and g.forge_show._ages[2]<0.2 and look.is_equal_approx(g.eye.basis)
			and g.notice.contains("Gold Q rings") and g.notice.contains("$12,000") and g.notice.contains("Skills"),
		"fresh stamp animates without steering")
	var generation: int=j.records.generation
	await _tap(KEY_E)
	t.check(j.kit.cash==balance and not j.kit.count and j.records.generation==generation and not g.link.prompt().contains("Stamp")
			and j.kit.belt.charge==charges and j.pace().shock_uses==pulses and j.milestone.lifetime==40000000,
			"single receipt, no invented sale, Q, pickups or cash")
	if not await _visit() or not t.check(j.tour.temper==TourModel.Temper.STAMPED and g.forge_show._ages[2]>=4.0,
			"restore stamped recipe without replay"):
		return false
	if not await _select_offer("Buy_temper"):
		return false
	if not t.check(j.tour.tempered() and j.kit.cash==balance-TourModel.TEMPER_PRICE,"one paid fitting") or not await _visit():
		return false
	_aim_seal()
	await _tap(KEY_E)
	return t.check(j.tour.tempered() and not j.tour.fit_temper() and j.kit.cash==balance-TourModel.TEMPER_PRICE,
			"no repeated stamp, purchase or debit")
