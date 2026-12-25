extends "res://verify/focused/room_gallery.gd"
## Opens every hall and reads its goal the way a new player does: one action
## and what it gives, about 45 characters, and no second task beside it.
##   --headless --script res://verify/focused/goals.gd -- --save-dir=<empty dir>
const Tests = preload("res://verify/focused/fixture.gd")
const Options = preload("res://game/options.gd")
const Record = preload("res://game/campaign/activity_record.gd")
const LIMIT := 45
var t := Tests.new("goals")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--save-dir="):
			save = a.trim_prefix("--save-dir=")
	_run.call_deferred()


## Counts at the end are a reading, not words.
func _words(text: String) -> String:
	return RegEx.create_from_string("\\s+·?\\s*[\\d.k]+(/\\d+)?$|\\s+·\\s+game \\d of 3$").sub(text, "")


## The name of a game and what three of them give may use the second line.
func _good(text: String, where: String) -> void:
	t.check(":" in text and _words(text).length() <= LIMIT + (3 if "of 3" in text else 0) and not "J  " in text,
		"%s: '%s' is an action with its prize in %d characters" % [where, text, _words(text).length()])


func _run() -> void:
	var base := save
	for id in range(2, 11):
		room = id
		save = base.path_join("room%d" % id)
		journey = _prepare()
		set_meta("journey_session", journey)
		game = load("res://game/scale/grand_tour.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		for i in 12:
			await process_frame
		_unpause()
		await process_frame
		var where: String = journey.title(id)
		_good(game.hud.objective_label.text, where)
		t.check(game.notice_time <= 0 or not ("Ride" in game.notice or "Find" in game.notice or "Sweep" in game.notice),
			"%s: no second task in the message '%s'" % [where, game.notice])
		if game.arcade and game.arcade._mapped():
			if game.forge:
				game.forge.mask = 7
			for won in [0, 1, 3]:
				game.arcade._mask = won
				_good(game.arcade.game_goal(), "%s with %d won" % [where, Record.count_done(won)])
			game.arcade._mask = 0
			await _hint(where)
		game.queue_free()
		await process_frame
		await process_frame
	t.finish(self)


func _hint(where: String) -> void:
	var settings: Dictionary = journey.hotel.settings
	settings.erase("learned")
	var goal: String = game.arcade.game_goal()
	var shown: String = game.link.way_hint(goal)
	t.check(shown.begins_with("J  "), "%s: a new player is told once how to be led there" % where)
	game.arcade.clear_route()
	game.link.key(KEY_J)
	await process_frame
	await process_frame
	t.check(game.arcade.guiding() and Options.learned(settings, "games"), "%s: J leads the way" % where)
	_good(game.arcade.guide_goal().replace("Go to", ":Go to"), where + " on the way")
	game.arcade.clear_route()
	t.check(game.link.way_hint(goal).is_empty(), "%s: the hint is gone once used" % where)
