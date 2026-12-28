extends "res://verify/focused/first_routes.gd"
## Matched from a real key pickup. Only the camera is staged for these single-pulse probes.

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	t = Fixture.new("gallery-burst")
	_compare.call_deferred()

func _largest(cells: Dictionary) -> int:
	var largest := 0
	var queue := PackedInt32Array()
	for seed: int in cells.keys():
		if not cells.erase(seed):
			continue
		queue.clear()
		queue.append(seed)
		var cursor := 0
		while cursor < queue.size():
			var c := queue[cursor]
			cursor += 1
			for n: int in [c-Field.WIDTH,c+Field.WIDTH,c-1,c+1]:
				if absi(n%Field.WIDTH-c%Field.WIDTH)<=1 and cells.erase(n):
					queue.append(n)
		largest = maxi(largest,queue.size())
	return largest

func _measure(g: Game, before: PackedInt32Array) -> Dictionary:
	var bare := {}
	var touched := 0
	var sum := 0
	var residual := 0
	var inside := 0
	var changed_outside := 0
	var center := Vector2(g.field.last_hit.x,g.field.last_hit.z)
	var extent := Rect2()
	for c in Field.CELLS:
		var point := g.field.centers[c]
		var left := g.field.remaining[c]
		var delta := before[c]-left
		var within := point.distance_squared_to(center) < g.pull_radius*g.pull_radius
		if within:
			inside += before[c]
			residual += left
		if delta == 0:
			continue
		changed_outside += int(not within or delta<0)
		sum += delta
		touched += 1
		if left==0:
			extent = Rect2(point,Vector2.ZERO) if bare.is_empty() else extent.expand(point)
			bare[c] = true
	t.check(changed_outside==0 and inside-residual==sum and sum==g.field.last_take,"one brush, exact column deltas")
	var ids := {}
	for j in range(0,g.field.taken.size(),3):
		var id := g.field.taken[j+1]
		for n in g.field.taken[j+2]:
			ids[id+n] = true
	t.check(ids.size()==sum,"unique committed IDs match the measured delta")
	var sourced := true
	var tail := 0.0
	# Quadrants relative to impact, in order -x/-z, +x/-z, -x/+z, +x/+z.
	var launches := [0,0,0,0]
	var endpoints := true
	var socket := g.flight_target()
	for item in g.view._flights:
		sourced = ids.erase(item[0]) and sourced
		tail = maxf(tail,item[3])
		var origin: Vector3 = item[1]
		launches[int(origin.x>=center.x)+2*int(origin.z>=center.y)] += 1
		endpoints = endpoints and g.view.flight_position(item,socket,0.0).is_equal_approx(origin) and g.view.flight_position(item,socket,1.0).is_equal_approx(socket)
	t.check(sourced and ids.size()+g.view.flying==sum,"every flight is a distinct committed ID")
	t.check(endpoints and launches.min()>0,"all four quadrants launch from paper to the intake")
	var area := Field.PITCH*Field.PITCH
	var largest := _largest(bare.duplicate())
	return {"taken":sum,"radius_m":g.pull_radius,"hit":str(center),"touched":touched,"inside_before":inside,"residual":residual,
		"newly_bare":bare.size(),"bare_m2":bare.size()*area,"bare_span_m":str(extent.size+Vector2.ONE*Field.PITCH if not bare.is_empty() else Vector2.ZERO),
		"largest_cells":largest,"largest_m2":largest*area,"flights":g.view.flying,"quadrants":launches,
		"max_flight_s":tail,"cap":g.view.CAP,"chunks":g.view.refreshed}

func _probe(path: String, low: bool, burst: bool) -> Dictionary:
	set_meta("tour_settings",{"volume":0.0,"sensitivity":1.0,"low_graphics":low})
	var g := _open_gallery(path)
	t.check(g.low==low and g.playing and g.field.lost_key and g.tour.motor==1 and g.tour.cash==25,"restored motor 1 with Room 101")
	for i in [2,1,0]:
		g.eye.position=Vector3(16.25,1.64,(i-1)*6.55)
		_tap(KEY_G)
		_tap(KEY_E)
	t.check(g.gallery.inspected==7 and g.gallery_bonus and g.charge==g._charge_cost(),"earn Q through three portraits")
	g.eye.position=Vector3(6,1.64+g.field.footing(Vector2(6,-5)),-5)
	g.eye.rotation=Vector3(-1.12,PI,0)
	var before := g.field.remaining.duplicate()
	var initial := g.tour.removed
	var bin := g.tour.bin
	if burst:
		_tap(KEY_Q)
	else:
		_primary(true)
		_primary(false)
	g._physics_process(DT)
	var stats := _measure(g,before)
	print("GALLERY_BURST low=",low," Q=",burst," ",JSON.stringify(stats))
	t.check(stats.taken>0 and stats.taken==g.tour.removed-initial and stats.taken==g.tour.bin-bin and g.tour.total()==g.field.live_count+g.tour.removed,"exact pickup and bag")
	t.check(stats.taken==(7720 if burst else 965),"motor 1 retains its original pickup budget")
	t.check(g.gallery_bonus!=burst and (g.charge==0)==burst and g.tour.cash==25,"only Q consumes charge, no payment")
	t.check(g.view.flying>0 and g.view.flying<=g.view.CAP and g.iris.visible==burst,"intake bounded and iris exclusive to Q")
	if not burst:
		t.check(g._checkpoint(),"save ordinary sweep")
	var columns: String = g.field.snapshot().columns
	for i in 60:
		g._physics_process(DT)
	t.check(g.view.flying==0 and not g.iris.visible and g.tour.removed==initial+stats.taken,"drained and no repeat")
	g.free()
	g = _open_gallery(path)
	t.check(g.field.snapshot().columns==columns and g.tour.removed==initial+stats.taken and g.tour.bin==bin+stats.taken and g.tour.cash==25 and g.gallery_bonus!=burst and g.gallery.inspected==7 and (g.charge==0)==burst,"save and bonus replay")
	g.free()
	stats.hash = columns.sha256_text()
	return stats

func _compare() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("gallery-burst")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	set_meta("tour_settings",{"volume":0.0,"sensitivity":1.0,"low_graphics":false})
	var source := Fixture.arg("gallery-profile")
	if source.is_empty():
		var motor := path.path_join("sunrise")
		await _purchase(motor)
		source = path.path_join("pre-gallery")
		if not _fork(motor,source):
			t.finish(self)
			return
		funds_tick = -1
		var game := _open_gallery(source)
		_dig(game)
		game.free()
	var ordinary := {}
	for burst in [false,true]:
		var hash := ""
		for low in [false,true]:
			var branch := path.path_join("q-%s-low-%s" % [burst,low])
			if not _fork(source,branch):
				t.finish(self)
				return
			var result := _probe(branch,low,burst)
			if burst:
				t.check(result.hit==ordinary[low].hit and result.taken==8*ordinary[low].taken,"matched aim and unchanged eightfold pickup")
				t.check(result.largest_cells>ordinary[low].largest_cells and result.largest_cells>12,"contiguous bare core beats suction and the former 12-cell Q")
			else:
				ordinary[low] = result
			if low:
				t.check(result.hash==hash,"preset-independent field")
			hash = result.hash
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)
