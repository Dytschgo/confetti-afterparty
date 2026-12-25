extends "res://verify/focused/whole_game.gd"
## One hall in real time, with everything that makes a sound: arrival, held
## suction, every skill, shop, sale, a hall game, a locked door. Meanwhile no
## two voices speak at once. Afterwards, with all keys let go, no loop runs
## that did not run before. Also: a script that takes the mouse gives it back.
##   --place=0..11  --collection-06   (real time: run without --fixed-fps)
const REST := 3.5
var speaking := 0.0
var worst := 0.0
var who := ""
var ticks := 0
var heard := {}

func _run() -> void:
	t.case_name = "watch-list"
	Input.use_accumulated_input = false
	var place := int(Fixture.arg("place","2"))
	if not t.check(_stage(place) and await _title(true),"start at place %d" % place):
		t.finish(self)
		return
	process_frame.connect(_listen)
	if place == 11:
		await _works()
	else:
		await _busy(place)
	t.check(worst < 0.15,"place %d: never two voices at once%s" % [place,"" if worst < 0.15 else " (%.1f s: %s)" % [worst,who]])
	print("VOICES ",heard.keys())
	if place == 0:
		_mouse_rule("res://game")
	process_frame.disconnect(_listen)
	if current_scene:
		current_scene.free()
	await create_timer(0.4).timeout
	t.finish(self)

func _players() -> Array:
	var all: Array = []
	for type in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		all.append_array(root.find_children("*",type,true,false))
	return all.filter(func(p: Node) -> bool: return p.playing and not p.stream_paused and p.stream != null)

func _listen() -> void:
	var now := Time.get_ticks_msec()
	var step := minf(0.05,(now-ticks)/1000.0) if ticks else 0.0
	ticks = now
	var voices := _players().filter(func(p: Node) -> bool: return p.bus == &"Voice" and p.volume_db > -50.0)
	for p: Node in voices:
		heard[p.stream.resource_path.get_file()] = true
	speaking = speaking+step if voices.size() > 1 else 0.0
	if speaking > worst:
		worst = speaking
		who = " + ".join(voices.map(func(p: Node) -> String: return p.stream.resource_path.get_file()))

func _loops() -> Dictionary:
	var out := {}
	for p: Node in _players():
		var s: AudioStream = p.stream
		var endless: bool = s.get("loop") == true or (s is AudioStreamWAV and s.loop_mode != AudioStreamWAV.LOOP_DISABLED)
		if endless and p.volume_db > -45.0 and not "room_music" in s.resource_path:
			out[str(p.name)+" "+s.resource_path.get_file()] = true
	return out

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _same_loops(before: Dictionary, where: String) -> void:
	var stuck := []
	# A train or a wave may just be passing. What matters is that it ends.
	for i in 60:
		stuck = _loops().keys().filter(func(id: String) -> bool: return not before.has(id))
		if stuck.is_empty():
			break
		await _wait(0.5)
	t.check(stuck.is_empty(),"%s: no sound goes on after letting go %s" % [where,stuck])

func _hold_button(seconds: float) -> void:
	_mouse(true)
	await _wait(seconds)
	_mouse(false)

func _busy(place: int) -> void:
	var g = current_scene
	var j: Journey = g.journey
	var hotel: bool = g.scene_file_path == HOTEL
	var where := "place %d" % place
	await _wait(1.2)
	var before := _loops()
	if hotel:
		var p: Vector2 = g.ledger.fields[place].points[_alive(1)[0]]
		await _stand(p+Vector2(0,1.3),Vector3(p.x,0.05,p.y))
	else:
		var p: Vector3 = g.field.nearest(Vector3(0,1.6,4))
		await _look(Vector2(p.x,p.z+1.5),p)
	await _hold_button(1.5)
	for id in j.kit.belt.IDS+Journey.Kit.Skills.plugin_ids():
		if not j.kit.belt.skill_level(id):
			continue
		j.kit.belt.equip(0,id)
		if id == "shock":
			j.kit.belt.charge = j.kit.belt.max_charge()
		await _tap(KEY_Q)
		await _hold_button(0.3)
	if hotel:
		var s: Vector2 = g.venue.station()
		await _stand(s+Vector2(0,1.2),Vector3(s.x,1,s.y))
	else:
		await _look(g.Station.CENTER+Vector2(0,1.9),Vector3(g.Station.CENTER.x,1.0,g.Station.CENTER.y))
	await _tap(KEY_E)
	await _wait(0.4)
	await _shop(where)
	await _wait(0.3)
	if not hotel and g.arcade and g.arcade._mapped() and not g.arcade._needs_seals():
		for site in 3:
			g.arcade._mask |= (1 << site)-1
			await _look(g.arcade._floor.landmarks["site_%d" % site],g.arcade._floor.targets[site])
			await _tap(KEY_E)
			_key(KEY_W,true)
			_key(KEY_SPACE,true)
			await _wait(0.6)
			_key(KEY_W,false)
			_key(KEY_SPACE,false)
			if g.arcade.active():
				g.arcade.leave()
			await _wait(0.2)
	if hotel:
		await _hotel_door(place,false)
	else:
		await _hall_door(j.current,false)
	await _wait(REST)
	await _same_loops(before,where)

func _works() -> void:
	if not await _hall_door(Journey.Identity.FINAL,true):
		t.check(false,"walk into the Works")
		return
	var host = current_scene
	await _wait(1.0)
	var before := _loops()
	await _hold_button(1.0)
	_key(KEY_W,true)
	await _wait(1.0)
	_key(KEY_W,false)
	await _wait(1.5)
	await _same_loops(before,"the Works")
	var valley: int = host._active.get_instance_id()
	host._active.trigger_test_detonate_all()
	await _until(func() -> bool: return host._active != null and host._active.get_instance_id() != valley,30)
	var boss = host._active
	boss.skip_intro()
	await _wait(2.0)
	for action in [&"light",&"dodge",&"strong",&"jump"]:
		boss.press_action(action)
		await _wait(0.5)
	boss.apply_test_damage_boss(boss.get_state().boss_max_hp*0.6)
	await _wait(3.0)
	boss._on_menu_action(&"lobby")
	if t.check(await _scene(HOTEL),"back in the Lobby"):
		await _wait(1.5)
		var left := _loops().keys().filter(func(id: String) -> bool: return "boss" in id.to_lower() or "valley" in id.to_lower())
		t.check(left.is_empty(),"nothing of the fight sounds on in the Lobby %s" % [left])

## Headless and test windows never take the pointer, so read the scripts.
func _mouse_rule(folder: String) -> void:
	for sub in DirAccess.get_directories_at(folder):
		_mouse_rule(folder.path_join(sub))
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			var text := FileAccess.get_file_as_string(folder.path_join(file))
			if RegEx.create_from_string("mouse_mode\\s*=\\s*Input\\.MOUSE_MODE_CAPTURED").search(text):
				t.check("MOUSE_MODE_VISIBLE" in text,file+" takes the mouse and also gives it back")
