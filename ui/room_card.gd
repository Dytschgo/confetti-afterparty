extends CanvasLayer

## The camera tour and settling frames are over. Start a timed entrance now.
signal uncovering
## The way from one room to the next. A moving card covers the change: it reads
## the next room's files one at a time, lets go of the old room, waits while the
## new one builds itself in small steps, draws it once from every side and opens.
##
## The halls call `await beat(...)` between steps. Without a card on screen
## (tests, the first start) a beat does nothing and the room builds in one go.
const Kit = preload("res://ui/ui_theme.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const Assets = preload("res://ui/room_assets.gd")
const Options = preload("res://game/options.gd")
const Mould = preload("res://game/scale/maps/mould.gd")
const WORKS := 11
## The scripts of the valley and the fight. As one file with the scene they held
## the card still for half a second, so they are read one after another.
const SCRIPTS := [
	"res://game/factory/boss/boss_meshes.gd", "res://game/factory/boss/boss_score.gd",
	"res://game/factory/boss/boss_audio.gd", "res://game/factory/boss/boss_ultra_manager.gd",
	"res://game/factory/boss/cleaner_rig.gd", "res://game/factory/boss/proprietor_rig.gd",
	"res://game/factory/boss/boss_hud.gd", "res://game/factory/valley/workshop.gd",
	"res://game/factory/valley/mill.gd", "res://game/factory/valley/citadel.gd",
	"res://game/factory/valley/valley_architecture.gd", "res://game/factory/valley/valley_paper.gd",
	"res://game/factory/valley/valley_hud.gd", "res://game/factory/valley/valley_scene.gd",
	"res://game/factory/boss/boss_scene.gd", "res://game/factory/boss/boss_scene.tscn",
]
const FIGHT := 12
const HOTEL := "res://main.tscn"
const HALL := "res://game/scale/grand_tour.tscn"
const FACTORY := "res://game/factory/factory_host.tscn"
const SLICE_USEC := 9000
## What the card says, and the colour of its light.
const TEXT := {
	0: ["Hotel Lobby", "Everything starts at the front desk.", "e7b35a"],
	1: ["The After Hours", "The music stopped. The paper stayed.", "c77dff"],
	2: ["Sunrise Ballroom", "Three paintings want their wall back.", "ffb36b"],
	3: ["Winter Garden", "Spring is somewhere under all of this.", "8fd3ff"],
	4: ["Ocean Terminal", "The liner sails once the floor is clear.", "4fd0c8"],
	5: ["Neon Arena", "Last night's crowd left all of this.", "ff5fa8"],
	6: ["Orbital Pavilion", "Up here even the mess floats.", "9d8cff"],
	7: ["Aurora Grand Finale", "The biggest party had the biggest floor.", "7dffcf"],
	8: ["Ember Foundry", "Three seals keep the forge asleep.", "ff7a3c"],
	9: ["Tidal Observatory", "Watch the whales. Watch the pumps.", "3fb7ff"],
	10: ["Midnight Express", "One train, one platform, too much paper.", "f1b23c"],
	WORKS: ["Confetti Works", "This is where all of it was made.", "ff6a5a"],
	FIGHT: ["The Proprietor", "He made the mess. Now he wants a word.", "f05a4a"],
}

static var live: CanvasLayer
## When each step of a room was reached, for the measurements.
static var marks: Array = []
static var _kept := {}        # files read ahead: path -> resource
static var _reading := ""
static var _ahead: Array[String] = []
static var _ahead_room := -1
static var _wanted := {}      # models to fetch: path -> mesh names
static var _files := []
static var _meshes: Array[Mesh] = []

var _face: Control
var _held: Node
var _leaving: Node
var _page: Script
var _since := 0
var _taken := -1 # This picture belongs to a step from elsewhere.
var _progress := 0.0
var _shown := 0.0
var _fade_out := 0.0
var _elapsed := 0.0
var _still := false
var _close_asked := false
var _saved := Callable()
var _failed := Callable()


# --- For the rooms ------------------------------------------------------------

## True when a change of room now would get a card.
static func comes(tree: SceneTree) -> bool:
	return live == null and (DisplayServer.get_name() != "headless" or tree.has_meta("room_card"))


## Goes to another scene behind the card of `room`. `saved` waits for the save
## of the journey, one picture at a time, and says whether it worked. If not,
## the old room comes back and `failed` tells the player.
static func go(tree: SceneTree, path: String, room: int, saved := Callable(), failed := Callable()) -> void:
	if not comes(tree):
		tree.change_scene_to_file.call_deferred(path)
		return
	live = new()
	live._still = Options.reduced
	live._saved = saved
	live._failed = failed
	tree.root.add_child(live)
	live._change.call_deferred(path, room)


## Rebuilds the scene that is open, behind the card of `room`.
static func cover(tree: SceneTree, scene: Node, room: int, work: Callable, saved := Callable(), failed := Callable()) -> void:
	if not comes(tree):
		work.call()
		return
	live = new()
	live._still = Options.reduced
	live._saved = saved
	live._failed = failed
	tree.root.add_child(live)
	live._rebuild.call_deferred(scene, room, work)


## A step of the building is done. Lets the card draw when it is time.
## `now` draws in any case, for when a long step follows.
static func beat(label: String, now := false) -> void:
	marks.append([label, Time.get_ticks_usec()])
	if live and live._held == null:
		# The hotel builds its next room in place. Its rail fills step by step.
		live._progress = minf(0.9, live._progress + 0.06)
	if live and (now or Time.get_ticks_usec() - live._since > SLICE_USEC):
		await live._draw_once()


## The next picture for one heavy step from elsewhere, such as the shop that gets
## ready behind the card. The building of the room skips that picture: both in
## one made the card stand still for a tenth of a second.
static func turn(tree: SceneTree) -> void:
	if live and not is_instance_valid(live._leaving):
		live._taken = Engine.get_process_frames() + 1
	await tree.process_frame


## Pass the script on without building another page in the departing room.
static func leaving(page: Node, script: Script = null) -> bool:
	if live and is_instance_valid(live._leaving) and live._leaving.is_ancestor_of(page):
		if script:
			live._page = script
		return true
	return false


static func covered() -> bool:
	return live and live._face.modulate.a == 1.0


## The room builds itself in steps from here. Nothing in it runs until then.
static func hold(host: Node) -> void:
	if live:
		live._held = host
		host.process_mode = Node.PROCESS_MODE_DISABLED


static func loaded(host: Node) -> void:
	if live and live._held == host:
		live._held = null


## The window was closed while a room is being built. A half built room can
## neither save nor end cleanly, so the request waits until the card opens.
## Everything was saved before the card came.
static func busy() -> bool:
	return live != null


## Builds off the tree beside the picture. Without a card it simply runs.
static func aside(work: Callable, draw_between := false) -> void:
	if live == null:
		work.call()
		return
	Mould.serving = true
	# What the main thread fetches stays until the building thread is done with it.
	var own := not Mould.holding()
	Mould.hold()
	var task := WorkerThreadPool.add_task(work, true, "Room")
	while not WorkerThreadPool.is_task_completed(task):
		# The renderer answers a building thread only between frames. Give it
		# most of each frame, or a hall with many meshes waits for hundreds.
		# A few expensive shaders do better with a draw between requests.
		if draw_between:
			Mould.serve()
			await live._draw_once()
		elif Time.get_ticks_usec() - live._since < SLICE_USEC:
			var until: int = live._since + 2 * SLICE_USEC
			if not Mould.serve(until) and not _fetch_next(until):
				RenderingServer.force_sync()
				OS.delay_usec(60)
		else:
			await live._draw_once()
	WorkerThreadPool.wait_for_task_completion(task)
	Mould.serving = false
	if own:
		Mould.let_go()


## Lists the models `room` is poured from. The main thread fetches them while
## the building thread is busy, so the two seldom wait for each other.
static func models(room: int) -> void:
	_wanted = Assets.MODELS.get(room, {}) if live else {}
	_files = _wanted.keys()
	_meshes.clear()


## Fetches one listed model. False when there is nothing left to fetch.
static func _fetch_next(until: int) -> bool:
	if _meshes.is_empty():
		if _files.is_empty():
			return false
		var path: String = _files.pop_front()
		# Read from the file's list of nodes. Making the nodes here could meet
		# the building thread making the same ones.
		var kit := (load(path) as PackedScene).get_state()
		for node in kit.get_node_count():
			for k in kit.get_node_property_count(node):
				var mesh := kit.get_node_property_value(node, k) as Mesh if kit.get_node_property_name(node, k) == &"mesh" else null
				if mesh and mesh.resource_name in _wanted[path]:
					_meshes.append(mesh)
		return true
	if Mould.of(_meshes.front(),false,until):
		_meshes.pop_front()
	return true


## Gets the effects of these skills ready, a step per picture. All six at once
## took 0.7 s, so the card stood still on the way to the Works.
static func casts(tree: SceneTree, skills: Array) -> void:
	if live == null:
		Skills.prepare_casts(tree, skills)
		return
	for id: String in skills:
		var job := Skills.plan_cast(tree, id)
		if job == null:
			continue
		Skills.pending_casts(tree).erase(job)
		job.prefetch()
		while not job.advance(tree):
			await live._draw_once()
		await beat("cast " + id, true)


## Reads the files of `room` while the player still cleans this one. One file
## at a time, and never beside the skills' own reader: the engine has crashed
## with several models read at once.
static func prepare(tree: SceneTree, room: int) -> void:
	if _ahead_room == room or (DisplayServer.get_name() == "headless" and not tree.has_meta("room_card")):
		return
	_ahead_room = room
	_kept.clear()
	_ahead.assign(Assets.LIST.get(room, []))
	# The Works bring every script of the valley and the fight along. Read beside
	# play they cost a frame of 90 ms, so they wait for the card.
	if room >= WORKS and not live:
		_ahead.assign(_ahead.filter(func(path: String) -> bool: return path.get_extension() not in ["gd","tscn"]))
	if room < WORKS or live:
		_ahead.append(HOTEL if room < 2 else (HALL if room < WORKS else FACTORY))
	if not tree.process_frame.is_connected(_read_on):
		tree.process_frame.connect(_read_on)


## Before the game closes: nothing more is asked for, and the file being read
## is taken in. Left open, the engine reports it as lost.
static func rest(tree: SceneTree) -> void:
	_ahead.clear()
	if tree.process_frame.is_connected(_read_on):
		tree.process_frame.disconnect(_read_on)
	if not _reading.is_empty():
		ResourceLoader.load_threaded_get(_reading)
		_reading = ""
	_kept.clear()
	_ahead_room = -1


static func _read_on() -> void:
	if not _reading.is_empty():
		if ResourceLoader.load_threaded_get_status(_reading) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_kept[_reading] = ResourceLoader.load_threaded_get(_reading)
		_reading = ""
	if Skills.reading():
		return
	while not _ahead.is_empty():
		var path: String = _ahead.pop_front()
		if ResourceLoader.has_cached(path):
			_kept[path] = load(path)
		elif ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			_reading = path
			return


# --- The change ---------------------------------------------------------------

func _init() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and live == self:
		_close_asked = true


func _ready() -> void:
	# The Works let the engine quit by itself. Not while they are being built.
	get_tree().auto_accept_quit = false
	_face = Control.new()
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_STOP
	_face.modulate.a = 0.0
	add_child(_face)


func _draw_once() -> void:
	await get_tree().process_frame
	# A page can already have booked the following picture too.
	while Engine.get_process_frames() <= _taken:
		await get_tree().process_frame
	_since = Time.get_ticks_usec()


func _show(room: int) -> void:
	var face := Face.new(TEXT[room], _still)
	face.card = self
	_face.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _rebuild(scene: Node, room: int, work: Callable) -> void:
	_show(room)
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	await _fade_in()
	marks.append(["card", Time.get_ticks_usec()])
	_progress = 0.3
	if not await _is_saved():
		_give_up(scene)
		return
	marks.append(["saved", Time.get_ticks_usec()])
	# Nobody sees the old room behind the card, so nobody waits for its pictures.
	scene.hide()
	await work.call()
	scene.show()
	await _open(scene)


func _is_saved() -> bool:
	return not _saved.is_valid() or await _saved.call()


## The save did not work: the old room is still there and goes on.
func _give_up(old: Node) -> void:
	old.process_mode = Node.PROCESS_MODE_INHERIT
	live = null
	if _failed.is_valid():
		_failed.call()
	if _close_asked:
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_fade_out = 0.2


func _change(path: String, room: int) -> void:
	var tree := get_tree()
	_show(room)
	var old := tree.current_scene
	_leaving = old
	if old:
		old.process_mode = Node.PROCESS_MODE_DISABLED
	await _fade_in()
	marks.append(["card", Time.get_ticks_usec()])
	prepare(tree, room)
	if room >= WORKS:
		var rest := _ahead.duplicate()
		_ahead.assign(SCRIPTS)
		_ahead.append_array(rest)
	if path not in _ahead and path != _reading and path not in _kept:
		_ahead.append(path)
	var all := maxf(1.0, _ahead.size())
	while not _ahead.is_empty() or not _reading.is_empty():
		_progress = 0.5 * (1.0 - _ahead.size() / all)
		await _draw_once()
	marks.append(["files", Time.get_ticks_usec()])
	if not await _is_saved():
		_give_up(old)
		return
	marks.append(["saved", Time.get_ticks_usec()])
	if is_instance_valid(old):
		await _let_go(old)
	marks.append(["old gone", Time.get_ticks_usec()])
	_progress = 0.55
	await _draw_once()
	var source := load(path) as PackedScene
	var scene: Node = source.instantiate()
	if path == HALL:
		# Every hall uses this same tiny scene. Keep its template cached
		# while the hall is live so travelling again does not immediately
		# start another threaded read of the scene we just opened.
		scene.set_meta(&"hall_template", source)
	marks.append(["scene", Time.get_ticks_usec()])
	await _draw_once()
	tree.root.add_child(scene)
	tree.current_scene = scene
	marks.append(["ready", Time.get_ticks_usec()])
	while _held:
		_progress = move_toward(_progress, 0.9, 0.01)
		await _draw_once()
	_kept.clear()
	_ahead_room = -1
	await _open(scene)


func _open(scene: Node) -> void:
	_progress = 0.92
	await _look_round(scene)
	scene.process_mode = Node.PROCESS_MODE_INHERIT
	marks.append(["drawn", Time.get_ticks_usec()])
	_progress = 1.0
	# Open once the room runs smoothly.
	var calm := 0
	for i in 40:
		var before := Time.get_ticks_usec()
		await _draw_once()
		calm = calm + 1 if Time.get_ticks_usec() - before < 40000 else 0
		if calm >= 3:
			break
	live = null
	uncovering.emit()
	get_tree().auto_accept_quit = scene.scene_file_path == FACTORY
	if _close_asked:
		# The same way the engine asks.
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
		if get_tree().auto_accept_quit:
			get_tree().quit()
	_fade_out = 0.28


## The first picture of a hall makes the graphics card prepare its materials.
## That happens here, in every direction, not while the player turns round.
func _look_round(scene: Node) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not scene.is_ancestor_of(camera):
		await _draw_once()
		return
	var pose := camera.transform
	for i in 6:
		await _draw_once()
		if not is_instance_valid(camera):
			return
		camera.transform = pose * Transform3D(Basis(Vector3.UP, TAU * (i + 1) / 6.0), Vector3.ZERO)
	camera.transform = pose
	await _draw_once()


## A whole hall at once takes a tenth of a second to free. Take it apart.
func _let_go(old: Node) -> void:
	var tree := get_tree()
	tree.current_scene = null
	if old.is_inside_tree():
		old.get_parent().remove_child(old)
	await _draw_once()
	old.free()
	await _draw_once()


func _fade_in() -> void:
	const SECONDS := 0.16
	var at := 0.0
	while at < SECONDS:
		await _draw_once()
		at += minf(get_process_delta_time(), 0.05)
		_face.modulate.a = smoothstep(0.0, SECONDS, at)


func _process(delta: float) -> void:
	_shown = lerpf(_shown, _progress, 1.0 - exp(-6.0 * delta))
	# Once the scene is playable, a window close can be the last frame.
	# The outgoing card owns the fade, with no suspended scene change.
	if _fade_out > 0.0:
		_elapsed += minf(delta, 0.05)
		_face.modulate.a = 1.0 - smoothstep(0.0, _fade_out, _elapsed)
		if _elapsed >= _fade_out:
			queue_free()


## Quiet rays, a few falling scraps, the name and one line.
class Face extends Control:
	const SCRAPS := 46
	var card
	var words: Array
	var still: bool
	var light: Color
	var time := 0.0
	var _scraps: Array[Vector4] = []
	var _name: Font = Kit.font(700, false, 3)
	var _line: Font = Kit.font(500)

	func _init(text: Array, calm: bool) -> void:
		words = text
		still = calm
		light = Color(text[2])
		mouse_filter = MOUSE_FILTER_IGNORE
		var random := RandomNumberGenerator.new()
		random.seed = 11
		for i in SCRAPS:
			_scraps.append(Vector4(random.randf(), random.randf(), random.randf_range(0.35, 1.0), random.randf() * TAU))

	func _process(delta: float) -> void:
		time += minf(delta, 0.05)
		queue_redraw()

	func _draw() -> void:
		var whole := Rect2(Vector2.ZERO, size)
		draw_rect(whole, Kit.SHADE)
		var mid := Vector2(size.x * 0.5, size.y * 0.47)
		var turn := 0.0 if still else time * 0.05
		var reach := size.length() * 0.6
		for i in 28:
			var a := turn + TAU * i / 28.0
			var b := a + TAU / 56.0
			draw_polygon(PackedVector2Array([mid, mid + Vector2.from_angle(a) * reach, mid + Vector2.from_angle(b) * reach]),
					PackedColorArray([Color(light, 0.0), Color(light, 0.075), Color(light, 0.075)]))
		if not still:
			for s in _scraps:
				var y := fposmod(s.y + time * 0.07 * s.z, 1.1) - 0.05
				var x := s.x + 0.012 * sin(time * 1.1 * s.z + s.w)
				var half := Vector2(5.5, 9.0) * s.z
				half.x *= 0.25 + 0.75 * absf(cos(time * 1.7 * s.z + s.w))
				draw_set_transform(Vector2(x, y) * size, s.w + time * 0.5 * s.z)
				draw_rect(Rect2(-half, half * 2.0), Color(light if s.w < 3.6 else Kit.IVORY, 0.16 + 0.34 * s.z))
			draw_set_transform(Vector2.ZERO)
		# The words come once the door's own lettering behind the card is gone.
		var ink := smoothstep(0.88, 1.0, modulate.a)
		var px := 62
		var title := String(words[0]).to_upper()
		while px > 30 and _name.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > size.x - 160:
			px -= 2
		var wide := _name.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_string(_name, Vector2(mid.x - wide * 0.5, mid.y + px * 0.34).round(), title, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(Kit.IVORY, ink))
		var rail := clampf(wide, 420.0, 760.0)
		var y := mid.y + px * 0.34 + 34.0
		# The rail fills with real progress. Its light keeps moving along it.
		draw_rect(Rect2(mid.x - rail * 0.5, y, rail, 3), Color(Kit.IVORY, 0.16))
		var filled: float = rail * clampf(card._shown, 0.02, 1.0)
		draw_rect(Rect2(mid.x - rail * 0.5, y, filled, 3), light)
		if not still:
			var glint := fposmod(time * 0.7, 1.0) * filled
			draw_rect(Rect2(mid.x - rail * 0.5 + maxf(0.0, glint - 26.0), y, minf(glint, 26.0), 3), Color(Kit.IVORY, 0.85))
		for side in [-1.0, 1.0]:
			var tip := Vector2(mid.x + side * (rail * 0.5 + 16.0), y + 1.5)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -6), tip + Vector2(6, 0), tip + Vector2(0, 6), tip + Vector2(-6, 0)]), light)
		var line_wide := _line.get_string_size(words[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		draw_string(_line, Vector2(mid.x - line_wide * 0.5, y + 48.0).round(), words[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(Kit.IVORY, 0.86 * ink))
