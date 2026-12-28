extends "res://verify/focused/whole_game.gd"
## Ten changes of room in a row, through the game's own travel. Coming back to
## the same room must not leave more nodes, objects, orphans or memory behind.
##   --pair=0,7   the two rooms  --collection-06
const WARM := 4
const CHANGES := 10
const LIMITS := {"nodes":0, "orphans":0, "objects":120, "resources":40, "memory MB":6.0}

func _run() -> void:
	t.case_name = "room-changes"
	var pair := Array(Fixture.arg("pair","0,7").split(",")).map(func(s: String) -> int: return int(s))
	if not t.check(_stage(11) and await _title(true),"start from a finished route"):
		t.finish(self)
		return
	var seen := {}
	var order: Array = [pair[0],pair[1]]
	# Every hall can be reached from the Lobby.
	var good := await _go(0) and await _go(pair[0])
	for i in WARM+CHANGES:
		good = good and await _go(order[(i+1) % 2])
		if not good:
			break
		await _settle()
		if i >= WARM-2:
			var room: int = order[(i+1) % 2]
			if not seen.has(room):
				seen[room] = []
			seen[room].append(_measure())
	if t.check(good,"%d changes between room %d and %d" % [WARM+CHANGES,pair[0],pair[1]]):
		for room in seen:
			var first: Dictionary = seen[room][0]
			var last: Dictionary = seen[room][-1]
			for what in LIMITS:
				print("LEVEL room %d %s: %s" % [room,what,seen[room].map(func(m: Dictionary) -> String: return "%.1f" % m[what])])
				t.check(last[what]-first[what] <= LIMITS[what],"room %d: %s stay level (%.1f, then %.1f after %d visits)" % [room,what,first[what],last[what],seen[room].size()])
	if current_scene:
		current_scene.free()
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)

func _settle() -> void:
	await _frames(40)
	await create_timer(0.3).timeout

func _measure() -> Dictionary:
	return {"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"orphans":Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"objects":Performance.get_monitor(Performance.OBJECT_COUNT),
		"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"memory MB":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0}

func _go(target: int) -> bool:
	var g = current_scene
	var j: Journey = g.journey
	if j.current == target:
		return true
	if not t.check(j.can_travel(target),"room %d is open from room %d" % [target,j.current]):
		return false
	if g.scene_file_path == VENUE:
		g.link.travel(target)
	else:
		g._travel(target)
	return await _scene(VENUE if target >= 2 else HOTEL) and current_scene.journey.current == target
