extends "res://verify/focused/workshop_repeat.gd"
## Station/job poses and the down-ray distance are staged. Tests real pickups,
## shop callbacks, projected range, charge and alternating disk generations.

func _initialize() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("riptide")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not base.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	t = Fixture.new("riptide")
	_cases.call_deferred(path)

func _cases(path: String) -> void:
	for low in [false,true]:
		set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
		await _current(path.path_join(str(low)),low)
		await process_frame
	await _repeat_guard(path.path_join("repeat"))
	_guard_save(path.path_join("ledger"))
	await create_timer(0.5).timeout
	t.finish(self)

func _stage_kit(path: String) -> Tour:
	var kit := Tour.new()
	kit.root = path
	kit.stage = 7
	kit.medals = 127
	kit.rank = 5
	kit.skills = [2,2,1]
	kit.motor = 4
	for id in kit.upgrades:
		kit.upgrades[id] = 4
	kit.temper = Tour.Temper.STAMPED
	kit.cash = 36000
	return kit

func _pump(g: Game, site: int) -> void:
	var p := g.service.sites[site]
	g.eye.position = g.service.to_global(Vector3(p.x,1.64,p.y))
	g.eye.rotation = Vector3(-1.56,0,0)
	for i in 8:
		if not g.service.live[site]:
			break
		g._sweep(true)
	t.check(g.service.live[site]==0,"pump cleared with actual sweeps")

func _repeat_guard(path: String) -> void:
	var kit := _stage_kit(path)
	kit.upgrades.wide = 3
	kit.upgrades.speed = 3
	kit.cash = 24000 + kit.upgrade_cost("wide") + kit.upgrade_cost("speed")
	if not t.check(kit.save({}),"stage two ordinary tiers plus one optional attachment"):
		return
	var g := _open_shift(path)
	_tap(KEY_G)
	_pump(g,1)
	_pump(g,2)
	_tap(KEY_G)
	g.shop_repeat = true
	_tap(KEY_B)
	await process_frame
	for id in ["wide","speed"]:
		_control(g,"Upgrade_"+id).grab_focus()
		_tap(KEY_ENTER)
		await process_frame
		var row := _control(g,"Upgrade_wide")
		t.check(g.tour.upgrade_level(id)==4 and row.disabled and "Reopen" in str(row.get("accessibility_name")),
				"Riptide waits through the "+id+" rebuild")
		g._fit_riptide()
		t.check(not g.tour.riptide and g.tour.cash>=24000,"no accidental attachment debit")
	_tap(KEY_B)
	_tap(KEY_B)
	await process_frame
	var ready := _control(g,"Upgrade_wide")
	t.check(g.tour.cash==24000 and not ready.disabled and "Riptide" in str(ready.get("accessibility_name")),"fresh B visit permits fitting")
	ready.grab_focus()
	_tap(KEY_ENTER)
	await process_frame
	t.check(g.tour.riptide and not g.tour.cash,"one deliberate attachment purchase")
	g.free()
	await process_frame

func _current(path: String, low: bool) -> void:
	var seed := _stage_kit(path)
	if not t.check(seed.save({}),"pre-fitting legacy snapshot"):
		return
	var g := _open_shift(path)
	var reach := g._brush_reach(true)
	var primary := g._brush_reach(false)
	var radius := g._brush_radius(true)
	var q := g._shock_radius()
	t.check(not g.tour.riptide and reach==8.0,"legacy Nautilus remains ordinary")
	_tap(KEY_G)
	_pump(g,2)
	_tap(KEY_G)
	_tap(KEY_B)
	await process_frame
	g._fit_riptide()
	t.check(_control(g,"Upgrade_wide").disabled and g.tour.cash==36000 and not g.tour.riptide,"one pump is locked")
	_tap(KEY_B)
	_tap(KEY_G)
	_pump(g,0 if low else 1)
	t.check(g.service.space._current.visible and not g.service.claimed and g.tour.removed==0,"two pumps power the lane without pearl or income")
	_tap(KEY_G)
	g.shop_repeat = true
	_tap(KEY_B)
	await process_frame
	var row := _control(g,"Upgrade_wide")
	if not t.check(not row.disabled and _control(g,"BackButton").has_focus() and "Riptide" in str(row.get("accessibility_name"))
			and (row.get_node("TierPrice") as Label).text=="$24,000","optional offer, no auto-purchase"):
		g.free()
		return
	var seq := g.tour.generation
	row.grab_focus()
	_tap(KEY_ENTER)
	row.pressed.emit()
	await process_frame
	t.check(g.tour.generation==seq+1 and g.tour.riptide and g.tour.cash==12000 and g.tour.temper==Tour.Temper.STAMPED,"single debit on repeat and stale row")
	var installed := _control(g,"Upgrade_wide")
	t.check(installed.disabled and installed.has_focus() and "Riptide fitted" in _summary(g),"repeat receipt and focus")
	_control(g,"Upgrade_shock").grab_focus()
	_tap(KEY_ENTER)
	await process_frame
	t.check(g.tour.tempered() and g.tour.cash==0 and g.tour.riptide,"independent Sunfire purchase")
	g.free()
	await process_frame
	g = _open_shift(path)
	t.check(g.tour.riptide and g.tour.tempered() and not g.service.claimed and g.service.live.count(0)==2
			and g._brush_reach(true)==reach+2 and g._brush_reach(false)==primary and g._brush_radius(true)==radius and g._shock_radius()==q,"reopen with jets, unchanged widths, Q and primary")
	_tap(KEY_G)
	t.check(g._brush_reach(true)==reach,"no advantage inside pump room")
	_tap(KEY_G)
	var centre := Vector2(5.95,1.85)
	var point := Vector3(centre.x,g.field.height(centre),centre.y)
	g.eye.rotation = Vector3(-PI/2,0,0)
	g.eye.position = point+Vector3.UP*(reach+2.5)
	t.check(g._sweep(true)==0 and g.upgrades.riptide_time==0,"beyond jet range")
	g.eye.position = point+Vector3.UP*(reach+1.0)
	g._show_target(false,true)
	t.check(g.aim_indicator.visible and g._sweep(false)==0 and g._sweep(false,true)==0,"extension is previewed and RMB only")
	var charge := g.charge
	var n := g._sweep(true)
	g._update_hud()
	t.check(n>0 and g.charge==charge+1 and g.tour.bin==n and g.tour.removed==n and g.field.live_count+n==70000000
			and g.hud.lane_label.text.contains("Riptide") and g.upgrades.riptide_time>0,"one committed jet, no synthetic payment")
	if not t.check(g.upgrades._turbines.size()==3,"paired nacelles and shoulder"):
		g.free()
		return
	var wheel := g.upgrades._turbines[0]
	var rest := wheel.transform
	var pivot := g.tool.intake.global_position
	g.upgrades.animate(0.06,true,true)
	t.check((wheel.transform==rest)==low and g.tool.intake.global_position==pivot
			and (wheel.material_override as StandardMaterial3D).albedo_color.r<0.8,"load, Low static, socket seated")
	g.upgrades.animate(0.5,false,false)
	t.check(g.upgrades.riptide_time==0 and wheel.position==rest.origin and (wheel.material_override as StandardMaterial3D).albedo_color==Color.WHITE,"unwinds cleanly")
	g.eye.position = Vector3(-5.95,5,-5.95)
	var hit := g.field.aim(g.eye.position,-g.eye.basis.z,reach)
	t.check(hit.is_finite() and g._sweep(true)>0 and g.field.last_hit==hit and g.upgrades.riptide_time==0,"short ray keeps its exact hit")
	g.eye.position = Vector3(0,1.64,8)
	_tap(KEY_G)
	_pump(g,1 if low else 0)
	t.check(g.service.live.count(0)==3,"all three pumps paid for with sweeps")
	g.eye.position = g.service.to_global(Vector3(0,1.64,-8.5))
	_tap(KEY_E)
	if t.check(g.service.claimed and g.finds.current!=null,"Pearl remains claimable"):
		g.finds.current.dismiss()
		_tap(KEY_G)
		g.chain = 0
		g.tide_phase = 0
		t.check(is_equal_approx(g._brush_radius(true),radius+0.8) and g._brush_reach(true)==reach+2,"independent width and reach")
	g.free()

func _guard_save(path: String) -> void:
	var kit := _stage_kit(path)
	var pumps := PackedInt32Array([0,640,0])
	kit.cash = 23999
	kit.collect(1000)
	t.check(not kit.fit_riptide(pumps) and kit.cash==23999 and kit.pending_cash()==1,"pending credit cannot be spent")
	kit.unload()
	kit.upgrades.wide = 3
	t.check(not kit.fit_riptide(pumps),"needs Big Sweep IV")
	kit.upgrades.wide = 4
	t.check(kit.fit_riptide(pumps) and not kit.fit_riptide(pumps) and not kit.cash,"exact-price purchase")
	var f := Field.new()
	if not t.check(f.setup(kit.total(),kit.seed_value(),{},true,true) and f.pull(Vector3(5.95,6,1.85),Vector3.DOWN,1000,1.5,7.0)==1000,"matching field"):
		return
	var valid := f.snapshot()
	valid.service = [0,640,0,false]
	t.check(kit.save(valid),"save qualified generation")
	var seq := kit.generation
	var invalid := valid.duplicate()
	invalid.service = [0,640,640,false]
	t.check(kit.save(invalid),"stage inconsistent newest save")
	var restored := Tour.new()
	t.check(restored.restore(path) and restored.generation==seq and restored.riptide and not restored.cash,"fallback from impossible first-lap current")
	kit.stage = 8
	kit.removed = kit.total()
	t.check(kit.new_lap() and kit.save({}),"restart retains fitting")
	var lap := Tour.new()
	t.check(lap.restore(path) and lap.riptide and lap.laps==1 and not lap.current_ready(pumps),"dormant in other rooms")
	lap.stage = 7
	t.check(not lap.current_ready(PackedInt32Array([640,0,640])) and lap.current_ready(pumps),"open the current again, no second charge")
