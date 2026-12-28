extends "res://verify/focused/connected_service_save.gd"
## A partial site can cross 50M well before the next pause or site clear.
## This case samples the live model and point card BEFORE another frame.
const MarksModel = preload("res://game/campaign/milestones.gd")
const BEFORE := 49999999
const STEP := 1.0 / 60.0
const FREIGHT := 7
const PRESS := 56 # Motor III, zero Wide: 32 + 8*3.
var main_taken := 0

func _initialize() -> void:
	t = Fixture.new("service-draw")
	path = Fixture.arg("save-dir")
	var args := PackedStringArray(["--save-dir="+path])
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or OS.get_cmdline_user_args()!=args \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_service_draw.call_deferred()

func _service_draw() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	stage = 4
	ship.launched.connect(func(): launches+=1)
	if t.check(_earn_before(),"earned through Neon plus partial Orbital, 49,999,999 lifetime, seven unsold"):
		t.check(await _trial(),"partial Annex credit and repeat restore")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func _earn_before() -> bool:
	if not _open() or not j.begin() or not _hotel() or not j.kit.buy("tips") or not j.kit.buy("shock"):
		return false
	for room in range(2,6):
		if not _floor(room,false,3):
			return false
	if j.current!=6 or lifetime!=44001900:
		return false
	var f := Field.new()
	cursor = 0
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	while lifetime<BEFORE-FREIGHT:
		if not _lot(f,mini(j.kit.capacity(),BEFORE-FREIGHT-lifetime)) or j.tour.unload()<=0:
			return false
	if not _lot(f,FREIGHT) or not j.checkpoint(f.snapshot()) or not _open():
		return false
	main_taken = j.removed()
	cargo = j.kit.count
	due = j.kit.pending()
	bank = j.kit.cash
	return main_taken==5998099 and cargo==FREIGHT and due==14 and j.milestone.lifetime==BEFORE

func _credit(expected: int) -> bool:
	var marks: Array = j.milestone.snapshot().marks
	var index := MarksModel.MAIN+MarksModel.SIDE_ROOMS.find(6)
	return j.milestone.lifetime==BEFORE+expected \
			and marks[6]==main_taken and marks[index]==expected and marks[index+1]==0 and marks[index+2]==0

func _separate() -> bool:
	return j.current==6 and j.removed()==main_taken and j.pace().removed==main_taken and g.field.snapshot()==hall \
			and j.kit.count==FREIGHT and j.kit.pending()==due and j.kit.cash==bank and not j.kit.carry \
			and not j.kit.items.has("lens") and not g.service.claimed and not g.save_failed

func _once() -> bool:
	var s = g.service
	g.eye.position = s.OFFSET + Vector3(s.sites[0].x,1.64,s.sites[0].y+0.32)
	g.eye.look_at(s.point(0))
	if not s.walkable(s.local_point(g.eye.position)) or s.target(g.eye,g._brush_reach(false))!=0:
		return false
	for down in [true,false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = root.get_visible_rect().size/2
		ev.pressed = down
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
	g._physics_process(STEP)
	return true

func _sample(held_back: int) -> bool:
	var s = g.service
	var generation := j.records.generation
	var pace := j.pace().snapshot()
	var n := held_back+PRESS
	if not _once() or not t.check(g.dirty and generation==j.records.generation and s.live==PackedInt32Array([640-n,640,640]) and s.last_site==0 and s.live.count(0)==0,"one non-clearing LMB pulse before checkpoint"):
		return false
	print("SERVICE DRAW amount=",PRESS," side total=",n," lifetime=",j.milestone.lifetime)
	if not t.check(_credit(n),"all new service paper immediately credited once"):
		return false
	t.check(_separate() and j.pace().snapshot()==pace,"no side paper in main tally, bins, elapsed time, bag or cash")
	for i in 24:
		g._physics_process(STEP)
	t.check(_credit(n) and generation==j.records.generation and j.pace().snapshot()==pace and s.paper[0].visible_instance_count==640-n,"settled site and no extra pickup, save or clock advance")
	return true

func _trial() -> bool:
	if not await _title() or not await _enter_scene():
		return false
	hall = g.field.snapshot()
	if not t.check(_separate() and _credit(0),"paid kit, clean service"):
		return false
	if not await _board() or not _sample(0):
		return false
	var pace := j.pace().snapshot()
	# A stale snapshot would pair a new milestone with the old service
	# totals. It must be refused before replacing any live or stored field.
	var revision := j.records.generation
	var old_field := j.tour.saved_field.duplicate(true)
	var on_disk := _hashes()
	var stale := hall.duplicate(true)
	stale.service = [640-PRESS+1,640,640,false]
	t.check(not j.checkpoint() and not j.checkpoint(hall) and not j.checkpoint(stale),"refuse absent and stale partial sites")
	for invalid in [[640,640,0,true],[641,630,630,false],[0.5,640,640,false],["0",0,0,false],[0,0]]:
		stale.service = invalid
		t.check(not j.sync(stale),"refuse malformed service data without a write")
	t.check(j.tour.saved_field==old_field and j.rooms[str(j.current)]==old_field and j.records.generation==revision
		and _hashes()==on_disk and _credit(PRESS) and g.dirty,"no replacement or credit change after rejected save")
	var sealed := false
	for i in 2:
		if not t.check(g.link.checkpoint() and _separate() and _credit(PRESS) and j.pace().snapshot()==pace,"repeated checkpoint cannot credit twice"):
			return false
		sealed = j.tour.saved_field.service==[640-PRESS,640,640,false]
		if not t.check(sealed,"stored partial site exactly"):
			return false
	# Reuse the same dictionary, first its array and then the key.
	var reuse := j.tour.saved_field.duplicate(true)
	t.check(j.sync(reuse),"accept an unchanged service snapshot")
	reuse.service[0] = 640
	reuse.service[1] = 640-PRESS
	t.check(not j.sync(reuse) and j.tour.saved_field.service==[640-PRESS,640,640,false],
			"mutating a supplied array cannot reset the saved site")
	reuse.service = [640,640,640-PRESS,false]
	t.check(not j.sync(reuse) and j.rooms[str(j.current)].service==[640-PRESS,640,640,false],
			"replacing a supplied array cannot shift progress")
	stale.service = [640,640-PRESS,640,false]
	t.check(not j.checkpoint(stale) and j.tour.saved_field.service==[640-PRESS,640,640,false],"cannot shift previously cleaned site between counters")
	g._physics_process(STEP)
	var prior := j
	await _tap(KEY_ESCAPE)
	if not t.check(g.pages.mode=="pause" and _credit(PRESS) and j.pace().snapshot()==pace,"pause while inside the passage"):
		return false
	if not await _choose(g.pages.menus,"TitleButton") or not await _arrive(HOTEL_SCENE) or has_meta("journey_session") or not await _enter_scene():
		return false
	if not t.check(j!=prior and _credit(PRESS) and _separate() and g.service.live==PackedInt32Array([584,640,640]),"cold Resume outside after partial site, no replay or payout"):
		return false
	if not await _board() or not _sample(PRESS):
		return false
	pace = j.pace().snapshot()
	g.eye.position = entry
	await _tap(KEY_E)
	if not t.check(not g.service.inside and g.eye.position.is_equal_approx(dock) and _credit(2*PRESS) and _separate() and j.pace().snapshot()==pace,"E returns to dock, commits only the second delta and leaves crew time untouched"):
		return false
	if not t.check(g.link.checkpoint() and _credit(2*PRESS),"post-return checkpoint remains idempotent"):
		return false
	lifetime = BEFORE+2*PRESS
	if not t.check(_open() and _credit(2*PRESS),"independent profile reopen retains the two prefixes and no extra point"):
		return false
	# JSON numbers can come back as floats. Check the integers and flag individually.
	var saved: Variant = j.tour.saved_field.get("service")
	if not t.check(Journey.Tour._service_valid(4,saved) and saved[0]==528 and saved[1]==640
			and saved[2]==640 and not saved[3],"both pulls retained on the first site only"):
		return false
	return t.check(j.kit.cash==bank and j.kit.pending()==due and j.kit.count==FREIGHT
			and j.pace().snapshot()==pace,"reopening preserves the wallet, bag and room clock")
