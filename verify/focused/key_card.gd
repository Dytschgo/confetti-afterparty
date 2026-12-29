extends "res://verify/focused/connected_excursions.gd"
## Inherit the strict fresh absolute --save-dir, headless and Dummy guards.
## Stage venues, kit and the exposed key column. Actual walk-over handler,
## checkpoint, card and keyboard reinspection. No synthetic reward call.
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Hall = preload("res://game/scale/grand_tour.gd")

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
	await _collection_key()
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self,0.45)
	t.finish(self)

## Leave just Pull Power available to get a reproducible card from the real
## random picker. A paid third while it's open must not silently buy the next.
func _collection_key() -> void:
	var folder := t.work_dir("pull-key")
	if folder.is_empty():
		return
	var run := Facts.open(folder)
	if not t.check(run!=null and run.begin() and Facts.clean(run,0,1.0) and run.travel(1)
			and Facts.clean(run,1,1.0) and run.travel(2),"open a fresh Collection hall"):
		return
	var kit := run.kit
	kit.unload()
	kit.cash = 1546058778
	for id: String in kit.Trial.EQUIPMENT:
		for step in kit.step_count(id):
			if id=="pull" and kit.level(id)==5:
				break
			if not kit.buy(id):
				t.check(false,"stage "+id+" step "+str(step))
				return
	if not t.check(kit.eligible_free_upgrades()==["pull"],"one fitting remains on offer"):
		return
	run.hotel.settings.low_graphics = true
	run.hotel.settings.volume = 0.0
	set_meta("journey_session",run)
	var hall := Hall.new()
	root.add_child(hall)
	current_scene = hall
	await process_frame
	hall.set_physics_process(false)
	var cell := hall.lost_key.cell
	var amount: int = hall.field.remaining[cell]
	if amount:
		if not t.check(run.tour.collect(amount),"clear the real key column"):
			return
		hall.field.remaining[cell] = 0
		hall.field.live_count -= amount
	hall.eye.position = Vector3(hall.lost_key.site.x,1.64,hall.lost_key.site.y)
	var cash := kit.cash
	hall._check_key(0.0)
	var card := hall.finds.current
	if not t.check(card!=null and hall._pending_key_upgrade.get("part")==1 and kit.cash==cash
			and card.button.accessibility_name.contains("Part 1/3") and card.body.text.contains("Worth $2,400,000 · +1 bag slot"),
			"the key previews one third at the current cash price"):
		return
	await process_frame
	t.check(card.body.get_visible_line_count()==card.body.get_line_count() and card.body.get_rect().end.y<card.button.position.y,
			"the gain and key hint fit above the button")
	var saved := Facts.open(folder)
	t.check(saved!=null and not saved.tour.saved_field.get("lost_key",false) and not saved.kit.items.has("key101")
			and saved.kit.part_index("pull")==0,"pending reward and wall slot are absent together on disk")
	t.check(kit.buy("pull") and kit.level("pull")==5 and kit.part_index("pull")==1,"install a paid third before accepting")
	card.dismiss()
	t.check(not hall.field.lost_key and not kit.items.has("key101") and kit.part_index("pull")==1
			and kit.cash==cash-2400000 and hall._pending_key_upgrade.is_empty(),"a stale key leaves the next third claimable")
	hall._check_key(0.0)
	card = hall.finds.current
	if not t.check(card!=null and card.button.accessibility_name.contains("Part 2/3")
			and card.body.text.contains("Worth $2,640,000"),"a new key card quotes the second third"):
		return
	card.dismiss()
	card.dismiss()
	hall._check_key(0.0)
	t.check(hall._checkpoint() and hall.field.lost_key and kit.items.has("key101") and kit.part_index("pull")==2
			and kit.level("pull")==5 and kit.cash==cash-2400000,"the second third is fitted once for free")
	saved = Facts.open(folder)
	t.check(saved!=null and saved.kit.items.has("key101") and saved.tour.saved_field.get("lost_key",false)
			and saved.kit.part_index("pull")==2 and saved.kit.price("pull")==2960000 and saved.kit.cash==kit.cash,
			"the key, slot, one free third and unchanged balance reopen together")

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
	t.check(panel.page=="pause" and j.kit.items.size()==expected and panel.find_child("CleanBar",true,false),
			"the pause keeps the finds and shows how clean the Ballroom is: "+str(expected))
	await _tap(KEY_ESCAPE)
	t.check(g.playing and panel.page=="","resume after inventory check")
