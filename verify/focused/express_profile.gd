extends SceneTree
## CPU only. Low, fixed-step sweep phase of train_motion_probe --paired-sweep.
## Hashes are computed outside the timed intervals. Dummy submits are CPU calls.
const Fixture = preload("res://verify/focused/fixture.gd")
const Profile = preload("res://verify/focused/pulse_profile.gd")
const FRAMES := 558
const EXPECTED := 33849472
const HZ := 60.0
# Recorded on the local 7fc0d5b sweep before changing chunk scheduling.
const SPANS := "56fda12021f753a723eeeae776ad4841aefdca1806a7fc673e5f88747590a4c1"
const POSES := "cef8f776e79f3659dfc55777bac805a2d55624035e9814f9044f13c643bd3e8e"

class Ledger extends "res://game/scale/tour.gd":
	var ledger_us := 0
	func collect(amount: int) -> bool:
		var start := Time.get_ticks_usec()
		var ok := super.collect(amount)
		ledger_us += Time.get_ticks_usec()-start
		return ok

class Model extends Profile.TimedField:
	var nearest_us := 0
	func nearest(pos: Vector3) -> Vector3:
		var start := Time.get_ticks_usec()
		var result := super.nearest(pos)
		nearest_us += Time.get_ticks_usec()-start
		return result

class View extends Profile.TimedView:
	var apply_us := 0
	func apply_pull(burst := false, near_charge := false, vortex := false, harvest := false, aurora := false, bellows := 0.0, tide := -1.0, finish := Finish.PLAIN) -> void:
		var start := Time.get_ticks_usec()
		super.apply_pull(burst,near_charge,vortex,harvest,aurora,bellows,tide,finish)
		apply_us += Time.get_ticks_usec()-start

func _initialize() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("express-profile")
	if (DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or folder.is_empty()
			or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK):
		quit(2)
		return
	run.call_deferred(path)

func _poses(v: View, nozzle: Vector3, digest: HashingContext, frame: int) -> void:
	var data := PackedFloat32Array()
	var ids := PackedInt32Array([frame,v.flying])
	for item: Array in v._flights:
		ids.append(item[0])
		var pose := View.flight_pose(item,nozzle,item[2]/item[3])
		for axis: Vector3 in [pose.basis.x,pose.basis.y,pose.basis.z,pose.origin]:
			data.append(axis.x)
			data.append(axis.y)
			data.append(axis.z)
	digest.update(ids.to_byte_array())
	if data.size():
		digest.update(data.to_byte_array())

func run(path: String) -> void:
	set_meta("tour_settings",{"low_graphics":true})
	var game := Profile.Game.new()
	game.automated = true
	game.origin_path = path
	root.add_child(game)
	game.set_physics_process(false)
	var ledger := Ledger.new()
	ledger.root = game.tour.root
	game.tour = ledger
	ledger.stage = 8
	ledger.rank = 5
	ledger.skills = [2,1,2]
	ledger.motor = 4
	ledger.medals = 255
	ledger.elite = [3,3,2]
	game._load_stage()
	var model := Model.new()
	if not game.low or not game.playing or not model.setup(ledger.total(),ledger.seed_value(),{},true,game.tower_layout):
		game.free()
		quit(3)
		return
	game.field = model
	game.view.release()
	var v := View.new()
	game.view = v
	v.setup(model,game.get_world_3d().scenario,true)
	for deck in game.encore.paving:
		v.bind_deck(deck)
	game._refresh_kit()
	v.rebuild_us = 0
	v.submit_us = 0
	v.calls = 0
	v.sent = 0
	var spans := HashingContext.new()
	var poses := HashingContext.new()
	spans.start(HashingContext.HASH_SHA256)
	poses.start(HashingContext.HASH_SHA256)
	if OS.get_cmdline_user_args().has("--three-workers"):
		v._chunk_workers = 3
	elif OS.get_cmdline_user_args().has("--six-workers"):
		v._chunk_workers = mini(6,v._chunk_workers)
	var eye := game.eye
	game.room.set_process(false)
	game.room._elapsed = 10.3/3.7 - 114.5/HZ
	game.room.advance_landmark(0.0)
	var sweep_us := 0
	var target_us := 0
	var hud_us := 0
	var total_us := 0
	var picked := 0
	var spans_total := 0
	var poses_total := 0
	var samples := PackedInt64Array()
	var valid := true
	for frame in FRAMES:
		var start := Time.get_ticks_usec()
		var sec := frame/HZ
		game.room.advance_landmark(1.0/HZ)
		eye.position = Vector3(6.5*sin(sec*0.65),4.1,5.5*cos(sec*0.65))
		eye.rotation.x = -1.25
		var take := 0
		if frame%6==0:
			var pulse := Time.get_ticks_usec()
			take = game._sweep(true)
			var cost := Time.get_ticks_usec()-pulse
			samples.append(cost)
			sweep_us += cost
			picked += take
		game.boost = maxf(0,game.boost-1.0/HZ)
		var nozzle := game.flight_target()
		v.animate(1.0/HZ,nozzle)
		var stamp := Time.get_ticks_usec()
		game._show_target(true,true)
		target_us += Time.get_ticks_usec()-stamp
		stamp = Time.get_ticks_usec()
		game._update_hud()
		hud_us += Time.get_ticks_usec()-stamp
		total_us += Time.get_ticks_usec()-start
		if frame%6==0:
			var ranges := model.taken
			var count := 0
			for i in range(2,ranges.size(),3):
				count += ranges[i]
			valid = valid and count==take and ranges.size()%3==0
			spans_total += count
			spans.update(PackedInt32Array([frame,take,ranges.size()]).to_byte_array())
			if ranges.size():
				spans.update(ranges.to_byte_array())
		poses_total += v.flying
		_poses(v,nozzle,poses,frame)
	var remaining := 0
	for c in model.CELLS:
		var n := model.remaining[c]
		valid = valid and n>=0 and n<=model.first[c+1]-model.first[c]
		remaining += n
	samples.sort()
	valid = (valid and samples.size()==93 and picked==EXPECTED and spans_total==picked and ledger.removed==picked
		and remaining==model.live_count and remaining+picked==100000000 and poses_total>0 and v.calls>0)
	var spans_hash := spans.finish().hex_encode()
	var poses_hash := poses.finish().hex_encode()
	valid = valid and spans_hash==SPANS and poses_hash==POSES and poses_total==91370
	print(JSON.stringify({"pass":valid,"frames":FRAMES,"pulses":samples.size(),"picked":picked,"remaining":remaining,
		"spans_sha256":spans_hash,"poses_sha256":poses_hash,"worker_limit":v._chunk_workers,"poses":poses_total,
		"total_us":total_us,"sweep_us":sweep_us,"sweep_p50_us":samples[46],"sweep_p95_us":samples[88],
		"sweep_max_us":samples[-1],"selection_us":model.select_us,"nearest_us":model.nearest_us,"ledger_us":ledger.ledger_us,
		"apply_us":v.apply_us,"rebuild_us":v.rebuild_us-v.submit_us,"submit_us":v.submit_us,"launch_us":v.launch_us,
		"flight_us":v.flight_us,"target_us":target_us,"hud_us":hud_us,"bytes":v.sent,"calls":v.calls}))
	game.free()
	await create_timer(0.45).timeout
	if valid:
		print("EXPRESS PROFILE PASS")
	quit(0 if valid else 1)
