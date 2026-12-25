extends SceneTree

const Tour := preload("res://game/scale/tour.gd")
const Encore := preload("res://game/scale/encore.gd")
var checks := 0
var failed := 0
var folder := "user://encore-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		push_error("Encore requires headless display and Dummy audio")
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		failed += 1

func write_fixture(data: Dictionary, torn := false) -> void:
	var body := JSON.stringify(data)
	var file := FileAccess.open(folder.path_join("tour-%d.save" % (data.seq % 2)), FileAccess.WRITE)
	file.store_line("broken" if torn else body.sha256_text())
	file.store_line(body)
	file.close()

func saves() -> void:
	var legacy := {"version":1, "seq":1, "stage":5, "rank":5, "skills":[2,2,1],
		"cash":0, "bin":0, "motor":0, "removed":99999999, "medals":31, "laps":0, "field":{"old":true}}
	for patch in [{"elite":[4,0,0]}, {"elite":[-1,0,0]}, {"elite":[3,3,0]}, {"elite":[1]},
			{"stage":6,"removed":0}, {"medals":512}, {"skills":[2,2,2]}, {"stage":9}]:
		write_fixture(legacy.merged(patch, true))
		check(not Tour.new().restore(folder), "invalid save accepted %s" % str(patch))
	write_fixture(legacy)
	var t := Tour.new()
	check(t.restore(folder) and t.elite == [0,0,0] and t.stars() == 5 and t.saved_field.get("old",false), "legacy shift")
	check(not t.new_lap() and not t.advance(-1), "premature finale")
	check(not t.specialize(-1) and not t.specialize(3), "unknown branch")
	var reach := t.reach()
	var radius := t.radius()
	check(t.specialize(1) and t.reach() > reach and t.specialize(1) and t.radius() > radius, "gravity upgrades")
	check(t.specialize(1) and not t.specialize(1), "tier limit")
	check(t.specialize(0) and t.specialize(2) and not t.specialize(0), "star limit")
	check(t.collect(1) and t.stars() == 1 and not t.collect(1), "last scrap earns one medal")
	check(t.save({"clear":true}), "save cleared shift")
	var resumed := Tour.new()
	check(resumed.restore(folder) and resumed.elite == [1,3,1] and resumed.stars() == 1, "restore specialization")
	check(not resumed.advance(-1) and resumed.bin == 1,"door refuses unpaid paper from a legacy checkpoint")
	resumed.unload()
	check(resumed.advance(-1) and resumed.stage == 6 and resumed.machine() == 6, "foundry unlock")
	check(t.new_lap() and t.skills == [2,2,2] and t.rank == 5 and t.laps == 1, "mastery")
	check(t.save({}), "save mastery")
	var lap := Tour.new()
	check(lap.restore(folder) and lap.skills == [2,2,2] and lap.elite == [1,3,1] and lap.stage == 0, "restore mastery")
	check(lap.collect(lap.total()) and lap.stars() == 1, "repeat medal cannot award another star")
	for torn in [true,false]:
		write_fixture(legacy.merged({"seq":4,"elite":[3,3,3]},true), torn)
		var recovered := Tour.new()
		check(recovered.restore(folder) and recovered.generation == 3 and recovered.laps == 1, "fallback generation")

func audio() -> void:
	var fx := Encore.new()
	var room := Node3D.new()
	root.add_child(fx)
	root.add_child(room)
	var paths := {}
	for i in 9:
		fx.load_hall(room,i,0.8,i == 1)
		var bed := fx.ambience.stream
		check(not paths.has(bed.resource_path) and bed.get_length() >= 10.0, "distinct long loop %d" % i)
		paths[bed.resource_path] = true
		if bed is AudioStreamWAV:
			check(bed.loop_mode == AudioStreamWAV.LOOP_FORWARD and bed.mix_rate == 44100, "loop flags %d" % i)
		else:
			check(bed is AudioStreamOggVorbis and bed.loop, "loop flag %d" % i)
		var open: float = 0.8*0.78*(Encore.FOUNDRY_BED if i == 6 else 1.0)
		fx.tick(0.6,false)
		check(fx.ambience.playing and fx.ambience.stream == bed and is_equal_approx(fx.ambience.volume_linear,open), "bed %d" % i)
		fx.tick(0.6,true)
		check(is_equal_approx(fx.ambience.volume_linear,open*0.20/0.78), "duck")
		if i >= 6:
			var hit: AudioStreamOggVorbis = Encore.HITS[i-6]
			fx.hit(i-6)
			check(not hit.loop and hit.get_length() > 0 and fx.hardware.playing and fx.hardware.stream == hit, "one-shot %d" % i)
		fx.pause()
		check(fx.ambience.stream_paused and not fx.hardware.playing, "pause")
		fx.tick(0.6,false)
		check(not fx.ambience.stream_paused and fx.ambience.playing and is_equal_approx(fx.ambience.volume_linear,open), "resume")
	fx.load_hall(room,6,0.0,false)
	fx.hit(0)
	fx.tick(0.6,false)
	check(not fx.hardware.playing and not fx.ambience.playing, "mute")
	# Let the audio driver consume queued stream changes before freeing the players.
	await create_timer(0.1).timeout
	fx.free()
	room.free()

func run() -> void:
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(2)
		return
	saves()
	await audio()
	for i in 2:
		DirAccess.remove_absolute(folder.path_join("tour-%d.save" % i))
	DirAccess.remove_absolute(folder)
	await create_timer(0.35).timeout
	print("ENCORE PASS" if failed == 0 else "ENCORE FAIL", " checks=", checks, " failed=", failed)
	quit(0 if failed == 0 else 1)
