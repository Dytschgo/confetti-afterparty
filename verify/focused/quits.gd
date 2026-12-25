extends "res://verify/focused/whole_game.gd"
## Quits from one pause menu, a little later on every run, and lets the game
## end by itself. The runner starts it many times: each end must be code 0.
##   --menu=hotel|hall|valley|boss  --run=<n>  --collection-06
const WAITS := [0,1,2,4,7,11,16,22,30,40,55,75,100,130,3,9,18,26,48,65]

func _run() -> void:
	t.case_name = "quits"
	Input.use_accumulated_input = false
	var menu := Fixture.arg("menu")
	var wait: int = WAITS[int(Fixture.arg("run","0")) % WAITS.size()]
	var place: int = {"hotel":0,"hall":3,"valley":11,"boss":11}[menu]
	if not _stage(place) or not await _title(true):
		quit(1)
		return
	var ready := true
	if menu == "hall":
		await _until(func() -> bool: return current_scene.playing,3)
	elif place == 11:
		ready = await _hall_door(Journey.Identity.FINAL,true)
	var scene = current_scene
	if menu == "boss":
		var valley: int = scene._active.get_instance_id()
		scene._active.trigger_test_detonate_all()
		ready = await _until(func() -> bool: return scene._active != null and scene._active.get_instance_id() != valley,40)
		scene._active.skip_intro()
	if not ready:
		quit(1)
		return
	# Prepare a skill like a player in a hurry: models may still be loading.
	for i in wait:
		await process_frame
	await _tap(KEY_ESCAPE)
	var menus: Node = scene.pages.menus if place < 11 else (scene._active.hud.menus if menu == "valley" else scene._active._hud)
	# Every fourth run goes to the main menu first and quits there.
	var by_title := int(Fixture.arg("run","0")) % 4 == 3
	if not await _click(menus,"TitleButton" if by_title else "QuitButton"):
		return
	if by_title:
		await _until(func() -> bool: return current_scene != null and current_scene.get("mode") == "title" and current_scene.is_node_ready(),20)
		if current_scene == null or current_scene.get("mode") != "title":
			printerr("FAIL: Main menu does not lead to the title")
			quit(1)
			return
		await _frames(wait % 7)
		if not await _click(current_scene.ui,"QuitButton"):
			return
	# The game must end by itself. The runner counts a hang as broken.

func _click(menus: Node, id: String) -> bool:
	var button: Button = menus.find_child(id,true,false)
	if button == null or not button.is_visible_in_tree() or button.disabled:
		printerr("FAIL: %s is not in the menu" % id)
		quit(1)
		return false
	if id == "QuitButton":
		print("FOCUSED quits PASS: pressed Quit in ",Fixture.arg("menu")," on run ",Fixture.arg("run","0"))
	button.pressed.emit()
	return true
