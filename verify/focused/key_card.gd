extends "res://verify/focused/connected_excursions.gd"
## Inherit the strict fresh absolute --save-dir, headless and Dummy guards.
## Stage venues, kit and the exposed key column. Actual walk-over handler,
## checkpoint, card and keyboard reinspection. No synthetic reward call.

func _initialize() -> void:
	super._initialize()
	t = Fixture.new("key-card")

func _excursions() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_open() and j.begin(), "new disposable campaign"):
		t.check(j.earn("remote") and j.earn("skate"), "stage both hotel collectibles before travel")
		for stage in [0,1,2]:
			# An inherited key is on the permanent wall but this run's field is fresh.
			if stage == 2:
				j.kit.items["key103"] = true
			if not t.check(await _venue(stage), "Resume stage "+str(stage)):
				break
			if stage == 1:
				# Reproduce the Motor VII and Roomy Bag I case with a compact HUD count.
				j.kit.levels.motor = 7
				j.kit.levels.bag = 1
			if stage==0:
				await _check_inventory(2)
			if stage==0:
				_counter()
				await _tap(KEY_E)
				t.check(g.notice=="Bin empty","do not offer I before the room key returns")
			if not await _claim_card(stage):
				break
			if stage==1:
				await _counter_inspection()
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await process_frame
	await create_timer(0.45).timeout
	t.finish(self)

func _read_card(number: int, reward: String) -> bool:
	await process_frame
	var card = g.finds.current
	if not t.check(card != null and not g.playing, "inspection open"):
		return false
	var body: Label
	var title := ""
	var gain := ""
	for child in card.panel.get_children():
		if child is Label:
			match child.theme_type_variation:
				&"Display": title = child.text
				&"Heading": gain = child.text
				&"BodyDark": body = child
	if not t.check(body != null and body.is_visible_in_tree() and title == "Room %d"%number and gain == reward,
			"Room %d expected %s, saw %s"%[number,reward,gain]):
		return false
	var lines := body.get_line_count()
	return t.check(body.text.length()>10 and lines>0 and lines==body.get_visible_line_count() and body.size.x<=386.1
			and body.position.y+body.size.y<=card.button.position.y,
			"Room %d readable %d lines: %s"%[number,lines,body.text])

func _claim_card(stage: int) -> bool:
	var number := 101+stage
	var id := "key%d"%number
	var first := stage!=2
	var capacity := j.kit.capacity()
	var cash := j.kit.cash
	if not t.check(j.kit.items.has(id)==(not first) and not g.field.lost_key
			and (stage!=1 or capacity==7500016), "wall ownership distinct from fresh field"):
		return false
	# Same single-column setup as timer_close.gd. Use the real inventory and
	# field counts together so a successful claim really is checkpointed.
	var cell: int = g.lost_key.cell
	var count: int = g.field.remaining[cell]
	if count>0:
		if not t.check(j.tour.collect(count),"stage column into bag"):
			return false
		g.field.remaining[cell] = 0
		g.field.live_count -= count
	var site: Vector2 = g.lost_key.site
	g.eye.position = Vector3(site.x,1.64,site.y)
	var held := j.kit.count
	var pending := j.kit.pending()
	g._check_key(0.0)
	var tip: int = j.kit.cash-cash
	if not t.check(g.field.lost_key and not g.save_failed and j.kit.items.has(id)
			and j.kit.capacity()==capacity+int(first) and tip>0,
			"one tip per run, one slot per distinct permanent key (key %s, saved %s, slots %d then %d, cash %d then %d)"%[j.kit.items.has(id),not g.save_failed,capacity,j.kit.capacity(),cash,j.kit.cash]):
		return false
	if not await _read_card(number,"+$%d tip"%tip):
		return false
	await _tap(KEY_ENTER)
	if stage==0:
		await _check_inventory(3)
	g._check_key(0.0)
	await _tap(KEY_I)
	if not await _read_card(number,"Tip already paid"):
		return false
	await _tap(KEY_ENTER)
	if stage==0:
		await _check_inventory(3)
		# Presentational variant only. Restore the mask before saving again.
		var found: int = g.hunt.found
		g.hunt.found |= 2
		await _tap(KEY_I)
		var located := await _read_card(number,"Tip already paid")
		g.hunt.found = found
		if not located:
			return false
		await _tap(KEY_ENTER)
	return t.check(g.playing and j.kit.capacity()==capacity+int(first) and j.kit.cash==cash+tip
			and j.kit.count==held and j.kit.pending()==pending, "I grants no money, slots or paper")

func _counter() -> void:
	g.eye.position = Vector3(0.78,1.64,9.2)
	g.eye.look_at(g.station.slot)
	t.check(g._near_station(), "within reach of station")

func _counter_inspection() -> void:
	_counter()
	var wallet := j.kit.cash
	var due := j.kit.pending()
	var capacity := j.kit.capacity()
	await _tap(KEY_E)
	t.check(due>0 and j.kit.cash==wallet+due and j.kit.count==0 and g.notice_time<=0,
			"E sells the key column before any inspection hint")
	var prompt: String = g.link.prompt()
	await _tap(KEY_E)
	t.check(g.notice=="Bin empty   ·   I to inspect the key" and g.notice_time>0 \
			and prompt.contains("Supplies") and g.link.prompt()==prompt and g.playing,
			"empty E explains the displayed key without displacing B")
	await _tap(KEY_I)
	if await _read_card(102,"Tip already paid"):
		await _tap(KEY_ENTER)
	t.check(g.playing and j.kit.cash==wallet+due and j.kit.count==0 and j.kit.capacity()==capacity,
			"neither repeated E nor I pays the returned key or slot again")

func _check_inventory(expected: int) -> void:
	await _tap(KEY_ESCAPE)
	var panel = g.pages.menus
	var summary := ""
	for label: Label in panel.find_children("*","Label",true,false):
		if label.text.begins_with("ROOM "):
			summary = label.text
	t.check(panel.page=="pause" and j.kit.items.size()==expected and summary.begins_with("ROOM 03 ")
			and summary.ends_with("%d COLLECTIBLES TOTAL" % expected),
			"Ballroom pause distinguishes room progress from the permanent total "+str(expected))
	await _tap(KEY_ESCAPE)
	t.check(g.playing and panel.page=="","resume after inventory check")
