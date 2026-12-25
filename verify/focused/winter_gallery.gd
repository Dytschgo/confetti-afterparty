extends "res://verify/focused/room_gallery.gd"
## Close views of the Winter Garden props from fixed cameras, paper and tool
## hidden. Same launch as room_gallery.gd without --room; --only=<text>,... picks
## views by name and --low builds the low graphics room.
const VIEWS := {
	"rockery_east": [Vector3(10.6, 1.64, -9.2), Vector3(6.6, 3.2, -9.9), 70.0],
	"rockery_west": [Vector3(2.7, 1.64, -8.6), Vector3(6.5, 3.3, -9.8), 72.0],
	"rockery_south": [Vector3(8.9, 1.64, -4.9), Vector3(6.5, 3.6, -9.8), 72.0],
	"rockery_north": [Vector3(7.0, 1.64, -15.6), Vector3(6.6, 3.2, -9.9), 72.0],
	"rockery_close": [Vector3(8.95, 1.64, -10.4), Vector3(6.6, 2.1, -9.9), 75.0],
	"citrus": [Vector3(17.0, 1.64, -2.75), Vector3(17.0, 1.95, -0.5), 68.0],
	"citrus_close": [Vector3(16.35, 1.64, -2.1), Vector3(15.98, 2.0, -0.71), 60.0],
	"kiosk_counter": [Vector3(-18.5, 1.64, 1.75), Vector3(-18.5, 1.5, -0.4), 72.0],
	"kiosk_corner": [Vector3(-14.6, 1.64, 2.0), Vector3(-18.3, 1.9, -0.4), 70.0],
	"kiosk_east": [Vector3(-14.7, 1.64, -0.48), Vector3(-18.3, 1.55, -0.48), 65.0],
	"kiosk_west": [Vector3(-21.9, 1.64, -2.2), Vector3(-18.6, 1.9, -0.4), 72.0],
	"plants": [Vector3(-9.0, 1.64, 3.1), Vector3(-7.0, 0.85, 3.1), 60.0],
	"plants_close": [Vector3(-8.95, 1.3, 2.2), Vector3(-7.9, 0.85, 1.6), 55.0],
	"ivy": [Vector3(9.6, 1.64, 1.6), Vector3(9.6, 4.6, 0.6), 60.0],
	"cherry_under": [Vector3(-2.6, 1.64, -2.0), Vector3(-2.9, 4.1, -5.0), 78.0],
	"cherry_ring": [Vector3(-6.0, 1.64, -4.0), Vector3(-2.8, 4.7, -5.2), 72.0],
	"cherry_far": [Vector3(-0.6, 1.64, 4.6), Vector3(-2.8, 4.2, -5.3), 66.0],
	"lantern": [Vector3(-2.4, 1.64, -2.0), Vector3(-1.95, 0.85, -3.6), 45.0],
	"globes": [Vector3(-18.5, 1.64, 1.2), Vector3(-18.5, 2.35, -0.48), 62.0],
	"globe_vault": [Vector3(10.0, 1.64, -4.6), Vector3(11.58, 4.78, -4.22), 40.0],
	"pool": [Vector3(5.2, 1.64, -2.6), Vector3(5.9, 0.4, -5.6), 72.0],
	"pool_side": [Vector3(3.7, 1.75, -6.6), Vector3(6.1, 0.4, -6.6), 72.0],
	"pool_north": [Vector3(5.0, 1.75, -14.0), Vector3(6.6, 0.5, -11.9), 72.0],
	"press_front": [Vector3(-3.1, 1.64, 2.3), Vector3(-3.1, 1.25, 0.0), 62.0],
	"press_left": [Vector3(-5.2, 1.64, 1.2), Vector3(-3.1, 1.25, 0.0), 62.0],
	"press_right": [Vector3(-0.9, 1.64, 1.1), Vector3(-3.1, 1.25, 0.0), 62.0],
	"press_back": [Vector3(-2.6, 1.64, -1.9), Vector3(-3.1, 1.25, 0.0), 62.0],
	"spring_south": [Vector3(0.7, 1.64, 6.2), Vector3(-0.1, 0.1, 4.5), 62.0],
	"spring_west": [Vector3(-12.0, 1.64, 0.6), Vector3(-13.3, 0.1, -0.6), 62.0],
	"spring_east": [Vector3(11.9, 1.64, 0.7), Vector3(13.1, 0.1, -0.6), 62.0],
	"spring_north": [Vector3(5.4, 1.64, -14.6), Vector3(6.6, 0.1, -15.6), 62.0],
	"lookout_sign": [Vector3(2.0, 1.64, -4.6), Vector3(3.6, 3.6, -10.6), 70.0],
	"lookout_far": [Vector3(0.8, 1.64, 2.0), Vector3(3.2, 3.2, -10.6), 60.0],
	"icicles": [Vector3(6.0, 1.64, 0.5), Vector3(10.8, 4.6, -1.5), 72.0],
	"rails": [Vector3(-11.4, 1.64, 3.6), Vector3(-13.6, 0.7, 2.9), 62.0],
	"channel": [Vector3(1.4, 1.64, 5.4), Vector3(-1.9, 0.1, 1.9), 72.0],
	"plaza": [Vector3(1.6, 1.64, 3.6), Vector3(-3.1, 0.9, -1.4), 78.0],
	"start": [Vector3(0, 1.64, 8.4), Vector3(0, 2.0, -4.0), 78.0],
	"wide_west": [Vector3(0.5, 1.64, -1.0), Vector3(-18, 2.0, -0.5), 78.0],
	"wide_falls": [Vector3(0.5, 1.64, -2.0), Vector3(8.0, 2.6, -9.0), 78.0],
	"wide_east": [Vector3(9.0, 1.64, 4.0), Vector3(18, 2.0, -1.0), 78.0],
}
var only: PackedStringArray = []
## Springs open, jars pressed, cherry in bloom. --works=7,1,0
var state: Array = []
## Real paper and a chosen share of it, for steam and heaps.
var paper := false


func _initialize() -> void:
	room = 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
		if a.begins_with("--works="): state = Array(a.trim_prefix("--works=").split(",")).map(func(n): return float(n) if "." in n else int(n))
		if a == "--paper": paper = true
	super()
	room = 3


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(2.0)
	_unpause()
	await _wait(0.6)
	if not state.is_empty():
		var works = game.press.works
		var thaw = game.room.map_view.thaw
		works.pressed = state[1]
		for i in 4:
			if state[0] & (1 << i):
				works.open |= 1 << i
				thaw.wake(i)
		if state[2]:
			works.bloomed = true
			thaw.bloom()
		for i in 4:
			if state[1] & (1 << i):
				thaw.sip(i)
			if state[0] & (1 << i):
				works._flow[i] = 1.0
				works._unfold[i] = 1.0
		thaw._bare = 0.22*[0,1,2,3,4][String.num_int64(state[0],2).count("1")]
		for i in 120:
			thaw.step(0.1)
			works._advance(0.1)
			game.room.map_view.advance(0.1)
		if state.size() > 3:
			# --works=15,7,0,3,0.4 shows juice 3 pressed four tenths of the way.
			works.pressing = state[3]
			works._near = true
			works.work = state[4]
			works._pour = 1.0
		works._pose(0.01)
	game.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if game.tool is Node3D:
		game.tool.visible = false
	for layer in game.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	var camera := Camera3D.new()
	camera.near = 0.05
	if not paper:
		if not state.is_empty() and state[0]:
			# The petals lie where the floor reads as swept.
			game.field.remaining.fill(0)
			game.room.map_view.thaw.sweep(game.field,true)
		camera.cull_mask &= ~game.view.PAPER_LAYER
	camera.far = 400.0
	root.add_child(camera)
	camera.make_current()
	for label: String in VIEWS:
		if not only.is_empty() and not Array(only).any(func(part): return part in label):
			continue
		var view: Array = VIEWS[label]
		camera.fov = view[2]
		camera.look_at_from_position(view[0], view[1])
		for i in 6:
			await process_frame
		print("GALLERY view=%s draws=%d prims=%d" % [label,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		await _shot(label)
	quit()
