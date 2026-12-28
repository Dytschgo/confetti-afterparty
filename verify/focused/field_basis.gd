extends SceneTree
## Compare real setup, publication and a separate reader. Never damage the
## runner's shared directory: all substitutions below use this case's own.
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/scale/field.gd")
var t := Fixture.new("field-basis")
var folder: String
var store: Reader

class Reader extends "res://verify/fixtures/field_basis.gd":
	var hits := 0

	func _init(path: String) -> void:
		super(path)

	func restore(field) -> bool:
		var found := super.restore(field)
		hits += int(found)
		return found

func _initialize() -> void:
	var prior := Field.basis_store
	t.check((prior != null) == (not Fixture.arg("field-basis").is_empty()),"only an opted-in fixture installs a store")
	folder = Fixture.arg("save-dir")
	if t.check(DisplayServer.get_name() == "headless" and Fixture.isolated_path(folder)
			and not DirAccess.dir_exists_absolute(folder) and DirAccess.make_dir_recursive_absolute(folder) == OK,
			"private headless scratch directory"):
		_sunrise()
		_landings()
		_deliveries()
	Field.basis_store = prior
	t.finish(self)

func _same(a: Field, b: Field) -> bool:
	return a.first == b.first and a.centers == b.centers and a.rise == b.rise and a._weight == b._weight \
		and a.remaining == b.remaining and a._held == b._held and a.held_count == b.held_count \
		and a.access != b.access and a.links == b.links and a.snapshot() == b.snapshot()

func _compare(stage: int, lap := 0, saved := {}) -> Field:
	var label := "stage %d lap %d waves %s" % [stage,lap,str(saved.get("waves","fresh"))]
	Field.basis_store = null
	var reference := Field.new()
	reference.parallel = false
	if not t.check(reference.setup_hall(stage,lap,saved,true,true),label+" generates independently"):
		return null
	store = Reader.new(folder)
	Field.basis_store = store
	var producer := Field.new()
	if not t.check(producer.setup_hall(stage,lap,saved,true,true) and store.hits == 0
			and _same(reference,producer),label+" first generation matches the serial recipe"):
		return null
	producer._join_order()
	producer.first[0] = -1
	producer.centers[0] = Vector2.INF
	producer.remaining.fill(0)
	producer._weight.fill(-1.0)
	if producer.held_count:
		producer._held[producer.released].fill(0)
	store = Reader.new(folder)
	Field.basis_store = store
	var copy := Field.new()
	if not t.check(copy.setup_hall(stage,lap,saved,true,true) and store.hits == 1
			and _same(reference,copy),label+" separate reader gets pristine arrays and fresh access"):
		return null
	return copy

func _sunrise() -> void:
	var field := _compare(0)
	if not field:
		return
	var eye := Vector3(Field.HEAP.x,2.8,Field.HEAP.y)
	t.check(field.pull(eye,Vector3.DOWN,20) == 20,"a hit has working brush buffers")
	field.lost_key = true
	var saved := field.snapshot()
	var copy := Field.new()
	t.check(copy.setup_hall(0,0,saved,false,false) and store.hits == 2 and copy.snapshot() == saved,
		"restore uses the saved recipe, lost key and swept counts")
	var bad := saved.duplicate()
	bad.columns = "short"
	t.check(not Field.new().setup_hall(0,0,bad,true,true),"reject truncated columns on a hit")
	var raw := Marshalls.base64_to_raw(saved.columns)
	raw.encode_u16(0,65535)
	bad.columns = Marshalls.raw_to_base64(raw)
	t.check(not Field.new().setup_hall(0,0,bad,true,true),"reject a depth above its generated capacity")
	bad = saved.duplicate()
	bad.live -= 1
	t.check(not Field.new().setup_hall(0,0,bad,true,true) and store.hits == 5,"check live against every saved depth")
	var next := _compare(0,1)
	if not next:
		return
	var path := folder.path_join(store._key(next)).path_join(store.READY)
	var original := FileAccess.get_file_as_bytes(path)
	var other := FileAccess.get_file_as_bytes(folder.path_join(store._key(field)).path_join(store.READY))
	if not t.check(next.first != field.first and not original.is_empty() and original.size() == other.size(),
			"different seeds of the same size"):
		return
	var elsewhere := Reader.new(folder.path_join("other-run"))
	t.check(elsewhere._key(next) != store._key(next),"the recipe belongs to one runner directory")
	var corrupt := original.duplicate()
	corrupt[-1] ^= 1
	for bytes: PackedByteArray in [other,corrupt,original.slice(0,10)]:
		var file := FileAccess.open(path,FileAccess.WRITE)
		if not t.check(file != null and file.store_buffer(bytes),"replace a private entry"):
			return
		file.close()
		var rebuilt := Field.new()
		t.check(rebuilt.setup_hall(0,1,{},true,true) and store.hits == 1 and _same(next,rebuilt),
			"wrong key, changed bytes or partial output cause fresh generation")
	raw.fill(0)
	saved.columns = Marshalls.raw_to_base64(raw)
	saved.live = 0
	saved.fringe = Field.FRINGE
	var old := _compare(0,0,saved)
	t.check(old != null and old.first != field.first and old.live_count == 0,
		"the same seed and total with an older fringe retain their own capacities")

func _landings() -> void:
	var area := Field.Plan.Surface.new()
	area.floor_bounds = Rect2(3,6,2,3)
	t.check(not Field.WalkGrid.new().setup(area) and not Field.WalkGrid.new().validate_start(area),
		"both checks reject a landing outside the padded grid")
	area.floor_bounds = Rect2(-1.17,6.65,2.4,2.62)
	var full := Field.WalkGrid.new()
	var probe := Field.WalkGrid.new()
	t.check(full.setup(area) and probe.validate_start(area) and probe._origin == full._origin
		and probe._width == full._width and probe._height == full._height
		and probe._open.is_empty() and probe._station.is_empty(),
		"check the same landing on fractional bounds without filling or flooding the grid")
	area.furniture.append(Rect2(0.2,7.9,0.1,0.2))
	t.check(not Field.WalkGrid.new().setup(area) and not Field.WalkGrid.new().validate_start(area),
		"both checks reject furniture within the player's radius of the landing")

func _cleared_map(field: Field, saved: Dictionary) -> void:
	var clear := saved.duplicate()
	var raw := Marshalls.base64_to_raw(clear.columns)
	raw.fill(0)
	clear.columns = Marshalls.raw_to_base64(raw)
	clear.live = 0
	clear.waves = [Field.WAVES_VERSION,field.waves]
	var probe := Field.new()
	t.check(probe.validate_clear(field.total,field.seed_value,clear) and probe.paths == null
		and probe.cols == field.cols and probe.rows == field.rows and probe.min_x == field.min_x
		and probe.min_z == field.min_z and probe.released == field.waves and field.paths.walkable(Field.WalkGrid.START),
		"cleared Express keeps the playable grid bounds and deliveries without building routes")
	for change: Dictionary in [{"map":"sunrise"},{"fringe":Field.HALL_FRINGE},
			{"waves":[Field.WAVES_VERSION,field.waves+1]},{"columns":"short"},{"live":1}]:
		t.check(not Field.new().validate_clear(field.total,field.seed_value,clear.merged(change,true)),
			"cleared Express rejects invalid "+str(change.keys()[0]))
	clear.erase("waves")
	t.check(Field.new().validate_clear(field.total,field.seed_value,clear),
		"cleared maps saved before deliveries still open")
	raw[-1] = 1
	clear.columns = Marshalls.raw_to_base64(raw)
	t.check(not Field.new().validate_clear(field.total,field.seed_value,clear),
		"zero live pieces cannot hide a nonzero last byte")

func _deliveries() -> void:
	var stage := Field.Plan.EXPRESS
	var field := _compare(stage)
	if not field:
		return
	var moved := field.snapshot()
	_cleared_map(field,moved)
	var invalid := moved.duplicate()
	invalid.waves = [Field.WAVES_VERSION,field.waves+1]
	t.check(not Field.new().setup_hall(stage,0,invalid,true,true) and store.hits == 1,
		"reject a nonexistent delivery before consulting stored columns")
	var raw := Marshalls.base64_to_raw(moved.columns)
	var cut := field.cols*6
	moved.columns = Marshalls.raw_to_base64(raw.slice(cut)+raw.slice(0,cut))
	var adopted := Field.new()
	t.check(adopted.setup_hall(stage,0,moved,true,true) and store.hits == 2 and _same(adopted,field),
		"adopt a moved full floor within the original bounds with deliveries still held")
	if not t.check(field.held_count > 0 and field.release_wave() and not field.land(0.5).is_empty()
			and field.landing(),"a restored queue lands a partial wave"):
		return
	var saved := field.snapshot()
	var resumed := _compare(stage,0,saved)
	if not resumed:
		return
	field.land(1.0)
	t.check(resumed.released == 1 and resumed._held[0].is_empty() and resumed.held_count == field.held_count
		and resumed.remaining == field.remaining,"a mid-wave save resumes with that wave landed once")
	t.check(field.release_wave() and resumed.release_wave() and field.land(0.45) == resumed.land(0.45)
		and field.remaining == resumed.remaining and field.held_count == resumed.held_count,
		"the next wave keeps its landing order and counts")
