extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Replay = preload("res://verify/focused/tour_scenes.gd")
class Probe extends Game:
	var writes := {}
	func _set_brush(material: ShaderMaterial, brush: Vector4) -> void:
		var id := material.get_instance_id()
		writes[id] = writes.get(id,0)+1
		super._set_brush(material,brush)

var t := Fixture.new("tour-recovery")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("recovery")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	t.check(not Replay.can_record_in(""), "missing --out cannot start a replay in the project")
	t.check(not Replay.can_record_in("."), "a relative output cannot redirect replay saves")
	t.check(not Replay.can_record_in(ProjectSettings.globalize_path("res://verify/..")), "the project root cannot hold replay saves")
	t.check(Replay.can_record_in(path), "an isolated output folder accepts a replay")
	var g := Probe.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	_brush(g)
	g.tour.cash = 100
	g.dirty = true
	t.check(g._checkpoint(), "start from readable generation")
	var block := path.path_join("not-a-folder")
	var f := FileAccess.open(block, FileAccess.WRITE)
	f.store_line("blocked")
	f.close()
	g.tour.root = block
	g.eye.position = Vector3(0,1.64,8)
	g.autosave = 16.0
	g._workbench()
	g._buy_motor()
	t.check(g.dirty and g.tour.motor == 1 and g.tour.cash == 50, "one in-memory purchase survives failed write")
	t.check(g.autosave == 0.0, "failed save gives disk a full retry interval")
	_warning(g,"motor")
	var cell := g.lost_key.cell
	var site := g.lost_key.site
	var pose := Vector3(site.x+0.05,3.2,site.y+0.05)
	while g.field.remaining[cell]:
		var n := g.field.pull(pose,Vector3.DOWN,650,0.72,4.5)
		if not t.check(n > 0 and g.tour.collect(n),"uncover key"):
			break
	g.eye.position = pose
	g._check_key(0.1)
	if t.check(g.finds.current != null,"key is still inspectable"):
		g.finds.current.dismiss()
	g._check_key(0.1)
	_warning(g,"key")
	var previous := Tour.new()
	t.check(previous.restore(path) and previous.motor == 0 and previous.cash == 100, "failed write leaves previous checkpoint")
	t.check(not g._checkpoint(),"save path is still blocked")
	g.tour.root = path
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	g.automated = false
	g._input(esc)
	t.check(not g.playing and not g.dirty,"Esc retries while pausing")
	g._input(esc)
	g.automated = true
	g._update_hud()
	t.check(not (g.notice_time > 0 and "Save failed" in g.notice),"retry clears stale notice")
	var saved := Tour.new()
	t.check(not g.dirty and not _warned(g) and saved.restore(path) and saved.motor == 1 and saved.cash == 75 and saved.saved_field.get("lost_key",false),"pause retries exactly once and clears warning")
	# Allow the Dummy driver to consume queued starts before retiring voices.
	await create_timer(0.1).timeout
	for player in g.find_children("*","AudioStreamPlayer",true,false):
		player.stop()
	g.free()
	await process_frame
	OS.delay_msec(300)
	for slot in 2:
		_corruption(path.path_join("case%d" % slot),slot)
	t.finish(self)

func _matches(g: Game) -> bool:
	for material in g.encore.paving + [g.view.ground_material]:
		if material.get_shader_parameter("brush") != g.last_brush:
			return false
	return true

func _brush(g: Probe) -> void:
	g.writes.clear()
	g.eye.rotation.x = -1.05
	for i in 120:
		g._show_target(false,false)
	var first := g.last_brush
	for material in g.encore.paving + [g.view.ground_material]:
		t.check(first.w > 0 and g.writes.get(material.get_instance_id()) == 1,"stationary aim submits once in 120 ticks")
	g.eye.rotation.y += 0.3
	g._show_target(false,false)
	t.check(_matches(g) and g.last_brush != first,"moving aim resubmits")
	g._show_target(true,false)
	t.check(_matches(g) and g.last_brush.w > first.w,"suction changes intensity")
	g._show_target(false,false)
	t.check(_matches(g) and g.last_brush.w == first.w,"release restores intensity")
	g.tour.bin = g.tour.capacity()
	g._show_target(false,false)
	t.check(_matches(g) and g.last_brush == Vector4.ZERO,"full bag clears brush")
	g.tour.bin = 0
	g.eye.rotation.y -= 0.3
	g._show_target(false,false)
	var pose := g.eye.transform
	var held := g.last_brush
	g._load_stage()
	g.eye.transform = pose
	g._show_target(false,false)
	t.check(held == g.last_brush,"same aim reaches replacement materials")
	for material in g.encore.paving + [g.view.ground_material]:
		t.check(g.writes.get(material.get_instance_id()) == 1 and material.get_shader_parameter("brush") == held,"projected circle matches the loaded material")

func _warned(g: Game) -> bool:
	return g.hud.objective_label.is_visible_in_tree() and "save" in g.hud.objective_label.text.to_lower() and "Esc" in g.hud.objective_label.text

func _warning(g: Game, action: String) -> void:
	g._message("Another action")
	g.notice_time = 0
	g._update_hud()
	t.check(_warned(g),action+" failure still visible after a later notice expires")

func _write(path: String, slot: int, record: Dictionary) -> void:
	var s := JSON.stringify(record)
	var f := FileAccess.open(path.path_join("tour-%d.save" % slot), FileAccess.WRITE)
	f.store_line(s.sha256_text())
	f.store_line(s)
	f.close()

func _corruption(path: String, slot: int) -> void:
	DirAccess.make_dir_recursive_absolute(path)
	var good := {"version":1,"seq":3-slot,"cash":75,"motor":1,"bin":0,"rank":0,"removed":0,"stage":0,"skills":[0,0,0],"medals":0,"field":{}}
	_write(path,1-slot,good)
	for fault in ["motor","skills","elite","rank","bin","cash"]:
		var bad := good.duplicate(true)
		bad.seq += 1
		if fault in ["skills","elite"]:
			bad[fault] = [0,{},0]
		elif fault == "cash":
			bad.cash = 3.75
		else:
			bad.erase(fault)
		_write(path,slot,bad)
		var state := Tour.new()
		t.check(state.restore(path) and state.generation == good.seq and state.cash == 75 and state.motor == 1,"skip invalid %s in slot %d" % [fault,slot])
	_write(path,1-slot,{"version":1,"seq":12})
	var file := path.path_join("tour-0.save")
	var other := path.path_join("tour-1.save")
	var hashes := [FileAccess.get_sha256(file),FileAccess.get_sha256(other)]
	t.check(not Tour.new().restore(path),"two damaged generations refuse to start")
	t.check(hashes == [FileAccess.get_sha256(file),FileAccess.get_sha256(other)],"refusal preserves both files")
