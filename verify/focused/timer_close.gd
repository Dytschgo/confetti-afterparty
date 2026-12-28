extends "res://verify/focused/boost_visits.gd"
## In-process close decision only. Never send the system quit event to the test runner.
## The inherited initializer enforces headless, Dummy and a new absolute save folder.
func _initialize() -> void:
	super._initialize()
	t = Fixture.new("timer-close")

func _excursions() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_open() and j.begin() and await _venue(0),"disposable connected Ballroom"):
		if await _timers() and await _replay_close():
			await _guards()
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await process_frame
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)

func _read_timer(active: float, ready: float, empty: float, where: String) -> bool:
	# Decode the actual published slots with brand new Journey, Ledger and Campaign.
	var host: Journey = g.journey
	var ok := _open()
	var restored: Journey = j
	j = host
	if not t.check(ok and restored.current==2 and restored.records.generation==host.records.generation
			and restored.kit.cash==host.kit.cash and restored.kit.count==0 and restored.kit.pending()==0
			and restored.removed()==0, where+" checkpoint, no sale or paper"):
		return false
	for id in ["overdrive","magnet"]:
		var slot := restored.kit.belt.slot(id)
		if not t.check(is_equal_approx(slot.active_seconds,active) and is_equal_approx(slot.seconds,ready),
				where+" "+id+" active and remaining "+str(slot)):
			return false
	return t.check(not restored.kit.transfer_armed and is_equal_approx(restored.kit.transfer_left,empty)
			and not restored.kit.stride.active and is_equal_approx(restored.kit.stride.stamina,host.kit.stride.stamina),
			where+" Easy Empty and stamina, no held sprint")

func _timers() -> bool:
	# Stage the prior paid Easy Empty window and sprint. No sale, pickup, or cash mutation.
	j.kit.levels.empty = 3
	j.kit.levels.sprint = 1
	j.kit.transfer_left = 6.0
	j.kit.transfer_armed = false
	if not t.check(j.kit._configure(),"equipped timers"):
		return false
	if g._intro_waiting:
		g._start_introduction()
	await _tap(KEY_C)
	await _tap(KEY_X)
	if not _read_timer(4,22,6,"activation"):
		return false
	var seq := j.records.generation
	_frames(60)
	j.kit.step(0.1,true,true)
	if not t.check(g.playing and not g.dirty and not g.intro_dirty and j.kit.stride.stamina<1.0
			and j.records.generation==seq,"only elapsed state changed, flags clean"):
		return false
	if not t.check(g._accept_window_close() and j.records.generation==seq+1,"clean close publishes once") \
			or not _read_timer(3,21,5,"direct close"):
		return false
	await _tap(KEY_ESCAPE)
	_frames(30)
	if not t.check(g.pages.mode=="pause","pause control") or not _read_timer(3,21,5,"pause"):
		return false
	await _tap(KEY_ESCAPE)
	_frames(240)
	if not t.check(g.playing and not g.dirty and not g.intro_dirty and g._accept_window_close(),"close in rest") \
			or not _read_timer(0,17,1,"expired C/X"):
		return false
	await _tap(KEY_ESCAPE)
	if not await _choose(g.pages.menus,"TitleButton") or not await _arrive(HOTEL_SCENE):
		return false
	if not t.check(current_scene.journey.current==2 and is_equal_approx(current_scene.journey.kit.belt.slot("magnet").seconds,17.0)
			and is_equal_approx(current_scene.journey.kit.transfer_left,1.0),"real title sees same save"):
		return false
	if not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	g = current_scene
	g.set_physics_process(false)
	j = g.journey
	_frames(90)
	if not t.check(j.kit.transfer_left==0.0 and j.kit.belt.slot("overdrive").seconds<16,"Resume spends rest"):
		return false
	# Use the real travel transaction and immediately return, without changing scene.
	var rest: float = j.kit.belt.slot("overdrive").seconds
	var saved: Dictionary = g._room_snapshot()
	if not t.check(j.travel(0,saved),"save Lobby return"):
		return false
	var host := j
	var ok := _open()
	var lobby := j
	j = host
	return t.check(ok and lobby.current==0 and lobby.last_away==2 and is_equal_approx(lobby.kit.belt.slot("overdrive").seconds,rest)
			and lobby.kit.transfer_left==0.0 and j.travel(2),"travel preserves rest and spent Easy Empty")

func _replay_close() -> bool:
	# Stage the single key column and the approach after the travel check.
	var cell: int = g.lost_key.cell
	var n: int = g.field.remaining[cell]
	if n>0:
		if not t.check(j.tour.collect(n),"stage real key cell into the bag"):
			return false
		g.field.remaining[cell] = 0
		g.field.live_count -= n
	var site: Vector2 = g.lost_key.site
	g.eye.position = Vector3(site.x,1.64,site.y)
	g._check_key(0.0)
	if not t.check(g.finds.current!=null and g.field.lost_key and not g.save_failed,"first key claim saved"):
		return false
	lifetime = j.milestone.lifetime
	await _tap(KEY_ENTER)
	var seq := j.records.generation
	var cash := j.kit.cash
	var rest: float = j.kit.belt.slot("magnet").seconds
	_frames(60)
	await _tap(KEY_I)
	if not t.check(not g.playing and g.finds.current!=null and not g.dirty and not g.intro_dirty
			and j.records.generation==seq and j.kit.cash==cash,"I replay after timer-only movement"):
		return false
	if not t.check(g._accept_window_close() and j.records.generation==seq+1,"close on I replay publishes elapsed rest"):
		return false
	var host := j
	var ok := _open()
	var disk := j
	j = host
	if not t.check(ok and disk.kit.cash==cash and disk.kit.count==n and disk.kit.items.has("key101")
			and is_equal_approx(disk.kit.belt.slot("magnet").seconds,rest-1.0),"key paid once and cooldown retained"):
		return false
	# Leave the replay open for the failed-write guard below.
	return true

func _guards() -> void:
	# Synthetic write failure. No disk permissions are changed.
	var records := j.records
	var folder := records.folder
	var original := _hashes()
	records.folder = ""
	var refused: bool = not g._accept_window_close()
	var warned: bool = g.finds.current==null and g.pages.warned_exit("quit") and not g.pages.warned_exit("title")
	var acknowledged: bool = refused and warned and g._accept_window_close()
	records.folder = folder
	if not t.check(refused and warned and acknowledged and original==_hashes(),"only deliberate second close can discard"):
		return
	await _tap(KEY_ESCAPE)
	var host := j
	if not t.check(g.playing and g.link.checkpoint() and not g.pages.warned_exit("quit") and _open(),"retry and open peer"):
		return
	var peer := j
	j = host
	if not t.check(peer.checkpoint(),"peer publishes newer generation"):
		return
	var winner := _hashes()
	t.check(not g._accept_window_close() and not g.playing and g.pages.warned_retired()
			and g._accept_window_close() and winner==_hashes(),"stale timer-only close warns and preserves peer")
