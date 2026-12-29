extends "res://verify/focused/deliveries_live.gd"
## The Ocean Terminal's liner and the three stretches its games clear: every
## piece leaves the floor once and is paid once, a save halfway keeps the rest,
## a replay gives nothing, and a clean floor sends her out for good.
##   --headless --script res://verify/focused/ocean_sailing.gd -- --save-dir=<empty dir>
const Gift := preload("res://game/scale/maps/ocean/harbour_gift.gd")
const Sailing := preload("res://game/scale/maps/ocean/sailing.gd")


func _run() -> void:
	t = Fixture.new("ocean-sailing")
	for low: bool in [false,true]:
		for site in 3:
			var hall := _open_hall("gift-%s-%d" % [low,site],2000000,low)
			if hall:
				_gift(hall,site)
				hall.free()
	var last := _open_hall("sail",30000,false)
	if last:
		_sail(last)
		last.free()
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)


func _open_hall(title: String, taken: int, low: bool) -> Hall:
	var path := t.work_dir(title)
	var j := _model()
	j.kit.cash = 400000000
	if not t.check(Staged.equipment(j,{"vacuum":1,"motor":7,"bag":9}),"fit Motor VII and Bag IX"):
		return null
	var field := Journey.Field.new()
	if not t.check(field.setup_hall(2,0,{},true,true),"harbour floor"):
		return null
	field.gather(Vector3(0,1.6,8),taken if taken > 100000 else field.total-taken)
	j.visited |= 1 << 4
	j._select(4)
	j.tour.removed = field.total-field.live_count
	j.tick(0.25)
	if not t.check(j.sync(field.snapshot()),"harbour fixture is a valid save"):
		return null
	_slot(path,_staged(j),1)
	j = _open(path)
	if not j:
		return null
	j.hotel.settings.volume = 0.0
	j.hotel.settings.low_graphics = low
	set_meta("journey_session",j)
	var hall := Hall.new()
	hall.automated = true
	root.add_child(hall)
	hall._resume()
	t.check(hall.sailing != null and not hall.sailing.away,"the liner waits at her berth")
	return hall


func _gift(hall: Hall, site: int) -> void:
	var field := hall.field
	var tour := hall.tour
	var kit := hall.journey.kit
	var due := 0
	var other := 0
	for c in field.cell_count:
		if Gift.turn(site,field.centers[c]) >= 0.0:
			due += field.remaining[c]
		else:
			other += field.remaining[c]
	var live := field.live_count
	var removed := tour.removed
	var cash: int = kit.cash
	var bag: int = kit.count
	hall.arcade._mask |= 1 << site
	hall.sailing.tick(0.05)
	t.check(hall.sailing.gift.site == site and due > 100000,"%s has %d pieces to clear" % [Gift.DONE[site],due])
	for i in 30:
		hall.sailing.tick(0.1)
	var part := live-field.live_count
	t.check(part > 0 and part < due and tour.removed == removed+part,"halfway %d are gone and counted" % part)
	var twin := Journey.Field.new()
	var saved: Variant = JSON.parse_string(JSON.stringify(field.snapshot()))
	t.check(twin.setup_hall(2,0,saved,true,true) and twin.live_count == field.live_count and twin.remaining == field.remaining,
		"a save halfway keeps the rest on the floor")
	for i in 110:
		hall.sailing.tick(0.1)
	var left := 0
	for c in field.cell_count:
		left += field.remaining[c]
	t.check(live-field.live_count == due and left == field.live_count and left == other,"only that stretch is cleared, once")
	t.check(tour.removed == removed+due and tour.removed+field.live_count == tour.total(),"the hall total never changes")
	var price: int = kit.cents_per_piece()
	t.check(absi(kit.cash-cash-due*price/100) <= 1 and kit.count == bag,"paid like a sale, past the bag")
	t.check(not hall.sailing.gift.active() and hall.sailing.gift.get_child_count() <= 2,"its pieces are let go")
	var after := field.live_count
	for i in 20:
		hall.sailing.tick(0.1)
	t.check(field.live_count == after and not hall.sailing.gift.active(),"a replay clears nothing more")
	t.check(hall._checkpoint(),"the hall saves afterwards")


func _sail(hall: Hall) -> void:
	var s := hall.sailing
	t.check(s._landed == int(s.fraction()*Sailing.BALES) and s.goal().length() <= 48,"her load follows the floor: '%s'" % s.goal())
	var deep: float = s._ship.position.y
	hall.arcade._mask = 7
	s._done = 7
	hall.tour.load_aboard(hall.field.lift(PackedInt32Array(range(hall.field.cell_count))))
	hall.journey.commit_main_pickup()
	var pontoon: MeshInstance3D = s._map.find_child("Pontoon",true,false)
	t.check(absf(_foot(s,pontoon)-0.5) < 0.06,"her stairs rest on the pontoon at %.2f m" % _foot(s,pontoon))
	var shell: PackedVector3Array = s._ship.mesh.get_faces()
	var steps: PackedVector3Array = s._stairs.mesh.get_faces()
	# She waits for a player who looks away, for a few seconds at most.
	s.attended = true
	hall.eye.position = Vector3(2,1.64,0)
	hall.eye.rotation = Vector3(0,PI*0.5,0)
	for i in 80:
		s.tick(0.1)
	t.check(s._after == Sailing.HOLD and s._run == 0.0,"she waits for the player to look")
	for i in 40:
		s.tick(0.1)
	t.check(s._after > Sailing.HOLD,"but not for ever")
	s._after = Sailing.HOLD
	s._seen = false
	s._waited = 0.0
	s.tick(0.1)
	t.check(s._after == Sailing.HOLD,"she waits again")
	hall.eye.look_at(s._ship.global_position)
	s.tick(0.1)
	t.check(s._after > Sailing.HOLD,"one look and she casts off")
	var struck := []
	var horns := 0
	var farthest := 0.0
	for i in 600:
		s.tick(0.1)
		if s.away:
			break
		farthest = maxf(farthest,s._run)
		if i%4 == 0 and s._run > 0.0 and s._run < 40.0:
			var near := pontoon.transform.affine_inverse()*s._ship.transform
			if _strikes(shell,near) or _strikes(steps,near*s._stairs.transform):
				struck.append(snappedf(s._run,0.1))
		var hull: Vector3 = s._ship.position
		if hull.z < -24.0 and hull.z > -45.0:
			t.check(hull.x > 23.0,"she clears the island at %.1f, %.1f" % [hull.x,hull.z])
	horns = s._horn
	t.check(struck.is_empty(),"neither hull nor stairs run through the pontoon %s" % [struck])
	t.check(s.away and not s._ship.visible and farthest > 80.0,"she leaves through the harbour mouth")
	t.check(horns == Sailing.HORNS.size() and s._landed == Sailing.BALES,"every bale aboard and every horn blown")
	t.check(s._paper == null and s._wake_part == null and s.goal().is_empty(),"nothing of the show stays behind")
	t.check(deep > s._ship.position.y,"she sailed lower than she lay")
	t.check(hall._checkpoint(),"the clean hall saves")


## Height of the lowest step over the pontoon's waterline.
func _foot(s, pontoon: MeshInstance3D) -> float:
	return (pontoon.transform.affine_inverse()*(s._ship.transform*(s._stairs.transform*Vector3(1.95,0.51,4.78)))).y


## Whether part of a shape stands in the pontoon or among its piles.
static func _strikes(faces: PackedVector3Array, pose: Transform3D) -> bool:
	var float_box := AABB(Vector3(1.25,-0.3,4.17),Vector3(3.7,0.9,0.95))
	var piles := AABB(Vector3(1.25,0.6,4.74),Vector3(3.7,1.2,0.38))
	for k in range(0,faces.size(),3):
		for p: Vector3 in [pose*faces[k],pose*((faces[k]+faces[k+1]+faces[k+2])/3.0)]:
			if float_box.has_point(p) or piles.has_point(p):
				return true
	return false
