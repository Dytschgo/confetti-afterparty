extends SceneTree
## Run headlessly with Dummy audio and the sole user argument --express-playtest.
const Game = preload("res://game/scale/grand_tour.gd")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or OS.get_cmdline_user_args() != PackedStringArray(["--express-playtest"]):
		quit(2)
		return
	_run.call_deferred()

func button(g: Game, title: String) -> Button:
	for item in g.overlay.find_children("*","Button",true,false):
		if item.text == title:
			return item
	return null

func test(g: Game) -> bool:
	if not g or not g.ready_to_save or not g.express_playtest or g.playing or not g.origin_path.is_empty() or not g.tour.root.is_empty():
		return false
	if g.tour.stage != 8 or g.tour.machine() != 8 or g.tour.motor != 4 or not g.room.moving:
		return false
	var partial := g.field.live_count
	if partial <= 0 or partial >= g.tour.total() or partial + g.tour.removed != 100000000:
		return false
	var watch := button(g,"Watch the train")
	if not watch or button(g,"Title"):
		return false
	watch.pressed.emit()
	if not g.playing or not g.field.can_walk(Vector2(0,2)) or not g.field.can_walk(Vector2(0,-9)):
		return false
	g._menu()
	var full := button(g,"Start with 100 million scraps")
	if not full:
		return false
	full.pressed.emit()
	if not g.playing or g.field.live_count != 100000000 or g.tour.removed:
		return false
	g.eye.look_at(g.field.nearest(g.eye.position))
	if g._sweep(false) <= 0 or not g._checkpoint() or g.tour.generation or g.dirty:
		return false
	g._menu()
	var reset := button(g,"Reset with a clear view of the train")
	if not reset or not button(g,"Exit playtest"):
		return false
	reset.pressed.emit()
	return g.playing and g.field.live_count == partial and g.tour.bin == 0 and g.tour.root.is_empty()

func _run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await scene_changed
	var ok := test(current_scene as Game)
	current_scene.queue_free()
	await process_frame
	await create_timer(0.3).timeout
	print("EXPRESS PLAYTEST PASS" if ok else "EXPRESS PLAYTEST FAIL")
	quit(0 if ok else 1)
