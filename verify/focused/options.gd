extends SceneTree
## Every setting works at once and survives a restart, in all four places the
## player can open Settings. Display changes themselves need a real window:
## run it through gpu_run.py as well.
const Fixture = preload("res://verify/focused/fixture.gd")
const Options = preload("res://game/options.gd")
const Look = preload("res://game/look_motion.gd")
const Panel_ = preload("res://ui/settings_panel.gd")
var t := Fixture.new("options")
var headless := DisplayServer.get_name() == "headless"
const EDITS := {"volume": 0.4, "music_gain": 0.25, "effects_gain": 0.5, "voice_gain": 0.0, "narrator_gain": 1.0,
	"cleaner_gain": 0.5, "subtitles": false, "render_scale": 0.7, "fov": 95.0, "vsync": false, "max_fps": 120, "text_size": 1.3,
	"low_graphics": true, "reduce_motion": true, "sensitivity": 1.5, "invert_y": true}


func _initialize() -> void:
	Options.fov = Options.BASE_FOV
	if not headless:
		# Never take the pointer or the keyboard of the person at this computer.
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	_run.call_deferred()


func _edit(panel: Control, key: String, value: Variant) -> void:
	var field: Control = panel._fields[key]
	if field is HSlider:
		field.value = value
	elif field is CheckButton:
		field.button_pressed = value
	else:
		for i in field.options.size():
			if field.value() == value:
				break
			field.step(1)


func _bus(name: StringName) -> float:
	var index := AudioServer.get_bus_index(name)
	return 0.0 if AudioServer.is_bus_mute(index) else db_to_linear(AudioServer.get_bus_volume_db(index))


func _live(where: String, camera: Camera3D, fov: float) -> void:
	var push := InputEventMouseMotion.new()
	push.relative = Vector2(3, 5)
	t.check(Look.pixels(push) == Vector2(3, -5), where + ": up and down turned round")
	t.check(is_equal_approx(_bus(&"Music"), 0.25) and is_equal_approx(_bus(&"World"), 0.5) and is_equal_approx(_bus(&"UI"), 0.5)
			and is_equal_approx(_bus(&"Ambience"), 0.5) and _bus(&"Voice") == 0.0, where + ": each kind of sound has its own level")
	t.check(absf(camera.fov - fov) < 0.2, "%s: field of view %.1f" % [where, camera.fov])
	t.check(is_equal_approx(root.scaling_3d_scale, 0.7) and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR, where + ": picture scale")
	if not headless:
		t.check(DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED and Engine.max_fps == 120, where + ": vsync and frame limit")


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _open(path: String) -> Node:
	if current_scene:
		var old := current_scene
		current_scene = null
		old.queue_free()
		await _wait(3)
	var scene: Node = load(path).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _wait(6)
	return scene


func _run() -> void:
	t.check(Options.clean("fov", 400.0) == 100.0 and Options.clean("fov", "x") == 77.0 and Options.clean("window", "tv") == "window"
			and Options.clean("max_fps", 61.0) == 0 and Options.clean("vsync", 1) == true, "damaged values become valid ones")
	var save := t.arg("save-dir")
	var game := await _open("res://main.tscn")
	game._menu_action("new_game")
	await _wait(3)
	game.set_mode("pause")
	game._menu_action("settings")
	await _wait(2)
	var panel = game.pages.menus.find_child("SettingsPanel", true, false)
	for key: String in EDITS:
		_edit(panel, key, EDITS[key])
	_live("hotel", game.camera, 95.0)
	game.back()
	await _wait(2)
	t.check(game.mode == "pause" and game.pages.menus.get_button("TitleButton") and game.pages.menus.get_button("QuitButton"), "hotel pause has Main menu and Quit")
	# A new process starts from the defaults: put them back, then read the save.
	for key in Options.DEFAULTS:
		if Options.handles(key):
			Options._put(self, key, Options.DEFAULTS[key])
	game = await _open("res://main.tscn")
	_live("after a restart", game.camera, 95.0)
	for key: String in EDITS:
		t.check(is_equal_approx(float(game.ledger.settings[key]), float(EDITS[key])), "restart keeps " + key)
	var journey = game.journey
	# A hall.
	journey.visited = 2047
	journey._select(3)
	set_meta("journey_session", journey)
	var hall := await _open("res://game/scale/grand_tour.tscn")
	_live("hall", hall.eye, 95.0)
	hall.link.page("pause")
	t.check(hall.pages.menus.get_button("TitleButton") and hall.pages.menus.get_button("QuitButton"), "hall pause has Main menu and Quit")
	hall.link.page("settings")
	_edit(hall.pages.menus.find_child("SettingsPanel", true, false), "fov", 70.0)
	t.check(is_equal_approx(hall.eye.fov, 70.0), "a hall changes the view at once")
	var light: Environment = root.find_world_3d().environment
	t.check(root.msaa_3d == Viewport.MSAA_2X and not light.glow_enabled, "the hall opens with low graphics")
	_edit(hall.pages.menus.find_child("SettingsPanel", true, false), "low_graphics", false)
	t.check(root.msaa_3d == Viewport.MSAA_4X and light.glow_enabled, "a hall changes edges and light at once")
	_edit(hall.pages.menus.find_child("SettingsPanel", true, false), "low_graphics", true)
	t.check(root.msaa_3d == Viewport.MSAA_2X and not light.glow_enabled, "and back")
	_edit(hall.pages.menus.find_child("SettingsPanel", true, false), "fov", 95.0)
	# The Works and the fight.
	for mode in ["valley", "boss"]:
		set_meta("factory_launch", {"mode": mode, "confetti": 0 if mode == "valley" else 1000000000, "low": true, "save_dir": "", "campaign_return": false,
			"music_gain": 0.25, "effects_gain": 0.5, "voice_gain": 0.0, "render_scale": 0.7, "fov": 95.0, "vsync": false, "max_fps": 120, "invert_y": true})
		var host := await _open("res://game/factory/factory_host.tscn")
		if mode == "valley":
			_live("Works", host._active.camera, 95.0)
			host._active._pause(true)
			t.check(host._active.hud.menus.get_button("TitleButton") and host._active.hud.menus.get_button("QuitButton"), "Works pause has Main menu and Quit")
			host._active._pause(false)
		else:
			_live("fight", host._active._camera, 62.0 * 95.0 / 77.0)
			host._active._hud.show_pause()
			var names: Array = host._active._hud._menu_buttons.get_children().map(func(b): return str(b.name))
			t.check("TitleButton" in names and "QuitButton" in names, "fight pause has Main menu and Quit: %s" % [names])
			host._active._on_menu_action(&"title")
			for i in 40:
				await process_frame
				if current_scene and current_scene.get("mode") == "title":
					break
			t.check(current_scene != null and current_scene.get("mode") == "title", "Main menu leaves the fight for the title")
	if not headless:
		var before := DisplayServer.window_get_size()
		for mode in ["borderless", "fullscreen", "window"]:
			Options.change(self, {}, "window", mode)
			await create_timer(0.7).timeout
			t.check(DisplayServer.window_get_mode() == Options.WINDOWS[mode], "display changes to %s: %s" % [mode, DisplayServer.window_get_size()])
		t.check(DisplayServer.window_get_size() == before, "the window comes back at its own size")
	t.finish(self)
