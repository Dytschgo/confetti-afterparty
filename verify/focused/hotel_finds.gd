extends SceneTree
## The Lobby's finds and lamps, and the club's tiles, fan and show: each tip is paid once, whatever is saved or
## reopened in between, the first vacuum stays in reach, and every goal is one
## action with its prize.
##   --headless --script res://verify/focused/hotel_finds.gd -- --save-dir=<empty dir>
const Tests = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Show = preload("res://game/campaign/lobby_show.gd")
const Club = preload("res://game/campaign/club_show.gd")
const Access = preload("res://game/campaign/hotel_access.gd")
var t := Tests.new("hotel-finds")
var game
var folder := ""


func _initialize() -> void:
	folder = Tests.arg("save-dir")
	_run.call_deferred()


func _open(name: String, before := Callable()) -> void:
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
		await process_frame
	var profile = load("res://game/campaign.gd").new()
	profile.open(folder.path_join(name), true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819, profile.hotel_path)
	profile.check_hotel(hotel)
	var journey := Journey.new()
	journey.collection = true
	journey.open(profile, hotel)
	journey.begin()
	if before.is_valid():
		before.call(journey)
	set_meta("journey_session", journey)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 6:
		await process_frame


## Takes these pieces the way a skill does, with every payoff of a pickup.
func _take(ids: Array) -> void:
	var gate: bool = game.ledger.gate_open()
	var field = game.ledger.fields[game.ledger.room]
	field.remove(PackedInt32Array(ids), ids.size())
	game._after_plugin_pickup_hotel(field, gate)
	game.checkpoint()


func _goal(where: String) -> String:
	var text: String = game.objective_text()
	text = RegEx.create_from_string("\\s+·\\s*\\d+$").sub(text, "")
	t.check(":" in text and text.length() <= 45, "%s: '%s' is an action and its prize in %d characters" % [where, text, text.length()])
	return text


func _run() -> void:
	await _lobby()
	await _club()
	await _writing()
	t.finish(self)


func _lobby() -> void:
	await _open("fresh")
	var l = game.ledger
	var show = game.lobby
	t.check(l.fields[0].points.size() == 520 and l.cash == 0 and show.tips() == 0 and show.step == 0, "a new Lobby has 520 pieces, no money and its lamps down")
	var both := {}
	for id in Show.FINDS:
		for piece in show._ids[id]:
			both[piece] = true
	t.check(both.size() == 2 * Show.PIECES, "the two finds share no paper")
	var free := true
	for point: Vector2 in l.fields[0].points:
		free = free and not Rect2(Access.BELL_CART - Access.BELL_CART_SIZE / 2, Access.BELL_CART_SIZE).has_point(point)
	t.check(free and Rect2(Access.BELL_CART - Access.BELL_CART_SIZE / 2, Access.BELL_CART_SIZE).get_center() in _centres(), "no paper lies under the bell cart, and it is solid")
	t.check("Pick up" in _goal("first goal") and game._hotel_bearing() == Vector2.ZERO, "the first goal is the first paper, with no arrow elsewhere")
	t.check(game._unsold(), "nothing is sold yet")
	var cart: Array = Array(show._ids[Show.CART])
	_take(cart.slice(0, Show.PIECES - Show.LEAVE - 1))
	t.check(l.cash == 0 and not show.done[Show.CART], "no tip before the ring is clear")
	t.check("bell cart" in _goal("second goal"), "then the bell cart")
	t.check("Bell cart: $27 tip and a vacuum to try" == game._first_tool_help(54), "Supplies says how far the vacuum is: '%s'" % game._first_tool_help(54))
	_take(cart.slice(Show.PIECES - Show.LEAVE - 1, Show.PIECES - Show.LEAVE))
	t.check(l.cash == Show.TIP and show.done[Show.CART], "the bell cart pays $%d" % Show.TIP)
	t.check(game._unsold(), "a tip does not count as the first sale")
	_take(cart)
	t.check(l.cash == Show.TIP, "and pays it once")
	var kit = game.journey.kit
	t.check(kit.trying() and kit.demo == kit.DEMO and l.level("vacuum") == 1 and kit.level("vacuum") == 0 and not show._machine.visible,
			"the cart lends its vacuum, which is not owned")
	t.check("lent vacuum" in _goal("demo goal") and game._hotel_bearing() == Vector2.ZERO, "the demo is the goal, and no arrow points elsewhere")
	game.set_mode("shop")
	t.check(l.level("vacuum") == 0 and not kit.trying(), "Supplies offers the vacuum as not owned")
	game.set_mode("play")
	var spare: Array = Array(range(520)).filter(func(id): return id not in show._ids[Show.CART] and id not in show._ids[Show.TAG])
	var paid := 0
	while kit.trying() and paid < 60:
		var limit: int = l._pickup_limit()
		l._commit_pickup(PackedInt32Array(spare.slice(paid, paid + limit)))
		paid += limit
	t.check(paid == kit.DEMO and l.cash == Show.TIP + kit.DEMO and l.bag == 0 and l.level("vacuum") == 0, "forty pieces, forty dollars, and the hand is back")
	kit.cash = Show.TIP
	t.check("tag" in _goal("after the demo"), "then the brass tag")
	await _open("fresh")
	l = game.ledger
	show = game.lobby
	t.check(l.cash == Show.TIP and show.done[Show.CART] and not show.done[Show.TAG], "reopened: the money and the cart are kept")
	t.check(not game.journey.kit.trying() and not show._machine.visible, "reopened: the demo is over and is not lent twice")
	_take(cart)
	t.check(l.cash == Show.TIP, "reopened: no second tip")
	_take(Array(show._ids[Show.TAG]))
	t.check(l.cash == 2 * Show.TIP and show.done[Show.TAG], "the tag pays the second tip")
	t.check(l.cash + 3 * 18 == l.FIRST_TOOL_COST, "two tips and three hand bags are exactly the vacuum")
	for i in 120:
		show.tick(1.0 / 60.0, game.sound)
	t.check(show._tag.position.distance_to(Show.HOOK) < 0.01, "the tag hangs on its hook")
	t.check("Vac" in _goal("third goal"), "then the vacuum")
	# The bell answers and never pays.
	game.ledger.position = Vector3(-5.87, 0, -7.0)
	game.ledger.yaw = 0.0
	game.ledger.pitch = -0.10
	game.update_pose()
	t.check(game.context_text() == "E  Ring the bell", "the desk bell is offered: '%s'" % game.context_text())
	game.interact()
	for i in 60:
		show.tick(1.0 / 60.0, game.sound)
	t.check(show._swing > 0.0 and l.cash == 2 * Show.TIP, "the cart's bell answers, without money")
	# Lamps follow the paper, forwards only, and are there at once after a load.
	var last := 0
	for share in [0.2, 0.4, 0.6, 0.85, 1.0]:
		var alive := []
		for piece in 520:
			if l.fields[0].alive[piece] and alive.size() < l.fields[0].left - roundi((1.0 - share) * 520):
				alive.append(piece)
		_take(alive)
		t.check(show.step == last + 1, "%d%% clean lights circuit %d" % [share * 100, show.step])
		last = show.step
	await _open("fresh")
	show = game.lobby
	t.check(show.step == 5 and show.level == [1.0, 1.0, 1.0, 1.0, 1.0] and show._torn.visible and show._torn.position.y > 4.0,
			"a finished Lobby opens in full light and the loose letters still hang")
	t.check(game.ledger.cash == 2 * Show.TIP + 150, "with its clear bonus once and nothing more")
	# A save from before the finds, with the cart's corner already swept.
	await _open("older", func(journey) -> void:
		var field = journey.hotel.fields[0]
		var probe := Show.new()
		probe._field = field
		field.remove(probe._nearest(Access.BELL_CART), 14)
		probe.free())
	t.check(game.ledger.cash == 0 and game.lobby.done[Show.CART], "an older save with a clean corner opens, unpaid and without a goal there")
	t.check("tag" in _goal("older save"), "and goes on with the tag")
	# Nobody can run dry: without a single tip the floor holds the price nearly five times.
	t.check(520 - 2 * Show.PIECES >= 4 * game.ledger.FIRST_TOOL_COST, "the rest of the floor alone buys the vacuum")

	# The last pieces of a room come to a held vacuum. Nobody hunts for them.
	await _open("scraps", func(journey) -> void:
		journey.kit.levels.vacuum = 1
		journey.hotel.fields[0].remove(PackedInt32Array(range(515)), 515))
	l = game.ledger
	var bare := Vector2(0, 4)
	for id in range(515, 520):
		if l.fields[0].points[id].distance_to(bare) < 2.0:
			bare = Vector2(0, -4)
	t.check(game._scraps_come() and game.objective_text().begins_with("Last scraps"), "the goal line says how, instead of selling Find")
	game._dry_seconds = 0.1
	t.check(l.fields[0].left == 5 and game._take_loose(bare, Vector3.INF).is_empty(), "a short miss takes nothing")
	for i in 5:
		game._dry_seconds = 0.5
		t.check(game._take_loose(bare, Vector3.INF).size() == 1, "held a little longer, the nearest piece comes: %d left" % l.fields[0].left)
	t.check(l.fields[0].left == 0 and l.bag == 5, "until the floor is clean and all five are in the bag")


## The routine save writes on the side while the sweeping goes on.
func _writing() -> void:
	for exit in ["checkpoint","left"]:
		await _open("writing_"+exit)
		var journey = game.journey
		var field = game.ledger.fields[0]
		var far: Array = Array(range(520)).filter(func(id): return id not in game.lobby._ids[Show.CART] and id not in game.lobby._ids[Show.TAG])
		field.remove(PackedInt32Array(far.slice(0,5)),5)
		game.dirty = true
		game._autosave()
		t.check(journey.autosaving() and not game.dirty,"%s: the routine save runs on the side" % exit)
		if exit == "checkpoint":
			field.remove(PackedInt32Array(far.slice(5,8)),3)
			game.dirty = true
			game._autosave()
			t.check(game.dirty,"pieces taken during a write stay marked for the next one")
			game.checkpoint()
			t.check(not journey.autosaving() and not game.dirty,"a sale or pause waits for the write, then saves everything")
		await _open("writing_"+exit)
		t.check(game.ledger.fields[0].left == (512 if exit == "checkpoint" else 515),"%s: reopened with every piece once (%d left)" % [exit,game.ledger.fields[0].left])


func _centres() -> Array:
	var out := []
	for box: Rect2 in game.venue.furniture:
		out.append(box.get_center())
	return out


func _enter_club(journey) -> void:
	var lobby = journey.hotel.fields[0]
	lobby.remove(PackedInt32Array(range(520)), 520)
	journey.hotel.cleared[0] = true
	journey.kit.cash = 108
	journey.kit.buy("vacuum")
	journey.checkpoint() # counts the Lobby while the player stands in it
	journey.visited = 3
	journey._select(1)


func _seconds(count: float) -> void:
	for i in int(count * 60.0):
		game.club.tick(1.0 / 60.0, game.room_music, game.sound, game.fan_time)


func _club() -> void:
	await _open("club", _enter_club)
	var l = game.ledger
	var field = l.fields[1]
	var show = game.club
	t.check(l.room == 1 and field.points.size() == 1380 and show != null and show.done.count(true) == 0, "the club opens asleep with 1380 pieces")
	var all := 0
	for part in show._ids:
		all += part.size()
	t.check(all == 1380, "its five parts hold every piece once")
	t.check(1.0 / Club.BEAT < 3.0, "one pulse a beat is %.2f a second, under three" % (1.0 / Club.BEAT))
	# The pulse itself, over ten seconds and the show: counted, not promised.
	for busy in [false, true]:
		show.show_left = 10.0 if busy else 0.0
		show._glow.fill(1.0)
		show.done.fill(true)
		var peaks := 0
		var before := 0.0
		var rising := false
		for i in 600:
			show.tick(1.0 / 60.0, null, game.sound, 0.0)
			var lit: float = show._rings[0].get_instance_shader_parameter(&"lit")
			if lit > before + 0.1 and not rising:
				peaks += 1
			rising = lit > before
			before = lit
		t.check(peaks >= 18 and peaks < 30, "speakers pulse %d times in ten seconds" % peaks)
	show.restore()
	t.check("Sweep by the station" in _goal("club start") and game._hotel_bearing() != Vector2.ZERO, "the first goal is the skate pile")
	var cash: int = l.cash
	_take(range(field.relic_begin, field.pile_begin))
	game.finds.pending.clear()
	t.check(l.relic and l.cash == cash and "tiles" in _goal("after the skate"), "then the dance tiles")
	var under := []
	for pane in show._tile_ids:
		under.append_array(Array(pane))
	t.check(under.size() >= 24, "the panes lie under %d pieces" % under.size())
	_take(under.slice(1))
	t.check(l.cash == cash and not show.tiles_done, "seven panes pay nothing yet")
	_take(under)
	t.check(l.cash == cash + Club.TIP and show.tiles_done, "the eighth pays $%d" % Club.TIP)
	_take(under)
	t.check(l.cash == cash + Club.TIP, "once")
	t.check("remote" in _goal("after the tiles"), "then the remote")
	_take(range(field.remote_begin, field.relic_begin))
	game.finds.pending.clear()
	t.check(l.remote and "runway" in _goal("with the remote"), "then the runway")
	show._lane_look = 0.0
	t.check(show.waypoint().is_finite() and field.in_lane(show.waypoint()), "and the arrow leads to paper that lies on it")
	_take(Array(field.lane_ids))
	t.check("Switch on" in _goal("runway clear") and "READY" in game.venue.stage_status.text, "the fan says it is ready")
	var left: int = field.left
	cash = l.cash
	# Leave in the middle of the blast.
	game.start_fan()
	game.fan_time = 1.3
	_seconds(0.5)
	game.checkpoint()
	t.check(not l.fan and field.left == left and not game.dirty, "the blast itself collects nothing, and saves: %s" % game.campaign_error)
	await _open("club")
	l = game.ledger
	field = l.fields[1]
	show = game.club
	t.check(l.room == 1 and not l.fan and game.fan_time == 0.0 and field.left == left and l.cash == cash, "left during the blast: every piece and every dollar is there")
	t.check(show._armed and show.tiles_done and "Switch on" in _goal("reopened"), "and the fan can be started again")
	game.start_fan()
	game.fan_time = 0.0
	game.finish_fan()
	t.check(l.fan and field.left == left and l.lane_left() == 240, "the fan lays 240 pieces on the runway and loses none")
	t.check(not show.aiming(), "nothing to aim while the runway is full")
	t.check("lit runway" in _goal("after the fan") and show._pair_clear.count(true) == 0, "all fourteen pairs of lamps have paper to watch")
	await _open("club")
	l = game.ledger
	field = l.fields[1]
	show = game.club
	t.check(l.fan and field.left == left and l.lane_left() == 240 and show._pair_clear.count(true) == 0, "reopened with the lane laid out")
	_take(range(field.pile_begin, field.points.size()))
	t.check(show._due_notes == 14 and show.done[4], "the lane rings one note a pair and brings the mirror ball back")
	l.ending = true
	game.finds.pending.clear()
	# Thin the room to what a player has left here is not needed: aim at once.
	left = field.left
	for turn in 3:
		game.ledger.position = Vector3(-4.5, 0, 3.0)
		game.ledger.yaw = 0.3
		game.ledger.pitch = -0.4
		game.update_pose()
		show.point_at(game.camera.global_position, -game.camera.global_basis.z, 1.0)
		if not show.can_blow():
			# Follow the arrow, as a player would, and look on past the middle.
			var thick: Vector2 = show.waypoint()
			t.check(thick.is_finite(), "too little paper: an arrow leads to more")
			game.ledger.position = Vector3(thick.x, 0, thick.y + 4.0)
			game.ledger.yaw = 0.0
			game.update_pose()
			show.point_at(game.camera.global_position, -game.camera.global_basis.z, 1.0)
		t.check(("Aim" if turn < 2 else "Last gust") in _goal("gust %d" % (turn + 1)) and show.can_blow(), "gust %d: %d pieces under the lamps, '%s'" % [turn + 1, show._catch.size(), show.prompt()])
		var caught: int = show._catch.size()
		game._blow_floor()
		t.check(game.fan_time > 0.0 and show.gusting and not show.can_blow() and game.context_text() == "", "one gust at a time, with no prompt over it")
		game.checkpoint()
		for i in 130:
			game.paper.animate(1.0 / 60.0)
		t.check(game.paper._arrivals.is_empty() and game.paper.flies.is_empty(), "every scrap has landed")
		game.fan_time = 0.0
		game.finish_fan()
		var stray := 0
		for id in field.points.size():
			if field.alive[id] and not field.access.open_floor(field.points[id]):
				stray += 1
		t.check(field.left == left and stray == 0 and show._heap_left() == caught, "gust %d loses nothing and leaves nothing behind a wall (%d)" % [turn + 1, stray])
		t.check(show.waypoint().is_finite() and "Sweep" in _goal("after gust %d" % (turn + 1)), "and the heap is the next goal")
		if turn < 2:
			_take(Array(show._heap))
			left = field.left
	t.check(not show.aiming(), "three gusts and no more")
	_seconds(3.0)
	t.check(show.show_left == 0.0, "the closing show waits for the last scrap")
	_take(range(field.points.size()))
	t.check(field.left == 0 and show.done.count(false) == 0 and show.show_left == Club.SHOW_SECONDS, "the last part starts the show")
	t.check(l.cash == cash + 350, "only the clear bonus is added")
	_seconds(9.0)
	t.check(show.show_left == 0.0 and show._due_notes == 0, "the show ends by itself")
	await _open("club")
	t.check(game.club.show_left == 0.0 and game.club.done.count(false) == 0 and game.ledger.cash == cash + 350, "a finished club opens awake, without a second show or tip")
