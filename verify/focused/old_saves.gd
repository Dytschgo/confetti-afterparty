extends SceneTree
## Saves written by the build of commit 36dc407 still open, with nothing lost:
## on arrival in each hall, in the middle of it, before and after the finale.
## A skill timer longer than today's longest wait is cut, never refused.
## --halls also walks into the hall each save stands in (--part=1/3 splits it).
const Fixture = preload("res://verify/focused/fixture.gd")
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = Facts.Journey
const Hall = preload("res://game/scale/grand_tour.gd")
var t := Fixture.new("old-saves")

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var saves := Facts.unpack()
	if t.check(saves.size() >= 25,"the packed saves are there"):
		if Fixture.flag("halls"):
			await _halls(saves)
		else:
			for name in saves:
				_opens(name,saves[name])
			_long_timers(saves)
			_damaged(saves)
	t.finish(self)

## What differs, in words a person can act on.
func _lost(before: Dictionary, after: Dictionary) -> String:
	var out := []
	for key in before:
		if before[key] != after.get(key):
			out.append("%s was %s, now %s" % [key,before[key],after.get(key)])
	return "; ".join(out)

func _same(before: Dictionary, j: Journey, what: String) -> bool:
	# Legacy cash tiers remain in the permanent ledger. The three former
	# buttons now unlock passive pairs. Preserve every other key and verify
	# the conversion independently, including the two battle slots.
	var expected := before.duplicate(true)
	expected.levels.find = 1.0
	expected.levels.luck = 0.0
	# Formats 2 and 3 may have paid for larger Bag III and IV capacities.
	# Credit only the covered full rank, preserving the rest as an exact floor.
	if before.levels.bag in [3.0,4.0]:
		expected.levels.bag += 1.0
	var pairs := {"shock":["typhoon_drones","annihilator"],"overdrive":["phantom_express","typhoon_drones"],
		"magnet":["prism_ricochet","chrono_singularity"]}
	var boss := ["",""]
	for id in pairs:
		if before.skills.has(id):
			var tier: int = int(before.skills[id])
			expected.skills[id] = 3.0 if tier>=8 else (2.0 if tier>=4 else 1.0)
			for parent in pairs[id]:
				expected.skills[parent] = maxf(3.0,before.skills.get(parent,0.0))
	for i in 3:
		var id: String = before.sockets[i]
		if id in pairs:
			expected.sockets[i] = ""
			if before.skills.has(id) and "" in boss:
				boss[boss.find("")] = id
	for id in pairs:
		if not before.skills.has(id) and expected.skills.get(pairs[id][0],0)>=3 and expected.skills.get(pairs[id][1],0)>=3:
			expected.skills[id] = 1.0
	t.check(j.kit.belt.boss_passives()==boss and j.skill_points()>=0,what+" converts slots and covers the paid ranks")
	var lost := _lost(expected,Facts.of(j))
	# These are the actual slot counts in the packed 36dc407 saves.
	var slots := [18,100,500,2500,10000,50000,100000,250000,500000,1000000,2000000,5000000,10000000,50000000,100000000]
	var base: int = slots[int(before.levels.bag)]
	var wall := 15 if before.items.has("skate") else 0
	for item: String in before.items:
		wall += int(item.begins_with("key"))
	if j.kit.capacity() < base + wall:
		lost += " lost bag capacity (was %d, now %d)" % [base+wall,j.kit.capacity()]
	if j.kit.motor_steps!=0 or j.kit.half("motor"):
		lost += " unexpected Motor fitting"
	return t.check(lost.is_empty(),what+("" if lost.is_empty() else ": "+lost))

func _opens(name: String, save: Dictionary) -> void:
	var path := t.work_dir(name)
	Facts.place(save,path)
	var j := Facts.open(path)
	if not t.check(j != null,name+" opens"):
		return
	_same(save.facts,j,name+" keeps everything")
	var before := 0
	for room in Journey.TOTALS.size():
		before += Journey.TOTALS[room]-int(save.facts.left[room])
	t.check(j.milestone.lifetime == before,name+" counts every piece once")
	t.check(j.checkpoint(),name+" saves again")
	j = Facts.open(path)
	if t.check(j != null,name+" opens after saving"):
		_same(save.facts,j,name+" keeps everything after saving")

func _changed(save: Dictionary, change: Callable) -> Dictionary:
	var data: Dictionary = JSON.parse_string(save.text.substr(65))
	change.call(data)
	var body := JSON.stringify(data,"",false,true)
	return {"file":save.file,"text":body.sha256_text()+"\n"+body,"facts":save.facts}

func _long_timers(saves: Dictionary) -> void:
	var name := ""
	for other in saves:
		var belt: Dictionary = JSON.parse_string(saves[other].text.substr(65)).kit.belt
		if belt.fired.overdrive and belt.recovery > 0.0 and not belt.get("skill_timers",{}).is_empty():
			name = other
	if not t.check(not name.is_empty(),"one save was made right after every skill was used"):
		return
	var path := t.work_dir("long-timers")
	Facts.place(_changed(saves[name],func(d: Dictionary) -> void:
		d.kit.belt.recovery = 5000.0
		for id in d.kit.belt.timers:
			d.kit.belt.timers[id] = 5000.0
		for id in d.kit.belt.skill_timers:
			d.kit.belt.skill_timers[id] = 5000.0),path)
	var j := Facts.open(path)
	if not t.check(j != null,"a save with longer skill timers than today's opens"):
		return
	_same(saves[name].facts,j,"long timers cost nothing else")
	var belt := j.kit.belt
	for id in belt.IDS + Journey.Kit.Skills.plugin_ids():
		if saves[name].facts.skills.has(id):
			var left: float = belt.slot(id).seconds
			t.check(left > 0.0 and left < 300.0,"%s waits no longer than today (%.1f s)" % [id,left])
	t.check(j.checkpoint() and Facts.open(path) != null,"the cut timers save and open again")

## The test itself must notice a loss: a save that is really broken is refused.
func _damaged(saves: Dictionary) -> void:
	var name: String = saves.keys()[3]
	var path := t.work_dir("damaged")
	Facts.place(_changed(saves[name],func(d: Dictionary) -> void:
		d.kit.belt.recovery = -1.0),path)
	t.check(Facts.open(path) == null,"a negative timer is still refused")

func _halls(saves: Dictionary) -> void:
	var part := Fixture.arg("part","1/1").split("/")
	var at := -1
	for name in saves:
		var facts: Dictionary = saves[name].facts
		if facts.room < 2 or not name.ends_with("middle"):
			continue
		at += 1
		if at % int(part[1]) != int(part[0])-1:
			continue
		var path := t.work_dir("hall-"+name)
		Facts.place(saves[name],path)
		var j := Facts.open(path)
		if not t.check(j != null,name+" opens"):
			continue
		j.hotel.settings.volume = 0.0
		j.hotel.settings.low_graphics = true
		set_meta("journey_session",j)
		var hall := Hall.new()
		hall.automated = true
		root.add_child(hall)
		var left := int(facts.left[facts.room])
		t.check(hall.field != null and hall.field.live_count == left,name+" stands in its hall with the same paper")
		for i in 5:
			await process_frame
		t.check(hall.journey.checkpoint(hall._room_snapshot()),name+" saves inside the hall")
		_same(facts,hall.journey,name+" lost nothing by walking in")
		hall.free()
	# At fixed FPS a simulated 300 ms can end before the Dummy driver
	# processes a single block. Let it retire the last room's two decks.
	await process_frame
	await process_frame
	OS.delay_msec(300)
