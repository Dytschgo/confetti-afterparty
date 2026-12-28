extends SceneTree
## Every menu in the real game, photographed and checked for layout faults.
##   python scripts/gpu_run.py -- [--resolution 1920x1080] --script res://verify/focused/menu_gallery.gd -- \
##     --save-dir=<new dir> --out=<dir> [--part=hotel|works|boss|hall|games] [--room=4]
##     [--sizes=1280x720,3440x1440] [--text=1.3] [--pad]
## hall: the playing screen, shop, menus and room card of one hall. games: its three games.
const Games = preload("res://verify/focused/games_open_close.gd")
const Staged = preload("res://verify/fixtures/staged_skills.gd")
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
var failures := 0
var captures := 0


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
	if out.is_empty() or save.is_empty() or DisplayServer.get_name() == "headless" \
			or part not in ["hotel", "works", "boss", "hall", "games"] \
			or (part == "hall" and (room < 2 or room > Staged.Journey.LAST)) \
			or (part == "games" and not Games.Arcade.available(room)):
		printerr("menu_gallery needs the renderer, --out, --save-dir and a valid part and room")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		printerr("Could not create " + out)
		quit(2)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	_run.call_deferred()


func _fault(message: String) -> void:
	failures += 1
	printerr("FAULT " + message)


func _until(label: String, ready: Callable) -> bool:
	if await Games.wait_for(self, ready):
		return true
	_fault("timed out waiting for " + label)
	return false


func _shot(label: String) -> void:
	# Let the short menu transitions settle after reaching the requested state.
	await create_timer(0.4).timeout
	if Controls.pad_active != pad:
		Controls.pad_active = pad
		Controls._mark()
	if sizes.is_empty():
		await _take(label)
	for size in sizes:
		DisplayServer.window_set_size(size)
		if not await _until(label + " at " + str(size), func(): return root.size == size):
			return
		await _take("%s_%d" % [label, size.x])


func _take(label: String) -> void:
	# The real mouse may have moved since: hold the hands the pictures ask for.
	for i in 2:
		if Controls.pad_active != pad:
			Controls.pad_active = pad
			Controls._mark()
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var file := out.path_join(label + ".jpg")
	if not image or image.is_empty() or image.save_jpg(file, 0.95) != OK:
		_fault("could not capture " + file)
	else:
		captures += 1
	if part == "games":
		var arcade = game.arcade
		var problem := ""
		if arcade._guide:
			problem = guide_caption_fault(arcade._guide, game.pages.subtitles)
		elif room == Games.Arcade.Record.TIDAL and arcade._site == 0 and Games.playable(arcade) \
				and game.pages.subtitles.visible:
			problem = whale_caption_fault(arcade._attempt.screen, game.pages.subtitles)
		if problem:
			_fault("%s: %s" % [label, problem])
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			for child in layer.get_children():
				if child is Control and child.is_visible_in_tree():
					for fault in Fit.faults(child):
						_fault("%s: %s" % [label, fault])


## Fit checks one canvas at a time. The room captions and arcade tutorial
## belong to separate canvases, so compare them in viewport coordinates.
static func guide_caption_fault(guide, subtitles) -> String:
	if not subtitles.visible:
		return ""
	var plate: Control = subtitles.plate
	var caption: Rect2 = plate.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, plate.size)
	var panel: Rect2 = guide.card.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, guide.card.size)
	if caption.intersects(panel.grow(6.0)):
		return "subtitle %s overlaps guide %s" % [caption, panel]
	if not plate.is_visible_in_tree() or plate.get_canvas_layer_node().layer < guide.get_canvas_layer_node().layer:
		return "subtitle is hidden behind the guide dimmer"
	return _caption_fit(subtitles, caption)


## The checklist and finder are drawn directly, so Fit cannot see them.
static func whale_caption_fault(screen, subtitles) -> String:
	var plate: Control = subtitles.plate
	if not plate.is_visible_in_tree() or subtitles.line.text.is_empty():
		return "missing Whale Gallery subtitle"
	var caption: Rect2 = plate.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, plate.size)
	var camera: Transform2D = screen.get_global_transform_with_canvas()
	var finder: Rect2 = camera * screen.viewfinder_rect()
	var journal: Rect2 = camera * screen.checklist_rect()
	var badge_bottom: Vector2 = camera * (screen.deco_safe().position + Vector2(0, 44))
	var centre: Vector2 = camera * (screen.size * 0.5)
	if caption.position.y < badge_bottom.y + 6.0:
		return "subtitle %s crowds the Whale Gallery title" % caption
	if caption.end.x > centre.x - 6.0:
		return "subtitle %s reaches the centre of the viewfinder" % caption
	if caption.intersects(finder.grow(6.0)) or caption.intersects(journal.grow(6.0)):
		return "subtitle %s crowds finder %s or checklist %s" % [caption, finder, journal]
	return _caption_fit(subtitles, caption)


static func _caption_fit(subtitles, caption: Rect2) -> String:
	var plate: Control = subtitles.plate
	if not plate.get_viewport_rect().encloses(caption) or not plate.get_global_rect().encloses(subtitles.line.get_global_rect()) \
			or not plate.get_global_rect().encloses(subtitles.speaker.get_global_rect()) \
			or subtitles.line.get_line_count() != subtitles.line.get_visible_line_count():
		return "subtitle is cut off at %s" % caption
	return ""


## Each page of the settings card that is open now.
func _settings(label: String, host: Node) -> void:
	var panel = host.find_child("SettingsPanel", true, false)
	if not panel or not panel.is_visible_in_tree():
		_fault(label + " did not open")
		return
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
	if not await _until(part + " ready", func():
		if not host._active or host._switching:
			return false
		if part == "works":
			return host._active.phase == "explore" and host._active.hud.is_inside_tree()
		return host._active._built and host._active._state in [&"intro", &"fight"]):
		return
	if part == "boss":
		host._active.ai_enabled = false
		host._active.skip_intro()
		if not await _until("boss fight", func(): return host._active._state == &"fight"):
			return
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
		var damage := {"blade": 580.0, "gun": 420.0, "riposte": 230.0, "annihilator": 170.0}
		host._active._hud.show_victory({"time_seconds": 312.0, "tries": 3, "flasks_used": 3,
			"confetti_spent": 125000000, "damage_by": damage})
		var report = host._active._hud._report
		# Rows count up in sequence. Wait through the last one, not just the clock.
		if not await _until("settled victory report", func():
			return report.is_visible_in_tree() and report._rows.size() == damage.size() \
					and report._rise(0.12 * damage.size()) == 1.0):
			return
		await _shot("boss_victory")


func _profile():
	var profile = load("res://game/campaign.gd").new()
	profile.open(save, true)
	var hotel = load("res://game/ledger.gd").new()
	hotel.setup(4819, profile.hotel_path)
	profile.check_hotel(hotel)
	var j = load("res://game/campaign/journey.gd").new()
	j.collection = true
	if not j.open(profile, hotel) or not j.begin():
		return null
	j.visited = 2047
	j.kit.cash = 475000000
	var ranks := {"phantom_express": Staged.Ring.PAIR_LEVEL, "typhoon_drones": Staged.Ring.PAIR_LEVEL, "annihilator": 2}
	if not Staged.equipment(j, {"vacuum": 1, "motor": 8, "bag": 9}) or not Staged.prepare(j, ranks) \
			or j.kit.belt.equipped_ids() != ranks.keys() or j.kit.belt.boss_passives() != ["overdrive", ""]:
		return null
	hotel.settings["text_size"] = text
	j._select(room)
	return j


func _hall() -> void:
	var journey = _profile()
	if not journey:
		_fault("could not stage equipment, three skills and Overdrive on a new profile")
		return
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	if not await _until("hall %d" % room, func(): return game.ready_to_save and game.playing and game.journey.current == room):
		return
	if part == "games":
		for site in 3:
			if not await _play(site):
				return
		return
	if game.arcade:
		game._message("%s complete   ·   2 of 3 won   ·   Venue Surge +25%% for 30 s" % Games.Arcade.NAMES[room][1])
	if not journey.kit.belt.activate_skill("typhoon_drones"):
		_fault("could not activate the second equipped skill")
		return
	await _shot("hall%d_play" % room)
	game.journey.kit.belt.tick(9.0)
	await _shot("hall%d_waiting" % room)
	game.link.key(KEY_B)
	if not await _until("hall shop", func(): return game.shopping and game.pages.shop and game.pages.shop.is_visible_in_tree()):
		return
	for id: String in ["motor", "bag"]:
		game.pages.shop._rows[id].grab_focus()
		await _shot("hall%d_shop_%s" % [room, id])
	game.pages.shop.open_tree("annihilator")
	if not await _until("skill tree", func(): return game.pages.shop._tree_open):
		return
	await _shot("hall%d_tree" % room)
	game.pages.show_page("pause")
	await _shot("hall%d_pause" % room)


func _play(site: int) -> bool:
	var arcade = game.arcade
	var label := "game%d_%d" % [room, site]
	if not Games.approach(game, site):
		_fault(label + " missing entrance")
		return false
	await _shot(label + "_door")
	if not await Games.enter(self, arcade, site, true, _shot.bind(label + "_guide")):
		_fault("%s did not open through the guide, stage=%d %s" % [label, arcade._opening, arcade.prompt()])
		return false
	await _shot(label + "_play")
	if not Games.playable(arcade):
		_fault(label + " closed before the win")
		return false
	_stage_finish(arcade._attempt.game)
	if not await _until(label + " victory", func(): return arcade._won and not arcade._result.is_empty()):
		return false
	await _shot(label + "_won")
	arcade.leave()
	return await _until(label + " return", Games.returned.bind(game))


## These counters describe the last move. A bare win flag would photograph
## a completed freight job with zero loads and a boat still at the start.
func _stage_finish(model) -> void:
	if room == Games.Arcade.Record.OCEAN:
		model.score = model.goal() - 1
		match model.site:
			model.Site.DEPARTURES:
				model.approach = 1.0
				model.throw_lever(model.tag())
			model.Site.FREIGHT:
				model.cargo = model.pad()
				model.trolley = model.cargo
				model.lower()
			model.Site.ISLAND:
				model.race_time = 58.0
				model.boat_x = model.next_pair().x
				model.distance = model.next_pair().y - 0.06
				model.speed = 12.0
	elif room == Games.Arcade.Record.EXPRESS:
		match model.site:
			model.Site.JUNCTION:
				model.score = model.PARCEL_TARGETS.size() - 1
				model.parcel_index = model.score
				model.dispatch_train()
				model.train_route = model.target_depot()
				model.train_t = 0.99
			model.Site.VELVET:
				for step in 20:
					if model.won:
						break
					var hint: Array = model.velvet_hint()
					if hint.is_empty():
						break
					model.select_trunk(hint[0])
					var horizontal: bool = model.trunks[hint[0]].horiz
					model.velvet_direction(Vector2i(hint[1], 0) if horizontal else Vector2i(0, hint[1]))
			model.Site.SUMMIT:
				model.started = true
				model.cart_s = (model.BAY_S_MIN + model.BAY_S_MAX) * 0.5
	else:
		model.won = true


func _run() -> void:
	match part:
		"hall", "games": await _hall()
		"works", "boss": await _factory()
		"hotel": await _hotel()
	print("MENU GALLERY %s: %d captures, %d faults" % [part, captures, failures])
	quit(1 if failures or not captures else 0)


func _hotel() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	if not await _until("title", func(): return game.mode == "title" and not game.switching and game.ui != null):
		return
	await _shot("title")
	game._menu_action("settings")
	await _settings("title_settings", game.ui._screens["settings"])
	game.back()
	game.ui.get_button("StartButton").pressed.emit()
	if not await _until("new campaign", func(): return game.mode == "play" and game.started and game.journey != null):
		return
	var j = game.journey
	j.visited = 2047
	j.last_away = 7
	j.kit.cash = 90000
	game.back()
	await _shot("pause")
	game.pages.menus.open_places(j)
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
	if not await _until("return to title", func(): return game.mode == "title" and not game.switching):
		return
	game.ui.get_button("StartButton").pressed.emit()
	if not await _until("new game confirmation", func(): return game.mode == "confirm_new"):
		return
	await _shot("new_game")
