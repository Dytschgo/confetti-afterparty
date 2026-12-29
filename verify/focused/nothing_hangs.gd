extends SceneTree
## Paper in the air always moves. In every hall with deliveries the player lets
## a load come in and does nothing, then sweeps the floor bare in the middle of
## one. No visible scrap, water or light may stand still, and every load ends.
## The tip pot of Neon hangs on its rod on purpose; it must be gone in the end.
##   --room=<5..10>
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Staged = preload("res://verify/fixtures/staged_skills.gd")
const Hall = preload("res://game/scale/grand_tour.gd")
const STEP := 0.1
const STILL := 0.6
var t := Fixture.new("nothing-hangs")
var hall: Hall
var show
var room := 0
var _was := {}
var _since := {}
var _hung := {}

func _initialize() -> void:
	room = int(Fixture.arg("room"))
	if DisplayServer.get_name() != "headless" or room < 5 or not Fixture.isolated_path(Fixture.arg("save-dir")):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	for low in [true,false]:
		if _open(low):
			for wave in hall.field.waves:
				_load(wave,low)
			_close()
		if _open(low):
			_swept(low)
			_close()
	if room == 10 and _open(true):
		_led_elsewhere()
		_close()
	if room == 10:
		for what in ["pause","full bag","skill"]:
			if _open(true):
				_interrupted(what)
				_close()
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

func _open(low: bool) -> bool:
	var profile = load("res://game/campaign.gd").new()
	profile.open(Fixture.arg("save-dir").path_join("none"),true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819,profile.hotel_path)
	profile.check_hotel(hotel)
	var j := Journey.new()
	j.collection = true
	j.open(profile,hotel)
	j.begin()
	j.visited = 2047
	j.kit.cash = 475000000
	if not t.check(Staged.equipment(j,{"vacuum":1,"motor":9,"bag":12}),"fit Motor IX and Bag XII"):
		return false
	hotel.settings.low_graphics = low
	hotel.settings.volume = 0.0
	j._select(room)
	set_meta("journey_session",j)
	hall = Hall.new()
	hall.automated = true
	root.add_child(hall)
	hall._resume()
	if not t.check(hall.deliveries != null,"room %d has deliveries" % room):
		return false
	show = hall.deliveries.show_node
	if "attended" in show:
		show.attended = true
	# Face the middle of the hall: the player neither turns nor walks.
	hall.eye.look_at(Vector3(0,1.0,-9.0) if hall.eye.position.z > -8.0 else Vector3(0,1.0,9.0))
	return true

func _close() -> void:
	hall.free()

func _load(wave: int, low: bool) -> void:
	_watch_anew()
	hall.deliveries.start()
	var limit: float = show.warning(wave)+show.seconds(wave)+320.0
	var spent := 0.0
	while hall.deliveries.active() and spent < limit:
		_step()
		spent += STEP
	t.check(not hall.deliveries.active(),"room %d load %d ends without the player (%.0f s)" % [room,wave,spent])
	for i in 60:
		_step()
	t.check(_hung.is_empty(),"room %d load %d%s: nothing stands still in the air %s" % [room,wave," low" if low else "",_hung])

## The whole floor goes just after the last paper of a load is down.
func _swept(low: bool) -> void:
	_watch_anew()
	hall.deliveries.start()
	for i in 6000:
		_step()
		if not hall.field.landing():
			break
	hall.field.land_all()
	var early: bool = hall.deliveries.active()
	hall.field.gather(hall.eye.position,hall.field.live_count)
	hall.tour.removed = hall.field.total
	t.check(hall.field.live_count == 0,"room %d is bare%s" % [room,", with its load still under way" if early else ""])
	t.check(not early or hall.link._ask(0).is_empty() or show.goal().is_empty(),"room %d: a bare floor asks for no sweeping" % room)
	for i in 400:
		_step()
	t.check(not hall.deliveries.active(),"room %d%s: the load ends on a bare floor" % [room," low" if low else ""])
	t.check(_hung.is_empty(),"room %d%s: nothing hangs over a bare floor %s" % [room," low" if low else "",_hung])
	if room == 5:
		t.check(not show.tip_pot.visible,"room 5%s: the pot is back in the roof" % (" low" if low else ""))

## Something comes between while the first mail wagon pours.
func _interrupted(what: String) -> void:
	for wave in 2:
		hall.deliveries.start()
		while hall.deliveries.active():
			_step()
	hall.deliveries.start()
	while show._open[3] < 1.0:
		_step()
	_watch_anew()
	match what:
		"pause": # Supplies stops the hall the same way.
			hall.playing = false
			for i in 50:
				show._process(STEP)
			t.check(show.trains.freight.wagons[3].paper.visible,"a pause holds the picture")
			hall.playing = true
		"full bag":
			hall.journey.kit.count = hall.journey.kit.capacity()
		"skill":
			hall._sweep(true)
			hall.pulse_time = 0.6
	for i in 70:
		_step()
	t.check(_hung.is_empty() and not show.trains.freight.wagons[3].paper.visible,"%s: the paper of the open wagon comes down %s" % [what,_hung])

## With J the goal line leads to a game and cannot ask for the wagon doors. Then
## they open by themselves, without the wait of twenty seconds each.
func _led_elsewhere() -> void:
	for wave in 2:
		hall.deliveries.start()
		while hall.deliveries.active():
			_step()
	hall.arcade._tracked = 0
	t.check(hall.arcade.guiding(),"J leads to a game")
	hall.deliveries.start()
	var spent := 0.0
	while hall.deliveries.active() and spent < 90.0:
		_step()
		spent += STEP
	t.check(spent < show.warning(2)+show.seconds(2)+show.PATIENCE+2.0,"the mail train waits for nobody who is led elsewhere (%.0f s)" % spent)

func _step() -> void:
	hall._advance_deliveries(STEP)
	show._process(STEP)
	for part: GeometryInstance3D in show.find_children("*","MultiMeshInstance3D",true,false):
		if part.get_parent().name == &"TipPot":
			continue
		var paint := _paint(part)
		if paint == null or not part.is_visible_in_tree():
			_was.erase(part)
			continue
		var state := [part.global_transform]
		for u in paint.shader.get_shader_uniform_list():
			state.append(paint.get_shader_parameter(u.name))
		if _was.get(part) == state:
			_since[part] += STEP
			if _since[part] > STILL:
				_hung[String(part.name if not part.name.begins_with("@") else part.get_parent().name)] = snappedf(_since[part],0.1)
		else:
			_was[part] = state
			_since[part] = 0.0

func _paint(part: MultiMeshInstance3D) -> ShaderMaterial:
	if part.material_override:
		return part.material_override as ShaderMaterial
	return part.multimesh.mesh.surface_get_material(0) as ShaderMaterial if part.multimesh and part.multimesh.mesh else null

func _watch_anew() -> void:
	_was.clear()
	_since.clear()
	_hung.clear()
