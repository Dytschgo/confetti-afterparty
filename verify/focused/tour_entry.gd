extends SceneTree
## A short, staged integration check. connected_route covers the complete live
## hotel walk. Here only the bulk picks and actor positions are staged.
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("tour-entry")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

# Replay the same hand movement with the viewport deltas that Godot
# delivers at 720p, 1080p and 1440p, then exercise a local-only event.
func _same_look(scene, hotel: bool) -> bool:
	var start: Vector2 = Vector2(scene.ledger.yaw,scene.ledger.pitch) if hotel else Vector2(scene.eye.rotation.y,scene.eye.rotation.x)
	var gain: float = scene.ledger.settings.sensitivity if hotel else scene.sensitivity
	var raw := Vector2(72,-18)
	var ok := true
	for stretch: float in [1.0,1.5,2.0,0.0]:
		var e := InputEventMouseMotion.new()
		e.relative = raw/maxf(stretch,1.0)
		e.screen_relative = raw if stretch>0 else Vector2.ZERO
		scene._input(e)
		var result: Vector2 = Vector2(scene.ledger.yaw,scene.ledger.pitch) if hotel else Vector2(scene.eye.rotation.y,scene.eye.rotation.x)
		ok = ok and result.distance_to(start-raw*(0.0023*gain))<0.00001
		e.relative = -e.relative
		e.screen_relative = -e.screen_relative
		scene._input(e)
	if not ok:
		printerr("Mouse turn depends on viewport stretch, hotel=",hotel)
	return ok

func _run() -> void:
	var folder := Fixture.arg("save-dir")
	if not folder.is_absolute_path() or DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(folder):
		quit(2)
		return
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await process_frame
	await _route(folder)
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self, 0.3)
	if not t.failures:
		print("TOUR ENTRY PASS")
	t.finish(self)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	current_scene._input(e)


func _click(panel: Node, id: String) -> bool:
	var b := panel.find_child(id,true,false) as Button
	if not t.check(b!=null and b.is_visible_in_tree() and not b.disabled,"available "+id):
		return false
	b.pressed.emit()
	return true


func _arrive(path: String) -> bool:
	for i in 20:
		await process_frame
		if current_scene and current_scene.scene_file_path==path:
			await process_frame
			return true
	return t.check(false,"no transition to "+path)


func _sell(l) -> bool:
	var due: int = l.pending
	return due>0 and l.begin_unload() and l.step_unload(4,true)==due and l.bag==0


# Keep one ordinary piece outside the fan lane. Use the same deposit and sale
# transactions as a normal hotel, never a fabricated balance or bag overflow.
func _stage(g) -> int:
	var l = g.ledger
	var f = l.fields[l.room]
	var last := -1
	var batch := PackedInt32Array()
	for id in f.points.size():
		if last<0 and id<f.remote_begin and not f.in_lane(f.points[id]):
			last = id
			continue
		batch.append(id)
		if batch.size()==l.capacity():
			if l._commit_pickup(batch).size()!=batch.size() or not _sell(l):
				return -1
			batch.clear()
	if not batch.is_empty() and (l._commit_pickup(batch).size()!=batch.size() or not _sell(l)):
		return -1
	g.update_signs()
	return last


func _report(g, destination: int) -> bool:
	var l = g.ledger
	var door = g.venue.doors.forward
	var id := _stage(g)
	if not t.check(id>=0 and l.fields[l.room].left==1,"staged one remaining before "+str(destination)):
		return false
	if l.room==1:
		l.ending = l.fan and l.lane_left()==0
		t.check(l.ending and g.mode=="play","cleared fan lane leaves room playable")
	var at: Vector2 = door.approach()
	l.position = Vector3(at.x,0,at.y)
	l.yaw = door.rotation.y
	l.pitch = 0
	g.update_pose()
	_key(KEY_E)
	if not t.check(g.near_door() and not door.unlocked and not g.journey.can_leave() and g.mode=="play","E blocked even at one remaining"):
		return false
	if not t.check(l.take(l.fields[l.room].points[id]).size()==1 and l.reward_clear()>0 and l.reward_clear()==0,"last pickup and unique room bonus"):
		return false
	g.update_signs()
	_key(KEY_E)
	if not t.check(door.unlocked and g.mode=="door" and g.pages.target==destination and g.journey.current==destination-1,"perfect clear offers travel without crossing"):
		return false
	var heading := g.pages.menus.find_child("PageHeading",true,false) as Label
	var next := g.pages.menus.get_button("TravelButton") as Button
	t.check(heading and heading.is_visible_in_tree() and heading.text=="On to "+door.destination
			and next and next.text=="Continue" and next.has_focus(),"report names destination and focuses Continue")
	_key(KEY_ESCAPE)
	t.check(g.mode=="play" and g.journey.current==destination-1,"report cancel stays in place")
	_key(KEY_E)
	return _click(g.pages.menus,"TravelButton")


func _hotel_finds(g) -> bool:
	g.ledger.relic = true
	g.ledger.remote = true
	g.checkpoint()
	var slots: int = g.ledger.capacity()
	g._award_discovery(&"skate")
	g._award_discovery(&"remote")
	for cycle in 2:
		if cycle:
			_key(KEY_I)
		for item in 2:
			await process_frame
			await process_frame
			var reveal = g.finds.current
			if not t.check(reveal and not g.ui.visible and reveal.pivot.is_inside_tree(),"inspect find %d, replay %d"%[item,cycle]):
				return false
			var old: Basis = reveal.pivot.basis
			var arrow := InputEventKey.new()
			arrow.keycode = KEY_LEFT
			arrow.pressed = true
			reveal._input(arrow)
			t.check(not old.is_equal_approx(reveal.pivot.basis),"inspection turns model")
			arrow.keycode = KEY_ESCAPE
			reveal._input(arrow)
		if not t.check(not g.finds.current and g.ui.visible and g.ledger.capacity()==slots,"inspection cannot pay twice"):
			return false
	return true


func _route(folder: String) -> void:
	var h = current_scene
	var resume := h.ui.get_button("ResumeButton") as Button
	if not t.check(resume and resume.disabled and not h.find_child("TourButton",true,false),"single lobby title"):
		return
	h._menu_action("tour")
	h._menu_action("resume_game")
	t.check(h.mode=="title" and not h.switching,"fresh title bypass refused")
	h._menu_action("settings")
	h._menu_action("sensitivity",1.4)
	h._menu_action("narrator_gain",0.0)
	h.back()
	if not _click(h.ui,"StartButton"):
		return
	var k = h.journey.kit
	t.check(h.mode=="play" and h.journey.current==0 and k.title()=="By hand" and _same_look(h,true),"Lobby hand start and mouse gain")
	_key(KEY_B)
	if not t.check(not h.near_station() and h.mode=="shop" and h.pages.mode=="shop","Lobby B away from station"):
		return
	_key(KEY_B)
	if not _report(h,1):
		return
	if not t.check(h.journey.current==1 and h.ledger.room==1 and h.mode=="play" and k.count==1 and k.cash==669
			and h.ledger.position.is_equal_approx(Vector3(2.15,0,7.7)) and is_zero_approx(h.ledger.yaw),
			"After Hours arrival with Lobby bag and cash"):
		return
	var station: Vector2 = h.venue.station()
	h.ledger.position = Vector3(station.x+1,0,station.y)
	h.update_pose()
	if not t.check(_sell(h.ledger),"last Lobby scrap sold in the club"):
		return
	_key(KEY_B)
	if not _click(h.pages.shop,"Buy_vacuum") or not _click(h.pages.shop,"Buy_wide"):
		return
	_key(KEY_B)
	t.check(k.cash==477 and k.level("wide")==1 and not k.serviced,"paid fittings retained, service not automatic")
	if not await _hotel_finds(h):
		return
	if not t.check(h.ledger.fan_on(),"stage real settled fan lane"):
		return
	if not _report(h,2) or not await _arrive("res://game/scale/grand_tour.tscn"):
		return
	var g = current_scene
	var expected: Vector3 = g.doors.arrival(1)
	if not t.check(g.playing and g.ready_to_save and g.journey.current==2 and g.tour.stage==0 and g.origin_path==folder.path_join("grand-tour-v1")
			and Vector2(expected.x,expected.z).distance_to(Vector2(g.eye.position.x,g.eye.position.z))<0.01,"Ballroom arrival at the club connector"):
		return
	t.check(g.station.furnished and not g.station.can_walk(Vector2(10.53,4.6)),"furnished ballroom booths")
	t.check(is_equal_approx(g.sensitivity,1.4) and _same_look(g,false),"Tour preserves physical mouse gain")
	t.check(g.tour.bin==1 and g.tour.cash==2206 and not k.serviced and k.level("wide")==1,"one shared wallet with unclaimed service and last club scrap")
	g.eye.position = Vector3(0,1.64,8)
	_key(KEY_B)
	if not _click(g.pages.shop,"Buy_service") or not _click(g.pages.shop,"Buy_service"):
		return
	t.check(k.serviced and k.level("motor")==3 and k.cash==2314 and g.shopping,"service refunded the original vacuum once")
	_key(KEY_B)
	g.eye.look_at(g.field.nearest(g.eye.position))
	var n: int = g._sweep(false)
	if not t.check(n>0 and n<=k.power() and g.tour.bin==n+1 and g.tour.removed==n,"sweep adds only real paper to mixed bag"):
		return
	if not await _resume():
		return
	g = current_scene
	k = g.journey.kit
	if not t.check(g.tour.bin==n+1 and g.field.live_count==1000000-n and k.cash==2314 and k.level("wide")==1
			and k.serviced and k.hotel_count==1 and k.freight()==n and is_equal_approx(g.sensitivity,1.4),
			"cold title resume preserves both origins, upgrades, sensitivity and wallet"):
		return
	g.eye.position = Vector3(1,1.64,0)
	_key(KEY_E)
	t.check(g.tour.bin==n+1 and k.cash==2314,"remote E cannot sell")
	_key(KEY_B)
	if not t.check(g.shopping and not g.playing and g.tour.bin==n+1,"Ballroom B away from station never sells"):
		return
	_key(KEY_B)
	g.eye.position = Vector3(0,1.64,8)
	_key(KEY_E)
	_key(KEY_E)
	t.check(k.count==0 and k.cash==2315+n and k.carry==0 and g.station.bag.visible,"mixed sale pays both origins once at the same rate")
	_key(KEY_B)
	if not _click(g.pages.shop,"Buy_speed"):
		return
	_key(KEY_B)
	if not t.check(k.level("speed")==1 and k.cash==2220+n and g.playing,"shared shop purchase returns to same room"):
		return
	await _key_replay(g)


func _resume() -> bool:
	_key(KEY_ESCAPE)
	if not _click(current_scene.pages.menus,"TitleButton") or not await _arrive("res://main.tscn"):
		return false
	if not t.check(current_scene.mode=="title" and current_scene.campaign.tour_ready,"main menu selects the active connected room"):
		return false
	return _click(current_scene.ui,"ResumeButton") and await _arrive("res://game/scale/grand_tour.tscn")


func _key_replay(g) -> void:
	var before: int = g.tour.cash
	var site: Vector2 = g.lost_key.site
	var stance := site + Vector2(0,1.3)
	var target: Vector2 = g.field.centers[g.lost_key.cell]
	var initial: int = g.field.live_count
	var first_count: int = g.tour.bin
	# The connected kit covers a much wider disc than the old 0.72 m brush.
	# Stop as soon as the live column clears, without editing it or retargeting.
	var pulses := 0
	while pulses < 72 and g.field.remaining[g.lost_key.cell]:
		pulses += 1
		g.eye.position = Vector3(stance.x,1.64+g.field.footing(stance),stance.y)
		g.eye.look_at(Vector3(target.x,g.field.height(target)-0.01,target.y))
		if g._sweep(false)<=0:
			t.check(false,"cannot uncover the guest key")
			return
	if not t.check(pulses>0 and not g.field.remaining[g.lost_key.cell] and initial-g.field.live_count==g.tour.bin-first_count,
			"key cleared with %d actual sweeps, every scrap retained"%pulses):
		return
	g._check_key(0.1)
	if not t.check(g.lost_key.visible and not g.field.lost_key,"exposed key waits for approach"):
		return
	g.eye.position = Vector3(site.x,1.64+g.field.footing(site),site.y)
	g._check_key(0.1)
	g._check_key(0.1)
	if not t.check(g.finds.current and not g.playing and not g.mount.visible,"key inspection hides machine"):
		return
	g.finds.current.dismiss()
	g._inspect_key(true)
	g.finds.current.dismiss()
	t.check(g.playing and g.mount.visible and g.tour.cash==before+25,"key pays once across inspection replay")
	var count: int = g.tour.bin
	if not await _resume():
		return
	g = current_scene
	g._check_key(0.1)
	t.check(g.field.lost_key and g.journey.kit.items.has("key101") and g.tour.cash==before+25 and g.tour.bin==count and g.journey.kit.level("speed")==1,"key, money, fitting and unsold bag survive a second cold resume")
