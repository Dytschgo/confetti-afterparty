extends Node
## Opt-in watchable smoke scene: the staged stage-fan sequence at human pace in a real window.
## Started by `scripts/verify-focused.ps1 -Watch` (add -WatchAudio to hear it). It runs the same
## demo and checks as the headless `fan` case, saves a still at each milestone, writes
## watch-result.json, and closes itself.
##
## It never captures or confines the cursor, never asks for the foreground, and ignores live
## keyboard and mouse input to the game; closing the window ends it early.
##
## godot --path . --resolution 960x540 res://verify/focused/watch.tscn -- --save-dir=<new dir> --out=<dir>

const Fixture = preload("res://verify/focused/fixture.gd")
const FanDemo = preload("res://verify/focused/fan_demo.gd")
const WATCHDOG_SECONDS := 120.0
const STILL_SIZE := Vector2i(640, 360)

var t: Fixture
var out_dir := ""
var stills: Array[String] = []
var started_ms := 0

func _ready() -> void:
	started_ms = Time.get_ticks_msec()
	t = Fixture.new("watch")
	# Keep this window from taking keyboard focus after launch; clicks are ignored by the demo.
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	out_dir = Fixture.arg("out")
	var save_dir := Fixture.arg("save-dir")
	if out_dir.is_empty() or save_dir.is_empty():
		printerr("Pass --save-dir=<new dir> and --out=<dir>")
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		t.check(false, "watch scene finished within %d s" % WATCHDOG_SECONDS)
		write_result("timeout")
		get_tree().quit(3))
	run.call_deferred(save_dir)

func run(save_dir: String) -> void:
	if not t.check(not FileAccess.file_exists(save_dir.path_join("shift-1.save")), "watch save directory starts empty"):
		write_result("fail")
		get_tree().quit(1)
		return
	Fixture.stage_fan_shift(save_dir, 8)
	var main := (load("res://main.tscn") as PackedScene).instantiate()
	add_child(main)
	print("WATCH: staged the dance floor at the stage fan; the demo plays by itself")
	var demo := FanDemo.new()
	add_child(demo)
	demo.milestone.connect(on_milestone)
	await demo.play(main, t.check, 0.16)
	await get_tree().create_timer(3.0).timeout # Hold on the ending for the viewer.
	write_result("pass" if t.failures == 0 else "fail")
	main.cleaner_voice.clear()
	main.sound.stop_all()
	for player: AudioStreamPlayer in main.room_music._players:
		player.stop()
	await get_tree().create_timer(0.4).timeout
	t.finish(get_tree())

func on_milestone(name: String) -> void:
	print("WATCH: ", name, " at %.1f s" % ((Time.get_ticks_msec() - started_ms) / 1000.0))
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return
	image.resize(STILL_SIZE.x, STILL_SIZE.y, Image.INTERPOLATE_BILINEAR)
	var path := out_dir.path_join("watch-%s.png" % name)
	if image.save_png(path) == OK:
		stills.append(path)

func write_result(status: String) -> void:
	var file := FileAccess.open(out_dir.path_join("watch-result.json"), FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"status": status, "checks": t.passes + t.failures, "failures": t.failures,
		"stills": stills, "display": DisplayServer.get_name(), "audio": AudioServer.get_driver_name(),
		"seconds": (Time.get_ticks_msec() - started_ms) / 1000.0}, "  "))
	file.close()
