extends SceneTree
const Press = preload("res://game/campaign/winter_press.gd")
const Field = preload("res://game/scale/field.gd")
const Guard = preload("res://game/scale/garden_pass.gd")
const SOUTH := Vector3(-3.1, 1.64, 2.0)
const LEFT := Vector3(-3.88, 1.64, 1.52)
const RIGHT := Vector3(-2.32, 1.64, 1.52)
var checks := 0
var failures := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_test.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", message)

func _take(field: Field, c: int, n: int) -> int:
	var p := field.centers[c]
	return field.pull(Vector3(p.x,field.height(p)+1.6,p.y),Vector3.DOWN,n,0.035)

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
	check(left == leave, "real pulls reach %d left" % leave)

func _test() -> void:
	for low in [false,true]:
		_room(low)
	print("FOCUSED winter-press %s: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)

func _room(low: bool) -> void:
	var field := Field.new()
	check(field.setup(3000000,4926,{},true,true), "Winter field")
	var p := Press.new()
	root.add_child(p)
	check(p.setup(field,low), "fresh")
	var seed := field.snapshot()
	p.tick(1.5, SOUTH)
	check(not p.opened and not p.blocks(Press.BOX.get_center()) and not p.interact(LEFT), "buried is walkable, no pour")
	check(field.snapshot() == seed, "setup and tick leave paper alone")
	var order := [1,0] if low else [0,1]
	for i in order:
		var amount: int = p._total[i] / 5
		_peel(field,p._feed[i],amount+1)
		p.refresh(field)
		check(not (p.ready_mask & (1<<i)), "one short of threshold")
		_peel(field,p._feed[i],amount)
		p.refresh(field)
		check((p.ready_mask & (1<<i)) != 0 and amount > 0, "80 percent fills, final fifth remains")
		if not low:
			break
	# Reserve one real tile on the northwestern rim while clearing the mat.
	var rim := Field.cell_at(-4.45,-0.85)
	var pad := p._pad.duplicate()
	check(pad.has(rim), "rim belongs to panel")
	pad.remove_at(pad.find(rim))
	_peel(field,pad,0)
	_peel(field,PackedInt32Array([rim]),1)
	p.refresh(field)
	p.tick(2,SOUTH)
	check(not p.opened, "last actual rim scrap blocks")
	check(_take(field,rim,1) == 1, "clear last scrap")
	p.refresh(field)
	p.tick(2,Vector3(-3.1,1.64,0))
	check(not p.opened, "never raise under player")
	p.tick(2,Vector3(-4.65,1.64,0))
	check(not p.opened, "footprint includes shoes")
	p.tick(0.45,SOUTH)
	check(p.opened and p.blocks(Press.BOX.get_center()) and not p.interact(LEFT), "moving parts guarded")
	check(_contained(p), "rising mechanism stays contained")
	p.tick(1.5,SOUTH)
	check(p._counter.visible and p._counter.position.y == 0 and p._petals.scale.x == 1, "clock blooms")
	check(p.occludes(SOUTH, Vector3(-3.1,0,-1.0)) and not p.occludes(SOUTH,Vector3(0,0,1.5)), "counter sightline")
	for spot in [Vector2(0,8), Vector2(0,-9), Vector2(2.5,-0.4),Guard.LANDINGS[0],Guard.LANDINGS[1],Guard.STOPS[0],Guard.STOPS[1]]:
		check(not p.blocks(spot), "key, gate, bypass and arches clear")
	if not low:
		_peel(field,p._feed[1],p._total[1]/5)
		p.refresh(field)
	check(p.ready_mask == 3 and not p.interact(Vector3(-3.1,1.6,-1.4)) and not p.interact(LEFT,Vector3.BACK), "both ready, rear and turned away ignored")
	var before := field.snapshot()
	var baseline := _sweep(before,p)
	check(baseline.x == 600, "matched stock pull")
	for i in order:
		var stance := LEFT if i == 0 else RIGHT
		check(not p.prompt(stance,Vector3.FORWARD).is_empty() and p.interact(stance,Vector3.FORWARD), "choose at lip")
		check(p.active_jar == i and not p.interact(LEFT) and not p.interact(RIGHT), "cannot stack or overwrite")
		check(p.pull_limit(600) == (600 if i == 0 else 900) and p.radius_bonus() == (0.6 if i == 0 else 0.0), "exclusive boost")
		var measured := _sweep(before,p)
		if i == 0:
			check(measured.x == baseline.x and measured.y > baseline.y, "leaf reaches more columns for same budget")
		else:
			check(measured.x == 900 and measured.y == baseline.y, "citrus adds yield at stock radius")
		print("WINTER jar=",i," [taken, furthest mm] ",measured," baseline ",baseline)
		p.tick(0.23,stance)
		check(p._taps[i].position.y < 1.44 and _contained(p), "piston visibly engages inside panel")
		p.consume_primary(0)
		p.tick(20, SOUTH)
		check(p.pulls_left == 12, "miss and idle preserve bonus")
		for j in 11:
			p.consume_primary(1)
		var save: Dictionary = JSON.parse_string(JSON.stringify(p.snapshot()))
		p.free()
		var reopened := Field.new()
		check(reopened.setup(3000000,4926,before), "field restore")
		p = Press.new()
		root.add_child(p)
		check(p.setup(reopened,low,save), "restore after pull 11")
		p.tick(0,Vector3(-3.1,1.64,0))
		check(not p.opened and p.pulls_left == 1 and JSON.parse_string(JSON.stringify(p.snapshot())) == save, "spawn overlap defers safely")
		p.tick(0,SOUTH)
		check(p.opened and p._counter.visible and p._counter.position.y == 0 and p._lift == 1 and p.active_jar == i and p.pulls_left == 1, "silent open and one pull remains")
		p.consume_primary(30)
		check(p.active_jar == -1 and p.pulls_left == 0 and p.pull_limit(600)==600 and p.radius_bonus()==0, "returns to stock")
		check(not p.interact(stance,Vector3.FORWARD), "spent once")
	var done := p.snapshot()
	p.free()
	var restored := Press.new()
	root.add_child(restored)
	check(restored.setup(field,low,done), "spent restore")
	restored.tick(0,SOUTH)
	check(not restored.interact(SOUTH) and restored._fill == [0.0,0.0] and restored.snapshot()==done, "both empty permanently")
	restored.free()
	for entry in [{"spent_mask":4},{"active_jar":2},{"pulls_left":1},{"opened":false},{"spent_mask":1.25},{"active_jar":0,"spent_mask":2,"pulls_left":2}]:
		var bad := done.duplicate()
		bad.merge(entry,true)
		var rejected := Press.new()
		check(not rejected.setup(field,low,bad), "reject invalid state")
		rejected.free()
	if low:
		var untouched := Field.new()
		untouched.setup(3000000,4926,seed)
		var rejected := Press.new()
		check(not rejected.setup(untouched,low,done), "state cannot override actual field")
		rejected.free()

func _sweep(save: Dictionary, p: Press) -> Vector2i:
	var work := Field.new()
	check(work.setup(3000000,4926,save), "matched fixture")
	var center := Vector2(2.55, -0.45)
	var amount := work.pull(Vector3(center.x,work.height(center)+1.64,center.y),Vector3.DOWN,p.pull_limit(600),0.6+p.radius_bonus())
	var span := 0.0
	for k in range(0,work.taken.size(),3):
		span = maxf(span,center.distance_to(work.centers[work.taken[k]]))
	return Vector2i(amount,roundi(span*1000))

func _contained(p: Press) -> bool:
	var meshes := p._counter.find_children("*", "MeshInstance3D", true, false)
	for instance in meshes:
		var aabb: AABB = instance.global_transform * instance.get_aabb()
		for i in 8:
			var pt := aabb.get_endpoint(i)
			if not Press.BOX.has_point(Vector2(pt.x,pt.z)) or pt.y > 2.31:
				return false
	return meshes.size() > 0 and meshes.size() < 45
