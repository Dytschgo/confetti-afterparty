extends Mesh
## A model whose corners are kept in memory. The engine stores imported models
## on the graphics card, and every look at them (surface_get_arrays, or
## SurfaceTool.append_from) waits for the card to send them back. Halls pour the
## same few parts dozens of times, so each part is fetched once and let go when
## the hall stands. This matters most behind the room card: there a thread
## builds the hall, and the card answers a thread only between two pictures.
## Pass of(mesh) to append_from: it gives exactly the same result.
static var _kept := {}
static var _partial := {} # Only the main thread reads a model in steps.
static var _lock := Mutex.new()
static var _held := false
## While the main thread serves (ui/room_card.gd), a building thread asks it
## for a missing model. It answers at once, the card only between two pictures.
static var serving := false
static var _asked_for: Array[Mesh] = []
static var _afar := {}
## Set to record which models a hall asks for (scripts/room_assets.py).
static var log_models := false
static var asked := {}
var _arrays: Array = []
var _kinds := PackedInt32Array()
var _coarse: Array[Dictionary] = []
var _distant := false

## `distant` also fetches the coarser versions an imported model shows far away.
static func of(mesh: Mesh, distant := false, until := 0) -> Mesh:
	# Primitives are computed, not fetched.
	if not mesh is ArrayMesh:
		return mesh
	_lock.lock()
	var mould: Mesh = _kept.get(mesh)
	if mould and distant and (not mould._distant or mould._arrays.size() != mesh.get_surface_count()):
		mould = null
	_lock.unlock()
	if mould:
		return mould
	if serving and OS.get_thread_caller_id() != OS.get_main_thread_id():
		var limit := Time.get_ticks_msec()+1500
		while Time.get_ticks_msec() < limit: # Past it the game is closing.
			# Ask in every round. A model can be served and let go again at the end
			# of the picture before this thread has looked: the hotel waited a
			# second and a half for each of its door parts that way.
			_lock.lock()
			mould = _kept.get(mesh)
			if mould and distant and not mould._distant:
				mould = null
			if distant:
				_afar[mesh] = true
			if not mould and not mesh in _asked_for:
				_asked_for.append(mesh)
			_lock.unlock()
			if mould:
				return mould
			OS.delay_usec(100)
	# Never wait for the card with the lock held: the main thread may want it.
	if until and not distant:
		# A court bay has nineteen surfaces. Share it only once all are in.
		mould = _partial.get(mesh)
		if not mould:
			mould = new()
		if not mould._fetch(mesh,until):
			_partial[mesh] = mould
			return null
		_partial.erase(mesh)
	else:
		mould = new()
		if distant:
			mould._fetch_all(mesh)
		else:
			mould._fetch(mesh)
	if log_models:
		asked[[mesh.resource_path.get_slice("::",0),mesh.resource_name]] = true
	_lock.lock()
	if _kept.is_empty() and not _held:
		empty.call_deferred()
	_kept[mesh] = mould
	_lock.unlock()
	return mould

## Ends a surface made here and keeps its corners, so nobody has to ask the
## card for them. Every surface of a mesh has to come this way, or none.
static func pour(tool: SurfaceTool, mesh: ArrayMesh, paint: Material) -> void:
	note(mesh,tool.commit_to_arrays(),paint)

static func note(mesh: ArrayMesh, surface: Array, paint: Material) -> void:
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surface)
	mesh.surface_set_material(mesh.get_surface_count()-1,paint)
	_lock.lock()
	if _kept.is_empty() and not _held:
		empty.call_deferred()
	var mould: Mesh = _kept.get(mesh)
	if not mould and mesh.get_surface_count() == 1:
		mould = new()
		mould._distant = true
		_kept[mesh] = mould
	if mould:
		mould._arrays.append(surface)
		mould._kinds.append(Mesh.PRIMITIVE_TRIANGLES)
	_lock.unlock()

## Main thread: fetches the model a building thread waits for, if any.
static func serve(until := 0) -> bool:
	_lock.lock()
	var mesh: Mesh = _asked_for.pop_front()
	var distant: bool = _afar.has(mesh)
	_lock.unlock()
	if mesh:
		of(mesh,distant,until)
	return mesh != null

## Between hold() and let_go() the models stay, over as many frames as it takes.
static func hold() -> void:
	_held = true

static func holding() -> bool:
	return _held

static func let_go() -> void:
	_held = false
	empty()

## One surface made up here, which never was on the card.
static func from(surface: Array) -> Mesh:
	var mould: Mesh = new()
	mould._arrays = [surface]
	mould._kinds = PackedInt32Array([Mesh.PRIMITIVE_TRIANGLES])
	return mould

## Read only: everyone in this frame shares these arrays.
static func arrays(mesh: Mesh, surface: int) -> Array:
	return of(mesh).surface_get_arrays(surface)

static func empty() -> void:
	_lock.lock()
	if not _held:
		_kept.clear()
		_partial.clear()
		_asked_for.clear()
		_afar.clear()
	_lock.unlock()

func _fetch(mesh: ArrayMesh, until := 0) -> bool:
	for i in range(_arrays.size(),mesh.get_surface_count()):
		if until and Time.get_ticks_usec() >= until:
			return false
		_arrays.append(mesh.surface_get_arrays(i))
		_kinds.append(mesh.surface_get_primitive_type(i))
	return true

## One look at the card for the corners and the coarser versions together.
func _fetch_all(mesh: ArrayMesh) -> void:
	_distant = true
	for i in mesh.get_surface_count():
		var steps := {}
		var stored := RenderingServer.mesh_get_surface(mesh.get_rid(),i)
		_arrays.append(mesh.surface_get_arrays(i))
		_kinds.append(mesh.surface_get_primitive_type(i))
		if stored.has("lods"):
			var short: bool = stored.vertex_count <= 65536
			for step: Dictionary in stored.lods:
				steps[step.edge_length] = [step.index_data,short]
		_coarse.append(steps)

static func _wide(narrow: PackedByteArray) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(narrow.size()/2)
	for i in out.size():
		out[i] = narrow.decode_u16(i*2)
	return out

## The coarser versions of a surface: edge length to corners.
func lods(index: int) -> Dictionary:
	var out := {}
	if index < _coarse.size():
		for edge: float in _coarse[index]:
			var stored: Array = _coarse[index][edge]
			out[edge] = _wide(stored[0]) if stored[1] else (stored[0] as PackedByteArray).to_int32_array()
	return out

func _get_surface_count() -> int:
	return _arrays.size()

func _surface_get_arrays(index: int) -> Array:
	return _arrays[index]

func _surface_get_primitive_type(index: int) -> int:
	return _kinds[index]

func _surface_get_array_len(index: int) -> int:
	return (_arrays[index][Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

func _surface_get_array_index_len(index: int) -> int:
	var order: Variant = _arrays[index][Mesh.ARRAY_INDEX]
	return order.size() if order else 0
