extends "res://verify/focused/connected_route.gd"
## Minutes in the Lobby and After Hours: a player who walks, looks, holds the
## button, sells and buys through the real game, from New Game to the Ballroom door.
##   --headless --fixed-fps 60 --script res://verify/focused/hotel_pace.gd -- --save-dir=<new dir>
## The pilot never hesitates, so its minutes are shorter than a person's. Compare
## them with the pilot's minutes on the reviewed build, which people took
## 3.6 and 3.3 (Lobby) and 1.6 and 1.8 minutes (After Hours) for.

func rehearse() -> void:
	Input.use_accumulated_input = false
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var h := Pilot.new()
	root.add_child(h)
	h.game = current_scene
	h.rehearsal = true
	await h.frames(3)
	var g = current_scene
	var last := [0,-1,false,false,false,-1,false]
	physics_frame.connect(func() -> void:
		if not is_instance_valid(g) or g.journey == null:
			return
		var l = g.ledger
		var at := "%5.1f s" % g.journey.clocks[l.room].seconds
		var marks := [l.room, l.level("vacuum"), l.relic, l.remote, l.fan, int(10.0*(1.0-float(l.fields[l.room].left)/l.fields[l.room].points.size())), l.ending]
		for i in marks.size():
			if marks[i] != last[i]:
				print("PACE ", at, " ", ["room","vacuum","skate","remote","fan","tenth","ending"][i], " ", marks[i], " cash ", l.cash)
		last.assign(marks))
	var ok: bool = await _lobby(h) and await h.report_at_door(1) and await h.choose(h.game.pages.menus,"TravelButton") \
			and await Hotel.run_club(h)
	print("PACE lobby=%.2f club=%.2f min complete=%s" % [g.journey.clocks[0].seconds/60.0, g.journey.clocks[1].seconds/60.0, ok])
	if ok:
		g.shutdown()


## The way the goals lead: the two finds, three hand bags, the vacuum, the rest.
func _lobby(h: Pilot) -> bool:
	if not await h.select_campaign(false) or not await Hotel._ready_for_input(h):
		return false
	var l = h.game.ledger
	var field = l.fields[0]
	for id: StringName in Hotel.LobbyShow.FINDS:
		while not h.game.lobby.done[id]:
			if l.bag_full() and not await h.unload():
				return false
			var best := -1
			for piece: int in h.game.lobby._ids[id]:
				if field.alive[piece] and (best < 0 or h.position2().distance_to(field.points[piece]) < h.position2().distance_to(field.points[best])):
					best = piece
			if not await Hotel._pull(h, field, best):
				return false
	for upgrade in ["vacuum", "width"]:
		var price: int = l.UPGRADES[upgrade][2][0]
		if not await Hotel._clean(h, 0, 520, func(): return l.cash + l.pending >= price) or not await h.unload() or not await h.buy(upgrade):
			return false
		if h.game.mode == "shop":
			await h.tap(KEY_ESCAPE)
	return await Hotel._clean(h, 0, 520, func(): return field.left == 0) and await h.unload()
