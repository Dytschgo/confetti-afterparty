extends "res://verify/focused/whole_game.gd"
## The game saves while a delivery is coming down, and then the computer goes
## off. Every delivery of a hall, at three moments: as it starts, in the middle
## and when most of it has landed. The save must hold every piece, the hall must
## open again, and the rest of the paper must still arrive.
##   --place=2..10   place in the route   --collection-06
const MOMENTS := [0.02,0.45,0.85]

func _run() -> void:
	t.case_name = "delivery-saves"
	Input.use_accumulated_input = false
	auto_accept_quit = false
	var place := int(Fixture.arg("place","9"))
	var where := "room %d" % Journey.Identity.ORDER[place]
	if _stage(place) and await _title(true) and await _scene(VENUE):
		var waves: int = current_scene.field.waves
		print("WAVES ",where," ",waves)
		for wave in waves:
			if not await _wave(where,wave):
				break
		if waves == 0:
			t.check(true,where+" has no deliveries yet")
		elif t.failures == 0:
			t.check(await _sweep_to(0,where) and current_scene.field.live_count == 0,where+": the last piece can be taken")
	if current_scene:
		current_scene.free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func _wave(where: String, wave: int) -> bool:
	var g = current_scene
	await _until(func() -> bool: return g.playing,3)
	# Tidal's second tide waits for the clam.
	if g.field.recipe.trigger(wave) < 0.0 and not await _clam(where):
		return false
	if not await _sweep_to(int(g.field.total*g.field.recipe.trigger(wave)),where):
		return false
	await _look(Vector2(0,7.5),Vector3(0,1.5,0))
	# The arena's second encore waits for the first light and its pot.
	if not g.deliveries.show_node.ready_for(wave) and not await _sweep_to(0,where):
		return false
	if not t.check(await _until(func() -> bool: return g.deliveries.active() and g.field.released == wave+1,12),"%s: delivery %d starts" % [where,wave+1]):
		return false
	var held: int = maxi(1,g.field.held_count)
	var after: int = 0 # still held back for the deliveries after this one
	for later in range(wave+1,g.field.waves):
		for n in g.field._held[later]:
			after += n
	var coming: int = held-after
	for moment: float in MOMENTS:
		await _until(func() -> bool: return not g.deliveries.active() or 1.0-float(g.field.held_count-after)/maxi(1,coming) >= moment,60)
		# A few real pulls while it falls.
		_take(1000)
		var live: int = g.field.live_count
		if not t.check(g.link.checkpoint(),"%s: delivery %d can be saved at %d%%" % [where,wave+1,roundi(moment*100)]):
			return false
		var j := Facts.open(path)
		if not t.check(j != null and int(j.rooms[str(j.current)].live) == live and j.kit.count == g.journey.kit.count,
				"%s: delivery %d, saved at %d%%: every piece is in the save" % [where,wave+1,roundi(moment*100)]):
			return false
	# The power goes off now: no goodbye, only the last save counts.
	var live: int = g.field.live_count
	var bag: int = g.journey.kit.count
	g.free()
	change_scene_to_file(HOTEL)
	await _frames(2)
	if not await _scene(HOTEL) or not await _press(current_scene.ui,"ResumeButton") or not await _scene(VENUE):
		return false
	g = current_scene
	await _until(func() -> bool: return g.playing,3)
	await _until(func() -> bool: return g.field.held_count <= after,90)
	var floor_now: int = g.field.floor_left()
	return t.check(g.field.live_count == live and g.journey.kit.count == bag and g.field.released == wave+1 and floor_now == live-g.field.held_count and g.field.held_count == after,
		"%s: delivery %d is complete after the power cut (%d on the floor, %d still to come, %d expected)" % [where,wave+1,floor_now,g.field.held_count,after])
