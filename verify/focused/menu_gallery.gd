extends SceneTree
## Every menu in the real game, photographed and checked for layout faults.
##   python scripts/gpu_run.py -- [--resolution 1920x1080] --script res://verify/focused/menu_gallery.gd -- \
##     --save-dir=<new dir> --out=<dir> [--part=hotel|works|boss|hall|games] [--room=4]
##     [--sizes=1280x720,3440x1440] [--text=1.3] [--pad]
## hall: the playing screen, shop, menus and room card of one hall. games: its three games.
const Options = preload("res://game/options.gd")
const Controls = preload("res://game/controls.gd")
const Fit = preload("res://verify/ui_fit.gd")
var out := ""
var save := ""
var part := "hotel"
var game: Node
var room := 4
var sizes: Array[Vector2i] = []
var text := 1.0
var pad := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--save-dir="): save = a.trim_prefix("--save-dir=")
		elif a.begins_with("--part="): part = a.trim_prefix("--part=")
		elif a.begins_with("--room="): room = int(a.trim_prefix("--room="))
		elif a.begins_with("--text="): text = float(a.trim_prefix("--text="))
		elif a == "--pad": pad = true
		elif a.begins_with("--sizes="):
			for size in a.trim_prefix("--sizes=").split(","):
				sizes.append(Vector2i(int(size.get_slice("x", 0)), int(size.get_slice("x", 1))))
	if out.is_empty() or save.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	_run.call_deferred()


func _shot(label: String) -> void:
	await create_timer(0.4).timeout
	if Controls.pad_active != pad:
		Controls.pad_active = pad
		Controls._mark()
	if sizes.is_empty():
		await _take(label)
	for size in sizes:
		DisplayServer.window_set_size(size)
		for i in 4:
			await process_frame
		await _take("%s_%d" % [label, size.x])


func _take(label: String) -> void:
	# The real mouse may have moved since: hold the hands the pictures ask for.
	for i in 2:
		if Controls.pad_active != pad:
			Controls.pad_active = pad
			Controls._mark()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(label + ".jpg"), 0.95)
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			for child in layer.get_children():
				if child is Control and child.is_visible_in_tree():
					for fault in Fit.faults(child):
						print("FAULT %s: %s" % [label, fault])


## Each page of the settings card that is open now.
func _settings(label: String, host: Node) -> void:
	var panel = host.find_child("SettingsPanel", true, false)
	for page: String in panel._pages:
		panel.open(page)
		panel.first().grab_focus()
		await _shot("%s_%s" % [label, page.to_lower()])
	panel.open("Controls")
	panel._keys["weapon"].grab_focus()
	await _shot("%s_controls_end" % label)
	panel.open("Sound")


func _factory() -> void:
	set_meta("factory_launch", {"mode": "valley" if part == "works" else "boss", "confetti": 0 if part == "works" else 1000000000,
		"save_dir": "", "campaign_return": false, "text_size": text})
	var host = load("res://game/factory/factory_host.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	await create_timer(4.0).timeout
	await _shot(part + "_play")
	if part == "works":
		host._active._pause(true)
		await _shot("works_pause")
		host._active.hud.menus.get_button("SettingsButton").pressed.emit()
		await _settings("works_settings", host._active.hud.menus)
	else:
		if not host._active._paused:
			host._active._toggle_pause()
		await _shot("boss_pause")
		host._active._on_menu_action(&"settings")
		await _settings("boss_settings", host._active._hud._settings)
		host._active._hud._settings.close_menu()
		host._active._hud.show_defeat({"boss_hp_ratio": 0.4})
		await _shot("boss_defeat")
		host._active._hud.show_victory({"time_seconds": 312.0, "flasks_used": 3, "confetti_spent": 125000000})
		await _shot("boss_victory")
	quit()


func _profile():
	var profile = load("res://game/campaign.gd").new()
	profile.open(save, true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819, profile.hotel_path)
	profile.check_hotel(hotel)
	var j = load("res://game/campaign/journey.gd").new()
	j.collection = true
	j.open(profile, hotel)
	j.begin()
	j.visited = 2047
	j.kit.cash = 475000000
	for item: Array in [["vacuum", 1], ["motor", 8], ["bag", 9], ["shock", 3], ["overdrive", 2], ["magnet", 2]]:
		for i: int in item[1]:
			j.kit.buy(item[0])
	hotel.settings["text_size"] = text
	j._select(room)
	return j


func _hall() -> void:
	set_meta("journey_session", _profile())
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await create_timer(1.5).timeout
	if not game.playing:
		game._resume()
	if part == "games":
		for site in 3:
			await _play(site)
		quit()
		return
	game._message("Clocktower Junction complete   ·   2 of 3 won   ·   Venue Surge +25% for 30 s")
	game.journey.kit.belt.activate("overdrive")
	game.journey.kit.belt.activate("magnet")
	await _shot("hall%d_play" % room)
	game.journey.kit.belt.tick(9.0)
	await _shot("hall%d_waiting" % room)
	game.link.key(KEY_B)
	await create_timer(0.8).timeout
	for skills in [false, true]:
		game.pages.shop._switch(skills)
		for id: String in ["overdrive", "shock", "annihilator"] if skills else ["motor", "bag"]:
			game.pages.shop._rows[id].grab_focus()
			await _shot("hall%d_shop_%s" % [room, id])
	game.pages.show_page("pause")
	await _shot("hall%d_pause" % room)
	quit()


func _play(site: int) -> void:
	var arcade = game.arcade
	if game.forge:
		game.forge.mask = 7
	arcade._mask = (1 << site) - 1
	var stand: Vector2 = arcade._floor.landmarks["site_%d" % site]
	game.eye.position = Vector3(stand.x, 1.64 + game.field.footing(stand), stand.y)
	game.eye.look_at(arcade._floor.targets[site])
	await _shot("game%d_%d_door" % [room, site])
	if not arcade.try_enter() or not arcade.active():
		print("FAULT game %d of room %d did not open: %s" % [site, room, arcade.prompt()])
		return
	await create_timer(2.5).timeout
	await _shot("game%d_%d_play" % [room, site])
	arcade.leave()
	await create_timer(0.3).timeout


func _run() -> void:
	if part in ["hall", "games"]:
		await _hall()
		return
	if part != "hotel":
		await _factory()
		return
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await create_timer(1.5).timeout
	await _shot("title")
	game._menu_action("settings")
	await _settings("title_settings", game.ui._screens["settings"])
	game.back()
	game.ui.get_button("StartButton").pressed.emit()
	await create_timer(1.0).timeout
	var j = game.journey
	j.visited = 2047
	j.last_away = 7
	j.kit.cash = 90000
	game.back()
	await _shot("pause")
	game.pages.menus._open_rooms(j, [2, 3, 4, 5, 8, 6, 9, 10, 7])
	await _shot("rooms")
	game.pages.show_page("settings")
	await _settings("settings", game.pages.menus)
	game.pages.show_page("door", 1)
	game.pages.menus.finish_report()
	await _shot("door")
	game.pages.show_page("freight")
	await _shot("freight")
	game.pages.show_page("pause")
	game.pages.menus.get_button("TitleButton").pressed.emit()
	await create_timer(0.5).timeout
	game.ui.get_button("StartButton").pressed.emit()
	await _shot("new_game")
	quit()
