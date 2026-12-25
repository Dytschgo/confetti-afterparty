extends SceneTree
## Close views of the hotel models, taken in the running game. Needs the renderer:
##   python scripts/gpu_run.py -- --script res://verify/focused/hotel_gallery.gd -- \
##     --save-dir=<empty dir> --out=<dir> --room=<0..10> [--drives] [--finds] [--low]
## Each picture is an offscreen view of the live world, so nothing moves the
## player and the paper and HUD stay out. --drives shows the held vacuum with
## the stock motor and all nine machines, --finds the three prize reveal cards.
const Boost = preload("res://game/scale/boost_art.gd")
const Passage = preload("res://game/scale/service_passage.gd")
# Label, eye, target, vertical field of view. The door views are door-local.
const VIEWS := {
	0: [["prizes", Vector3(1.95, 2.4, 8.5), Vector3(1.55, 2.53, 9.7), 50.0],
		["prizes_front", Vector3(1.51, 2.0, 8.2), Vector3(1.51, 2.5, 9.7), 40.0]],
	1: [["sign", Vector3(0, 2.6, -4.2), Vector3(0, 3.62, -10.5), 50.0],
		["sign_side", Vector3(2.6, 1.7, -6.4), Vector3(0.6, 3.7, -10.5), 50.0]],
	2: [["skyline", Vector3(-7.4, 1.7, -1.8), Vector3(-13, 3.0, -1.8), 60.0],
		["skyline_north", Vector3(-6.4, 1.8, 0), Vector3(-7.6, 4.2, -11), 50.0],
		["skyline_sun", Vector3(0, 1.7, 7), Vector3(0, 5.6, -11), 62.0],
		["skyline_south", Vector3(2, 1.7, 3), Vector3(3.6, 3.6, 11), 62.0],
		["chandelier", Vector3(1.8, 1.7, 3.9), Vector3(0, 6.85, 0), 40.0],
		["chandelier_row", Vector3(0, 1.7, 9.4), Vector3(0, 6.6, 0), 52.0],
		["chandelier_gallery", Vector3(16.25, 1.7, 2.4), Vector3(16.25, 5.75, 0), 42.0],
		["wall", Vector3(16.0, 1.7, 0.9), Vector3(19.5, 3.2, 0), 74.0],
		["wall_front", Vector3(14.2, 1.7, 0), Vector3(19.5, 2.95, 0), 62.0],
		["wall_close", Vector3(17.5, 2.3, 1.3), Vector3(19.4, 3.9, 0.1), 52.0],
		["gallery", Vector3(16.6, 1.7, 9.2), Vector3(16.6, 2.6, 0), 70.0]],
}
const DOOR_VIEWS := [["front", Vector3(0, 1.64, 3.5), Vector3(0, 1.95, 0), 68.0],
	["close", Vector3(-0.55, 1.62, 1.55), Vector3(0.35, 1.62, 0.1), 62.0],
	["side", Vector3(-2.2, 1.64, 1.5), Vector3(-1.1, 2.0, 0.1), 74.0],
	["head", Vector3(1.0, 1.64, 1.8), Vector3(0.2, 3.3, 0.1), 60.0]]
var out := ""
var save := ""
var room := 0
var drives := false
var finds := false
var low := false
var game: Node
var frame := SubViewport.new()
var lens := Camera3D.new()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--save-dir="): save = a.trim_prefix("--save-dir=")
		elif a.begins_with("--room="): room = int(a.trim_prefix("--room="))
		elif a == "--drives": drives = true
		elif a == "--finds": finds = true
		elif a == "--low": low = true
	if out.is_empty() or save.is_empty():
		push_error("hotel_gallery needs --out and --save-dir")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	_run.call_deferred()


func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


func _prepare():
	var profile = load("res://game/campaign.gd").new()
	profile.open(save, true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819, profile.hotel_path)
	profile.check_hotel(hotel)
	var j = load("res://game/campaign/journey.gd").new()
	j.collection = true
	j.open(profile, hotel)
	j.begin()
	j.visited = 2047
	j.kit.cash = 475000000
	j.kit.buy("vacuum")
	if low:
		hotel.settings["low_graphics"] = true
	j._select(room)
	return j


## Render the live world from any eye, cropped by the field of view alone.
func _shot(label: String, at: Transform3D, fov: float, near := 0.02) -> void:
	lens.global_transform = at
	lens.fov = fov
	lens.near = near
	frame.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	frame.get_texture().get_image().save_png(out.path_join("room%02d_%s.png" % [room, label]))
	print("GALLERY room=%d view=%s draws=%d prims=%d" % [room, label,
			frame.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			frame.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])
	frame.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _look(label: String, from: Vector3, to: Vector3, fov: float) -> void:
	await _shot(label, Transform3D(Basis.IDENTITY, from).looking_at(to), fov)


# The player's own camera, turned onto the machine without moving the eye.
func _tool(label: String, eye: Camera3D, model: Node3D, part := Vector3(-0.02, 0.33, -0.06), fov := 31.0) -> void:
	var target := model.to_global(part)
	await _shot(label, eye.global_transform.looking_at(target, eye.global_basis.y), fov, 0.01)


func _run() -> void:
	var journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://main.tscn" if room < 2 else "res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	frame.size = Vector2i(1600, 1000)
	frame.msaa_3d = Viewport.MSAA_4X
	frame.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(frame)
	frame.add_child(lens)
	lens.current = true
	await _wait(2.4)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if room >= 2 and not game.playing and not game.shopping:
		game._resume()
	var eye: Camera3D = game.camera if room < 2 else game.eye
	var model := eye.find_child("Canister", true, false).get_parent() as Node3D
	if drives:
		await _drives(eye, model)
	elif finds:
		await _finds()
	else:
		await _places(eye)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit()


func _drives(eye: Camera3D, model: Node3D) -> void:
	if room < 2:
		game.tool_animation.equip_vacuum()
		await _wait(1.2)
		await _tool("first", eye, model)
		await _tool("wheel", eye, model, Vector3(-0.27, 0.16, 0.2), 15.0)
	var art: Boost = Boost.new() if room < 2 else game.upgrades
	if room < 2:
		root.add_child(art)
		art.setup(model)
	paused = true
	for rank in 9:
		art.configure(rank, mini(rank, 4) if rank < 8 else 4, [2, 1, 2], rank == 7, low)
		art.animate(2.0, false, false)
		await _tool("drive%d" % rank, eye, model)
		if rank in [3, 5, 8]:
			art.animate(1.0, true, true)
			await _tool("drive%d_boost" % rank, eye, model)
	art.star_finish(true)
	await _tool("star", eye, model)


func _finds() -> void:
	for stage: int in Passage.ROOMS:
		var service := Passage.new()
		service.setup(stage, {}, true)
		root.add_child(service)
		game.finds.service_part(service.prize_model(), service.prize, service.reward, "", 0.0, false, true)
		await _wait(1.3)
		for turn in 2:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("reveal%d_%d.png" % [stage, turn]))
			await _wait(0.8)
		game.finds.current.free()
		service.free()


func _places(eye: Camera3D) -> void:
	eye.find_child("Canister", true, false).get_parent().hide()
	for part in ["paper", "view", "packed_view"]:
		if part in game and is_instance_valid(game.get(part)) and game.get(part) is Node3D:
			game.get(part).hide()
	if room == 0:
		var earned := {}
		for id: String in game.wall.IDS:
			earned[id] = true
		game.wall.refresh(earned)
	paused = true
	for view: Array in VIEWS.get(room, []):
		await _look(view[0], view[1], view[2], view[3])
	for door: Node3D in _doors(game):
		for view: Array in DOOR_VIEWS:
			await _look("%s_%s" % [door.name, view[0]], door.to_global(view[1]), door.to_global(view[2]), view[3])


func _doors(from: Node) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for part in from.find_children("SlidingLeaf", "MeshInstance3D", true, false):
		found.append(part.get_parent())
	return found
