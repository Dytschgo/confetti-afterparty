extends "res://verify/focused/connected_restart.gd"
## Use a disposable folder, once per preset (--low for Low). Real hotel IDs
## and Ballroom column lots are staged. The station, shop, door and cold
## Resume use their ordinary game handlers with keyboard input.
var low := false
var g
var sold := 0

func _fixture_name() -> String:
	return "uniform-sales"

func _initialize() -> void:
	t = Fixture.new(_fixture_name())
	path = Fixture.arg("save-dir")
	low = Fixture.flag("low")
	var args := PackedStringArray(["--save-dir="+path])
	if low:
		args.append("--low")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or OS.get_cmdline_user_args()!=args \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):
		ship.free()
		quit(2)
		return
	_sales.call_deferred()

func _hotel_earnings() -> bool:
	if not _open() or not j.begin():
		return false
	j.hotel.settings.low_graphics = low
	for room in 2:
		if room:
			j.earn("remote")
			j.earn("skate")
			if not j.hotel.fan_on():
				return false
		var start := j.kit.cash
		var total: int = j.TOTALS[room]
		var took := 0
		while took<total:
			var n := mini(j.kit.capacity(),total-took)
			if j.hotel._commit_pickup(PackedInt32Array(range(took,took+n))).size()!=n:
				return false
			took += n
			j.tick(0.1)
			if not j.hotel.begin_unload() or j.hotel.step_unload(3.0,true)<=0:
				return false
			if j.kit.affordable("vacuum"):
				if not j.hotel.buy("vacuum"):
					return false
		var gross := j.kit.cash-start+(108 if not room else 0)
		print("SALE HOTEL ",room," removed=",total," paid=",gross)
		t.check(gross==total,"one dollar before first-clear reward in hotel "+str(room))
		if j.hotel.reward_clear()!=(350 if room else 150):
			return false
		if not room and not j.travel(1):
			return false
	for id in ["motor","motor","bag","bag","wide","wide","wide","speed","speed","walk","sprint"]:
		if not j.kit.buy(id):
			return false
	t.check(j.kit.cash==392 and j.kit.price("motor")==620 and not j.kit.affordable("motor"),"earned kit leaves Motor III just out of reach")
	lifetime = 1900
	return j.kit.capacity()==1815 and not j.kit.serviced and j.checkpoint()

func _resume(scene: String) -> bool:
	if not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(scene):
		return false
	g = current_scene
	g.set_physics_process(false)
	j = g.journey
	return t.check(j.hotel.settings.low_graphics==low and not j.records.damaged and j.milestone.lifetime==lifetime,"isolated Resume preserves exact progress")

func _door(ballroom: bool) -> bool:
	var door = g.venue.doors.forward if ballroom else g.doors.lobby
	var point: Vector2 = door.approach()
	if ballroom:
		j.hotel.position = Vector3(point.x,0,point.y)
		g.update_pose()
		g.camera.look_at(door.global_position+Vector3.UP*1.64)
	else:
		g.eye.position = Vector3(point.x,1.64,point.y)
		g.eye.look_at(door.global_position+Vector3.UP*1.64)
	await _tap(KEY_E)
	if not t.check(g.pages.mode=="door" and g.pages.target==(2 if ballroom else 0),"E opens aimed report"):
		return false
	if not await _choose(g.pages.menus,"TravelButton") or not await _arrive(VENUE_SCENE if ballroom else HOTEL_SCENE):
		return false
	g = current_scene
	g.set_physics_process(false)
	j = g.journey
	return t.check(j.current==(2 if ballroom else 0) and (g.low==low if ballroom else g.mode=="play"),"travel with correct preset")

func _add(n: int) -> bool:
	cursor = 0
	if not _lot(g.field,n):
		return false
	g.dirty = true
	g._update_hud()
	return t.check(j.kit.count==n and g.field.live_count==1000000-sold-n,"committed actual Ballroom quantity")

func _sell(n: int) -> bool:
	g.eye.position = Vector3(0,1.64,8.5)
	if not _add(n):
		return false
	var before := j.kit.cash
	var preview := j.kit.pending()
	var label: String = g.hud.pending_label.text
	await _tap(KEY_E)
	var paid := j.kit.cash-before
	print("SALE low=",low," motor=",j.kit.level("motor")," serviced=",j.kit.serviced," capacity=",j.kit.capacity(),
		" scraps=",n," preview=",preview," paid=",paid," carry=",j.kit.carry," label=",label)
	t.check(preview==n and label=="+$%s pending"%g.num(n),"HUD previews whole lot")
	t.check(paid==n and not j.kit.carry,"actual cash delta for "+str(n))
	sold += n
	await _tap(KEY_E)
	return t.check(j.kit.cash==before+paid and not j.kit.count and not j.kit.pending(),"repeat E pays nothing")

func _shop(id: String, debit: int) -> bool:
	var before := j.kit.cash
	await _tap(KEY_B)
	if not await _choose(g.pages.shop,"Buy_"+id):
		return false
	await _tap(KEY_ESCAPE)
	return t.check(j.kit.cash==before-debit and not g.save_failed,"actual debit "+id+" "+str(debit))

func _route_sales() -> bool:
	_fractions()
	if not _hotel_earnings() or not await _resume(HOTEL_SCENE) or not await _door(true):
		return false
	if not await _sell(1800) or not t.check(j.kit.affordable("motor"),"sale unlocks next motor"):
		return false
	if not await _sell(1815) or not await _shop("motor",620):
		return false
	if not await _shop("service",-1228) or not j.kit.serviced or j.kit.capacity()!=150015:
		return false
	if not await _sell(1800) or not await _shop("motor",1750):
		return false
	var cash := j.kit.cash
	if not g.link.checkpoint() or not await _resume(VENUE_SCENE):
		return false
	g.eye.position = Vector3(0,1.64,8.5)
	await _tap(KEY_E)
	t.check(j.kit.cash==cash and not j.kit.count and not j.kit.claim_service(true),"cold E and service cannot pay twice")
	if not _add(37) or not await _shop("tips",120):
		return false
	t.check(j.kit.pending()==74,"Tip Jar reprices the unsold lot")
	if not await _door(false) or not await _resume(HOTEL_SCENE):
		return false
	t.check(j.kit.count==37 and j.kit.pending()==74 and j.kit.cash==cash-120,"Ballroom bag travels to the Lobby and reopens")
	var station: Vector2 = g.venue.station()
	j.hotel.position = Vector3(station.x,0,station.y-1.0)
	g.update_pose()
	await _tap(KEY_E)
	if not t.check(j.hotel.unload_elapsed>=0 and j.kit.cash==cash-120,"Lobby unload remains timed"):
		return false
	for frame in 180:
		g._physics_process(1.0/60.0)
	print("SALE RETURN scraps=37 tips=1 paid=",j.kit.cash-cash+120)
	t.check(j.kit.cash==cash-120+74 and not j.kit.count,"Lobby pays exactly the same 37 x $2")
	var settled := j.kit.cash
	g.checkpoint()
	if not await _resume(HOTEL_SCENE):
		return false
	return t.check(j.kit.cash==settled and not j.kit.pending() and not j.kit.count and not j.hotel.begin_unload()
		and j.rooms["2"].live==1000000-sold-37,"reopening the Lobby preserves sold IDs and no second payout")

func _fractions() -> void:
	var k := Journey.Kit.new()
	var m := Journey.Milestones.new()
	m.perks.money = 1
	k.bonuses(m)
	t.check(k.deposit(1) and k.pending()==1 and k.unload()==1 and k.carry==500000,"Money I carries half a dollar")
	var resumed := Journey.Kit.new()
	resumed.bonuses(m)
	t.check(resumed.restore(k.snapshot()) and resumed.deposit_hotel(1,1) and resumed.pending()==2 and resumed.unload()==2
		and resumed.cash==3 and resumed.carry==0,"a second scrap in the club completes the half-dollar after reload")

func _sales() -> void:
	Input.use_accumulated_input = false
	root.size = Vector2i(1280,720) if low else Vector2i(1920,1080)
	t.check(await _route_sales(),_fixture_name()+" route finished")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await create_timer(0.4).timeout
	t.finish(self)
