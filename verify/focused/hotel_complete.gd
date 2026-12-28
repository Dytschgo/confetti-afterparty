extends RefCounted
## Fresh, assisted 4819 route. The controller reads live IDs to choose targets.
## Movement, mouse holds, interaction, prices and payouts all run through gameplay.
## Steps for connected_route.gd, which starts the game and crosses the doors.
const Field = preload("res://game/paper_field.gd")
const Ledger = preload("res://game/ledger.gd")
const LobbyShow = preload("res://game/campaign/lobby_show.gd")
const ClubShow = preload("res://game/campaign/club_show.gd")
## The bell cart and the brass tag.
const LOBBY_TIPS := 2*LobbyShow.TIP
const CLUB_TIPS := ClubShow.TIP

static func run_lobby(h) -> bool:
	var ledger: Ledger = h.game.ledger
	var field: Field = ledger.fields[0]
	if not h.expect(ledger.room == 0 and ledger.seed_value == 4819 and field.left == 520 and ledger.cash == 0 \
			and ledger.bag == 0 and ledger.level("vacuum") == 0 and await _ready_for_input(h), "fresh playable lobby"):
		return false
	for upgrade in ["vacuum", "width"]:
		var item: String = Ledger.Supplies.HOTEL.get(upgrade, upgrade)
		var price := ledger.kit.price(item)
		if not h.expect(price > 0 and ledger.kit.level(item) == 0, "first cash quote for " + item):
			return false
		if not await _clean(h, 0, field.points.size(), func(): return ledger.cash + ledger.pending >= price):
			return false
		if not await h.unload():
			return false
		var before := ledger.cash
		if not await h.buy(upgrade):
			return false
		h.paid[item] = before - ledger.cash
		if not h.expect(ledger.kit.level(item) == 1 and h.paid[item] == price, "paid quote for " + item):
			return false
		print("HOTEL bought ", upgrade, " for $", h.paid[item], " with ", field.left, " remaining")
		if h.game.mode == "shop":
			await h.tap(KEY_ESCAPE)
	if not await _clean(h, 0, field.points.size(), func(): return field.left == 0):
		return false
	if not await h.unload():
		return false
	print("HOTEL lobby 520/520, $", ledger.cash)
	return h.expect(ledger.cleared[0] and ledger.gate_open() and h.game.lobby.done[LobbyShow.CART]
			and h.game.lobby.done[LobbyShow.TAG] and h.tips == LOBBY_TIPS, "paid bell cart and brass tag")

static func run_club(h) -> bool:
	var ledger: Ledger = h.game.ledger
	var field: Field = ledger.fields[1]
	if not h.expect(ledger.room == 1 and field.left == 1380 and not ledger.fan and not ledger.remote \
			and not ledger.relic and ledger.cleared[0] and ledger.bag == 0 and await _ready_for_input(h), "fresh playable club"):
		return false
	var start_tips: int = h.tips
	if not await _clean(h, field.relic_begin, field.pile_begin, func(): return ledger.relic):
		return false
	if ledger.kit.collection and not h.expect(not ledger.remote and h.game.journey.skill_points() == 4,
			"the Skate alone does not pay the set"):
		return false
	if not await _clean(h, field.remote_begin, field.relic_begin, func(): return ledger.remote):
		return false
	if not await _clean(h, 0, field.pile_begin, func(): return field.lane_obstructions() == 0, true):
		return false
	if not h.expect(await h.walk(Field.FAN_PILE + Vector2(-0.7, 0.8)), "approach fan"):
		return false
	h.aim(Field.FAN_PILE)
	await h.tap(KEY_E)
	# With the runway behind you the motor runs up first.
	if not h.expect(await h.wait_until(func(): return h.game.fan_time > 0.0, 200) and await h.wait_until(func(): return ledger.fan, 160) \
			and ledger.lane_left() == Field.PILE, "E transferred all 240 fan papers"):
		return false
	if not await _clean(h, field.pile_begin, field.points.size(), func(): return ledger.ending):
		return false
	if not h.expect(ledger.lane_left() == 0 and field.left > 37, "lane clear, loose paper still to collect"):
		return false
	if ledger.kit.collection and not h.expect(h.game.journey.skill_points() == 6 and h.game.journey.skill_rewards().sets == 2,
			"Skate and Remote pay the set before the room is clear"):
		return false
	print("HOTEL fan lane cleared, ", field.left, " loose remaining")
	if not await _gusts(h, field):
		return false
	if not await _clean(h, 0, field.points.size(), func(): return field.left == 0):
		return false
	if not await h.unload():
		return false
	print("HOTEL club 1380/1380, $", ledger.cash)
	return h.expect(ledger.cleared[1] and h.game.club.tiles_done and h.tips - start_tips == CLUB_TIPS, "paid glass tiles")

## Points the fan where the arrow leads, and sweeps what it blows together.
static func _gusts(h, field: Field) -> bool:
	var club = h.game.club
	while club.gust < club.GUSTS and field.left >= club.ROOM_ENOUGH:
		var number: int = club.gust
		var thick: Vector2 = club.thickest()
		if not h.expect(await h.walk(thick + thick.direction_to(Vector2(0, 1)) * 2.2, 0.4) or await h.walk(thick, 0.6), "stand where the paper is thickest"):
			return false
		h.aim(thick)
		await h.ticks(12)
		if not h.expect(club.can_blow(), "gust %d has %d pieces: %s" % [number + 1, club._catch.size(), h.game.context_text()]):
			return false
		var left := field.left
		await h.tap(KEY_E)
		if not h.expect(await h.wait_until(func(): return club.gust == number + 1, 200) and field.left == left, "the gust loses nothing"):
			return false
		print("HOTEL gust ", number + 1, " blew ", club._heap.size(), " together, ", left, " left")
		var heap: PackedInt32Array = club._heap
		if not await _clean(h, 0, field.points.size(), func(): return club._heap_left() <= club.SWEPT_HEAP, false, heap):
			return false
	return true

static func _ready_for_input(h) -> bool:
	var game = h.game
	# The standard walkthrough suppresses discovery cards. The standalone headless
	# route dismisses each real inspection, including those queued for next frame.
	if game.finds.current or not game.finds.pending.is_empty():
		await h.frames(2)
		if game.finds.current:
			await h.tap(KEY_ENTER)
	return await h.wait_until(func(): return not game.finds.current \
		and game.finds.pending.is_empty(), 120) and game.mode == "play"

static func _finds(game) -> int:
	if game.ledger.room == 0:
		return game.lobby.tips() - game.lobby.lent
	return CLUB_TIPS if game.club.tiles_done else 0

static func _clean(h, first: int, end: int, done: Callable, runway := false, only := PackedInt32Array()) -> bool:
	var ledger: Ledger = h.game.ledger
	var field: Field = ledger.fields[ledger.room]
	while not done.call():
		if ledger.bag_full() and not await h.unload():
			return false
		var best := -1
		var nearest := INF
		var here: Vector2 = h.position2()
		for id in (range(first, end) if only.is_empty() else only):
			if not field.alive[id] or (runway and not field.in_lane(field.points[id])):
				continue
			var distance := here.distance_squared_to(field.points[id])
			if distance < nearest:
				best = id
				nearest = distance
		if not h.expect(best >= 0, "missing eligible paper [%d, %d)" % [first, end]):
			return false
		var before := field.left
		var cash := ledger.cash
		var finds := _finds(h.game)
		var demo: int = h.game.lobby.lent if ledger.room == 0 else 0
		if not await _pull(h, field, best):
			return h.expect(false, "blocked ID %d at %s from %s, %d left, mode %s" % [
				best, field.points[best], h.position2(), field.left, h.game.mode])
		# Only a find, a direct sale by the lent vacuum or the final scrap
		# can change cash during a pull. Station sales have their own receipt.
		var direct: int = h.game.lobby.lent - demo if ledger.room == 0 else 0
		var tip := _finds(h.game) - finds
		var bonus := ledger.cash - cash - direct - tip
		if not h.expect(bonus == (0 if field.left else [150, 350][ledger.room]),
				"pickup paid $%d after $%d direct sale and $%d tips, %d left" % [bonus, direct, tip, field.left]):
			return false
		h.direct_sales += direct
		h.tips += tip
		h.clears += bonus
		if ledger.room == 1 and before > 37 and field.left <= 37:
			h.marks.hotel_last_sweep = {"before": before, "after": field.left, "target": best}
			print("HOTEL crossed last 37: ", before, " -> ", field.left, " remaining, no Find")
		if not h.expect(await _ready_for_input(h), "return to play after pickup"):
			return false
	return true

static func _pull(h, field: Field, id: int) -> bool:
	var p := field.points[id]
	var delta: Vector2 = h.position2() - p
	var reach := 3.4 if h.game.ledger.level("vacuum") else 2.4
	var offset := delta.normalized() if not delta.is_zero_approx() else Vector2.DOWN
	var target := Vector3(p.x, 0.016 + field.heights[id], p.y)
	# Try the current stance, a nearer view along the approach, then flank.
	# h.walk takes real, swept WASD detours around the registered solids.
	for turn in [null, 0, 1, -1, -2, 2, 4]:
		if turn == null:
			if delta.length() < 0.32 or delta.length() > reach:
				continue
		else:
			var stand := p + offset.rotated(turn * PI / 4.0) * 1.05
			var bounds := Vector2(8.5, 9.4) if h.game.ledger.room == 0 else Vector2(11.82, 10.18)
			if stand != stand.clamp(-bounds, bounds) or not field.clear_sight(Vector3(stand.x, 1.64, stand.y), target):
				continue
			if not await h.walk(stand, 0.15):
				continue
		if not field.clear_sight(h.game.camera.global_position, target):
			continue
		h.aim(p)
		await h.ticks(2)
		if not h.game.floor_aim().is_finite():
			continue
		var before := field.left
		var at: Vector2 = h.get_viewport().get_visible_rect().size * 0.5
		for tick in ceili(180.0 / Engine.time_scale):
			if field.left < before:
				break
			if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				h.button_event(true, at)
			await h.ticks(1)
		h.button_event(false, at)
		if field.left < before:
			return true
	return false
