extends SceneTree
## The Aurora hall as a journey: the curtains come down exactly at the steps of
## the northern light, every goal is short, the hall ends once, and a save made
## in between or after the end opens to the same picture.
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Hall = preload("res://game/scale/grand_tour.gd")
const Show = preload("res://game/scale/aurora_show.gd")
const Identity = Journey.Identity
const Records = Journey.Records
const ROOM := 7
var t := Fixture.new("aurora-sky")

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	_steps()
	_goals()
	for calm in [false,true]:
		_finale(calm)
	_events()
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

func _field() -> Journey.Field:
	var field := Journey.Field.new()
	t.check(field.setup_hall(ROOM-2,0,{},true,true),"the hall lays its floor")
	return field

func _steps() -> void:
	var field := _field()
	t.check(field.waves == 2,"two curtains")
	t.check(field.total == 100000000,"the hall total never changes")
	var gone := 0
	for wave in 2:
		var line := int(field.total*field.recipe.trigger(wave))
		var n := field.floor_left()-line
		gone += field.gather(Vector3(0,1.6,8),n)
		var step: int = Show.STEPS[2+wave]
		if wave:
			_columns(recipe_of(field))
		t.check(absi(gone-step) < field.total*0.002,"curtain %d falls at %.3fM, its step is %.0fM" % [wave,gone/1e6,step/1e6])
		t.check(gone >= step,"curtain %d never falls before its step" % wave)
		field.release_wave()
		field.land(2.0)
		t.check(field.live_count == field.total-gone,"curtain %d loses no piece" % wave)
	t.check(field.floor_left() == field.live_count,"nothing is left in the sky")
	gone += field.gather(Vector3(0,1.6,8),field.floor_left())
	t.check(gone == field.total and field.live_count == 0,"every piece is counted once")
	# Nothing lands on the buried key.
	var recipe = field.recipe
	t.check(recipe.share(0,recipe.KEY) == 0.0 and recipe.share(1,recipe.KEY) == 0.0,"the key keeps its hill")

func recipe_of(field) -> RefCounted:
	return field.recipe

## Each ring lands within its own third of the delivery, from its column out.
func _columns(recipe) -> void:
	for i in recipe.COLUMNS.size():
		var spot: Vector2 = recipe.COLUMNS[i]
		var near: float = recipe.front(1,spot+Vector2(1,0))
		var far: float = recipe.front(1,spot+Vector2(-5,0))
		t.check(near >= i/3.0 and far > near and far < (i+1)/3.0,"ring %d waits for its column" % (i+1))

## Real clock, real show: a column waits for the player and then opens.
func _light(hall) -> void:
	var show = hall.deliveries.show_node
	var recipe = hall.field.recipe
	show.attended = true
	hall.eye.position = Vector3(0,1.64,8)
	hall.deliveries.start()
	t.check(hall.link.goal().begins_with("Go to the falling light"),"the curtain is the goal: "+hall.link.goal())
	t.check(show.suction() == 1 and show.waypoint().is_finite(),"outside the light nothing is given, the arrow leads there")
	for i in 280:
		if show._wave == 0:
			var at: Vector2 = show.Recipe.ACROSS*(show._at-2.0)
			hall.eye.position = Vector3(at.x,1.64,at.y)
		hall.deliveries.tick(0.1)
		if i == 150:
			t.check(show.suction() == 3 and hall.link.goal().begins_with("Follow the light"),"in the light: "+hall.link.goal())
	t.check(not hall.deliveries.active() and hall.link.goal().ends_with("three columns of light"),"then the next step is back: "+hall.link.goal())
	hall.deliveries.start()
	for i in recipe.COLUMNS.size():
		var spot: Vector2 = recipe.COLUMNS[i]
		hall.eye.position = Vector3(0,1.64,-24)
		var before: int = hall.field.floor_left()
		for k in 60:
			hall.deliveries.tick(0.1)
		if i == 0:
			before = hall.field.floor_left()
			for k in 30:
				hall.deliveries.tick(0.1)
			t.check(hall.field.floor_left() == before,"nothing lands before somebody steps in")
		t.check(hall.link.goal() == "Step into the light: %d of 3" % (i+1) and show.waypoint() == spot,"column %d calls: %s" % [i+1,hall.link.goal()])
		hall.eye.position = Vector3(spot.x+1.0,1.64,spot.y)
		for k in 20:
			hall.deliveries.tick(0.1)
		t.check(hall.field.floor_left() > before+1000000,"column %d opens" % (i+1))
	for k in 80:
		hall.deliveries.tick(0.1)
	t.check(not hall.deliveries.active() and hall.field.held_count == 0,"all paper is down")

func _goals() -> void:
	var show := Show.new()
	for curtains in [true,false]:
		for tier in 5:
			show.tier = tier
			var text: String = show.goal(curtains)
			t.check(text.length() <= 45 and text.count(":") == 1,"goal '%s' is short" % text)
	show.curtain.free()
	show.echo.free()
	show.free()

func _events() -> void:
	var path := t.work_dir("events")
	var j := _model()
	j.kit.bag_offer = Callable()
	j.kit.cash = 400000000
	for item in {"vacuum":1,"motor":9,"bag":12}:
		for level in {"vacuum":1,"motor":9,"bag":12}[item]:
			j.buy(item)
	var field := _field()
	field.gather(Vector3(0,1.6,8),36000000)
	j.visited |= 1 << ROOM
	j._select(ROOM)
	j.tour.removed = field.total-field.live_count
	j.tick(0.25)
	if not t.check(j.sync(field.snapshot()),"fixture is a valid save"):
		return
	_slot(path,_staged(j),1)
	var hall := _enter(path,false)
	_light(hall)
	hall.free()

## Enter with only the last scraps left, let them fly in, and look at the sky.
func _finale(calm: bool) -> void:
	var path := t.work_dir("calm" if calm else "full")
	var j := _model()
	j.kit.bag_offer = Callable()
	j.kit.cash = 400000000
	var gear := {"vacuum":1,"motor":9,"bag":12}
	for item in gear:
		for level in gear[item]:
			j.buy(item)
	var field := _field()
	field.land_all()
	field.gather(Vector3(0,1.6,8),field.floor_left()-int(field.total*0.009))
	j.visited |= 1 << ROOM
	j._select(ROOM)
	j.tour.removed = field.total-field.live_count
	j.tick(0.25)
	if not t.check(j.sync(field.snapshot()),"fixture is a valid save"):
		return
	_slot(path,_staged(j),1)
	var hall := _enter(path,calm)
	var show = hall.aurora_show
	t.check(show.tier == 4 and not show.farewell.playing,"no farewell while paper is left")
	for i in 400:
		hall._gather_scraps(0.2,true)
		if hall.field.live_count == 0:
			break
	t.check(hall.field.live_count == 0 and show.tier == 5,"the last scraps come in")
	t.check(show.farewell.playing and show.farewell._crown.visible,"eleven halls light up")
	t.check(show.farewell._signs.size() == 11 and show.farewell._titles.size() == 11,"eleven signs with a name")
	var fare = show.farewell
	t.check(fare.calling() and hall.link.goal() == fare.words() and fare.words().length() <= 45,"the farewell is the goal: "+hall.link.goal())
	t.check(show.waypoint() == fare.below(),"the arrow points at the crown")
	t.check(fare.length() < 40.0,"it takes %.0f s" % fare.length())
	for i in 40:
		show.tick(0.1)
	t.check(fare._rung >= 2 and fare._parts[0].scale.x < fare._parts[fare._rung-1].scale.x,"a sign takes its seat when the next one rises")
	t.check(fare.skip() and not fare.calling() and not fare.skip(),"the farewell can be skipped once")
	t.check(hall.link.goal().begins_with("Go to the lit door"),"then the exit is the goal")
	var eye: Transform3D = hall.eye.global_transform
	for i in 300:
		show.tick(0.1)
	t.check(hall.eye.global_transform == eye,"the farewell never moves the camera")
	t.check(not show.farewell._crown.visible and show.farewell._way.visible,"afterwards only the way to the Works is left")
	t.check(hall.journey.can_leave(),"the way out is open")
	t.check(hall.journey.sync(hall.field.snapshot()),"the clean hall saves")
	hall.free()
	hall = _enter(path,calm,true)
	if hall:
		show = hall.aurora_show
		t.check(show.tier == 5 and not show.farewell._crown.visible and show.farewell._way.visible,"coming back shows the way, not the ending again")
		hall.free()

func _enter(path: String, calm: bool, again := false) -> Hall:
	var j := _open(path)
	j.hotel.settings.volume = 0.0
	j.hotel.settings.low_graphics = calm
	j.hotel.settings.reduce_motion = calm
	set_meta("journey_session",j)
	var hall := Hall.new()
	hall.automated = true
	root.add_child(hall)
	t.check(hall.aurora_show != null and (hall.field.live_count == 0) == again,"the save opens in the Aurora hall")
	return hall

func _model(collection := true) -> Journey:
	var j := Journey.new()
	j.profile = Journey.Campaign.new()
	j.hotel = Journey.Ledger.new()
	j.hotel.setup(4819,"")
	j.started = true
	j.collection = collection
	j.kit = Journey.Kit.new(collection)
	j._bind()
	return j

func _staged(j: Journey) -> Dictionary:
	var d := j._snapshot(false).duplicate(true)
	if j.collection:
		d.venues = Identity.manifest(d,{},Identity.STAGED)
		t.check(not d.venues.is_empty(),"valid staged Express manifest")
	d.format = Records.COLLECTION if j.collection else Records.VERSION
	return d

func _slot(path: String, state: Dictionary, seq: int) -> String:
	var file := path.path_join("journey-%d.save" % (seq % 2))
	var data := state.duplicate(true)
	data.seq = seq
	var body := JSON.stringify(data,"",false,true)
	var f := FileAccess.open(file,FileAccess.WRITE)
	if not t.check(f != null,"create disposable generation %d" % seq):
		return ""
	f.store_line(body.sha256_text())
	f.store_string(body)
	f.close()
	return file

func _open(path: String, expected := true) -> Journey:
	var campaign := Journey.Campaign.new()
	campaign.open(path,true)
	var h := Journey.Ledger.new()
	if not t.check(h.setup(4819,campaign.hotel_path),"prepare isolated hotel"):
		return null
	campaign.check_hotel(h)
	var j := Journey.new()
	j.collection = true
	if not t.check(j.open(campaign,h) == expected and j.blocked != expected,"open status for "+path.get_file()):
		return null
	return j
