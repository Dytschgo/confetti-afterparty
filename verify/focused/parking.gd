extends "res://verify/focused/whole_game.gd"
## The ride-on collector where a player finds it, in the real halls that have
## one: its bay is bare, no paper lies hidden behind it, it can be boarded,
## driven off, stopped, left and driven back in reverse.
##   --place=9|10   the Express, the finale   --collection-06

func _run() -> void:
	t.case_name = "parking"
	Input.use_accumulated_input = false
	auto_accept_quit = false
	var place := int(Fixture.arg("place","9"))
	if _stage(place) and await _title(true) and await _scene(VENUE):
		await _bay("room %d" % Journey.Identity.ORDER[place])
	if current_scene:
		current_scene.free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func _bay(where: String) -> bool:
	var g = current_scene
	await _until(func() -> bool: return g.playing,3)
	if not t.check(g.parked_collector != null and g.parked_collector.visible,where+": the collector is parked in the hall"):
		return false
	var park: Vector2 = g.ride.pos
	# Nothing under it.
	var under := 0
	var hidden := PackedVector2Array()
	var near := 0
	for c in g.field.cell_count:
		var p: Vector2 = g.field.centers[c]
		if g.field.first[c+1] == g.field.first[c] or p.distance_to(park) > 3.2:
			continue
		if not g.field.remaining[c]:
			continue
		near += 1
		var local: Vector2 = (p-park).rotated(g.ride.yaw).abs()
		if local.x < g.Ride.HALF_WIDTH and local.y < g.Ride.HALF_LENGTH:
			under += g.field.remaining[c]
		elif not _can_take(g,p):
			hidden.append(p)
	t.check(under == 0,where+": no paper lies under the collector (%d)" % under)
	t.check(near > 0 and hidden.is_empty(),"%s: all %d stacks around the bay can be taken from where the player can stand (%d hidden %s)" % [where,near,hidden.size(),hidden.slice(0,4)])
	# Get on beside it.
	var seat := Vector2.INF
	for i in 16:
		var p: Vector2 = park+Vector2.from_angle(TAU*i/16.0)*1.3
		if g.room.contains_player(p) and not g.parked_collector.blocks(p) and g.ride.can_board(p):
			seat = p
			break
	if not t.check(seat.is_finite(),where+": there is a place beside it to get on"):
		return false
	await _look(seat,Vector3(park.x,1,park.y))
	await _tap(KEY_V)
	if not t.check(g.ride.mounted,where+": V gets on"):
		return false
	# Standing in the bay, the rollers must not take paper from outside it.
	var before: int = g.field.live_count
	_mouse(true)
	await _until(func() -> bool: return false,0.5)
	_mouse(false)
	var parked_take: int = before-g.field.live_count
	t.check(parked_take == 0,"%s: sweeping in the bay takes nothing (%d)" % [where,parked_take])
	# Straight ahead, or by steering at once. Never stuck at the first try of both.
	var start_yaw: float = g.ride.yaw
	_mouse(true)
	for steer in [0,KEY_A,KEY_D]:
		g.ride.pos = park
		g.ride.yaw = start_yaw
		g.ride.park()
		_key(KEY_W,true)
		if steer:
			_key(steer,true)
		await _until(func() -> bool: return g.ride.pos.distance_to(park) > 3.0,3)
		_key(KEY_W,false)
		if steer:
			_key(steer,false)
		print("DRIVE %s, steering %s: %.1f m" % [where,OS.get_keycode_string(steer) if steer else "no",g.ride.pos.distance_to(park)])
		if g.ride.pos.distance_to(park) > 2.9:
			break
	_mouse(false)
	t.check(g.ride.pos.distance_to(park) > 2.9,"%s: it drives out of the bay (%.1f m)" % [where,g.ride.pos.distance_to(park)])
	t.check(g.field.live_count < before,where+": and takes paper on the way")
	_key(KEY_SPACE,true)
	await _until(func() -> bool: return absf(g.ride.speed) < 0.02,2)
	_key(KEY_SPACE,false)
	var out: Vector2 = g.ride.pos
	_key(KEY_S,true)
	await _until(func() -> bool: return g.ride.pos.distance_to(out) > 1.5,5)
	_key(KEY_S,false)
	t.check(g.ride.pos.distance_to(out) > 1.4,"%s: it drives backwards (%.1f m)" % [where,g.ride.pos.distance_to(out)])
	_key(KEY_SPACE,true)
	await _until(func() -> bool: return absf(g.ride.speed) < 0.02,2)
	_key(KEY_SPACE,false)
	await _tap(KEY_V)
	if not t.check(not g.ride.mounted,where+": V gets off"):
		return false
	var at: Vector3 = g.eye.position
	for code: Key in [KEY_W,KEY_A,KEY_D,KEY_S]:
		_key(code,true)
		await _until(func() -> bool: return g.eye.position.distance_to(at) > 1.5,1)
		_key(code,false)
	return t.check(g.eye.position.distance_to(at) > 0.8,where+": and the player walks away from it")

## Some free spot within reach from which the vacuum's own aim hits this stack
## or one beside it, and the parked machine is not in the way.
func _can_take(g, p: Vector2) -> bool:
	var floor_height: float = g.field.height(p)
	for r: float in [0.0,0.8,1.3,1.9,2.6]:
		for i in (1 if r == 0.0 else 16):
			var from: Vector2 = p+Vector2.from_angle(TAU*i/16.0)*r
			if not g.room.contains_player(from) or g.parked_collector.blocks(from) or g.Station.reserved(from) or not g.station.can_walk(from) or g.field.paths.stance(from) < 0:
				continue
			var clear := true
			for step in range(1,9):
				if _inside_machine(g,from.lerp(p,step/8.0)):
					clear = false
					break
			if not clear:
				continue
			var eye := Vector3(from.x,1.64+g.field.footing(from),from.y)
			var hit: Vector3 = g.field.aim(eye,eye.direction_to(Vector3(p.x,floor_height,p.y)),4.5)
			if hit.is_finite() and Vector2(hit.x,hit.z).distance_to(p) < 0.6:
				return true
	return false

func _inside_machine(g, p: Vector2) -> bool:
	var local: Vector2 = (p-g.ride.pos).rotated(g.ride.yaw).abs()
	return local.x < g.Ride.HALF_WIDTH and local.y < g.Ride.HALF_LENGTH
