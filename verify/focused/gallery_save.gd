extends SceneTree
## Exercise the real gallery and Q callbacks across independent game instances.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
var t := Fixture.new("gallery-save")
var folder := ""
var g: Game

func _initialize() -> void:
	folder = Fixture.arg("save-dir").path_join("gallery-save")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or Fixture.arg("save-dir").is_empty() or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	_run.call_deferred()

func _open(name: String) -> bool:
	if is_instance_valid(g):
		g.free()
	g = Game.new()
	g.origin_path = folder.path_join(name)
	g.automated = true
	root.add_child(g)
	return t.check(g.playing and g.ready_to_save and g.gallery != null,"open "+name)

func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	g.automated = false
	g._input(event)
	g.automated = true

func _inspect(index: int) -> void:
	var panel := g.gallery.panels[index].global_position
	g.eye.position = Vector3(16.25,1.64,panel.z)
	g.eye.look_at(panel)
	_press(KEY_E)

func _matches(mask: int, pending: bool) -> bool:
	return g.gallery.inspected == mask and g.gallery_bonus == pending \
		and g.charge == (g._charge_cost() if pending else 0)

func _orders() -> void:
	for order in [[0,1,2],[0,2,1],[1,0,2],[1,2,0],[2,0,1],[2,1,0]]:
		if not _open("order-%d%d%d" % order):
			return
		var mask := 0
		for i: int in order:
			mask |= 1 << i
			_inspect(i)
			t.check(_matches(mask,mask == 7),"one reward only at third distinct exhibit %d" % mask)
			_inspect(i)
			t.check(_matches(mask,mask == 7),"repeat E preserves progress %d" % mask)

func _reloads() -> void:
	if not _open("retry"):
		return
	var paper := g.field.snapshot()
	_inspect(2)
	_inspect(0)
	if not t.check(g._checkpoint() and _open("retry") and _matches(5,false),"partial case survives disk reload"):
		return
	t.check(not g.gallery.markers[1].get_node("Checked").visible,"middle exhibit remains unchecked")
	g.eye.position = Vector3(16.25,1.64,0.0)
	_press(KEY_G)
	t.check(g.gallery.facing(g.eye) == 1 and _matches(5,false),"guide faces the missing exhibit without claiming it")
	var path := g.origin_path
	var blocked := path.path_join("file-as-directory")
	var f := FileAccess.open(blocked,FileAccess.WRITE)
	if not t.check(f != null,"create isolated failed-write fixture"):
		return
	f.close()
	g.tour.root = blocked
	_inspect(1)
	t.check(not g._checkpoint() and g.dirty and _matches(7,true),"failed checkpoint retains pending bonus")
	var old := Tour.new()
	t.check(old.restore(path) and old.saved_field.get("gallery_mask",0) == 5,"earlier generation intact")
	g.tour.root = path
	t.check(g._checkpoint() and not g.dirty and _matches(7,true),"retry persists pending bonus")
	for i in 2:
		if not _open("retry"):
			return
		t.check(_matches(7,true) and g.field.snapshot() == paper,"one pending charge, untouched paper on reload")
		for plate in g.gallery.markers:
			t.check(plate.get_node("Checked").is_visible_in_tree(),"restored exhibit is visibly checked")
		_inspect(1)
		_press(KEY_Q)
		t.check(_matches(7,true),"gallery Q cannot consume charge")
		g.eye.position = Vector3(0,1.64,8)
		g.eye.rotation = Vector3(1.4,0,0)
		_press(KEY_Q)
		t.check(_matches(7,true) and g.tour.removed == 0,"miss preserves charge")
		g.dirty = true
		t.check(g._checkpoint(),"round-trip pending charge")
	g.eye.look_at(g.field.nearest(g.eye.position))
	_press(KEY_Q)
	var removed := g.tour.removed
	t.check(removed > 0 and _matches(7,false) and g._checkpoint(),"successful Q spends the bonus")
	if not _open("retry"):
		return
	t.check(_matches(7,false) and g.tour.removed == removed,"spent bonus stays spent on reload")
	for i in 3:
		_inspect(i)
	t.check(_matches(7,false) and g.tour.removed == removed,"revisiting solved exhibits cannot mint a charge")

func _perfect() -> void:
	# A pre-gallery save with a single live scrap forces Q through the perfect-clear autosave.
	var tour := Tour.new()
	tour.root = folder.path_join("legacy")
	var field := Field.new()
	if not t.check(field.setup(tour.total(),tour.seed_value()),"legacy field"):
		return
	tour.removed = tour.total()-1
	var target := field.nearest(Vector3.ZERO)
	field.remaining.fill(0)
	field.remaining[field.cell_at(target.x,target.z)] = 1
	field.live_count = 1
	if not t.check(tour.save(field.snapshot()) and _open("legacy") and _matches(0,false),"legacy save starts blank"):
		return
	for i in 3:
		_inspect(i)
	t.check(_matches(7,true),"legacy player can earn bonus")
	var scrap := g.field.nearest(Vector3.ZERO)
	g.eye.position = scrap+Vector3.UP*1.64
	g.eye.rotation = Vector3(-PI/2,0,0)
	_press(KEY_Q)
	t.check(g.field.live_count == 0 and _matches(7,false),"last scrap consumes charge")
	if _open("legacy"):
		t.check(g.field.live_count == 0 and _matches(7,false),"perfect-clear autosave preserves solved case only")
		_inspect(2)
		t.check(_matches(7,false),"no reward after perfect clear")

func _malformed() -> void:
	var cases := [[-1,false,0],[8,false,0],[1.5,false,0],["7",false,0],[7,1,0],[3,true,0],[1,false,1]]
	for i in cases.size():
		var data: Array = cases[i]
		var writer := Tour.new()
		writer.root = folder.path_join("invalid-%d" % i)
		writer.stage = data[2]
		var reader := Tour.new()
		t.check(writer.save({"gallery_mask":data[0],"gallery_bonus":data[1]})
			and not reader.restore(writer.root),"reject invalid gallery metadata %s" % [data])

func _run() -> void:
	set_meta("tour_settings",{"low_graphics":true,"volume":0.0})
	_orders()
	_reloads()
	_perfect()
	_malformed()
	if is_instance_valid(g):
		g.free()
	await process_frame
	await Fixture.drain_audio(self, 0.4)
	t.finish(self)
