extends SceneTree
const Layer = preload("res://game/scale/sweep_sound.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	run.call_deferred()

func run() -> void:
	var layer := Layer.new()
	root.add_child(layer)
	for row in Layer.BANKS:
		for stream: AudioStreamOggVorbis in row:
			check(not stream.loop and stream.get_length()>0.3 and stream.get_length()<2.2,"one shot")
	for stage in 9:
		layer.configure(stage,0.75)
		var flow := layer.players[0]
		var ready := layer.players[1]
		var clear := layer.players[2]
		layer.collect(5,false,false)
		check(not flow.playing,"quiet opening")
		var prior := 0.0
		for i in range(6,25,6):
			layer.collect(i,false,false)
			check(flow.playing and flow.pitch_scale>prior and flow.stream==Layer.BANKS[Layer.HALLS[stage]][0],"rising flow")
			prior = flow.pitch_scale
			flow.stop()
			layer.collect(i,false,false)
			check(not flow.playing,"never repeat a tier")
		layer.collect(2,false,false)
		layer.collect(6,true,false)
		check(ready.playing and not flow.playing,"charge takes priority")
		var peak := ready.volume_db
		layer.tick(0.1,true)
		check(ready.volume_db < peak-10,"dialogue space")
		layer.tick(0.4,false)
		check(is_equal_approx(ready.volume_db,peak),"recovery")
		layer.pause()
		layer.collect(12,true,false)
		check(not ready.playing and not flow.playing,"pause")
		layer.tick(0.1,false)
		layer.collect(6,false,false)
		check(not flow.playing and not ready.playing,"resume without retrigger")
		layer.collect(12,true,true)
		check(clear.playing and not flow.playing and not ready.playing,"perfect wins")
		clear.stop()
		layer.collect(24,true,true)
		check(not clear.playing,"one clear only")
	layer.configure(0,0.0)
	layer.collect(24,true,true)
	for player in layer.players:
		check(not player.playing,"muted")
	await create_timer(0.35).timeout
	layer.queue_free()
	await process_frame
	print("SWEEP SOUND ","PASS" if failures==0 else "FAIL"," checks=",checks," failed=",failures)
	quit(0 if failures==0 else 1)
