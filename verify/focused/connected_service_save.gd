extends "res://verify/focused/connected_restart.gd"
## Stage travel & eye poses. Hotel credit/service from journey_cycles.
## No synthetic bag, service state, item, wallet or door callbacks.
var g
var hall := {}
var due := 0
var bank := 0
var cargo := 0
var origin := 0
var stage := 0
var reach := 0.0
var dock: Vector3
var entry: Vector3

func _initialize() -> void:
	t = Fixture.new("connected-service-save")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]) \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_cases.call_deferred()

func _cases() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_open() and j.begin() and _hotel() and j.kit.buy("tips") and j.kit.buy("shock"),
			"hotel service, paid Tip I and Shock I"):
		for number in [4,7]:
			stage = number
			if not t.check(await _case(),"partial service, claim and sale stage %d"%stage):
				break
	ship.free()
	if current_scene:
		current_scene.queue_free()
	var drained := Time.get_ticks_msec()+430
	while Time.get_ticks_msec()<drained:
		await process_frame
		OS.delay_msec(8)
	t.finish(self)

func _enter_scene() -> bool:
	if not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	g = current_scene
	j = g.journey
	g.set_physics_process(false)
	g._physics_process(1.0/60)
	return t.check(g.playing and not g.save_failed and j.current==stage+2 and not g.service.inside
			and j.kit.serviced and j.kit.level("motor")==3 and j.kit.level("tips")==1 and j.kit.level("shock")==1,
			"Resume in the correct hall with paid kit")

func _click() -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = root.get_visible_rect().size/2
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	for tick in 9:
		g._physics_process(1.0/60)

func _effect() -> float:
	return g._shock_radius() if stage==4 else g._brush_radius(false)

func _state(side: int, claimed: bool, sold := false) -> bool:
	var expected: float = reach + ((1.0 if stage==4 else 0.8) if claimed else 0.0)
	return t.check(j.kit.count==(0 if sold else cargo) and g.tour.bin==j.kit.count
			and j.kit.pending()==(0 if sold else due) and j.kit.carry==0 and j.kit.cash==bank+(due if sold else 0)
			and g.field.snapshot()==hall and g.tour.removed==cargo and j.milestone.lifetime==origin+cargo+side
			and g.service.claimed==claimed and j.kit.items.has(Journey.PARTS[stage])==claimed
			and is_equal_approx(_effect(),expected) and not g.save_failed,
			"stage %d lifetime %d freight %d pending %d claimed %s sold %s"%[stage,j.milestone.lifetime,j.kit.count,j.kit.pending(),claimed,sold])

func _reload(sold := false) -> bool:
	var before := j
	var live: PackedInt32Array = g.service.live.duplicate()
	var credit := 1920-live[0]-live[1]-live[2]
	var fitted: bool = g.service.claimed
	await _tap(KEY_ESCAPE)
	if not t.check(g.pages.mode=="pause" and _state(credit,fitted,sold),"Escape commits even a partly swept site"):
		return false
	if not await _choose(g.pages.menus,"TitleButton") or not await _arrive(HOTEL_SCENE):
		return false
	if not t.check(current_scene.mode=="title" and not has_meta("journey_session"),"no hot session bypass"):
		return false
	if not await _enter_scene():
		return false
	return t.check(j!=before and g.service.live==live and _state(credit,fitted,sold),"new Journey restores exact service counters")

func _board() -> bool:
	g.eye.position = Vector3(0,1.64,8.3)
	g.eye.look_at(g.service_beacon.aim_point())
	dock = g.eye.position
	var s = g.service
	if not t.check(g.link.prompt()=="E  "+s.title,"boarding sign wins over sale with real cargo"):
		return false
	await _tap(KEY_E)
	entry = g.eye.position
	if not t.check(s.inside and j.kit.count==cargo and j.kit.cash==bank,"enter without selling"):
		return false
	for i in 3:
		if not t.check(s.paper[i].visible_instance_count==s.live[i],"visible site count %d"%i):
			return false
	return true

func _site(index: int, partial := false) -> bool:
	var s = g.service
	g.eye.position = s.OFFSET + Vector3(s.sites[index].x,1.64,s.sites[index].y+0.32)
	g.eye.look_at(s.point(index))
	for attempt in 24:
		var before: int = s.live[index]
		if not before or s.target(g.eye,g._brush_reach(false))!=index:
			return false
		_click()
		if s.live[index]>=before or j.kit.count!=cargo or j.kit.cash!=bank:
			return false
		if partial:
			return t.check(s.live[index]>0 and g.dirty,"single LMB leaves unsaved partial progress")
		if not s.live[index]:
			return true
	return false

func _case() -> bool:
	j.previous = j.current
	j.visited |= 1 << (stage+2)
	j._select(stage+2)
	if not j.checkpoint() or not await _title() or not await _enter_scene():
		return false
	origin = j.milestone.lifetime
	bank = j.kit.cash
	reach = _effect()
	if not t.check(j.kit.count==0 and g.tour.removed==0 and g.service.live.count(640)==3,"fresh hall and service"):
		return false
	# Place eye at normal standing height over a nearby actual occupied column.
	var p: Vector3 = g.field.nearest(g.eye.position)
	if not p.is_finite():
		return false
	g.eye.position = Vector3(p.x,1.64+g.field.footing(Vector2(p.x,p.z)),p.z)
	g.eye.rotation = Vector3(-1.56,0,0)
	_click()
	cargo = j.kit.count
	due = j.kit.pending()
	hall = g.field.snapshot()
	if not t.check(cargo>0 and cargo<j.kit.capacity() and due==2*cargo and _state(0,false),"real freight at Tip I"):
		return false
	if not await _board() or not _site(0) or not _site(1,true):
		return false
	if not await _reload() or not await _board():
		return false
	var s = g.service
	if not t.check(s.live[0]==0 and s.live[1]>0 and s.live[1]<640 and s.live[2]==640 and not s.walkable(s.space.discovery()),"one clear, partial and untouched"):
		return false
	if stage==4:
		if not t.check(s.space.lab_lit==1 and is_equal_approx(s.space.lab_fill[1],1.0-float(s.live[1])/640),"only the cleared lab lights"):
			return false
	if not _site(1) or not _site(2,true) or not await _reload() or not await _board():
		return false
	s = g.service
	if not t.check(s.live.count(0)==2 and s.live[2]>0 and s.live[2]<640 and s.walkable(s.space.discovery())==(stage==7)
			and not s.space.get_node("Discovery").visible,"Tidal lane only, no early prize"):
		return false
	if stage==7:
		var goal: Vector2 = s.space.discovery()
		g.eye.position = s.OFFSET+Vector3(goal.x,1.64,goal.y)
		await _tap(KEY_E)
		if not t.check(s.inside and not s.claimed and not g.finds.current,"third intake still required"):
			return false
	if not _site(2) or not await _reload() or not await _board():
		return false
	s = g.service
	var prize = s.space.get_node("Discovery")
	g.eye.position = prize.global_position + Vector3(0,0,1.22)
	g.eye.position.y = 1.64
	g.eye.look_at(prize.global_position)
	# The action replaces the chip only while the prize is targeted. Call twice
	# without changing state to exercise the HUD cache as well as first draw.
	var front: Basis = g.eye.basis
	for turn in [false,true,false]:
		g.eye.basis = front
		if turn:
			g.eye.rotate_y(PI)
		for draw in 2:
			g._update_hud()
			if not t.check(s.facing_prize(g.eye)==(not turn)
					and (g.link.prompt()=="E  Take "+s.prize)==(not turn)
					and g.hud._prompt_text==g.link.prompt() and g.hud.prompt_panel.is_visible_in_tree()==(not g.link.prompt().is_empty())
					and g.hud.gate_panel.visible==turn and g.hud.progress_pct.text=="100%"
					and (not turn or g.hud.gate_label.text=="Passage open"),
					"discovery prompt clears return sign, %d turn=%s draw=%d"%[stage,turn,draw]):
				return false
	if not t.check(prize.is_visible_in_tree() and s.prize in g.link.prompt(),"unclaimed prize survives a title round trip"):
		return false
	await _tap(KEY_E)
	if not t.check(g.finds.current and not g.playing and _state(1920,true),"claim once"):
		return false
	await _tap(KEY_ESCAPE)
	await _tap(KEY_E)
	if not t.check(g.playing and not g.finds.current and s.inside and _state(1920,true),"repeated E cannot stack"):
		return false
	g.eye.position = entry
	g.eye.rotation = Vector3(-0.31,2,0)
	var heading: Basis = g._platform_heading if g._platform_heading != Basis() else g.eye.basis
	await _tap(KEY_E)
	if not t.check(not s.inside and g.eye.position.is_equal_approx(dock) and g.eye.basis.is_equal_approx(heading)
			and _state(1920,true),"same boarding spot with return heading and original cargo"):
		return false
	g.eye.look_at(g.station.slot)
	if not t.check(g.link.prompt()=="E  Unload","slot selects sale"):
		return false
	await _tap(KEY_E)
	if not _state(1920,true,true) or not await _reload(true):
		return false
	g.eye.position = dock
	g.eye.look_at(g.station.slot)
	await _tap(KEY_E)
	return t.check(not g.service.inside and _state(1920,true,true),"second E after sale and Resume pays zero")
