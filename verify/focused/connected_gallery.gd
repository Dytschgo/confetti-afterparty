extends SceneTree
## Continue the connected hotel route. WholeFloor drives fixed 60 Hz gameplay
## ticks from the earned loadout. No prefilled masks, pose writes or Find.
const Hotel = preload("res://verify/focused/hotel_complete.gd")
const Route = preload("res://verify/focused/connected_route.gd")
const WholeFloor = preload("res://verify/focused/whole_floor.gd")
const Fixture = preload("res://verify/focused/fixture.gd")


static func _walk(h, pilot, point: Vector2) -> bool:
	var g = pilot.game
	var delta := point - Vector2(g.eye.position.x,g.eye.position.z)
	pilot._turn(Vector3(delta.x,-0.3*delta.length(),delta.y))
	h.key_event(KEY_W,true)
	for tick in 600:
		await h.ticks(1)
		if Vector2(g.eye.position.x,g.eye.position.z).distance_to(point) < 0.14:
			h.key_event(KEY_W,false)
			await h.ticks(1)
			return true
	h.key_event(KEY_W,false)
	return h.expect(false,"blocked approaching %s from %s" % [point,g.eye.position])


static func _door(h, pilot, door) -> bool:
	var g = pilot.game
	if not await _walk(h,pilot,door.approach()):
		return false
	pilot._turn(door.global_position + Vector3.UP*1.6 - g.eye.global_position)
	await h.ticks(2)
	if not h.expect(g.doors.facing(g.eye) == door,"facing " + door.destination):
		return false
	await h.tap(KEY_E)
	return true


static func _paintings(h, pilot, read_key := false) -> bool:
	var g = pilot.game
	for id in [2,1,0]:
		var site: Vector2 = g.hunt.sites[id]
		if not await _walk(h,pilot,site + Vector2(0,-1.05)):
			return false
		pilot._turn(Vector3(site.x,0.03,site.y)-g.eye.position)
		var before: int = g.hunt.found
		await h.tap(KEY_E)
		if not h.expect(g.hunt.found == (before | (1<<id)) and g.hunt.placed == 0,
				"E lifts exposed portrait %d" % id):
			return false
		if id==1 and not h.expect(g.link.goal()=="Pick up the last portrait: Winter Garden"
				and g.link.guidance().is_normalized(),"one picture still on the floor"):
			return false
		# Picking up the bulldog first must leave the guest's clue on the floor.
		# It changes as soon as we carry the middle portrait, before hanging it.
		if read_key and id in [2,1] and not await _key_note(h,g,id==2):
			return false
	# Look at the same door with all frames carried. The next task changes
	# but E must still leave the player in control until all three are hung.
	if not await _door(h,pilot,g.doors.forward):
		return false
	if not h.expect(g.playing and g.link.prompt().is_empty() and g.link.goal() in g.hunt.PRIZES
			and g.link.guidance().is_normalized() and not g.doors.forward.unlocked
			and g.hunt.found==7 and g.hunt.placed==0 and not g.journey.can_travel(3),
			"carried portraits lead to the gallery without opening Winter Garden"):
		return false
	# Enter through the south opening. Cross the baffles along the runner.
	for p in [Vector2(8.9,8.85), Vector2(16.25,8.85)]:
		if not await _walk(h,pilot,p):
			return false
	if not h.expect(g.link.goal() in g.hunt.PRIZES and g.hunt.found==7 and g.hunt.placed==0,
			"carried portraits keep their prize while crossing the gallery"):
		return false
	for id in [2,1,0]:
		var panel: Node3D = g.gallery.panels[id]
		if not await _walk(h,pilot,Vector2(16.25,panel.global_position.z)):
			return false
		pilot._turn(panel.global_position-g.eye.global_position)
		var before: int = g.hunt.placed
		await h.tap(KEY_E)
		var mask: int = before | (1<<id)
		if not h.expect(g.hunt.placed == mask and g.gallery.inspected == mask
				and g.doors.forward.unlocked == (mask == 7), "seat %d and refresh door" % id):
			return false
	for p in [Vector2(16.25,-8.85), Vector2(8.9,-8.85)]:
		if not await _walk(h,pilot,p):
			return false
	return true


static func _no_count_banner(g) -> bool:
	var notice: String = g.notice if g.notice_time>0.0 else ""
	var toast: String = g.hud.toasts.words if g.hud.notice_panel.is_visible_in_tree() else ""
	for text: String in [notice,toast]:
		if text==g.hunt.progress() or "/3" in text:
			return false
	return true


static func _key_note(h, g, on_floor: bool) -> bool:
	var guest_on_floor: bool = (g.hunt.found & (1<<1))==0
	if not h.expect(guest_on_floor==on_floor, "Room 101 portrait is in the expected place"):
		return false
	var kit = g.journey.kit
	var rewards := [kit.cash,kit.capacity(),kit.count,kit.pending()]
	var before: Dictionary = g.hunt.snapshot()
	await h.tap(KEY_I)
	var card = g.finds.current
	if not h.expect(card!=null and not g.playing,"inspect the earned guest key"):
		return false
	var title := ""
	var receipt: Label
	for child in card.panel.get_children():
		if child is Label and child.is_visible_in_tree():
			match child.theme_type_variation:
				&"Display": title = child.text
				&"Heading": receipt = child
	if not h.expect(title=="Room 101" and receipt!=null and receipt.text=="Tip already paid",
			"Room 101 shows the paid tip on reinspection"):
		return false
	var body: Label = card.body
	var clue := ("Look for his portrait on the Ballroom floor." if on_floor
			else "His portrait belongs in the east gallery.")
	if not h.expect(body!=null and body.is_visible_in_tree() and body.visible_ratio==1.0
			and body.text.ends_with(clue) and body.text.count("portrait")==1, "Room 101 clue: " + clue):
		return false
	# Measure the space on the current card, including any wrapped lines.
	var lines := body.get_line_count()
	if not h.expect(lines>0 and body.get_visible_line_count()==lines and lines*body.get_line_height()<=body.size.y
			and receipt.get_rect().end.y<=body.position.y and body.get_rect().end.y<=card.button.position.y
			and Rect2(Vector2.ZERO,card.panel.size).encloses(body.get_rect()),
			"Room 101 clue fits between receipt and Continue (%d/%d lines visible)" % [body.get_visible_line_count(),lines]):
		return false
	await h.tap(KEY_ENTER)
	if not h.expect(g.playing and g.finds.current==null and g.hunt.snapshot()==before
			and [kit.cash,kit.capacity(),kit.count,kit.pending()]==rewards,
			"Enter resumes without changing portraits, cash, bag slots or paper"):
		return false
	return h.expect(_no_count_banner(g),"no repeated portrait count after reading the key")


static func run_gallery(h: Route.Pilot, read_key := false) -> bool:
	var tree := h.get_tree()
	var j = h.game.journey
	var score = h.game.room_music
	if not await h.choose(h.game.pages.menus,"TravelButton"):
		return false
	# Keep the driver above the two scenes. The previous hotel is released.
	await h.frames(5)
	var g = tree.current_scene
	if not h.expect(g != null and j.current == 2 and g.tour == j.tour and g.playing and g.music == score and score._active
			and g.field.live_count == 1000000 and g.hunt.found == 0 and g.hunt.placed == 0
			and j.kit.level("find") == 0 and j.kit.serviced, "fresh earned Sunrise Ballroom"):
		return false
	var pilot := WholeFloor.Route.new()
	var result := pilot.drive(g)
	print("CONNECTED BALLROOM ",JSON.stringify(result))
	if not h.expect(result.ok and result.initial == 1000000 and result.station_paid == 1000000
			and g.field.lost_key and g.lost_key.value == 25 and j.kit.count == 0
			and j.kit.cash == 1002340 + Hotel.LOBBY_TIPS + Hotel.CLUB_TIPS and not g.field.live_count, "all 1M paid plus $25 key, no Find"):
		return false
	await h.frames(5)
	if read_key and not await _key_note(h,g,true):
		return false
	if not await _door(h,pilot,g.doors.forward):
		return false
	if not h.expect(g.playing and not j.can_travel(3) and not g.doors.forward.unlocked
			and j.current == 2, "100% paper alone cannot open Winter Garden"):
		return false
	if not h.expect(g.link.prompt().is_empty() and g.link.goal()=="Pick up a portrait · 0/3 found"
			and g.hud.objective_label.is_visible_in_tree() and g.hud.objective_label.text==g.link.goal()
			and g.link.guidance().is_normalized() and _no_count_banner(g),
			"locked plaque shows count once with a floor clue and compass"):
		return false
	print("CONNECTED forward E correctly blocked at 1M with no paintings")
	if not await _paintings(h,pilot,read_key):
		return false
	if read_key and not await _key_note(h,g,false):
		return false
	if not await _door(h,pilot,g.doors.forward):
		return false
	if not h.expect(j.can_travel(3) and g.pages.mode == "door" and g.pages.target == 3,
			"three pictures open Winter Garden report"):
		return false
	var slot: int = score._slots.find(score._room)
	var audio: AudioStreamPlayer = score._players[slot if slot >= 0 else 0]
	var playhead := audio.get_playback_position()
	var play_time: float = j.pace().seconds
	await h.frames(84)
	# Fixed-step play can advance an entire report between two mixer callbacks.
	var deadline := Time.get_ticks_msec()+750
	while audio.get_playback_position()==playhead and Time.get_ticks_msec()<deadline:
		await h.frames(1)
	if not h.expect(g.music == score and score._active and score._gain>0.0 and audio.playing and not audio.stream_paused \
			and audio.get_playback_position() != playhead and j.pace().seconds==play_time and g.pages.mode=="door",
			"the Ballroom track advances under the report while the cleanup clock holds"):
		return false
	await h.tap(KEY_ESCAPE)
	if not h.expect(g.playing and j.current == 2, "cancel forward door"):
		return false
	if not await _door(h,pilot,g.doors.lobby):
		return false
	if not h.expect(g.pages.mode == "door" and g.pages.target == 0,"hotel return report"):
		return false
	if not await h.choose(g.pages.menus,"TravelButton"):
		return false
	await h.frames(5)
	h.game = tree.current_scene
	if not h.expect(h.game.room_music == score and score._active and j.hotel.ending and j.hotel.fan and not h.game.ui.hud.lane_panel.visible,"fan result stays in the club"):
		return false
	return h.expect(j.current == 0 and j.last_away == 2 and h.game.mode == "play" and h.game.journey == j
			and j.hotel_clean() and j.kit.cash == 1002340 + Hotel.LOBBY_TIPS + Hotel.CLUB_TIPS and j.kit.serviced and j.rooms["2"].live == 0
			and j.rooms["2"].gallery_mask == 7, "back in clean Lobby with paid Ballroom and all exhibits")


# The driver survives scene replacement. Reopen from files only, then use
# the ordinary title action, with no in-memory journey passed to main.
func _reopen(h: Route.Pilot) -> bool:
	await h.tap(KEY_ESCAPE)
	if not h.expect(h.game.mode == "pause", "pause after Lobby return"):
		return false
	if not await h.choose(h.game.pages.menus,"TitleButton"):
		return false
	if not h.expect(h.game.mode == "title" and not has_meta("journey_session"), "close to title"):
		return false
	var previous = h.game.journey
	if not h.expect(reload_current_scene() == OK, "reload hotel from isolated checkpoint"):
		return false
	await scene_changed
	h.game = current_scene
	await h.frames(4)
	if not await h.select_campaign(true):
		return false
	var j = h.game.journey
	return h.expect(h.game.mode == "play" and j != previous and j.current == 0 and j.last_away == 2
			and j.records.generation == previous.records.generation and j.warning.is_empty()
			and j.hotel_clean() and j.rooms["2"].gallery_mask == 7 and j.rooms["2"].gallery_found == 7
			and j.rooms["2"].live == 0 and j.kit.items.has("key101")
			and j.kit.serviced and j.kit.cash == 1002340 + Hotel.LOBBY_TIPS + Hotel.CLUB_TIPS and j.kit.count == 0 and j.kit.level("motor") == 3
			and j.kit.level("wide") == 1 and j.can_travel(2), "fresh Resume offers the cleared Ballroom")


func _initialize() -> void:
	rehearse.call_deferred()


func rehearse() -> void:
	var dir := Fixture.arg("save-dir")
	if OS.get_cmdline_user_args() != PackedStringArray(["--save-dir=" + dir]) \
			or not dir.is_absolute_path() or DirAccess.dir_exists_absolute(dir) or FileAccess.file_exists(dir) \
			or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	Engine.time_scale = 3.0
	Input.use_accumulated_input = false
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var h := Route.Pilot.new()
	root.add_child(h)
	h.game = current_scene
	h.rehearsal = true
	await h.frames(3)
	if not await Route.run_hotel(h) or not await run_gallery(h,true) or not await _reopen(h):
		h.fail("connected gallery route incomplete")
		return
	print("FOCUSED connected-gallery PASS: 1900 + 1M, three portraits, Lobby via E, Resume")
	h.game.shutdown()
