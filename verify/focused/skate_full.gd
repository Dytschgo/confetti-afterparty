extends "res://verify/focused/boost_continuity.gd"
## Inherit isolated headless/Dummy guard, fixed physics stepping and input helpers.
## Both runs stage prior masks, funds, station history and pose. Only the second
## primes Q. Real collection must resolve each last slot and dispatch its cues.

func _shock_route() -> bool:
	return false

func _initialize() -> void:
	super._initialize()
	t = Fixture.new("skate-shock" if _shock_route() else "skate-full")

func _route() -> bool:
	# A voluntary New Game keeps this collectible. Separate disposable
	# profiles are necessary to exercise both ways to earn it the first time.
	if not _choose(current_scene.ui,"StartButton"):
		return false
	var shock := _shock_route()
	if not _last_slots(shock) or not await _cold_check(shock):
		return false
	await _title()
	if not _choose(current_scene.ui,"StartButton") or not _choose(current_scene.ui,"ConfirmButton"):
		return false
	for i in 24:
		await process_frame
		if current_scene and current_scene.mode=="play" and current_scene.started:
			var k = current_scene.journey.kit
			return t.check(current_scene.ledger.room==0 and k.items.has("skate") and k.capacity()==33
					and not k.level("vacuum") and not k.count,"confirmed restart retains Skate and clears run kit")
	return t.check(false,"confirmed restart at Lobby")

func _title() -> void:
	change_scene_to_file(HOTEL)
	await scene_changed
	await process_frame
	await process_frame

func _last_slots(shock: bool) -> bool:
	var h = current_scene
	var k = h.journey.kit
	k.cash = 520
	if not t.check(k.buy("vacuum") and k.buy("shock"),"paid stock vacuum and Q") or not _cross(h):
		return false
	var f = h.ledger.fields[1]
	var mask := PackedByteArray()
	mask.resize(f.points.size())
	# Keep the remote and fan untouched, remove donors and leave the bottom
	# nine actual Skate IDs where they spawned. Never relocate a paper point.
	for id in range(f.remote_begin,f.relic_begin+9):
		mask[id] = 1
	for id in range(f.pile_begin,f.points.size()):
		mask[id] = 1
	f.restore(mask)
	h.rebuild_paper()
	h.club.restore() # the floor above changed behind the room's back
	h.sound.cue_dispatched.connect(func(id): cues.append(id))
	if not t.check(h.mode=="play" and h.ledger.room==1 and not h.ledger.relic and not k.items.has("skate")
			and k.capacity()==84 and k.count==0,"stock After Hours loadout"):
		return false
	if not _last(h,9,false):
		return false
	# A bounded release/retry against a genuinely full bag must stay quiet.
	_mouse(true)
	for i in 16:
		h._physics_process(DT)
	_mouse(false)
	if not t.check(cues.count(&"full")==1 and f.remaining(f.relic_begin,f.pile_begin)==8,
			"no repeat FULL or pickup on retry"):
		return false
	# Stage a prior sale, then another 83 papers from the removed mask.
	if not t.check(k.unload()>0 and not k.count,"reset cargo between the two last slots"):
		return false
	return _last(h,8,shock)

func _last(h, remaining: int, shock: bool) -> bool:
	var label := ("Q" if shock else "LMB")+" from "+str(remaining)
	var l = h.ledger
	var k = h.journey.kit
	var f = l.fields[1]
	var grant := remaining==8
	if not t.check(k.deposit_hotel(83,1) and not l.bag_full() and l.capacity()-l.bag==1
			and f.remaining(f.relic_begin,f.pile_begin)==remaining,label+" staged one slot"):
		return false
	if shock and not t.check(k.belt.grant_shock() and k.belt.ready("shock"),label+" charged"):
		return false
	# Use the real camera and exposure query. Last-slot capacity is the only
	# reason either the ordinary six-piece pulse or Q can take just one ID.
	if not t.check(_aim_skate(h),label+" clear line from walkable floor"):
		return false
	var left: int = f.left
	var cash: int = k.cash
	var due: int = k.pending()
	var generation: int = h.journey.records.generation
	cues.clear()
	if shock:
		_tap(KEY_Q)
	else:
		_mouse(true)
		h._physics_process(DT)
		_mouse(false)
	if not t.check(f.left==left-1 and f.remaining(f.relic_begin,f.pile_begin)==remaining-1
			and k.count==84 and k.pending()==due+k.piece_value() and k.cash==cash,
			label+" exactly one real Skate paper credited"):
		return false
	t.check(h.journey.records.generation>generation and not h.dirty,label+" checkpointed")
	t.check(l.relic==grant and k.items.has("skate")==grant and l.bag_full()!=grant
			and l.capacity()-k.count==(15 if grant else 0),label+" final capacity agrees with award")
	t.check(h.finds.pending.count(&"skate")==int(grant),label+" discovery enqueued only on crossing")
	t.check(cues.count(&"full")==int(not grant),label+" FULL only if still full after all rewards")
	if shock:
		t.check(k.belt.charge==0 and h.journey.pace().shock_uses==1 and h.pages.receipt.visible
				and h.pages.receipt.pending_delta==k.piece_value(),label+" one paid Q with real receipt")
	return true

func _aim_skate(h) -> bool:
	var l = h.ledger
	var f = l.fields[1]
	for id in range(f.relic_begin,f.pile_begin):
		if not f.alive[id]:
			continue
		var point: Vector2 = f.points[id]
		for offset in [Vector2.DOWN,Vector2.RIGHT,Vector2.UP,Vector2.LEFT]:
			var foot: Vector2 = point+offset*1.6
			if not f.access.open_floor(foot) or h.venue.furniture_at(foot,h.PLAYER_RADIUS):
				continue
			l.position = Vector3(foot.x,0,foot.y)
			l.yaw = atan2(offset.x,offset.y)
			l.pitch = -atan2(1.64,1.6)
			h.update_pose()
			var target: Vector2 = h.floor_aim()
			if target.distance_to(point)<0.2 and l.can_lift(target,h.camera.global_position):
				return true
	return false

func _cold_check(shock: bool) -> bool:
	# Reopen the collection checkpoint itself, before dismissing the discovery
	# or explicitly saving a second time. Never load outside the test profile.
	var before = current_scene.journey
	var generation: int = before.records.generation
	await _title()
	var h = current_scene
	cues.clear()
	h.sound.cue_dispatched.connect(func(id): cues.append(id))
	if not _choose(h.ui,"ResumeButton"):
		return false
	var j = h.journey
	var k = j.kit
	var f = h.ledger.fields[1]
	return t.check(j!=before and j.current==1 and h.mode=="play" and j.records.generation>=generation
			and k.items.has("skate") and h.ledger.relic and k.capacity()==99 and k.count==84
			and k.pending()==before.kit.pending() and k.cash==before.kit.cash
			and f.remaining(f.relic_begin,f.pile_begin)==7 and j.pace().shock_uses==int(shock)
			and h.finds.pending.is_empty() and not h.finds.current and not cues.has(&"full"),
			"cold Resume retains the single bonus without replaying FULL or discovery")
