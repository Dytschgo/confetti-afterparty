extends "res://verify/focused/connected_effects.gd"
## Synthetic IDs and sale lots follow the recorded Lobby spending order.
## A real station transfer, B, tab focus, purchase and F finish the test.
const Offer = preload("res://game/campaign/find_offer.gd")
const Kit = Offer.Kit

func _initialize() -> void:
	t = Fixture.new("finish-help")
	scene_changed.connect(func(): current_scene.set_physics_process(false))
	super._initialize()

func _run() -> void:
	_limits()
	_lane_only()
	_station_window()
	_last_pair()
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await process_frame
	await process_frame
	t.check(_recovery(),"complete the paid hint route")
	if current_scene:
		current_scene.process_mode = Node.PROCESS_MODE_DISABLED
		for player: AudioStreamPlayer in current_scene.find_children("*","AudioStreamPlayer",true,false):
			player.stop()
		current_scene.queue_free()
	await process_frame
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)

func _limits() -> void:
	var k := Kit.new()
	var advice := Offer.new()
	k.cash = 153
	for _frame in 2:
		advice.advance(24.0,k,9,true)
	t.check(advice.hint(k,9).is_empty() and k.buy("vacuum"),"by hand the vacuum remains the first recommendation")
	for _frame in 2:
		advice.advance(24.0,k,11,true)
	t.check(advice.hint(k,11).is_empty(),"no prompt above ten")
	advice.advance(0.1,k,10,true)
	advice.advance(19.95,k,10,true)
	t.check(advice.hint(k,10).is_empty(),"no prompt at 19.95 seconds")
	advice.advance(0.1,k,10,false)
	advice.advance(0.1,k,10,true)
	t.check(advice.hint(k,10).is_empty(),"active fan and full bag interrupt the search")
	advice.advance(19.9,k,10,true)
	t.check(advice.buying(k,10) and advice.hint(k,9).is_empty(),"exact price covers ten survivors and hint cannot follow a pickup")
	advice.advance(0.1,k,9,true)
	advice.advance(40.0,k,9,true)
	t.check(advice.hint(k,9).is_empty(),"cash notice once per visit")
	advice = Offer.new()
	k.cash = 43
	t.check(k.deposit_hotel(1,0),"one pending")
	advice.advance(0.1,k,1,true)
	advice.advance(20.0,k,1,true)
	t.check(advice.hint(k,1).is_empty(),"no suggestion even one dollar short after selling")
	t.check(k.deposit_hotel(1,0),"exact $45 with both pending")
	advice.advance(0.1,k,1,true)
	t.check(advice.hint(k,1).begins_with("Sell") and not advice.buying(k,1),"pending never pretends to be spendable")
	t.check(advice.hint(k,1,true)=="E  ·  Sell, then Find $45" and advice.hint(k,1).begins_with("Sell"),"E only where the counter can accept it")
	advice.advance(8.05,k,1,true)
	t.check(advice.hint(k,1).is_empty(),"reminder expires")
	advice.advance(30.0,k,1,true)
	t.check(advice.hint(k,1).is_empty(),"no repeated sell reminder")
	t.check(k.unload()==2,"settle both scraps")
	advice.advance(0.1,k,1,true)
	t.check(advice.buying(k,1),"guide to Abilities immediately after sale")
	t.check(k.buy("find") and advice.hint(k,1).is_empty(),"hide immediately on purchase")
	advice.advance(50.0,k,0,true)
	t.check(advice.hint(k,0).is_empty(),"clear takes precedence")

func _lane_only() -> void:
	var k := Kit.new()
	k.cash = 1072
	t.check(k.buy("vacuum") and k.cash==964,"staged club wallet")
	for left in [38,37,22,10]:
		var note := Offer.new()
		note.advance(0.1,k,left,true,false,true)
		note.advance(21.0,k,left,false,false,true)
		t.check(note.hint(k,left).is_empty(),"no hint in the fan blast")
		note.advance(19.9,k,left,true,false,true)
		t.check(not note.buying(k,left),"no early prompt at %d"%left)
		note.advance(0.11,k,left,true,false,true)
		t.check(note.buying(k,left)==(left<=37),"settled lane limit at %d"%left)
		note.advance(8.10,k,left,true,false,true)
		t.check(note.hint(k,left).is_empty(),"return to lane goal")
		note.advance(30.0,k,left,true,false,true)
		t.check(note.hint(k,left).is_empty(),"one offer per visit")
	t.check(k.cash==964 and not k.level("find"),"the hint does not buy anything")

func _station_window() -> void:
	var k := Kit.new()
	k.cash = 559
	for id in ["vacuum","wide","bag","tips","motor"]:
		t.check(k.buy(id),"replay station approach "+id)
	var helper := Offer.new()
	t.check(k.cash==11 and k.deposit_hotel(17,0) and k.pending()==34,"wallet at 510/520")
	helper.advance(0.1,k,10,true)
	helper.advance(7.95,k,10,true,true)
	t.check(helper.hint(k,10).is_empty(),"normal trips stay quiet")
	helper.advance(6.0,k,10,true)
	t.check(helper.hint(k,10).is_empty(),"away from the mat advice waits for 20 seconds")
	helper.advance(0.1,k,10,true,true)
	t.check(helper.hint(k,10).begins_with("Sell") and not helper.buying(k,10),
			"step 203 return to the mat offers a sale while still in range")
	helper.advance(10.0,k,10,true,true)
	t.check(helper.hint(k,10).is_empty(),"no nag while standing at counter")
	t.check(k.deposit_hotel(2,0) and k.pending()==38,"another two pieces before selling")
	helper.advance(0.1,k,8,true,true)
	helper.advance(24.0,k,8,true,true)
	t.check(helper.hint(k,8).is_empty(),"sell suggestion does not repeat")
	t.check(k.unload()==38,"earn the marker after approaching twice")
	helper.advance(0.01,k,8,true,true)
	t.check(helper.buying(k,8) and k.buy("find"),"paid sale shows the Abilities hint without delay")
	helper.dismiss()
	helper.advance(19.95,k,8,true,true)
	t.check(helper.hint(k,8).is_empty(),"no pitch after buying")
	helper.advance(0.1,k,8,true)
	t.check(helper.hint(k,8).begins_with("F ") and not helper.buying(k,8),"owned utility explains F only, no tab redirect")
	helper.advance(0.1,k,8,false)
	helper.advance(30.0,k,8,true)
	t.check(helper.hint(k,8).is_empty(),"the owned key prompt stops after use")

func _last_pair() -> void:
	var k := Kit.new()
	k.cash = 559
	for id in ["vacuum","wide","bag","tips","motor"]:
		t.check(k.buy(id),"replay funding "+id)
	t.check(k.cash==11 and k.deposit_hotel(25,0) and k.pending()==50,"wallet at 518/520")
	var helper := Offer.new()
	helper.advance(0.1,k,2,true)
	helper.advance(20.1,k,2,true)
	t.check(helper.hint(k,2).begins_with("Sell") and not k.buy("find"),"last pair needs a deposit")
	t.check(k.unload()==50 and k.cash==61,"partial sale with two scraps on floor")
	helper.advance(0.1,k,2,true)
	t.check(helper.buying(k,2) and k.buy("find") and k.cash==16,"affordable even with the last pair remaining")

func _recovery() -> bool:
	var h = current_scene
	if not _choose(h.ui,"StartButton"):
		return false
	var l = h.ledger
	var k = h.journey.kit
	var at := 0
	for lot in [18,18,18,18,18,18,84,84,84,67,66,19]:
		var ids := PackedInt32Array(range(at,at+lot))
		if not t.check(k.count+lot<=k.capacity() and l._commit_pickup(ids).size()==lot,"distinct Lobby pieces"):
			return false
		at += lot
		if at == 512:
			break
		if not t.check(l.begin_unload() and l.step_unload(3.0,true)==lot*(2 if at==493 else 1),"paid confirmed sale"):
			return false
		var buy: String = {108:"vacuum",276:"wide",360:"bag",427:"tips",493:"motor"}.get(at,"")
		if not buy.is_empty() and not t.check(h.journey.buy(buy),"paid "+buy):
			return false
	# The staged floor counts as swept, like a save opened here.
	h.lobby.restore()
	h.rebuild_paper()
	h.update_signs()
	if not t.check(k.cash==11 and k.pending()==38 and l.fields[0].left==8 and not k.level("find"),"same 512-piece wallet before Find"):
		return false
	h._physics_process(0.01)
	for _frame in 199:
		h._physics_process(0.1)
	_tap(KEY_ESCAPE)
	h._physics_process(5.0)
	_tap(KEY_ESCAPE)
	t.check(h.mode=="play" and h.objective_text().begins_with("Clean the Lobby"),"pause does not count toward the stall")
	h._physics_process(0.11)
	t.check(h.objective_text().begins_with("Sell") and h.objective_text().contains("$45"),"only affordable after sale")
	h.draw_ui()
	t.check(h.ui.hud.objective_label.is_visible_in_tree() and h.ui.hud.objective_label.text==h.objective_text(),"HUD displays pending guidance")
	var pending_note: String = h.objective_text()
	_tap(KEY_ESCAPE)
	h._physics_process(9.0)
	t.check(h.mode!="play" and h.objective_text().is_empty(),"pause hides live sale hint")
	_tap(KEY_ESCAPE)
	t.check(h.mode=="play" and h.objective_text()==pending_note,"active reminder survives a pause longer than its duration")
	var counter: Vector2 = h.venue.station()
	l.position = Vector3(counter.x+1.5,0,counter.y)
	h.update_pose()
	t.check(h.objective_text()=="E  ·  Sell, then Find $45","standing at counter offers the sale key")
	_tap(KEY_E)
	t.check(l.unload_elapsed>=0.0 and h.objective_text().is_empty(),"station transfer hides sell hint")
	for _frame in 31:
		h._physics_process(0.1)
	if not t.check(k.cash==49 and k.pending()==0 and h.objective_text().contains("Skills"),"sale teaches B when affordable"):
		return false
	h.draw_ui()
	t.check(h.ui.hud.objective_label.is_visible_in_tree() and h.ui.hud.objective_label.text==h.objective_text(),"HUD displays unlocked guidance")
	_tap(KEY_B)
	var desk = h.pages.shop
	t.check(root.gui_get_focus_owner()==desk.find_child("AbilitiesTab",true,false) and k.cash==49,"B selects tab without spending")
	if not _choose(desk,"Buy_find"):
		return false
	var receipt = desk.get_node("SupplyShell/Receipt")
	t.check(k.cash==4 and k.level("find")==1 and receipt.text.contains("Find") and receipt.text.contains("−$45"),"receipt names the one paid utility")
	_tap(KEY_B)
	_tap(KEY_F)
	t.check(h.scan.visible and h.scan.multimesh.visible_instance_count==8 and h.objective_text().begins_with("Clean the Lobby"),"F marks all eight with no sales pitch")
	for _frame in 201:
		h._physics_process(0.1)
	t.check(not h.scan.visible and h.objective_text().begins_with("Clean the Lobby"),"owned utility never re-advertised")
	_tap(KEY_B)
	return t.check(desk.find_child("Buy_motor",true,false).is_visible_in_tree() and k.cash==4,"ordinary shop opens Supplies again")
