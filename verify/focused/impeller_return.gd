extends "res://verify/focused/connected_restart.gd"
## Stage a Tidal room with a claimed service part. Use real checksummed travel,
## Late Checkout and the shop controls to exercise the return path.
const Shop = preload("res://ui/campaign_shop.gd")
var shop := Shop.new()

const Supplies = preload("res://game/campaign/supplies.gd")

func _initialize() -> void:
	t = Fixture.new("impeller-return")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		shop.free()
		quit(2)
		return
	_test.call_deferred()

func _test() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	var screen := Control.new()
	screen.size = Vector2(1280,720)
	root.add_child(screen)
	screen.add_child(shop)
	t.check(await _exercise(),"Tidal service return and permanent sweep")
	if current_scene:
		current_scene.queue_free()
	screen.free()
	ship.free()
	# Allow the asynchronous Dummy mixer to release the retired room sounds.
	var drained := Time.get_ticks_msec()+440
	while Time.get_ticks_msec()<drained:
		await process_frame
		OS.delay_msec(8)
	t.finish(self)

func _preview(value: String) -> bool:
	var before := j.kit.snapshot()
	shop.open_shop(j)
	var detail: String = shop.fact("wide").detail
	return t.check(detail==value+" m radius" and before==j.kit.snapshot(),"Big Sweep preview "+detail)

func _exercise() -> bool:
	if not _open() or not j.begin():
		return false
	var legacy := Ledger.new()
	if not legacy.setup(4819,""):
		return false
	legacy.levels.vacuum = 1
	if not t.check(is_equal_approx(legacy.radius(),0.74) and is_equal_approx(j.hotel.radius(),Supplies.HAND_REACH_M),
			"standalone legacy vacuum and connected hand retain stock radius"):
		return false
	j.visited |= 1 << 9
	j._select(9)
	j.kit.levels.vacuum = 1
	j.kit.levels.motor = 5
	var f := Field.new()
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	for amount in [520000,480000]:
		if not _lot(f,amount) or j.tour.unload()<=0:
			return false
	var data := f.snapshot()
	data.service = [0,0,0,true]
	lifetime += 1920
	if not j.checkpoint(data) or not await _title() or not await _choose(current_scene.ui,"ResumeButton") \
			or not await _arrive(VENUE_SCENE):
		return false
	if not t.check(current_scene.service.claimed and is_equal_approx(current_scene._brush_radius(false),2.29),
			"Tidal sweep includes the claimed Impeller exactly once"):
		return false
	await _tap(KEY_ESCAPE)
	if not await _choose(current_scene.pages.menus,"OtherRoomsButton") or not await _choose(current_scene.pages.menus,"Visit0") or not await _arrive(HOTEL_SCENE):
		return false
	j = current_scene.journey
	if not t.check(j.current==0 and j.kit.items.has("impeller")
			and is_equal_approx(j.hotel.radius(),2.29),"Tidal return adds 0.8 m to Motor V"):
		return false
	if not _open() or not t.check(is_equal_approx(j.hotel.radius(),2.29) and j.kit.items.has("impeller"),
			"reload restores one copy of the bonus") or not _preview("2.29 › 2.61"):
		return false
	if not t.check(not j.restart(4819).is_empty() and _open() and j.kit.items.has("impeller")
			and not j.kit.level("vacuum") and is_equal_approx(j.hotel.radius(),Supplies.HAND_REACH_M),"replay retains Pearl without hand bonus"):
		return false
	if not _preview("1.54 › 1.86"):
		return false
	# Stage equipment funding independently of the sample scrap.
	j.kit.cash = 1000
	if not j.kit.buy("vacuum") or not _preview("1.54 › 1.86"):
		return false
	if not t.check(is_equal_approx(j.hotel.radius(),1.54) and j.kit.buy("wide")
			and is_equal_approx(j.hotel.radius(),1.86),"actual fitted vacuum and Big Sweep I match the preview"):
		return false
	if not _preview("1.86 › 2.18") or not j.checkpoint() or not _open():
		return false
	if not j.kit.buy("shock") or not j.kit.buy("magnet"):
		return false
	j.hotel.shock_active = true
	if not t.check(is_equal_approx(j.hotel.radius(),3.95),"Shockwave I does not inherit sweep bonus"):
		return false
	j.hotel.shock_active = false
	if not t.check(j.kit.belt.activate("magnet") and j.kit.belt.radius_bonus()>0.0
			and is_equal_approx(j.hotel.radius(),1.86+j.kit.belt.radius_bonus()),"Magnet adds its temporary radius once"):
		return false
	j.kit.belt.tick(60.0)
	if not j.checkpoint() or not _open() or not is_equal_approx(j.hotel.radius(),1.86):
		return false
	# Compare the same seed and pose against the stock Big Sweep I ledger.
	legacy.levels.width = 1
	var target := Vector2(0,4)
	var eye := Vector3(0,1.64,6)
	var ordinary := legacy.take(target,eye)
	var enhanced := j.hotel.take(target,eye)
	for id in enhanced:
		var distance: float = j.hotel.fields[0].points[id].distance_to(target)
		if distance>1.06 and distance<=1.86:
			return t.check(id not in ordinary and legacy.fields[0].alive[id]==1
					and j.hotel.fields[0].alive[id]==0 and j.kit.count==enhanced.size(),
					"extra annulus captures and credits real Lobby ID %d at %.3f m"%[id,distance])
	return false
