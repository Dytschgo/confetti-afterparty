extends SceneTree
## The tide and the low-tide walk of the Tidal Observatory, in the real hall:
## the gate, the way out and back, the one prize, saves in both states, and
## the goal lines. Headless, a few seconds.
const Fixture = preload("res://verify/focused/fixture.gd")
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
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
	j.hotel.settings["low_graphics"] = true
	j.hotel.settings["volume"] = 0.0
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
	# Before the vacuum the three cheapest fittings all work by hand.
	var hand: Array[String] = sea.offers()
	var eligible: Array[String] = j.kit.eligible_free_upgrades()
	t.check(hand==["bag","walk","sprint"] and hand==sea.offers()
			and hand.all(func(id: String) -> bool: return id in eligible and hand.count(id)==1),
			"hand-only fallback offers three distinct useful upgrades")
	t.check(j.kit.grant_free_upgrade("vacuum"),"fit the vacuum to make tuning available")
	j.kit.cash = 20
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
	var duration: float = hall.deliveries.show_node.seconds(0)
	_live(duration*0.5+hall.deliveries.show_node.warning(0))
	t.check(sea.openness == 0.0,"the gate stays shut while water runs")
	var save: Dictionary = JSON.parse_string(JSON.stringify(hall._room_snapshot()))
	t.check(not save.has("tide_chest"),"no prize in the save yet")
	_live(duration*0.5+4.0)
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
	# Save the floor milestones earned by _bare separately from the pearl.
	hall.dirty = true
	t.check(hall._checkpoint(), "the walk and its cleaning progress save before claiming a pearl")
	var low_tide: Dictionary = j.tour.saved_field.duplicate(true)
	var before: Dictionary = j.kit.levels.duplicate()
	var skills: Dictionary = j.kit.belt.training.duplicate()
	var points: int = j.skill_points()
	hall.link.interact()
	_live(2.0)
	var card = hall.finds.current
	t.check(card != null and card.ids.size() == 3 and not hall.playing,"the clam offers three upgrades")
	var offered: Array[String] = card.ids.duplicate()
	eligible = j.kit.eligible_free_upgrades()
	t.check(offered==["motor","bag","luck"] and offered==eligible,
			"the clam offers the $20 tune, $30 bag and $35 Luck in order")
	var first: Button = card._rows[0]
	t.check(first.get_node("Tier").text=="Tune 1/5" and first.get_node("Worth").text=="Worth $20"
			and first.get_node("Gain").text.contains("6 › 8") and first.accessibility_name.contains("free, worth $20"),
			"the pearl quotes one tune and its value")
	card.dismiss()
	await process_frame
	await process_frame
	t.check(not sea.taken and j.kit.levels == before and hall.playing,"deciding later takes nothing")
	t.check(sea.prompt(hall.eye) == "E  Choose your pearl","the open clam still offers")
	hall.link.interact()
	card = hall.finds.current
	t.check(card.ids == offered,"the same three are offered again")
	t.check(j.kit.buy("motor") and j.kit.level("motor")==0,"a purchase invalidates this tune without changing the tier")
	card.take()
	await process_frame
	await process_frame
	t.check(not sea.taken and j.kit.motor_steps==1 and j.kit.cash==0 and not hall._room_snapshot().has("tide_chest"),
			"a stale offer leaves the next tune and the clam untouched")
	hall.link.interact()
	card = hall.finds.current
	t.check(card._rows[0].get_node("Tier").text=="Tune 2/5" and card._rows[0].get_node("Worth").text=="Worth $25",
			"a fresh card quotes the new step")
	var worth: int = j.kit.cash
	card.select(2)
	var had: int = j.kit.level(offered[2])
	card.take()
	card.take()
	sea._finish("bag",j.kit.step_index("bag"))
	t.check(j.kit.level(offered[2]) == had+1 and j.kit.cash == worth,"the earnings upgrade is fitted for free")
	var expected := before.duplicate()
	expected[offered[2]] = had+1
	t.check(sea.taken and j.kit.levels == expected and j.kit.motor_steps==1,"the clam gives exactly the chosen upgrade once")
	t.check(j.kit.belt.training == skills and j.skill_points() == points,"pearl rewards leave the skill tree and points intact")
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
	await _motor_pearl(low_tide)
	hall.free()
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

# Reuse the open crossing with two paid tuning steps and service still unclaimed.
func _motor_pearl(low_tide: Dictionary) -> void:
	var path := t.work_dir("motor")
	if path.is_empty():
		return
	j = Facts.open(path)
	if not t.check(j!=null and j.begin() and Facts.clean(j,0,1.0) and j.hotel.reward_clear()==150,
			"earn the Lobby bonus before buying the vacuum"):
		return
	j.kit.unload()
	var start: int = j.kit.cash
	if not t.check(j.buy("vacuum") and j.buy("motor") and j.buy("motor") and j.kit.cash==start-153,
			"pay $108 for the vacuum and $20 + $25 for tuning"):
		return
	# Even with free hotel service waiting, this prize quotes just the next tune.
	if not t.check(j.travel(1) and Facts.clean(j,1,1.0) and j.hotel.reward_clear()==350
			and j.buy("bag") and j.buy("walk") and j.buy("sprint")
			and j.kit.service_ready(j.hotel_clean()) and j.kit.service_refund()==153,"leave $153 of service unclaimed"):
		return
	j.visited = 2047
	j.rooms["9"] = low_tide
	await _open_hall(false)
	var sea = hall.tidal_crossing
	_put(Vector2(0,1.7))
	if not t.check(sea.wanted() and _walk(Vector2(0,-5.7)).y < -5.4 and sea.at_clam(hall.eye),"reach the unclaimed clam at low tide"):
		return
	hall.link.interact()
	_live(2.0)
	var card = hall.finds.current
	if not t.check(card!=null and "motor" in card.ids,"the clam offers the third tune"):
		return
	var cash: int = j.kit.cash
	card.select(card.ids.find("motor"))
	var row: Button = card._rows[card.picked]
	t.check(row.get_node("Tier").text=="Tune 3/5" and row.get_node("Gain").text.contains("10 › 13")
			and row.get_node("Worth").text=="Worth $30","the prize excludes Motor III service and refunds")
	card.take()
	t.check(sea.taken and j.kit.level("motor")==0 and j.kit.motor_steps==3 and j.kit.cash==cash,"the pearl fits one tune for free")
	var disk := Facts.open(path)
	if not t.check(disk!=null and disk.current==9 and disk.tour.saved_field.get("tide_chest",false)
			and disk.kit.level("motor")==0 and disk.kit.motor_steps==3 and disk.kit.cash==cash,
			"the clam saves one free and two paid tunes with unchanged cash"):
		return
	var quote := disk.kit.service_refund()
	t.check(quote==153,"the saved pearl leaves the $153 quote unchanged (got $%d)" % quote)
	if not t.check(disk.kit.claim_service(disk.hotel_clean()) and disk.checkpoint(),"claim service and save"):
		return
	var refund := disk.kit.cash-cash
	if not t.check(refund==153,"refund only the $153 paid (got $%d)" % refund):
		return
	disk = Facts.open(path)
	t.check(disk!=null and disk.hotel_clean() and disk.kit.level("motor")==3 and disk.kit.motor_steps==0
			and not disk.kit.claim_service(true) and disk.kit.cash==cash+153,
			"Motor III and the single refund survive another reload")
