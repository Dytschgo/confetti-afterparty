extends "res://verify/focused/connected_excursions.gd"
## Isolated stages and approach poses. Stock E, V, C, X, Escape edges and
## caller-driven 60 Hz physics. No pausing the game clock to simulate boosts.
const DT := 1.0/60.0

func _initialize() -> void:
	super._initialize()
	t = Fixture.new("boost-visits")

func _excursions() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_open() and j.begin(),"disposable connected kit"):
		for stage in [0,5,7,8]:
			j.kit.belt.tick(25)
			if not t.check(await _venue(stage),"connected Resume "+str(stage)):
				break
			j.kit.transfer_left = 0.0
			await _visit(stage)
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await process_frame
	await create_timer(0.45).timeout
	t.finish(self)

func _frames(n: int) -> void:
	for i in n:
		g._physics_process(DT)

func _step(key: Key) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		if down:
			_frames(1)

func _visit(stage: int) -> void:
	var belt = j.kit.belt
	var label: String = {0:"Gallery",5:"Arctic",7:"Service",8:"Collector"}[stage]
	await _tap(KEY_C)
	await _tap(KEY_X)
	_frames(30)
	t.check(is_equal_approx(belt.slot("magnet").active_seconds,3.5) and is_equal_approx(belt.slot("overdrive").active_seconds,3.5)
			and is_equal_approx(belt.radius_bonus(),0.60) and j.kit.ordinary_limit(100)==150,label+" C and X at full strength")
	await _tap(KEY_ESCAPE)
	_frames(10)
	t.check(not g.playing and is_equal_approx(belt.slot("magnet").active_seconds,3.5) and is_equal_approx(belt.slot("overdrive").active_seconds,3.5),label+" pause")
	await _tap(KEY_ESCAPE)
	# Isolate an already-started Easy Empty payout window from the sale tests.
	j.kit.levels.empty = 2
	j.kit.transfer_armed = false
	j.kit.transfer_left = 3.5
	var tile_ticks := 0
	match stage:
		0:
			g.eye.position = Vector3(11.44,1.64,8.55)
			g.eye.rotation = Vector3.ZERO
			# Crossing the wall jamb no longer puts away the vacuum. Walk
			# to the physical edge of the runner instead of skipping those tiles.
			while g.eye.position.x <= 12.35 and tile_ticks < 32:
				_step(KEY_D)
				tile_ticks += 1
				var active := 3.5 - tile_ticks * DT
				t.check(is_equal_approx(belt.slot("overdrive").active_seconds,active)
						and is_equal_approx(belt.slot("magnet").active_seconds,active)
						and is_equal_approx(j.kit.transfer_left,active),
						"timers spend the tick started on exposed tile "+str(tile_ticks))
				if g.eye.position.x <= 12.35:
					t.check(not g._in_gallery() and not "paused" in g.pages.bar.accessibility_name,
							"tile beyond the jamb still permits sweeping")
			t.check(tile_ticks>1 and g.eye.position.x>12.35,"walk onto the gallery carpet")
			print("GALLERY FLOOR ticks=",tile_ticks," x=",g.eye.position.x," X=",belt.slot("magnet").active_seconds)
		5:
			g.eye.position = Vector3(3.71,1.64,8.45)
			g.eye.look_at(Vector3(4,1.87,10.2))
			await _tap(KEY_E)
		7:
			g.eye.position = Vector3(0,1.64,8.3)
			g.eye.look_at(g.service_beacon.aim_point())
			await _tap(KEY_E)
		8:
			g.eye.position = Vector3(0,1.64,8.3)
			await _tap(KEY_V)
	var bar = g.pages.bar
	var chip = g.hud.lane_label
	if stage in [0,5]:
		var paused_text := "Easy Empty · 4s paused"
		t.check(chip.is_visible_in_tree() and chip.text==paused_text,label+" on entry: "+chip.text)
		t.check(g.hud.lane_panel.get_combined_minimum_size().x<=250,label+" paused chip within shelf "+str(g.hud.lane_panel.get_combined_minimum_size().x))
		var prior: float = j.kit.transfer_left
		await _tap(KEY_ESCAPE)
		_frames(10)
		t.check(not g.playing and not chip.is_visible_in_tree(),label+" pause hides the chip")
		await _tap(KEY_ESCAPE)
		t.check(g.playing and chip.is_visible_in_tree() and chip.text==paused_text
				and j.kit.transfer_left==prior,label+" Resume shows reserved time")
	elif stage==7:
		t.check(not chip.is_visible_in_tree(),"maintenance keeps the service prompt")
	var marker := "X 4s paused"
	t.check(marker in bar.accessibility_name and ("C 4s paused" in bar.accessibility_name)==(stage!=8),label+" immediate pause "+bar.accessibility_name)
	_frames(60)
	if not t.check(g.playing and (g._in_gallery() or g._inside_service() or g._on_ice() or g.ride.mounted),label+" entered"):
		return
	# Gallery travel consumes the tile ticks above. E and V change region before physics.
	var expected_x := 3.5 - tile_ticks * DT
	var expected_c := 2.5 if stage==8 else expected_x
	print("VISIT ",label," after 60 ticks C=",belt.slot("overdrive").active_seconds," X=",belt.slot("magnet").active_seconds)
	t.check(is_equal_approx(belt.slot("overdrive").active_seconds,expected_c) and is_equal_approx(belt.slot("magnet").active_seconds,expected_x),label+" only usable active time spent")
	t.check(is_equal_approx(j.kit.transfer_left,expected_c),label+" Easy Empty spends only available time")
	if stage in [0,5]:
		t.check(chip.text=="Easy Empty · 4s paused",label+" still held")
	elif stage==8:
		t.check(chip.text=="Easy Empty   +50%   ·   3 s","mounted intake keeps spending")
	match stage:
		0: _step(KEY_A)
		5:
			g.eye.position = g.polar.ORIGIN+Vector3(g.polar.HOME.x,1.64,g.polar.HOME.y+0.45)
			await _tap(KEY_E)
		7: await _tap(KEY_E)
		8: await _tap(KEY_V)
	t.check(not "paused" in bar.accessibility_name,label+" immediate return feedback")
	if stage in [0,5]:
		t.check(chip.is_visible_in_tree() and chip.text=="Easy Empty   +50%   ·   4 s",label+" leaving resumes chip immediately")
	_frames(15)
	t.check(not (g._in_gallery() or g._inside_service() or g._on_ice() or g.ride.mounted)
			and is_equal_approx(belt.slot("magnet").active_seconds,expected_x-0.25)
			and is_equal_approx(belt.slot("overdrive").active_seconds,expected_c-0.25)
			and is_equal_approx(j.kit.transfer_left,expected_c-0.25),label+" return and resume countdown")
	var kit = preload("res://game/campaign/supplies.gd").new()
	t.check(kit.restore(j.kit.snapshot()) and kit.belt.snapshot()==belt.snapshot(),label+" kit round trip")
	if stage==8:
		await _reload_aboard()
		belt = j.kit.belt
	if stage==0:
		# End exactly as the player steps into the gallery. A spent ability
		# cannot regain a tick or display a ghost hold at this boundary.
		belt.tick(belt.slot("magnet").active_seconds-DT)
		_step(KEY_D)
		t.check(g._in_gallery() and not belt.slot("magnet").active and "X 18s cooldown" in bar.accessibility_name
				and not "paused" in bar.accessibility_name,"expiration at arch takes precedence "+bar.accessibility_name)
	belt.tick(4.0)
	var before: float = belt.slot("magnet").seconds
	j.tick(1.0,false)
	t.check(is_equal_approx(before-belt.slot("magnet").seconds,1.0),label+" cooldown continues off floor")

func _reload_aboard() -> void:
	g.eye.position = Vector3(0,1.64,8.3)
	await _tap(KEY_V)
	await _tap(KEY_ESCAPE)
	if not t.check(not g.playing and g.ride.mounted and "paused" in g.pages.bar.accessibility_name,"pause aboard"):
		return
	if not await _choose(g.pages.menus,"TitleButton") or not await _arrive(HOTEL_SCENE):
		return
	if not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return
	g = current_scene
	g.set_physics_process(false)
	j = g.journey
	var left: float = j.kit.belt.slot("magnet").active_seconds
	t.check(not g.ride.mounted and left>0.0 and left<=3.25001 and "paused" not in g.pages.bar.accessibility_name
			and "active" in g.pages.bar.accessibility_name,"cold Resume uses on-foot pose, no new seconds")
	_frames(1)
	t.check(is_equal_approx(j.kit.belt.slot("magnet").active_seconds,left-DT),"cold timer resumes immediately")
