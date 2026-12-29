extends "res://verify/focused/shift_receipts.gd"
## Staged cargo, poses and funds. The real controllers, input and HUD own
## transfers. Only the dedicated Collection runner may create this profile.
const HallField = preload("res://game/scale/field.gd")

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path,"--collection-06"]) \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path) \
			or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	t = Fixture.new("collection-unload")
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await process_frame
	var ok := _choose(current_scene.ui,"StartButton") and _prepare_bag() and _hotel_sale(false)
	if ok:
		ok = await _visit(2) and _ballroom_sales() and await _reopen()
	if ok:
		ok = await _visit(4) and _freight_sales() and await _reopen()
	if ok:
		current_scene.link.travel(0)
		ok = await _arrive("res://main.tscn") and _hotel_sale(true) and await _reopen()
	t.check(ok,"timed and instant sales survive travel and cold Resume")
	if current_scene:
		current_scene.process_mode = Node.PROCESS_MODE_DISABLED
		for player: AudioStreamPlayer in current_scene.find_children("*","AudioStreamPlayer",true,false):
			player.stop()
		current_scene.queue_free()
	await process_frame
	await create_timer(0.5).timeout
	t.finish(self)

func _prepare_bag() -> bool:
	var k = current_scene.journey.kit
	# Bag III can be bought before the first clear, even without a vacuum.
	k.cash = 30+120+649
	if not t.check(k.collection and k.buy("bag") and k.buy("bag") and k.capacity()==500
			and k.price("bag")==650 and not k.affordable("bag") and not k.buy("bag") and k.cash==649,
			"Bag III still needs the full price"):
		return false
	k.cash += 1
	if not t.check(k.buy("bag") and k.cash==0 and k.capacity()==5000 and not k.level("vacuum"),
			"pay exactly $650 in the untouched Lobby for 5,000 slots"):
		return false
	# Enough for the vacuum and every Easy Empty part.
	k.cash = 900000000
	if not t.check(k.buy("vacuum") and k.capacity()==5000,"the vacuum leaves storage alone"):
		return false
	# A carried hotel set plus the starter grant pays for Find and three casts.
	var j = current_scene.journey
	var cash: int = k.cash
	if not t.check(j.earn("skate") and j.earn("remote") and j.skill_points()==4,"stage a complete hotel set"):
		return false
	for id in ["find","annihilator","prism_ricochet","phantom_express"]:
		if not t.check(j.train_skill(id),"train "+id):
			return false
	return t.check(k.cash==cash and j.skill_points()==0 and k.belt.equipped_ids()==["annihilator","prism_ricochet","phantom_express"],
			"all three active slots cost SP only")

func _hotel_sale(instant: bool) -> bool:
	var g = current_scene
	var j = g.journey
	var k = j.kit
	var cash: int = k.cash
	var paid: int = j.pace().cash_paid
	var p: Vector2 = g.venue.station_approach(1.52)
	g.ledger.position = Vector3(p.x,0,p.y)
	g.ledger.yaw = PI/2
	g.ledger.pitch = -0.18
	g.update_pose()
	if not t.check(g.mode=="play" and g.near_station() and k.deposit_hotel(11,0),"staged Lobby deposit"):
		return false
	_tap(KEY_E)
	if not instant:
		g._physics_process(g.ledger.unload_duration*0.5)
		g._process(0.01)
		t.check(g.ui.hud.unload_value.text=="50%" and g.ledger.unload_duration<1.0 and k.cash==cash and k.count==11,"Lobby halfway")
		g._physics_process(1.4)
	g._process(0.01)
	return t.check(not j.unloading() and not g.ui.hud.unload_panel.visible and k.cash==cash+11 \
			and not k.count and j.pace().cash_paid==paid+11,"Lobby pays once, instant=%s"%instant)

func _ballroom_sales() -> bool:
	var g = current_scene
	var j = g.journey
	var k = j.kit
	var hud = g.hud
	t.check(g.field.fringe_recipe==HallField.HEAP_FRINGE and j.hotel.kit==k and j.tour.kit==k,
			"Ballroom keeps its window edge recipe and the same kit as the hotel")
	_at(g,0,8.6)
	var delays := [2.8,2.2,1.8,1.4,1.1,0.8]
	for tier in delays.size():
		if tier and not t.check((not k.half_next("empty") or k.buy("empty")) and k.buy("empty"),"buy Easy Empty "+str(tier)):
			return false
		var held: int = k.capacity() if tier==1 else 1800
		var seconds: float = delays[tier]
		var cash: int = k.cash
		var paid: int = j.pace().cash_paid
		var boost: float = k.transfer_left
		var chimes := cues.count(&"money")
		if not t.check(k.deposit(held) and g.link.prompt()=="E  Unload "+Metal.money(held)+"    B  Supplies","loaded station, tier "+str(tier)):
			return false
		if tier==0:
			_at(g,0,6.8)
			g.eye.rotation.y = PI
			t.check(g.link.prompt()=="Move closer to sell","same out-of-range cue as the Lobby")
			_tap(KEY_E)
			t.check(not j.unloading() and k.count==held and k.cash==cash,"approach guidance cannot start a sale")
			_at(g,0,8.6)
		_tap(KEY_E)
		g._update_hud()
		if not t.check(j.unloading() and g.journey.hotel.unload_duration==seconds and j.intake_blocked() \
				and hud.unload_panel.is_visible_in_tree() and hud.unload_value.text=="0%" \
				and hud.unload_caption.text=="Unloading" and not hud.prompt_panel.visible,
				"one progress bar from zero at tier "+str(tier)):
			return false
		g._physics_process(seconds/2)
		for key in [KEY_E,KEY_Q,KEY_X,KEY_C]:
			_tap(key)
		t.check(hud.unload_value.text=="50%" and not g._can_draw_paper() and not g._sweep(false) \
				and k.belt.ready("annihilator") and k.belt.ready("prism_ricochet") and k.belt.ready("phantom_express")
				and k.count==held and k.cash==cash,
				"no repeat, cast or intake while transferring")
		if tier==0:
			_tap(KEY_ESCAPE)
			g._physics_process(3.0)
			t.check(not g.playing and is_equal_approx(j.hotel.unload_progress(),0.5) and k.cash==cash,"pause freezes sale")
			_tap(KEY_ESCAPE)
			_at(g,0,6.5)
			t.check(not j.unloading() and not hud.unload_panel.visible and k.count==held and k.cash==cash \
					and g.notice=="Unload cancelled — paper kept","walking away keeps the unsold lot")
			_at(g,0,8.6)
			_tap(KEY_E)
			g._physics_process(seconds/2)
		g._physics_process(seconds/2-0.002)
		t.check(hud.unload_value.text=="99%" and k.cash==cash and k.count==held and k.pending()==held \
				and k.transfer_left==boost and j.pace().cash_paid==paid and cues.count(&"money")==chimes,
				"no early credit, receipt, chime or new boost")
		g._physics_process(0.002)
		_tap(KEY_E)
		if not t.check(not j.unloading() and not hud.unload_panel.visible and not k.count and k.cash==cash+held \
				and k.transfer_left==2*tier and k.transfer_armed==(tier>0) and j.pace().cash_paid==paid+held \
				and cues.count(&"money")==chimes+1 and not g.save_failed,"single settlement at tier "+str(tier)):
			return false
	return true

func _freight_sales() -> bool:
	var g = current_scene
	var j = g.journey
	var k = j.kit
	t.check(g.field.fringe_recipe==HallField.MAP_FRINGE and g.field.floor_area!=null \
			and g.room.floor_area==g.field.floor_area and j.hotel.kit==k and j.tour.kit==k,
			"later hall shares the paper surface, walking outline and kit on actual entry")
	var cash: int = k.cash
	var east: Vector2 = Port.STOPS[1]
	var west: Vector2 = Port.STOPS[0]
	_at(g,east.x-1.6,east.y)
	if not k.deposit(20):
		return false
	_tap(KEY_E)
	g.link.action("donate",3)
	g.link.action("resume",null)
	t.check(j.donated==3 and k.count==17 and k.cash==cash and not j.unloading(),"gift remains voluntary and unpaid")
	_at(g,west.x+1.6,west.y)
	_tap(KEY_E)
	t.check(not j.unloading() and k.count==17 and k.cash==cash,"retired west chute does not sell cargo")
	_at(g,0,8.6)
	_tap(KEY_E)
	g._physics_process(0.4)
	t.check(g.hud.unload_value.text=="50%" and k.count==17 and k.cash==cash,"mapped Ocean station follows Easy Empty V")
	g._physics_process(0.4)
	if not t.check(not k.count and j.pace().cash_paid==17 and k.cash==cash+17 and k.buy("empty") and k.buy("empty"),"station sale and final tier"):
		return false
	cash = k.cash
	_at(g,0,8.6)
	if not k.deposit(1800):
		return false
	_tap(KEY_E)
	g._update_hud()
	return t.check(not j.unloading() and not g.hud.unload_panel.visible and not k.count and k.cash==cash+1800 \
			and j.pace().cash_paid==1817 and k.transfer_armed and k.transfer_left==12 and not g.save_failed,
			"VI pays on E without a frame or progress flash, with twelve seconds armed")
