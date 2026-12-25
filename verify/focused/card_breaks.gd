extends "res://verify/focused/whole_game.gd"
## The moving card builds a room in steps. Here the player does not wait for it.
##   --way=<from>_<to>   lobby club hall express title works
##   --at=<n>            how many steps of the room are done when it happens
##   --do=close          the window is closed: the game ends by itself
##   --do=cut            the engine ends at once, whatever a thread is doing
##   --do=again          back and forth for --seconds, each step printed: a crash
##                       of the engine shows where it was
##   --after=<ms>        for close and cut: this long after the card came, not --at
##   --do=restless       keys, clicks and Alt+Tab all the time, then pause, play on
##   --do=early          Escape and Quit in the first picture after the card
##   --facts=<file>      what the player owned; a second start with --do=check
##                       compares the save with it.
## Real time, with --collection-06. --drawn runs with the real renderer (only
## through gpu_run.py), in a window that takes neither focus nor mouse. Not for
## ways to or from the Works: they would take the mouse.
const Card = preload("res://ui/room_card.gd")
const FINISHED := 60.0
const ROOMS := {"lobby":0,"club":1,"hall":3,"ocean":4,"tidal":9,"express":10,"orbital":6,"aurora":7,"title":-1,"works":11}

func _initialize() -> void:
	path = Fixture.arg("save-dir")
	var drawn := Fixture.flag("drawn") and not "works" in Fixture.arg("way")
	if drawn and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH,true)
	if (DisplayServer.get_name() != "headless" and not drawn) or not Fixture.flag("collection-06") or not path.is_absolute_path() \
			or DirAccess.dir_exists_absolute(path) != (Fixture.arg("do") == "check"):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	t.case_name = "card-breaks"
	Input.use_accumulated_input = false
	var file := Fixture.arg("facts")
	if Fixture.arg("do") == "check":
		_compare(file)
		t.finish(self)
		return
	var way := Fixture.arg("way").split("_")
	if not t.check(_stage(11) and await _title(true) and await _get_to(way[0]),"stand in the first room: "+way[0]):
		t.finish(self)
		return
	set_meta("room_card",true)
	await _until(func() -> bool: return Card.live == null,30)
	Card.marks.clear()
	if Fixture.arg("do") == "again":
		await _again(ROOMS[way[0]],ROOMS[way[1]],float(Fixture.arg("seconds","40")))
		return
	_leave_for(way[1])
	if not t.check(await _until(func() -> bool: return Card.live != null,5),"the card comes"):
		t.finish(self)
		return
	var journey: Journey = current_scene.get("_campaign_journey" if way[0] == "works" else "journey")
	var owned := Facts.of(journey) if journey else {}
	owned.erase("sockets")
	if journey:
		var f := FileAccess.open(file,FileAccess.WRITE)
		f.store_string(JSON.stringify(owned,"",true,true))
		f.close()
	var stop := int(Fixture.arg("at","0"))
	var action := Fixture.arg("do")
	if action in ["close","cut"]:
		var wait := int(Fixture.arg("after","-1"))
		var came := Time.get_ticks_msec()
		while Card.live and (Time.get_ticks_msec()-came < wait if wait >= 0 else Card.marks.size() < stop):
			await process_frame
		t.check(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED,"the mouse is left alone")
		print("STEP ",Card.marks.size()," ",Card.marks[-1][0] if Card.marks else "-"," card ",Card.live != null)
		print("FOCUSED card-breaks PASS: closed the window on the way ",Fixture.arg("way"))
		if action == "cut":
			quit()
		else:
			_close_window()
		return
	var from := Time.get_ticks_msec()
	while Card.live and Time.get_ticks_msec()-from < FINISHED*1000:
		if action == "restless":
			for code: Key in [KEY_ESCAPE,KEY_E,KEY_B,KEY_Q,KEY_W]:
				_key(code,true)
				_key(code,false)
			_mouse(true)
			_mouse(false)
			root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
		await process_frame
	if not t.check(Card.live == null and current_scene != null and current_scene.process_mode != Node.PROCESS_MODE_DISABLED,"the card opens on a running room"):
		t.finish(self)
		return
	if action == "early":
		print("FOCUSED card-breaks PASS: quit in the first picture after ",Fixture.arg("way"))
		await _quit_by_menu()
		return
	await _frames(40)
	# The last keys may already have opened the shop or the pause menu.
	for i in 3:
		if _playing() or (current_scene.scene_file_path == HOTEL and current_scene.mode == "title"):
			break
		await _tap(KEY_ESCAPE)
		await _frames(20)
	t.check(_paused() or await _pause(),"Escape pauses in "+way[1])
	await _tap(KEY_ESCAPE)
	await _frames(20)
	t.check(_playing(),"and Escape goes on")
	t.check(root.get_viewport().get_camera_3d() != null,"there is a picture")
	if t.failures == 0:
		print("FOCUSED card-breaks PASS: ",t.passes," checks, 0 failures")
		await _quit_by_menu()
	else:
		t.finish(self)

func _again(here: int, there: int, seconds: float) -> void:
	process_frame.connect(_tell)
	var end := Time.get_ticks_msec()+seconds*1000
	var changes := 0
	while Time.get_ticks_msec() < end and t.failures == 0:
		print("CHANGE ",changes+1)
		Card.marks.clear()
		_told = 0
		if not await _travel(there if current_scene.journey.current == here else here):
			break
		changes += 1
		await _frames(20)
	print("CHANGES ",changes)
	t.finish(self)

var _told := 0
func _tell() -> void:
	while _told < Card.marks.size():
		print("  ",Card.marks[_told][0])
		_told += 1

## What the engine does when the player closes the window.
func _close_window() -> void:
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	root.close_requested.emit()

func _get_to(from: String) -> bool:
	if from == "title":
		return true
	if from == "works":
		return await _travel(0) and await _travel(3) and await _to_works() and await _until(func() -> bool: return current_scene._active != null and current_scene._active.is_node_ready(),20)
	# The Lobby leads everywhere, other rooms only to their neighbours.
	return await _travel(0) and await _travel(ROOMS[from])

func _travel(target: int) -> bool:
	if current_scene.journey.current == target:
		return true
	if not t.check(current_scene.journey.can_travel(target),"room %d leads to room %d" % [current_scene.journey.current,target]):
		return false
	# With a window every way has its card, the first ones too.
	await _until(func() -> bool: return Card.live == null,30)
	_go(target)
	await _frames(2)
	return await _scene(VENUE if target >= 2 else HOTEL) and await _until(func() -> bool: return current_scene.journey != null and current_scene.journey.current == target,5) \
		and t.check(await _until(func() -> bool: return Card.live == null and _playing() and (target < 2 or current_scene.ready_to_save),30),"room %d can be played" % target)

func _go(target: int) -> void:
	if current_scene.scene_file_path == VENUE:
		current_scene.link.travel(target)
	else:
		current_scene._travel(target)

func _to_works() -> bool:
	current_scene.link.page("pause")
	current_scene.link.action("factory")
	return await _scene(WORKS)

func _leave_for(to: String) -> void:
	if current_scene.scene_file_path == WORKS:
		current_scene._active._pause(true)
		current_scene._active.hud.menus.get_button("TitleButton").pressed.emit()
	elif to == "title":
		current_scene.link.page("pause")
		current_scene.pages.menus.get_button("TitleButton").pressed.emit()
	elif to == "works":
		current_scene.link.page("pause")
		current_scene.link.action("factory")
	else:
		_go(ROOMS[to])

func _paused() -> bool:
	match current_scene.scene_file_path:
		WORKS:
			return current_scene._active._paused
		HOTEL:
			return current_scene.mode == "pause"
	return not current_scene.playing

func _playing() -> bool:
	match current_scene.scene_file_path:
		WORKS:
			return not current_scene._active._paused and not current_scene._active.shopping
		HOTEL:
			return current_scene.mode == "play"
	return current_scene.playing

func _pause() -> bool:
	if current_scene.scene_file_path == HOTEL and current_scene.mode == "title":
		# Resume leads on, behind a card of its own if the save is in a hall.
		await _press(current_scene.ui,"ResumeButton")
		await _until(func() -> bool: return Card.live == null and current_scene != null and current_scene.is_node_ready(),40)
		await _frames(20)
	await _tap(KEY_ESCAPE)
	return _paused()

func _quit_by_menu() -> void:
	if current_scene.scene_file_path == HOTEL and current_scene.mode == "title":
		current_scene.ui.find_child("QuitButton",true,false).pressed.emit()
		return
	if not _paused() and not await _pause():
		printerr("FAIL: Escape does not pause")
		quit(1)
		return
	var menus: Node = current_scene._active.hud.menus if current_scene.scene_file_path == WORKS else current_scene.pages.menus
	var button: Button = menus.find_child("QuitButton",true,false)
	if button == null or not button.is_visible_in_tree():
		printerr("FAIL: no Quit in the pause menu")
		quit(1)
		return
	button.pressed.emit()

func _compare(file: String) -> void:
	var j := Facts.open(path)
	if not t.check(j != null,"the save opens"):
		return
	if not t.check(FileAccess.file_exists(file),"the first start wrote what the player owned"):
		return
	var owned: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	var now := Facts.of(j)
	for key in owned:
		# The Works are entered from the room before them.
		t.check(owned[key] == now[key],"%s is kept: %s" % [key,now[key]] if owned[key] == now[key] else "%s was %s, now %s" % [key,owned[key],now[key]])
