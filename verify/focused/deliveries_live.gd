extends SceneTree
## Deliveries in the real late halls: the load starts by itself, lands on the
## floor and in the save, and the last scraps come to a held vacuum.
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Staged = preload("res://verify/fixtures/staged_skills.gd")
const Identity = Journey.Identity
const Records = Journey.Records
const Hall = preload("res://game/scale/grand_tour.gd")
var t := Fixture.new("deliveries-live")

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	for room in [5,8,6,9,10,7]:
		var hall := _hall(t.work_dir("load-%d" % room),room,false)
		if hall:
			_load(hall,room)
			hall.free()
		hall = _hall(t.work_dir("scraps-%d" % room),room,true)
		if hall:
			_scraps(hall,room)
			hall.free()
	# Let the audio server let go of the last room tone.
	await create_timer(0.3).timeout
	t.finish(self)

func _hall(path: String, room: int, end: bool) -> Hall:
	var j := _model()
	j.kit.cash = 400000000
	if not t.check(Staged.equipment(j,{"vacuum":1,"motor":9,"bag":12}),"fit Motor IX and Bag XII"):
		return null
	var field := Journey.Field.new()
	if not t.check(field.setup_hall(room-2,0,{},true,true),"room %d field" % room):
		return null
	var keep := int(field.total*field.recipe.trigger(0)) if not end else int(field.total*0.009)
	if end:
		field.land_all()
	field.gather(Vector3(0,1.6,8),field.floor_left()-keep)
	j.visited |= 1 << room
	j._select(room)
	j.tour.removed = field.total-field.live_count
	j.tick(0.25)
	if not t.check(j.sync(field.snapshot()),"room %d fixture is a valid save" % room):
		return null
	_slot(path,_staged(j),1)
	j = _open(path)
	if not j:
		return null
	j.hotel.settings.volume = 0.0
	j.hotel.settings.low_graphics = true
	set_meta("journey_session",j)
	var hall := Hall.new()
	hall.automated = true
	root.add_child(hall)
	t.check(hall.field.live_count == field.live_count,"room %d loads its floor" % room)
	return hall

func _load(hall: Hall, room: int) -> void:
	var field := hall.field
	var live := field.live_count
	var floor_before := field.floor_left()
	if not t.check(hall.deliveries != null,"room %d has deliveries" % room):
		return
	hall.deliveries.tick(0.1)
	t.check(hall.deliveries.active() and field.released == 1 and not (hall.notice+hall.link.goal()).is_empty(),"room %d announces the load" % room)
	# As long as this hall's own delivery lasts, with its warning.
	var show = hall.deliveries.show_node
	for i in ceili((show.warning(0)+show.seconds(0))*10.0)+20:
		hall.deliveries.tick(0.1)
		if not hall.deliveries.active():
			break
	t.check(not hall.deliveries.active() and field.floor_left() > floor_before and field.live_count == live,
			"room %d load lands and no piece is lost" % room)
	t.check(hall.journey.sync(field.snapshot()),"room %d saves after the load" % room)

func _scraps(hall: Hall, room: int) -> void:
	for i in 400:
		hall._gather_scraps(0.2,true)
		if hall.field.live_count == 0:
			break
		if i > 200:
			break
	t.check(hall.field.live_count == 0 and hall.journey.can_leave(),"room %d last scraps open the door (%d left)" % [room,hall.field.live_count])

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
