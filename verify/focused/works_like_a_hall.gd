extends SceneTree
## The Works must handle like the halls. Walks the real scenes with the real
## keys, first in Ember Foundry and Midnight Express, then in the Works, with
## the same machine, and compares what the player feels.
##   --headless --audio-driver Dummy --script res://verify/focused/works_like_a_hall.gd -- --save-dir=<new>
const Tests = preload("res://verify/focused/fixture.gd")
const Staged = preload("res://verify/fixtures/staged_skills.gd")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Journey = preload("res://game/campaign/journey.gd")
const DT := 1.0 / 60.0
var t := Tests.new("works-like-a-hall")
var save := Tests.arg("save-dir")
var game: Node
var eye: Camera3D


func _initialize() -> void:
	if not save.is_absolute_path() or DirAccess.dir_exists_absolute(save):
		quit(2)
		return
	_run.call_deferred()


func _journey(room: int) -> Journey:
	var folder := save.path_join(str(room))
	DirAccess.make_dir_recursive_absolute(folder)
	var profile := Campaign.new()
	profile.open(folder, true)
	var ledger := Ledger.new()
	ledger.setup(4819, profile.hotel_path)
	profile.check_hotel(ledger)
	var j := Journey.new()
	j.collection = true
	j.open(profile, ledger)
	j.begin()
	j.visited = 2047
	j.kit.cash = 475_000_000
	var target := {"vacuum": 1, "motor": 6, "bag": 8, "walk": 2, "sprint": 2, "pull": 2}
	t.check(Staged.equipment(j, target), "fit the same Motor VI build for room %d" % room)
	j._select(room)
	return j


func _key(code: Key, down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = down
	Input.parse_input_event(key)
	Input.flush_buffered_events()


## Metres over the ground in each of these steps, and the eye's own height.
func _steps(n: int) -> PackedFloat32Array:
	var way := PackedFloat32Array()
	for i in n:
		var before := eye.global_position
		game._physics_process(DT)
		var gone := eye.global_position - before
		way.append(Vector2(gone.x, gone.z).length() / DT)
	return way


func _measure() -> Dictionary:
	var seen := {}
	game.set_physics_process(false)
	_steps(90) # Settle on the paper.
	seen.fov = eye.fov
	seen.near = eye.near
	seen.smoothing = root.msaa_3d
	_key(KEY_W, true)
	var walk := _steps(20)
	seen.first = walk[0]
	seen.walk = walk[19]
	_key(KEY_SHIFT, true)
	var run := _steps(20)
	seen.sprint = run[19]
	_key(KEY_SHIFT, false)
	_key(KEY_W, false)
	var stop := _steps(3)
	seen.stop = stop[0]
	var rest := eye.global_position.y
	_key(KEY_SPACE, true)
	_steps(8)
	_key(KEY_SPACE, false)
	seen.hop = absf(eye.global_position.y - rest)
	_steps(90)
	var pip := root.find_child("AimPip", true, false) as Control
	var socket := root.find_child("AimSocket", true, false) as Control
	seen.pip = pip.size
	seen.socket = socket.size
	var hose := eye.find_child("Nozzle", true, false) as Node3D
	seen.vacuum = eye.global_transform.affine_inverse() * hose.global_position
	return seen


func _hall(room: int) -> Dictionary:
	set_meta("journey_session", _journey(room))
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 1200:
		await process_frame
		if game.is_node_ready() and game.get("playing"):
			break
		if game.is_node_ready() and i > 60 and not game.playing and not game.shopping:
			game._resume()
	eye = game.eye
	var seen := _measure()
	var here := Vector2(eye.position.x, eye.position.z)
	seen.eye = eye.position.y - game.field.footing(here)
	game.queue_free()
	await process_frame
	await process_frame
	return seen


func _works() -> Dictionary:
	set_meta("factory_launch", {"mode": "valley", "save_dir": save.path_join("10"), "confetti": 0, "journey": _journey(9), "campaign_return": true})
	var host: Node = load("res://game/factory/factory_host.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	for i in 1200:
		await process_frame
		if host._active and host._active.is_node_ready():
			break
	game = host._active
	if game._paused:
		game._pause(false)
	eye = game.camera
	var seen := _measure()
	seen.eye = eye.global_position.y - game.global_position.y - game.player_pos.y - 0.06 - game.banks.footing(game.player_pos)
	return seen


func _run() -> void:
	var halls := {"Ember Foundry": await _hall(8), "Midnight Express": await _hall(10)}
	var works := await _works()
	for name: String in halls:
		print("LIKE %s %s" % [name, halls[name]])
	print("LIKE Confetti Works %s" % works)
	for name: String in halls:
		var hall: Dictionary = halls[name]
		for what: String in ["walk", "first", "sprint", "stop", "hop", "eye", "fov", "near"]:
			t.check(absf(works[what] - hall[what]) < 0.02, "%s as in %s: %.3f and %.3f" % [what, name, works[what], hall[what]])
		t.check(works.smoothing == hall.smoothing, "the same edge smoothing as " + name)
		t.check(works.pip == hall.pip and works.socket == hall.socket, "the same aim point as %s: %s" % [name, works.pip])
		t.check(works.vacuum.distance_to(hall.vacuum) < 0.02, "the vacuum is held as in %s: %s and %s" % [name, works.vacuum, hall.vacuum])
	t.check(works.walk > 3.0 and works.sprint > works.walk + 1.0, "and the player really walked")
	t.finish(self)
