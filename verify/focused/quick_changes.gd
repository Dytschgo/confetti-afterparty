extends "res://verify/focused/card_breaks.gd"
## There and back without looking round, behind the real card. The next change
## starts in the first picture after the last one, twice from the same press,
## while the hall still lines up its deliveries beside the game.
##   --rooms=10,7   --collection-06   (real time)

func _run() -> void:
	t.case_name = "quick-changes"
	Input.use_accumulated_input = false
	var rooms := Array(Fixture.arg("rooms").split(",")).map(func(s: String) -> int: return int(s))
	if not t.check(_stage(11) and await _title(true) and await _travel(0) and await _travel(rooms[-1]),"start from a finished route"):
		t.finish(self)
		return
	set_meta("room_card",true)
	var orphans := 0.0
	var before := Facts.of(current_scene.journey)
	for lap in 3:
		for target: int in rooms:
			if current_scene.journey.current == target:
				continue
			if not t.check(current_scene.journey.can_travel(target),"room %d leads to room %d" % [current_scene.journey.current,target]):
				t.finish(self)
				return
			_go(target)
			if is_instance_valid(current_scene) and Card.live == null:
				await process_frame
			var from := Time.get_ticks_msec()
			while (Card.live or current_scene == null or not current_scene.is_node_ready()) and Time.get_ticks_msec()-from < FINISHED*1000:
				await process_frame
			var j: Journey = current_scene.journey
			var whole: bool = current_scene.scene_file_path != VENUE or current_scene.ready_to_save
			if not t.check(Card.live == null and j.current == target and whole,"room %d stands, %.1f s" % [target,(Time.get_ticks_msec()-from)/1000.0]):
				t.finish(self)
				return
			if current_scene.scene_file_path == VENUE:
				t.check(ResourceLoader.has_cached(VENUE) and Card._reading != VENUE,
						"the shared hall template is ready for another trip without a background reload")
		if lap == 0:
			await _frames(40)
			orphans = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	await _frames(40)
	t.check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans,"no half built room is left behind")
	var after := Facts.of(current_scene.journey)
	for key in ["left","cash","bag","levels","skills","items","lifetime"]:
		t.check(before[key] == after[key],key+" is the same after all changes")
	# Leave the last hall at once by closing the window.
	if t.failures == 0:
		print("FOCUSED quick-changes PASS: ",t.passes," checks, 0 failures")
		_go(rooms[0])
		await _until(func() -> bool: return Card.live != null,5)
		while Card.live:
			await process_frame
		_close_window()
	else:
		t.finish(self)
