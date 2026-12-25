extends SceneTree
## Exercise generation selection on real, staged Garden masks without spawning a room.
const Journey = preload("res://game/campaign/journey.gd")
const Press = Journey.Press
const Field = Journey.Field
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("press-profile")
var path := ""

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or not Fixture.arg("save-dir").is_absolute_path():
		quit(2)
		return
	_run.call_deferred()

func _open() -> Journey:
	var c := Journey.Campaign.new()
	c.open(path,true)
	var h := Journey.Ledger.new()
	h.setup(4819,c.hotel_path)
	c.check_hotel(h)
	var j := Journey.new()
	j.open(c,h)
	return j

func _run() -> void:
	path = t.work_dir("press-profile")
	if t.check(DirAccess.get_files_at(path).is_empty(), "fresh profile for interruption test"):
		_profile()
	t.finish(self)

func _profile() -> void:
	var old := Journey.Tour.new()
	old.root = path.path_join("grand-tour-v1")
	old.stage = 1
	var field := Field.new()
	if not t.check(field.setup(old.total(),old.seed_value(),{},true,true),"staged Winter Garden field"):
		return
	field.protect_floor(1)
	var active := {"opened":true,"spent_mask":1,"active_jar":0,"pulls_left":7}
	var rim := -1
	for c in field.centers.size():
		var p := field.centers[c]
		var pad := Press.BOX.has_point(p) or p.distance_to(Press.MAT) <= 0.75
		if pad or p.distance_to(Press.ROOTS[0]) <= 1.1:
			if pad and field.remaining[c] > 0:
				rim = c
			field.live_count -= field.remaining[c]
			field.remaining[c] = 0
	if not t.check(rim >= 0, "live column inside press footprint"):
		return
	field.remaining[rim] = 1
	field.live_count += 1
	t.check(not Press.valid(field,active),"even one uncollected pad scrap prevents an opened press")
	field.remaining[rim] = 0
	field.live_count -= 1
	t.check(Press.valid(field,active),"clean pad and Leaf feed permit seven remaining pulls")
	var virgin := {"opened":false,"spent_mask":0,"active_jar":-1,"pulls_left":0}
	t.check(Press.valid(field,virgin),"pad can be clean before the player steps aside")
	t.check(Press.valid(field,{"opened":true,"spent_mask":1,"active_jar":-1,"pulls_left":0}),"exhausted Leaf stays spent")
	t.check(Press.valid(field,{"opened":true,"spent_mask":1,"active_jar":0,"pulls_left":12}),"freshly served Leaf may retain all twelve pulls")
	for bad in [null,{},[],true,{"opened":true}]:
		t.check(not Press.valid(field,bad),"reject malformed press %s" % [bad])
	for changes in [{"opened":false},{"opened":1},{"active_jar":-1},{"active_jar":1},{"active_jar":2},
			{"pulls_left":-1},{"pulls_left":13},{"pulls_left":0},{"pulls_left":2.5},{"pulls_left":NAN},
			{"spent_mask":0},{"spent_mask":3}]:
		t.check(not Press.valid(field,active.merged(changes,true)),"reject impossible jar %s" % [changes])
	var data := field.snapshot()
	data.garden_pass = true
	old.removed = field.total-field.live_count
	old.cash = old.removed/1000
	if not t.check(old.save(data),"legacy split Garden has no press key"):
		return
	var j := _open()
	if not t.check(j.imported and j.current == 3 and j.checkpoint(data),"import and checkpoint legacy split Garden"):
		return
	j = _open()
	if not t.check(j.current == 3 and not j.tour.saved_field.has("press"),"combined legacy checkpoint still has no press"):
		return
	var other := Field.new()
	other.setup(1000000,4819,{},true,true)
	var ballroom := other.snapshot()
	t.check(j._valid_field(2,ballroom,0) and not j._valid_field(2,ballroom.merged({"press":virgin}),0),"press only belongs in Garden")
	var with_press := data.merged({"press":active})
	var cash := j.kit.cash
	var lifetime := j.milestone.lifetime
	var paper_only := field.snapshot()
	if not t.check(j.checkpoint(with_press) and j.travel(0,paper_only) and not paper_only.has("press") \
			and not paper_only.has("garden_pass"),"field-only exit keeps press and arch without mutating caller"):
		return
	j = _open()
	if not t.check(j.current == 0 and j.travel(3) and j.tour.saved_field.has("press") \
			and j.tour.saved_field.get("garden_pass",false),"return from Lobby keeps press and discovered arch"):
		return
	var generation := j.records.generation
	var good := j.records.path(generation%2)
	var digest := FileAccess.get_sha256(good)
	var bad := j._snapshot().duplicate(true)
	bad.rooms["3"].press.spent_mask = 3 # Citrus still buried, envelope checksum is valid.
	var temp := FileAccess.open(good+".writing-dead",FileAccess.WRITE)
	temp.store_string("{")
	temp.close()
	if not t.check(j.records.save(bad),"newer valid envelope with unearned Citrus stored"):
		return
	var recovered := _open()
	if not t.check(not recovered.blocked and recovered.records.damaged and recovered.records.generation == generation and recovered.current == 3,"fallback skips malformed newest and interrupted temporary"):
		return
	var restored := recovered.tour.saved_field
	t.check(restored.columns == data.columns and restored.garden_pass and restored.live == field.live_count,"preserve exact columns, counts and pass")
	t.check(restored.press.spent_mask == 1 and restored.press.active_jar == 0 and restored.press.pulls_left == 7,"retain spent Leaf and exactly seven remaining pulls")
	t.check(recovered.kit.cash == cash and recovered.milestone.lifetime == lifetime,"no extra payout or progress")
	t.check(recovered.checkpoint() and FileAccess.get_sha256(good) == digest,"repair only damaged slot")
	var repaired := _open()
	t.check(not repaired.records.damaged and repaired.records.generation == generation+1 and repaired.tour.saved_field.press.pulls_left == 7,"repaired slot reopens with unchanged reward")
	t.check(not j.checkpoint(),"stale session cannot overwrite repair")
	if not t.check(repaired.records.save(bad) and repaired.records.save(bad),"stage both generations invalid"):
		return
	var damaged := FileAccess.get_sha256(good)
	var blocked := _open()
	t.check(blocked.blocked and not blocked.checkpoint() and FileAccess.get_sha256(good) == damaged,"two invalid records block writes and preserve recovery data")
