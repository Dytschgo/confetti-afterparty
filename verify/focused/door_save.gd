extends "res://verify/focused/whole_game.gd"
## A journey is saved behind the moving card. The disk refuses once: the old
## room comes back with the door open and the reason on it, nothing is lost, and
## the next try gets through. Also: the way between Lobby and After Hours never
## waits for a model in the building thread (--collection-06, real time).
const Card = preload("res://ui/room_card.gd")
const Mould = preload("res://game/scale/maps/mould.gd")

func _run() -> void:
	t.case_name = "door-save"
	if not t.check(_stage(11) and await _title(true) and await _get_to(0),"start in the Lobby of a finished route"):
		t.finish(self)
		return
	set_meta("room_card",true)
	for way: Array in [[0,1],[1,0],[0,10],[10,0]]:
		await _refused(way[0],way[1])
		if t.failures:
			break
		await _walk(way[1])
	_served()
	t.finish(self)

func _get_to(room: int) -> bool:
	var g = current_scene
	if g.journey.current != room:
		g.link.travel(room) if g.scene_file_path == VENUE else g._travel(room)
	return await _scene(HOTEL) and current_scene.journey.current == room

## By the clock: without a picture the frames of twenty seconds are over before
## the disk has written a thing.
func _until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec()+int(seconds*1000)
	while not done.call() and Time.get_ticks_msec() < end:
		await physics_frame
	return done.call()

func _press_door(room: int) -> void:
	var g = current_scene
	if g.scene_file_path == VENUE:
		g.link.travel(room)
	else:
		g._travel(room)

func _refused(here: int, there: int) -> void:
	var g = current_scene
	var j: Journey = g.journey
	var before := Facts.of(j)
	var where := "from %d to %d" % [here,there]
	# An autosave still on its way would take the stand-in below for its own.
	await _until(func() -> bool: return not j.autosaving(),20)
	# Someone else holds the save, as a second window would: by a folder.
	var claim: String = j.records.folder.path_join(j.records.CLAIM)
	var held := claim.path_join("held")
	t.check(DirAccess.make_dir_recursive_absolute(held) == OK,where+": the save is held")
	_press_door(there)
	t.check(Card.live != null,where+": the card comes at once")
	await _until(func() -> bool: return Card.live == null,20)
	DirAccess.remove_absolute(held)
	DirAccess.remove_absolute(claim)
	await _frames(3)
	t.check(Card.live == null and current_scene == g and g.process_mode == Node.PROCESS_MODE_INHERIT and g.is_visible_in_tree(),where+": the old room is back")
	t.check(j.current == here and not has_meta("journey_session"),where+": the journey never left")
	t.check(g.pages.mode == "door",where+": back at the door, on page <%s>" % g.pages.mode)
	t.check(Facts.of(j) == before,where+": nothing is lost")

func _walk(there: int) -> void:
	_press_door(there)
	var from := Time.get_ticks_msec()
	await _until(func() -> bool: return Card.live == null and current_scene != null and current_scene.is_node_ready() and current_scene.journey.current == there,30)
	var j: Journey = current_scene.journey
	var opened := Time.get_ticks_msec()-from
	# A hall writes its own first save as soon as it stands.
	await _until(func() -> bool: return not j.autosaving(),20)
	t.check(j.current == there and not j.autosaving(),"room %d opens after %d ms, saved" % [there,opened])
	var disk := Facts.open(path)
	t.check(disk != null and disk.current == there,"the save on disk stands in room %d" % there)
	await _frames(20)

## A building thread that looks late still gets its model. It used to miss one
## that was served and let go in between, and then waited 1.5 s.
func _served() -> void:
	var box := BoxMesh.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,box.get_mesh_arrays())
	Mould.serving = true
	var got := [null]
	var from := Time.get_ticks_msec()
	var task := WorkerThreadPool.add_task(func() -> void: got[0] = Mould.of(mesh))
	var missed := 0
	while not WorkerThreadPool.is_task_completed(task) and Time.get_ticks_msec()-from < 5000:
		# The end of a picture comes right after the first answer.
		if Mould.serve() and missed == 0:
			missed += 1
			Mould.empty()
	WorkerThreadPool.wait_for_task_completion(task)
	Mould.serving = false
	t.check(got[0] != null and Time.get_ticks_msec()-from < 500,"a model let go too early is asked for again (%d ms)" % (Time.get_ticks_msec()-from))
