extends "res://verify/focused/connected_motor.gd"
## Use real capacity-bound lots to fund both motors. Pump approaches and
## vertical ray positions are staged. The live controller handles the rest.

func _initialize() -> void:
	t = Fixture.new("connected-riptide")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]) \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_run_motor.call_deferred()

func _tidal_start() -> bool:
	for tier in 3:
		if not j.kit.buy("tips"):
			return false
	for room in range(2,5):
		if not _floor(room,false,10):
			return false
	while j.current<9:
		var f := Field.new()
		cursor = 0
		if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
			return false
		while f.live_count:
			if not _lot(f,mini(f.live_count,j.kit.capacity())):
				return false
			j.tour.unload()
			if j.kit.affordable("tips"):
				j.kit.buy("tips")
			while j.kit.level("motor")<10 and j.kit.affordable("motor"):
				if not j.kit.buy("motor"):
					return false
		if j.current==8:
			for tier in 4:
				if not j.kit.buy("wide"):
					return false
		# Stage the permanent key before the final crossing so it is
		# persisted when we open the Tidal shop after a title reload.
		if j.current==8 and not j.earn("key108"):
			return false
		if not j.travel(j.current+1,f.snapshot()):
			return false
	return j.kit.level("motor")==10 and j.kit.cash>=110500

func _pumps() -> bool:
	g.eye.position = Vector3(0,1.64,8)
	g.eye.look_at(g.service_beacon.aim_point())
	await _tap(KEY_E)
	if not t.check(g.service.inside,"enter by E"):
		return false
	var start: Transform3D = g.eye.transform
	for i in 2:
		var site: Vector2 = g.service.sites[i]
		g.eye.position = g.service.OFFSET+Vector3(site.x,1.64,site.y+0.3)
		g.eye.look_at(g.service.point(i))
		for k in 10:
			if g.service.live[i]==0:
				break
			if not t.check(g._sweep(false)>0,"pump sweep"):
				return false
		if i==0:
			t.check(not j.tour.fit_riptide(g.service.live),"one pump insufficient")
	g.eye.transform = start
	await _tap(KEY_E)
	return t.check(not g.service.inside and g.service.live.count(0)==2 and "Skills" in g.notice
		and "$24,000" in g.notice and not "Big Sweep" in g.notice,"connected E exits to correct fitting hint")

func _void_first() -> bool:
	# Fork the exact pre-purchase kit in memory. Nothing in this fork saves.
	var other := Journey.Kit.new()
	if not other.restore(j.kit.snapshot()) or not other.buy("motor"):
		return false
	var tour := Journey.Tour.new()
	tour.stage = 7
	tour.kit = other
	tour.upgrades = other.levels
	var cash := other.cash
	other.levels.motor = 9
	t.check(not tour.fit_riptide(g.service.live),"Motor IX cannot skip the Nautilus")
	other.levels.motor = 11
	other.levels.wide = 3
	t.check(not tour.fit_riptide(g.service.live),"Void still needs Big Sweep IV")
	other.levels.wide = 4
	t.check(not tour.fit_riptide(PackedInt32Array([640,0,640])),"Void still needs two pumps")
	return t.check(tour.fit_riptide(g.service.live) and not tour.fit_riptide(g.service.live)
		and other.cash==cash-24000 and tour.riptide_reach()==8.0,"direct purchase on Motor XI once")

func _collection_pumps() -> void:
	var kit := Journey.Kit.new(true)
	kit.levels.vacuum = 1
	kit.levels.motor = 7
	kit.levels.wide = 4
	kit.cash = 21000000+Journey.Tour.RIPTIDE_PRICE
	var tour := Journey.Tour.new()
	tour.stage = 7
	tour.kit = kit
	tour.upgrades = kit.levels
	var pumps := PackedInt32Array([0,0,640])
	t.check(not tour.fit_riptide(pumps) and kit.buy("motor") and kit.half("motor")
			and not tour.fit_riptide(pumps),"the new head alone is not completed Motor VIII")
	t.check(kit.buy("motor") and kit.level("motor")==8 and not tour.fit_with_pumps(1),
			"completed Motor VIII still requires two pumps")
	kit.levels.wide = 3
	kit.halves.wide = true
	t.check(not tour.fit_riptide(pumps),"half of Big Sweep IV cannot power the fitting")
	kit.halves.erase("wide")
	kit.levels.wide = 4
	t.check(tour.fit_riptide(pumps) and kit.cash==0 and not tour.fit_riptide(pumps)
			and tour.riptide_reach()==8.0,"Motor VIII fits the paid jets once at the exact price")
	kit.levels.reach = 1
	t.check(tour.riptide_metres()=="8.15","the powered reach quote includes centimetres")
	for tier in range(8,12):
		kit.levels.motor = tier
		t.check(tour.current_ready(pumps) and tour.pumps_ready(3) and not tour.pumps_ready(1),
				"powered on completed Collection Motor "+str(tier))
	tour.stage = 6
	t.check(not tour.current_ready(pumps),"Collection jets stay dormant outside Tidal")

func _motors() -> bool:
	_collection_pumps()
	if not await _resume_motor(3) or not t.check(_tidal_start(),"fund both fittings from paper"):
		return false
	if not await _resume_motor(10) or not await _pumps() or not _void_first():
		return false
	var original := j.kit.cash
	var primary: float = g._brush_reach(false)
	var q: float = g._shock_radius()
	t.check(g._brush_reach(true)==6.0,"ordinary Nautilus")
	await _tap(KEY_B)
	if not await _choose(g.pages.shop,"AbilitiesTab"):
		return false
	var row: Button = g.pages.shop.find_child("Buy_riptide",true,false)
	if not t.check(row.visible and row.get_node("Price").text=="$24,000" and "8.0 m" in g.pages.shop.fact("riptide").detail,"shop quotes actual reach and price"):
		return false
	if not await _choose(g.pages.shop,"Buy_riptide"):
		return false
	t.check(j.tour.riptide and j.kit.cash==original-24000 and g._brush_reach(true)==8.0,"paid Nautilus extends two metres")
	if not await _choose(g.pages.shop,"SuppliesTab") or not await _choose(g.pages.shop,"Buy_motor"):
		return false
	await _tap(KEY_ESCAPE)
	if not _equipment_check(11) or not await _resume_motor(11):
		return false
	if not t.check(g._brush_reach(true)==8.0 and g._brush_reach(false)==primary and g._shock_radius()==q
			and not j.tour.fit_riptide(g.service.live) and j.kit.cash==original-110500,"upgrade keeps reach and paid state"):
		return false
	if not j.travel(8,g._room_snapshot()) or not await _resume_motor(11):
		return false
	t.check(j.tour.riptide and g._brush_reach(true)==4.5 and not g._riptide_powered(),"dormant in Ember")
	if not j.travel(9,g._room_snapshot()) or not await _resume_motor(11):
		return false
	g.eye.position = Vector3(0,1.64,8)
	g.eye.look_at(g.service_beacon.aim_point())
	await _tap(KEY_E)
	t.check(g.service.inside and g._brush_reach(true)==4.5,"no extension inside passage")
	await _tap(KEY_E)
	if not _equipment_check(11) or not t.check(g._brush_reach(true)==8.0 and "8.0 m" in g.notice,"restored reach on E exit"):
		return false
	var centre := Vector2(5.95,1.85)
	var point := Vector3(centre.x,g.field.height(centre),centre.y)
	g.eye.rotation = Vector3(-PI/2,0,0)
	var credited := j.milestone.lifetime
	g.eye.position = point+Vector3.UP*8.1
	g._show_target(false,true)
	t.check(not g.aim_indicator.visible and g._sweep(true)==0,"outside paid reach")
	g.eye.position = point+Vector3.UP*7.99
	g._show_target(false,true)
	t.check(g.aim_indicator.visible and g._sweep(false)==0,"long hit previews for RMB only")
	t.check(j.milestone.lifetime==credited,"range misses add no paper")
	var n: int = g._sweep(true)
	t.check(n>0 and j.milestone.lifetime==credited+n and j.pace().removed==j.removed(),"paid Riptide credited on contact")
	t.check(n>0 and j.kit.count==n and g.field.live_count+n==70000000 and g.upgrades.piston_time>0,"outer edge retains Void strike and accounting")
	return g.link.checkpoint() and await _resume_motor(11) and t.check(j.kit.count==n and j.kit.cash==original-110500
		and j.milestone.lifetime==credited+n and g._brush_reach(true)==8.0 and j.tour.riptide,"one payment and one pickup after reload")
