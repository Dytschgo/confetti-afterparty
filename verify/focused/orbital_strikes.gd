extends SceneTree
## The two strikes of the Orbital Pavilion: when they come, where paper lands,
## the reward for a clear orbit, reloads in between, and what the wall says.
##   godot --headless --audio-driver Dummy --path . --script res://verify/focused/orbital_strikes.gd -- --save-dir=<new folder>
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Identity = Journey.Identity
const Records = Journey.Records
const Hall = preload("res://game/scale/grand_tour.gd")
const Orbits = preload("res://game/scale/deliveries/orbital_recipe.gd")
var t := Fixture.new("orbital-strikes")
var goals := {}

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	_floor()
	for calm in [false,true]:
		_strikes(calm)
	_old_save()
	for text: String in goals:
		t.check(text.get_slice("   ·",0).length() <= 48,"goal fits: "+text)
	print("GOALS ",goals.keys())
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

# The paper itself: shares, rings, and what stays free.
func _floor() -> void:
	var field := Journey.Field.new()
	t.check(field.setup_hall(4,0,{},true,true),"the hall builds")
	var held := [0,0]
	var stray := 0
	for wave in 2:
		for c in field.cell_count:
			var n: int = field._held[wave][c]
			held[wave] += n
			if n and Orbits.ring_at(field.centers[c])/2 != wave:
				stray += n
	t.check(stray == 0,"paper only waits over its own rings (%d astray)" % stray)
	for p: Vector2 in [Orbits.STARS,Orbits.KEY]:
		for wave in 2:
			t.check(field.recipe.share(wave,p) == 0.0,"nothing falls on %s" % p)
	var first: float = 1.0-field.recipe.trigger(0)-float(held[0]+held[1])/field.total
	var second: float = 1.0-field.recipe.trigger(1)-float(held[1])/field.total
	t.check(absf(first-1.0/3.0) < 0.004,"IIII comes at a third (%.3f)" % first)
	t.check(absf(second-2.0/3.0) < 0.004,"VIII comes at two thirds (%.3f)" % second)
	var ahead := 0.0
	for z in range(-6,5):
		ahead = maxf(ahead,field.height(Vector2(0,z)))
	t.check(ahead < 1.2,"the way ahead is low on arrival (%.2f m)" % ahead)

func _strikes(calm: bool) -> void:
	var hall := _open_hall("calm" if calm else "full",calm,{})
	if not hall:
		return
	var field := hall.field
	var show_node: Node3D = hall.deliveries.show_node
	var boosts = hall.journey.boosts
	_note(hall)
	t.check(show_node._train.get_parent()==show_node,"the train leaves with the room in both motion modes")
	t.check(show_node._train.get_child_count() == (0 if calm else 3),"planets pass only with motion on")
	for wave in 2:
		_take(hall,field.floor_left()-int(field.total*field.recipe.trigger(wave))-2000)
		hall.deliveries.tick(0.05)
		t.check(not hall.deliveries.active(),"strike %d does not come early" % wave)
		_note(hall)
		_take(hall,4000)
		hall.deliveries.tick(0.05)
		t.check(hall.deliveries.active(),"strike %d comes" % wave)
		var sky: float = show_node._sky
		while hall.deliveries.active():
			hall.deliveries.tick(0.1)
			show_node._process(0.1)
		_note(hall)
		t.check((absf(show_node._sky-sky) > 0.4) != calm,"strike %d turns the sky unless motion is reduced" % wave)
		t.check(field.live_count+hall.tour.removed == field.total,"strike %d keeps every piece" % wave)
		t.check(show_node._current() == wave*2,"strike %d asks for its inner ring" % wave)
		for ring in [wave*2,wave*2+1]:
			t.check(show_node._landed[ring] and not show_node._done[ring],"ring %d lies there" % ring)
			hall.eye.position = Vector3(0,1.7,-1) if ring else Vector3(11,1.7,4)
			show_node._count_rings()
			var way: Vector2 = show_node.waypoint()
			t.check(way.is_finite() and Orbits.ring_at(way) == ring,"the arrow leads to ring %d" % ring)
			boosts.clear()
			_empty(hall,show_node._cells[ring])
			_note(hall)
			t.check(field.live_count == 0 and show_node._finished or show_node._done[ring] and boosts.has(&"low_gravity"),"ring %d pays low gravity, or ends the hall" % ring)
			boosts.clear()
			show_node._count_rings()
			t.check(not boosts.has(&"low_gravity"),"ring %d pays once" % ring)
		t.check(hall.journey.sync(field.snapshot()),"saves after strike %d" % wave)
		var again := _open_hall("again-%s-%d" % [calm,wave],calm,field.snapshot())
		if again:
			var other: Node3D = again.deliveries.show_node if again.deliveries else null
			if wave == 0:
				t.check(other != null and other._done == show_node._done and other._landed == show_node._landed,
						"a reload knows the clear rings")
			t.check(again.field.live_count == field.live_count,"a reload keeps the floor")
			again.free()
	hall.free()

# A floor from before the strikes: no wave data, all paper already down.
func _old_save() -> void:
	var empty := Journey.Field.new()
	empty.setup_hall(4,0,{},true,true)
	empty.land_all()
	empty.gather(Vector3(0,1.6,8),empty.total)
	var old := empty.snapshot()
	old.erase("waves")
	# Without wave data the hall takes its older hills, now lying full again.
	var field := Journey.Field.new()
	t.check(field.setup_hall(4,0,old,true,true) and field.waves == 0,"an old floor opens")
	for c in field.cell_count:
		field.remaining[c] = field.first[c+1]-field.first[c]
	field.live_count = field.total
	field.gather(Vector3(0,1.6,8),field.total/2)
	old = field.snapshot()
	t.check(not old.has("waves"),"an old floor saves the old way")
	var hall := _open_hall("old",false,old)
	if hall:
		t.check(hall.field.live_count == field.live_count and hall.field.held_count == 0,"an old floor stays as it was (%d, %d, held %d)" % [hall.field.live_count,field.live_count,hall.field.held_count])
		if hall.deliveries:
			hall.deliveries.tick(0.1)
			t.check(not hall.deliveries.active(),"an old floor gets no strike")
		_note(hall)
		hall.free()

func _note(hall: Hall) -> void:
	goals[hall.link.goal()] = true

func _take(hall: Hall, count: int) -> void:
	var got: int = hall.field.gather(Vector3(0,1.6,8),count)
	hall.tour.removed += got
	hall.orbital_clock.refresh(hall.field)
	hall.orbital_clock.tick(0.1)

func _empty(hall: Hall, cells: PackedInt32Array) -> void:
	var field := hall.field
	# Worst moment: the show is already half way round its count.
	hall.playing = true
	field.pulse += 2
	for i in 20:
		hall.deliveries.show_node._process(0.05)
		if hall.deliveries.show_node._turn_ring == 2:
			break
	t.check(hall.deliveries.show_node._turn_ring == 2,"the count is half way round")
	for c in cells:
		var n := field.remaining[c]
		field.remaining[c] = 0
		field.live_count -= n
		hall.tour.removed += n
	# As in play: the show notices the change by itself within half a second.
	field.pulse += 2
	for i in 14:
		hall.deliveries.show_node._process(0.05)

func _open_hall(folder: String, calm: bool, saved: Dictionary) -> Hall:
	var j := _model()
	var field := Journey.Field.new()
	field.setup_hall(4,0,saved,true,true)
	j.visited |= 1 << 6
	j._select(6)
	j.tour.removed = field.total-field.live_count
	j.tick(0.25)
	if not t.check(j.sync(field.snapshot()),folder+": valid save"):
		return null
	var path := t.work_dir(folder)
	_slot(path,_staged(j),1)
	j = _open(path)
	if not j:
		return null
	j.hotel.settings.volume = 0.0
	j.hotel.settings.low_graphics = calm
	j.hotel.settings.reduce_motion = calm
	set_meta("journey_session",j)
	var hall := Hall.new()
	hall.automated = true
	root.add_child(hall)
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
