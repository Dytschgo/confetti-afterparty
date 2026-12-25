extends "res://verify/focused/room_gallery.gd"
const Mould = preload("res://game/scale/maps/mould.gd")
## Lists the files one room holds that the Lobby does not, for ui/room_assets.gd.
## With --verbose the engine names every file it reads; scripts/room_assets.py runs
## this headless for every room and writes the list. It also names the models
## that are poured into the hall's own meshes, which the card fetches first.
func _run() -> void:
	var wanted := room
	journey = _prepare_at(0)
	set_meta("journey_session", journey)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 20:
		await process_frame
	Mould.log_models = true
	print("ASSETS FROM HERE")
	if wanted < 11:
		journey._select(wanted)
		set_meta("journey_session", journey)
		change_scene_to_file("res://game/scale/grand_tour.tscn")
	else:
		set_meta("factory_launch", {"mode": "valley" if wanted == 11 else "boss", "confetti": 0 if wanted == 11 else 1000000000, "low": false, "save_dir": "", "campaign_return": false})
		change_scene_to_file("res://game/factory/factory_host.tscn")
	for i in 20:
		await process_frame
	print("ASSETS DONE")
	for model: Array in Mould.asked:
		if model[0]:
			print("MODEL %s %s" % model)
	quit()


func _prepare_at(id: int):
	room = id
	return _prepare()
