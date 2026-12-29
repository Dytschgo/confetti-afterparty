extends SceneTree
## Headless campaign through the real scenes, doors, shops, deliveries and
## saves. Position the player at each stop, use real pulls at the edges and
## batch the middle sweeps and sales. Open and leave all 18 games with input.
## Test the four locked cabinets first, then bypass just the prerequisite for
## one visit without marking earlier games won. Skip mill arming, detonator
## confirmation and the boss intro, then inject damage. After a cold Resume,
## resubmit the saved results to test duplicate credit without a second fight.
##   --from=0 --to=11   places in the route; 11 is the Works and the fight.
##   --economy-direct   fresh full route only. Skip the optional game visits.
## Both fresh routes audit earned and spent SP through a cold restart.
## Needs --collection-06, the switch that opens the real game's saves.
## Later starts use a model fixture with cash and prior room, game and key
## progress. Only fresh starts measure the budget from a clean slate.
const Fixture = preload("res://verify/focused/fixture.gd")
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const StageSlots = preload("res://verify/fixtures/stage_slots.gd")
const Journey = Facts.Journey
const Training = Journey.Training
const PAIR := ["annihilator","typhoon_drones"]
const HOTEL := "res://main.tscn"
const VENUE := "res://game/scale/grand_tour.tscn"
const WORKS := "res://game/factory/factory_host.tscn"
const FIRST := ["vacuum","bag","motor","wide","walk"]
const PURCHASES := 6
var t := Fixture.new("whole-game")
var path := ""
var mark := 0
var direct := false
var fresh_route := false
var route_spent := 0
var games_opened := 0

func _initialize() -> void:
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or not Fixture.flag("collection-06") or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	Input.use_accumulated_input = false
	auto_accept_quit = false
	var from := int(Fixture.arg("from","0"))
	var to := int(Fixture.arg("to","11"))
	var order: Array = Journey.Identity.ORDER
	fresh_route = from == 0
	direct = Fixture.flag("economy-direct")
	if direct:
		if from != 0 or to != order.size():
			quit(2)
			return
		t.case_name = "whole-game-direct"
	var good := _stage(from) if from else true
	good = good and await _title(from > 0)
	for place in range(from,to+1):
		if not good:
			break
		if fresh_route and place < order.size():
			var j: Journey = current_scene.journey
			if not _route_sp(j,"enter "+j.title(order[place]),place):
				good = false
				break
		mark = Time.get_ticks_msec()
		if place == order.size():
			good = await _finale()
		elif order[place] < 2:
			good = await _hotel(order[place])
		else:
			good = await _hall(order[place],place)
		print("TIME place %d: %.1f s" % [place,(Time.get_ticks_msec()-mark)/1000.0])
	if good and fresh_route and to == order.size():
		t.check(games_opened == (0 if direct else 18),"%d arcade visits completed" % games_opened)
	t.check(good,"the route from %d to %d can be played through" % [from,to])
	if current_scene:
		current_scene.free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

# Count awards from the itinerary, independently of the game's receipts.
# Two hotel clears, then three quarters and a clear per hall (including Works).
# After Hours gives the one unavoidable set. Aurora and victory pay once each.
func _route_sp(j: Journey, where: String, floors: int, works := false, won := false) -> bool:
	if not t.check(j != null and j.collection and not j.race_gold and j.valley_swept == 0 and j.valley_cleared == works
			and j.boss_defeated == won and j.kit.items.has_all(["skate","remote"]) == (floors >= 2),
			where+": Collection progress, After Hours set and zero Works pickups"):
		return false
	for room in Journey.Identity.ORDER:
		var data: Dictionary = j.rooms.get(str(room),{})
		if Journey.Activities.bits(room,data) or data.get("lost_key",false) or j.kit.items.has(Journey.Identity.guest_key(room)):
			return t.check(false,"%s: unexpected game or guest key in room %d" % [where,room])
	var clears := floors + int(works)
	var quarters := 3 * maxi(0,clears-2)
	var bonus := Training.FINALE_BONUS if floors == Journey.Identity.ORDER.size() else 0
	var victory := Training.CLEAR if won else 0
	var stages := (clears + quarters) * Training.CLEAR + bonus + victory
	var sets := Training.SET_BONUS if floors >= 2 else 0
	var gross := Training.START + stages + sets
	var r := j.skill_rewards()
	var points := j.skill_points()
	var detail := "DIRECT " if direct else "STANDARD "
	detail += "%s: start=%d stages=%d (%d clears, %d quarters, Aurora +%d, victory +%d)" % [
			where,r.start,r.stages,clears,quarters,bonus,victory]
	detail += " sets=%d games=%d legacy=%d gross=%d spent=%d available=%d" % [
			r.sets,r.games,r.legacy,r.earned,r.spent,points]
	if not t.check(r.start == Training.START and r.stages == stages and r.sets == sets
			and r.games == 0 and r.legacy == 0 and r.earned == gross and r.spent == route_spent
			and points == gross-route_spent and points >= 0,detail):
		print("Expected gross=%d spent=%d stages=%d sets=%d" % [gross,route_spent,stages,sets])
		return false
	var belt := j.kit.belt
	var actives := belt.equipped_ids()
	var passives := belt.boss_passives()
	if not t.check(Training.Ring.valid(belt.training) and Training.Ring.valid_slots(actives,belt.training,false)
			and Training.Ring.valid_slots(passives,belt.training,true),"%s: valid build %s" % [where,belt.training]):
		return false
	return floors < Journey.Identity.ORDER.size() or t.check(
			belt.training == {"find":1,"annihilator":3,"typhoon_drones":3,"shock":1}
			and actives == PAIR+[""] and passives == ["shock",""],
			where+": Find, two equipped level-three neighbours and free Shockwave")

func _replay_awards(j: Journey, cash: int) -> bool:
	var awards := []
	j.skill_points_earned.connect(func(_reason,amount,_balance): awards.append(amount))
	# Re-submit the actual saved results after reopening, then rebuild rewards.
	if not t.check(j.kit.items.has(Journey.CROWN) and j.proprietor.has("win")
			and j.record_valley_cleared(j.fight_paper) and not j.record_proprietor_victory(j.proprietor.win),
			"cold replay keeps the Crown and rejects a second first win"):
		return false
	j.refresh_skill_points()
	return t.check(awards.is_empty() and j.kit.cash == cash,"cold replay grants no further awards or cash") \
			and _route_sp(j,"cold replay",Journey.WORKS,true,true)

# --- Shared steps ------------------------------------------------------------

# Train the cheaper neighbour first and earn a passive on the live route.
func _next_training(j: Journey) -> String:
	if not j.kit.level("find"):
		return "find" if j.skill_points() >= Training.Ring.cost("find",0) else ""
	for target in [1,2,3]:
		for id in PAIR:
			if j.kit.level(id) < target:
				return id if j.skill_points() >= Training.Ring.cost(id,target-1) else ""
	return ""

func _stage(from: int) -> bool:
	var base := Fixture.arg("stage-base")
	if base.is_empty():
		return _prepare_stage(from,path)
	return t.check(StageSlots.prepare(path,from,base,_prepare_stage),"private copy of stage %d" % from)

func _prepare_stage(from: int, folder: String) -> bool:
	var order: Array = Journey.Identity.ORDER
	DirAccess.make_dir_recursive_absolute(folder)
	var j := Facts.open(folder)
	if not t.check(j != null and j.begin(),"a save for a later start"):
		return false
	for place in mini(from,order.size()):
		j.kit.cash += int(200*pow(4.0,place))
		for i in 2:
			for id in FIRST+["tips","empty"]:
				j.buy(id)
		var skill := _next_training(j)
		while skill:
			if not t.check(j.train_skill(skill),"stage "+skill+" with earned SP"):
				return false
			skill = _next_training(j)
		if not t.check(Facts.clean(j,order[place],1.0),"room %d is clean in that save" % order[place]):
			return false
		j.kit.unload()
		if place+1 < order.size() and not t.check(j.travel(order[place+1]),"that save goes on to place %d" % (place+1)):
			return false
	# The synchronous checkpoint joins pending autosaves and verifies its write.
	return t.check(j.checkpoint() and not j.autosaving() and j.records.generation >= 2
			and j.records.current(),"that save is written")

func _frames(count: int) -> void:
	for i in count:
		await process_frame

func _until(done: Callable, seconds: float) -> bool:
	for i in int(seconds*60):
		if done.call():
			return true
		await physics_frame
	return done.call()

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _tap(code: Key) -> void:
	_key(code,true)
	await _frames(2)
	_key(code,false)
	await _frames(2)

func _mouse(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	if down:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _press(panel: Node, id: String) -> bool:
	var button: Button = panel.find_child(id,true,false) if panel else null
	if not t.check(button != null and button.is_visible_in_tree() and not button.disabled,"button "+id+" can be pressed"):
		return false
	button.pressed.emit()
	await _frames(3)
	return true

func _scene(file: String) -> bool:
	for i in 600:
		if current_scene and current_scene.scene_file_path == file and current_scene.is_node_ready():
			await _frames(3)
			return true
		await process_frame
	return t.check(false,"arrive in "+file.get_file())

func _title(saved: bool) -> bool:
	change_scene_to_file(HOTEL)
	return await _scene(HOTEL) and await _press(current_scene.ui,"ResumeButton" if saved else "StartButton")

## Pause, main menu, resume. Everything the player owns must come back.
func _restart(where: String) -> bool:
	var before := Facts.of(current_scene.journey)
	before.passives = current_scene.journey.kit.belt.boss_passives()
	before.points = current_scene.journey.skill_points()
	before.left[before.room] = float(current_scene.field.live_count if before.room >= 2 else current_scene.ledger.fields[before.room].left)
	await _tap(KEY_ESCAPE)
	if not await _press(current_scene.pages.menus,"TitleButton") or not await _scene(HOTEL):
		return false
	# A new start of the program: only what is on disk may help.
	change_scene_to_file(HOTEL)
	await _frames(2)
	if not await _scene(HOTEL) or not await _press(current_scene.ui,"ResumeButton"):
		return false
	if before.room >= 2 and not await _scene(VENUE):
		return false
	var after := Facts.of(current_scene.journey)
	after.passives = current_scene.journey.kit.belt.boss_passives()
	after.points = current_scene.journey.skill_points()
	var lost := []
	for key in before:
		if before[key] != after[key]:
			lost.append("%s was %s, now %s" % [key,before[key],after[key]])
	return t.check(lost.is_empty(),"%s: quit and resume loses nothing %s" % [where,"; ".join(lost)])

## Every piece is on the floor, in the air or counted. Never twice.
func _count_pieces(where: String) -> bool:
	var j: Journey = current_scene.journey
	var swept := 0
	for clock in j.clocks:
		swept += clock.removed
	return t.check(j.milestone.lifetime == swept,"%s: every piece counted once (%d, %d)" % [where,swept,j.milestone.lifetime])

# Per walk, across scene reloads. Hotel and hall rows have different hosts.
var _synchronous_upgrades := {}

func _buy_equipment(j: Journey, where: String, id: String, button: Button) -> bool:
	var shop = current_scene.pages.shop
	var k := j.kit
	var cash := k.cash
	var points := j.skill_points()
	var generation := j.records.generation
	var level := k.level(id)
	var step := k.step_index(id)
	var index := k.part_index(id)
	var parts := k.part_count(id)
	var service := id=="motor" and level<Journey.Kit.SERVICE_MOTOR and k.service_ready(j.hotel_clean())
	var price := -k.service_refund() if service else k.price(id)
	var shown := (button.get_node("Price") as Label).text
	var quote: String = "Free" if service else shop.P.money(price)
	button.pressed.emit()
	# Both hosts normally save and refresh during the press. Wait on the first
	# of each kind, final tiers and all motors (the refund can defer focus).
	var part := "buy" if not level else "upgrade"
	if parts > 1:
		part = "%d/%d" % [index+1,parts]
	var key := "%s/%s/%s" % [current_scene.scene_file_path,id,part]
	var synchronous := j.records.generation > generation and button.has_focus()
	if not synchronous or key not in _synchronous_upgrades or id=="motor" or k.level(id)==k.max_level(id):
		await _frames(2)
	var advanced := k.level(id)==Journey.Kit.SERVICE_MOTOR if service else k.step_index(id)==step+1
	var focus: Button = shop._rows[shop._picked] if service or id=="vacuum" else button
	var ok := t.check(k.cash == cash-price and k.cash >= 0 and shown == quote and j.skill_points() == points
			and advanced and (not service or k.serviced) and j.records.generation > generation and focus.has_focus(),
			"%s: %s costs its price" % [where,id])
	if ok and synchronous:
		_synchronous_upgrades[key] = true
	return ok

## Buy at the open counter like a player: only buttons that can be pressed.
func _shop(where: String) -> bool:
	var g = current_scene
	var j: Journey = g.journey
	await _tap(KEY_B)
	if not t.check(g.pages.mode == "shop","%s: B opens the shop" % where):
		return false
	var bought := 0
	var ids: Array = FIRST.duplicate()
	for id in Journey.Kit.Trial.EQUIPMENT:
		if id not in ids:
			ids.append(id)
	for id in ids:
		if bought == PURCHASES:
			break
		var button: Button = g.pages.shop.find_child("Buy_"+id,true,false)
		if button == null or button.disabled or not j.kit.affordable(id):
			continue
		if not button.is_visible_in_tree():
			for tab: Button in g.pages.shop.find_children("*Tab","Button",true,false):
				if button.is_visible_in_tree():
					break
				tab.pressed.emit()
				await _frames(2)
		if button.disabled or not button.is_visible_in_tree():
			continue
		if not await _buy_equipment(j,where,id,button):
			return false
		bought += 1
	var skill := _next_training(j)
	if skill and not await _press(g.pages.shop,"SkillTreeTab"):
		return false
	while skill:
		var tree = g.pages.shop._tree
		tree.select(skill,true)
		var level := j.kit.level(skill)
		var cost := Training.Ring.cost(skill,level)
		var points := j.skill_points()
		var cash := j.kit.cash
		var train: Button = tree.train_button
		if not t.check(train.is_visible_in_tree() and not train.disabled and tree.selected == skill
				and tree.node(skill).cost == cost and train.text.get_slice("|",1).strip_edges() == "%d SP" % cost,
				"%s: %s costs %d SP, button reads '%s'" % [where,skill,cost,train.text]):
			return false
		train.pressed.emit()
		await _frames(2)
		if not t.check(j.kit.level(skill)==level+1 and j.skill_points()==points-cost and j.kit.cash==cash,
				"%s: %s spends only the displayed SP" % [where,skill]):
			return false
		route_spent += cost
		skill = _next_training(j)
	if j.kit.level("typhoon_drones") == 3:
		if not t.check(j.kit.level("shock")==1 and "shock" in j.kit.belt.boss_passives(),
				where+": both level-three neighbours add Shockwave to the fight kit"):
			return false
	if g.pages.shop._tree_open:
		await _tap(KEY_ESCAPE)
		if not t.check(g.pages.mode=="shop" and not g.pages.shop._tree_open,where+": Escape returns to equipment"):
			return false
	await _tap(KEY_ESCAPE)
	return t.check(await _until(func() -> bool: return g.pages.mode != "shop",4),"%s: the shop closes" % where)

# --- Lobby and After Hours ---------------------------------------------------

func _stand(at: Vector2, look: Vector3) -> void:
	var g = current_scene
	g.ledger.position = Vector3(at.x,0,at.y)
	g.update_pose()
	var d: Vector3 = look-g.camera.global_position
	g.ledger.yaw = atan2(-d.x,-d.z)
	g.ledger.pitch = atan2(d.y,Vector2(d.x,d.z).length())
	g.update_pose()
	await _frames(2)

func _hotel_sell(where: String) -> bool:
	var g = current_scene
	var j: Journey = g.journey
	var station: Vector2 = g.venue.station()
	await _stand(station+Vector2(0,1.2),Vector3(station.x,1,station.y))
	var due := j.kit.pending()
	var cash := j.kit.cash
	# A find may still show its card: the first E then closes that card.
	for i in 3:
		await _tap(KEY_E)
		if j.unloading() or j.kit.count == 0:
			break
		await _dismiss_find()
	if not await _until(func() -> bool: return j.kit.count == 0,8):
		return t.check(false,"%s: the bag empties at the station (mode %s, notice '%s', near %s, timer %.1f, bag %d, door %s, page %s)" % [where,g.mode,g.notice,g.near_station(),g.ledger.unload_elapsed,j.kit.count,g.near_door(),g.pages.mode])
	return t.check(j.kit.cash == cash+due and due > 0,"%s: a sale pays what the bag was worth (%d)" % [where,due])

func _dismiss_find() -> void:
	var g = current_scene
	for i in 240:
		if g.mode == "play" and g.finds.pending.is_empty():
			return
		if i % 30 == 0:
			await _tap(KEY_E)
		await process_frame

func _hotel_sweep(ids: PackedInt32Array) -> void:
	var g = current_scene
	var gate: bool = g.ledger.gate_open()
	g.ledger._commit_pickup(ids)
	g.journey.commit_main_pickup()
	g._after_plugin_pickup_hotel(g.ledger.fields[g.ledger.room],gate)
	g.dirty = true

func _alive(limit: int, only := PackedInt32Array()) -> PackedInt32Array:
	var field = current_scene.ledger.fields[current_scene.ledger.room]
	var ids := PackedInt32Array()
	for id in (only if not only.is_empty() else PackedInt32Array(range(field.points.size()))):
		if ids.size() >= limit:
			break
		if field.alive[id]:
			ids.append(id)
	return ids

func _hotel_door(room: int, open: bool) -> bool:
	var g = current_scene
	var door = g.venue.doors.forward
	await _stand(door.approach(),door.global_position+Vector3.UP*1.6)
	await _tap(KEY_E)
	if not open:
		return t.check(g.mode == "play","room %d: the door stays shut while paper is left" % room)
	if not t.check(g.mode == "door" and g.pages.mode == "door","room %d: E opens the door" % room):
		return false
	if not await _press(g.pages.menus,"TravelButton"):
		return false
	if room == 1:
		return await _scene(VENUE)
	return t.check(g.journey.current == room+1 and g.mode == "play","room %d leads on" % room)

func _hotel(room: int) -> bool:
	var g = current_scene
	var where := "room %d" % room
	if not t.check(g.journey.current == room and g.mode == "play",where+" starts in play"):
		return false
	if not await _hotel_door(room,false):
		return false
	# A few real pulls with the button held.
	var field = g.ledger.fields[room]
	var first := field.points[_alive(1)[0]] as Vector2
	var before: int = field.left
	await _stand(first+Vector2(0,1.3),Vector3(first.x,0.05,first.y))
	_mouse(true)
	await _until(func() -> bool: return g.ledger.fields[room].left < before,6)
	_mouse(false)
	if not t.check(field.left < before,where+": holding the button picks paper up"):
		return false
	var restarted := false
	for trip in 90:
		g = current_scene
		field = g.ledger.fields[room]
		if room == 1 and not g.ledger.remote:
			_hotel_sweep(_alive(g.ledger.capacity()-g.ledger.bag,PackedInt32Array(range(field.remote_begin,field.relic_begin))))
		elif room == 1 and not g.ledger.fan and field.lane_obstructions() > 0:
			_hotel_sweep(_alive(g.ledger.capacity()-g.ledger.bag,field.lane_ids))
		elif room == 1 and not g.ledger.fan:
			var pile: Vector2 = g.ledger.Field.FAN_PILE
			await _dismiss_find()
			await _stand(pile+Vector2(0,1.8),Vector3(pile.x,0.6,pile.y))
			await _tap(KEY_E)
			if not t.check(await _until(func() -> bool: return current_scene.ledger.fan,20),"the stage fan blows"):
				return false
		else:
			_hotel_sweep(_alive(g.ledger.capacity()-g.ledger.bag))
		await _frames(3)
		await _dismiss_find()
		if g.ledger.bag and not await _hotel_sell(where):
			return false
		if trip % 4 == 1 and not await _shop(where):
			return false
		if not restarted and field.left < field.points.size()/2:
			restarted = true
			if not await _restart(where):
				return false
			g = current_scene
			field = g.ledger.fields[room]
		if field.left == 0:
			break
	if not t.check(field.left == 0,where+" can be cleaned (%d left)" % field.left):
		return false
	return _count_pieces(where) and await _hotel_door(room,true)

# --- The nine halls ----------------------------------------------------------

func _look(at: Vector2, look: Vector3) -> void:
	var g = current_scene
	g.eye.position = Vector3(at.x,g.eye.position.y,at.y)
	g.eye.look_at(look)
	await _frames(1)

func _take(count: int) -> void:
	var g = current_scene
	count = mini(count,g.tour.capacity()-g.tour.bin)
	var n: int = g.field.gather(g.eye.position,count)
	if n and t.check(g.tour.collect(n),"%d swept pieces fit the bag" % n):
		g.journey.commit_main_pickup()
		g.dirty = true
		g.view.apply_pull(false,false,true)
		g.link.refresh()
		g._after_skill_pickup()

func _hall_door(room: int, open: bool) -> bool:
	var g = current_scene
	var door = g.doors.forward
	await _look(door.approach(),door.global_position+Vector3.UP*1.5)
	await _until(func() -> bool: return g.playing,2)
	await _tap(KEY_E)
	if not open:
		return t.check(current_scene == g and g.playing,"room %d: the door stays shut while paper is left" % room)
	if room == Journey.Identity.FINAL:
		return await _scene(WORKS)
	if not t.check(g.pages.mode == "door","room %d: E opens the door" % room):
		return false
	var next: int = g.pages.target
	return await _press(g.pages.menus,"TravelButton") and await _scene(VENUE) \
			and t.check(current_scene.journey.current == next,"room %d leads on" % room)

func _hall_sell(where: String) -> bool:
	var g = current_scene
	var j: Journey = g.journey
	var at: Vector2 = g.Station.CENTER
	await _look(at+Vector2(0,1.9),Vector3(at.x,1.0,at.y))
	var due := j.kit.pending()
	var cash := j.kit.cash
	var tips := _tips(g)
	if due == 0:
		return true
	await _tap(KEY_E)
	if not await _until(func() -> bool: return j.kit.count == 0 and not j.unloading(),6):
		return t.check(false,where+": the bag empties at the station")
	return t.check(j.kit.cash == cash+due+_tips(g)-tips,"%s: a sale pays what the bag was worth (%d)" % [where,due])

## The Neon Arena's encores tip for every cleared section, also beside a sale.
func _tips(g: Node) -> int:
	return g.deliveries.show_node.tips if g.deliveries and "tips" in g.deliveries.show_node else 0

## Sweep until this much is left on the floor. One real sale, then short ones.
func _sweep_to(floor_left: int, where: String) -> bool:
	var g = current_scene
	for i in 4000:
		var over: int = g.field.floor_left()-floor_left
		if over <= 0:
			return true
		_take(over)
		if g.tour.bin >= g.tour.capacity():
			g.dirty = false
			var due: int = g.journey.kit.pending()
			var cash: int = g.journey.kit.cash
			g.tour.unload()
			g.dirty = true
			if g.journey.kit.cash != cash+due:
				return t.check(false,where+": a sale pays what the bag was worth")
	return t.check(false,where+": the floor can be swept")

func _portraits() -> bool:
	var g = current_scene
	for id in 3:
		var at: Vector2 = g.hunt.sites[id]
		await _look(at+Vector2(0,1.0),Vector3(at.x,0.02,at.y))
		g.hunt.sync()
		await _tap(KEY_E)
		if not t.check(g.hunt.found & (1 << id),"portrait %d can be picked up" % id):
			return false
	for id in 3:
		var seat: Vector3 = g.hunt._seats[id].origin
		await _look(Vector2(17.2,seat.z),Vector3(19.1,0.9,seat.z))
		await _tap(KEY_E)
	return t.check(g.hunt.placed == 7,"all three portraits hang")

func _deliveries(where: String) -> bool:
	var g = current_scene
	while g.deliveries and (g.deliveries.active() or g.field.released < g.field.waves):
		# A large bag can trigger the first tide on the way to the sale.
		# released already includes that wave while its gate is still shut.
		var wave: int = g.deliveries.wave if g.deliveries.active() else g.field.released
		if not g.deliveries.active():
			if g.field.recipe.trigger(wave) < 0.0 and not await _clam(where):
				return false
			if not await _sweep_to(int(g.field.total*g.field.recipe.trigger(wave)),where):
				return false
			# The arena's second encore waits for the first light and its pot.
			if not g.deliveries.show_node.ready_for(wave) and not await _sweep_to(0,where):
				return false
		await _look(Vector2(0,7.5),Vector3(0,1.5,0))
		var live: int = g.field.live_count
		if not t.check(await _until(func() -> bool: return g.deliveries.wave == wave,12),"%s: delivery %d starts by itself" % [where,wave+1]):
			return false
		# Nobody here looks at the trains or opens their doors by hand.
		if "attended" in g.deliveries.show_node:
			g.deliveries.show_node.attended = false
		if wave == 0:
			# The show clock can outlast the landing, and later loads also count as held.
			if not t.check(await _until(func() -> bool: return g.deliveries.clock > 0.5 and g.field._landing_at > 0,30),
					where+": the first delivery starts landing"):
				return false
			var in_air := 0
			for n: int in g.field._held[wave]:
				in_air += n
			if not t.check(g.deliveries.wave == wave and g.field.released == wave+1
					and g.field.landing() and in_air > 0,
					"%s: the first delivery is partway down before quitting (%d in the air)" % [where,in_air]):
				return false
			var floor_at_quit: int = g.field.floor_left()
			if not await _restart(where+" during a delivery"):
				return false
			g = current_scene
			if not t.check(g.field.live_count == live and g.field.released == 1
					and not g.field.landing() and g.field.floor_left() == floor_at_quit+in_air,
					where+": paper in the air is not lost by quitting"):
				return false
		elif not t.check(await _until(func() -> bool: return not g.deliveries.active(),30+g.deliveries.show_node.seconds(wave)),"%s: delivery %d ends" % [where,wave+1]):
			return false
		if not t.check(g.field.live_count == live and g.field.floor_left() > int(g.field.total*g.field.recipe.trigger(wave)),
				"%s: delivery %d adds paper to the floor, none is lost" % [where,wave+1]):
			return false
	return true

## The second tide waits until the visitor has opened the clam out in the sea.
func _clam(where: String) -> bool:
	var g = current_scene
	var sea = g.tidal_crossing
	if not t.check(await _until(func() -> bool: return sea.openness == 1.0,8),where+": the sea gate opens"):
		return false
	var at: Vector2 = sea._world(Vector2(0,-5.7))
	await _look(at,sea.to_global(sea._lid.position))
	await _tap(KEY_E)
	if not t.check(await _until(func() -> bool: return g.finds.current != null,5),where+": the clam offers its pearls"):
		return false
	await _until(func() -> bool: return false,0.5)
	var points: int = g.journey.skill_points()
	await _tap(KEY_ENTER)
	if not t.check(await _until(func() -> bool: return sea.taken and g.playing,3),where+": a pearl can be chosen"):
		return false
	if not t.check(g.journey.skill_points() == points,where+": the required clam choice adds no SP"):
		return false
	await _look(Vector2(0,7.5),Vector3(0,1.5,0))
	return true

# E checkpoints the hall before opening a game. A temporary win mask would
# already be on disk by the time E returns. Override only the cabinet lock.
class CabinetVisit extends "res://game/scale/activities/venue_arcade.gd":
	var allowed := -1

	func _locked(site: int) -> bool:
		return site != allowed and super._locked(site)

func _arcade_facts(j: Journey) -> Dictionary:
	var facts := Facts.of(j)
	facts.rewards = j.skill_rewards()
	facts.points = j.skill_points()
	facts.gold = j.race_gold
	return facts

func _games(room: int) -> bool:
	if room not in Journey.Activities.DIRECT and not Journey.Activities.PARTS.has(room):
		return true
	var g = current_scene
	var original = g.arcade
	if not t.check(original != null and original._mapped() and g._checkpoint(),
			"room %d: three games on a saved floor" % room):
		return false
	var before := _arcade_facts(g.journey)
	for site in 3:
		await _until(func() -> bool: return g.playing,2)
		await _look(original._floor.landmarks["site_%d" % site],original._floor.targets[site])
		var visit: CabinetVisit
		if site > 0 and room in [Journey.Activities.EMBER,Journey.Activities.EXPRESS]:
			await _tap(KEY_E)
			if not t.check(g.playing and not original.active() and original._locked(site),
					"room %d: game %d waits for earlier wins" % [room,site+1]):
				return false
			visit = CabinetVisit.new()
			g.room.add_child(visit)
			visit.setup(g,room,g.tour.saved_field)
			visit.allowed = site
			g.arcade = visit
		var good := await _visit_game(room,site)
		if visit:
			g.arcade = original
			visit.free()
		if not good or not t.check(_arcade_facts(g.journey) == before,
				"room %d: game %d leaves progress, cash and SP intact" % [room,site+1]):
			return false
	var disk := Facts.open(path)
	return t.check(disk != null and disk.records.generation == g.journey.records.generation
			and _arcade_facts(disk) == before,
			"room %d: the arcade checkpoints preserve progress, cash and SP on disk" % room)

func _visit_game(room: int, site: int) -> bool:
	var g = current_scene
	var generation: int = g.journey.records.generation
	await _tap(KEY_E)
	if not t.check(g.arcade.active() and g.arcade._site == site and g.arcade._attempt != null
			and g.journey.records.generation > generation,"room %d: game %d opens with E" % [room,site+1]):
		return false
	for code: Key in [KEY_W,KEY_SPACE,KEY_D]:
		_key(code,true)
		for i in 12:
			await physics_frame
		_key(code,false)
	if g.arcade.active():
		await _tap(KEY_ESCAPE)
	if not t.check(not g.arcade.active() and not g.arcade._won and not g.arcade._mask,
			"room %d: Escape leaves game %d without a win" % [room,site+1]):
		return false
	await _until(func() -> bool: return g.playing,2)
	if not t.check(g.playing and g.eye.current,"room %d: play goes on after game %d" % [room,site+1]):
		return false
	games_opened += 1
	return true

func _hall(room: int, _place: int) -> bool:
	var g = current_scene
	var where := "room %d" % room
	var total: int = Journey.TOTALS[room]
	if not t.check(g.journey.current == room and g.field.total == total,where+" is the right hall with its full total"):
		return false
	await _until(func() -> bool: return g.playing,3)
	if not await _hall_door(room,false):
		return false
	# Real pulls first, then most of the floor at once.
	var paper: Vector3 = g.field.nearest(Vector3(0,1.6,4))
	await _look(Vector2(paper.x,paper.z+1.5),paper)
	var before: int = g.field.live_count
	_mouse(true)
	await _until(func() -> bool: return g.field.live_count < before,3)
	await _until(func() -> bool: return false,0.5)
	_mouse(false)
	if not t.check(g.field.live_count < before,where+": holding the button picks paper up"):
		return false
	_take(g.tour.capacity())
	if not await _hall_sell(where) or not await _shop(where):
		return false
	if not await _sweep_to(total/2,where):
		return false
	if g.field.waves == 0 and not await _restart(where):
		return false
	if not await _hall_sell(where) or not await _shop(where) or not await _deliveries(where):
		return false
	g = current_scene
	if not await _sweep_to(int(total*0.009),where) or not await _hall_sell(where):
		return false
	# The last one percent comes to the held vacuum.
	await _look(Vector2(0,7.5),Vector3(0,1.5,0))
	_mouse(true)
	await _until(func() -> bool: return g.field.live_count == 0 or g.tour.bin >= g.tour.capacity(),20)
	_mouse(false)
	if g.field.live_count:
		if not await _hall_sell(where):
			return false
		await _look(Vector2(0,7.5),Vector3(0,1.5,0))
		_mouse(true)
		await _until(func() -> bool: return g.field.live_count == 0,20)
		_mouse(false)
	if not t.check(g.field.live_count == 0,"%s: the last scraps come in (%d left)" % [where,g.field.live_count]):
		return false
	if g.hunt and not await _portraits():
		return false
	if (not direct and not await _games(room)) or not await _hall_sell(where):
		return false
	return _count_pieces(where) and await _hall_door(room,true)

# --- The Works and the fight -------------------------------------------------

func _finale() -> bool:
	if current_scene.scene_file_path == VENUE and not await _hall_door(Journey.Identity.FINAL,true):
		return false
	var host = current_scene
	var valley: int = host._active.get_instance_id()
	await _frames(30)
	if fresh_route:
		if not _route_sp(host._campaign_journey,"Works before detonation",Journey.WORKS) \
				or not t.check(host._active.banks.swept() == 0,"the Works floor is untouched"):
			return false
	host._active.trigger_test_detonate_all()
	if not t.check(await _until(func() -> bool: return host._active != null and host._active.get_instance_id() != valley,40),"the Works end and the Proprietor appears"):
		return false
	var boss = host._active
	await _frames(10)
	if fresh_route:
		var view: Dictionary = boss._hud_view()
		if not _route_sp(host._campaign_journey,"after detonation",Journey.WORKS,true) \
				or not t.check(view.ultra_list == PAIR and view.passives == ["shock"]
				and view.reserve_ammo == 4*host.Valley.BLAST_PAPER and view.reserve_ammo == host._campaign_journey.fight_paper,
				"both Ultras and Shockwave, %d shots from four blasts" % view.shots_left):
			return false
	boss.skip_intro()
	for phase in 2:
		boss.apply_test_damage_boss(boss.get_state().boss_max_hp*0.6)
		await _until(func() -> bool: return boss.get_state().state == "fight",6)
	if not t.check(await _until(func() -> bool: return boss.get_state().state == "victory",20),"the Proprietor can be beaten"):
		return false
	if fresh_route and not _route_sp(host._campaign_journey,"victory",Journey.WORKS,true,true):
		return false
	var cash: int = host._campaign_journey.kit.cash
	await _until(func() -> bool: return boss.get_state().menu != "",30)
	boss._on_menu_action(&"continue")
	if not await _scene(HOTEL):
		return false
	var j := Facts.open(path)
	if not t.check(j != null and j.boss_defeated and j.valley_cleared,"the save remembers the Works and the victory"):
		return false
	if not t.check(j.kit.cash == cash,"cold reopen retains $%d" % cash):
		return false
	if fresh_route and not _route_sp(j,"cold reopen",Journey.WORKS,true,true):
		return false
	change_scene_to_file(HOTEL)
	await _frames(2)
	return await _scene(HOTEL) and await _press(current_scene.ui,"ResumeButton") \
		and t.check(current_scene.journey.boss_defeated and current_scene.journey.current == 0,"after the fight the game resumes in the Lobby") \
		and (not fresh_route or _replay_awards(current_scene.journey,cash))
