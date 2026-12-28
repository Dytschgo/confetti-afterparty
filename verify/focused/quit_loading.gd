extends "res://verify/focused/room_gallery.gd"
## The window is closed at any moment of the way into another hall: while files
## are read, while a thread builds, while the card opens and just after. The game
## must end by itself, without an error. One moment per run:
##   --to=<room> --at=<milliseconds after the door>
const Card = preload("res://ui/room_card.gd")
var saw := ""


func _number(id: String, fallback: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % id):
			return int(a.get_slice("=", 1))
	return fallback


func _initialize() -> void:
	out = "user://unused"
	super()


func _run() -> void:
	var to := _number("to", 8)
	var at := _number("at", 1500)
	room = 0
	journey = _prepare()
	set_meta("journey_session", journey)
	set_meta("room_card", true)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(0.8)
	game._travel(to)
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec()-from < at:
		await process_frame
	saw = "card" if Card.live else "open"
	var report := "FOCUSED quit_loading PASS: closed after %d ms (%s, %s)" % [at, saw, Card.marks[-1][0] if Card.marks else ""]
	from = Time.get_ticks_msec()
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	if auto_accept_quit:
		quit()
	while Time.get_ticks_msec()-from < 12000:
		await process_frame
		# The card forwards the close when it opens. During the game's own
		# drain, even the players shared across rooms must have stopped.
		if not Card.busy() and not report.is_empty():
			_check_close(report)
			report = ""
	printerr("FAIL: still running 12 s after the window was closed")
	quit(1)


func _check_close(report: String) -> void:
	var playing := PackedStringArray()
	for controller in [journey.audio._score, journey.audio.gallery]:
		if is_instance_valid(controller):
			for player: AudioStreamPlayer in controller.get_children():
				if player.has_stream_playback():
					playing.append(player.stream.resource_path)
	if playing.is_empty():
		print(report)
	else:
		printerr("FAIL: still playing during shutdown: ", ", ".join(playing))
