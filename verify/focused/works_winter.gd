extends SceneTree
## Focused fixture for the collection juice bar at The Last Sip.
## Both glasses are poured the moment the brass floor is clear, with no root
## grind. Exercises prompts in every state, single spends, boost strength,
## reload continuity, the 100% clean refusal, save validation in both modes,
## containment of the café dressing, and an unchanged legacy press.

const Fixture = preload("res://verify/focused/fixture.gd")
const Press = preload("res://game/campaign/winter_press.gd")
const Field = preload("res://game/scale/field.gd")

const SEED := 4926
const SOUTH := Vector3(-3.1, 1.64, 2.0)
const LEFT := Vector3(-3.88, 1.64, 1.52)
const RIGHT := Vector3(-2.32, 1.64, 1.52)
const NEAR := Vector3(-3.1, 1.64, 1.4)
const ON_PAD := Vector3(-3.1, 1.64, 0.0)
const FAR := Vector3(0.0, 1.64, 8.0)
const FWD := Vector3.FORWARD
const KEYS := ["active_jar", "opened", "pulls_left", "spent_mask"]

var t := Fixture.new("works-winter")


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	for low in [false, true]:
		_collection(low)
		_legacy(low)
	t.finish(self)


func _press(field: Field, low: bool, saved: Dictionary, collection: bool) -> Press:
	var p := Press.new()
	root.add_child(p)
	if not p.setup(field, low, saved, collection):
		p.free()
		return null
	return p


func _take(field: Field, c: int, n: int) -> int:
	var p := field.centers[c]
	return field.pull(Vector3(p.x, field.height(p) + 1.6, p.y), Vector3.DOWN, n, 0.035)


# Aim over the actual columns to stop at an exact threshold.
func _peel(field: Field, cells: PackedInt32Array, leave: int) -> void:
	var left := 0
	for c in cells:
		left += field.remaining[c]
	for c in cells:
		if left <= leave:
			break
		if field.remaining[c] > 0:
			left -= _take(field, c, left - leave)
	t.check(left == leave, "real pulls reach %d left" % leave)


func _left(field: Field, cells: PackedInt32Array) -> int:
	var n := 0
	for c in cells:
		n += field.remaining[c]
	return n


func _json(p: Press) -> Dictionary:
	return JSON.parse_string(JSON.stringify(p.snapshot()))


func _raise(p: Press) -> void:
	p.tick(0.45, SOUTH)
	t.check(p.opened and not p.interact(LEFT, FWD) and p.prompt(LEFT, FWD).is_empty(),
		"rising bar offers and grants nothing")
	p.tick(2.0, SOUTH)
	p.tick(2.0, SOUTH)
	t.check(p._lift == 1.0 and p._counter.visible and p._counter.position.y == 0.0, "bar fully raised")


func _collection(low: bool) -> void:
	var tag := " (low)" if low else ""
	var field := Field.new()
	if not t.check(field.setup(3000000, SEED, {}, true, true), "Winter field" + tag):
		return
	var p := _press(field, low, {}, true)
	if not t.check(p != null and p.collection, "collection press builds" + tag):
		return
	var feeds := [_left(field, p._feed[0]), _left(field, p._feed[1])]
	t.check(p.ready_mask == 0 and p._pad_left > 0 and not p.opened, "buried bar pours nothing yet" + tag)
	t.check(p.prompt(NEAR, FWD) == "Juice bar below   ·   clear the brass floor   ·   %d scraps left" % p._pad_left
		and not p.prompt(NEAR, FWD).begins_with("E"), "buried hint explains the brass floor" + tag)
	t.check(p.prompt(FAR, FWD).is_empty(), "no hint away from the bar" + tag)
	t.check(not p.interact(NEAR, FWD) and p.spent_mask == 0, "buried bar grants nothing" + tag)
	t.check(p._flow.is_empty() and p._glasses.size() == 2 and p._cards.size() == 2, "no root routes, two poured glasses" + tag)

	_peel(field, p._pad, 0)
	p.refresh(field)
	t.check(p.ready_mask == 3 and p._pad_left == 0, "both glasses ready on exposure" + tag)
	t.check(_left(field, p._feed[0]) == feeds[0] and _left(field, p._feed[1]) == feeds[1],
		"no root grind was needed" + tag)
	t.check(p.prompt(ON_PAD, FWD) == "Step off the brass floor to raise the juice bar", "step-off hint" + tag)
	p.tick(2.0, ON_PAD)
	t.check(not p.opened, "never raises under the player" + tag)
	_raise(p)
	t.check(_contained(p), "café dressing stays inside the counter envelope" + tag)
	t.check(p._glasses[0].visible and p._glasses[1].visible, "both glasses stand on the counter" + tag)
	t.check(p._cards[0].text == "LEAF\n+0.6 m REACH\nPOURED · 12 PULLS"
		and p._cards[1].text == "FRUIT\n+50% STRENGTH\nPOURED · 12 PULLS", "menu cards read clearly" + tag)

	var before := field.snapshot()
	t.check(p.prompt(LEFT, FWD) == "E  Take Leaf juice   ·   +0.6 m reach   ·   12 pulls", "leaf prompt" + tag)
	t.check(p.prompt(RIGHT, FWD) == "E  Take Fruit juice   ·   +50% strength   ·   12 pulls", "fruit prompt" + tag)
	t.check(p.prompt(LEFT, Vector3.BACK).is_empty() and p.prompt(Vector3(-3.1, 1.6, -1.4), FWD).is_empty(),
		"turned away and rear show nothing" + tag)
	t.check(p.interact(LEFT, FWD) and p.notice() == "Leaf juice   ·   +0.6 m reach for 12 pulls", "take leaf" + tag)
	t.check(not p.interact(LEFT, FWD) and not p.interact(RIGHT, FWD) and p.spent_mask == 1
		and p.active_jar == 0 and p.pulls_left == 12, "no duplicate or stacked spend" + tag)
	t.check(p.prompt(RIGHT, FWD) == "Leaf juice working   ·   +0.6 m reach   ·   12 pulls left   ·   then take Fruit",
		"working prompt names the next glass" + tag)
	t.check(p.radius_bonus() == 0.6 and p.pull_limit(600) == 600, "leaf adds reach only" + tag)
	p.tick(0.5, LEFT)
	t.check(not p._glasses[0].visible and p._glasses[1].visible, "taken glass leaves the counter" + tag)
	t.check(p._cards[0].text == "LEAF  ACTIVE\n+0.6 m REACH\n12 PULLS LEFT", "card shows the active boost" + tag)
	p.consume_primary(0)
	p.tick(20.0, SOUTH)
	t.check(p.pulls_left == 12, "misses and idle keep every pull" + tag)
	for _i in 5:
		p.consume_primary(3)
	p.tick(0.1, SOUTH)
	t.check(p.pulls_left == 7 and p.status() == "Leaf juice   ·   +0.6 m reach   ·   7/12 pulls", "status counts down" + tag)
	t.check(p._cards[0].text.ends_with("7 PULLS LEFT"), "card counts down" + tag)
	t.check(field.snapshot() == before, "taking juice never touches paper" + tag)

	var save := _json(p)
	var keys := save.keys()
	keys.sort()
	t.check(keys == KEYS, "snapshot keeps the legacy schema" + tag)
	t.check(Press.valid(field, save, true) and not Press.valid(field, save),
		"collection snapshot validates only with the collection flag" + tag)
	p.free()

	var reopened := Field.new()
	t.check(reopened.setup(3000000, SEED, before), "field restore" + tag)
	var legacy_room := _press(reopened, low, save, false)
	t.check(legacy_room == null, "legacy room refuses a collection-only spend" + tag)
	p = _press(reopened, low, save, true)
	if not t.check(p != null, "restore mid boost" + tag):
		return
	p.tick(0.0, SOUTH)
	t.check(p.opened and p._lift == 1.0 and p.active_jar == 0 and p.pulls_left == 7
		and p.radius_bonus() == 0.6 and not p._glasses[0].visible and p._glasses[1].visible,
		"boost, glass and silent open survive reload" + tag)
	t.check(_json(p) == save, "restore round-trips" + tag)
	for _i in 7:
		p.consume_primary(1)
	t.check(p.active_jar == -1 and p.pulls_left == 0 and p.radius_bonus() == 0.0 and p.status().is_empty(),
		"leaf returns to stock" + tag)
	t.check(p.prompt(LEFT, FWD) == "Leaf juice already taken   ·   Fruit is still poured" and not p.interact(LEFT, FWD),
		"spent leaf explains and refuses" + tag)
	t.check(p.interact(RIGHT, FWD) and p.pull_limit(600) == 900 and p.radius_bonus() == 0.0,
		"fruit adds strength only" + tag)
	for _i in Press.DOSES:
		p.consume_primary(1)
	p.tick(0.1, SOUTH)
	t.check(p.prompt(RIGHT, FWD) == "Both juices taken   ·   one glass of each per garden"
		and not p.interact(RIGHT, FWD) and not p.interact(LEFT, FWD), "both spent permanently" + tag)
	t.check(p._cards[1].text.ends_with("ENJOYED") and not p._glasses[1].visible, "cards record what was enjoyed" + tag)
	var done := _json(p)
	p.free()

	for entry in [{"spent_mask":4}, {"active_jar":2}, {"pulls_left":1}, {"pulls_left":13},
			{"opened":false}, {"spent_mask":1.25}, {"active_jar":0, "spent_mask":2, "pulls_left":2}]:
		var bad := done.duplicate()
		bad.merge(entry, true)
		t.check(not Press.valid(reopened, bad, true) and _press(reopened, low, bad, true) == null,
			"reject invalid state %s%s" % [JSON.stringify(entry), tag])
	var untouched := Field.new()
	untouched.setup(3000000, SEED, {}, true, true)
	t.check(not Press.valid(untouched, done, true), "an opened bar needs the actual clean floor" + tag)
	t.check(Press.valid(untouched, {"opened":false, "spent_mask":0, "active_jar":-1, "pulls_left":0}, true),
		"fresh snapshot is valid before the floor is cleared" + tag)

	# A legacy-valid spend stays valid once the collection flag is passed.
	if not low:
		var grown := Field.new()
		grown.setup(3000000, SEED, before)
		var probe := _press(grown, low, {}, false)
		_peel(grown, probe._feed[0], probe._total[0] / 5)
		probe.free()
		var old := {"opened":true, "spent_mask":1, "active_jar":0, "pulls_left":7}
		t.check(Press.valid(grown, old) and Press.valid(grown, old, true), "legacy spend accepted in both modes")

	# At 100% nothing is left to pull, so a poured glass grants nothing.
	var bare := Field.new()
	bare.setup(3000000, SEED, before)
	var empty := bare.remaining
	empty.fill(0)
	bare.remaining = empty
	bare.live_count = 0
	var spotless := _press(bare, low, {}, true)
	if t.check(spotless != null, "spotless garden builds" + tag):
		spotless.tick(2.0, SOUTH)
		spotless.tick(2.0, SOUTH)
		t.check(spotless.prompt(LEFT, FWD) == "Garden 100% clean   ·   No paper left, so the juice stays poured",
			"100% clean explains itself" + tag)
		t.check(not spotless.interact(LEFT, FWD) and not spotless.interact(RIGHT, FWD)
			and spotless.spent_mask == 0 and spotless.active_jar == -1, "no misleading grant at 100%" + tag)
		spotless.free()


func _legacy(low: bool) -> void:
	var tag := " (legacy%s)" % (" low" if low else "")
	var field := Field.new()
	if not t.check(field.setup(3000000, SEED, {}, true, true), "Winter field" + tag):
		return
	var p := _press(field, low, {}, false)
	if not t.check(p != null and not p.collection, "legacy press builds" + tag):
		return
	t.check(p._glasses.is_empty() and p._cards.is_empty() and p._flow.size() == 2, "legacy build unchanged" + tag)
	t.check(p.prompt(NEAR, FWD).is_empty(), "legacy shows no buried hint" + tag)
	t.check(p.notice() == "Fresh blend   ·   12 pulls" and p.status().is_empty(), "legacy notice unchanged" + tag)
	_peel(field, p._pad, 0)
	p.refresh(field)
	t.check(p.ready_mask == 0, "legacy jars still wait for the roots" + tag)
	_raise(p)
	t.check(p.prompt(LEFT, FWD).is_empty() and not p.interact(LEFT, FWD), "legacy empty jar offers nothing" + tag)
	if not low:
		_peel(field, p._feed[0], p._total[0] / 5)
		p.refresh(field)
		t.check(p.prompt(LEFT, FWD) == "E  Leaf   ·   +0.6 m   ·   12 pulls", "legacy prompt text unchanged" + tag)
		t.check(p.interact(LEFT, FWD) and p.pull_limit(600) == 600 and p.radius_bonus() == 0.6, "legacy leaf unchanged" + tag)
	p.free()


func _contained(p: Press) -> bool:
	var meshes := p._counter.find_children("*", "MeshInstance3D", true, false)
	for instance in meshes:
		var aabb: AABB = instance.global_transform * instance.get_aabb()
		for i in 8:
			var pt := aabb.get_endpoint(i)
			if not Press.BOX.has_point(Vector2(pt.x, pt.z)) or pt.y > 2.31:
				return false
	return meshes.size() > 0 and meshes.size() < 45
