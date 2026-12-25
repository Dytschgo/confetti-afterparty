extends "res://verify/focused/hotel_access.gd"
## Use the hotel fixture's connected walk grid, camera, stock LMB and fan.
## Stage a separate single-survivor mask for every new Sunrise host.
const Hall = preload("res://game/scale/field.gd")
const Station = preload("res://game/scale/service_station.gd")
const Campaign = preload("res://game/campaign.gd")
const Journey = preload("res://game/campaign/journey.gd")

func run() -> void:
	t = Fixture.new("placement")
	var path := Fixture.arg("save-dir")
	if not path.is_absolute_path() or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path) \
			or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		game.finds.free()
		game.free()
		quit(2)
		return
	root.add_child(game.finds)
	game.camera = Camera3D.new()
	root.add_child(game.camera)
	_hotel(t.work_dir("fresh"))
	_resume(t.work_dir("connected"))
	for seed_value in [4819,5816,6813]:
		_sunrise(seed_value)
	game.camera.free()
	game.free()
	t.finish(self)

func _hotel(path: String) -> void:
	var ledger := game.ledger
	if not t.check(ledger.setup(4819,path),"build original hotel"):
		return
	var old := ledger.fields
	ledger.bank = null
	ledger.fields = ledger.hotel_fields(Field.FRINGE)
	ledger.fields[1].fan_wake = true
	ledger.levels = {"vacuum":1}
	for room in 2:
		ledger.room = room
		game.venue = Venue.new()
		root.add_child(game.venue)
		game.venue.build(room,true,false,Field.FRINGE)
		walk_grid(room)
		var field: Field = ledger.fields[room]
		var before: Field = old[room]
		t.check(field.points!=before.points and field.alive==before.alive and field.heights==before.heights \
				and field.lane_ids==before.lane_ids and field.bank_papers==before.bank_papers,
				"loose spill keeps IDs, stack heights, lane and finds in hotel "+str(room))
		for seed_value in [4819,212,7401,9173,7001,7004,7009]:
			var twin := Field.new()
			twin.setup(room,seed_value,0,Field.FRINGE)
			t.check(geometry_ok(twin) and (seed_value!=4819 or twin.points==field.points),
					"same recipe, clear floor and reachable from entry %d / %d"%[room,seed_value])
		if room==1:
			_station()
			var unchanged := true
			for id in field.points.size():
				if Bank.FOOTPRINT.has_point(field.points[id])!=Bank.FOOTPRINT.has_point(before.points[id]) \
						or ((id>=field.remote_begin or field.bank_papers.has(id)) and field.points[id]!=before.points[id]):
					unchanged = false
			t.check(unchanged,"original donors, remote, Skate and 240 fan IDs preserved")
		t.check(full_clear(field),"clear every real ID by aimed vacuum including fan wake "+str(room))
		game.venue.free()
	t.check(ledger.cash==Field.LOBBY+2*Field.DANCE and not ledger.pending,"one payment per piece at standalone fixture rates")

# A merged BoothFurniture AABB also contains visible tile. Check the actual
# chair and table footprints individually, from the connected grid.
func geometry_ok(field: Field) -> bool:
	for id in field.points.size():
		var p := field.points[id]
		var at := stance(p)
		if not field.access.open_floor(p) or game.venue.furniture_at(p,0.19) or not at.is_finite() \
				or at.distance_to(p)>Game.HAND_REACH or not field.clear_sight(Vector3(at.x,1.64,at.y),Vector3(p.x,0.016,p.y)):
			printerr("hotel placement failed at ",p," from ",at," id ",id)
			return false
	return Fixture.index_valid(field) and Fixture.tops_match(field)

func sell() -> bool:
	var ledger := game.ledger
	var p: Vector2 = game.venue.station_approach()
	var back: Vector2 = game.venue.station_approach(2.2)
	ledger.position = Vector3(p.x,0,p.y)
	var expected := ledger.pending
	if not game.near_station() or game.venue.furniture_at(p,Game.PLAYER_RADIUS) or not ledger.begin_unload():
		return false
	ledger.position = Vector3(back.x,0,back.y)
	if game.near_station() or ledger.step_unload(0.1,game.near_station()) or ledger.pending!=expected:
		return false
	ledger.position = Vector3(p.x,0,p.y)
	return ledger.begin_unload() and ledger.step_unload(ledger.unload_duration,game.near_station())==expected \
			and not ledger.step_unload(1.0,true) and not ledger.pending

func _station() -> void:
	var venue: Venue = game.venue
	var station := venue.station()
	var mount := venue.get_node("WestCounter") as Node3D
	var sign := mount.get_node("StationMarquee/StationTitle") as Label3D
	var drop := mount.to_global(venue.sack.slot)
	t.check(station==Vector2(-11.06,-6.0) and station.x-1.15> -12.236 and station.x-1.15< -12.20 \
			and sign.global_basis.z.dot(Vector3.RIGHT)>0.999 \
			and drop.is_equal_approx(Vector3(station.x+0.18,1.06,station.y)),
			"mat clears rear plate, sign faces the room and sack enters the rotated drawer")
	for x in [-2.15,2.15]:
		var eye := Vector3(x,1.64,7.7)
		var offset := sign.global_position-eye
		var door: Vector2 = (venue.doors.forward if x<0 else venue.doors.back).approach()
		t.check(-offset.z>0 and absf(offset.x/offset.z)<tan(deg_to_rad(38.5))*16.0/9.0 \
				and game.ledger.fields[1].clear_sight(eye,sign.global_position) and stance(door).is_finite() \
				and door.distance_to(station)>2.05,"clear sign at entry, usable door distinct from sell radius "+str(x))
	for distance: float in [1.0,1.35,1.95,2.2]:
		var p := venue.station_approach(distance)
		t.check(stance(p).is_finite() and not venue.furniture_at(p,Game.PLAYER_RADIUS),"clear station approach "+str(p))

func _open(path: String) -> Journey:
	var profile := Campaign.new()
	profile.open(path,true)
	var ledger := Ledger.new()
	var j := Journey.new()
	j.collection = true
	if not ledger.setup(4819,profile.hotel_path):
		return null
	profile.check_hotel(ledger)
	return j if j.open(profile,ledger) else null

func _resume(path: String) -> void:
	var j := _open(path)
	if not t.check(j!=null and j.begin(),"start new run"):
		return
	var state := j.hotel.snapshot()
	t.check(state.get("paper_layout")==1 and state.get("fan_wake")==true,"explicit independent hotel and wake recipes")
	var again := _open(path)
	t.check(again!=null and again.hotel.fields[0].points==j.hotel.fields[0].points \
			and again.hotel.fields[1].points==j.hotel.fields[1].points,"cold connected reopen")
	for bad in [0,2,1.5,true,"1",null]:
		state.paper_layout = bad
		t.check(not j._valid_hotel(state),"reject unknown hotel recipe "+str(bad))
	state.erase("paper_layout")
	var original := Ledger.new()
	original.setup(4819,"")
	j.hotel.restore(state)
	t.check(j.hotel.fields[1].fan_wake and not j.hotel.snapshot().has("paper_layout") \
			and j.hotel.fields[0].points==original.fields[0].points and j.hotel.fields[1].points==original.fields[1].points,
			"legacy fields and original counter stay independent of the wake")

func _sunrise(seed_value: int) -> void:
	var old := Hall.new()
	var field := Hall.new()
	if not t.check(old.setup(1000000,seed_value,{},true,true) and field.setup(1000000,seed_value,{},true,true,true),
			"paired Sunrise fields "+str(seed_value)):
		return
	var legacy := Hall.new()
	var prior := old.snapshot()
	# A floor saved between the loose border and the tall pile: recipe 2.
	var middle := Hall.new()
	var prior_border := prior.duplicate()
	prior_border.fringe = Hall.FRINGE
	t.check(middle.setup(1000000,seed_value,prior_border,true,true,true) and middle.fringe_recipe==Hall.FRINGE
			and middle.first==old.first and middle.remaining==old.remaining and middle.rise==old.rise
			and middle.snapshot()==prior_border,"a saved recipe 2 keeps its ID ranges, counts and height")
	t.check(legacy.setup(1000000,seed_value,prior,true,true,true) and not legacy.fringe,"save wins over fresh preference")
	old.protect_floor(0)
	legacy.protect_floor(0)
	field.protect_floor(0)
	t.check(old.centers==legacy.centers and old.links==legacy.links and legacy.snapshot()==prior \
			and field.first[-1]==1000000 and field.live_count==1000000,
			"legacy positions unchanged, fresh floor holds the same million")
	# Preserve the first booth scatter even if the new recipe is requested.
	var prior_booth := prior.duplicate()
	prior_booth.fringe = 1
	var booth := Hall.new()
	if not t.check(booth.setup(1000000,seed_value,prior_booth,true,true,true),"read first booth layout"):
		return
	booth.protect_floor(0)
	t.check(booth.snapshot()==prior_booth and booth.access.windows.is_empty() and booth.centers!=field.centers \
			and field.fringe_recipe==Hall.HEAP_FRINGE and field.snapshot().fringe==Hall.HEAP_FRINGE,"only new Sunrise fields use the loose window border")
	booth.remaining.fill(0)
	booth.live_count = 0
	_visible_tip(booth,seed_value)
	# Avoid walking both margins for a central brush. The rejection must
	# never exclude a moved stack inside the disc, even at the strip edge.
	t.check(field.access.padding(Vector2.ZERO,0.74)==0.0 and field.access.margin>0.0,
			"central brush scans only its own disc, even with window spills")
	var covers := true
	for c in field.access.displaced:
		var p := field.centers[c]
		for r: float in [0.01,0.74,1.6,3.95]:
			var inside := p.move_toward(Vector2.ZERO,maxf(0.0,r-0.001))
			var scan: float = r+field.access.padding(inside,r)
			var original := Vector2(Hall.MIN_X+(c%Hall.WIDTH+0.5)*Hall.PITCH,
					Hall.MIN_Z+(c/Hall.WIDTH+0.5)*Hall.PITCH)
			if original.distance_to(inside)>scan+0.001:
				covers = false
				break
	t.check(covers,"every displaced column stays in reach when the edge of a disc touches it")
	var chosen := PackedInt32Array()
	var pockets := [0,0,0,0]
	var ok := true
	for c in field.access.displaced:
		var slot := -field.links[c]-1
		if field.first[slot]!=field.first[slot+1]:
			continue
		var p := field.centers[c]
		var group := int(p.x>0)*2+int(p.y>0)
		pockets[group] += 1
		chosen.append(c)
		ok = ok and field.links[slot]==c+1 and Hall.cell_at(p.x,p.y)==slot and field.first[c+1]>field.first[c] \
				and Station.reserved(p) and not Station.reserved(p,true) and not Hall.Access.blocked(0,true,p,true) \
				and Station.booth_clearance(p,Station.LOUNGES[group%2])>=0.19
	if not t.check(ok and pockets.min()>20,"real clusters at all four booths "+str(pockets)):
		return
	# Remove part of one moved column from the top, then close and reopen.
	field.remaining[chosen[0]] -= 1
	field.live_count -= 1
	var data := field.snapshot()
	var resumed := Hall.new()
	if not t.check(resumed.setup(1000000,seed_value,data),"reopen new recipe without launch preference"):
		return
	resumed.protect_floor(0)
	t.check(resumed.centers==field.centers and resumed.remaining==field.remaining and resumed.snapshot()==data,
			"all physical positions and each remaining count survive a partial pickup")
	for bad in [0,3,4,6,1.5,true,"2",null]:
		data.fringe = bad
		t.check(not Hall.new().setup(1000000,seed_value,data),"unknown Sunrise recipe fails closed "+str(bad))
	resumed.remaining.fill(0)
	for c in chosen:
		var p := resumed.centers[c]
		var at := Vector2(9.3*signf(p.x),p.y)
		var eye := Vector3(at.x,1.64,at.y)
		var ray := eye.direction_to(Vector3(p.x,resumed.rise,p.y))
		resumed.remaining[c] = 1
		resumed.live_count = 1
		if not Station.accessible(at,true) or Hall._over_reservation(at,p,true) \
				or resumed.pull(eye,ray,1,0.6,4.0)!=1 or resumed.live_count!=0 \
				or resumed.taken!=PackedInt32Array([c,resumed.first[c],1]) or resumed.pull(eye,ray,1,0.6,4.0)!=0:
			ok = false
			printerr("Sunrise last ID ",resumed.first[c]," from ",at," at ",p)
			break
	t.check(ok,"every fringe ID reachable as the last ordinary aimed pickup "+str(chosen.size()))

	_window_edges(resumed,seed_value)

# Look along both walls at the physical coordinates. Empty host cells and
# moved originals are different: one can receive a stack, the other cannot.
func _window_edges(f: Hall, seed_value: int) -> void:
	var both := [0,0]
	var far := [0,0]
	var clear := [0,0]
	var view := preload("res://game/scale/view.gd").new()
	view.field = f
	view.stride = maxi(1,roundi(0.007/f.rise))
	var ok := true
	for c in f.access.windows:
		var p := f.centers[c]
		var side := int(p.x>0)
		both[side]+=1
		if absf(p.x)>12.30:
			far[side]+=1
		var old := Hall.center(c)
		var eye := Vector3(11.3*signf(p.x),1.64,p.y)
		var sheet := view._takeoff(f.first[c],p,f.rise)
		var ray := eye.direction_to(sheet)
		f.remaining[c]=1
		f.live_count=1
		ok = ok and absf(p.x)>=12.06 and absf(p.x)<12.431 and p.y==old.y and f.links[c]==0 \
				and f.column_at(p.x,p.y)==c and f.column_at(old.x,p.y)==-1 and f.column_at(sheet.x,sheet.z)==c \
				and Station.accessible(Vector2(eye.x,eye.z),true) and not Station.reserved(p,true) \
				and f.pull(eye,ray,1,0.74,4.5)==1 and f.live_count==0 and f.taken==PackedInt32Array([c,f.first[c],1])
		if not ok:
			printerr("Sunrise window ID ",f.first[c]," from ",eye," at ",sheet)
			t.check(false,"window pickup "+str(c))
			return
	for row in Hall.DEPTH:
		for side in 2:
			var cell := row*Hall.WIDTH+side*(Hall.WIDTH-1)
			if f.first[cell+1]>f.first[cell] and f.links[cell]<0 and absf(f.centers[cell].x)<11.6:
				clear[side]+=1
	t.check(both.min()>15 and far.min()>1 and clear.min()>10,"vary depth along both windows "+str([both,far,clear]))
	if seed_value==4819:
		_aisle(f,_find_aisle(f,view))
		var saved := f.snapshot()
		saved.fringe = Hall.FRINGE
		saved.live = 0
		var bare := PackedByteArray()
		bare.resize(f.cell_count*2)
		saved.columns = Marshalls.raw_to_base64(bare)
		var before := Hall.new()
		if t.check(before.setup(1000000,seed_value,saved),"reopen a floor from before the tall pile"):
			before.protect_floor(0)
			_aisle(before,[[2640,-8.2,-8.9],[6,-7.0,-9.3],[14869,7.0,-4.4]])

# Poses that see just the tip of one last sheet over a cell boundary.
func _find_aisle(f: Hall, view) -> Array:
	var found := []
	for c in f.cell_count:
		var p := f.centers[c]
		if f.first[c]==f.first[c+1] or absf(p.x)<9.0 and absf(p.y)<7.5:
			continue
		f.remaining[c]=1
		f.live_count=1
		for back: Vector2 in [Vector2(3.1,0.4),Vector2(3.4,-0.6),Vector2(0.3,3.2),Vector2(2.2,2.2)]:
			var eye := Vector3(p.x-back.x*signf(p.x),1.64,p.y-back.y*signf(p.y))
			var ray := eye.direction_to(view._takeoff(f.first[c],p,f.rise))
			if view.fringe_reach(eye,ray,4.5)>0 and not f.aim(eye,ray,4.5).is_finite() \
					and not f.floor_preview(eye,ray,0.74,4.5).is_finite() \
					and view.fringe_reach(eye,eye.direction_to(view._takeoff(f.first[c],p,f.rise)+Vector3(0,0,0.02)),4.5)==0:
				found.append([c,eye.x,eye.z])
				break
		f.remaining[c]=0
		f.live_count=0
		if found.size()==3:
			break
	t.check(found.size()==3,"three sheets on the new floor show only a tip")
	return found

func _aisle(f: Hall, samples: Array) -> void:
	var view := preload("res://game/scale/view.gd").new()
	view.field = f
	view.stride = maxi(1,roundi(0.007/f.rise))
	# The ray passes through the last visible piece, but reaches the tile
	# after crossing a 10 cm cell boundary. None of these are auto-aim.
	for sample in samples:
		var c: int = sample[0]
		var eye := Vector3(sample[1],1.64,sample[2])
		var sheet := view._takeoff(f.first[c],f.centers[c],f.rise)
		var ray := eye.direction_to(sheet)
		f.remaining[c]=1
		f.live_count=1
		var short := view.fringe_reach(eye,ray,4.5)
		t.check(short>0 and not f.aim(eye,ray,4.5).is_finite() and not f.floor_preview(eye,ray,0.74,4.5).is_finite() \
				and view.fringe_reach(eye,ray,eye.distance_to(sheet)-0.01)==0 \
				and view.fringe_reach(eye,eye.direction_to(sheet+Vector3(0,0,0.02)),4.5)==0 \
				and f.pull(eye,ray,1,0.74,short)==1 and f.taken==PackedInt32Array([c,f.first[c],1]) \
				and f.live_count==0,"last edge sheet from the aisle once "+str(c))

# Only an empty, unlinked neighbour can strand the aimed sheet between
# the last two ray samples. Use the real ID hash, without a rendered view.
func _visible_tip(f: Hall, seed_value: int) -> void:
	var samples := {4819:[30947,8.85,Vector2(10.5,3.1)],5816:[38877,9.3,Vector2(11.3,6.3)],
			6813:[31205,-9.3,Vector2(-11.2,2.9)]}
	var test: Array = samples[seed_value]
	var c: int = test[0]
	var p := f.centers[c]
	var eye := Vector3(test[1],1.64,p.y)
	var near_at: Vector2 = test[2]
	var close := Vector3(near_at.x,1.64,near_at.y)
	var view := preload("res://game/scale/view.gd").new()
	view.field = f
	view.stride = maxi(1,roundi(0.007/f.rise))
	var sheet := view._takeoff(f.first[c],p,f.rise)
	var ray := eye.direction_to(sheet)
	var off := eye.direction_to(sheet+Vector3(0,0,0.02*signf(p.y-sheet.z)))
	f.remaining[c] = 1
	f.live_count = 1
	t.check(not f.aim(eye,ray,4.5).is_finite() and not f.floor_preview(eye,ray,0.74,4.5).is_finite(),
			"ordinary sample and held brush both miss this void "+str(seed_value))
	t.check(f.aim(close,close.direction_to(sheet),4.5).is_finite() \
			and view.fringe_reach(close,close.direction_to(sheet),4.5)==0.0 \
			and view.fringe_reach(eye,off,4.5)==0.0 \
			and view.fringe_reach(eye,ray,eye.distance_to(sheet)-0.01)==0.0,
			"no correction on close hit, off-center ray or insufficient reach")
	f.remaining[c] = 2
	f.live_count = 2
	t.check(view.fringe_reach(eye,ray,4.5)==0.0,"deeper layers keep ordinary aim")
	f.remaining[c] = 1
	f.live_count = 1
	f.sight_box = Rect2(-14,-12,28,24)
	f.sight_base = AABB(eye.lerp(sheet,0.5)-Vector3.ONE*0.2,Vector3.ONE*0.4)
	t.check(view.fringe_reach(eye,ray,4.5)==0.0,"sight blocker wins")
	f.sight_box = Rect2()
	f.sight_base = AABB()
	if seed_value==4819:
		var behind := Vector3(8.85,1.64,7.0)
		t.check(behind.distance_to(sheet)<4.5 and Hall._over_reservation(Vector2(behind.x,behind.z),p,true) \
				and view.fringe_reach(behind,behind.direction_to(sheet),4.5)==0.0,"no rescue across booth")
	var shorter := view.fringe_reach(eye,ray,4.5)
	var hit := f.aim(eye,ray,shorter)
	t.check(shorter>0 and shorter<4.5 and hit.is_equal_approx(sheet) and f.live_count==1 \
			and f.pull(eye,ray,1,0.74,shorter)==1 and f.last_hit.is_equal_approx(hit) \
			and f.taken==PackedInt32Array([c,f.first[c],1]) and f.live_count==0 \
			and view.fringe_reach(eye,ray,4.5)==0.0 and f.pull(eye,ray,1,0.74,shorter)==0,
			"hover and flight origin agree, last ID once, no empty highlight "+str(seed_value))
	if seed_value==4819:
		# Here the adjacent receiver still denotes a valid spent source.
		var other := 14168
		var at := f.centers[other]
		var aisle := Vector3(-9.3,1.64,at.y)
		var held := aisle.direction_to(view._takeoff(f.first[other],at,f.rise))
		f.remaining[other] = 1
		f.live_count = 1
		t.check(f.floor_preview(aisle,held,0.74,4.5).is_finite() and view.fringe_reach(aisle,held,4.5)==0.0 \
				and f.pull_floor(aisle,held,1,0.74,4.5)==1 and f.taken==PackedInt32Array([other,f.first[other],1]),
				"held spent-floor brush retains priority")
