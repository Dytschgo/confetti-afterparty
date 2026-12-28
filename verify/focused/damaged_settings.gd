extends "res://verify/focused/whole_game.gd"
## Settings with values no game would write, and a save cut in half. The game
## must start, show a usable picture and keep what the player owns. Half a save
## is never replaced.
##   --part=n/3  --collection-06
const Options = preload("res://game/options.gd")
const Controls = preload("res://game/controls.gd")
const BAD := [null,"loud",[1,2],{"a":1},-5.0,1.0e30,true,0]

func _run() -> void:
	t.case_name = "damaged-settings"
	Input.use_accumulated_input = false
	auto_accept_quit = false
	if not _stage(3):
		t.finish(self)
		return
	var kept := Facts.of(Facts.open(path))
	var sets := []
	# Every setting gets every bad value once, all settings at a time.
	for turn in BAD.size():
		var broken := {}
		var i := turn
		for id: String in Options.DEFAULTS:
			broken[id] = BAD[i % BAD.size()]
			i += 1
		sets.append(broken)
	sets.append({})
	sets.append({"keys":{"forward":KEY_ESCAPE,"use":"E","back":KEY_D},"learned":[3,null],"from_next_year":{"x":1}})
	var part := Fixture.arg("part","1/1").split("/")
	for i in sets.size():
		if i % int(part[1]) == int(part[0])-1 and not await _start_with(sets[i],"set %d" % i,kept):
			break
	if int(part[0]) == 1 and t.failures == 0:
		await _cut_in_half()
	if current_scene:
		current_scene.free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func _start_with(settings: Dictionary, where: String, kept: Dictionary) -> bool:
	if current_scene:
		current_scene.free()
	var j := Facts.open(path)
	j.hotel.settings = settings.duplicate(true)
	if not t.check(j.checkpoint(),where+" is written"):
		return false
	if not t.check(await _title(true) and await _scene(VENUE),where+": the game starts and goes on in the hall"):
		return false
	var g = current_scene
	var now: Dictionary = g.journey.hotel.settings
	await _until(func() -> bool: return g.playing,3)
	var bad := _faults(now)
	t.check(bad.is_empty(),"%s: every setting is usable again %s" % [where,"; ".join(bad)])
	t.check(g.eye.fov >= 60 and g.eye.fov <= 110 and root.scaling_3d_scale >= 0.5 and root.scaling_3d_scale <= 1.0 and g.sensitivity > 0.0 and g.sensitivity <= 4.0,
		"%s: the picture and the mouse can be used (%.0f, %.2f, %.2f)" % [where,g.eye.fov,root.scaling_3d_scale,g.sensitivity])
	await _tap(KEY_ESCAPE)
	t.check(g.pages.mode == "pause","%s: Escape pauses" % where)
	if not await _press(g.pages.menus,"SettingsButton"):
		return false
	t.check(g.pages.menus.find_child("SettingsPanel",true,false) != null,where+": the settings open")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	await _until(func() -> bool: return g.playing,3)
	var at: Vector3 = g.eye.position
	for code: Key in [KEY_W,KEY_S]:
		_key(code,true)
		await _until(func() -> bool: return g.eye.position.distance_to(at) > 0.2,1)
		_key(code,false)
	t.check(g.playing and g.eye.position.distance_to(at) > 0.2,where+": the player can walk")
	var owned := Facts.of(g.journey)
	return t.check(owned.cash == kept.cash and owned.left == kept.left and owned.levels == kept.levels,where+": nothing owned is lost") and t.failures == 0

func _faults(now: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in Options.DEFAULTS:
		if not now.has(id):
			continue
		var like: Variant = Options.DEFAULTS[id]
		var value: Variant = now[id]
		var number: bool = like is float or like is int
		if (number and not (value is float or value is int)) or (not number and typeof(value) != typeof(like)):
			out.append("%s is %s" % [id,value])
		elif number and (not is_finite(value) or absf(value) > 1000):
			out.append("%s is %s" % [id,value])
	return out

func _cut_in_half() -> void:
	if current_scene:
		current_scene.free()
	# Two good saves, then the newer one loses its second half.
	var j := Facts.open(path)
	j.checkpoint()
	j.checkpoint()
	var newest: String = j.records.path(j.records.generation % 2)
	if not t.check(FileAccess.file_exists(newest),"there is a save to damage"):
		return
	var bytes := FileAccess.get_file_as_bytes(newest)
	var f := FileAccess.open(newest,FileAccess.WRITE)
	f.store_buffer(bytes.slice(0,bytes.size()/2))
	f.close()
	# The game never replaces a save it cannot read: it stays at the title,
	# says so and leaves both files as they are.
	var other: String = j.records.path(1-j.records.generation % 2)
	var before := [FileAccess.get_sha256(newest),FileAccess.get_sha256(other)]
	change_scene_to_file(HOTEL)
	if not t.check(await _scene(HOTEL) and current_scene.mode == "title","half a save: the title appears"):
		return
	await _frames(10)
	var told := current_scene.find_children("*","Label",true,false).filter(func(l: Label) -> bool: return l.is_visible_in_tree() and ("cannot read" in l.text.to_lower() or "could not" in l.text.to_lower() or "damaged" in l.text.to_lower()))
	if told.is_empty():
		print("TITLE ",current_scene.find_children("*","Label",true,false).filter(func(l: Label) -> bool: return l.is_visible_in_tree()).map(func(l: Label) -> String: return l.text))
	t.check(not told.is_empty(),"half a save: the title says what is wrong")
	t.check(before == [FileAccess.get_sha256(newest),FileAccess.get_sha256(other)],"half a save: both files are untouched")
