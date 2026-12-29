extends "res://verify/focused/deliveries_live.gd"
## The Neon Arena's encores and game prizes: every scrap of an encore belongs
## to one lit section, a clean section fills the pot once (twice as much in time), a
## loaded save lights what is left, and prizes only sweep what the bag holds.
const Recipe = preload("res://game/scale/deliveries/neon_recipe.gd")

func _run() -> void:
	t = Fixture.new("neon-encore")
	_figures()
	var path := t.work_dir("encore")
	var hall := _hall(path,5,false)
	if hall:
		_encores(hall)
		hall.free()
	hall = _hall(t.work_dir("prizes"),5,false)
	if hall:
		_prizes(hall)
		_solo_boundary(hall)
		_solo_shop(hall)
		hall.free()
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

func _figures() -> void:
	var field := Journey.Field.new()
	field.setup_hall(3,0,{},true,true)
	var recipe := Recipe.new()
	for wave in 2:
		var held: Array[int] = []
		held.resize(Recipe.FIGURES[wave].size())
		held.fill(0)
		var early := 0
		for c in field.cell_count:
			var n: int = field.first[c+1]-field.first[c]
			var p: Vector2 = field.centers[c]
			if n == 0 or recipe.share(wave,p) <= 0.0:
				continue
			var i := Recipe.section(wave,p)
			held[i] += int(n*recipe.share(wave,p))
			var at := recipe.front(wave,p)*Recipe.length(wave)-Recipe.start(wave,i)
			early += int(at < -0.01 or at > Recipe.LANDS*Recipe.BEAT+0.01)
		t.check(held.min() > 60000,"encore %d: every section holds a real pile (least %d)" % [wave+1,held.min()])
		t.check(early == 0,"encore %d: paper lands only while its section is lit" % (wave+1))
		for i in held.size():
			t.check(Recipe.outline(wave,i).size() > 2,"encore %d section %d has an outline" % [wave+1,i])

func _run_clock(hall: Hall, until: float) -> void:
	var show = hall.deliveries.show_node
	while hall.deliveries.active() and show._clock < until:
		hall.deliveries.tick(0.05)

func _clean(hall: Hall, part) -> void:
	var f = hall.field
	for c: int in part.cells:
		f.live_count -= f.remaining[c]
		hall.tour.removed += f.remaining[c]
		f.remaining[c] = 0

func _look(hall: Hall) -> void:
	for i in 40:
		hall.deliveries.show_node._watch(0.1)

# Original forward scan, rebuilding the floor points for every eligible section.
func _reference_waypoint(show, here: Vector2, newest: bool) -> Vector2:
	if show.parts.is_empty():
		return Vector2.INF
	if show._clock < 0.0 and newest:
		return show.STAGE
	var best := Vector2.INF
	for i in show.parts.size():
		var part = show.parts[i]
		if part.done or part.fired == 0 and not part.landed:
			continue
		var path := Recipe.outline(show.figure,i)
		var near := Vector2.INF
		for p in path:
			if p.distance_squared_to(here) < near.distance_squared_to(here):
				near = p
		if Recipe.FIGURES[show.figure][i][0] not in [Recipe.Kind.RING,Recipe.Kind.HALF] and Geometry2D.is_point_in_polygon(here,path):
			near = here
		if newest or near.distance_squared_to(here) < best.distance_squared_to(here):
			best = near
	return best if best.is_finite() and best.distance_to(here) > 3.0 else Vector2.INF

func _arrows(hall: Hall, show, phase: String) -> void:
	var before := hall.eye.global_position
	var misses := []
	# Include the tour's view, both wings, a tie behind the stage and the 3 m cutoff.
	for here: Vector2 in [Vector2(0,7.5),Recipe.CENTRE,Vector2(0,-6.2),Vector2(-18,-0.5),
			Vector2(20.2,2),Vector2(0,-20),Vector2(0.4,-19.2),Vector2(0.4,-19.201)]:
		hall.eye.global_position = Vector3(here.x,before.y,here.y)
		var expected := _reference_waypoint(show,here,hall.deliveries.active())
		var actual: Vector2 = show.waypoint()
		if actual != expected:
			misses.append([here,expected,actual])
	hall.eye.global_position = before
	t.check(misses.is_empty(),"%s: exact arrows at each position (here, expected, actual) %s" % [phase,misses])

func _encores(hall: Hall) -> void:
	var show = hall.deliveries.show_node
	_arrows(hall,show,"before the first encore")
	hall.deliveries.tick(0.05)
	t.check(show.parts.size() == Recipe.FIGURES[0].size(),"the first encore lights its sections")
	t.check(show.warning(0) >= 3.0 and show.warning(0) <= show.seconds(0),"the call gives three seconds of warning")
	# The first encore explains itself: who calls, what comes, what it pays.
	var sign = hall.arena_show
	t.check("crowd" in show.line(0) and "clean" in show.line(0),"the crowd says what it wants to see: "+show.line(0))
	t.check(sign.banner.text == "ENCORE!" and "CROWD" in sign.under.text and not show.tip_pot.visible,"first the crowd calls")
	t.check("confetti" in show.goal() and show.waypoint() == show.STAGE,"the goal names what comes and the arrow points there: "+show.goal())
	_run_clock(hall,-4.0)
	t.check(show.tip_pot.visible and show.tip_pot._sum.text == "$0" and "TIP POT" in sign.under.text,"then the empty pot comes down and the sign promises it")
	_run_clock(hall,-1.7)
	t.check(sign.banner.text.is_valid_int() and "CONFETTI" in sign.under.text,"then new confetti counts down")
	_run_clock(hall,Recipe.start(0,0)+0.2)
	t.check("tip pot" in show.goal() and sign.banner.text == "CLEAN THE LIGHT","then the goal and the sign say the same: "+show.goal())
	_run_clock(hall,Recipe.start(0,0)+Recipe.LANDS*Recipe.BEAT+0.3)
	t.check(show.parts[0].landed and not show.parts[1].landed,"sections land one after another")
	_arrows(hall,show,"first ring")
	hall.eye.position = Vector3(-18,1.64,0)
	t.check(show.waypoint().distance_to(Recipe.CENTRE) < Recipe.RINGS[0]+0.1,"the way leads from the wing to the lit ring")
	hall.eye.position = Vector3(0,1.64,3)
	t.check(not show.waypoint().is_finite(),"no way is shown beside the lit ring")
	var cash: int = hall.tour.cash
	_clean(hall,show.parts[0])
	_look(hall)
	_arrows(hall,show,"between sections")
	t.check(show.pot == show._tip()*2 and show.parts[0].done and hall.tour.cash == cash,"a section cleared in time puts a double tip in the pot")
	t.check(show.tip_pot._sum.text == "$"+show._money(show.pot) and show.tip_pot._want > 0.0,"and the jar shows it")
	# With nothing left to sweep, the next section comes early and on the beat.
	var from: float = show._clock
	hall.deliveries.tick(0.05)
	var ahead: float = Recipe.start(0,1)-show._clock
	t.check(show._clock-from > 1.0 and ahead > (show.SOON-1.0)*Recipe.BEAT and ahead < (show.SOON+1.1)*Recipe.BEAT,"the next section comes early (%.1f s ahead)" % ahead)
	var hop: float = (show._clock-from-0.05)/Recipe.BEAT
	t.check(absf(hop-roundf(hop)) < 0.01,"by whole beats of the music")
	from = show._clock
	hall.deliveries.tick(0.05)
	t.check(show._clock-from < 0.06,"and only once")
	while hall.deliveries.active():
		hall.deliveries.tick(0.1)
	cash = show.pot
	_clean(hall,show.parts[2])
	_look(hall)
	t.check(show.pot-cash == show._tip(),"a later section tips once")
	_look(hall)
	t.check(show.pot-cash == show._tip(),"and never again")
	# What a loaded save sees: the same floor, a new show.
	var again = load("res://game/scale/deliveries/neon_show.gd").new()
	hall.add_child(again)
	again.setup(hall,true,false,hall.field.released)
	var done: Array = again.parts.map(func(p): return p.done)
	t.check(done.count(true) == 2 and done[0] and done[2],"a loaded save lights only what is left %s" % [done])
	_arrows(hall,again,"reloaded rings")
	t.check(again.pot == 4*show._tip(),"and keeps the pot")
	cash = hall.tour.cash
	for i in 40:
		again._watch(0.1)
	t.check(hall.tour.cash == cash and again.pot == 4*show._tip(),"loading adds nothing")
	again.free()
	for words: String in [show.line(0),show.line(1),show.goal()]:
		t.check(words.length() <= 48,"short enough: "+words)
	t.check(":" in show.goal(),"the goal says what it gives")
	t.check(not show.ready_for(1),"the second encore waits while the light is not clean")
	t.check(show._money(1035000) == "1.03M" and show._money(115000) == "115k" and show._money(2000000) == "2M","sums are written right")
	# The last clean section pays the whole pot, once.
	for part in show.parts:
		if not part.done:
			_clean(hall,part)
	_look(hall)
	_look(hall)
	t.check(hall.tour.cash-cash == show.tips and show.tips == (Recipe.FIGURES[0].size()+1)*show._tip() and show.pot == 0,"the crowd pays the pot when all is clear")
	t.check(show.tip_pot.paying() and not show.ready_for(1),"and pours it out before the next encore")
	hall.playing = true
	for i in 90:
		show._process(0.1)
	hall.playing = false
	t.check(not show.tip_pot.visible and show.ready_for(1),"then the pot goes up and the band may play again")
	again = load("res://game/scale/deliveries/neon_show.gd").new()
	hall.add_child(again)
	again.setup(hall,true,false,hall.field.released)
	t.check(again.pot == 0,"and a loaded save does not hold it again")
	again.free()
	var most := 0
	for wave in 2:
		most += show.TIP[wave]*2*Recipe.FIGURES[wave].size()
	t.check(most <= 5000000,"all tips together stay below 5 million scraps' worth")
	if t.check(hall.deliveries.start(),"the star follows the rings"):
		_arrows(hall,show,"second call")
		for i in Recipe.FIGURES[1].size():
			_run_clock(hall,Recipe.start(1,i)+0.2)
			_arrows(hall,show,"star section %d in flight" % i)
		_run_clock(hall,Recipe.length(1))
		_arrows(hall,show,"landed star")
		var perk := Journey.Milestones.new()
		perk.perks.money = 1
		var kit := hall.journey.kit
		kit.bonuses(perk)
		t.check(kit.buy("tips") and kit.buy("tips") and kit.buy("tips") and kit.half("tips") \
				and show._tip() == 168750,"90,000 scraps at $1.875 each add $168,750 to the pot")

func _prizes(hall: Hall) -> void:
	hall.field.land_all()
	hall.playing = true
	var show = hall.arena_show
	for site: int in [1,2]:
		var live: int = hall.field.live_count
		var bin: int = hall.tour.bin
		show.won(site,hall)
		var prize = show._prize
		for i in 1200:
			prize._process(0.05)
			if prize.active < 0 and prize.waiting.is_empty():
				break
		t.check(prize.active < 0 and prize._runner == null,"prize %d leaves the floor" % site)
		t.check(prize._taken > 100000,"prize %d clears a lane (%d)" % [site,prize._taken])
		t.check(live-hall.field.live_count == hall.tour.bin-bin,"prize %d: every scrap goes into the bag" % site)
		t.check(hall.tour.bin <= hall.tour.capacity(),"prize %d never overfills the bag" % site)
		hall.tour.bin = 0
		hall.journey.kit.unload()
	# The runners stay clear of furniture: a player could walk the same line.
	var floor = hall.field.paths
	var prize = show._prize
	for points: Array in [prize.LAP,prize.BOUNCES]:
		var path: PackedVector2Array = prize.lane_points(points,points == prize.LAP)
		var blocked := []
		for i in range(1,path.size()):
			for k in 20:
				var p := path[i-1].lerp(path[i],k/20.0)
				if not floor._stand(p):
					blocked.append(p.snappedf(0.1))
		t.check(blocked.is_empty(),"the runner's line is free %s" % [blocked.slice(0,6)])
	show.won(0,hall)
	prize._process(prize.DELAY)
	t.check(prize.active == 0,"the drum solo starts")
	var cash := hall.tour.cash
	t.check(not hall.tour.collect(hall.tour.capacity()+1) and hall.tour.cash == cash,"a rejected pickup earns no bonus")
	_solo_pickup(hall,2000000,1500000)
	t.check(prize.active < 0 and not hall.journey.boosts.has(prize.SOLO_BOOST) and hall.tour.unload() == 2000000,
			"the badge and bonus stop at 1.5M pieces, the sale pays for all of them")

func _solo_boundary(hall: Hall) -> void:
	var prize = hall.arena_show._prize
	var boosts := hall.journey.boosts
	hall.arena_show.won(0,hall)
	prize._process(prize.DELAY)
	var step := 1.0/60.0
	for tick in 1799:
		hall.journey.tick(step)
	t.check(boosts.has(prize.SOLO_BOOST),"the badge is live one physics tick before 30 seconds")
	_solo_pickup(hall,10,10)
	# Physics advances the badge before collection. No render frame between sweeps.
	var cash := hall.tour.cash
	hall.journey.tick(step)
	t.check(not boosts.has(prize.SOLO_BOOST),"the badge expires on tick 1,800")
	t.check(hall.tour.collect(hall.field.gather(hall.eye.position,10)) and hall.tour.cash == cash,
			"the sweep at exactly 30 seconds earns no bonus")
	hall.journey.tick(step)
	t.check(hall.tour.collect(hall.field.gather(hall.eye.position,10)) and hall.tour.cash == cash,
			"the next physics tick cannot pay after expiry even before another frame")
	prize._process(prize.SOLO)
	t.check(hall.tour.unload() == 30 and prize.active < 0,"all three sweeps sell normally after the solo")

func _solo_pickup(hall: Hall, pieces: int, bonus: int) -> void:
	var cash := hall.tour.cash
	var n := hall.field.gather(hall.eye.position,pieces)
	t.check(n == pieces and hall.tour.collect(n),"pick up %d pieces during the solo" % pieces)
	hall.arena_show._prize._process(0.05)
	t.check(hall.tour.cash-cash == bonus,"%d pieces at $%.3f earn a $%d bonus, got $%d" % [
			pieces,float(hall.journey.kit.sale_units())/Journey.Kit.DOLLAR,bonus,hall.tour.cash-cash])

# Let the hall handle these keys without advancing a frame between them.
func _tap(hall: Hall, code: Key) -> void:
	hall.automated = false
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	hall.automated = true

func _buy_tips(hall: Hall) -> bool:
	_tap(hall,KEY_B)
	var row := hall.pages.shop.find_child("Buy_tips",true,false) as Button
	if not t.check(hall.shopping and row and row.is_visible_in_tree() and not row.disabled,"B opens the Tip Jar offer"):
		return false
	var prize = hall.arena_show._prize
	var left := hall.journey.boosts.remaining(prize.SOLO_BOOST)
	prize._process(prize.SOLO)
	t.check(prize.active == 0 and hall.journey.boosts.remaining(prize.SOLO_BOOST) == left,"shopping pauses the solo")
	row.pressed.emit()
	_tap(hall,KEY_B)
	return t.check(hall.playing and not hall.save_failed,"save the purchase and return to the solo")

func _solo_shop(hall: Hall) -> void:
	var kit := hall.journey.kit
	var prize = hall.arena_show._prize
	hall.arena_show.won(0,hall)
	prize._process(prize.DELAY)
	_solo_pickup(hall,1000000,1000000)
	t.check(hall.tour.unload() == 1000000 and hall.tour.bin == 0,"sell the first million before buying Tip Jar")
	var cash := hall.tour.cash
	if not _buy_tips(hall):
		return
	t.check(hall.tour.cash == cash-120 and kit.cents_per_piece() == 110,"buy Tip Jar I for $120")
	_solo_pickup(hall,10,11)
	t.check(hall.tour.unload() == 11,"the next ten pieces still sell at $1.10")
	prize._process(prize.SOLO)
	t.check(prize.active == 0 and hall.journey.boosts.has(prize.SOLO_BOOST),"render time alone cannot spend the badge")
	hall.journey.tick(prize.SOLO)
	prize._process(0.05)
	t.check(prize.active < 0 and prize._paid == 1000011,"the solo ends with exactly $1,000,011 in bonuses")

	# Keep the bag through two upgrades. Only the normal sale reprices it.
	hall.arena_show.won(0,hall)
	prize._process(prize.DELAY)
	_solo_pickup(hall,3,3)
	t.check(hall.journey.buy("tips"),"buy Tip Jar II")
	_solo_pickup(hall,2,2)
	t.check(kit.price("tips") == 90000 and hall.journey.buy("tips") and kit.cents_per_piece() == 125
			and kit.half("tips") and kit.level("tips") == 2 and kit.price("tips") == 110000
			and hall.journey.buy("tips") and kit.cents_per_piece() == 130, "both parts of Tip Jar III reprice the held bag")
	_solo_pickup(hall,2,3)
	cash = hall.tour.cash
	hall.journey.tick(prize.SOLO)
	prize._process(prize.SOLO)
	t.check(prize._paid == 8 and hall.tour.cash == cash,"$3.30 + $2.40 + $2.60 pays $8 once")
	t.check(hall.tour.unload() == 9 and kit.carry == kit.DOLLAR/10,"the seven held pieces sell for $9.10")
	hall.arena_show.won(0,hall)
	prize._process(prize.DELAY)
	_solo_pickup(hall,3,3)
	t.check(prize._paid == 3 and hall.tour.unload() == 4 and kit.carry == 0,
			"a new solo drops its old 30 cents and preserves the sale's 10 cents")

	# Fire Q and open B through the hall controls in the same frame.
	if not t.check(hall._checkpoint() and hall.journey.train_skill("find") and hall.journey.train_skill("annihilator")
			and kit.belt.equipped_id(0) == "annihilator","equip Annihilator on Q"):
		return
	var aim := hall.field.nearest(hall.eye.position)
	hall.eye.position = aim+Vector3(0,1.6,1)
	hall.eye.look_at(aim)
	cash = hall.tour.cash
	var price := kit.price("tips")
	var before := hall.tour.removed
	var frame := Engine.get_process_frames()
	_tap(hall,KEY_Q)
	var taken := hall.tour.removed-before
	if not _buy_tips(hall):
		return
	t.check(Engine.get_process_frames() == frame and taken >= 10 and price == 270000 and kit.cents_per_piece() == 135
			and kit.level("tips") == 3 and kit.half("tips"),
			"Q collects %d pieces and B buys the first half of Tip Jar IV in the same frame" % taken)
	prize._process(0.05)
	t.check(hall.tour.cash == cash-price+(90+taken*130)/100,"Q keeps the $1.30 rate and the solo's 90 cents")
	cash = hall.tour.cash
	t.check(kit.price("tips") == 330000 and _buy_tips(hall) and hall.tour.cash == cash - 330000
			and kit.level("tips") == 4 and not kit.half("tips") and kit.cents_per_piece() == 140,
			"finish Tip Jar IV for the remaining 55 percent without repeating the solo bonus")
	# A new solo accounts for half cents independently of the pending sale.
	hall.journey.tick(prize.SOLO)
	prize._process(0.05)
	hall.arena_show.won(0,hall)
	prize._process(prize.DELAY)
	var perk := Journey.Milestones.new()
	perk.perks.money = 1
	kit.bonuses(perk)
	t.check(kit.buy("tips") and kit.sale_units() == 2175000,"half of Tip Jar V with retained +50% pay")
	var carry := kit.carry
	_solo_pickup(hall,17,36)
	_solo_pickup(hall,23,51)
	t.check(prize._paid == 87 and kit.carry == carry,"40 pieces at $2.175 pay $87 without consuming sale change")
