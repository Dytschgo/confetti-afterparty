extends SceneTree
## The tide and the low-tide walk of the Tidal Observatory, in the real hall:
## the gate, the way out and back, the one prize, saves in both states, and
## the goal lines. Headless, a few seconds.
const Fixture = preload("res://verify/focused/fixture.gd")
const Hall = preload("res://game/scale/grand_tour.gd")
const Recipe = preload("res://game/scale/deliveries/tidal_recipe.gd")
const Crossing = preload("res://game/scale/maps/tidal/crossing.gd")
const DT := 1.0/60.0
var t := Fixture.new("tidal-tide")
var j
var hall

func _initialize() -> void:
	_run.call_deferred()

func _open_hall(first: bool) -> void:
	if hall:
		hall.free()
	if first:
		j = load("res://game/campaign/journey.gd").new()
		var profile = load("res://game/campaign.gd").new()
		profile.open(Fixture.arg("save-dir"),true)
		var hotel = load("res://game/ledger.gd").new()
		hotel.setup(4819,profile.hotel_path)
		profile.check_hotel(hotel)
		j.collection = true
		j.open(profile,hotel)
		j.begin()
		j.visited = 2047
		hotel.settings["low_graphics"] = true
		hotel.settings["volume"] = 0.0
	j._select(9)
	set_meta("journey_session",j)
	hall = Hall.new()
	root.add_child(hall)
	current_scene = hall
	await process_frame
	hall.set_physics_process(false)
	hall._resume()
	hall.tidal_crossing.set_process(false)

func _put(q: Vector2, look := Vector2(0,-1)) -> void:
	var sea = hall.tidal_crossing
	var p: Vector2 = sea._world(q)
	hall.eye.position = Vector3(p.x,1.64+(sea.deck(p) if sea.inside(p) else 0.0),p.y)
	var to: Vector2 = sea._world(q+look)-p
	hall.eye.rotation = Vector3(0,atan2(-to.x,-to.y),0)

func _here() -> Vector2:
	return Vector2(hall.eye.position.x,hall.eye.position.z)

## Walk towards a point in the crossing's own metres, one human step at a time.
func _walk(goal: Vector2, seconds := 6.0) -> Vector2:
	var sea = hall.tidal_crossing
	var p := _here()
	for i in int(seconds/DT):
		var way: Vector2 = sea._world(goal)-p
		if way.length() < 0.06:
			break
		p = hall._step_position(p,way.normalized()*3.5*DT)
		hall._follow_surface(p,DT)
	return sea._flat(p)

func _live(seconds: float) -> void:
	for i in int(seconds/DT):
		if hall.deliveries:
			hall.deliveries.tick(DT)
		hall.tidal_crossing._process(DT)

func _bare(share: float) -> void:
	while hall.field.floor_left() > hall.field.total*share:
		hall.field.gather(Vector3(0,1.6,0),200000)
	hall.tour.removed = hall.tour.total()-hall.field.live_count

func _run() -> void:
	# The front of the recipe is the front of the water.
	var code := FileAccess.get_file_as_string("res://game/scale/maps/tidal/tide_front.gdshaderinc")
	t.check(code.contains("1.7*(1.0-cos(z*0.29))*0.5+0.34*sin(z*1.27+turn*2.1)") and code.contains("p.x*side+12.95")
		and code.contains("fract(atan(q.x,-q.y)/6.2831853+r*TRAIL)*ROUND+0.34*sin(r*1.27)+0.34") and code.contains("ROUND = 46.0") and code.contains("TRAIL = 0.011"),"water and paper share one front")
	var plan := Recipe.new()
	var fits := true
	for wave in plan.count():
		for i in 4000:
			var p := Vector2(-12.9+25.8*fposmod(i*0.61803,1.0),-10.8+21.6*fposmod(i*0.75488,1.0))
			var way := Recipe.reach(wave,p)
			fits = fits and way > -0.4 and way <= Recipe.RUN[wave]
	t.check(fits,"every tide reaches the whole floor")
	fits = true
	for i in 4000:
		var p := Vector2(-12.9+25.8*fposmod(i*0.61803,1.0),-10.8+21.6*fposmod(i*0.75488,1.0))
		var sum := 0.0
		for wave in plan.count():
			sum += plan.share(wave,p)
		fits = fits and sum <= 0.75
	t.check(fits,"the tides never hold back more than there is")
	t.check(is_equal_approx(Recipe.reach(0,Vector2(-12.95,0)),0.0) and is_equal_approx(Recipe.reach(1,Vector2(12.95,0)),0.34*sin(2.1)),"the tides start at opposite sills")
	await _open_hall(true)
	var sea = hall.tidal_crossing
	var total: int = hall.field.total
	t.check(sea != null and sea.openness == 0.0 and not sea.taken,"the gate is shut on arrival")
	t.check(hall.room.find_child("ExitMarquee",true,false) != null,"a sign names the exit")
	_put(Vector2(0,1.6))
	t.check(hall.link.goal().begins_with("Clear ") and hall.link.goal().ends_with("tide 1 of 4 comes in"),"first goal is the first tide")
	t.check(sea.prompt(hall.eye).contains("low tide"),"the shut gate says when it opens")
	t.check(_walk(Vector2(0,-3)).y > 0.0,"nobody passes the shut gate")
	# Every floor cell in front of the gate and both doors stays reachable.
	_bare(0.119)
	_live(0.1)
	t.check(hall.deliveries.active() and hall.field.released == 1,"the first tide starts by itself")
	t.check(hall._campaign_goal(hall.link.goal()).begins_with("Tide 1 of 4"),"the goal names the tide")
	_live(28.0)
	t.check(sea.openness == 0.0,"the gate stays shut while water runs")
	var save: Dictionary = JSON.parse_string(JSON.stringify(hall._room_snapshot()))
	t.check(not save.has("tide_chest"),"no prize in the save yet")
	_live(27.0)
	t.check(not hall.deliveries.active() and sea.openness == 1.0,"low tide opens the gate")
	t.check(hall._campaign_goal(hall.link.goal()).begins_with("Open the giant clam"),"the goal leads to the clam")
	_put(Vector2(0.3,2.0))
	t.check(hall.link.guidance() != Vector2.ZERO,"the compass points there")
	_bare(0.05)
	_live(1.0)
	j.kit.count = j.kit.capacity()
	t.check(hall._campaign_goal(hall.link.goal()).begins_with("Open the giant clam"),"a full bag does not hide the clam")
	j.kit.count = 0
	t.check(hall.field.released == 1,"the second tide waits for the clam")
	for lane: float in [-0.5,0.0,0.5]:
		_put(Vector2(lane,1.7))
		var end := _walk(Vector2(0,-6.0))
		t.check(end.y < -5.5,"the walk is free from lane %.1f, ends at %s" % [lane,end])
	t.check(absf(hall.eye.position.y-(1.64-Crossing.SINK)) < 0.05,"the visitor stands on the dome floor")
	for i in 24:
		var ray := Vector2.from_angle(TAU*i/24.0)
		var at := _walk(Crossing.DOME+ray*4.0,2.0)
		t.check(at.y > 0.0 or sea.holds(sea._world(at)),"the glass holds towards %d degrees" % (15*i))
		if at.y < Crossing.MOUTH and at.distance_to(Crossing.DOME) < Crossing.NEAR-0.01:
			t.check(false,"walked into the clam")
		_put(Vector2(0,-5.7))
	_put(Vector2(0,-5.7))
	t.check(sea.prompt(hall.eye) == "E  Open the giant clam","the clam asks for E")
	var before: Dictionary = j.kit.levels.duplicate()
	var skills: String = JSON.stringify(j.kit.belt.snapshot()) if j.kit.belt.has_method("snapshot") else ""
	hall.link.interact()
	_live(2.0)
	var card = hall.finds.current
	t.check(card != null and card.ids.size() == 3 and not hall.playing,"the clam offers three upgrades")
	var offered: Array[String] = card.ids.duplicate()
	t.check(offered[0] in Crossing.GIFTS[0] and offered[1] in Crossing.GIFTS[1] and offered[2] in Crossing.GIFTS[2],"one for the machine, one for the way, one for the skills")
	card.dismiss()
	await process_frame
	await process_frame
	t.check(not sea.taken and j.kit.levels == before and hall.playing,"deciding later takes nothing")
	t.check(sea.prompt(hall.eye) == "E  Choose your pearl","the open clam still offers")
	hall.link.interact()
	card = hall.finds.current
	t.check(card.ids == offered,"the same three are offered again")
	var worth: int = j.kit.cash
	card.select(1)
	var had: int = j.kit.level(offered[1])
	card.take()
	t.check(j.kit.level(offered[1]) == had+1 and j.kit.cash == worth,"the chosen one is fitted for free")
	var now: String = JSON.stringify(j.kit.belt.snapshot()) if j.kit.belt.has_method("snapshot") else ""
	t.check(sea.taken and (j.kit.levels != before or now != skills),"the clam gives one upgrade")
	await process_frame
	await process_frame
	t.check(hall.playing,"play goes on after the card")
	t.check(not sea.interact(hall.eye) and sea.prompt(hall.eye).is_empty(),"the clam gives only once")
	_live(0.2)
	t.check(hall.field.released == 2 and hall.deliveries.active(),"the second tide follows")
	_live(3.0)
	t.check(sea.openness == 1.0,"the gate waits for the visitor")
	t.check(_walk(Vector2(0,1.5)).y > 1.2,"the way back is free")
	_live(3.0)
	t.check(sea.openness == 0.0,"then it shuts")
	hall.dirty = true
	t.check(hall._checkpoint(),"the hall saves")
	await _open_hall(false)
	sea = hall.tidal_crossing
	t.check(sea.taken and hall.field.total == total and hall.field.released == 2,"a reload keeps the prize and both tides")
	t.check(sea.openness == 1.0 and not sea.wanted(),"the walk stays open but asks for nothing")
	# Everything is clean, but the clam was left alone.
	sea.taken = false
	_put(Vector2(0.4,3.0))
	var left: int = hall.field.live_count
	hall.field.live_count = 0
	t.check(hall._campaign_goal(hall.link.goal()).begins_with("Open the giant clam"),"a clean floor still names the clam")
	sea.taken = true
	t.check(hall._campaign_goal(hall.link.goal()).begins_with("Go to the lit door") and hall.link.guidance() == hall.doors.guidance(hall.eye),"then the exit")
	# A save from the time of two tides, and one from before the tides. In both
	# all the paper has come.
	hall.field.live_count = left
	for wave in 2:
		hall.field.release_wave()
		hall.field.land(2.0)
	hall.dirty = true
	t.check(hall._checkpoint(),"the hall saves after the last tide")
	var full: Dictionary = j.tour.saved_field.duplicate(true)
	for age: Array in [["two tides",[full.waves[0],2]],["no tides",null]]:
		var old := full.duplicate(true)
		old.erase("tide_chest")
		if age[1] == null:
			old.erase("waves")
		else:
			old.waves = age[1]
		j.tour.saved_field = old
		set_meta("journey_session",j)
		hall.free()
		hall = Hall.new()
		root.add_child(hall)
		current_scene = hall
		await process_frame
		hall.set_physics_process(false)
		hall._resume()
		sea = hall.tidal_crossing
		t.check(hall.field.live_count == left and hall.field.released == hall.field.waves,"a save with %s keeps its paper" % age[0])
		t.check(sea != null and sea.openness == 1.0 and sea.wanted(),"a save with %s finds the gate open" % age[0])
	t.finish(self)
