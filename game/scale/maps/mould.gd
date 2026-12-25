extends Mesh
## A model whose corners are kept in memory. The engine stores imported models
## on the graphics card, and every look at them (surface_get_arrays, or
## SurfaceTool.append_from) waits for the card to send them back. Halls pour the
## same few parts dozens of times, so each part is fetched once and let go when
## the hall stands. This matters most behind the room card: there a thread
## builds the hall, and the card answers a thread only between two pictures.
## Pass of(mesh) to append_from: it gives exactly the same result.
static var _kept := {}
static var _lock := Mutex.new()
static var _held := false
## While the main thread serves (ui/room_card.gd), a building thread asks it
## for a missing model. It answers at once, the card only between two pictures.
static var serving := false
static var _asked_for: Array[Mesh] = []
## Set to record which models a hall asks for (scripts/room_assets.py).
static var log_models := false
static var asked := {}
var _arrays: Array = []
var _kinds := PackedInt32Array()

static func of(mesh: Mesh) -> Mesh:
	# Primitives are computed, not fetched.
	if not mesh is ArrayMesh:
		return mesh
	_lock.lock()
	var mould: Mesh = _kept.get(mesh)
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
			if not mould and not mesh in _asked_for:
				_asked_for.append(mesh)
			_lock.unlock()
			if mould:
				return mould
			OS.delay_usec(100)
	# Never wait for the card with the lock held: the main thread may want it.
	mould = new()
	mould._fetch(mesh)
	if log_models:
		asked[[mesh.resource_path.get_slice("::",0),mesh.resource_name]] = true
	_lock.lock()
	if _kept.is_empty() and not _held:
		empty.call_deferred()
	_kept[mesh] = mould
	_lock.unlock()
	return mould

## Main thread: fetches the model a building thread waits for, if any.
static func serve() -> bool:
	_lock.lock()
	var mesh: Mesh = _asked_for.pop_front()
	_lock.unlock()
	if mesh:
		of(mesh)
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
		_asked_for.clear()
	_lock.unlock()

func _fetch(mesh: ArrayMesh) -> void:
	for i in mesh.get_surface_count():
		_arrays.append(mesh.surface_get_arrays(i))
		_kinds.append(mesh.surface_get_primitive_type(i))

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
