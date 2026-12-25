extends "res://verify/focused/connected_gallery.gd"
## Clean connected campaign. Assisted targeting, no Find, boosts, staging,
## profile writes or model collection. For main floors only. Run headless
## with --fixed-fps 60 --audio-driver Dummy -- --save-dir=<new absolute path>.
const Journey = preload("res://game/campaign/journey.gd")
const Press = preload("res://game/campaign/winter_press.gd")


class Sweep extends WholeFloor.Route:
	var passed_seventy := false

	func _tick() -> void:
		super._tick()
		if not passed_seventy and tour.removed*10 >= tour.total()*7:
			passed_seventy = true
			if not f.live_count or game.doors.forward.unlocked or game.journey.can_travel(tour.stage+3):
				fault = "forward door at first 70% crossing"

	func _tap(code: Key) -> void:
		# These station sales are the only E input in the automated sweeps.
		if code==KEY_E and game.link.prompt()!="E  Unload":
			fault = "wrong sale prompt " + game.link.prompt()
		super._tap(code)

	func _walk(at: Vector2) -> void:
		if not game.press or not game.press.opened:
			super._walk(at)
			return
		# Route around the raised juice counter, never through the counter.
		_hold(false)
		chain = 0
		var box := Press.BOX.grow(0.31)
		if box.has_point(at):
			at.y = box.position.y-0.12 if at.y<0 else box.end.y+0.12
		var block := AABB(Vector3(box.position.x,-1,box.position.y),Vector3(box.size.x,2,box.size.y))
		if block.intersects_segment(Vector3(eye.x,0,eye.z),Vector3(at.x,0,at.y)) != null:
			var x := box.position.x-0.2 if _pos().x < box.get_center().x else box.end.x+0.2
			var z := box.position.y-0.2 if _pos().y<0 else box.end.y+0.2
			if _pos().x < box.position.x or _pos().x > box.end.x:
				_leg(Vector2(x,_pos().y))
			else:
				_leg(Vector2(_pos().x,z))
			_leg(Vector2(x,z))
			var end := box.position.y-0.2 if at.y<0 else box.end.y+0.2
			_leg(Vector2(x,end))
			if at.x < box.position.x or at.x > box.end.x:
				_leg(Vector2(at.x,end))
		_leg(at)


static func shop(h: Route.Pilot, g) -> bool:
	var kit = g.journey.kit
	await h.tap(KEY_B)
	if not h.expect(g.pages.mode == "shop", "B opens supplies"):
		return false
	var cash: int = kit.cash
	var purchases: Array[String] = []
	for id in ["motor","tips","speed","wide","bag"]:
		while kit.affordable(id):
			var price: int = kit.price(id)
			var tier: int = kit.level(id)
			if not await h.choose(g.pages.shop,"Buy_"+id):
				return false
			if not h.expect(kit.cash == cash-price and kit.level(id)==tier+1 and not g.save_failed,
					"%s next tier debits %d exactly once" % [id,price]):
				return false
			cash -= price
			purchases.append("%s %d -$%d" % [id,tier+1,price])
	await h.tap(KEY_ESCAPE)
	print("SHOP ",g.journey.title(g.journey.current)," ",purchases," wallet $",cash)
	return h.expect(g.playing and not kit.level("find"),"resume without Find")


static func forward(h: Route.Pilot, g, pilot) -> bool:
	var j = g.journey
	var source: int = j.current
	var next := source+1
	var door = g.doors.forward
	if not await _door(h,pilot,door):
		return false
	var menus = g.pages.menus
	var clock = j.pace()
	var heading := menus.find_child("PageHeading",true,false) as Label
	var graph := menus.find_child("PaceGraph",true,false) as Control
	var button := menus.get_button("TravelButton") as Button
	if not h.expect(g.pages.mode == "door" and g.pages.target == next and door.unlocked
			and door.destination == j.title(next) and clock.removed == clock.total
			and not clock.baseline and clock.seconds > 0 and graph != null and graph.is_visible_in_tree()
			and heading != null and heading.is_visible_in_tree() and heading.text == "On to " + door.destination
			and button != null and not button.disabled and button.is_visible_in_tree()
			and button.text == ("Finish journey" if source==Journey.LAST else "Continue")
			and not g.save_failed and not j.completed, "100% door report for " + j.title(next)):
		return false
	print("DOOR ",j.title(source)," -> ",j.title(next)," ",clock.removed,"/ ",clock.total)
	if not await h.choose(menus,"TravelButton"):
		return false
	await h.frames(4)
	if source == Journey.LAST:
		return h.expect(j.completed and g.pages.mode=="pause" and not g.save_failed
				and g.pages.menus.find_child("LastStopNote",true,false) != null,"confirmed Last Stop")
	return h.expect(j.current == next and h.get_tree().current_scene.playing,"entered " + j.title(next))


static func room(h: Route.Pilot, index: int) -> bool:
	var g = h.get_tree().current_scene
	var j = g.journey
	var total: int = Journey.TOTALS[index]
	if not h.expect(j.current == index and g.field.live_count == total and not g.doors.forward.unlocked
			and g.tour.quota() == total and not j.can_travel(index+1), "fresh locked " + j.title(index)):
		return false
	if index==3 and not h.expect(j.previous==2 and not "Ride" in g.notice
			and g.link.goal()=="Uncover the juice bar: a stronger pull"
			and g.link.prompt().is_empty() and not g.garden_pass.discovered and not j.kit.belt.garden_claimed,
			"Winter opens with the juice bar as its one goal"):
		return false
	if not await shop(h,g):
		return false
	var pilot := Sweep.new()
	var start: int = j.kit.cash
	var result := pilot.drive(g)
	print("FULL ",j.title(index)," ",JSON.stringify(result))
	var key: int = g.lost_key.value if g.field.lost_key else 0
	var sales: int = total * (1 + j.kit.level("tips"))
	if not h.expect(result.ok and pilot.passed_seventy and result.initial == total and result.removed == total
			and result.station_paid == sales and j.kit.cash == start + sales + key
			and j.kit.carry == 0 and j.kit.count == 0 and j.pace().removed == total
			and j.can_travel(index+1), "full paid floor, key, carry and door " + j.title(index)):
		return false
	await h.frames(4)
	if g.service:
		var aisle := -1.6 if index == Journey.Identity.EXPRESS else -2.6
		if not await _walk(h,pilot,Vector2(aisle,8.75)) or not await _walk(h,pilot,Vector2(aisle,4.5)):
			return false
	return await forward(h,g,pilot)


static func resume_ballroom(h: Route.Pilot) -> bool:
	await h.tap(KEY_ESCAPE)
	if not await h.choose(h.game.pages.menus,"ReturnAwayButton"):
		return false
	await h.frames(5)
	var g = h.get_tree().current_scene
	if not h.expect(g.journey.current == 2 and g.hunt.placed == 7 and g.hunt.found == 7
			and g.field.live_count == 0 and g.playing and g.doors.forward.unlocked, "Return Away to earned Ballroom"):
		return false
	var pilot := Sweep.new()
	pilot.game = g
	return await forward(h,g,pilot)


func _last_stop(h: Route.Pilot) -> bool:
	var g = current_scene
	var wallet: int = g.journey.kit.cash
	var levels: Dictionary = g.journey.kit.levels.duplicate()
	var total := 0
	for count: int in Journey.TOTALS:
		total += count
	if not h.expect(g.journey.milestone.lifetime == total,"all eleven floors credited exactly once"):
		return false
	if not await h.choose(g.pages.menus,"TitleButton"):
		return false
	await h.frames(4)
	h.game = current_scene
	if not h.expect(h.game.mode=="title" and not has_meta("journey_session"),"title after Last Stop"):
		return false
	if not h.expect(reload_current_scene()==OK,"cold reopen after Last Stop"):
		return false
	await scene_changed
	h.game = current_scene
	await h.frames(4)
	if not await h.select_campaign(true):
		return false
	await h.frames(6)
	var j = current_scene.journey
	return h.expect(j.completed and j.current==Journey.LAST and j.milestone.lifetime==total
			and j.kit.levels==levels and j.kit.cash==wallet and j.kit.count==0 and j.kit.carry==0
			and j.warning.is_empty() and current_scene.field.live_count==0,
			"completed profile restored intact on Midnight Express")


func rehearse() -> void:
	var dir := Fixture.arg("save-dir")
	if OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir=" + dir]) \
			or not dir.is_absolute_path() or DirAccess.dir_exists_absolute(dir) or FileAccess.file_exists(dir) \
			or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	Engine.time_scale = 3.0
	Input.use_accumulated_input = false
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var h := Route.Pilot.new()
	root.add_child(h)
	h.game = current_scene
	h.rehearsal = true
	await h.frames(3)
	if not await Route.run_hotel(h) or not await run_gallery(h) or not await _reopen(h) or not await resume_ballroom(h):
		h.fail("connected start or Return Away")
		return
	for index in range(3,Journey.LAST+1):
		if not await room(h,index):
			h.fail("connected floor %d" % index)
			return
	if not await _last_stop(h):
		h.fail("Last Stop recovery")
		return
	# The fixed clock runs much faster than the Dummy mixer at the last
	# cold reopen. Release the room and let its music playback drain.
	current_scene.queue_free()
	await process_frame
	await process_frame
	OS.delay_msec(300)
	print("FOCUSED connected-tour PASS: eleven main floors, no Find, Last Stop and two cold reopens")
	quit()
