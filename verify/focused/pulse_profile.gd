extends SceneTree
## Diagnostic only. CPU timings include the cost of instrumentation. The
## rendering driver is Dummy, so buffer calls do not measure physical uploads.
const Game = preload("res://game/scale/grand_tour.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const EXPECTED := {5:12307680,8:15434496}

# Hash the initial visible packets and each dirty upload in stable chunk
# order. Include frame, chunk, and record counts to distinguish empty cuts.
const PACKETS := {
	5:"e0cd9ecb22a5aaf7d195e91ac65113fe39b454be86fed4bd9ec4ce7eb21cd86d",
	8:"3427fa2ea8b7b8830d2d176f5f0dbbbf9c9b6c703e341f10890f47a2cc9e7eeb",
}

class TimedField extends "res://game/scale/field.gd":
	var select_us := 0
	func pull(eye: Vector3, direction: Vector3, limit: int, radius: float = 0.6, reach: float = 4.0, clear_core := false, guard_roller := false) -> int:
		var start := Time.get_ticks_usec()
		var n := super.pull(eye,direction,limit,radius,reach,clear_core,guard_roller)
		select_us += Time.get_ticks_usec()-start
		return n

class TimedView extends "res://game/scale/view.gd":
	var rebuild_us := 0
	var submit_us := 0
	var launch_us := 0
	var flight_us := 0
	var calls := 0
	var sent := 0
	func _refresh_chunks() -> void:
		var start := Time.get_ticks_usec()
		super._refresh_chunks()
		rebuild_us += Time.get_ticks_usec()-start
	func _submit_packets(batch: RID, data: PackedFloat32Array) -> void:
		var start := Time.get_ticks_usec()
		super._submit_packets(batch,data)
		submit_us += Time.get_ticks_usec()-start
		calls += 1
		sent += data.size()*4
	func _launch_flights(ranges: PackedInt32Array, reserve := false, burst := false) -> void:
		var start := Time.get_ticks_usec()
		super._launch_flights(ranges,reserve,burst)
		launch_us += Time.get_ticks_usec()-start
	func animate(delta: float, nozzle: Vector3) -> void:
		var start := Time.get_ticks_usec()
		super.animate(delta,nozzle)
		flight_us += Time.get_ticks_usec()-start

func _initialize() -> void:
	var folder := Fixture.arg("save-dir")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or folder.is_empty():
		quit(2)
		return
	run.call_deferred(folder.path_join("pulse"))

func _capture(v: TimedView, digest: HashingContext, frame: int) -> void:
	var ids := PackedInt32Array(v._audit.keys())
	ids.sort()
	digest.update(PackedInt32Array([frame,ids.size()]).to_byte_array())
	for c in ids:
		var packet: PackedFloat32Array = v._audit[c]
		digest.update(PackedInt32Array([c,packet.size()]).to_byte_array())
		if packet.size():
			digest.update(packet.to_byte_array())
	v._audit.clear()

func run(path: String) -> void:
	if DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	var game := Game.new()
	game.automated = true
	game.origin_path = path
	root.add_child(game)
	game.set_physics_process(false)
	var failed := false
	for stage in [5,8]:
		game.tour = Game.Tour.new()
		game.tour.stage = stage
		game.tour.rank = 5
		game.tour.skills = [2,1,2]
		game.tour.motor = 4
		game.tour.medals = 255
		game.tour.elite = [3,3,2]
		game._load_stage()
		var model := TimedField.new()
		if not model.setup(game.tour.total(),game.tour.seed_value(),{},true):
			quit(3)
			return
		game.field = model
		model.lost_key = true
		game.lost_key.display()
		game.view.release()
		var v := TimedView.new()
		game.view = v
		v.audit_uploads = true
		if OS.get_cmdline_user_args().has("--serial"):
			v._parallel = false
		v.setup(model,game.get_world_3d().scenario,false)
		for deck in game.encore.paving:
			v.bind_deck(deck)
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		_capture(v,digest,-1)
		v.rebuild_us = 0
		v.submit_us = 0
		v.calls = 0
		v.sent = 0
		var eye := game.eye
		var ticks := 0
		var aimed := model.aim(Vector3(0,1.64+model.footing(Vector2(0,5.4)),5.4),-Basis.from_euler(Vector3(-1.04,0.12,0)).z,game.tour.reach())
		for i in 300:
			var sec := minf(4.3,i/60.0)
			var pos := Vector2(sin(sec*1.2)*4.6,5.4-sec*1.8)
			eye.position = Vector3(pos.x,1.64+model.footing(pos),pos.y)
			eye.rotation = Vector3(-1.04,0.12*cos(sec),0)
			game.tap_button = MOUSE_BUTTON_RIGHT if i<258 else 0
			game.automated = false
			var start := Time.get_ticks_usec()
			game._physics_process(1.0/60)
			ticks += Time.get_ticks_usec()-start
			game.automated = true
			if i == 0 and (not aimed.is_finite() or not model.last_hit.is_equal_approx(aimed)):
				printerr("First pickup missed the aimed column at stage ",stage," target ",aimed," actual ",model.last_hit)
				failed = true
			_capture(v,digest,i)
		var signature := digest.finish().hex_encode()
		print(JSON.stringify({"stage":stage,"removed":game.tour.removed,"sha256":signature,
			"ticks_us":ticks,"selection_us":model.select_us,"rebuild_us":v.rebuild_us-v.submit_us,
			"submit_us":v.submit_us,"launch_us":v.launch_us,"flight_us":v.flight_us,
			"bytes":v.sent,"calls":v.calls}))
		if v.rebuild_us <= v.submit_us or not v.calls:
			printerr("Missing measured chunk build interval")
			failed = true
		if signature != PACKETS[stage]:
			printerr("Exposed packet digest mismatch for stage ",stage)
			failed = true
		if game.tour.removed!=EXPECTED[stage] or game.tour.removed+model.live_count!=100000000 or v.flying:
			failed = true
	game.free()
	await Fixture.drain_audio(self, 0.45)
	if not failed:
		print("PULSE PROFILE PASS")
	quit(1 if failed else 0)
