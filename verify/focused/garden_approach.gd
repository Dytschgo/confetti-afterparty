extends "res://verify/focused/connected_detours.gd"
## A full bag at Winter's north aisle. Stage corridor and money through
## the campaign model. Walking, both stops, activation and sale use inputs.
const Pass = preload("res://game/scale/garden_pass.gd")
const DT := 1.0/60.0
var low_mode := false
var charged := false
var unlocked := false
var instant := false
var quick_sale := false

func _initialize() -> void:
	t = Fixture.new("garden-approach")
	path = Fixture.arg("save-dir")
	low_mode = "--low" in OS.get_cmdline_user_args()
	charged = "--charged" in OS.get_cmdline_user_args()
	unlocked = "--empty" in OS.get_cmdline_user_args()
	var args := PackedStringArray(["--save-dir="+path])
	if low_mode:
		args.append("--low")
	instant = "--instant" in OS.get_cmdline_user_args()
	if instant:
		args.append("--instant")
	elif charged or unlocked:
		args.append("--charged" if charged else "--empty")
	quick_sale = "--sale" in OS.get_cmdline_user_args() and not instant
	if quick_sale:
		args.append("--sale")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or OS.get_cmdline_user_args()!=args or not path.is_absolute_path() \
			or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_test_arch.call_deferred()

func _test_arch() -> void:
	root.size = Vector2i(1280,720) if low_mode else Vector2i(1920,1080)
	Input.use_accumulated_input = false
	if t.check(_aisle(),"Winter corridor with Hotel service Motor III and full bag"):
		if quick_sale:
			t.check(await _sell_on_landing(),"first-ride and sale remain separate")
		elif charged:
			t.check(await _full_trip(),"pre-charged ride does not announce a new charge or reserve a bonus")
		else:
			t.check(await _trip(),"full first ride, sell, verify Q, cold reload and spend")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await create_timer(0.3).timeout
	t.finish(self)

func _aisle() -> bool:
	if not _open() or not j.begin() or not _hotel() or not _floor(2,false,3):
		return false
	j.hotel.settings.low_graphics = low_mode
	var field := Field.new()
	if not field.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	# Expose two narrow aisles. Never fabricate new paper, boosts or pickups.
	var removed := 0
	for c in field.CELLS:
		if not field.remaining[c]:
			continue
		var p := field.centers[c]
		var x: float = Pass.STOPS[0 if p.y<0 else 1].x
		if absf(p.x-x)<1.25 and absf(p.y)>4.0:
			removed += field.remaining[c]
			field.remaining[c] = 0
	field.live_count -= removed
	var cap := j.kit.capacity()
	while removed>0:
		var n := mini(cap,removed-cap) if removed>cap else removed
		if not j.tour.collect(n):
			return false
		lifetime += n
		removed -= n
		j.tick(0.1)
		if removed>0 and not j.tour.unload():
			return false
	cursor = 0
	if j.kit.count<cap and not _lot(field,cap-j.kit.count):
		return false
	if (charged or unlocked) and not j.kit.buy("shock"):
		return false
	if charged and not j.kit.belt.grant_shock():
		return false
	return (j.current==3 and (j.kit.level("shock")>0)==(charged or unlocked) and j.kit.count==cap and
			j.milestone.lifetime==lifetime and field.live_count==field.total-j.removed() and j.checkpoint(field.snapshot()))

func _step(n: int) -> void:
	for i in n:
		g._physics_process(DT)

func _walk_in() -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode = KEY_W
		e.physical_keycode = KEY_W
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		if down:
			for i in 65:
				_step(1)
				if g.garden_pass.endpoint(g.eye.position)==0:
					break

func _still() -> bool:
	return g.garden_pass.guide_side<0 and not g.garden_pass._guide_light.visible

func _arrival() -> bool:
	# This fixture resumes at the station with a full bag. A destination
	# claim about the nearest arch would be backwards here.
	return t.check(j.previous==-1 and g._near_station() and g.notice_time<=0
			and g.link.goal()=="Unload at the station" and _prompt("E  Unload")
			and not g.garden_pass.discovered and not j.kit.belt.garden_claimed and _still(),
			"one goal at the station, no second one about the arches")

func _full_trip() -> bool:
	if not await _resume_venue():
		return false
	g.set_physics_process(false)
	var north: Vector2 = Pass.STOPS[0]
	var sign := Vector3(north.x,1.85,north.y+0.2)
	var cash := j.kit.cash
	var count := j.kit.count
	var limit := j.kit.belt.max_charge()
	if not _arrival():
		return false
	_at(north+Vector2.DOWN*5.0,sign)
	_step(16)
	t.check(limit>0 and g.charge==limit and not g.garden_pass.discovered and not j.kit.belt.garden_claimed
			and g.garden_pass.guide_side==0,"loaded shortcut is useful even with full Q")
	_at(north+Vector2.DOWN*1.8,sign)
	_step(1)
	if not t.check(_prompt("E  Ride to station") and not g.link.goal().contains("Q") and _still(),
			"full Q is not promised another charge while boarding"):
		return false
	var basis: Basis = g.eye.basis
	await _tap(KEY_E)
	_step(1)
	t.check(g.garden_pass.discovered and j.kit.belt.garden_claimed and not j.kit.belt.snapshot().reserved
			and g.notice.contains("Garden pass found") and g.notice_time>0 and g.charge==limit and g._near_station()
			and g.eye.basis.is_equal_approx(basis) and j.kit.cash==cash and j.kit.count==count,
			"arrival records discovery, not a second charge or sale")
	if not await _resume_venue():
		return false
	return t.check(g.charge==limit and j.kit.belt.garden_claimed and g.garden_pass.discovered and j.kit.cash==cash
			and not j.kit.belt.snapshot().reserved and j.kit.count==count,"no reserve or sale after reopen")

func _trip() -> bool:
	if not await _resume_venue() or not t.check(g.low==low_mode,"preset from the saved checkpoint"):
		return false
	g.set_physics_process(false)
	if not _arrival():
		return false
	var guard = g.garden_pass
	var north: Vector2 = Pass.STOPS[0]
	var south: Vector2 = Pass.STOPS[1]
	var eye := Vector3(north.x,1.85,north.y+0.2)
	var cash := j.kit.cash
	var pending := j.kit.pending()
	var count := j.kit.count
	var start := lifetime
	_at(north+Vector2.DOWN*5.0,Vector3(north.x,1.65,1))
	_step(30)
	t.check(_still() and g.link.goal()=="Unload at the station","nearby arch behind camera stays silent")
	_at(north+Vector2.DOWN*5.0,eye)
	var pose: Transform3D = g.eye.transform
	# This is a test-only solid. At full depth the 3M relief is below eye
	# height. Check that a real obstruction on this ray prevents the cue.
	var saved_box: Rect2 = g.field.sight_box
	var saved_base: AABB = g.field.sight_base
	var before: int = g.field.live_count
	g.field.sight_box = Rect2(north.x-1.0,north.y+1.5,2.0,0.6)
	g.field.sight_base = AABB(Vector3(north.x-1.0,0,north.y+1.5),Vector3(2,4,0.6))
	_step(24)
	t.check(g.field.obstructed(g.eye.position,eye) and _still() and g.link.goal()=="Unload at the station",
			"artificial solid between the eye and arch suppresses the light and distance")
	g.field.sight_box = saved_box
	g.field.sight_base = saved_base
	t.check(not g.field.obstructed(g.eye.position,eye) and g.field.live_count==before and g.eye.transform.is_equal_approx(pose),
			"test-only obstruction removed without changing paper or the camera")
	_step(11)
	t.check(_still(),"passing glance does not light the arch")
	_step(1)
	var expected := "Station arch   ·   2.7 m"
	t.check(g.link.goal()==expected and g.hud.objective_label.text==expected and g.link.prompt().is_empty()
			and guard.guide_side==0 and guard._guide_light.visible,"distance to the near edge, no premature prompt")
	_step(8)
	var shader_age: float = guard._guide_paint.get_shader_parameter("age")
	t.check(guard._guide_light.is_visible_in_tree() and guard._guide_paint.get_shader_parameter("reduced")==low_mode
			and (is_zero_approx(shader_age) if low_mode else shader_age>0.1),
			"guide active in the scene, solid Low and animated Normal")
	for code in [KEY_E,KEY_G,KEY_R]:
		await _tap(code)
		t.check(g.eye.transform.is_equal_approx(pose) and not guard.discovered and not j.kit.belt.garden_claimed
				and j.kit.count==count and j.kit.cash==cash,"no remote ride, camera snap or charge from "+OS.get_keycode_string(code))
	await _tap(KEY_ESCAPE)
	if not t.check(g.pages.mode=="pause" and _still(),"no guide behind pause"):
		return false
	await _tap(KEY_ESCAPE)
	if not t.check(g.playing,"back from pause"):
		return false
	_step(12)
	t.check(guard.guide_side==0,"intent starts fresh after pause")
	_step(215)
	t.check(_still(),"one wash ends and does not repeat under steady aim")
	_at(north+Vector2.DOWN*5.0,Vector3(1,1.6,1))
	_step(1)
	_at(north+Vector2.DOWN*5.0,eye)
	_step(12)
	t.check(guard.guide_side==0,"looking away and back can reveal it again")
	_walk_in()
	if not t.check(guard.endpoint(g.eye.position)==0 and _still() and _prompt("E  Ride to station"),"walk to the lit rail"):
		return false
	var before_ride: Transform3D = g.eye.transform
	for code in [KEY_G,KEY_R]:
		await _tap(code)
		t.check(g.eye.transform.is_equal_approx(before_ride) and not guard.discovered and j.kit.count==count
				and not j.kit.belt.garden_claimed and not g.charge,"only E boards even in reach")
	var expected_goal := "First ride charges Q" if unlocked else "First ride saves a Q charge"
	t.check(g.link.goal()==expected_goal and g.hud.objective_label.text==expected_goal and not g.charge
			and not j.kit.belt.garden_claimed and not j.kit.belt.snapshot().reserved,
			"first ride describes only the next real benefit, no charge on approach")
	var basis: Basis = g.eye.basis
	await _tap(KEY_E)
	_step(1)
	var stored := j.kit.belt.snapshot()
	var credited: int = j.kit.belt.charge_cost() if unlocked else 0
	if not t.check(guard.discovered and stored.garden and stored.reserved!=unlocked and g.charge==credited
			and g.notice_time>0 and (g.notice.contains("Q charged") if unlocked else g.notice=="Q charge saved for Shockwave")
			and g.eye.basis.is_equal_approx(basis)
			and g._near_station() and guard.endpoint(g.eye.position)<0 and j.kit.count==count and j.kit.cash==cash
			and j.kit.pending()==pending and j.milestone.lifetime==start,"one saved charge, no payment or camera rotation in transit"):
		return false
	if instant:
		return await _buy_now(cash,count,pending)
	if not await _resume_venue():
		return false
	g.set_physics_process(false)
	t.check(not "ride" in g.link.goal().to_lower() and g.notice_time<=0,
			"one goal and no second task beside it: a used ride does not solicit a first trip on reload")
	t.check(j.kit.belt.snapshot().reserved!=unlocked and g.garden_pass.discovered and j.kit.count==count
			and j.kit.belt.garden_claimed and g.charge==credited and j.kit.belt.ready("shock")==unlocked
			and j.kit.pending()==pending and j.kit.cash==cash,"cold reload preserves bag, charge and reservation exactly")
	_at(Vector2(-2,9.2),Vector3(south.x,1.85,south.y))
	_step(24)
	if not t.check(g._near_station() and g.garden_pass.endpoint(g.eye.position)==1 and _still() and _prompt("E  Unload"),
			"sale wins in the overlap with a loaded bag"):
		return false
	pose = g.eye.transform
	await _tap(KEY_E)
	_step(1)
	t.check(j.kit.cash==cash+pending and not j.kit.count and g.eye.transform.is_equal_approx(pose)
			and _prompt("E  Ride to North Garden"),"pay once then let the empty bag board on another press")
	var price := 0
	if not unlocked:
		price = j.kit.price("shock")
		t.check(price==150 and not j.kit.level("shock") and not j.kit.belt.ready("shock"),
				"a saved first ride pays for a charge only, not the ability")
		await _tap(KEY_B)
		if not await _choose(g.pages.shop,"AbilitiesTab"):
			return false
		t.check(j.kit.cash==cash+pending and j.kit.belt.snapshot().reserved and not g.charge,
				"opening Abilities is not a purchase or a grant")
		var claim = g.pages.shop.find_child("Note",true,false)
		g.pages.shop.find_child("Buy_shock",true,false).grab_focus()
		t.check(claim and claim.is_visible_in_tree() and claim.text.begins_with("Q charge saved"),
				"the real Abilities page explains the saved Q")
		if not await _choose(g.pages.shop,"Buy_shock"):
			return false
		t.check(claim and not claim.text.contains("saved"),"a purchased charge no longer appears reserved")
		await _tap(KEY_ESCAPE)
	if not t.check(g.playing and j.kit.cash==cash+pending-price and g.charge==g._charge_cost()
			and j.kit.level("shock")==1 and not j.kit.belt.snapshot().reserved,"one real charge after sale or after unlocking Q"):
		return false
	await _tap(KEY_E)
	_step(1)
	t.check(g.eye.position.z<0 and g.eye.basis.is_equal_approx(pose.basis) and g.charge==g._charge_cost(),"take empty bag back north without another reward")
	# Spend it on a live column away from the cleared aisle.
	var at := Vector2.INF
	for c in g.field.CELLS:
		var p: Vector2 = g.field.centers[c]
		if g.field.remaining[c]>0 and p.distance_squared_to(Vector2(4,4))<2.25:
			at = p
			break
	if not t.check(at.is_finite(),"live paper for the Q commitment"):
		return false
	_at(at+Vector2(0,1.1),Vector3(at.x,g.field.height(at),at.y))
	await _tap(KEY_Q)
	_step(1)
	var picked := j.kit.count
	if not t.check(not g.charge and picked>0 and j.milestone.lifetime==start+picked,"one productive charge before second return"):
		return false
	_at(north+Vector2.DOWN*5.0,eye)
	_step(15)
	t.check(g.link.goal()=="Station arch   ·   2.7 m" and not g.link.goal().contains("First ride"),
			"loaded shortcut remains useful without a second free charge")
	_at(north+Vector2.DOWN*1.8,eye)
	await _tap(KEY_E)
	_step(1)
	if not t.check(g._near_station() and g.link.prompt()=="E  Unload" and not g.charge and j.kit.count==picked and
			not (g.notice_time>0 and g.notice.contains("E to unload")),"one prompt on return, no charge or payment"):
		return false
	await _tap(KEY_ESCAPE)
	if not await _resume_venue():
		return false
	return t.check(j.milestone.lifetime==start+picked and j.kit.count==picked and not g.charge
			and j.kit.belt.garden_claimed and not j.kit.belt.snapshot().reserved
			and j.kit.cash==cash+pending-price and g.garden_pass.discovered,"spent charge and held batch survive the second cold reload")

func _sell_on_landing() -> bool:
	# Use a real E press on both sides. Step only the active scene's clock,
	# including the three ticks before the second press.
	if not await _resume_venue() or not t.check(g.low==low_mode,"preset on immediate return"):
		return false
	g.set_physics_process(false)
	var north: Vector2 = Pass.STOPS[0]
	var expected := "Q charge saved for Shockwave"
	if charged:
		expected = "Glasshouse Express   ·   Garden pass found"
	elif unlocked:
		expected = "Glasshouse Express   ·   Q charged"
	var wallet := j.kit.cash
	var due := j.kit.pending()
	var held := j.kit.count
	var report := j.pace().cash_paid
	var booked := lifetime
	var reserved := not charged and not unlocked
	var after: int = 0 if reserved else j.kit.belt.max_charge()
	_at(north+Vector2.DOWN*1.8,Vector3(north.x,1.85,north.y))
	if not t.check(held>0 and due>0 and _prompt("E  Ride to station") and not g.garden_pass.discovered
			and not j.kit.belt.garden_claimed and not j.kit.belt.snapshot().reserved
			and g.charge==(after if charged else 0),"staged load and initial Q before a first ride"):
		return false
	var basis: Basis = g.eye.basis
	await _tap(KEY_E)
	_step(3)
	var remaining: float = g.notice_time
	if not t.check(g.garden_pass.discovered and j.kit.belt.garden_claimed and g.charge==after
			and j.kit.belt.snapshot().reserved==reserved and j.kit.cash==wallet and j.kit.count==held
			and remaining>2.0 and g.notice==expected and g.hud.notice_label.text==expected
			and g.hud.notice_panel.is_visible_in_tree() and _prompt("E  Unload")
			and g.eye.basis.is_equal_approx(basis),"first ride arrives with a visible reward and the original load"):
		return false
	var landing: Transform3D = g.eye.transform
	await _tap(KEY_E)
	_step(1)
	t.check(g.notice==expected and is_equal_approx(g.notice_time,remaining-DT)
			and g.hud.notice_panel.is_visible_in_tree() and g.hud.notice_label.text==expected,
			"sale keeps the original first ride message and timeout")
	t.check(j.kit.cash==wallet+due and not j.kit.count and not j.kit.pending() and j.pace().cash_paid==report+due
			and g.charge==after and j.kit.belt.snapshot().reserved==reserved
			and j.milestone.lifetime==booked and g.eye.transform.is_equal_approx(landing),
			"same press settles once without another ride, turn, charge or lifetime credit")
	_step(int(remaining/DT)-30)
	t.check(g.notice_time>0.0 and g.notice_time<1.0 and g.notice==expected
			and g.hud.notice_panel.is_visible_in_tree() and g.hud.notice_label.text==expected,
			"first ride message survives the receipt")
	_step(96)
	t.check(g.notice_time<=0 and not g.hud.notice_panel.visible and j.kit.cash==wallet+due,
			"original timer expires with no second payment")
	if not await _resume_venue():
		return false
	return t.check(j.kit.cash==wallet+due and not j.kit.count and not j.kit.pending()
			and j.pace().cash_paid==report+due and j.milestone.lifetime==booked and g.garden_pass.discovered
			and j.kit.belt.garden_claimed and g.charge==after and j.kit.belt.snapshot().reserved==reserved
			and g.notice!=expected,"reopen paid once with the original Q outcome and no replay")

func _buy_now(cash: int, count: int, pending: int) -> bool:
	# B freezes this exact notice. Browsing must not spend the free charge.
	await _tap(KEY_B)
	if not await _choose(g.pages.shop,"AbilitiesTab"):
		return false
	t.check(g.notice_time>0 and g.notice==g.GARDEN_RESERVED and j.kit.belt.snapshot().reserved,
			"browsing before the first unlock preserves the reward")
	if not await _choose(g.pages.shop,"Buy_shock"):
		return false
	await _tap(KEY_ESCAPE)
	_step(1)
	if not t.check(g.playing and not (g.notice_time>0 and g.notice==g.GARDEN_RESERVED)
			and j.kit.cash==cash-150 and g.charge==g._charge_cost() and not j.kit.belt.snapshot().reserved,
			"returning to the floor after the purchase retires the saved-charge notice"):
		return false
	if not await _resume_venue():
		return false
	return t.check(g.garden_pass.discovered and j.kit.belt.garden_claimed and j.kit.level("shock")==1
			and g.charge==g._charge_cost() and not j.kit.belt.snapshot().reserved and j.kit.cash==cash-150
			and j.kit.count==count and j.kit.pending()==pending,"early purchase saved once without unloading")
