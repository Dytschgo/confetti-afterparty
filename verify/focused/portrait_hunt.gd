extends SceneTree
## No game startup or sound. Exercise the production pile, canvas crops,
## pickup and pedestal input, including restores while a lift is running.
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/scale/field.gd")
const Room = preload("res://game/scale/rooms.gd")
const Gallery = preload("res://game/scale/incident_gallery.gd")
const Hunt = preload("res://game/campaign/portrait_hunt.gd")
const Tour = preload("res://game/scale/tour.gd")
const KeyModel = preload("res://game/scale/lost_key.gd")
var t := Fixture.new("portrait-hunt")
var eye := Camera3D.new()
var gallery := Gallery.new()
var hunt: Hunt
var field: Field
var calls: Array[int] = []
var awards := 0
var seats: Array[Transform3D] = []

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or Fixture.arg("save-dir").is_empty():
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	root.add_child(eye)
	root.add_child(gallery)
	for panel in gallery.panels:
		seats.append(panel.transform)
	for layout in [1,2,3]:
		field = Field.new()
		field.layout = 1 if layout == 1 else Field.VERSION
		var tour := Tour.new()
		if not t.check(field.setup(tour.total(),tour.seed_value(),{},layout > 1,layout == 3),"Sunrise recipe %d" % layout):
			break
		if field.has_method("protect_floor"):
			field.call("protect_floor",0)
		hunt = Hunt.new()
		root.add_child(hunt)
		hunt.placement.connect(_on_placement)
		if not t.check(hunt.setup(field,gallery),"create physical displays"):
			break
		if layout == 3:
			_gallery_cue(true)
		_clean(tour)
		if layout == 3:
			_restore_cases()
			_finish_floor()
			_orders()
			await _motion()
		hunt.free()
	gallery.free()
	eye.free()
	t.finish(self)

func _on_placement(id: int) -> void:
	calls.append(id)
	if hunt.placed == Hunt.ALL:
		awards += 1

func _stand(id: int) -> void:
	eye.position = Vector3(16.25,1.64,seats[id].origin.z)
	eye.look_at(seats[id].origin)

func _floor(id: int) -> void:
	var pos := hunt.sites[id]
	eye.position = Vector3(pos.x,1.64+field.footing(pos+Vector2(0,-1.05)),pos.y-1.05)
	eye.look_at(Vector3(pos.x,0,pos.y))

func _clean(tour: Tour) -> void:
	var key_before := field.height(KeyModel.SITES[0])
	for i in [2,0,1]:
		_stand(i)
		var stand := hunt.get_node("Pedestal"+"ABC"[i]) as MeshInstance3D
		var bounds := stand.global_transform * stand.get_aabb()
		t.check(bounds.position.x >= 19.08 and bounds.end.y < 0.95 and not gallery.panels[i].visible
			and not gallery.markers[i].is_visible_in_tree() and not hunt.interact(eye),"empty stand %d clears runner, no free inspect" % i)
		_floor(i)
		var pos := hunt.sites[i]
		t.check(field.height(pos) > 0 and Field.Station.accessible(pos,field.furnished)
			and not hunt.works[i].visible and not hunt.reveal(i) and not hunt.interact(eye)
			and hunt.prompt(eye).is_empty(),"buried and unmarked in a playable patch %d" % i)
		if i == 2:
			var before := eye.transform
			eye.position = Vector3(pos.x,1.64+field.footing(pos),pos.y)
			eye.rotation = Vector3.ZERO
			hunt.advance(21.0,true)
			t.check(hunt.objective(eye)==hunt.progress() and hunt.guidance(eye)==Vector2.ZERO
				and not hunt.prompt(eye) and not hunt.interact(eye),"buried print gives no vertical or remote hint")
			eye.transform = before
		var origin := Vector3(pos.x,1.64+field.footing(pos),pos.y)
		t.check(field.pull(origin,Vector3.DOWN,1,tour.radius()) == 1 and not hunt.interact(eye),"one scrap cannot uncover a work")
		for pulse in 64:
			var taken := field.pull(origin,Vector3.DOWN,tour.power(),tour.radius())
			if not taken:
				taken = field.pull_floor(origin,Vector3.DOWN,tour.power(),tour.radius(),4.0)
			hunt.sync()
			if not taken or hunt.reveal(i):
				break
		if i==2:
			_floor_clue(tour)
		var pose := hunt.works[i].global_transform
		var upright := pose.basis.y.dot(eye.global_basis.y) > 0.75 and pose.basis.z.dot(Vector3.UP)>0.999
		eye.rotate_y(PI)
		t.check(upright and hunt.works[i].global_transform==pose,"north approach sees fixed, upright print %d" % i)
		t.check(hunt.prompt(eye).is_empty() and not hunt.interact(eye) and hunt.reveal(i),
			"turning away leaves an exposed work untouched %d" % i)
		if field.layout==1 and i==2:
			eye.position.y = 1.64
			eye.look_at(pose.origin)
			t.check(hunt.prompt(eye).is_empty() and not hunt.interact(eye),"tall paper blocks an aimed pickup")
		_floor(i)
		eye.rotation.x = 0
		t.check(hunt.prompt(eye).is_empty() and not hunt.interact(eye),"level gaze misses floor print %d" % i)
		_floor(i)
		eye.rotate_x(0.24)
		var art := (hunt.works[i].get_node("Print") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
		t.check(art != null and art == gallery.panels[i].mesh.surface_get_material(0)
			and art.albedo_texture.resource_path == "res://assets/scale/incident.png"
			and hunt.reveal(i) and hunt.works[i].is_visible_in_tree() and "E  Pick up" in hunt.prompt(eye),"real sweep uncovers correct incident crop %d" % i)
	t.check(not field.lost_key and field.height(KeyModel.SITES[0]) == key_before and hunt.found == 0
		and not hunt.placed and calls.is_empty(),"cleaning leaves the Room 101 clue and rewards untouched")
	_floor(2)
	var before := eye.transform
	t.check(hunt.interact(eye) and not hunt.interact(eye) and eye.transform == before
		and hunt.found == 4 and not hunt.placed and not hunt.reveal(2),"E lifts C once and leaves the camera alone")
	_stand(0)
	t.check(not hunt.interact(eye) and not "E  Hang" in hunt.prompt(eye),"C cannot fill A")
	_stand(2)
	eye.rotate_y(PI)
	t.check(not hunt.interact(eye),"no placement behind the player")
	_stand(2)
	eye.rotation.x = 1.3
	t.check(hunt.prompt(eye).is_empty() and not hunt.interact(eye),"ceiling gaze cannot hang a portrait")
	eye.look_at(Vector3(19.1,0.67,seats[2].origin.z))
	t.check("E  Hang" in hunt.prompt(eye),"aim at pedestal instead of high frame")
	eye.position.x = 18.75
	eye.look_at(eye.position+Vector3.RIGHT)
	t.check("E  Hang" in hunt.prompt(eye),"close aim inside the frame, below its centre")
	t.check(hunt.restore({}) and hunt.reveal(2) and calls.is_empty(),"restore recomputes uncovered works without a pickup")

func _floor_clue(tour: Tour) -> void:
	var original := eye.transform
	var stored := hunt.snapshot()
	t.check(hunt.guidance(eye,false)==Vector2.ZERO and hunt.prompt(eye).begins_with("E  Pick up"),
		"empty space is unnecessary to pick up an exposed painting")
	t.check(hunt.arrival_hint()=="Pick up the portrait on the floor","name the single uncovered work on reentry")
	var site := hunt.sites[2]
	for offset in [1.05,0.0]:
		var standing := site - Vector2(0.0,float(offset))
		eye.position = Vector3(standing.x,1.64+field.footing(standing),standing.y)
		eye.rotation = Vector3(0.0,PI,0.0)
		var level := eye.transform
		t.check(hunt.objective(eye)=="Look down at the portrait" and not hunt.prompt(eye)
			and not hunt.interact(eye) and eye.transform==level and hunt.snapshot()==stored,
			"level gaze over an exposed portrait suggests pitch without taking control")
		if offset > 0:
			eye.rotate_y(PI)
			t.check(hunt.objective(eye).begins_with("Pick up a portrait"),"facing away still calls for a turn")
			eye.transform = level
		eye.rotation.x = maxf(-1.56,atan2(hunt.works[2].global_position.y-eye.position.y,float(offset)))
		t.check(hunt.objective(eye).begins_with("Pick up a portrait") and hunt.prompt(eye).begins_with("E  Pick up")
			and hunt.snapshot()==stored,"lowering the gaze restores the real pickup prompt")
	eye.transform = original
	eye.position.z -= 1.8
	t.check(hunt.guidance(eye).is_normalized() and hunt.guidance(eye,false)==Vector2.ZERO,
		"full bag or paid scan leaves nearby guidance clear on the main floor")
	eye.position = Vector3(0,1.64,8)
	eye.rotation = Vector3.ZERO
	var pose := eye.transform
	var target := preload("res://game/campaign/passage_doors.gd").bearing(eye,hunt.sites[2])
	t.check(hunt.reveal(2) and not hunt.reveal(0) and not hunt.reveal(1)
		and hunt.objective(eye)=="Pick up a portrait · 0/3 found" and not hunt.prompt(eye)
		and target.is_normalized() and hunt.guidance(eye).is_equal_approx(target),
		"the first uncovered portrait is pointed at straight away")
	# With one in hand the player knows the look: the next arrow waits.
	t.check(hunt.restore({"gallery_found":1,"gallery_mask":1}) and hunt.reveal(2)
		and hunt.guidance(eye)==Vector2.ZERO,"later portraits get no immediate distant arrow")
	for tick in int(hunt.SEARCH_SECONDS*60)-1:
		hunt.advance(1.0/60,true)
	t.check(hunt.guidance(eye)==Vector2.ZERO,"nearby guidance only while making progress")
	hunt.advance(1.0/60,true)
	t.check(hunt.guidance(eye).is_equal_approx(target)
		and not hunt.interact(eye) and eye.transform==pose,
		"20 s points to the only exposed portrait, without moving, aiming or lifting")
	hunt.advance(0.1,false)
	t.check(hunt.guidance(eye)==Vector2.ZERO,"a scan or full bag clears the distant arrow")
	hunt.advance(21.0,true)
	var cover := hunt.sites[1]
	var top := Vector3(cover.x,1.64+field.footing(cover),cover.y)
	t.check(field.pull(top,Vector3.DOWN,1,tour.radius())==1 and hunt.guidance(eye)==Vector2.ZERO
		and hunt.objective(eye).begins_with("Pick up a portrait"),"one real paper pickup clears the remote cue")
	hunt.advance(21.0,true)
	t.check(hunt.restore({"gallery_found":1,"gallery_mask":1}) and hunt.reveal(2)
		and hunt.guidance(eye)==Vector2.ZERO,"a reload forgets the search timer")
	t.check(hunt.restore(stored),"empty hands again")
	eye.transform = original

func _gallery_cue(live: bool) -> void:
	var cue := preload("res://ui/route_arrow.gd").new()
	var canvas := Control.new()
	root.add_child(canvas)
	canvas.add_child(cue)
	var initial := eye.transform
	var stored := hunt.snapshot()
	var paper := field.live_count
	t.check((paper>0)==live and hunt.restore({}),"empty hands in side gallery, live field %s" % live)
	var advice := "Find three portraits under the paper" if live else "Pick up the portraits on the floor"
	t.check(hunt.arrival_hint()==advice,"arrival matches the buried or uncovered works")
	for side in [-1.0,1.0]:
		eye.position = Vector3(18.78,1.64,9.75*side)
		eye.rotation = Vector3(-0.12,-PI/2,0)
		var before := eye.transform
		var bearing := hunt.guidance(eye)
		cue.indicate(bearing,true)
		t.check(bearing.is_equal_approx(Vector2.DOWN) and hunt.guidance(eye,false).is_equal_approx(bearing) and cue.visible
			and cue._heading().is_equal_approx(Vector2.RIGHT) and hunt.prompt(eye).is_empty()
			and hunt.objective(eye).begins_with("Back to the Ballroom floor: ")
			and not hunt.interact(eye) and before==eye.transform,"turn from far pier without false E or camera changes")
		eye.position.x = 11.45
		var floor_text := "Find 3 buried portraits: open Winter Garden" if live else "Pick up a portrait · 0/3 found"
		t.check(hunt.objective(eye)==floor_text,"Ballroom threshold distinguishes hidden and uncovered portraits")
	for mask in [1,5,7]:
		var hung: int = mask & (mask-1)
		t.check(hunt.restore({"gallery_found":mask,"gallery_mask":hung}),"return with pending placement")
		eye.position = Vector3(0,1.64,8)
		eye.rotation = Vector3.ZERO
		var toward_gallery: bool = live or mask==7
		var label := "Pick up a portrait · %d/3 found" % hunt._count(mask)
		if mask==7:
			label = hunt.prize(eye)
		elif toward_gallery:
			label = hunt.prize(eye)
		elif mask==5 and not live:
			label = "Pick up the last portrait: Winter Garden"
		var target: Vector2 = Vector2(9.0,8.85) if toward_gallery else hunt.sites[hunt._nearest(Vector2(0,8),7^mask,false)]
		t.check(hunt.arrival_hint().is_empty() and hunt.objective(eye)==label
			and hunt.guidance(eye).is_equal_approx(hunt.Door.bearing(eye,target)),
			"carried work names the compass target without repeating the introduction")
		for side: float in [-1.0,1.0]:
			for x: float in [11.46,11.90,12.35,12.8,13.64]:
				eye.position = Vector3(x,1.64,8.85*side)
				eye.rotation = Vector3(-0.12,-PI/2,0.0)
				var pose := eye.transform
				var entry := Vector2(16.25,8.85*side)
				var label_here := hunt.prize(eye)
				t.check(label_here in Hunt.PRIZES,"the line names a carried picture and its prize")
				t.check(hunt.objective(eye)==label_here and hunt.prompt(eye).is_empty()
					and hunt.guidance(eye).is_equal_approx(hunt.Door.bearing(eye,entry))
					and hunt.guidance(eye,false).is_equal_approx(hunt.guidance(eye))
					and not hunt.interact(eye) and eye.transform==pose,
					"carried work follows the open arch on tile and carpet "+str(eye.position))
			eye.position = Vector3(11.45,1.64,8.85*side)
			t.check(hunt.objective(eye)==label,"keep the floor job up to the jamb")
		_stand(0)
		cue.indicate(hunt.guidance(eye),true)
		t.check(not cue.visible and hunt.prompt(eye).begins_with("E  Hang ") and hunt.objective(eye)==Hunt.PRIZES[0],
			"placement remains the only action at the matching stand")
		hunt.restore({"gallery_found":mask,"gallery_mask":mask})
		t.check(hunt.arrival_hint().is_empty(),"already hung works never restart the introduction")
		var expected := hunt.progress() if mask==7 else "Back to the Ballroom floor: %d portrait%s left" % [3-hunt._count(mask),"" if hunt._count(mask)==2 else "s"]
		if mask==5 and not live:
			expected = "Last portrait · Ballroom floor"
		t.check(hunt.objective(eye)==expected,"return to the floor only if more portraits remain")
	for bounds in [Vector2(1280,720),Vector2(1920,1080),Vector2(3440,1440)]:
		canvas.size = bounds
		t.check(cue.size.is_equal_approx(bounds),"compass fills its viewport")
		for sign_x: float in [-1.0,1.0]:
			var diagonal := Vector2(sign_x,0.23).normalized()
			cue.indicate(diagonal,true)
			t.check(cue._heading().is_equal_approx(diagonal),"ordinary diagonal stays in place")
			cue.indicate(Vector2(sign_x,1).normalized(),true)
			cue.indicate(Vector2(-sign_x*0.02,1).normalized(),true)
			# On the right it stops above the machine in the hand.
			var corner := Vector2(50,bounds.y-147) if sign_x<0 else Vector2(bounds.x-50,bounds.y*0.55)
			t.check(cue._tip().is_equal_approx(corner) and cue._heading()==Vector2(sign_x,0),
				"short turn remains on the same side near the rear axis")
			cue.indicate(Vector2.DOWN)
			t.check(cue._heading()==Vector2.DOWN and is_equal_approx(cue._tip().x,bounds.x/2),
				"outside the gallery keep the original compass")
		cue.indicate(Vector2.ZERO,true)
		t.check(not cue.visible,"a prompt clears the turn")
	eye.transform = initial
	t.check(hunt.restore(stored) and field.live_count==paper and calls.is_empty(),"no pickup, placement or replay from guidance")
	canvas.free()

func _restore_cases() -> void:
	for mask in 8:
		var ok := hunt.restore({"gallery_mask":float(mask)}) and hunt.found == mask and hunt.placed == mask
		for i in 3:
			var hung := bool(mask & (1 << i))
			ok = ok and gallery.panels[i].visible == hung and hunt.reveal(i) != hung
		t.check(ok and calls.is_empty(),"legacy inspection mask %d becomes found and placed silently" % mask)
	for bad in [-1,8,1.25,"7",true,null]:
		t.check(not hunt.restore({"gallery_found":bad}) and not hunt.restore({"gallery_mask":bad})
			and hunt.found == 7 and hunt.placed == 7,"reject malformed masks without changing the scene")
	t.check(not hunt.restore({"gallery_found":1,"gallery_mask":2}),"cannot place uncollected work")
	t.check(hunt.restore({"gallery_found":5,"gallery_mask":1}) and hunt.snapshot() == {"gallery_found":5,"gallery_mask":1}
		and hunt.progress()=="Hang portraits: open Winter Garden · 1/3" and hunt.hung_count()==1,"mixed save names the job and the hung count")
	_stand(0)
	t.check(not hunt.interact(eye) and calls.is_empty(),"restored placements never repay")

func _finish_floor() -> void:
	# Finish the actual field with wide pulls, without a locator or save edits.
	for x in [-9.0,-4.5,0.0,4.5,9.0]:
		for z in [-8.4,-4.2,0.0,4.2,8.4]:
			var origin := Vector3(x,3,z)
			if not field.pull(origin,Vector3.DOWN,field.total,3.95):
				field.pull_floor(origin,Vector3.DOWN,field.total,3.95,6.0)
	t.check(field.live_count == 0,"all paper cleared with real pulls")
	_gallery_cue(false)
	hunt.restore({})
	eye.position = Vector3(0,1.64,8)
	eye.rotation = Vector3.ZERO
	t.check(hunt.prompt(eye).is_empty() and hunt.guidance(eye).x<0,"no false E, arrow to nearest exposed portrait")
	for i in [0,2,1]:
		_floor(i)
		t.check(hunt.interact(eye) and not hunt.interact(eye) and calls.is_empty(),"recover %d after full clear without Find" % i)
	t.check(hunt.prompt(eye).is_empty() and hunt.guidance(eye).is_normalized() and hunt.found == 7 and hunt.placed == 0,"route to gallery after recovery")
	eye.position = Vector3(18.3,1.64,3.98)
	eye.look_at(Vector3(16.25,1.64,3.98))
	hunt.restore({"gallery_found":2})
	t.check(hunt.prompt(eye).is_empty() and hunt.guidance(eye).is_equal_approx(Vector2.UP) and not hunt.interact(eye),"route across the runner before the next arch")
	var room := Room.new()
	for sign_z in [-1,1]:
		hunt.restore({"gallery_found":7})
		eye.position = Vector3(0,1.64,sign_z*1.5)
		t.check(_follow(room) and hunt.progress()=="Portraits · 3/3 hung","follow the compass through all stands and out via open bays, side %d" % sign_z)
	room.free()

func _follow(room: Room) -> bool:
	for step in 650:
		eye.rotation = Vector3.ZERO
		var before := eye.transform
		var hint := hunt.guidance(eye)
		if eye.transform!=before:
			return false
		if hint.is_zero_approx():
			return hunt.placed==7 and eye.position.x<=11.45
		var delta := Vector3(hint.x,0,hint.y)
		eye.look_at(eye.position+delta)
		if hunt.prompt(eye):
			if not hunt.guidance(eye).is_zero_approx() or not hunt.interact(eye):
				return false
			continue
		eye.position += delta*0.12
		var p := Vector2(eye.position.x,eye.position.z)
		if not room.contains_player(p) or (p.x <= 11.45 and not Field.Station.accessible(p,true)):
			return false
	return false

func _orders() -> void:
	for order in [[0,1,2],[0,2,1],[1,0,2],[1,2,0],[2,0,1],[2,1,0]]:
		hunt.restore({})
		calls.clear()
		awards = 0
		var mask := 0
		var ok := true
		for i: int in order:
			_floor(i)
			mask |= 1 << i
			ok = ok and hunt.interact(eye) and hunt.found == mask and not hunt.placed and calls.is_empty()
			ok = ok and hunt.restore(hunt.snapshot()) and not hunt.interact(eye)
		t.check(ok,"pickup order %s survives saves without VO" % [order])
		mask = 0
		for i: int in order:
			_stand(i)
			var before := eye.transform
			mask |= 1 << i
			ok = ok and "E  Hang" in hunt.prompt(eye) and hunt.interact(eye) and eye.transform == before
			ok = ok and hunt.placed == mask and gallery.inspected == mask and not hunt.interact(eye)
			var saved: Dictionary = JSON.parse_string(JSON.stringify(hunt.snapshot()))
			ok = ok and hunt.restore(saved) and not hunt.interact(eye) and awards == int(mask == 7)
		t.check(ok and calls == order and awards == 1,"distinct placement events, one award across reloads %s" % [order])

func _motion() -> void:
	hunt.restore({})
	_floor(1)
	hunt.interact(eye)
	await create_timer(0.16).timeout
	t.check(hunt.works[1].position.y > 0.1 and hunt.works[1].visible,"picture lifts from tile")
	await create_timer(0.35).timeout
	t.check(not hunt.works[1].visible and not gallery.panels[1].visible,"carried work leaves both locations empty")
	_stand(1)
	var before := eye.transform
	hunt.interact(eye)
	var panel := gallery.panels[1]
	var start := panel.position.y
	await create_timer(0.26).timeout
	t.check(panel.visible and panel.position.y > start and panel.position.y < seats[1].origin.y,"print rises from pedestal")
	await create_timer(0.52).timeout
	t.check(panel.transform.is_equal_approx(seats[1]) and eye.transform == before
		and not gallery.markers[1].is_visible_in_tree(),"settled in the original frame without camera movement or inspection label")
