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
		hall.free()
	await create_timer(0.3).timeout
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

func _encores(hall: Hall) -> void:
	var show = hall.deliveries.show_node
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
	hall.eye.position = Vector3(-18,1.64,0)
	t.check(show.waypoint().distance_to(Recipe.CENTRE) < Recipe.RINGS[0]+0.1,"the way leads from the wing to the lit ring")
	hall.eye.position = Vector3(0,1.64,3)
	t.check(not show.waypoint().is_finite(),"no way is shown beside the lit ring")
	var cash: int = hall.tour.cash
	_clean(hall,show.parts[0])
	_look(hall)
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
	var cash: int = hall.tour.cash
	show.won(0,hall)
	prize._wait = 0.0
	prize._process(0.05)
	t.check(prize.active == 0,"the drum solo starts")
	hall.tour.removed += 2000000
	prize._process(0.05)
	t.check(hall.tour.cash-cash == prize.SOLO_LIMIT*hall.journey.kit.cents_per_piece()/100,"double pay stops at its limit")
	t.check(prize.active < 0,"and ends the spotlight")
