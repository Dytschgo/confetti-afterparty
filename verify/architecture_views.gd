extends SceneTree

const Venue = preload("res://game/venue.gd")
const VIEWS := [
	{
		"entry": [Vector3(0,1.64,6.7), Vector3(0,1.2,-9)],
		"reverse": [Vector3(0,1.64,-7.8), Vector3(0,1.2,7.8)],
		"pendant": [Vector3(-3.3,1.64,4.4), Vector3(-5,4.95,5.2)],
		"windows": [Vector3(-4.9,1.64,2.4), Vector3(-8.84,2.35,-0.6)],
		"sill": [Vector3(-7.85,1.64,-2), Vector3(-9.5,2.03,-2.19)],
		"booth": [Vector3(3.85,1.61,4.1), Vector3(6.5,0.72,3.5)],
		"table": [Vector3(5.27,1.3,3.55), Vector3(5.83,0.96,3.3)],
		"station": [Vector3(-3.15,1.64,2.2), Vector3(-5.7,1.33,6)],
		"reception": [Vector3(-3.7,1.72,-5.3), Vector3(-4.65,1.5,-8.75)],
		"doors": [Vector3(-1.5,1.7,-5.45), Vector3(0,1.6,-9.65)],
	},
	{
		"club": [Vector3(0,1.64,7.9), Vector3(0,1.4,-9)],
		"club-reverse": [Vector3(0,1.64,-7.5), Vector3(0,1.3,7.9)],
		"club-mounts": [Vector3(1.8,2.2,2.7), Vector3(0,4.60,-1.0)],
		"ball-mount": [Vector3(0.86,4.01,0.08), Vector3(0,5.02,-1.0)],
		"neon-mount": [Vector3(3.75,4.57,-4.62), Vector3(3.4,5.18,-5.2)],
		"fan": [Vector3(7.05,1.64,-7.03), Vector3(8.6,1.35,-8.92)],
		"fan-motor": [Vector3(10.15,1.65,-9.88), Vector3(8.6,1.35,-8.92)],
		"skate": [Vector3(-7.59,2.04,5.74), Vector3(-7.92,1.86,6.51)],
		"remote": [Vector3(6.09,0.67,-4.73), Vector3(6.5,0.13,-5.5)],
		"stage": [Vector3(0.6,1.65,-3.2), Vector3(0,2.03,-9.9)],
		"lounge": [Vector3(7,1.64,6.1), Vector3(10.4,0.86,4.4)],
	}
]

func _initialize() -> void:
	if DisplayServer.get_name() != "Windows" or not OS.get_cmdline_user_args().has("--native-window") or not ProjectSettings.get_setting("display/window/size/no_focus", false) or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	run.call_deferred()

func run() -> void:
	var folder := ""
	var low := OS.get_cmdline_user_args().has("--low")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			folder = arg.trim_prefix("--out=")
	if not DirAccess.dir_exists_absolute(folder) or not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS) or not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH):
		quit(2)
		return
	FileAccess.open(folder.path_join("window-ready"), FileAccess.WRITE).store_string(str(OS.get_process_id()))
	root.msaa_3d = Viewport.MSAA_2X if low else Viewport.MSAA_4X
	var camera := Camera3D.new()
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#183134")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#f5e0c9")
	environment.ambient_light_energy = 0.58
	world.environment = environment
	root.add_child(world)
	root.add_child(camera)
	camera.fov = 77.0
	camera.near = 0.05
	camera.current = true
	var spotlight := SpotLight3D.new()
	camera.add_child(spotlight)
	spotlight.light_color = Color("#ffefd2")
	spotlight.light_energy = 0.34
	spotlight.spot_range = 7.0
	spotlight.spot_angle = 54
	spotlight.visible = not low
	for index in VIEWS.size():
		var room := Venue.new()
		root.add_child(room)
		room.build(index)
		if index == 1:
			room.remote_display.show()
			room.relic_display.show()
		room.accent_lights.visible = not low
		for key in VIEWS[index]:
			camera.position = VIEWS[index][key][0]
			camera.look_at(VIEWS[index][key][1])
			await process_frame
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(folder.path_join(key+".png")) != OK:
				quit(1)
				return
		room.free()
	FileAccess.open(folder.path_join("window-closing"), FileAccess.WRITE).store_string("done")
	quit(0)
