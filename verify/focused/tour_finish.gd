extends "res://verify/focused/connected_restart.gd"
## Stage a 351-piece search with two portraits recovered, one hung and
## a full bag. Pilot E, B, F and the title menu on the connected scene.
const STEP := 1.0/60.0
const BUY := "B  Find $45 in Skills"
const USE := "F  Mark remaining paper"
const OFFER = preload("res://game/campaign/find_offer.gd")

func _initialize() -> void:
	t = Fixture.new("tour-finish")
	path = Fixture.arg("save-dir")
	var args := PackedStringArray(["--save-dir="+path])
	if "--low" in OS.get_cmdline_user_args():
		args.append("--low")
	if OS.get_cmdline_user_args()!=args or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	scene_changed.connect(func(): current_scene.set_physics_process(false))
	_drive.call_deferred()

func _stage() -> bool:
	if not _open() or not j.begin() or not _hotel() or not j.earn("key101"):
		return false
	var f := Field.new()
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	f.lost_key = true
	var size := j.kit.capacity()
	while f.live_count>351+size:
		if not _lot(f,mini(size,f.live_count-351-size)) or j.tour.unload()<=0:
			return false
	if not _lot(f,size):
		return false
	var save := f.snapshot()
	save.gallery_found = 5
	save.gallery_mask = 1
	j.hotel.settings.low_graphics = "--low" in OS.get_cmdline_user_args()
	return j.checkpoint(save) and _open() and j.current==2 and j.kit.count==size and not j.kit.level("find")

func _drive() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_stage(),"full paid loadout, one carried frame and 351 pieces left"):
		t.check(await _exercise(),"two archways, one hanging, a sale and an optional search")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func _pose(g, x: float, z: float) -> void:
	var point := Vector2(x,z)
	t.check(g.room.contains_player(point) and g.station.can_walk(point),"walkable "+str(point))
	g.eye.position = Vector3(x,1.64+g.field.footing(point),z)
	g.eye.rotation = Vector3(-0.12,-PI/2,0)
	g._update_hud()

func _ticks(g,n: int) -> void:
	for i in n:
		g._physics_process(STEP)

func _locked(g, message: String) -> void:
	var door = g.doors.forward
	var approach: Vector2 = door.approach()
	_pose(g,approach.x,approach.y)
	g.eye.look_at(door.global_position+Vector3.UP*1.6)
	g._update_hud()
	var before: Transform3D = g.eye.transform
	t.check(g.doors.facing(g.eye)==door and not door.unlocked and g.link.prompt()==message
			and g.hud._prompt_text==message and not g.pages.arrow.visible,"forward door lists the exact remaining work")
	var notice: String = g.notice
	await _tap(KEY_E)
	t.check(g.playing and g.journey.current==2 and g.eye.transform==before
			and g.link.prompt()==message and g.notice==notice,"locked door stays readable after E without a second notice")

func _arches(g) -> void:
	for side: int in [-1,1]:
		var z := side*8.85
		_pose(g,11.4,z)
		t.check(g.link.goal()=="Unload at the station" and g.link.guidance()==Vector2.ZERO,
				"full on the floor keeps the sale objective")
		for x: float in [11.9,12.8]:
			_pose(g,x,z)
			var before: Transform3D = g.eye.transform
			var text: String = g.hunt.prize(g.eye)
			var heading: Vector2 = g.hunt.Door.bearing(g.eye,Vector2(16.25,z))
			t.check(g.link.goal()==text and g.hud.objective_label.text==text
					and g.link.guidance().is_equal_approx(heading) and g.link.prompt().is_empty()
					and before==g.eye.transform and g._in_gallery()==(x>12.35),
					"full bag at the opening follows the carried portrait "+str(g.eye.position))

func _hang(g,id: int) -> bool:
	var target: Vector3 = g.gallery.panels[id].global_position
	_pose(g,16.25,target.z)
	g.eye.look_at(target)
	g._update_hud()
	if not t.check(g.link.prompt().begins_with("E  Hang ") and not g.pages.arrow.visible
			and g.link.goal()==g.hunt.PRIZES[id],"a stand is an action even with a full bag"):
		return false
	await _tap(KEY_E)
	return t.check(bool(g.hunt.placed & (1<<id)) and not g.save_failed,"placed and checkpointed")

func _exercise() -> bool:
	if not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	var g = current_scene
	var kit = g.journey.kit
	var low := "--low" in OS.get_cmdline_user_args()
	if not t.check(g.low==low and g.field.live_count==351 and g.hunt.found==5 and g.hunt.placed==1
			and kit.count==kit.capacity(),"reopened checkpoint and preset"):
		return false
	var cash: int = kit.cash
	var due: int = kit.pending()
	await _locked(g,"Clean 351 scraps and hang 2 portraits")
	_arches(g)
	if not await _hang(g,2):
		return false
	_pose(g,12.80,8.85)
	t.check(g.link.goal().begins_with("Look round: "),"first the hall shows what the portrait did")
	g.hunt.ballroom.settle(g.hunt.placed)
	t.check(g.link.goal()=="Unload at the station" and g.link.guidance().is_equal_approx(
		g.hunt.Door.bearing(g.eye,Vector2(10.0,8.85))) and kit.cash==cash and kit.pending()==due,
		"hands empty, turn out and unload the same bag")
	await _locked(g,"Clean 351 scraps and hang 1 portrait")
	_pose(g,0,8)
	if not t.check(g.link.prompt()=="E  Unload","counter action has priority"):
		return false
	await _tap(KEY_E)
	_ticks(g,45)
	t.check(kit.count==0 and kit.cash==cash+due,"one complete deposit")
	_pose(g,0,0)
	_ticks(g,1260)
	t.check(g.link.prompt().is_empty() and g.link.guidance().is_normalized()
			and g.link.goal()=="Pick up the last portrait: Winter Garden","an exposed portrait takes priority over the last pieces")
	var site: Vector2 = g.hunt.sites[1]
	_pose(g,site.x,site.y-1)
	g.eye.look_at(g.hunt.works[1].global_position)
	if not t.check(g.link.prompt().begins_with("E  Pick up "),"last portrait ready"):
		return false
	await _tap(KEY_E)
	if not await _hang(g,1):
		return false
	if not t.check(g.hunt.placed==7 and not g.journey.can_leave(),"all hung, the last scraps still matter"):
		return false
	await _locked(g,"Clean 351 scraps for Winter Garden")
	return await _search(g)

func _wait_hint(g,expected: String) -> bool:
	for tick in 1500:
		_ticks(g,1)
		if g.link.prompt()==expected:
			return t.check(tick>=1198 and g.hud._prompt_text==expected
					and g.hud.prompt_panel.visible,"visible after 20 active seconds "+expected)
	return t.check(false,"expected optional hint "+expected)

func _search(g) -> bool:
	# The counter prompt and a pause must not consume any search time.
	var original: Journey = g.journey
	var kit = g.journey.kit
	var cash: int = kit.cash
	_pose(g,0,8)
	_ticks(g,1260)
	t.check(g.link.prompt().begins_with("B  Supplies") and not g.scan.visible,
			"station keeps its own prompt while idle")
	_pose(g,0,0)
	var before: Transform3D = g.eye.transform
	await _tap(KEY_ESCAPE)
	_ticks(g,1260)
	t.check(not g.playing and g.pages.mode=="pause" and not g.scan.visible,"pause freezes the search")
	await _tap(KEY_ESCAPE)
	if not await _wait_hint(g,BUY):
		return false
	t.check(g.playing and g.field.live_count==351 and kit.cash==cash and g.eye.transform==before
			and not g.scan.visible and not kit.level("find"),"suggestion cannot spend, scan, steer or sweep")
	await _tap(KEY_B)
	var shop = g.pages.shop
	if not t.check(g.pages.mode=="shop" and root.gui_get_focus_owner()==shop.find_child("AbilitiesTab",true,false)
			and shop.find_child("Buy_find",true,false).is_visible_in_tree() and kit.cash==cash,
			"B shows Abilities with safe tab focus"):
		return false
	if not await _choose(shop,"Buy_find"):
		return false
	await _tap(KEY_B)
	if not t.check(g.playing and kit.level("find")==1 and kit.cash==cash-45 and not g.scan.visible,
			"Find purchase costs $45 and does not trigger"):
		return false
	if not await _wait_hint(g,USE):
		return false
	await _tap(KEY_F)
	_ticks(g,1)
	t.check(g.scan.visible and g.link.prompt().is_empty() and kit.cash==cash-45 and g.eye.transform==before,
			"only intentional F marks the paper, free and camera neutral")
	_ticks(g,484)
	t.check(not g.scan.visible and g.field.live_count==351,"marks expire without collecting")
	_ticks(g,1260)
	t.check(g.link.prompt().is_empty(),"once per visit and funding state")
	await _tap(KEY_ESCAPE)
	if not await _choose(g.pages.menus,"TitleButton") or not await _arrive(HOTEL_SCENE):
		return false
	if not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	var r = current_scene
	return t.check(r.journey!=original and r.journey.kit.cash==cash-45 and r.journey.kit.count==0
			and r.journey.kit.level("find")==1 and not r.scan.visible and r.field.live_count==351
			and r.hunt.placed==7 and not r.journey.can_travel(3),"Resume keeps the purchase and unfinished floor")
