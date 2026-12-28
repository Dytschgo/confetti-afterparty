extends SceneTree
## The shortcuts that keep frames short give the same answers as the plain way:
## wall queries, saved columns, scrap pickups and the deliveries' surveys.
const Field = preload("res://game/scale/field.gd")
const Orbital = preload("res://game/scale/deliveries/orbital_show.gd")
const Foundry = preload("res://game/scale/deliveries/foundry_show.gd")
var checks := 0
var failures := 0


func check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", what)
	return ok


func _initialize() -> void:
	_gather()
	for stage in [1,4,6,8]:
		var field := Field.new()
		if not check(field.setup_hall(stage,0,{},true,true), "stage %d builds" % stage):
			continue
		_walls(field,stage)
		_columns(field,"stage %d at rest" % stage)
		if field.waves:
			var lying: int = field.floor_left()
			if stage == 6:
				check(Foundry.survey(field) == lying, "the Foundry counts what lies there")
			if stage == 4:
				var found: Array = Orbital.survey(field)
				var held := 0
				for wave in field.waves:
					for n: int in field._held[wave]:
						held += n
				var ringed := 0
				for n: int in found[1]:
					ringed += n
				check(found[0].size() == 4 and absi(ringed-held) <= field.cell_count and ringed > 0, "the Orbital rings hold the coming paper")
			field.release_wave()
			field.land(0.4)
			check(field.landing(), "stage %d has paper in the air" % stage)
			_columns(field,"stage %d while a load lands" % stage)
			_columns(field,"stage %d saved again" % stage)
	print("FOCUSED speed_same %s: %d checks, %d failures" % ["PASS" if not failures else "FAIL", checks, failures])
	quit(1 if failures else 0)


# The same question with and without the short list of obstacles.
func _walls(field: Field, stage: int) -> void:
	var area = field.floor_area
	var chance := RandomNumberGenerator.new()
	chance.seed = 40+stage
	var wrong := 0
	var near := 0
	for spot in 40:
		var at: Vector2 = field.centers[chance.randi_range(0,field.cell_count-1)]
		var region := Rect2(at,Vector2.ZERO).grow(chance.randf_range(1.0,6.0))
		for i in 60:
			var a := at+Vector2(chance.randf_range(-8,8),chance.randf_range(-8,8))
			var ask := Rect2(a,Vector2(chance.randf_range(-2,2),chance.randf_range(-2,2))).abs()
			area._region = Rect2()
			var plain: bool = area.near_obstacle(ask)
			area.focus(region)
			wrong += int(area.near_obstacle(ask) != plain)
			near += int(plain)
	check(wrong == 0 and near > 0, "stage %d: %d of 2400 wall queries differ (%d near a wall)" % [stage,wrong,near])


func _columns(field: Field, what: String) -> void:
	var before := field.remaining.duplicate()
	var plain := PackedByteArray()
	plain.resize(field.cell_count*2)
	for c in field.cell_count:
		plain.encode_u16(c*2,field.remaining[c])
	for i in range(field._landing_at,field._landing.size()):
		var c := field._landing[i]
		plain.encode_u16(c*2,field.remaining[c]+field._held[field.released-1][c])
	check(field.snapshot().columns == Marshalls.raw_to_base64(plain), what+": the saved columns are the same bytes")
	check(field.remaining == before, what+": saving leaves the floor alone")


# Four exact ties, two distances that would tie if rounded to millionths,
# and two columns sharing a physical position. The first delivery refills
# both an initially empty column (in portions) and one swept clean.
func _scraps() -> Field:
	var f := Field.new()
	f.cols = 4
	f.rows = 3
	f.cell_count = f.cols*f.rows
	f.centers = PackedVector2Array([
		Vector2(-1,0), Vector2(1,0), Vector2(0,1), Vector2(0,-1),
		Vector2.ZERO, Vector2(1.00000024,0), Vector2(1.00000012,0), Vector2(-2,0),
		Vector2(1.5,0), Vector2(2,0), Vector2(0,2), Vector2(0,2)])
	f.remaining = PackedInt32Array([5,3,4,2,0,9,7,8,0,11,10,11])
	f.waves = 1
	f._held.append(PackedInt32Array([4,0,0,0,5,0,0,0,0,0,0,0]))
	f._order = [PackedInt32Array([4,0,4]), PackedFloat32Array([0.25,0.5,0.75]), PackedByteArray([2,1,1])]
	f.first.append(0)
	for c in f.cell_count:
		f.held_count += f._held[0][c]
		f.total += f.remaining[c]+f._held[0][c]
		f.first.append(f.total)
	f.live_count = f.total
	return f


# The original full scan and sort, independent of any previous visit.
func _plain_gather(f: Field, eye: Vector3, limit: int) -> int:
	f.taken.clear()
	f.dirty_prefix = 0
	if limit <= 0:
		return 0
	var here := Vector2(eye.x,eye.z)
	var order: Array[Vector2] = []
	for c in f.cell_count:
		if f.remaining[c] and f.centers[c].y >= f.open_min_z:
			order.append(Vector2(f.centers[c].distance_squared_to(here),c))
	order.sort()
	var budget := limit
	for item in order:
		var c := int(item.y)
		var n := mini(f.remaining[c],budget)
		f.remaining[c] -= n
		f.taken.append(c)
		f.taken.append(f.first[c]+f.remaining[c])
		f.taken.append(n)
		budget -= n
		if budget == 0:
			break
	var result := limit-budget
	if result:
		f.live_count -= result
		f.last_eye = eye
		var p := f.centers[f.taken[0]]
		f.last_hit = Vector3(p.x,0.05,p.y)
		f.last_take = result
		f.pulse += 1
	return result


func _pickup(f: Field, plain: Field, eye: Vector3, limit: int) -> void:
	var what := "gather at %s, limit %d, pulse %d" % [eye,limit,plain.pulse]
	f.dirty_prefix = 3
	plain.dirty_prefix = 3
	var expected := _plain_gather(plain,eye,limit)
	check(f.gather(eye,limit) == expected and f.taken == plain.taken and f.dirty_prefix == plain.dirty_prefix,
			what+" returns the same count and ordered ID spans")
	check(f.remaining == plain.remaining and f.live_count == plain.live_count and f.held_count == plain.held_count
			and f.pulse == plain.pulse and f.last_take == plain.last_take and f.last_eye == plain.last_eye
			and f.last_hit == plain.last_hit, what+" leaves the same floor and pulse")
	check(f.snapshot() == plain.snapshot(), what+" saves the same state")


func _gather() -> void:
	var f := _scraps()
	var plain := _scraps()
	var eye := Vector3(0,1.6,0)
	for limit: int in [1,1,0,-4,2,1,4]:
		_pickup(f,plain,eye,limit)
	eye.y = 3
	_pickup(f,plain,eye,3)
	_pickup(f,plain,eye,4)
	# A slide changes no counters and puts a nearer stack back in play.
	for floor_field: Field in [f,plain]:
		floor_field.remaining[11] -= 1
		floor_field.remaining[0] += 1
	_pickup(f,plain,eye,2)
	check(f.release_wave() and plain.release_wave(), "the scrap delivery starts")
	for t: float in [0.25,0.5,1.0]:
		check(f.land(t) == plain.land(t) and f.held_count == plain.held_count, "matching landing at %s" % t)
		_pickup(f,plain,eye,1)
		_pickup(f,plain,eye,2)
	eye = Vector3(2,1.6,0)
	# Close, then reopen exactly at a column centre while the eye stays put.
	for shutter: float in [Field.MIN_Z,2.0,0.0,3.0,0.0]:
		f.open_min_z = shutter
		plain.open_min_z = shutter
		for i in 3:
			_pickup(f,plain,eye,1)
	for floor_field: Field in [f,plain]:
		floor_field.centers[7] = Vector2(2,0)
	_pickup(f,plain,eye,1)
	var lifted := PackedInt32Array([7,9])
	check(f.lift(lifted) == plain.lift(lifted), "the same two nearby stacks are lifted")
	_pickup(f,plain,eye,1)
	eye.z = 3
	_pickup(f,plain,eye,1)
	_pickup(f,plain,eye,1000)
	_pickup(f,plain,eye,1)
