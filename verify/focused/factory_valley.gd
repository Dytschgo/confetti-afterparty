extends SceneTree
## Run with --headless --audio-driver Dummy --script res://verify/focused/factory_valley.gd.
const Fixture = preload("res://verify/focused/fixture.gd")
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const Lock = preload("res://game/factory/valley/lock.gd")
const Hand = preload("res://verify/focused/lock_hand.gd")
const Mill = preload("res://game/factory/valley/mill.gd")
const DT := 1.0 / 60.0
# Recorded at 762c6ca6 before filtering distant lanes and drifts. Each trace
# covers every column's first ID, its depth after the pull and the ordered takes.
const PULL_TRACE := {
	Vector3(4, 0, 41): "99bbc786f12bd1f0c6fca07bccae2c96fe97c07fee6ca21f5c7177ae382309d6",
	Vector3(48, 9, -58): "babefb4a70df7c0066bd433c9b13a1d29c5330687690cfb73109cacb24512726",
}
var t := Fixture.new("factory-valley")


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()


func _open(low: bool, starting: int) -> Valley:
	var scene := Valley.new()
	scene.position.y = 640
	scene.configure(starting, low, low)
	root.add_child(scene)
	scene.set_physics_process(false)
	t.check(scene.camera.current and scene.camera.global_position.y > 640, "local camera at host elevation")
	t.check(scene.audio.get_child_count() == 0, "Dummy does not allocate audio voices")
	t.check(scene.world.factories.size() == 4 and scene.get_state().factories_left == 4, "four mills")
	for site in scene.world.factories:
		t.check(site.trunk.is_inside_tree() and site.core.is_inside_tree() and site.star.visible,
				"trunk, core and dynamite at " + site.name)
		t.check(scene.world.passable(site.position + Mill.DOOR, 0.38)
				and not scene.world.passable(site.position + Vector3(7, 0, 9), 0.38),
				"clear entrance and solid wall at " + site.name)
	for site in scene.world.factories:
		var ticks := site.core.find_child("Ticks", true, false) as MultiMeshInstance3D
		var matching := ticks != null and ticks.multimesh.instance_count == 40
		for i in 40:
			# The needle points at a mark when the turn is half a revolution past it.
			site.dial(0.5 - i / 40.0, 0)
			var angle := fposmod(site.pointer.rotation.z, TAU)
			matching = matching and site.gold_mark(angle) == Lock.gold_mark(site.index, -i / 40.0, low)
		t.check(matching, "gold marks cover the timing window at " + site.name)
		site.pointer.hide()
		t.check(site.shell.find_child("Outfall", true, false).position.is_equal_approx(
				scene.Layout.outfall(site.index) - site.position + Vector3(0, 10.6, -4)), "paper leaves the outfall lip at " + site.name)
	t.check(not scene.world.passable(Vector3(20, 0, 27), 0.38)
			and scene.world.passable(Vector3(0, 0, 27), 1.96), "river crossing requires a bridge")
	t.check(scene.get_state().collected_confetti == starting, "initial counter")
	t.check(scene.hud.calm == low, "motion preset reaches HUD")
	t.check(scene.tour.machine() == 0 and scene.tour.motor == 0 and scene.tour.skills == [0, 0, 0],
			"standalone starts with the classic Lobby Vac")
	t.check(scene.world.tool.vacuum_rest == Transform3D.IDENTITY
			and scene.world.tool.intake == scene.world.vacuum_intake
			and scene.world.tool.airflow.get_parent() == scene.world.vacuum_intake,
			"campaign rig and airflow share the authored intake socket")
	for pylon_name: String in ["WestPylon", "EastPylon"]:
		var pylon := scene.world.find_child(pylon_name, true, false) as Node3D
		var crown := pylon.find_child("PylonCrown", true, false) as Node3D
		t.check(is_equal_approx(absf(pylon.position.x), 78.0) and is_equal_approx(pylon.position.z, 13.0)
				and is_equal_approx(crown.position.y + 1.125, scene.Architecture._cable_height(pylon.position.x)),
				"pylon plinth and sheave meet the cable at " + pylon_name)
	return scene


func _ticks(scene: Valley, n: int) -> void:
	for i in n:
		scene._physics_process(DT)


func _key(scene: Valley, code: Key, pressed: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = pressed
	scene._input(key)


func _tap(scene: Valley, code: Key) -> void:
	_key(scene, code, true)
	_key(scene, code, false)


func _walk(scene: Valley, code: Key, frames: int) -> void:
	_key(scene, code, true)
	_ticks(scene, frames)
	_key(scene, code, false)
	_ticks(scene, 12)


func _controls(scene: Valley) -> void:
	t.check(scene.hud.panel.relic_panel.visible and not scene.hud.panel.lane_panel.visible,
		"Valley shows one live skill shelf from the first frame")
	scene.hud.refresh({"cleaned": 0, "total": 1, "armed": 0, "cash": 0, "bag": 10008, "capacity": 10000000, "pending": 0, "timed_unload": false, "tool": "Vacuum", "notice": ""}, false)
	t.check(scene.hud.panel.bag_value.accessibility_name == "10,008 / 10,000,000",
		"large bags fit on the plate and retain their exact accessible counts")
	t.check(Valley.ThemeKit.short_count(9999999) == "9.99M", "a nearly full bag never reads full")
	_tap(scene, KEY_E)
	t.check(not scene.get_state().carrying_dynamite, "no remote dynamite pickup")
	var start := scene.player_pos
	_tap(scene, KEY_ESCAPE)
	_walk(scene, KEY_W, 20)
	t.check(scene.hud.paused and scene.player_pos == start, "pause freezes play")
	t.check(scene.hud.menus.get_button("ResumeButton").has_focus(),
		"the shared pause card starts on Resume")
	scene.hud.resume_requested.emit()
	var look := InputEventMouseMotion.new()
	look.relative = Vector2(60, 15)
	scene._input(look)
	_ticks(scene, 1)
	t.check(scene.camera.rotation.y < -0.1, "mouse look turns camera")
	look.relative = -look.relative
	scene._input(look)
	var eye := scene.camera.position.y
	_tap(scene, KEY_SPACE)
	_ticks(scene, 7)
	t.check(absf(scene.camera.position.y - eye) < 0.02, "nobody hops, as in the halls")
	_key(scene, KEY_W, true)
	_ticks(scene, 1)
	var stride := scene._velocity.length()
	_ticks(scene, 5)
	t.check(stride > 3.0 and is_equal_approx(stride, scene._velocity.length()), "a step has its full speed at once: %.2f m/s" % stride)
	_key(scene, KEY_W, false)
	_ticks(scene, 1)
	t.check(scene._velocity.is_zero_approx(), "and stops at once")
	_key(scene, KEY_SHIFT, true)
	_walk(scene, KEY_W, 40)
	_key(scene, KEY_SHIFT, false)
	t.check(scene.player_pos.z < start.z - 2, "walking forward")
	var before := scene.collected_confetti
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	scene._pitch = 0.6
	scene._input(mouse)
	_ticks(scene, 10)
	t.check(scene.collected_confetti == before, "the vacuum takes nothing while aimed at the sky")
	var place := scene.player_pos
	var pile: Vector3 = scene.banks.crests(place, place, 40.0, 1).front()
	scene.player_pos = Vector3(pile.x, 0, pile.z + 3.2)
	scene._yaw = 0.0
	_ticks(scene, 30)
	scene.camera.look_at(scene.to_global(pile))
	scene._pitch = scene.camera.rotation.x
	var whole := scene.banks.left()
	_ticks(scene, 10)
	t.check(scene._aim_ring.visible, "the aim ring marks the paper under the crosshair")
	mouse.pressed = false
	scene._input(mouse)
	var got := whole - scene.banks.left()
	t.check(got > 0 and scene.bag == got and scene.collected_confetti - before >= got * Valley.AMMO_PER_PIECE,
		"the piles lose exactly the pieces the bag gets, and each is ammo: %d" % got)
	t.check(scene.hud.panel.progress_caption.text == "CLEANED" and not scene.hud.panel.gate_panel.visible, "the plate counts cleaned paper, as in the halls")
	scene.player_pos = scene.Layout.PARKING + Vector3(2.4, 0, 0)
	scene._pitch = 0.09
	_tap(scene, KEY_V)
	t.check(scene.get_state().in_vehicle and not scene.world.nozzle.visible, "board nearby collector")
	var parked := scene.world.collector.position
	before = scene.collected_confetti
	mouse.pressed = true
	scene._input(mouse)
	_walk(scene, KEY_W, 45)
	mouse.pressed = false
	scene._input(mouse)
	t.check(scene.player_pos.z < parked.z - 1.5 and scene.world.collector.position.z == scene.player_pos.z,
			"drive the collector")
	t.check(scene.collected_confetti > before, "the rollers sweep while the button is held")
	_key(scene, KEY_W, true)
	_walk(scene, KEY_A, 12)
	_key(scene, KEY_W, false)
	t.check(scene.world.collector.rotation.y > 0.1, "steer left")
	_key(scene, KEY_SPACE, true)
	_ticks(scene, 60)
	_key(scene, KEY_SPACE, false)
	_tap(scene, KEY_V)
	t.check(not scene.get_state().in_vehicle and scene.world.nozzle.visible, "dismount")


## The paper is a hall's: every pull, disc and track takes what it reports.
func _banks(scene: Valley) -> void:
	var paper := scene.banks
	t.check(paper.left() == scene.Paper.TOTAL and paper.swept() == 0, "a hundred million pieces, like the last halls: %d" % paper.left())
	t.check(paper.aim(Vector3(0, 1.7, 40), Vector3.UP, 14.0) == Vector3.INF, "sky is never a target")
	for spot: Vector3 in PULL_TRACE:
		var field := paper._on(spot).field
		var eye := spot + Vector3(0, 4.0, 0)
		var aim := paper.aim(eye, Vector3.DOWN, 14.0)
		t.check(aim.is_finite() and is_equal_approx(aim.x, spot.x) and aim.y > spot.y, "aim meets the pile at its visible height: %s" % aim)
		var before := field.live_count
		var depth := field.remaining.duplicate()
		var got := paper.pull(eye, Vector3.DOWN, 20000, 1.2, 14.0)
		var outside := false
		for c in field.cell_count:
			if field.remaining[c] != depth[c]:
				outside = outside or field.centers[c].distance_to(Vector2(spot.x, spot.z)) > 1.3
		t.check(got == 20000 and before - field.live_count == got and not outside, "one pull takes one circle")
		var trace := HashingContext.new()
		trace.start(HashingContext.HASH_SHA256)
		trace.update(field.first.to_byte_array())
		trace.update(field.remaining.to_byte_array())
		trace.update(field.taken.to_byte_array())
		t.check(trace.finish().hex_encode() == PULL_TRACE[spot], "exact column IDs, depths and pickup order at %s" % spot)
	# A long budget clears a whole track, and no more than was asked for.
	var from := Vector3(-30, 0, 13)
	var before := paper.left()
	t.check(paper.collect_area(from, from, 1.0, 12345) == 12345 and before - paper.left() == 12345, "a skill never exceeds its budget")
	paper.collect_area(from, from, 1.5, 100_000_000, Vector3(-22, 0, 13))
	t.check(paper.depth_at(Vector3(-26, 0, 13)) == 0.0, "Express clears a continuous lane")
	_express_lane(paper)
	# Walls hold: nothing leaves a workshop through its side.
	var mill := scene.world.factories[1].position
	t.check(not paper.aim(mill + Vector3(-14.5, 1.6, 3), Vector3(1, -0.25, 0).normalized(), 9.0).is_finite(), "no paper through a workshop wall")
	for swept: int in [1, 40_000_000, scene.Paper.TOTAL]:
		var again := scene.Paper.new()
		again.build(true, swept)
		t.check(again.swept() == swept and again.left() == scene.Paper.TOTAL - swept,
				"a second visit restores the exact sweep of %d, found %d" % [swept, again.swept()])
		if swept == 40_000_000:
			t.check(again.floors[0].field.live_count == 54_600_000 and again.floors[1].field.live_count == 5_400_000,
					"the yard and terrace keep their 91% and 9% shares")
		again.free()


## End a tier VI Express run on live paper. A bare final stop can mask
## a stale surface by clearing the last disc's dirty prefix.
func _express_lane(paper: Valley.Paper) -> void:
	var yard := paper.floors[0]
	var terrace := paper.floors[1].field.live_count
	var pulse := yard.field.pulse
	var before := paper.left()
	var from := Vector3(46, 0, 13)
	var express := paper.collect_area(from, from, 2.8, 20_000_000, Vector3(12, 0, 13))
	t.check(express > 0 and before - paper.left() == express and yard.field.last_take == express
			and yard.field.pulse == pulse + 1 and paper.floors[1].field.live_count == terrace,
			"Express reports one exact yard pickup and leaves the terrace alone")
	var chunks := {}
	var stale_shadows := 0
	for i in range(0, yard.field.taken.size(), 3):
		var c := yard.field.taken[i]
		chunks[yard.view._touch[c] & 65535] = true
		if yard.view._contact[c] != 0:
			stale_shadows += 1
	var stale_chunks := 0
	for chunk: int in chunks:
		var packed := yard.view._pack_chunk(chunk)
		if yard.view._chunk_data[chunk] != packed[0].slice(0, packed[1] * 16):
			stale_chunks += 1
	t.check(paper.depth_at(Vector3(29, 0, 13)) == 0.0 and stale_shadows == 0 and stale_chunks == 0,
			"Express redraws the entire lane, including surviving edges (%d stale chunks, %d shadows)" % [stale_chunks, stale_shadows])


## Paper holds the player up and never shuts a road, a door or a counter.
func _footing(scene: Valley) -> void:
	var paper := scene.banks
	var worst := 0.0
	for site in scene.world.factories:
		worst = maxf(worst, paper.depth_at(site.threshold() + site.outward() * 2.0))
	for place: Vector3 in [Valley.ARRIVAL, scene.Layout.STAND + Vector3(0, 0, 2), scene.Layout.SERVICE + Vector3(0, 0, 2), scene.Layout.SQUARE + Vector3(0, 0, 2)]:
		worst = maxf(worst, paper.depth_at(place))
	t.check(worst < 0.9, "doors and counters stay open: %.2f m" % worst)
	scene.player_pos = Vector3(9.8, 0, 43.6)
	_ticks(scene, 40)
	var up := scene.camera.position.y - scene.player_pos.y
	t.check(up > scene.EYE + 1.0 and is_equal_approx(up, scene.EYE + 0.06 + paper.footing(scene.player_pos)), "the player stands on the drift: eye at %.2f m" % up)


func _service_shop(scene: Valley) -> void:
	var arrival := scene.player_pos
	scene.player_pos = scene.Layout.SERVICE + Vector3(0, 0, 2.0)
	var due := scene.bag
	_ticks(scene, 1)
	t.check(due > 0 and scene.hud.prompt.begins_with("E  Unload"), "the station asks as in a hall: " + scene.hud.prompt)
	var purse := scene.cash
	_tap(scene, KEY_E)
	t.check(scene._unloading() and scene.bag == due and scene.world.sack.visible, "E throws the sack, the money waits for it")
	_ticks(scene, 60)
	t.check(not scene._unloading() and scene.bag == 0 and scene.cash > purse, "then the bag is paid")
	scene.cash = 1_000
	_tap(scene, KEY_B)
	var panel := scene.hud.find_child("TourShop", true, false)
	if t.check(panel != null and scene.get_state().shopping, "B opens the Grand Tour shop"):
		var motor := panel.find_child("Upgrade_motor", true, false) as Button
		var before_cash: int = scene.get_state().cash
		var before_power := scene.tour.power()
		var price := scene.tour.upgrade_cost("motor")
		motor.pressed.emit()
		t.check(not scene.get_state().shopping and scene.tour.motor == 1
				and scene.get_state().cash == before_cash - price and scene.tour.power() > before_power,
				"Motor purchase debits Tour cash and raises the vacuum power")
	_tap(scene, KEY_B)
	_tap(scene, KEY_ESCAPE)
	t.check(not scene.get_state().shopping and not scene.hud.paused, "Esc closes supplies and resumes cleaning")
	_tap(scene, KEY_B)
	_tap(scene, KEY_E)
	t.check(not scene.get_state().shopping, "E closes supplies cleanly")
	scene.player_pos = arrival


func _go(scene: Valley, goal: Vector3) -> void:
	_key(scene, KEY_W, true)
	for i in 900:
		var to := goal - scene.player_pos
		if Vector2(to.x, to.z).length() < 0.25:
			break
		scene._yaw = atan2(-to.x, -to.z)
		_ticks(scene, 1)
	_key(scene, KEY_W, false)
	scene._yaw = 0.0
	_ticks(scene, 2)


func _clear_mill(scene: Valley, site: Mill, ordinal: int) -> void:
	# Stage only the approach. Walk through the gate and between both props using real key events.
	scene.player_pos = site.position + Mill.DOOR
	_go(scene, site.position + Vector3(0, 0, 5))
	var route: Array = preload("res://game/factory/valley/valley_field.gd").ROUTES[site.index]
	_go(scene, site.position + Vector3(route[0].x, 0, route[0].y))
	t.check(scene.hud.prompt.contains("Take Dynamite"), "trunk prompt %d" % ordinal)
	_tap(scene, KEY_E)
	t.check(scene.get_state().carrying_dynamite and site.taken and not site.star.visible,
			"take dynamite %d" % ordinal)
	_tap(scene, KEY_E)
	t.check(scene.phase == "explore", "cannot plant at trunk")
	for i in range(1, route.size()):
		_go(scene, site.position + Vector3(route[i].x, 0, route[i].y))
	t.check(scene.hud.prompt.contains("Plant"), "core prompt %d: %s" % [ordinal, scene.hud.prompt])
	_tap(scene, KEY_E)
	t.check(scene.get_state().arming_factory == site.index, "open timing ring %d" % ordinal)
	var hand := Hand.new()
	var down := false
	for _step in 1200:
		if site.armed:
			break
		var want := hand.wants(scene._lock, 1.0 / 60.0)
		if want != down:
			_key(scene, KEY_E, want)
			down = want
		_ticks(scene, 1)
	_key(scene, KEY_E, false)
	t.check(site.armed and not scene.get_state().carrying_dynamite and scene.get_state().factories_armed == ordinal,
			"armed workshop %d" % ordinal)


func _blast_mix(scene: Valley) -> void:
	var sfx := scene.audio
	var original := sfx.volume
	var voice := AudioStreamPlayer.new()
	sfx.add_child(voice)
	sfx._local_voices.append(voice)
	sfx.set_volume(0.75)
	var nominal := voice.volume_db
	sfx.set_voice_active(true, 0.035)
	t.check(voice.volume_db < nominal and voice.volume_db > nominal - 10.0,
			"an active blast fades under speech without a volume jump")
	sfx.set_voice_active(true, 0.050)
	var quiet := voice.volume_db
	t.check(quiet < nominal - 10.0 and quiet > nominal - 18.0,
			"detonator leaves room for a voice while retaining the impact")
	sfx.set_volume(0.5)
	sfx._play_local(sfx._tone(0.1, 72, 28, 0.0))
	t.check(is_equal_approx(voice.volume_db, quiet + linear_to_db(0.5 / 0.75)),
			"master changes and newly triggered blasts respect the current speech mix")
	sfx.set_voice_active(false, 0.1)
	t.check(voice.volume_db < linear_to_db(0.5) and voice.volume_db > quiet + linear_to_db(0.5 / 0.75),
			"the sunset swell recovers gradually between lines")
	sfx.set_volume(0.0)
	sfx.set_voice_active(false, 0.5)
	t.check(not voice.playing and voice.volume_db <= -79.9, "master mute survives release")
	sfx.set_volume(original)
	t.check(is_equal_approx(voice.volume_db, linear_to_db(original)), "original gain returns after speech")
	sfx._local_voices.clear()
	voice.free()


func _slam_detonator(scene: Valley) -> void:
	t.check(scene.get_state().detonator_ready, "master detonator ready after 4 armed mills")
	scene.player_pos = scene.Layout.SQUARE + Vector3(0.0, 0.0, 2.2)
	_ticks(scene, 1)
	t.check(scene.hud.prompt.contains("Detonator"), "master detonator prompt")
	var before := scene.collected_confetti
	if scene.shots() < Valley.FULL_SHOTS:
		_tap(scene, KEY_E)
		t.check(scene.phase == "explore", "too few shots are named first")
	_tap(scene, KEY_E)
	t.check(scene.phase == "chain", "master plunger starts chain blast")
	for _step in 360:
		_ticks(scene, 1)
		if scene.phase == "sunset":
			break
	t.check(scene.phase == "sunset" and scene.factories_destroyed == 4
			and scene.collected_confetti == mini(Valley.LIMIT, before + 4 * Valley.BLAST_PAPER),
			"chain blast destroys all four mills and awards payout")


func _finish(scene: Valley, events: Array[int], reveal_ticks := 117) -> void:
	t.check(scene.phase == "sunset" and scene.world.sun.visible, "last blast raises sun")
	var final := scene.collected_confetti
	t.check(final > 0 and scene.factories_destroyed == 4, "paper for the fight")
	_ticks(scene, reveal_ticks)
	t.check(scene.phase == "blackout" and not scene.world.visible, "cut to black")
	_ticks(scene, 239)
	t.check(events.is_empty() and scene.hud.blackout > 3.9, "full awakening before callback")
	_ticks(scene, 1)
	_ticks(scene, 60)
	t.check(scene.phase == "complete" and events.size() == 1 and events[0] == final,
			"exactly one blackout_complete with final count")


func _run() -> void:
	for low: bool in [false, true]:
		var scene := _open(low, 1200)
		var events: Array[int] = []
		scene.blackout_complete.connect(func(total: int) -> void: events.append(total))
		_controls(scene)
		_service_shop(scene)
		var ordinal := 0
		for i: int in [0, 2, 3, 1]:
			ordinal += 1
			_clear_mill(scene, scene.world.factories[i], ordinal)
		_slam_detonator(scene)
		_finish(scene, events, 219)
		scene.free()
		await process_frame
	var hook := _open(true, 0)
	_blast_mix(hook)
	_banks(hook)
	_footing(hook)
	var done: Array[int] = []
	hook.blackout_complete.connect(func(total: int) -> void: done.append(total))
	hook.trigger_test_detonate_all()
	hook.trigger_test_detonate_all()
	_finish(hook, done)
	hook.free()
	await process_frame
	var lobby := _open(true, 0)
	var exits: Array[bool] = []
	lobby.exit_to_lobby.connect(func() -> void: exits.append(true))
	_tap(lobby, KEY_ESCAPE)
	lobby.hud.lobby_requested.emit()
	t.check(exits.size() == 1 and lobby.phase == "exit", "Return to Lobby exits once")
	lobby.free()
	t.finish(self)
