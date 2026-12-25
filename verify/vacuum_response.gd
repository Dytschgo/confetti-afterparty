extends SceneTree
## Wall-clock 60 Hz interaction trace, in-process input and isolated mixer.
const Game = preload("res://game/scale/grand_tour.gd")
var game: Game
var cues := []
var folder := ""

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	folder = "res://evidence/vacuum-response-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	print(folder)
	run.call_deferred()

func button(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	set_meta("tour_settings",{"volume":1.0})
	game = Game.new()
	game.origin_path = ProjectSettings.globalize_path(folder.path_join("save"))
	root.add_child(game)
	game._resume()
	var cap := AudioEffectCapture.new()
	cap.buffer_length = 6
	AudioServer.add_bus_effect(0,cap)
	game.sound.cue_dispatched.connect(func(id): cues.append(str(id)))
	var rows := []
	var pulls := []
	var lost_motor := []
	var start := Time.get_ticks_usec()
	for frame in 144:
		await physics_frame
		if frame>=30 and frame<=120:
			game.eye.look_at(game.field.nearest(game.eye.position))
		if frame in [30,54,67,104,120]:
			button(true)
		if frame in [30,65,88,104,120]:
			button(false)
		if frame==120:
			game._menu()
		if frame==122:
			game._resume()
		if frame==0:
			start=Time.get_ticks_usec()
		var before := game.tour.removed
		await process_frame
		if game.tour.removed>before:
			pulls.append(frame)
		if game.tool.suction_active and not game.sound._held:
			lost_motor.append(frame)
		rows.append([frame,Time.get_ticks_usec()-start,game.tour.removed-before,game.view._flights.size(),game.tool.suction_active,game.sound._held,game.sound._motor_mix,game.sound._pickup_count,cues.duplicate()])
		cues.clear()
	AudioServer.set_bus_effect_enabled(0,0,false)
	var pcm := cap.get_buffer(cap.get_frames_available())
	AudioServer.remove_bus_effect(0,0)
	FileAccess.open(folder.path_join("master.f32"),FileAccess.WRITE).store_buffer(pcm.to_byte_array())
	FileAccess.open(folder.path_join("trace.json"),FileAccess.WRITE).store_string(JSON.stringify({"rate":AudioServer.get_mix_rate(),"rows":rows}))
	print("pulls ",pulls," motor missing ",lost_motor," mix frames ",pcm.size()," dropped ",cap.get_discarded_frames())
	var ok := pulls==[30,54,60,67,73,79,85,104] and lost_motor.is_empty() and pcm.size()>0 and cap.get_discarded_frames()==0
	for i in [30,54,67,104]:
		ok = ok and rows[i][3]>0 and rows[i][4] and rows[i][7]>0
	for i in [31,65,88,105,123]:
		ok = ok and not rows[i][4] and not rows[i][5]
	ok = ok and rows[119][6]==0.0
	game.sound.stop_all()
	game.queue_free()
	await create_timer(0.15).timeout
	print("VACUUM RESPONSE PASS" if ok else "VACUUM RESPONSE FAIL")
	quit(0 if ok else 1)
