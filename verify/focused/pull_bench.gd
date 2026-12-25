extends "res://verify/focused/room_gallery.gd"
## What one pull of the vacuum costs the processor, step by step. Headless.
## Options of room_gallery.gd. Walks a line of pulls over the floor of a hall.


func _middle(s: Array) -> String:
	s.sort()
	return "%.2f/%.2f/%.2f" % [s[s.size()/2]/1000.0, s[int(s.size()*0.95)]/1000.0, s[-1]/1000.0]


func _run() -> void:
	journey = _prepare()
	set_meta("journey_session", journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.0)
	_unpause()
	game.set_physics_process(false)
	var field = game.field
	var view = game.view
	view.animate(0.016, game.eye.position)
	var limit: int = journey.kit.ordinary_limit(game.tour.power(24))
	var radius: float = game._brush_radius(false)
	var reach: float = game._base_reach(false)
	var spent := {}
	var add := func(name: String, since: int) -> void:
		spent.get_or_add(name, []).append(Time.get_ticks_usec()-since)
	print("PULL room=%d limit=%d radius=%.2f reach=%.2f grid=%dx%d" % [room, limit, radius, reach, field.cols, field.rows])
	for i in 160:
		var a := TAU*i/160.0
		var stand := Vector3(3.6*sin(a), 1.64, 1.5+3.6*cos(a))
		var way := (Vector3(5.5*sin(a+0.5), 0.0, 1.5+5.5*cos(a+0.5))-stand).normalized()
		var t := Time.get_ticks_usec()
		field.aim(stand, way, reach)
		add.call("aim", t)
		t = Time.get_ticks_usec()
		var n: int = field.pull(stand, way, limit, radius, reach, false)
		if n == 0:
			continue
		add.call("pull", t)
		spent.get_or_add("chunks", [])
		t = Time.get_ticks_usec()
		view.apply_pull(false, true)
		add.call("apply", t)
		spent.chunks.append(view.refreshed*1000)
		if game.updraft:
			t = Time.get_ticks_usec()
			game.updraft.refresh()
			add.call("updraft", t)
		t = Time.get_ticks_usec()
		game.link.refresh()
		add.call("link", t)
		t = Time.get_ticks_usec()
		game._advance_room_show(true, false)
		add.call("show", t)
		t = Time.get_ticks_usec()
		view.animate(0.016, stand)
		add.call("animate", t)
		game.hud_key = ""
		t = Time.get_ticks_usec()
		game._update_hud()
		add.call("hud", t)
		t = Time.get_ticks_usec()
		game._show_target(true, false)
		add.call("target", t)
		if game.forge:
			t = Time.get_ticks_usec()
			game.forge.refresh(field)
			add.call("forge", t)
		if game.deliveries:
			t = Time.get_ticks_usec()
			game.deliveries.tick(0.016)
			add.call("deliveries", t)
	for name in spent:
		print("PULL room=%d %-10s n=%d ms p50/p95/max %s" % [room, name, spent[name].size(), _middle(spent[name])])
	quit()
