extends SceneTree

const Game = preload("res://main.tscn")

var game
var output := ""
var prefix := ""
var failed := false

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			output = argument.trim_prefix("--out=")
	if output.is_empty() or DisplayServer.get_name() == "headless":
		printerr("Pass --out=<local directory> to capture props using a graphical Godot session.")
		quit(1)
		return
	run.call_deferred()

func run() -> void:
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		printerr("Could not create capture directory: ", output)
		quit(1)
		return
	game = Game.instantiate()
	root.add_child(game)
	game.walkthrough = true
	game.set_mode("play")
	game.set_physics_process(false)
	game.ui.hide()
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	for low in [false, true]:
		prefix = "low-" if low else "normal-"
		game.ledger.settings.low_graphics = low
		await lobby_views()
		await dance_views()
	game.shutdown(1 if failed else 0)

func lobby_views() -> void:
	game.ledger.room = 0
	game.ledger.relic = false
	game.ledger.levels = {}
	game.make_venue()
	var station := Vector3(-5.7, 0, 6.0)
	frame(station + Vector3(2.55, 1.64, -3.8), station + Vector3(0, 1.33, 0))
	await shot("lobby-station-approach")
	frame(station + Vector3(0.8, 1.63, -2.05), station + Vector3(0, 1.39, -0.08))
	await shot("lobby-station-close")
	frame(station + Vector3(0.22, 2.03, -0.69), station + Vector3(-0.59, 1.74, 0.25))
	await shot("display-vacuum-close")
	frame(Vector3(-3.7, 1.72, -5.30), Vector3(-4.65, 1.50, -8.75))
	await shot("hotel-reception")
	frame(Vector3(-1.5, 1.70, -5.45), Vector3(0, 1.60, -9.65))
	await shot("lobby-gate")
	frame(Vector3(3.85, 1.61, 4.1), Vector3(6.5, 0.72, 3.5))
	await shot("booth-and-dressing")
	frame(Vector3(-2.0, 1.64, 4.6), Vector3(-1.2, 0.0, 1.84), true)
	await shot("pickup-glove-and-confetti")
	frame(Vector3(-2.2, 1.64, 4.6), Vector3(-1.2, 0.25, 1.84), true)
	game.ledger.levels = {"vacuum": 1}
	await shot("equipped-vacuum")
	if not game.vacuum.is_visible_in_tree():
		printerr("Equipped vacuum did not appear in play mode.")
		failed = true

func dance_views() -> void:
	game.ledger.room = 1
	game.ledger.relic = true
	game.ledger.remote = true
	game.ledger.fan = false
	game.make_venue()
	frame(Vector3(0.6, 1.65, -3.2), Vector3(0.0, 2.03, -9.9))
	await shot("stage-and-speakers")
	frame(Vector3(1.8, 2.2, 2.7), Vector3(0.0, 4.60, -1.0))
	await shot("mirror-ball-and-lighting")
	frame(Vector3(6.60, 0.94, -7.10), Vector3(6.80, 0.02, -8.18))
	await shot("confetti-close")
	var station := Vector3(-8.6, 0, 6.4)
	frame(station + Vector3(2.55, 1.64, -3.8), station + Vector3(0, 1.33, 0))
	await shot("dance-station-approach")
	frame(station + Vector3(0.8, 1.63, -2.05), station + Vector3(0, 1.39, -0.08))
	await shot("dance-station-close")
	frame(station + Vector3(1.01, 2.04, -0.66), station + Vector3(0.68, 1.86, 0.11))
	await shot("display-skate-close")
	frame(Vector3(5.15, 1.64, -3.51), Vector3(6.5, 0.12, -5.5))
	await shot("remote-approach")
	frame(Vector3(6.09, 0.67, -4.73), Vector3(6.5, 0.13, -5.5))
	await shot("remote-close")
	frame(Vector3(4.93, 1.64, -5.06), Vector3(8.6, 1.23, -8.92))
	await shot("fan-approach")
	frame(Vector3(7.71, 1.57, -6.08), Vector3(8.6, 1.29, -8.92))
	await shot("fan-close")
	var before: Basis = game.venue.fan_rotor.basis
	game.photo_busy = false
	game.ledger.levels = {}
	game.start_fan()
	await create_timer(0.07).timeout
	if game.venue.fan_rotor.basis.is_equal_approx(before) or game.venue.remote_display.visible:
		printerr("The live rotor or remote visibility did not respond to fan activation.")
		failed = true
	game.photo_busy = true
	await shot("fan-running")
	game.fan_time = 0.0
	game.ledger.fan = true
	game.make_venue()
	game.photo_busy = false
	var reopened: Basis = game.venue.fan_rotor.basis
	await create_timer(0.12).timeout
	if game.venue.fan_rotor.basis.is_equal_approx(reopened) or game.venue.remote_display.visible:
		printerr("Reentering the running fan room did not restore the rotor and remote state.")
		failed = true

func frame(eye: Vector3, target: Vector3, show_tool := false) -> void:
	game.photo_busy = not show_tool
	game.aim_indicator.hide()
	game.rig.position = eye
	game.rig.rotation = Vector3.ZERO
	game.camera.position = Vector3.ZERO
	game.camera.look_at(target)

func shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(output.path_join(prefix + name + ".png")) != OK:
		printerr("Could not capture ", prefix + name)
		failed = true
